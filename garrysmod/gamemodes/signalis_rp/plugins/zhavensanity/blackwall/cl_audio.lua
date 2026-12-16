-- BLACKWALL v0.10.21: two-track ambient playlist with rare one-shot details.
-- All addon music/SFX use non-spatial BASS sound.PlayFile channels. Source
-- player DSP is applied only to world sounds and does not process these channels.
local BW = BLACKWALL
local Audio = {
    wasActive = false,
    soundsWereMuted = false,
    savedDSP = nil,
    lastDSP = -1,
    dspApplied = false,
    -- Source can reset the DSP during death/respawn without notifying BLACKWALL.
    -- Track the actual dsp_player value separately from the last value sent.
    nextDSPCheck = 0,
    wasAlive = nil,
    respawnDSPRefreshAt = nil,
    generation = 0,
    playing = false,
    tracks = {},
    current = nil,
    lastMusicTime = 0,
    rare = {},
    rareIndex = nil,
    rareUntil = 0,
    rareNext = nil,
    selectedPaths = ""
}
BW.Audio = Audio

local BUILTIN_MUSIC = {
    "blackwall/ambient/track_01.mp3",
    "blackwall/ambient/track_02.mp3"
}
local RARE_FILES = {
    "blackwall/ambient/random_01.mp3",
    "blackwall/ambient/random_02.mp3"
}

local function desiredDSP()
    return math.max(0, BW.Settings.audio_dsp and BW.Settings.audio_dsp:GetInt() or 0)
end
local function captureWorldDSP()
    if Audio.savedDSP ~= nil then return end
    local cvar = GetConVar("dsp_player")
    Audio.savedDSP = cvar and cvar:GetInt() or 1
end
local function applyWorldDSP(force)
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    captureWorldDSP()
    local requested = desiredDSP()
    local target = requested > 0 and requested or Audio.savedDSP
    local now = RealTime()

    -- A death, respawn or gamemode hook may reset dsp_player without changing
    -- our cached lastDSP. Check the actual Source convar at a bounded rate.
    -- Avoid calling SetDSP every frame: it would repeatedly restart the filter.
    if not force and Audio.lastDSP == target then
        if now < Audio.nextDSPCheck then return end
        Audio.nextDSPCheck = now + 0.5
        local current = GetConVar("dsp_player")
        if not current or current:GetInt() == target then return end
    end

    local ok = pcall(function() ply:SetDSP(target, true) end)
    if ok then
        Audio.lastDSP = target
        Audio.dspApplied = requested > 0
        Audio.nextDSPCheck = now + 0.5
    end
end
local function trackPlayerRespawn()
    local ply = LocalPlayer()
    if not IsValid(ply) then
        Audio.wasAlive = nil
        return
    end
    local alive = ply:Alive()
    local now = RealTime()
    if Audio.wasAlive == false and alive then
        -- Apply once on the first living frame, then again shortly afterward
        -- in case the gamemode resets its DSP after the spawn event.
        applyWorldDSP(true)
        Audio.respawnDSPRefreshAt = now + 0.3
    end
    Audio.wasAlive = alive
    if alive and Audio.respawnDSPRefreshAt and now >= Audio.respawnDSPRefreshAt then
        Audio.respawnDSPRefreshAt = nil
        applyWorldDSP(true)
    end
end
local function clearWorldDSP()
    if Audio.savedDSP ~= nil then
        local ply = LocalPlayer()
        if IsValid(ply) then pcall(function() ply:SetDSP(Audio.savedDSP, true) end) end
    end
    Audio.dspApplied, Audio.lastDSP, Audio.savedDSP = false, -1, nil
    Audio.nextDSPCheck = 0
    Audio.wasAlive = nil
    Audio.respawnDSPRefreshAt = nil
end

-- The old blackwall_audio_file remains an optional *single-track override*.
-- Missing old defaults fall back to the new two-track bundled playlist.
-- Runs from Think every frame, so the custom-file disk check is cached and
-- only repeated when the setting changes or every few seconds.
local musicCache = {setting = nil, paths = nil, key = nil, checkAt = 0}
local function musicPaths()
    local raw = BW.Settings.audio_file:GetString() or ""
    local now = RealTime()
    if musicCache.paths and raw == musicCache.setting and (raw == "" or now < musicCache.checkAt) then
        return musicCache.paths, musicCache.key
    end
    local paths = BUILTIN_MUSIC
    local custom = string.Trim(raw)
    if custom ~= "" and not string.find(custom, "..", 1, true) then
        if string.sub(custom, 1, 6) == "sound/" then custom = string.sub(custom, 7) end
        if file.Exists("sound/" .. custom, "GAME") then paths = {custom} end
    end
    musicCache.setting, musicCache.paths, musicCache.checkAt = raw, paths, now + 5
    musicCache.key = table.concat(paths, "|")
    return paths, musicCache.key
end

local function dispose(entries)
    for _, entry in ipairs(entries) do
        if IsValid(entry.channel) then entry.channel:Stop() end
        entry.channel = nil
        entry.pending = false
    end
end
local function stopPlaylist()
    -- Invalidates pending PlayFile callbacks from earlier enabled sessions.
    Audio.generation = Audio.generation + 1
    dispose(Audio.tracks)
    dispose(Audio.rare)
    Audio.tracks, Audio.rare = {}, {}
    Audio.current, Audio.lastMusicTime = nil, 0
    Audio.rareIndex, Audio.rareUntil, Audio.rareNext = nil, 0, nil
    Audio.playing, Audio.selectedPaths, Audio.forcedRare = false, "", nil
end
local function rareDelay()
    local low = math.max(10, BW.Settings.ambient_rare_min:GetFloat())
    local high = math.max(low, BW.Settings.ambient_rare_max:GetFloat())
    return math.Rand(low, high)
end
local function startPlaylist()
    stopPlaylist()
    local paths = musicPaths()
    Audio.selectedPaths = table.concat(paths, "|")
    for _, p in ipairs(paths) do
        Audio.tracks[#Audio.tracks + 1] = {path = p, retryAt = 0}
    end
    for _, p in ipairs(RARE_FILES) do
        Audio.rare[#Audio.rare + 1] = {path = p, retryAt = 0}
    end
    -- Pick once per entry; from then on, the next track always follows.
    Audio.wanted = math.random(1, #Audio.tracks)
    Audio.playing = true
    Audio.rareNext = RealTime() + rareDelay()
end

local function playEntry(entry, volume)
    if not IsValid(entry.channel) then return false end
    entry.channel:Pause()
    entry.channel:SetTime(0)
    entry.channel:SetVolume(volume)
    entry.channel:Play()
    return true
end

local function activateTrack(index)
    local nextEntry = Audio.tracks[index]
    if not nextEntry or not IsValid(nextEntry.channel) then return false end
    if Audio.current then
        local old = Audio.tracks[Audio.current]
        if old and IsValid(old.channel) then
            old.channel:Pause()
            old.channel:SetTime(0)
        end
    end
    if not playEntry(nextEntry, BW.Settings.audio_volume:GetFloat()) then return false end
    Audio.current = index
    Audio.wanted = nil
    Audio.lastMusicTime = 0
    return true
end

local function loadEntry(entry)
    if entry.pending or IsValid(entry.channel) or RealTime() < (entry.retryAt or 0) then return end
    if not file.Exists("sound/" .. entry.path, "GAME") then
        if not entry.missingWarned then
            ErrorNoHalt("[BLACKWALL] Missing ambient audio: " .. entry.path .. "\n")
            entry.missingWarned = true
        end
        entry.retryAt = RealTime() + 15
        return
    end
    entry.pending = true
    local generation = Audio.generation
    sound.PlayFile("sound/" .. entry.path, "noplay noblock", function(channel, errCode, errStr)
        if BLACKWALL ~= BW or generation ~= Audio.generation or not Audio.playing then
            if IsValid(channel) then channel:Stop() end
            return
        end
        entry.pending = false
        if not IsValid(channel) then
            entry.retryAt = RealTime() + 10
            ErrorNoHalt("[BLACKWALL] Ambient load failed (" .. entry.path .. "): " .. tostring(errCode) .. " " .. tostring(errStr) .. "\n")
            return
        end
        entry.channel = channel
        -- Looping prevents BASS from invalidating the preloaded channel at
        -- EOF. Think switches music to the other channel before that point.
        -- For rare sounds it also prevents invalidation until Pause/rewind.
        channel:EnableLooping(true)
        channel:SetVolume(0)
        if Audio.wanted then activateTrack(Audio.wanted) end
    end)
end

local function updateTracks()
    for _, entry in ipairs(Audio.tracks) do loadEntry(entry) end
    for _, entry in ipairs(Audio.rare) do loadEntry(entry) end

    if not Audio.current then
        activateTrack(Audio.wanted or 1)
        return
    end
    local entry = Audio.tracks[Audio.current]
    if not entry or not IsValid(entry.channel) then
        Audio.current = nil
        Audio.wanted = 1
        return
    end
    local channel = entry.channel
    local length = channel:GetLength()
    local position = channel:GetTime()
    -- Detect the exact EOF boundary as well as a missed boundary on a slow
    -- frame, when looping has already returned the current channel to zero.
    if length and length > 0.3 and position then
        local reachedEnd = position >= length - 0.08
        local wrapped = Audio.lastMusicTime > length * 0.55 and position < Audio.lastMusicTime - 0.5
        if reachedEnd or wrapped then
            local nextIndex = (#Audio.tracks > 1) and (Audio.current % #Audio.tracks + 1) or Audio.current
            if activateTrack(nextIndex) then return end
        end
        Audio.lastMusicTime = position
    end
    channel:SetVolume(BW.Settings.audio_volume:GetFloat())
end

local function updateRare()
    local now = RealTime()
    if Audio.rareIndex then
        local current = Audio.rare[Audio.rareIndex]
        if now < Audio.rareUntil then
            if current and IsValid(current.channel) then
                current.channel:SetVolume(BW.Settings.ambient_rare_volume:GetFloat())
            end
            return
        end
        if current and IsValid(current.channel) then
            current.channel:Pause()
            current.channel:SetTime(0)
        end
        Audio.rareIndex = nil
    end
    if not Audio.rareNext or now < Audio.rareNext then return end

    local chosen = Audio.forcedRare or math.random(1, #Audio.rare)
    Audio.forcedRare = nil
    local entry = Audio.rare[chosen]
    if not entry or not IsValid(entry.channel) then
        Audio.rareNext = now + 3
        return
    end
    if playEntry(entry, BW.Settings.ambient_rare_volume:GetFloat()) then
        Audio.rareIndex = chosen
        Audio.rareUntil = now + math.max(entry.channel:GetLength() - 0.04, 0.1)
        Audio.rareNext = Audio.rareUntil + rareDelay()
    else
        Audio.rareNext = now + 3
    end
end

-- Diagnostic shortcut so rare events can be auditioned without waiting for
-- the multi-minute timer. Usage: blackwall_ambient_test [1|2]
function Audio.TestRare(index)
    if not Audio.playing then
        print("[BLACKWALL] Enable ambient audio before testing a rare sound.")
        return
    end
    local chosen = tonumber(index)
    if chosen and (chosen < 1 or chosen > #Audio.rare or chosen % 1 ~= 0) then
        print("[BLACKWALL] Use blackwall_ambient_test 1 or 2.")
        return
    end
    if Audio.rareIndex then
        local previous = Audio.rare[Audio.rareIndex]
        if previous and IsValid(previous.channel) then
            previous.channel:Pause()
            previous.channel:SetTime(0)
        end
        Audio.rareIndex = nil
    end
    Audio.forcedRare = chosen
    Audio.rareNext = RealTime() - 1
    updateRare()
end
concommand.Add("blackwall_ambient_test", function(_, _, args)
    Audio.TestRare(args and args[1])
end)

function Audio.Stop()
    stopPlaylist()
    clearWorldDSP()
    Audio.wasActive = false
    Audio.soundsWereMuted = false
end

function Audio.Update()
    local on = BW.IsEnabled()
    local muteWorld = BW.Settings.mute_sounds:GetBool()
    if on and not Audio.wasActive then
        Audio.wasActive = true
        -- Start from the current life state; a later false -> true means respawn.
        local ply = LocalPlayer()
        Audio.wasAlive = IsValid(ply) and ply:Alive() or nil
        if muteWorld then
            Audio.soundsWereMuted = true
            RunConsoleCommand("stopsound")
            RunConsoleCommand("stopsoundscape")
        else
            Audio.soundsWereMuted = false
        end
        applyWorldDSP()
    elseif not on and Audio.wasActive then
        Audio.wasActive = false
        stopPlaylist()
        clearWorldDSP()
        RunConsoleCommand("cl_soundscape_flush")
        Audio.soundsWereMuted = false
    elseif on then
        if muteWorld ~= Audio.soundsWereMuted then
            Audio.soundsWereMuted = muteWorld
            if muteWorld then
                RunConsoleCommand("stopsound")
                RunConsoleCommand("stopsoundscape")
            else
                RunConsoleCommand("cl_soundscape_flush")
            end
        end
        trackPlayerRespawn()
        applyWorldDSP()
    end

    if not on or not BW.Settings.audio:GetBool() then
        if Audio.playing then stopPlaylist() end
        return
    end

    local _, wantedPaths = musicPaths()
    if not Audio.playing or wantedPaths ~= Audio.selectedPaths then startPlaylist() end
    updateTracks()
    updateRare()
end
hook.Add("Think", "Blackwall_AudioLoop", Audio.Update)

hook.Add("EntityEmitSound", "Blackwall_ClientMute", function(info)
    if not BW.IsEnabled() or not BW.Settings.mute_sounds:GetBool() then return end
    local s = string.lower(info.SoundName or info.OriginalSoundName or "")
    if string.find(s, "blackwall/", 1, true) then return end
    return false
end)
hook.Add("PlayerFootstep", "Blackwall_ClientSteps", function()
    if BW.IsEnabled() and BW.Settings.mute_sounds:GetBool() then return true end
end)

function Audio.Shutdown()
    Audio.Stop()
    hook.Remove("Think", "Blackwall_AudioLoop")
    hook.Remove("EntityEmitSound", "Blackwall_ClientMute")
    hook.Remove("PlayerFootstep", "Blackwall_ClientSteps")
    concommand.Remove("blackwall_ambient_test")
end
