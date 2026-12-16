--[[
	Signalis main-menu backdrop.
	Layers + eye tracking from Wallpaper Engine 2941139885 (2560x1440).
	CRT pass: vignette, barrel warp, scanlines, blink, random slice glitch.
]]

-- Must exist before any ix.signalisMenuFX.* definitions in this file
-- (cl_backdrop includes before cl_menubar).
ix.signalisMenuFX = ix.signalisMenuFX or {}

local DESIGN_W, DESIGN_H = 2560, 1440
-- CRT barrel strength (applied to the full RT — eye + chrome together).
local BARREL_K = 0.42
-- Barrel warp grid. PERF: was 56 — revert to 56 if scanlines/pluses stair-step.
local GRID = 32
-- Reused for every barrel vertex (avoids thousands of Vector allocs / frame).
local BARREL_POS = Vector(0, 0, 0)
-- Cached IMeshes for the steady (non-glitch) chromatic passes. Destroy on size/k/grid change.
local BARREL_MESH = {
	w = 0, h = 0, k = -1, grid = 0,
	main = nil, red = nil, blue = nil,
}

local MATS = {}
local RT
local RT_MAT
local RT_NAME = "ixSignalisMenuRT"

local MAT_PATHS = {
	eyewhite = "signalis_menu/eyewhite.png",
	shine = "signalis_menu/shine.png",
	pupil = "signalis_menu/pupil.png",
	glint = "signalis_menu/glint.png",
	whites = "signalis_menu/whites.png",
	face = "signalis_menu/face.png",
	hair = "signalis_menu/hair.png",
	preview = "signalis_menu/preview.jpg",
}

local function GetMat(key)
	if (MATS[key] and !MATS[key]:IsError()) then
		return MATS[key]
	end

	local path = MAT_PATHS[key]

	if (!path) then
		return nil
	end

	local mat = Material(path, "smooth noclamp")

	if (mat and !mat:IsError()) then
		MATS[key] = mat
		return mat
	end

	return nil
end

local STATIC = {
	{
		mat = "eyewhite",
		ox = 1270.24902, oy = 848.08258,
		sizeW = 640, sizeH = 640,
		scaleX = 3.06989, scaleY = 3.50123,
		alpha = 1,
	},
	{
		mat = "shine",
		ox = 1289.82983, oy = 583.53204,
		sizeW = 431, sizeH = 173,
		scaleX = 3.14445, scaleY = 3.14445,
		alpha = 1,
	},
}

local TRACKED = {
	{
		mat = "pupil",
		ox = 1270.24878, oy = 789.05658,
		sizeW = 194, sizeH = 194,
		scaleX = 3.25786, scaleY = 3.25786,
		alpha = 1,
		-- Keep throw inside the visible socket (down tighter than up).
		maxDistance = 170,
		maxDistanceY = 150,
		maxDistanceDown = 95,
		maxDistanceUp = 120,
	},
	-- Specular glints: locked to pupil rest-offset so they ride the iris.
	{
		mat = "glint",
		ox = 1289.20874, oy = 715.20007,
		sizeW = 34, sizeH = 33,
		scaleX = 2.73667, scaleY = 2.73667,
		alpha = 0.58,
		followPupil = true,
		specular = 10,
	},
	{
		mat = "glint",
		ox = 1286.63318, oy = 743.53003,
		sizeW = 34, sizeH = 33,
		scaleX = 1.43257, scaleY = 1.43257,
		alpha = 0.58,
		followPupil = true,
		specular = 7,
	},
	{
		mat = "whites",
		ox = 1428.08875, oy = 901.56940,
		sizeW = 37, sizeH = 37,
		scaleX = 3.90930, scaleY = 1.93850,
		alpha = 1,
		maxDistance = 160,
		maxDistanceY = 130,
		maxDistanceDown = 80,
		maxDistanceUp = 105,
		angle = 0.48586,
	},
}

local FACE = {
	mat = "face",
	ox = 1280, oy = 720,
	sizeW = 2560, sizeH = 1440,
	scaleX = 1, scaleY = 1,
	alpha = 1,
}

local HAIR = {
	mat = "hair",
	ox = 1302.82727, oy = 608.74969,
	sizeW = 1024, sizeH = 1024,
	scaleX = 3.75606, scaleY = 3.25660,
	alpha = 1,
}

local function EnsureRT(width, height)
	width = math.max(64, math.floor(width))
	height = math.max(64, math.floor(height))

	if (RT and RT:Width() == width and RT:Height() == height and RT_MAT) then
		return RT, RT_MAT
	end

	RT = GetRenderTargetEx(
		RT_NAME .. width .. "x" .. height,
		width,
		height,
		RT_SIZE_NO_CHANGE,
		MATERIAL_RT_DEPTH_NONE,
		bit.bor(4, 8),
		0,
		IMAGE_FORMAT_RGBA8888
	)

	RT_MAT = CreateMaterial(RT_NAME .. "Mat" .. width .. "x" .. height, "UnlitGeneric", {
		["$basetexture"] = RT:GetName(),
		["$translucent"] = "1",
		["$vertexalpha"] = "1",
		["$vertexcolor"] = "1",
		["$nolod"] = "1",
		["$ignorez"] = "1",
	})

	return RT, RT_MAT
end

-- Full-bleed CRT: screen stays covered (no void / no mid-edge clip-off).
-- Screen UV → RT sample UV. Zoom keeps corner samples inside the texture.
local function BarrelSampleUV(u, v, k)
	local zoom = 1 + 2 * k
	local x, y = u * 2 - 1, v * 2 - 1
	local r2 = x * x + y * y
	local f = 1 + k * r2

	return x * f / zoom * 0.5 + 0.5, y * f / zoom * 0.5 + 0.5
end

local function DestroyBarrelMeshes()
	if (BARREL_MESH.main) then BARREL_MESH.main:Destroy() end
	if (BARREL_MESH.red) then BARREL_MESH.red:Destroy() end
	if (BARREL_MESH.blue) then BARREL_MESH.blue:Destroy() end

	BARREL_MESH.main, BARREL_MESH.red, BARREL_MESH.blue = nil, nil, nil
	BARREL_MESH.w, BARREL_MESH.h, BARREL_MESH.k, BARREL_MESH.grid = 0, 0, -1, 0
end

local function BarrelCorner(width, height, k, uvOffX, uvOffY, bands, u, v)
	local tu, tv = BarrelSampleUV(u, v, k)
	tu, tv = tu + uvOffX, tv + uvOffY

	if (bands) then
		for i = 1, #bands do
			local band = bands[i]

			if (v >= band.y and v <= band.y + band.h) then
				tu = tu + (band.offset or 0)
				break
			end
		end
	end

	return width * u, height * v, tu, tv
end

local function BarrelEmitVert(x, y, u, v, cr, cg, cb, ca)
	BARREL_POS.x = x
	BARREL_POS.y = y
	BARREL_POS.z = 0
	mesh.Position(BARREL_POS)
	mesh.TexCoord(0, u, v)
	mesh.Color(cr, cg, cb, ca)
	mesh.AdvanceVertex()
end

-- Build a static barrel quad grid (no glitch UV offsets). PERF: undo DestroyBarrelMeshes + DrawBarrelPassDynamic-only if needed.
local function BuildBarrelIMesh(width, height, k, uvOffX, cr, cg, cb, ca)
	local obj = Mesh()

	mesh.Begin(obj, MATERIAL_QUADS, GRID * GRID)

	for gy = 0, GRID - 1 do
		for gx = 0, GRID - 1 do
			local u0, v0 = gx / GRID, gy / GRID
			local u1, v1 = (gx + 1) / GRID, (gy + 1) / GRID

			local x00, y00, u00, v00 = BarrelCorner(width, height, k, uvOffX, 0, nil, u0, v0)
			local x10, y10, u10, v10 = BarrelCorner(width, height, k, uvOffX, 0, nil, u1, v0)
			local x11, y11, u11, v11 = BarrelCorner(width, height, k, uvOffX, 0, nil, u1, v1)
			local x01, y01, u01, v01 = BarrelCorner(width, height, k, uvOffX, 0, nil, u0, v1)

			BarrelEmitVert(x00, y00, u00, v00, cr, cg, cb, ca)
			BarrelEmitVert(x10, y10, u10, v10, cr, cg, cb, ca)
			BarrelEmitVert(x11, y11, u11, v11, cr, cg, cb, ca)
			BarrelEmitVert(x01, y01, u01, v01, cr, cg, cb, ca)
		end
	end

	mesh.End()

	return obj
end

local function EnsureBarrelMeshes(width, height, k, chromaPx)
	if (BARREL_MESH.main
		and BARREL_MESH.w == width
		and BARREL_MESH.h == height
		and BARREL_MESH.k == k
		and BARREL_MESH.grid == GRID
		and BARREL_MESH.chromaPx == chromaPx) then
		return BARREL_MESH.main, BARREL_MESH.red, BARREL_MESH.blue
	end

	DestroyBarrelMeshes()

	local ox = chromaPx / math.max(width, 1)

	BARREL_MESH.main = BuildBarrelIMesh(width, height, k, 0, 255, 255, 255, 255)
	BARREL_MESH.red = BuildBarrelIMesh(width, height, k, -ox, 255, 45, 45, 42)
	BARREL_MESH.blue = BuildBarrelIMesh(width, height, k, ox, 45, 90, 255, 36)
	BARREL_MESH.w, BARREL_MESH.h, BARREL_MESH.k = width, height, k
	BARREL_MESH.grid = GRID
	BARREL_MESH.chromaPx = chromaPx

	return BARREL_MESH.main, BARREL_MESH.red, BARREL_MESH.blue
end

local function DrawBarrelPassDynamic(rtMat, width, height, k, uvOffX, uvOffY, cr, cg, cb, ca, bands)
	uvOffX, uvOffY = uvOffX or 0, uvOffY or 0

	render.SetMaterial(rtMat)
	mesh.Begin(MATERIAL_QUADS, GRID * GRID)

	for gy = 0, GRID - 1 do
		for gx = 0, GRID - 1 do
			local u0, v0 = gx / GRID, gy / GRID
			local u1, v1 = (gx + 1) / GRID, (gy + 1) / GRID

			local x00, y00, u00, v00 = BarrelCorner(width, height, k, uvOffX, uvOffY, bands, u0, v0)
			local x10, y10, u10, v10 = BarrelCorner(width, height, k, uvOffX, uvOffY, bands, u1, v0)
			local x11, y11, u11, v11 = BarrelCorner(width, height, k, uvOffX, uvOffY, bands, u1, v1)
			local x01, y01, u01, v01 = BarrelCorner(width, height, k, uvOffX, uvOffY, bands, u0, v1)

			BarrelEmitVert(x00, y00, u00, v00, cr, cg, cb, ca)
			BarrelEmitVert(x10, y10, u10, v10, cr, cg, cb, ca)
			BarrelEmitVert(x11, y11, u11, v11, cr, cg, cb, ca)
			BarrelEmitVert(x01, y01, u01, v01, cr, cg, cb, ca)
		end
	end

	mesh.End()
end

-- CRT scanline plate in havens_contentpack (1024x768, 6px period). Baked flat into the RT so barrel bends it.
local SCAN_MAT
local SCAN_TEX_W = 1024
local SCAN_TEX_H = 768

function ix.signalisMenuFX.EnsureScanlineMaterial()
	if (SCAN_MAT and !SCAN_MAT:IsError()) then
		return SCAN_MAT
	end

	-- Same path style as eyewhite/face/etc (png, noclamp so UV tiles).
	local mat = Material("signalis_menu/scanlines.png", "noclamp")

	if (mat and !mat:IsError()) then
		SCAN_MAT = mat
		return SCAN_MAT
	end

	return nil
end

-- One textured blit instead of hundreds of DrawRect lines (1 texel ≈ 1 screen px before barrel).
function ix.signalisMenuFX.PaintScanlines(width, height, phase)
	phase = phase or 0
	local mat = ix.signalisMenuFX.EnsureScanlineMaterial()

	if (mat) then
		local u1 = width / SCAN_TEX_W
		local v0 = -phase / SCAN_TEX_H
		local v1 = (height - phase) / SCAN_TEX_H

		surface.SetMaterial(mat)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRectUV(0, 0, width, height, 0, v0, u1, v1)

		return
	end

	-- Fallback if the contentpack isn't mounted yet.
	surface.SetDrawColor(0, 0, 0, 90)

	for y = 0, height, 3 do
		surface.DrawRect(0, y + phase, width, 1)
	end

	surface.SetDrawColor(0, 0, 0, 40)

	for y = 1, height, 6 do
		surface.DrawRect(0, y + phase, width, 1)
	end
end

local PANEL = {}

function PANEL:Init()
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	self:SetPaintBackgroundEnabled(false)
	-- Keep panel alpha at 255 so the black void always covers Helix while waiting.
	self:SetAlpha(255)

	self.trackX = {}
	self.trackY = {}

	for i = 1, #TRACKED do
		self.trackX[i] = TRACKED[i].ox
		self.trackY[i] = TRACKED[i].oy
	end

	self.scanPhase = 0
	self.blinkAmount = 0
	self.nextBlink = CurTime() + math.Rand(2.5, 5.5)
	self.blinkPhase = 0
	self.glitchUntil = 0
	self.glitchBands = {}
	self.nextGlitch = CurTime() + math.Rand(1.5, 4)

	-- Reveal: black until mats ready → mouse move while GMod focused → 1s fade in.
	self.revealMatsReady = false
	self.revealArmed = false
	self.revealFading = false
	self.revealDone = false
	self.revealAlpha = 0
	self.matsWaitStart = nil
	self.lastMouseX, self.lastMouseY = gui.MousePos()
	self.hadMouseSample = false
end

function PANEL:AreSceneMaterialsReady()
	-- Face alone shows "LSTR with no eye"; require the iris stack too.
	return GetMat("face") and GetMat("eyewhite") and GetMat("pupil") and GetMat("hair")
end

function PANEL:ApplyRevealAlpha(alpha)
	alpha = math.Clamp(alpha, 0, 255)
	self.revealAlpha = alpha

	ix.signalisMenuFX = ix.signalisMenuFX or {}
	ix.signalisMenuFX.revealAlpha = alpha
	ix.signalisMenuFX.revealed = alpha >= 255
	ix.signalisMenuFX.barrelK = BARREL_K

	-- Hit proxies stay interactive only once mostly visible.
	local menu = self:GetParent()

	if (IsValid(menu) and IsValid(menu.signalisBar) and !menu.signalisBar._hiddenForSubmenu) then
		menu.signalisBar:SetMouseInputEnabled(alpha > 200)
	end
end

function PANEL:UpdateReveal(ft)
	if (self.revealDone) then
		self:ApplyRevealAlpha(255)
		return
	end

	if (!self.revealMatsReady) then
		self.matsWaitStart = self.matsWaitStart or CurTime()
		self.revealMatsReady = self:AreSceneMaterialsReady() and true or false

		-- Soft fallback if a texture fails to mount (e.g. oversized pupil.png).
		if (!self.revealMatsReady and (CurTime() - self.matsWaitStart) > 6) then
			self.revealMatsReady = true
		end

		-- Keep sampling the cursor so a move while waiting doesn't falsely arm later.
		self.lastMouseX, self.lastMouseY = gui.MousePos()
		self.hadMouseSample = true
		self:ApplyRevealAlpha(0)
		return
	end

	local mx, my = gui.MousePos()
	local focused = !(system.HasFocus) or system.HasFocus()

	if (!self.hadMouseSample) then
		self.lastMouseX, self.lastMouseY = mx, my
		self.hadMouseSample = true
	end

	-- Arm only on a real cursor move while the game window is focused.
	if (!self.revealArmed and focused and (mx != self.lastMouseX or my != self.lastMouseY)) then
		self.revealArmed = true
		self.revealFading = true
		self.revealFadeStart = CurTime()
	end

	self.lastMouseX, self.lastMouseY = mx, my

	if (!self.revealArmed) then
		self:ApplyRevealAlpha(0)
		return
	end

	local fadeDur = 1
	local a = math.Clamp((CurTime() - self.revealFadeStart) / fadeDur, 0, 1)
	self:ApplyRevealAlpha(math.floor(a * 255))

	if (a >= 1) then
		self.revealDone = true
	end
end

function PANEL:GetDesignScale()
	local w, h = self:GetSize()

	if (w <= 0 or h <= 0) then
		w, h = ScrW(), ScrH()
	end

	local scale = math.max(w / DESIGN_W, h / DESIGN_H)
	local drawW, drawH = DESIGN_W * scale, DESIGN_H * scale
	local ox = (w - drawW) * 0.5
	local oy = (h - drawH) * 0.5

	return scale, ox, oy, w, h
end

function PANEL:DesignToScreen(dx, dy)
	local scale, ox, oy = self:GetDesignScale()

	return ox + dx * scale, oy + dy * scale
end

function PANEL:ScreenToDesign(sx, sy)
	local scale, ox, oy = self:GetDesignScale()

	if (scale <= 0) then
		return DESIGN_W * 0.5, DESIGN_H * 0.5
	end

	return (sx - ox) / scale, (sy - oy) / scale
end

function PANEL:UpdateTracking(ft)
	local mx, my = gui.MousePos()
	local cx, cy = self:ScreenToDesign(mx, my)

	-- Control radii: cursor at screen extremes ≈ full look throw (game-like gaze).
	local radiusX = DESIGN_W * 0.34
	local radiusY = DESIGN_H * 0.34
	local pupil = TRACKED[1]

	local lookX = math.Clamp((cx - pupil.ox) / radiusX, -1, 1)
	local lookY = math.Clamp((cy - pupil.oy) / radiusY, -1, 1)
	lookX = lookX * (0.4 + 0.6 * math.abs(lookX))
	lookY = lookY * (0.35 + 0.65 * math.abs(lookY))

	local smooth = math.Clamp(ft * 10, 0, 1)

	for i, layer in ipairs(TRACKED) do
		local softX = self.trackX[i] or layer.ox
		local softY = self.trackY[i] or layer.oy
		local tx, ty

		if (layer.followPupil) then
			-- Ride the pupil: keep WE rest offset + a tiny specular slide.
			local px = self.trackX[1] or pupil.ox
			local py = self.trackY[1] or pupil.oy
			local ox = layer.ox - pupil.ox
			local oy = layer.oy - pupil.oy
			local spec = layer.specular or 0
			tx = px + ox + lookX * spec
			ty = py + oy + lookY * spec
		else
			local maxX = layer.maxDistance or 170
			local maxY = layer.maxDistanceY or maxX

			-- Vertical glance capped so the pupil stays in the socket.
			if (lookY > 0) then
				maxY = layer.maxDistanceDown or (maxY * 0.6)
			elseif (lookY < 0) then
				maxY = layer.maxDistanceUp or (maxY * 0.8)
			end

			tx = layer.ox + lookX * maxX
			ty = layer.oy + lookY * maxY
		end

		self.trackX[i] = Lerp(smooth, softX, tx)
		self.trackY[i] = Lerp(smooth, softY, ty)
	end
end

function PANEL:UpdateBlink(ft)
	local now = CurTime()

	if (self.blinkPhase == 0 and now >= self.nextBlink) then
		self.blinkPhase = 1
		self.blinkClock = 0
		-- Occasional double-blink like the game.
		self.blinkDouble = math.random() < 0.35
	end

	if (self.blinkPhase == 0) then
		self.blinkAmount = Lerp(ft * 12, self.blinkAmount, 0)
		return
	end

	self.blinkClock = (self.blinkClock or 0) + ft
	local t = self.blinkClock

	if (self.blinkPhase == 1) then
		-- Close
		self.blinkAmount = math.Clamp(t / 0.07, 0, 1)

		if (t >= 0.07) then
			self.blinkPhase = 2
			self.blinkClock = 0
		end
	elseif (self.blinkPhase == 2) then
		-- Hold shut briefly
		self.blinkAmount = 1

		if (t >= 0.05) then
			self.blinkPhase = 3
			self.blinkClock = 0
		end
	elseif (self.blinkPhase == 3) then
		-- Open
		self.blinkAmount = 1 - math.Clamp(t / 0.09, 0, 1)

		if (t >= 0.09) then
			if (self.blinkDouble) then
				self.blinkDouble = false
				self.blinkPhase = 1
				self.blinkClock = 0
			else
				self.blinkPhase = 0
				self.blinkAmount = 0
				self.nextBlink = now + math.Rand(2.8, 7.5)
			end
		end
	end
end

function PANEL:RebuildGlitchBands(heavy)
	self.glitchBands = {}
	local count = heavy and math.random(5, 9) or math.random(2, 5)

	for i = 1, count do
		self.glitchBands[i] = {
			y = math.Rand(0.02, 0.95),
			h = math.Rand(heavy and 0.02 or 0.01, heavy and 0.08 or 0.05),
			offset = math.Rand(heavy and -0.08 or -0.04, heavy and 0.08 or 0.04),
		}
	end
end

--- Hard CRT tear for the return/close sequence.
function PANEL:PlayCloseGlitch(duration)
	duration = duration or 0.55
	self.closeGlitching = true
	self.glitchUntil = CurTime() + duration
	self.nextCloseBand = 0
	self:RebuildGlitchBands(true)

	ix.signalisMenuFX = ix.signalisMenuFX or {}
	ix.signalisMenuFX.glitchUntil = self.glitchUntil
	ix.signalisMenuFX.glitchBands = self.glitchBands
end

function PANEL:UpdateGlitch(ft)
	local now = CurTime()

	if (self.closeGlitching) then
		if (now >= self.glitchUntil) then
			self.closeGlitching = false
		elseif (now >= (self.nextCloseBand or 0)) then
			self:RebuildGlitchBands(true)
			self.nextCloseBand = now + 0.07
		end
	elseif (now >= self.nextGlitch) then
		self.glitchUntil = now + math.Rand(0.06, 0.18)
		self:RebuildGlitchBands(false)
		self.nextGlitch = now + math.Rand(1.2, 5.5)
	end

	-- Publish so the Signalis button bar can glitch / barrel in sync.
	ix.signalisMenuFX = ix.signalisMenuFX or {}
	ix.signalisMenuFX.glitchUntil = self.glitchUntil
	ix.signalisMenuFX.glitchBands = self.glitchBands
	ix.signalisMenuFX.scanPhase = self.scanPhase
	ix.signalisMenuFX.barrelK = BARREL_K
end

function PANEL:DrawLayer(layer, dx, dy, alphaMul)
	local mat = GetMat(layer.mat)

	if (!mat) then
		return
	end

	alphaMul = alphaMul or 1

	local scale = select(1, self:GetDesignScale())
	local w = layer.sizeW * layer.scaleX * scale
	local h = layer.sizeH * layer.scaleY * scale
	local sx, sy = self:DesignToScreen(dx, dy)
	local x, y = sx - w * 0.5, sy - h * 0.5
	local alpha = math.floor((layer.alpha or 1) * alphaMul * 255)

	if (alpha <= 0) then
		return
	end

	surface.SetMaterial(mat)
	surface.SetDrawColor(255, 255, 255, alpha)

	if (layer.angle and layer.angle != 0) then
		surface.DrawTexturedRectRotated(sx, sy, w, h, -math.deg(layer.angle))
	else
		surface.DrawTexturedRect(x, y, w, h)
	end
end

function PANEL:PaintEyeScene(width, height)
	surface.SetDrawColor(8, 8, 10, 255)
	surface.DrawRect(0, 0, width, height)

	-- Wallpaper preview still as fallback if layered assets aren't ready yet.
	if (!GetMat("face")) then
		local preview = GetMat("preview")

		if (preview) then
			surface.SetMaterial(preview)
			surface.SetDrawColor(255, 255, 255, 255)
			surface.DrawTexturedRect(0, 0, width, height)
		end
	end

	local open = 1 - self.blinkAmount

	for _, layer in ipairs(STATIC) do
		self:DrawLayer(layer, layer.ox, layer.oy, open)
	end

	for i, layer in ipairs(TRACKED) do
		self:DrawLayer(layer, self.trackX[i] or layer.ox, self.trackY[i] or layer.oy, open)
	end

	self:DrawLayer(FACE, FACE.ox, FACE.oy, 1)

	-- Lash layer dips slightly during blink to sell the lid close.
	local hairY = HAIR.oy + self.blinkAmount * 90
	self:DrawLayer(HAIR, HAIR.ox, hairY, 1)

	if (self.blinkAmount > 0.01) then
		local lid = self.blinkAmount
		local ex, ey = self:DesignToScreen(1270, 790)
		local scale = select(1, self:GetDesignScale())
		local lidW = 520 * scale
		local lidH = 280 * scale * lid

		surface.SetDrawColor(18, 16, 18, math.floor(230 * lid))
		surface.DrawRect(ex - lidW * 0.5, ey - lidH * 0.85, lidW, lidH)
	end
end

function PANEL:PaintScanlines(width, height)
	-- Soft crawl: RealTime + full 6px period (old FT*14 % 3 was a refresh-rate strobe).
	self.scanPhase = (RealTime() * 3.2) % 6
	ix.signalisMenuFX.PaintScanlines(width, height, self.scanPhase)
end

-- Kanade first-pass grain (filmgrain/noise) — baked into the CRT plate with the eye/chrome.
function PANEL:PaintFilmGrain(width, height)
	if (ix.filmgrain and ix.filmgrain.PaintNoise) then
		-- Slightly stronger than gameplay default so it reads on the dark Signalis plate.
		local alpha = math.max(8, ix.option.Get("filmgrainEffectAlpha", 5) or 5)
		ix.filmgrain.PaintNoise(0, 0, width, height, alpha)
	end
end

function PANEL:PaintVignette(width, height)
	-- Heavy Signalis CRT bezel (full strength — never faded with reveal).
	local vignette = ix.util.GetMaterial("helix/gui/vignette.png")

	if (vignette and !vignette:IsError()) then
		surface.SetMaterial(vignette)

		for _ = 1, 3 do
			surface.SetDrawColor(0, 0, 0, 200)
			surface.DrawTexturedRect(0, 0, width, height)
		end
	end

	local steps = 10

	for i = 1, steps do
		local t = i / steps
		local insetX = width * 0.42 * t * t
		local insetY = height * 0.48 * t * t
		local a = math.floor(10 + 22 * t)

		surface.SetDrawColor(0, 0, 0, a)
		surface.DrawRect(0, 0, width, math.max(1, insetY))
		surface.DrawRect(0, height - insetY, width, math.max(1, insetY))
		surface.DrawRect(0, 0, math.max(1, insetX), height)
		surface.DrawRect(width - insetX, 0, math.max(1, insetX), height)
	end
end

function PANEL:PaintPlusGrid(width, height)
	-- Painted into the RT so pluses bend with the CRT plate.
	local stepX = math.max(48, math.floor(width / 18))
	local stepY = math.max(48, math.floor(height / 10))
	local arm = math.max(2, math.floor(ScreenScale(1.6)))
	local thick = 1
	local alpha = 26
	local margin = math.floor(ScreenScale(4))

	surface.SetDrawColor(200, 200, 200, alpha)

	for y = margin, height - margin, stepY do
		for x = margin, width - margin, stepX do
			surface.DrawRect(x - arm, y, arm * 2 + thick, thick)
			surface.DrawRect(x, y - arm, thick, arm * 2 + thick)
		end
	end
end

-- RGB split over the whole CRT plate (eye + chrome + scan + grain).
function PANEL:DrawBarrelledChromatic(rtMat, width, height)
	local glitching = CurTime() < self.glitchUntil
	local px = glitching and 2.8 or 1.35
	local k = BARREL_K

	if (glitching) then
		local ox = px / math.max(width, 1)
		local bands = self.glitchBands or {}

		DrawBarrelPassDynamic(rtMat, width, height, k, 0, 0, 255, 255, 255, 255, bands)
		render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
		DrawBarrelPassDynamic(rtMat, width, height, k, -ox, 0, 255, 45, 45, 70, bands)
		DrawBarrelPassDynamic(rtMat, width, height, k, ox, 0, 45, 90, 255, 62, bands)
		render.OverrideBlend(false)

		return
	end

	-- Steady plate: cached IMeshes (rebuild only on size / k / chroma change).
	local main, red, blue = EnsureBarrelMeshes(width, height, k, px)

	render.SetMaterial(rtMat)
	main:Draw()
	render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	red:Draw()
	blue:Draw()
	render.OverrideBlend(false)
end

-- Flat fullscreen chroma (legacy / overlays). Prefer DrawBarrelledChromaticMaterial for CRT plates.
function ix.signalisMenuFX.DrawChromaticMaterial(mat, width, height, alphaMul)
	if (!mat) then
		return
	end

	alphaMul = alphaMul or 1
	local glitching = CurTime() < (ix.signalisMenuFX.glitchUntil or 0)
	local px = glitching and 2.8 or 1.35

	surface.SetMaterial(mat)
	surface.SetDrawColor(255, 255, 255, math.floor(255 * alphaMul))
	surface.DrawTexturedRect(0, 0, width, height)

	render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	surface.SetDrawColor(255, 45, 45, math.floor((glitching and 70 or 42) * alphaMul))
	surface.DrawTexturedRect(-px, 0, width, height)
	surface.SetDrawColor(45, 90, 255, math.floor((glitching and 62 or 36) * alphaMul))
	surface.DrawTexturedRect(px, 0, width, height)
	render.OverrideBlend(false)
end

-- Barrel + RGB split for any fullscreen plate RT (load menu, etc).
function ix.signalisMenuFX.DrawBarrelledChromaticMaterial(rtMat, width, height, alphaMul, barrelK)
	if (!rtMat) then
		return
	end

	alphaMul = alphaMul or 1
	barrelK = barrelK or ix.signalisMenuFX.barrelK or BARREL_K

	local glitching = CurTime() < (ix.signalisMenuFX.glitchUntil or 0)
	local bands = ix.signalisMenuFX.glitchBands or {}
	local chromaPx = glitching and 2.8 or 1.35
	local ox = chromaPx / math.max(width, 1)

	-- Dynamic during glitch or fade-in (vertex alpha carries alphaMul). Cached IMesh when steady.
	if (glitching or alphaMul < 0.99) then
		local function pass(uvOffX, cr, cg, cb, ca)
			ca = math.floor((ca or 255) * alphaMul)

			if (ca <= 0) then
				return
			end

			DrawBarrelPassDynamic(rtMat, width, height, barrelK, uvOffX, 0, cr, cg, cb, ca, glitching and bands or nil)
		end

		pass(0, 255, 255, 255, 255)
		render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
		pass(-ox, 255, 45, 45, glitching and 70 or 42)
		pass(ox, 45, 90, 255, glitching and 62 or 36)
		render.OverrideBlend(false)

		return
	end

	local main, red, blue = EnsureBarrelMeshes(width, height, barrelK, chromaPx)

	render.SetMaterial(rtMat)
	main:Draw()
	render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	red:Draw()
	blue:Draw()
	render.OverrideBlend(false)
end

-- Inverse barrel: flat RT UV → where that pixel appears on screen (menu-bar hit proxies).
function ix.signalisMenuFX.BarrelFlatToScreen(u, v, k)
	k = k or ix.signalisMenuFX.barrelK or BARREL_K
	local zoom = 1 + 2 * k
	local tx = (u * 2 - 1) * zoom
	local ty = (v * 2 - 1) * zoom
	local x, y = tx, ty

	for _ = 1, 8 do
		local r2 = x * x + y * y
		local f = 1 + k * r2

		if (f < 0.0001) then
			break
		end

		x, y = tx / f, ty / f
	end

	return x * 0.5 + 0.5, y * 0.5 + 0.5
end

-- Forward barrel: screen UV → flat RT UV (load-menu mouse picking).
function ix.signalisMenuFX.BarrelScreenToFlat(u, v, k)
	return BarrelSampleUV(u, v, k or ix.signalisMenuFX.barrelK or BARREL_K)
end

-- Load plate is opaque fullscreen once faded in — skip eye CRT work underneath.
function PANEL:IsCoveredByLoadMenu()
	local menu = self:GetParent()
	local load = IsValid(menu) and menu.signalisLoad

	return IsValid(load) and load:IsVisible() and (load.alphaMul or 0) >= 0.98
end

function PANEL:Think()
	local ft = FrameTime()

	-- Always advance reveal — load plate used to early-return here and could
	-- leave revealAlpha stuck at 0 if it covered the backdrop during the wait.
	self:UpdateReveal(ft)

	-- Covered by opaque load plate — no eye tracking / glitch while hidden.
	if (self:IsCoveredByLoadMenu()) then
		return
	end

	-- Don't start eye/glitch sim until the scene can actually draw.
	if (!self.revealMatsReady) then
		return
	end

	self:UpdateTracking(ft)
	self:UpdateBlink(ft)
	self:UpdateGlitch(ft)
end

function PANEL:Paint(width, height)
	-- Opaque void first — never show incomplete eye (face hole with no iris).
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, 0, width, height)

	-- Character select covers us fully; don't rebuild the eye RT / barrel mesh.
	if (self:IsCoveredByLoadMenu()) then
		return
	end

	local reveal = self.revealAlpha or 0

	if (!self.revealMatsReady) then
		return
	end

	-- Vignette is always full-strength once mats are ready (never fades with reveal).
	if (reveal <= 0) then
		self:PaintVignette(width, height)
		return
	end

	local rt, rtMat = EnsureRT(width, height)

	render.PushRenderTarget(rt)
	render.Clear(8, 8, 10, 255, true, true)
	cam.Start2D()
		self:PaintEyeScene(width, height)

		-- Reset draw state after textured eye layers so solid UI paints correctly.
		surface.SetAlphaMultiplier(1)
		render.SetColorModulation(1, 1, 1)

		-- Everything below is baked into the RT so one barrel pass warps it.
		if (ix.signalisMenuFX) then
			if (ix.signalisMenuFX.PaintNewsreels) then
				ix.signalisMenuFX.PaintNewsreels(width, height, 255)
			end

			if (ix.signalisMenuFX.PaintMenuBar) then
				ix.signalisMenuFX.PaintMenuBar(width, height, 255, self:GetParent())
			end

			-- Notices sit under scanlines / barrel so they read as CRT chrome.
			if (ix.signalisMenuFX.PaintNotice) then
				ix.signalisMenuFX.PaintNotice(width, height)
			end
		end

		self:PaintScanlines(width, height)
		self:PaintPlusGrid(width, height)
		self:PaintFilmGrain(width, height)
	cam.End2D()
	render.PopRenderTarget()

	-- Fade the composed scene up without ever uncovering Helix underneath.
	surface.SetAlphaMultiplier(reveal / 255)
	self:DrawBarrelledChromatic(rtMat, width, height)
	surface.SetAlphaMultiplier(1)

	-- Vignette is always full-strength (does not fade in with the reveal).
	self:PaintVignette(width, height)

	if (CurTime() < self.glitchUntil) then
		surface.SetDrawColor(255, 40, 40, 12)
		surface.DrawRect(0, 0, width, height)
	end
end

vgui.Register("ixSignalisMenuBackdrop", PANEL, "Panel")

local function HideHelixLogoStrip(menu)
	if (!IsValid(menu) or !IsValid(menu.mainPanel)) then
		return
	end

	-- Helix title uses L("schemaName") when present; fall back to Schema.name.
	-- Matching only Schema.name breaks if those ever diverge (e.g. browser rename).
	local names = {}

	local langName = L2 and L2("schemaName") or nil

	if (isstring(langName) and langName != "") then
		names[langName] = true
	end

	if (Schema and isstring(Schema.name) and Schema.name != "") then
		names[Schema.name] = true
	end

	local desc = (L2 and L2("schemaDesc")) or (Schema and Schema.description) or ""

	for _, child in ipairs(menu.mainPanel:GetChildren()) do
		if (!IsValid(child) or child == menu.mainPanel.mainButtonList) then
			continue
		end

		for _, sub in ipairs(child:GetChildren()) do
			if (!IsValid(sub) or !isfunction(sub.GetText)) then
				continue
			end

			local text = sub:GetText() or ""

			if (names[text] or (desc != "" and text == desc)) then
				child:SetVisible(false)
				child:SetAlpha(0)
				break
			end
		end
	end
end

-- Kill Helix create/load/community/leave before the first paint. Waiting a
-- tick (timer.Simple) lets those buttons flash over our backdrop for a beat.
local function SuppressHelixMainButtons(menu)
	if (!IsValid(menu) or !IsValid(menu.mainPanel)) then
		return
	end

	local list = menu.mainPanel.mainButtonList

	if (!IsValid(list)) then
		return
	end

	list:SetVisible(false)
	list:SetAlpha(0)
	list:SetMouseInputEnabled(false)
	list:SetKeyboardInputEnabled(false)
	list.Paint = function() end
	list.PaintOver = function() end

	local canvas = list.GetCanvas and list:GetCanvas() or nil

	if (IsValid(canvas)) then
		for _, child in ipairs(canvas:GetChildren()) do
			if (IsValid(child)) then
				child:SetVisible(false)
				child:SetAlpha(0)
				child:SetMouseInputEnabled(false)
				child.Paint = function() end
				child.PaintBackground = function() end
			end
		end
	end

	-- If Helix ever re-shows the list, slam it shut again.
	if (!list._signalisSuppressed) then
		list._signalisSuppressed = true
		local oldThink = list.Think

		list.Think = function(pnl)
			if (isfunction(oldThink)) then
				oldThink(pnl)
			end

			if (pnl:IsVisible() or (pnl.GetAlpha and pnl:GetAlpha() > 0)) then
				pnl:SetVisible(false)
				pnl:SetAlpha(0)
				pnl:SetMouseInputEnabled(false)
			end
		end
	end
end

-- Helix default close is animationTime*8 ≈ 4s; keep the fade but make it snappy.
local CLOSE_FADE = 0.55

local function HookFastClose(menu)
	if (!IsValid(menu) or menu._signalisCloseHooked) then
		return
	end

	menu._signalisCloseHooked = true

	menu.Close = function(this, bFromMenu)
		this.bClosing = true
		this.bFromMenu = bFromMenu

		if (!isnumber(this.currentAlpha)) then
			this.currentAlpha = 255
		end

		if (!isnumber(this.volume)) then
			this.volume = 0
		end

		local backdrop = this.signalisBackdrop

		if (IsValid(backdrop) and backdrop.PlayCloseGlitch) then
			backdrop:PlayCloseGlitch(CLOSE_FADE)
		end

		this:CreateAnimation(CLOSE_FADE, {
			index = 1,
			target = {currentAlpha = 0},
			easing = "inQuad",

			Think = function(_, panel)
				panel:SetAlpha(panel.currentAlpha or 0)
			end,

			OnComplete = function(_, panel)
				panel:Remove()
			end
		})

		this:CreateAnimation(math.max(0.05, CLOSE_FADE - 0.05), {
			index = 10,
			target = {volume = 0},

			Think = function(_, panel)
				if (IsValid(panel.channel)) then
					panel.channel:SetVolume((panel.volume or 0) * 0.5)
				end
			end,

			OnComplete = function(_, panel)
				if (IsValid(panel.channel)) then
					panel.channel:Stop()
					panel.channel = nil
				end
			end
		})

		if (bFromMenu) then
			for _, v in pairs(this:GetChildren()) do
				if (IsValid(v)) then
					v:SetVisible(false)
				end
			end
		elseif (IsValid(this.mainPanel)) then
			this.mainPanel.currentAlpha = 255

			this.mainPanel:CreateAnimation(CLOSE_FADE * 0.55, {
				target = {currentAlpha = 0},
				easing = "outQuint",

				Think = function(_, panel)
					panel:SetAlpha(panel.currentAlpha or 0)
				end,

				OnComplete = function(_, panel)
					panel:SetVisible(false)
				end
			})
		end

		this:SetMouseInputEnabled(false)
		this:SetKeyboardInputEnabled(false)
		gui.EnableScreenClicker(false)
	end
end

local function RetitleHelixWatermark(menu)
	if (!IsValid(menu) or !IsValid(menu.mainPanel)) then
		return
	end

	local helixMark = L("helix") .. " " .. (GAMEMODE and GAMEMODE.Version or "")

	for _, child in ipairs(menu.mainPanel:GetChildren()) do
		if (!IsValid(child) or !isfunction(child.GetText) or !isfunction(child.SetText)) then
			continue
		end

		local text = child:GetText() or ""

		if (text == helixMark or string.StartWith(text, L("helix"))) then
			-- Same font / color / transparency Helix used; only the string changes.
			child:SetText("Helios Ϙ")
			child:SizeToContents()
			child:SetPos(ScrW() - child:GetWide() - 4, ScrH() - child:GetTall() - 4)
			break
		end
	end
end

-- Workshop content: havens_contentpack/sound/signalis_menu/in_den_abgrund.mp3
local MENU_MUSIC = "sound/signalis_menu/in_den_abgrund.mp3"
local MENU_MUSIC_VOLUME = 0.55

local function StartMenuMusic(menu)
	if (!IsValid(menu)) then
		return
	end

	if (IsValid(menu.channel)) then
		menu.channel:Stop()
		menu.channel = nil
	end

	menu.volume = 0

	sound.PlayFile(MENU_MUSIC, "noblock", function(channel, errCode, errName)
		if (!IsValid(menu)) then
			if (IsValid(channel)) then
				channel:Stop()
			end

			return
		end

		if (!IsValid(channel)) then
			ErrorNoHalt(string.format(
				"[Signalis Menu] Failed to play %s (%s): %s\n",
				MENU_MUSIC,
				tostring(errCode),
				tostring(errName)
			))
			return
		end

		channel:EnableLooping(true)
		channel:SetVolume(0)
		channel:Play()
		menu.channel = channel

		menu:CreateAnimation(2.25, {
			index = 11,
			target = {volume = MENU_MUSIC_VOLUME},

			Think = function(_, panel)
				if (IsValid(panel.channel)) then
					panel.channel:SetVolume(panel.volume or 0)
				end
			end
		})
	end)
end

hook.Add("OnCharacterMenuCreated", "ixSignalisMainMenuBackdrop", function(menu)
	if (!IsValid(menu)) then
		return
	end

	-- Blank Helix's gradient/blur before any child is created. That paint reads
	-- currentAlpha, which is not always set yet when the panel first draws.
	if (!isnumber(menu.currentAlpha)) then
		menu.currentAlpha = 255
	end

	if (!isnumber(menu.volume)) then
		menu.volume = 0
	end

	function menu:Paint()
	end

	-- Same-frame: never let Helix create/load/leave paint over our CRT.
	SuppressHelixMainButtons(menu)

	if (IsValid(menu.signalisBackdrop)) then
		menu.signalisBackdrop:Remove()
	end

	local backdrop = vgui.Create("ixSignalisMenuBackdrop", menu)
	backdrop:SetPos(0, 0)
	backdrop:SetSize(ScrW(), ScrH())
	backdrop:Dock(FILL)
	backdrop:SetZPos(-100)
	backdrop:MoveToBack()
	menu.signalisBackdrop = backdrop

	HideHelixLogoStrip(menu)
	RetitleHelixWatermark(menu)
	HookFastClose(menu)
	StartMenuMusic(menu)

	-- Install our bar immediately so hit proxies exist before the next paint.
	if (ix.signalisMenuFX and ix.signalisMenuFX.InstallBar) then
		ix.signalisMenuFX.InstallBar(menu)
	end

	if (ix.signalisMenuFX and ix.signalisMenuFX.InstallNotice) then
		ix.signalisMenuFX.InstallNotice(menu)
	end

	timer.Simple(0, function()
		if (!IsValid(menu)) then
			return
		end

		SuppressHelixMainButtons(menu)
		HideHelixLogoStrip(menu)
		RetitleHelixWatermark(menu)
		HookFastClose(menu)

		-- Only reinstall if the sync pass missed (mainPanel not ready yet).
		if (!IsValid(menu.signalisBar) and ix.signalisMenuFX and ix.signalisMenuFX.InstallBar) then
			ix.signalisMenuFX.InstallBar(menu)
		end

		if (ix.signalisMenuFX and ix.signalisMenuFX.InstallLoadMenu) then
			ix.signalisMenuFX.InstallLoadMenu(menu)
		end

		if (ix.signalisMenuFX and ix.signalisMenuFX.InstallNotice) then
			ix.signalisMenuFX.InstallNotice(menu)
		end
	end)
end)
