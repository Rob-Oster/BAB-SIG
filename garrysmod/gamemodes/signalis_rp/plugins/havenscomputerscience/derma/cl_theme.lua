--[[
	Drei-Sterne-OS / Signalis desktop theme.
	XP interaction model, Signalis chrome (maroon title, X on left, teal CRT desk).
]]

if (!CLIENT) then return end

ix.cs = ix.cs or {}
ix.cs.theme = ix.cs.theme or {}

local T = ix.cs.theme

T.col = {
	desktop = Color(0, 0, 0),
	desktopGrid = Color(18, 18, 18, 70),
	taskbar = Color(28, 36, 40),
	taskbarEdge = Color(90, 100, 105),
	startFace = Color(90, 28, 34),
	startHover = Color(120, 38, 44),
	title = Color(115, 38, 48), -- Signalis maroon title bar
	titleDark = Color(70, 22, 28),
	titleText = Color(255, 255, 255),
	face = Color(166, 166, 166),
	faceDark = Color(120, 120, 120),
	bevelLight = Color(210, 210, 210),
	bevelDark = Color(60, 60, 60),
	border = Color(20, 20, 22),
	text = Color(235, 235, 235),
	textDark = Color(28, 28, 28),
	muted = Color(180, 190, 185),
	iconLabel = Color(255, 255, 255),
	iconShadow = Color(0, 0, 0, 180),
	accent = Color(238, 23, 0),
	gold = Color(220, 180, 60)
}

local fontsVersion = 2
local fontsReady = 0

function T.EnsureFonts()
	if (fontsReady == fontsVersion) then
		return
	end

	fontsReady = fontsVersion

	-- Slightly chunky / utilitarian — closer to Signalis terminal than Luna XP.
	surface.CreateFont("ixCSTitle", {
		font = "Courier New",
		size = 18,
		weight = 700,
		antialias = false,
		extended = true
	})

	surface.CreateFont("ixCSBody", {
		font = "Courier New",
		size = 16,
		weight = 500,
		antialias = false,
		extended = true
	})

	surface.CreateFont("ixCSSmall", {
		font = "Courier New",
		size = 15,
		weight = 500,
		antialias = false,
		extended = true
	})

	surface.CreateFont("ixCSIcon", {
		font = "Courier New",
		size = 13,
		weight = 700,
		antialias = false,
		extended = true
	})

	surface.CreateFont("ixCSStart", {
		font = "Courier New",
		size = 17,
		weight = 800,
		antialias = false,
		extended = true
	})

	surface.CreateFont("ixCSClock", {
		font = "Courier New",
		size = 16,
		weight = 700,
		antialias = false,
		extended = true
	})

	surface.CreateFont("ixCSMenu", {
		font = "Courier New",
		size = 16,
		weight = 600,
		antialias = false,
		extended = true
	})
end

-- Pixel icons / wallpapers live in havens_contentpack: materials/signalis_os/
local iconCache = {}
local wallpaperCache = {}
local ICON_ROOT = "signalis_os/icons/"

--- Cached wallpaper / loadscreen material from a materials/-relative PNG path.
function T.GetMaterialCached(path, cache)
	cache = cache or wallpaperCache

	if (!isstring(path) or path == "") then
		return nil
	end

	if (cache[path] != nil) then
		return cache[path] or nil
	end

	local mat = Material(path, "smooth")

	if (!mat or mat:IsError()) then
		cache[path] = false
		return nil
	end

	cache[path] = mat
	return mat
end

function T.GetWallpaper(id)
	local path = ix.cs.GetWallpaperPath and ix.cs.GetWallpaperPath(id) or "signalis_os/defaultdswallpaper.png"

	return T.GetMaterialCached(path, wallpaperCache)
end

function T.GetLoadScreen()
	local path = (ix.cs and ix.cs.LOADSCREEN_PATH) or "signalis_os/dsloadscreen.png"

	return T.GetMaterialCached(path, wallpaperCache)
end

function T.GetSafeToClose()
	local path = (ix.cs and ix.cs.SAFE_TO_CLOSE_PATH) or "signalis_os/safetoclose.png"

	return T.GetMaterialCached(path, wallpaperCache)
end


--- Resolve a materials/-relative PNG path to a cached IMaterial (or nil).
function T.GetIconMaterial(path)
	if (!isstring(path) or path == "" or string.StartWith(path, "icon16/")) then
		return nil
	end

	-- Allow program.icon to be either full path or bare id ("notepad").
	local lower = string.lower(path)

	if (!string.find(path, "/") and !string.find(path, "%.")) then
		path = ICON_ROOT .. path .. ".png"
	elseif (string.sub(lower, -4) != ".png" and !string.find(path, "%.")) then
		path = path .. ".png"
	end

	if (iconCache[path] != nil) then
		return iconCache[path] or nil
	end

	local mat = Material(path, "alphatest")

	if (!mat or mat:IsError()) then
		iconCache[path] = false
		return nil
	end

	iconCache[path] = mat
	return mat
end

--- Program / shortcut icon: prefers program.icon material, then id-named PNG.
function T.GetProgramIcon(programId, fallbackPath)
	programId = tostring(programId or "")

	if (programId == "" and isstring(fallbackPath)) then
		return T.GetIconMaterial(fallbackPath)
	end

	local prog = ix.cs.GetProgram and ix.cs.GetProgram(programId)
	local path = (prog and prog.icon) or fallbackPath or (ICON_ROOT .. programId .. ".png")

	return T.GetIconMaterial(path)
end

function T.DrawIconMaterial(mat, x, y, w, h, color)
	if (!mat) then
		return false
	end

	color = color or color_white
	surface.SetMaterial(mat)
	surface.SetDrawColor(color.r or 255, color.g or 255, color.b or 255, color.a or 255)
	surface.DrawTexturedRect(x, y, w, h)
	return true
end

--- Centered word-wrapped label; returns height used.
function T.DrawWrappedLabel(text, font, cx, y, maxW, color, shadow)
	text = tostring(text or "")
	surface.SetFont(font or "ixCSIcon")

	local spaceW = select(1, surface.GetTextSize(" "))
	local lineH = select(2, surface.GetTextSize("Hg"))
	local lines = {}
	local cur = ""
	local curW = 0

	local function pushLine()
		if (cur != "") then
			lines[#lines + 1] = cur
			cur = ""
			curW = 0
		end
	end

	local function appendToken(tok)
		local tw = select(1, surface.GetTextSize(tok))

		if (tw > maxW and #tok > 1) then
			-- Hard-break oversized tokens (long program names).
			for i = 1, #tok do
				local ch = string.sub(tok, i, i)
				local cw = select(1, surface.GetTextSize(ch))

				if (curW + cw > maxW and cur != "") then
					pushLine()
				end

				cur = cur .. ch
				curW = curW + cw
			end

			return
		end

		if (cur != "" and curW + spaceW + tw > maxW) then
			pushLine()
		end

		if (cur == "") then
			cur = tok
			curW = tw
		else
			cur = cur .. " " .. tok
			curW = curW + spaceW + tw
		end
	end

	for word in string.gmatch(text, "%S+") do
		appendToken(word)
	end

	pushLine()

	if (#lines < 1) then
		lines[1] = text
	end

	for i, line in ipairs(lines) do
		local ly = y + (i - 1) * lineH

		if (shadow) then
			draw.SimpleText(line, font, cx + 1, ly + 1, shadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		draw.SimpleText(line, font, cx, ly, color or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end

	return #lines * lineH
end

--- Classic recessed / raised bevel used by Signalis windows.
function T.DrawBevel(x, y, w, h, inset)
	inset = inset or false
	local light = T.col.bevelLight
	local dark = T.col.bevelDark

	if (inset) then
		light, dark = dark, light
	end

	surface.SetDrawColor(light)
	surface.DrawRect(x, y, w, 1)
	surface.DrawRect(x, y, 1, h)
	surface.SetDrawColor(dark)
	surface.DrawRect(x, y + h - 1, w, 1)
	surface.DrawRect(x + w - 1, y, 1, h)
end

--- Signalis app window chrome: maroon title, close X on the LEFT.
-- Returns content x,y,w,h inside the frame.
function T.DrawWindowFrame(x, y, w, h, title)
	local C = T.col
	local titleH = 22

	surface.SetDrawColor(C.border)
	surface.DrawRect(x, y, w, h)

	surface.SetDrawColor(C.face)
	surface.DrawRect(x + 1, y + 1, w - 2, h - 2)

	T.DrawBevel(x + 1, y + 1, w - 2, h - 2, false)

	surface.SetDrawColor(C.title)
	surface.DrawRect(x + 3, y + 3, w - 6, titleH)

	-- Close button — left side (Signalis style).
	local bx, by, bw, bh = x + 5, y + 5, 16, 16
	surface.SetDrawColor(C.titleDark)
	surface.DrawRect(bx, by, bw, bh)
	T.DrawBevel(bx, by, bw, bh, false)
	draw.SimpleText("X", "ixCSSmall", bx + bw * 0.5, by + bh * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	draw.SimpleText(string.upper(title or ""), "ixCSTitle", x + w * 0.5, y + 3 + titleH * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	local cx, cy = x + 4, y + 3 + titleH + 2
	local cw, ch = w - 8, h - (3 + titleH + 6)

	surface.SetDrawColor(C.face)
	surface.DrawRect(cx, cy, cw, ch)
	T.DrawBevel(cx, cy, cw, ch, true)

	return cx + 2, cy + 2, cw - 4, ch - 4, bx, by, bw, bh
end

function T.PaintDesktopVignette(w, h)
	-- Wallpaper art often stops its baked vignette a few pixels short of the panel edge.
	-- Soft lips carry the dark rim flush to the taskbar / side bezels without a second full vignette.
	local lipB = math.min(36, math.max(10, math.floor(h * 0.07)))
	local lipS = math.min(22, math.max(8, math.floor(w * 0.03)))

	for i = 0, lipB - 1 do
		local a = math.floor(160 * (1 - (i / lipB)) ^ 1.35)
		surface.SetDrawColor(0, 0, 0, a)
		surface.DrawRect(0, h - 1 - i, w, 1)
	end

	for i = 0, lipS - 1 do
		local a = math.floor(120 * (1 - (i / lipS)) ^ 1.2)
		surface.SetDrawColor(0, 0, 0, a)
		surface.DrawRect(i, 0, 1, h)
		surface.DrawRect(w - 1 - i, 0, 1, h)
	end
end

function T.PaintDesktopBackdrop(w, h, wallpaperId)
	local C = T.col
	local mat = T.GetWallpaper(wallpaperId)

	if (mat) then
		surface.SetMaterial(mat)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRect(0, 0, w, h)
		T.PaintDesktopVignette(w, h)
		return
	end

	surface.SetDrawColor(C.desktop)
	surface.DrawRect(0, 0, w, h)

	-- Subtle grid so a pure black desk still reads like a CRT face.
	surface.SetDrawColor(C.desktopGrid)

	for gy = 0, h, 3 do
		surface.DrawRect(0, gy, w, 1)
	end

	for gx = 0, w, 3 do
		surface.DrawRect(gx, 0, 1, h)
	end

	T.PaintDesktopVignette(w, h)
end
