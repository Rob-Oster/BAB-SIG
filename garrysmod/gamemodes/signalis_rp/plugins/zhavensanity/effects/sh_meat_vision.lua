
ix.sanity.Register({
	id = "meat_vision",
	name = "Meat vision",
	category = "Visual",
	order = 10,
})

if (!CLIENT) then return end

local HAS_OVERRIDE_MATERIAL = isfunction(render.OverrideMaterial)
local HAS_WORLD_MATERIAL = isfunction(render.WorldMaterialOverride)

local matModel
local matWorld
local matWorldTried = false

local frameArmed = false

local PATH_WIND = "atmosphere/light_wind_whistle_loop.wav"
local PATH_RUMBLE = "atmosphere/distant_rumble.mp3"
local PATH_HEAD = "nest/head_open.wav"
local TIMER_RUMBLE = "ixSanity.MeatVisionRumbleLoop"
local TIMER_WIND = "ixSanity.MeatVisionWindLoop"
local TIMER_HEAD = "ixSanity.MeatVisionNestHead"

local SOUND_ON = "ui/critical_event_1.wav"
local SOUND_OFF = "ui/menu_horror01.wav"

local windPatch
local rumblePatch

--- While fading out to black, meat materials must stay on (`IsLocalEffectActive` is already false).
local meatMatHold = false
local meatBlinkCleaned = true

local function meatVisionMatApplied()
	return ix.sanity.IsLocalEffectActive("meat_vision") or meatMatHold
end

--- One-shot 3D-ish cue from a random bearing relative to the player's view.
local function playPositionalAmbient(path)
	if (!ix.sanity.IsLocalEffectActive("meat_vision")) then return end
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

local function playEnableCue()
	surface.PlaySound(SOUND_ON)
end

local function playDisableCue()
	surface.PlaySound(SOUND_OFF)
end

local function stopMeatAudio()
	timer.Remove(TIMER_RUMBLE)
	timer.Remove(TIMER_WIND)
	timer.Remove(TIMER_HEAD)
	if (windPatch) then
		windPatch:Stop()
		windPatch = nil
	end
	if (rumblePatch) then
		rumblePatch:Stop()
		rumblePatch = nil
	end
end

local function startMeatAudio()
	if (!ix.sanity.IsLocalEffectActive("meat_vision")) then
		return
	end

	stopMeatAudio()

	local ply = LocalPlayer()
	if (!IsValid(ply)) then
		return
	end

	windPatch = CreateSound(ply, PATH_WIND)
	if (windPatch) then
		windPatch:SetSoundLevel(65)
	end

	local function replayWind()
		if (!ix.sanity.IsLocalEffectActive("meat_vision")) then
			timer.Remove(TIMER_WIND)
			return
		end

		local p = LocalPlayer()
		if (!IsValid(p)) then
			return
		end

		if (!windPatch) then
			windPatch = CreateSound(p, PATH_WIND)
			if (windPatch) then
				windPatch:SetSoundLevel(65)
			end
		end

		if (windPatch) then
			windPatch:Stop()
			windPatch:PlayEx(0.42, 100)
		end
	end

	--- `SoundDuration` on looping ambience is often wrong; cap so we restart before the channel dies.
	local windDur = SoundDuration(PATH_WIND)
	if (!isnumber(windDur) or windDur <= 0.25) then
		windDur = 9
	end
	windDur = math.Clamp(windDur, 3.5, 12)

	replayWind()
	timer.Create(TIMER_WIND, windDur * 0.96, 0, replayWind)

	rumblePatch = CreateSound(ply, PATH_RUMBLE)
	if (rumblePatch) then
		rumblePatch:SetSoundLevel(70)
	end

	local function replayRumble()
		if (!ix.sanity.IsLocalEffectActive("meat_vision")) then
			timer.Remove(TIMER_RUMBLE)
			return
		end
		local p = LocalPlayer()
		if (!IsValid(p) or !rumblePatch) then
			return
		end
		rumblePatch:Stop()
		rumblePatch:PlayEx(0.32, 100)
	end

	local dur = SoundDuration(PATH_RUMBLE)
	if (!isnumber(dur) or dur <= 0.25) then
		dur = 12
	end
	replayRumble()
	timer.Create(TIMER_RUMBLE, dur * 0.99, 0, replayRumble)

	local function playHeadNestOnce()
		playPositionalAmbient(PATH_HEAD)
	end

	local function scheduleNestHeadSound()
		if (!ix.sanity.IsLocalEffectActive("meat_vision")) then
			timer.Remove(TIMER_HEAD)
			return
		end

		local delay = math.random(4, 42) / 10
		timer.Create(TIMER_HEAD, delay, 1, function()
			playHeadNestOnce()
			scheduleNestHeadSound()
		end)
	end

	timer.Simple(0.06, playHeadNestOnce)
	scheduleNestHeadSound()
end

local function getModelMat()
	if (matModel and !matModel:IsError()) then
		return matModel
	end

	local ok, m = pcall(CreateMaterial, "ixsanity_meat_vlit", "VertexLitGeneric", {
		["$basetexture"] = "models/flesh",
		["$model"] = "1",
		["$receiveflashlight"] = "0",
		["$phong"] = "0",
		["$rimlight"] = "0",
		["$halflambert"] = "1",
	})

	if (ok and m and !m:IsError()) then
		matModel = m
		return matModel
	end

	matModel = Material("models/flesh")
	if (matModel:IsError()) then
		matModel = Material("models/props_c17/furnituremattress001a")
	end
	return matModel
end

local function getWorldMat()
	if (matWorldTried) then
		return matWorld
	end
	matWorldTried = true

	local function tryCreate(shader, name, keyvals)
		local ok, m = pcall(CreateMaterial, name, shader, keyvals)
		if (ok and m and !m:IsError()) then
			return m
		end
		return nil
	end

	matWorld = tryCreate("LightmappedGeneric", "ixsanity_meat_bsp_lm", {
		["$basetexture"] = "models/flesh",
		["$nodecal"] = "1",
		["$receiveflashlight"] = "0",
		["$halflambert"] = "1",
	}) or tryCreate("LightmappedGeneric", "ixsanity_meat_bsp_lm2", {
		["$basetexture"] = "models/flesh",
		["$receiveflashlight"] = "0",
	})

	if (!matWorld or matWorld:IsError()) then
		matWorld = tryCreate("UnlitGeneric", "ixsanity_meat_bsp_unlit", {
			["$basetexture"] = "models/flesh",
			["$vertexcolor"] = "1",
			["$receiveflashlight"] = "0",
		})
	end

	if (!matWorld or matWorld:IsError()) then
		matWorld = getModelMat()
	end

	return matWorld
end

local function clearAll()
	if (HAS_OVERRIDE_MATERIAL) then
		render.OverrideMaterial()
	end
	if (HAS_WORLD_MATERIAL) then
		render.WorldMaterialOverride()
	end
	render.ModelMaterialOverride()
end

local function beginOverride()
	if (!meatVisionMatApplied() or frameArmed) then return end
	local m = getModelMat()
	if (!m or m:IsError()) then return end
	frameArmed = true
	render.OverrideMaterial(m)
end

local function endOverride()
	if (!frameArmed) then return end
	frameArmed = false
	render.OverrideMaterial()
end

local function applyWorldOverride()
	if (!meatVisionMatApplied() or !HAS_WORLD_MATERIAL) then return end
	local m = getWorldMat()
	if (!m or m:IsError()) then return end
	render.WorldMaterialOverride(m)
end

local function clearWorldOverride()
	if (!HAS_WORLD_MATERIAL) then return end
	render.WorldMaterialOverride()
end

local function pushModelsOnly()
	if (!meatVisionMatApplied()) then return end
	local m = getModelMat()
	if (!m or m:IsError()) then return end
	render.ModelMaterialOverride(m)
end

local function popModelsOnly()
	render.ModelMaterialOverride()
end

--- Right before main world opaque pass (RenderScene is too early; override can expire before DrawWorld).
local function preOpaqueWorldThenModels()
	applyWorldOverride()
	pushModelsOnly()
end

local function preTranslucentWorldThenModels()
	applyWorldOverride()
	pushModelsOnly()
end

local function postTranslucentModelsThenClearWorld()
	popModelsOnly()
	clearWorldOverride()
end

local function meatVisionStripRenderHooks()
	hook.Remove("PreDrawSkyBox", "ixSanity.MeatVisionBeginSky")
	hook.Remove("PreDrawOpaqueRenderables", "ixSanity.MeatVisionBeginO")
	hook.Remove("PostDrawTranslucentRenderables", "ixSanity.MeatVisionEnd")
	hook.Remove("RenderScene", "ixSanity.MeatVisionRS")
	hook.Remove("NeedsDepthPass", "ixSanity.MeatVisionDepth")
	hook.Remove("SetupWorldFog", "ixSanity.MeatVisionFog")
	hook.Remove("PreDrawSkyBox", "ixSanity.MeatVisionPreSky")
	hook.Remove("PostDrawSkyBox", "ixSanity.MeatVisionPostSky")
	hook.Remove("PostDraw2DSkyBox", "ixSanity.MeatVisionPost2DSky")
	hook.Remove("PreDrawTranslucentRenderables", "ixSanity.MeatVisionPreTrans")
	hook.Remove("PostDrawTranslucentRenderables", "ixSanity.MeatVisionPostTrans")
	hook.Remove("PreDrawOpaqueRenderables", "ixSanity.MeatVisionPreO")
	hook.Remove("PostDrawOpaqueRenderables", "ixSanity.MeatVisionPostO")
	hook.Remove("PreDrawTranslucentRenderables", "ixSanity.MeatVisionPreT")
	hook.Remove("PostDrawTranslucentRenderables", "ixSanity.MeatVisionPostT")
end

--- Fullscreen fade-to-black “blink” when meat vision ends (eyes shut → open).
local HOOK_BLINK = "ixSanity.MeatVisionBlink"
local HOOK_BLINK_SS = "ixSanity.MeatVisionBlinkSS"
local meatBlinkStart
--- One compute per frame; both `RenderScreenspaceEffects` and `DrawOverlay` share alpha (covers 3D as soon as the scene is done, before late overlay).
local meatBlinkFrameComputed = -1
local meatBlinkAlphaThisFrame

local function meatVisionBlinkRemoveBlinkHooks()
	hook.Remove("DrawOverlay", HOOK_BLINK)
	hook.Remove("RenderScreenspaceEffects", HOOK_BLINK_SS)
end

local function meatVisionCleanupUnderBlack()
	if (meatBlinkCleaned) then return end
	meatBlinkCleaned = true
	meatMatHold = false
	meatVisionStripRenderHooks()
	frameArmed = false
	clearAll()
	stopMeatAudio()
	playDisableCue()
end

--- Fade-in must be short so the first post-3D composite is already dark if BSP flashes for a frame.
local BLINK_T = 0.58
local BLINK_FADE_IN = 0.038
--- Strip meat hooks once black is essentially opaque (after fast fade-in).
local BLINK_CLEANUP_AT = 0.048

local function meatVisionBlinkCompute()
	if (meatBlinkFrameComputed == FrameNumber()) then
		return
	end
	meatBlinkFrameComputed = FrameNumber()
	meatBlinkAlphaThisFrame = nil

	if (!meatBlinkStart) then
		return
	end

	local e = CurTime() - meatBlinkStart
	if (e >= BLINK_T) then
		if (!meatBlinkCleaned) then
			meatVisionCleanupUnderBlack()
		end
		meatVisionBlinkRemoveBlinkHooks()
		meatBlinkStart = nil
		return
	end

	if (!meatBlinkCleaned and e >= BLINK_CLEANUP_AT) then
		meatVisionCleanupUnderBlack()
	end

	local a
	if (e < BLINK_FADE_IN) then
		--- Floor so the first `RenderScreenspaceEffects` / overlay samples are never fully transparent while the ramp is near zero.
		a = math.min(255, math.max((e / BLINK_FADE_IN) * 255, 38))
	elseif (e < 0.30) then
		a = 255
	else
		a = 255 * (1 - (e - 0.30) / (BLINK_T - 0.30))
	end

	meatBlinkAlphaThisFrame = math.Clamp(math.floor(a), 0, 255)
end

local function meatVisionBlinkDrawShared()
	meatVisionBlinkCompute()
	if (meatBlinkAlphaThisFrame == nil or meatBlinkAlphaThisFrame <= 0) then
		return
	end

	if (isfunction(draw.NoTexture)) then
		draw.NoTexture()
	end

	surface.SetDrawColor(0, 0, 0, meatBlinkAlphaThisFrame)
	surface.DrawRect(0, 0, ScrW(), ScrH())
end

local function meatVisionBlinkRSS()
	meatVisionBlinkDrawShared()
end

local function meatVisionBlinkOverlay()
	meatVisionBlinkDrawShared()
end

local function meatVisionStartEndBlink()
	meatVisionBlinkRemoveBlinkHooks()
	meatBlinkFrameComputed = -1
	meatBlinkStart = CurTime()
	--- Screenspace: blacks out the rendered view immediately after 3D (before default HUD in many setups).
	hook.Add("RenderScreenspaceEffects", HOOK_BLINK_SS, meatVisionBlinkRSS, 32767)
	--- Overlay: same curve on top so the black also sits above most HUD / VGUI.
	hook.Add("DrawOverlay", HOOK_BLINK, meatVisionBlinkOverlay, 32767)
end

ix.sanity.HookLocalEffect("meat_vision", {
	OnEnabled = function()
		meatVisionBlinkRemoveBlinkHooks()
		meatBlinkStart = nil
		meatBlinkFrameComputed = -1

		--- Re-enabled during an end blink: drop hold + hooks without playing the “off” cue.
		if (meatMatHold or !meatBlinkCleaned) then
			meatMatHold = false
			meatBlinkCleaned = true
			meatVisionStripRenderHooks()
			frameArmed = false
			clearAll()
			stopMeatAudio()
		end

		playEnableCue()

		timer.Simple(0, function()
			if (ix.sanity.IsLocalEffectActive("meat_vision")) then
				startMeatAudio()
			end
		end)

		if (HAS_OVERRIDE_MATERIAL) then
			hook.Add("PreDrawSkyBox", "ixSanity.MeatVisionBeginSky", beginOverride)
			hook.Add("PreDrawOpaqueRenderables", "ixSanity.MeatVisionBeginO", beginOverride)
			hook.Add("PostDrawTranslucentRenderables", "ixSanity.MeatVisionEnd", endOverride)
		elseif (HAS_WORLD_MATERIAL) then
			--- Re-apply before every world-related draw block (see wiki Render_Order: RenderScene is before DrawWorld).
			hook.Add("RenderScene", "ixSanity.MeatVisionRS", applyWorldOverride)
			hook.Add("NeedsDepthPass", "ixSanity.MeatVisionDepth", applyWorldOverride)
			hook.Add("SetupWorldFog", "ixSanity.MeatVisionFog", applyWorldOverride)
			hook.Add("PreDrawSkyBox", "ixSanity.MeatVisionPreSky", applyWorldOverride)
			hook.Add("PostDrawSkyBox", "ixSanity.MeatVisionPostSky", applyWorldOverride)
			hook.Add("PostDraw2DSkyBox", "ixSanity.MeatVisionPost2DSky", applyWorldOverride)
			hook.Add("PreDrawOpaqueRenderables", "ixSanity.MeatVisionPreO", preOpaqueWorldThenModels)
			hook.Add("PostDrawOpaqueRenderables", "ixSanity.MeatVisionPostO", popModelsOnly)
			hook.Add("PreDrawTranslucentRenderables", "ixSanity.MeatVisionPreTrans", preTranslucentWorldThenModels)
			hook.Add("PostDrawTranslucentRenderables", "ixSanity.MeatVisionPostTrans", postTranslucentModelsThenClearWorld)
		else
			hook.Add("PreDrawOpaqueRenderables", "ixSanity.MeatVisionPreO", pushModelsOnly)
			hook.Add("PostDrawOpaqueRenderables", "ixSanity.MeatVisionPostO", popModelsOnly)
			hook.Add("PreDrawTranslucentRenderables", "ixSanity.MeatVisionPreT", pushModelsOnly)
			hook.Add("PostDrawTranslucentRenderables", "ixSanity.MeatVisionPostT", popModelsOnly)
		end
	end,
	OnDisabled = function()
		stopMeatAudio()
		--- Avoid `beginOverride` skipping a whole frame while `frameArmed` is stuck true.
		frameArmed = false

		meatMatHold = true
		meatBlinkCleaned = false
		meatVisionStartEndBlink()
	end,
})
