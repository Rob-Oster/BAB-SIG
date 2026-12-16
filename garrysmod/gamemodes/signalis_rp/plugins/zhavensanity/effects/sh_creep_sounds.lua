
ix.sanity.Register({
	id = "creep_sounds",
	name = "Creep sounds",
	category = "Audio",
	order = 31,
})

if (!CLIENT) then return end

local CREEP_SOUNDS = {
	"ambient/voices/squeal1.wav",
	"ambient/materials/creaking.wav",
	"ambient/materials/metal4.wav",
	"ambient/outro/thunder01.wav",
	"ambient/outro/messagepacket01.wav",
	"pup/stab.wav",
	"pup/mercury.wav",
	"whezzer/poison_pod_gas_00.wav",
}

local TIMER_CREEP = "ixSanity.CreepSoundsAmbient"

local function playPositionalCreep(path)
	if (!ix.sanity.IsLocalEffectActive("creep_sounds")) then return end
	if (!isstring(path) or path == "") then return end

	local p = LocalPlayer()
	if (!IsValid(p)) then return end

	local la = p:EyeAngles()
	local a = Angle(
		math.Clamp(la.p + math.random(-55, 55), -85, 85),
		la.y + math.random(-175, 175),
		0
	)
	local dir = a:Forward()
	local dist = math.random(48, 520)
	local pos = p:EyePos() + dir * dist
	local vol = math.random(1, 50) / 100
	local level = math.random(55, 82)
	local pitch = math.random(96, 104)

	if (isfunction(sound.Play)) then
		sound.Play(path, pos, level, pitch, vol)
	else
		p:EmitSound(path, level, pitch, vol)
	end
end

local function stopCreepAudio()
	timer.Remove(TIMER_CREEP)
end

local function playCreepAmbientOnce()
	local path = CREEP_SOUNDS[math.random(1, #CREEP_SOUNDS)]
	playPositionalCreep(path)
end

local function scheduleCreepAmbientSound()
	if (!ix.sanity.IsLocalEffectActive("creep_sounds")) then
		timer.Remove(TIMER_CREEP)
		return
	end

	local delay = math.random(5, 50) / 10
	timer.Create(TIMER_CREEP, delay, 1, function()
		playCreepAmbientOnce()
		scheduleCreepAmbientSound()
	end)
end

local function startCreepAudio()
	if (!ix.sanity.IsLocalEffectActive("creep_sounds")) then return end
	stopCreepAudio()
	timer.Simple(0.18, playCreepAmbientOnce)
	scheduleCreepAmbientSound()
end

ix.sanity.HookLocalEffect("creep_sounds", {
	OnEnabled = function()
		timer.Simple(0, function()
			if (ix.sanity.IsLocalEffectActive("creep_sounds")) then
				startCreepAudio()
			end
		end)
	end,
	OnDisabled = function()
		stopCreepAudio()
	end,
})
