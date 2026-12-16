-- Shared TeleDoor VGUI styling (matches ultimateitemforge look; works without itemforge loaded).

TELEDOOR_UI = TELEDOOR_UI or {}

local FALLBACK = {
	frameBg = Color(28, 30, 36, 250),
	frameTitle = Color(240, 242, 248),
	frameRadius = 12,
	sidebarBg = Color(22, 24, 30, 255),
	contentBg = Color(32, 35, 42, 255),
	contentRadius = 10,
	listHeaderBg = Color(50, 54, 64, 255),
	listText = Color(230, 232, 240),
	listTextDim = Color(160, 164, 176),
	inputBg = Color(24, 26, 32, 255),
	inputBorder = Color(70, 74, 88, 255),
	inputFocus = Color(52, 100, 180, 200),
	inputText = Color(240, 242, 248),
	inputPlaceholder = Color(120, 124, 140),
	inputRadius = 6,
	btnPrimary = Color(52, 120, 200, 255),
	btnPrimaryHover = Color(62, 140, 220, 255),
	btnSecondary = Color(60, 64, 76, 255),
	btnSecondaryHover = Color(72, 76, 90, 255),
	btnText = Color(255, 255, 255),
	btnRadius = 8,
	fontTitle = "ixSubTitleFont",
	fontSmall = "ixSmallFont",
}

function TELEDOOR_UI.Theme()
	if ix and ix.itemforge and ix.itemforge.GetTheme then
		local t = ix.itemforge.GetTheme()
		if istable(t) then return t end
	end
	return FALLBACK
end

function TELEDOOR_UI.Scale()
	if ix and ix.itemforge and ix.itemforge.Scale then
		return ix.itemforge.Scale()
	end
	return math.min(ScrW() / 1920, ScrH() / 1080, 1.5)
end

function TELEDOOR_UI.AccentColor()
	local c = ix.config.Get("color")
	return Color(c.r, c.g, c.b, 235)
end

function TELEDOOR_UI.StyleTextEntry(ent, theme, scale)
	theme = theme or TELEDOOR_UI.Theme()
	scale = scale or 1
	if ent.SetPaintBackground then ent:SetPaintBackground(false) end
	ent:SetFont(theme.fontSmall or "ixSmallFont")
	ent.Paint = function(s, w, h)
		local bg = theme.inputBg
		local border = theme.inputBorder
		if s:IsEditing() or s:IsHovered() then border = theme.inputFocus end
		local r = (theme.inputRadius or 6) * scale
		draw.RoundedBox(r, 0, 0, w, h, bg)
		draw.RoundedBox(r, 0, 0, w, h, Color(border.r, border.g, border.b, 80))
		s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
	end
end

function TELEDOOR_UI.StyleButton(btn, theme, scale, style)
	theme = theme or TELEDOOR_UI.Theme()
	scale = scale or 1
	style = style or "primary"
	btn:SetTextColor(theme.btnText or color_white)
	btn:SetFont(theme.fontSmall or "ixSmallFont")
	local font = theme.fontSmall or "ixSmallFont"
	btn.Paint = function(s, w, h)
		local col = theme.btnPrimary
		local hov = theme.btnPrimaryHover
		if style == "secondary" then
			col = theme.btnSecondary or theme.btnPrimary
			hov = theme.btnSecondaryHover or theme.btnPrimaryHover
		end
		if s:IsHovered() then col = hov end
		draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, col)
		local txt = s:GetText() or ""
		if txt ~= "" then
			draw.SimpleText(txt, font, w / 2, h / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end

function TELEDOOR_UI.StyleCheckBox(c, theme, scale)
	theme = theme or TELEDOOR_UI.Theme()
	scale = scale or 1
	c:SetText("")
	if c.SetPaintBackground then c:SetPaintBackground(false) end
	c.Paint = function(s, w, h)
		local r = (theme.inputRadius or 6) * scale
		draw.RoundedBox(r, 0, 0, w, h, theme.inputBg)
		draw.RoundedBox(r, 0, 0, w, h, Color(theme.inputBorder.r, theme.inputBorder.g, theme.inputBorder.b, 80))
		if s:GetChecked() then
			draw.SimpleText("✓", theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.inputFocus or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end

function TELEDOOR_UI.StyleScrollBar(bar, theme, scale)
	theme = theme or TELEDOOR_UI.Theme()
	scale = scale or 1
	if not IsValid(bar) then return end
	bar:SetWide(8 * scale)
	function bar:Paint(w, h)
		draw.RoundedBox(4, 0, 0, w, h, Color(0, 0, 0, 60))
	end
	if IsValid(bar.btnUp) then function bar.btnUp:Paint() end end
	if IsValid(bar.btnDown) then function bar.btnDown:Paint() end end
	if IsValid(bar.btnGrip) then
		function bar.btnGrip:Paint(w, h)
			draw.RoundedBox(4, 2, 2, w - 4, h - 4, theme.inputFocus or Color(52, 100, 180, 200))
		end
	end
end

--- Slightly darker than frame body — not the loud schema accent color.
function TELEDOOR_UI.HeaderBarColor(theme)
	local bg = (theme and theme.frameBg) or FALLBACK.frameBg
	return Color(
		math.max(0, bg.r - 16),
		math.max(0, bg.g - 14),
		math.max(0, bg.b - 12),
		252
	)
end

--- Rounded frame + subtle top bar (title centered in bar).
--- headerHUnscaled e.g. 48; multiplied by scale for band height.
function TELEDOOR_UI.PaintFrame(panel, w, h, title, theme, scale, headerHUnscaled)
	theme = theme or TELEDOOR_UI.Theme()
	scale = scale or 1
	local headerBand = math.ceil((headerHUnscaled or 48) * scale)
	local r = (theme.frameRadius or 12) * scale
	local bg = theme.frameBg or FALLBACK.frameBg
	local bar = TELEDOOR_UI.HeaderBarColor(theme)
	draw.RoundedBox(r, 0, 0, w, h, bg)
	draw.RoundedBoxEx(r, 0, 0, w, headerBand, bar, true, true, false, false)
	local ty = headerBand / 2
	draw.SimpleText(title, theme.fontTitle or "ixSubTitleFont", 16 * scale, ty, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	surface.SetDrawColor(255, 255, 255, 10)
	surface.DrawLine(16 * scale, headerBand, w - 16 * scale, headerBand)
end

--- Custom close control to match TeleDoor / forge frames (call from timer.Simple(0, ...) after Create).
function TELEDOOR_UI.StyleFrameClose(btn, theme, scale)
	if not IsValid(btn) then return end
	theme = theme or TELEDOOR_UI.Theme()
	scale = scale or 1
	btn:SetText("")
	local bg = theme.frameBg or FALLBACK.frameBg
	local idle = Color(math.min(255, bg.r + 28), math.min(255, bg.g + 28), math.min(255, bg.b + 32), 220)
	local hov = Color(math.min(255, idle.r + 20), math.min(255, idle.g + 20), math.min(255, idle.b + 20), 255)
	btn.Paint = function(s, w, h)
		local c = s:IsHovered() and hov or idle
		draw.RoundedBox(4 * scale, 0, 0, w, h, c)
		draw.SimpleText("×", theme.fontTitle or "ixSubTitleFont", w / 2, h / 2 - 1, Color(230, 232, 238), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end
