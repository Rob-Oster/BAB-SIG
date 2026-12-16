-- BLACKWALL: a shared, timed screen fault masks both sides of
-- the renderer switch. Standard gameplay uses PostRenderVGUI; BLACKWALL's
-- RenderScene replacement renders the same effect inside its own composite.
local BW = BLACKWALL
local Transition = {
    active = false,
    target = false,
    started = 0,
    duration = 0.44,
    switched = false,
    sounds = {
        enter = {path = "sound/blackwall/transitions/enter.wav", length = 3.875},
        exit = {path = "sound/blackwall/transitions/exit.wav", length = 4.0}
    },
    requestedSound = nil,
    playingSound = nil,
    soundUntil = 0,
    screenMaterial = nil
}
BW.Transition = Transition

local function noise(seed)
    local value = math.sin(seed * 12.9898 + 78.233) * 43758.5453
    return value - math.floor(value)
end

-- sound.PlayFile is a BASS/IGModAudioChannel stream rather than a Source
-- sound event. No EmitSound, surface.PlaySound, CSoundPatch or Player:SetDSP
-- call is made for these transition sounds. This keeps BLACKWALL's world DSP
-- out of the effect path, including when entering/exiting mid-transition.
local function prepareSound(kind)
    local info = Transition.sounds[kind]
    if not info or info.loading or IsValid(info.channel) then return end
    if not file.Exists(info.path, "GAME") then
        if not info.warned then
            info.warned = true
            ErrorNoHalt("[BLACKWALL] Missing transition WAV: " .. info.path .. "\n")
        end
        return
    end
    info.loading = true
    sound.PlayFile(info.path, "noplay noblock", function(channel, code, message)
        info.loading = false
        if BLACKWALL ~= BW then
            if IsValid(channel) then channel:Stop() end
            return
        end
        if not IsValid(channel) then
            if not info.warned then
                info.warned = true
                ErrorNoHalt("[BLACKWALL] Transition WAV failed: " .. tostring(code) .. " " .. tostring(message) .. "\n")
            end
            return
        end
        info.channel = channel
        -- Looping prevents the reusable BASS stream from automatically
        -- disappearing at EOF. Think pauses it before it can loop.
        channel:EnableLooping(true)
        channel:SetVolume(BW.Settings.transition_volume:GetFloat())
        local wanted = Transition.requestedSound
        if wanted and wanted.kind == kind and RealTime() - wanted.at < 0.75 then
            Transition.PlaySound(kind)
        end
    end)
end

function Transition.PreloadSounds()
    prepareSound("enter")
    prepareSound("exit")
end

function Transition.PlaySound(kind)
    local info = Transition.sounds[kind]
    if not info then return end
    Transition.requestedSound = {kind = kind, at = RealTime()}
    if Transition.playingSound then
        local previous = Transition.sounds[Transition.playingSound]
        if previous and IsValid(previous.channel) then previous.channel:Pause() end
    end
    Transition.playingSound = nil
    Transition.soundUntil = 0
    prepareSound(kind)
    if not IsValid(info.channel) then return end
    info.channel:Pause()
    info.channel:SetTime(0)
    info.channel:SetVolume(BW.Settings.transition_volume:GetFloat())
    info.channel:Play()
    Transition.playingSound = kind
    Transition.soundUntil = RealTime() + info.length - 0.04
end

function Transition.Request(target)
    target = target and true or false
    if not BW.Settings.transition_enabled:GetBool() then
        Transition.active = false
        Transition.requestedSound = nil
        BW.ApplyEnabled(target)
        return
    end
    if Transition.active and Transition.target == target then return end
    if target == BW.IsEnabled() then
        -- A request made before the midpoint can cancel a pending switch.
        Transition.active = false
        Transition.requestedSound = nil
        if Transition.playingSound then
            local info = Transition.sounds[Transition.playingSound]
            if info and IsValid(info.channel) then info.channel:Pause() end
            Transition.playingSound = nil
        end
        return
    end
    Transition.active = true
    Transition.target = target
    Transition.started = RealTime()
    Transition.duration = math.Clamp(BW.Settings.transition_duration:GetFloat(), 0.25, 0.60)
    Transition.switched = false
    Transition.PlaySound(target and "enter" or "exit")
end

function Transition.Abort()
    Transition.active = false
    Transition.requestedSound = nil
end

function Transition.Think()
    local now = RealTime()
    if Transition.playingSound and now >= Transition.soundUntil then
        local info = Transition.sounds[Transition.playingSound]
        if info and IsValid(info.channel) then
            info.channel:Pause()
            info.channel:SetTime(0)
        end
        Transition.playingSound = nil
    end
    if not Transition.active then return end
    local elapsed = now - Transition.started
    if not Transition.switched and elapsed >= Transition.duration * 0.5 then
        -- Switch only while the distortion is fully opaque. The normal-view
        -- and BLACKWALL drawing paths both cover the same midpoint.
        Transition.switched = true
        BW.ApplyEnabled(Transition.target)
    end
    if elapsed >= Transition.duration then
        Transition.active = false
        Transition.requestedSound = nil
    end
end
hook.Add("Think", "Blackwall_TransitionState", Transition.Think)

local function drawRect(r, g, b, a, x, y, w, h)
    if w <= 0 or h <= 0 or a <= 0 then return end
    surface.SetDrawColor(r, g, b, math.floor(math.Clamp(a, 0, 255)))
    surface.DrawRect(x, y, w, h)
end

local function shiftedSlice(material, screenW, screenH, y, height, offset, alpha)
    if not material or alpha < 0.01 or height < 1 then return end
    render.SetScissorRect(0, y, screenW, math.min(screenH, y + height), true)
    surface.SetMaterial(material)
    surface.SetDrawColor(255, 255, 255, math.floor(math.Clamp(alpha, 0, 1) * 255))
    surface.DrawTexturedRect(offset, 0, screenW, screenH)
    render.SetScissorRect(0, 0, 0, 0, false)
end

-- The source is the original scene RT on the BLACKWALL side, and a captured
-- screen texture on the gameplay side. Both paths share the exact same
-- masking curve so a mode change doesn't expose an intermediate frame.
function Transition.Draw(w, h, source)
    if not Transition.active then return end
    local elapsed = math.max(RealTime() - Transition.started, 0)
    local progress = math.Clamp(elapsed / math.max(Transition.duration, 0.01), 0, 1)
    local wave = math.sin(progress * math.pi)
    local waveEnergy = math.sqrt(math.max(wave, 0))
    -- The old sine-powered effect had almost disappeared before its timer
    -- expired. Keep digital noise visibly alive until the final few frames,
    -- then finish together with the transition instead of leaving a dead tail.
    local tail = math.Clamp((1 - progress) / 0.018, 0, 1)
    local energy = math.max(waveEnergy, 0.48 * tail)
    -- Fully opaque from approximately 37%-63%, enclosing the 50% switch.
    local blackout = math.Clamp(math.pow(math.max(wave, 0), 1.45) * 1.39, 0, 1)
    -- Update faults at 100 Hz, instead of the old 38 Hz stepped animation.
    -- The drawn frame is still naturally limited by the player's framerate.
    local frame = math.floor(elapsed * 100)
    local direction = Transition.target and 1 or -1
    local pal = BW.GetPalette and BW.GetPalette() or BW.Palette
    local abyss = pal.world_abyss
    local dark = pal.world_dark
    local cyan = pal.world_cyan
    local glow = pal.world_glow
    local hot = pal.world_hot

    -- The currently selected world palette colors both enter and exit effects.
    -- There are no hard-coded red/cyan transition accents anymore.
    if source then
        for i = 1, 27 do
            local seed = frame * 51.73 + i * 31.47
            local y = math.floor(noise(seed) * h)
            local size = math.floor((2 + noise(seed + 9) * 49) * (0.35 + energy))
            local shift = (noise(seed + 4) - 0.5) * w * 0.25 * energy
            shiftedSlice(source, w, h, y, size, shift, (0.25 + noise(seed + 6) * 0.64) * energy)
        end
    end

    -- Dark, palette-tinted occlusion hides the actual renderer swap.
    drawRect(2 + abyss.r * 0.15, 2 + abyss.g * 0.15, 2 + abyss.b * 0.15,
        blackout * 255, 0, 0, w, h)

    -- Fault lines over the occlusion show colors from the current colorway.
    for i = 1, 40 do
        local seed = frame * 73.89 + i * 13.711
        local x = math.floor(noise(seed + 5) * w)
        local y = math.floor(noise(seed + 17) * h)
        local width = math.floor(w * (0.04 + noise(seed + 3) * 0.56) * (0.40 + energy * 0.60))
        local height = math.max(1, math.floor(1 + noise(seed + 27) * (4 + 26 * energy)))
        local opacity = (22 + 106 * noise(seed + 39)) * energy
        if noise(seed + 2) > 0.85 then
            -- Occasional high-energy streaks, still in the same palette.
            drawRect(hot.r, hot.g, hot.b, opacity * 0.46,
                x - width * 0.25 * direction, y, width, height)
        elseif noise(seed + 8) > 0.43 then
            drawRect(cyan.r, cyan.g, cyan.b, opacity, x, y, width, height)
        else
            drawRect(dark.r * 0.35, dark.g * 0.35, dark.b * 0.35,
                opacity, x, y, width, height)
        end
    end

    -- Direction changes the horizontal displacement, not the colorway.
    for i = 1, 11 do
        local seed = frame * 17.23 + i * 71.13
        local y = math.floor(noise(seed + 1) * h)
        local height = math.max(1, math.floor((2 + noise(seed + 5) * 7) * energy))
        local x = math.floor(noise(seed + 8) * w * 0.25)
        local width = math.floor(w * (0.35 + noise(seed + 9) * 0.60))
        local color = i % 4 == 0 and glow or cyan
        drawRect(color.r, color.g, color.b,
            (36 + noise(seed + 11) * 105) * energy, x + (direction < 0 and -7 or 7), y, width, height)
    end

    local lineAlpha = math.floor(energy * 24)
    if lineAlpha > 0 then
        for y = math.floor((frame % 4) * 2), h, 8 do
            drawRect(dark.r, dark.g, dark.b, lineAlpha, 0, y, w, 1)
        end
    end
    render.SetScissorRect(0, 0, 0, 0, false)
    surface.SetDrawColor(255, 255, 255, 255)
end

-- With BLACKWALL off, RenderScene does not intercept the ordinary Source
-- scene; apply the effect after VGUI using a screen-texture snapshot.
hook.Add("PostRenderVGUI", "Blackwall_NormalTransition", function()
    if not Transition.active or BW.IsEnabled() then return end
    local ok, err = pcall(function()
        local screen = render.GetScreenEffectTexture()
        if not screen then
            Transition.Draw(ScrW(), ScrH(), nil)
            return
        end
        if not Transition.screenMaterial then
            Transition.screenMaterial = CreateMaterial("blackwall/transition_scene_v01020", "UnlitGeneric", {
                ["$basetexture"] = screen:GetName(),
                ["$translucent"] = "1", ["$vertexalpha"] = "1", ["$vertexcolor"] = "1",
                ["$ignorez"] = "1"
            })
        end
        render.UpdateScreenEffectTexture()
        Transition.Draw(ScrW(), ScrH(), Transition.screenMaterial)
    end)
    render.SetScissorRect(0, 0, 0, 0, false)
    if not ok then
        ErrorNoHalt("[BLACKWALL] Normal transition error: " .. tostring(err) .. "\n")
        Transition.active = false
        BW.ApplyEnabled(Transition.target)
    end
end)

hook.Add("InitPostEntity", "Blackwall_TransitionPreload", Transition.PreloadSounds)
timer.Simple(0.2, function()
    if BLACKWALL == BW then Transition.PreloadSounds() end
end)

function Transition.Shutdown()
    hook.Remove("Think", "Blackwall_TransitionState")
    hook.Remove("PostRenderVGUI", "Blackwall_NormalTransition")
    hook.Remove("InitPostEntity", "Blackwall_TransitionPreload")
    for _, info in pairs(Transition.sounds) do
        if IsValid(info.channel) then info.channel:Stop() end
        info.channel = nil
    end
    Transition.active = false
end
