
if SERVER then
    AddCSLuaFile("footstep_list.lua")
end
include("footstep_list.lua")

PLUGIN.name = "Footstep system"
PLUGIN.author = "Kanade"
PLUGIN.description = "Adds better footstep sounds"
PLUGIN.license = [[meow]]

if SERVER then
    ix.config.Add("FootstepSystemEnabled", true, "Whether or to enable the better footstep system.", nil, {
        category = "Sound Effects"
    })

    ix.config.Add("FootstepSystemSlowWalkVolume", 0.75, "Changes the volume of slow walk footsteps.", nil, {
        data = {min = 0, max = 5},
        category = "Sound Effects"
    })

    ix.config.Add("FootstepSystemRunSpeedVolume", 1.2, "Changes the volume of footsteps while running.", nil, {
        data = {min = 0, max = 5},
        category = "Sound Effects"
    })
end

-- Precache all the footstep sounds
local function PrecacheSoundsRecursively(folder)
    local files, folders = file.Find(folder .. "/*", "GAME")

    -- Precache all sounds in this folder
    for _, filename in ipairs(files) do
        if string.EndsWith(filename, ".wav") or string.EndsWith(filename, ".ogg") then
            util.PrecacheSound(folder .. "/" .. filename)
        end
    end

    -- Recursively precache sounds in subfolders
    for _, subfolder in ipairs(folders) do
        PrecacheSoundsRecursively(folder .. "/" .. subfolder)
    end
end

PrecacheSoundsRecursively("sound/footsteps")
PrecacheSoundsRecursively("sound/physics")

-- Helper function to build our table of values.
local function BackwardsEnums(enum_name)
	local backenums = {}

	for k, v in pairs(_G) do
		if isstring(k) and string.find(k, "^" .. enum_name) then
			backenums[v] = k
		end
	end

	return backenums
end

local MAT = BackwardsEnums("MAT_")

if CLIENT then
    hook.Remove("Tick", "Kanade_FootstepSystem_Tick")

    local DEFAULT_FOOTSTEP_SOUNDS = {
        "eternalis/player/footsteps/concrete1.wav",
        "eternalis/player/footsteps/concrete2.wav",
        "eternalis/player/footsteps/concrete3.wav",
        "eternalis/player/footsteps/concrete4.wav",
    }

    local unknownSurfaceWarned = {}

    local function PickSound(sounds)
        if not istable(sounds) or #sounds < 1 then return nil end
        return sounds[math.random(1, #sounds)]
    end

    local function FindFootstepSound(mat, surface)
        surface = isstring(surface) and string.lower(surface) or ""

        for _, sndTable in pairs(KANADE_FOOTSTEP_LIST or {}) do
            if not istable(sndTable) or not istable(sndTable.sounds) then continue end

            -- Search by MAT
            if istable(sndTable.mat) then
                for _, v in pairs(sndTable.mat) do
                    if mat == v then
                        return PickSound(sndTable.sounds)
                    end
                end
            elseif sndTable.mat ~= nil and sndTable.mat == mat then
                return PickSound(sndTable.sounds)
            end

            -- Search by surface prop name substring
            if surface ~= "" then
                if istable(sndTable.surface) then
                    for _, v in pairs(sndTable.surface) do
                        if isstring(v) and v ~= "" and string.find(surface, string.lower(v), 1, true) then
                            return PickSound(sndTable.sounds)
                        end
                    end
                elseif isstring(sndTable.surface) and sndTable.surface ~= "" then
                    if string.find(surface, string.lower(sndTable.surface), 1, true) then
                        return PickSound(sndTable.sounds)
                    end
                end
            end
        end

        return nil
    end

    --- Prefer the sound Source/GMod would have played (cached from PlayerFootstep).
    local function ResolveFallbackSound(ply, surface, mat)
        local vanilla = IsValid(ply) and ply.ixKanadeVanillaFootstep or nil
        if isstring(vanilla) and vanilla ~= "" then
            return vanilla, "vanilla"
        end

        if surface ~= "" and not unknownSurfaceWarned[surface] then
            unknownSurfaceWarned[surface] = true
            MsgN("[Footstep system] No mapped/vanilla sound for surface '" .. surface .. "' (mat " .. tostring(mat) .. "); using concrete fallback.")
        end

        return PickSound(DEFAULT_FOOTSTEP_SOUNDS), "concrete"
    end

    local function Kanade_Footsteps()
        if not ix.config.Get("FootstepSystemEnabled", true) then return end

        for _, ply in player.Iterator() do
            if not IsValid(ply) then continue end

            local vel = math.Round(ply:GetVelocity():Length())

            -- Only do footsteps on non spectator players who are alive and aren't noclipping
            if ply:Team() == TEAM_SPECTATOR or not ply:Alive() or ply:GetMoveType() == MOVETYPE_NOCLIP
            or vel <= 25 or not ply:IsOnGround() or ply:GetPos():Distance(LocalPlayer():GetPos()) >= 500 then
                continue
            end

            ply.nextstep = ply.nextstep or 0
            if ply.nextstep > CurTime() then continue end

            local fvel = math.Clamp(1 - (vel / 100) / 3, 0.22, 2)
            ply.nextstep = CurTime() + fvel

            local tr = util.TraceHull({
                start = ply:GetPos() + Vector(0, 0, 15),
                endpos = ply:GetPos() + (Angle(90, 0, 0):Forward() * 70),
                filter = ply,
                mins = Vector(-10, -10, -10),
                maxs = Vector(10, 10, 10)
            })
            if not tr.Hit then continue end

            local mat = tr.MatType
            local surface = util.GetSurfacePropName(tr.SurfaceProps) or ""
            local sound = FindFootstepSound(mat, surface)

            -- Unknown surfaces used to error() here, which killed the Tick and muted all footsteps
            -- because PlayerFootstep still suppresses the vanilla sounds.
            if sound == nil then
                sound = ResolveFallbackSound(ply, surface, mat)
            end
            if sound == nil then continue end

            local volume = 0.7
            local soundLevel = 70
            local pitch = math.random(80, 120)
            volume = volume * ((vel / 100) / 3)

            -- If we are walking slowly (holding +alt), lower the volume
            -- And if we are running, increase the volume
            if vel <= ply:GetSlowWalkSpeed() then
                volume = volume * ix.config.Get("FootstepSystemSlowWalkVolume", 0.7)
                soundLevel = 65
            elseif vel >= ply:GetRunSpeed() then
                volume = volume * ix.config.Get("FootstepSystemRunSpeedVolume", 1.2)
                soundLevel = 80
            end

            EmitSound(sound, ply:GetPos(), ply:EntIndex(), CHAN_AUTO, math.Clamp(volume, 0, 1), soundLevel, 0, pitch)
        end
    end
    hook.Add("Tick", "Kanade_FootstepSystem_Tick", Kanade_Footsteps)
end

local path = "eternalis/player/footsteps/"

local function OriginalFootstepFunction(ply, pos, foot, sound, volume, filter)
    -- ladder sounds have to be here since its a bit hard to detect when player is on a ladder
    if (ix.config.Get("FootstepSystemEnabled", true)) then
        -- Cache whatever Source picked for this step so unmapped surfaces can reuse it.
        if IsValid(ply) and isstring(sound) and sound ~= "" and not string.find(string.lower(sound), "ladder", 1, true) then
            ply.ixKanadeVanillaFootstep = sound
        end

        if isstring(sound) and string.find(string.lower(sound), "ladder", 1, true) then
            EmitSound(path .. "ladder" .. math.random(1, 4)..".wav", ply:GetPos(), ply:EntIndex(), CHAN_AUTO, 0.5, 70)
        end
        return true
    end
    return false
end

hook.Add("PlayerFootstep", "Kanade_FootstepSystem_PlayerFootstep", function(ply, pos, foot, sound, volume, filter)
    return OriginalFootstepFunction(ply, pos, foot, sound, volume, filter)
end)
