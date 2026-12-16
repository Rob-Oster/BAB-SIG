
ix.sanity.Register({
	id = "tunnel_vision",
	name = "Tunnel vision",
	category = "Visual",
	order = 11,
})

if (!CLIENT) then return end

local HOOK_PP = "ixSanity.TunnelVisionPP"

local vigMat

local tunTunnelMoveSm = 0
local tunTunnelTurnSm = 0
local tunTunnelBlendSm = 0
local tunLastEyeYaw
local tunLastEyePitch
local tunLastEyeTime

--- 0..1 fades in/out so the tunnel does not pop; hook stays alive until fade completes after disable.
local tunFadePresence = 0

local function tunnelVisionResetSmoothing()
	tunTunnelMoveSm = 0
	tunTunnelTurnSm = 0
	tunTunnelBlendSm = 0
	tunLastEyeYaw = nil
	tunLastEyePitch = nil
	tunLastEyeTime = nil
end

local function getTunnelVignetteMat()
	if (vigMat and !vigMat:IsError()) then
		return vigMat
	end
	if (ix and ix.util and isfunction(ix.util.GetMaterial)) then
		vigMat = ix.util.GetMaterial("helix/gui/vignette.png")
	else
		vigMat = Material("helix/gui/vignette.png")
	end
	return vigMat
end

local function tunnelVisionTurnRaw()
	local ply = LocalPlayer()
	if (!IsValid(ply)) then
		return 0
	end

	local e = ply:EyeAngles()
	local ct = CurTime()

	if (tunLastEyeTime == nil) then
		tunLastEyeYaw = e.y
		tunLastEyePitch = e.p
		tunLastEyeTime = ct
		return 0
	end

	local dt = math.max(ct - tunLastEyeTime, 0.00012)
	tunLastEyeTime = ct

	local dy = math.abs(math.AngleDifference(e.y, tunLastEyeYaw))
	local dp = math.abs(math.AngleDifference(e.p, tunLastEyePitch))
	tunLastEyeYaw = e.y
	tunLastEyePitch = e.p

	local dps = (dy + dp * 0.5) / dt
	return math.Clamp(dps / 480, 0, 1)
end

local function tunnelVisionUpdateOvalTunnel(ft, moveNorm)
	ft = math.Clamp(tonumber(ft) or 0, 0, 0.1)
	moveNorm = math.Clamp(tonumber(moveNorm) or 0, 0, 1)

	local turnRaw = tunnelVisionTurnRaw()
	local rateMove = 4.8
	local rateTurn = 11
	local rateBlend = 5.2

	tunTunnelMoveSm = tunTunnelMoveSm + (moveNorm - tunTunnelMoveSm) * math.min(1, ft * rateMove)
	tunTunnelTurnSm = tunTunnelTurnSm + (turnRaw - tunTunnelTurnSm) * math.min(1, ft * rateTurn)

	local target = math.Clamp(
		tunTunnelMoveSm * 0.62 + tunTunnelTurnSm * 0.78 + tunTunnelMoveSm * tunTunnelTurnSm * 0.18,
		0,
		1
	)
	tunTunnelBlendSm = tunTunnelBlendSm + (target - tunTunnelBlendSm) * math.min(1, ft * rateBlend)
end

local function tunnelVisionDrawEllipseRingCircleOuter(cx, cy, rxIn, ryIn, rOutCirc, r, g, b, a, segs)
	if (a <= 2) then return end
	if (rOutCirc <= math.max(rxIn, ryIn) + 0.75) then return end

	segs = math.floor(math.Clamp(segs, 16, 64))

	if (isfunction(draw.NoTexture)) then
		draw.NoTexture()
	end

	surface.SetDrawColor(r, g, b, a)

	for i = 0, (segs - 1) do
		local a0 = (i / segs) * math.pi * 2
		local a1 = ((i + 1) / segs) * math.pi * 2
		local c0, s0 = math.cos(a0), math.sin(a0)
		local c1, s1 = math.cos(a1), math.sin(a1)

		surface.DrawPoly({
			{ x = cx + rOutCirc * c0, y = cy + rOutCirc * s0, u = 0, v = 0 },
			{ x = cx + rOutCirc * c1, y = cy + rOutCirc * s1, u = 0, v = 0 },
			{ x = cx + rxIn * c1, y = cy + ryIn * s1, u = 0, v = 0 },
			{ x = cx + rxIn * c0, y = cy + ryIn * s0, u = 0, v = 0 },
		})
	end
end

local function tunnelVisionDraw(stress, presence)
	presence = math.Clamp(tonumber(presence) or 0, 0, 1)
	if (presence <= 0.002) then return end

	stress = math.Clamp(tonumber(stress) or 0, 0, 1)

	local w, h = ScrW(), ScrH()
	local cx = w * 0.5
	local cy = h * 0.5
	local uHole = math.pow(math.Clamp(tunTunnelBlendSm, 0, 1), 0.82)

	local kClear = 0.56 + (0.065 - 0.56) * uHole
	local ax = (w * 0.5) * kClear * 0.92
	local ay = (h * 0.5) * kClear * 0.88

	local rOutBase = math.sqrt(cx * cx + cy * cy) + 16

	--- Opaque ring: `inMulExtra` pushes its inner edge **farther out** (toward the outer circle) before clamp.
	local layers = {
		{ inMul = 1.000, outMul = 1.000, aMul = 0.55, opaque = false, segs = 56 },
		{ inMul = 0.965, outMul = 1.018, aMul = 0.44, opaque = false, segs = 48 },
		{ inMul = 1.235, inMulExtra = 4, outMul = 1.000, aMul = 0.58, opaque = true, segs = 52 },
	}

	local baseA = (22 + uHole * 200) * presence
	local rCol, gCol, bCol = 10, 3, 4

	local rout = rOutBase
	for i = 1, #layers do
		local L = layers[i]
		local a
		if (L.opaque) then
			a = math.floor(math.Clamp(255 * presence, 0, 255))
		else
			a = math.floor(math.Clamp(baseA * L.aMul, 0, 255))
		end

		local inExtra = tonumber(L.inMulExtra) or 1
		local rix = math.min(ax * L.inMul * inExtra, rout * L.outMul - 8)
		local riy = math.min(ay * L.inMul * inExtra, rout * L.outMul - 8)

		if (a > 3 and uHole * presence > 0.002) then
			tunnelVisionDrawEllipseRingCircleOuter(
				cx,
				cy,
				rix,
				riy,
				rout * L.outMul,
				rCol,
				gCol,
				bCol,
				a,
				L.segs
			)
		end
	end

	local m = getTunnelVignetteMat()
	if (m and !m:IsError()) then
		local tintA = math.floor(math.Clamp((14 + uHole * 120 + stress * 35) * presence, 0, 210))
		local half = 0.5 + uHole * 0.22
		surface.SetMaterial(m)
		surface.SetDrawColor(22, 6, 6, tintA)
		surface.DrawTexturedRectUV(0, 0, w, h, 0.5 - half, 0.5 - half, 0.5 + half, 0.5 + half)
	end
end

local function tunnelVisionRenderPP()
	local want = ix.sanity.IsLocalEffectActive("tunnel_vision")
	local ft = FrameTime()
	local target = want and 1 or 0
	tunFadePresence = tunFadePresence + (target - tunFadePresence) * math.min(1, ft * (want and 3.6 or 2.85))

	if (tunFadePresence <= 0.004 and !want) then
		hook.Remove("RenderScreenspaceEffects", HOOK_PP)
		tunnelVisionResetSmoothing()
		tunFadePresence = 0
		return
	end

	if (!isfunction(ix.sanity.MovementStress)) then
		tunnelVisionDraw(0, tunFadePresence)
		return
	end

	local norm, stress = ix.sanity.MovementStress()
	tunnelVisionUpdateOvalTunnel(ft, norm)
	tunnelVisionDraw(stress, tunFadePresence)
end

ix.sanity.HookLocalEffect("tunnel_vision", {
	OnEnabled = function()
		tunnelVisionResetSmoothing()
		hook.Add("RenderScreenspaceEffects", HOOK_PP, tunnelVisionRenderPP, 20)
	end,
	OnDisabled = function()
		--- Fade out in `tunnelVisionRenderPP`; do not remove hook here.
	end,
})
