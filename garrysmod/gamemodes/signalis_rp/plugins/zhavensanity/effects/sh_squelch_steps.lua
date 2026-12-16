
ix.sanity.Register({
	id = "squelch_steps",
	name = "Squelch steps",
	category = "Audio",
	order = 30,
})

if (!CLIENT) then return end

local FOOTSTEP_SOUNDS = {
	"feedercg/footstep1.mp3",
	"feedercg/footstep2.mp3",
	"feedercg/footstep3.mp3",
	"feedercg/footstep4.mp3",
	"feedercg/footstep5.mp3",
	"feedercg/footstep6.mp3",
}

local HOOK_FOOT = "ixSanity.SquelchStepsFootstep"
local HOOK_EMIT = "ixSanity.SquelchStepsEmit"
--- Run **after** third-party foot systems (e.g. `kanade_footstep_system`) without editing them: higher = later in GMod.
local HOOK_PRIORITY = 2147483647
local lastSquelchAt = -1

local function pickSquelch()
	return FOOTSTEP_SOUNDS[math.random(1, #FOOTSTEP_SOUNDS)]
end

local function playSquelchAt(pos, vol)
	local ct = CurTime()
	if (lastSquelchAt >= 0 and (ct - lastSquelchAt) < 0.045) then
		return
	end
	lastSquelchAt = ct

	local rep = pickSquelch()
	vol = math.Clamp(tonumber(vol) or 0.78, 0.12, 1)
	if (isfunction(sound.Play)) then
		sound.Play(rep, pos, 72, math.random(96, 104), vol * 0.95)
	else
		local ply = LocalPlayer()
		if (IsValid(ply)) then
			ply:EmitSound(rep, 72, math.random(96, 104), vol * 0.95)
		end
	end
end

local function squelchPlayerFootstep(ply, pos, foot, snd, volume, filter)
	if (!ix.sanity.IsLocalEffectActive("squelch_steps")) then return end
	if (!IsValid(ply) or ply != LocalPlayer()) then return end

	playSquelchAt(pos, (tonumber(volume) or 0.78) * 0.95)
	return true
end

local function isProbablyFootstepPath(name)
	name = tostring(name or ""):lower()
	if (name == "" or name:find("feedercg/footstep", 1, true)) then
		return false
	end
	return name:find("foot", 1, true)
		or name:find("footstep", 1, true)
		or name:find("/step", 1, true)
		or name:find("gear", 1, true)
end

local function squelchEmitSound(data)
	if (!ix.sanity.IsLocalEffectActive("squelch_steps")) then return end

	local ent = data.Entity
	if (!IsValid(ent) or ent != LocalPlayer()) then return end

	local path = data.SoundName or data.OriginalSoundName or ""
	if (!isProbablyFootstepPath(path)) then return end

	local pos = data.Pos or data.Origin
	if (!isvector(pos)) then
		pos = ent:GetPos()
	end

	local vol = tonumber(data.Volume)
	if (!isnumber(vol)) then
		vol = 0.78
	end

	playSquelchAt(pos, vol)
	return true
end

local function squelchArmHooks()
	if (!ix.sanity.IsLocalEffectActive("squelch_steps")) then return end
	hook.Remove("PlayerFootstep", HOOK_FOOT)
	hook.Remove("EntityEmitSound", HOOK_EMIT)
	hook.Add("PlayerFootstep", HOOK_FOOT, squelchPlayerFootstep, HOOK_PRIORITY)
	hook.Add("EntityEmitSound", HOOK_EMIT, squelchEmitSound, HOOK_PRIORITY)
end

ix.sanity.HookLocalEffect("squelch_steps", {
	OnEnabled = function()
		lastSquelchAt = -1
		squelchArmHooks()
		--- Re-arm next tick / after init so plugins that register foot hooks on `InitPostEntity` don’t stay “on top”.
		timer.Simple(0, squelchArmHooks)
		timer.Simple(0.15, squelchArmHooks)
	end,
	OnDisabled = function()
		hook.Remove("PlayerFootstep", HOOK_FOOT)
		hook.Remove("EntityEmitSound", HOOK_EMIT)
	end,
})
