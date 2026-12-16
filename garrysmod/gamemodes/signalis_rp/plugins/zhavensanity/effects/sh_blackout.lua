
ix.sanity.Register({
	id = "blackout",
	name = "Blackout",
	category = "Visual",
	order = 1,
})

ix.sanity.Register({
	id = "superblackout",
	name = "Superblackout",
	category = "Visual",
	order = 0,
})

if (!CLIENT) then return end

local HOOK_RSS = "ixSanity.BlackoutRSS"
local HOOK_OVERLAY = "ixSanity.SuperblackoutOverlay"
local HOOK_VGUI = "ixSanity.SuperblackoutVGUI"

local blackoutFade = 0
local superFade = 0
local superFadeFrame = -1

local NOCLIP_ALPHA = 0.40
local FADE_IN = 4.2
local FADE_OUT = 2.6

local function isNoclipLocal()
	local ply = LocalPlayer()

	return IsValid(ply) and ply:GetMoveType() == MOVETYPE_NOCLIP and !ply:InVehicle()
end

local function targetAlphaMul()
	return isNoclipLocal() and NOCLIP_ALPHA or 1
end

local function paintBlack(alpha)
	alpha = math.floor(math.Clamp(tonumber(alpha) or 0, 0, 255))

	if (alpha <= 0) then
		return
	end

	surface.SetDrawColor(0, 0, 0, alpha)
	surface.DrawRect(0, 0, ScrW(), ScrH())
end

local function stepFade(current, want, ft)
	local target = want and 1 or 0
	local rate = want and FADE_IN or FADE_OUT

	return current + (target - current) * math.min(1, ft * rate)
end

local function updateSuperFade()
	local frame = FrameNumber()

	if (superFadeFrame == frame) then
		return
	end

	superFadeFrame = frame
	superFade = stepFade(superFade, ix.sanity.IsLocalEffectActive("superblackout"), FrameTime())
end

local function superStillFading()
	return superFade > 0.004 or ix.sanity.IsLocalEffectActive("superblackout")
end

local function removeSuperHooksIfDone()
	if (superStillFading()) then
		return
	end

	superFade = 0
	hook.Remove("DrawOverlay", HOOK_OVERLAY)
	hook.Remove("PostRenderVGUI", HOOK_VGUI)
end

--- Regular blackout: screenspace only — chat, tab, sanity menu, and HUD stay visible.
--- Max RSS priority so it paints above other sanity post-process.
local function blackoutRSS()
	local want = ix.sanity.IsLocalEffectActive("blackout")

	blackoutFade = stepFade(blackoutFade, want, FrameTime())

	if (blackoutFade <= 0.004 and !want) then
		blackoutFade = 0
		hook.Remove("RenderScreenspaceEffects", HOOK_RSS)
		return
	end

	paintBlack(255 * blackoutFade * targetAlphaMul())
end

--- Superblackout paint (fade stepped once per frame). Overlay covers HUD;
--- PostRenderVGUI covers derma/chat on top of that when fully opaque.
local function superPaint()
	updateSuperFade()

	if (!superStillFading()) then
		removeSuperHooksIfDone()
		return
	end

	paintBlack(255 * superFade * targetAlphaMul())
end

local function ensureBlackoutHook()
	hook.Add("RenderScreenspaceEffects", HOOK_RSS, blackoutRSS, 32767)
end

local function ensureSuperHooks()
	hook.Add("DrawOverlay", HOOK_OVERLAY, superPaint, 32767)
	hook.Add("PostRenderVGUI", HOOK_VGUI, superPaint, 32767)
end

ix.sanity.HookLocalEffect("blackout", {
	OnEnabled = function()
		ensureBlackoutHook()
	end,
	OnDisabled = function()
		ensureBlackoutHook()
	end,
})

ix.sanity.HookLocalEffect("superblackout", {
	OnEnabled = function()
		ensureSuperHooks()
	end,
	OnDisabled = function()
		ensureSuperHooks()
	end,
})
