--[[
	Signalis-style horizontal character-menu bar.
	Visuals are painted into the backdrop RT (so barrel/glitch apply).
	VGUI children are invisible hit proxies repositioned with inverse barrel.
]]

ix.signalisMenuFX = ix.signalisMenuFX or {
	glitchUntil = 0,
	glitchBands = {},
	scanPhase = 0,
	revealAlpha = 0,
	revealed = false,
	barrelK = 0.42,
}

-- Lighter CRT red for the main menu bar (load menu uses a deeper red separately).
local RED = Color(224, 74, 58)
local WHITE = Color(236, 236, 236)
local BLACK = Color(12, 12, 14)

local fontsReady = false
local fontSizeToken = 0

local function EnsureFonts()
	local token = ScrH()

	if (fontsReady and fontSizeToken == token) then
		return
	end

	fontsReady = true
	fontSizeToken = token

	surface.CreateFont("ixSignalisMenuCN", {
		font = "Microsoft YaHei",
		size = math.max(11, ScreenScale(5.5)),
		extended = true,
		weight = 500,
		antialias = false,
	})

	-- Blocky mono; tracking is applied manually when drawing.
	surface.CreateFont("ixSignalisMenuEN", {
		font = "Courier New",
		size = math.max(14, ScreenScale(7.5)),
		weight = 600,
		antialias = false,
		extended = true,
	})
end

local function GlitchActive()
	return CurTime() < (ix.signalisMenuFX.glitchUntil or 0)
end

local function GlitchOffsetX(normY)
	if (!GlitchActive()) then
		return 0
	end

	for _, band in ipairs(ix.signalisMenuFX.glitchBands or {}) do
		if (normY >= band.y and normY <= band.y + band.h) then
			return (band.offset or 0)
		end
	end

	return math.sin(CurTime() * 90) * 0.003
end

-- Inverse of cl_backdrop BarrelSampleUV: flat RT UV → screen UV for hit proxies.
local function BarrelFlatToScreen(u, v, k)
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

local function MeasureSpacedText(text, font, spacing)
	surface.SetFont(font)
	local total, th = 0, 0

	for i = 1, #text do
		local cw, ch = surface.GetTextSize(string.sub(text, i, i))
		th = math.max(th, ch)
		total = total + cw

		if (i < #text) then
			total = total + spacing
		end
	end

	return total, th
end

local function DrawSpacedTextRaw(text, font, x, y, color, spacing)
	surface.SetFont(font)

	for i = 1, #text do
		local ch = string.sub(text, i, i)
		local cw = surface.GetTextSize(ch)
		draw.SimpleText(ch, font, x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		x = x + cw + spacing
	end
end

local function DrawSpacedText(text, font, cx, y, color, spacing)
	surface.SetFont(font)
	local total = MeasureSpacedText(text, font, spacing)
	local x = cx - total * 0.5
	local strength = GlitchActive() and 2 or 1

	DrawSpacedTextRaw(text, font, x - strength, y, Color(255, 45, 45, (color.a or 255) * 0.28), spacing)
	DrawSpacedTextRaw(text, font, x + strength, y, Color(45, 140, 255, (color.a or 255) * 0.22), spacing)
	DrawSpacedTextRaw(text, font, x, y, color, spacing)

	return total
end

local function DrawLabelText(text, font, cx, y, color)
	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	local drawX = cx - tw * 0.5
	local strength = GlitchActive() and 2 or 1

	draw.SimpleText(text, font, drawX - strength, y, Color(255, 45, 45, color.a * 0.3), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(text, font, drawX + strength, y, Color(45, 140, 255, color.a * 0.22), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(text, font, drawX, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	return tw, th
end

-- Ghost plate: translucent core + soft bloom + dithered edge (still a rect, just muddy).
local function DrawGhostPlate(x, y, w, h, col, alpha)
	local fill = math.floor(alpha * 0.68)

	-- Soft bloom rings (ghost halo; muddies the silhouette).
	for ring = 3, 1, -1 do
		local a = math.floor(fill * (0.06 + 0.05 * (4 - ring)))
		surface.SetDrawColor(col.r, col.g, col.b, a)
		surface.DrawRect(x - ring, y - ring, w + ring * 2, h + ring * 2)
	end

	-- Translucent core so CRT scanlines / eye show through.
	surface.SetDrawColor(col.r, col.g, col.b, fill)
	surface.DrawRect(x, y, w, h)

	-- Perimeter dither — breaks the perfect vector edge without losing the rect read.
	local seed = math.floor(x * 3 + y * 17)

	for i = 0, w - 1 do
		if (((i + seed) % 3) != 0) then
			surface.SetDrawColor(col.r, col.g, col.b, math.floor(fill * 0.35))
			surface.DrawRect(x + i, y - 1, 1, 1)
			surface.DrawRect(x + i, y + h, 1, 1)
		else
			surface.SetDrawColor(0, 0, 0, math.floor(alpha * 0.1))
			surface.DrawRect(x + i, y, 1, 1)
			surface.DrawRect(x + i, y + h - 1, 1, 1)
		end
	end

	for i = 0, h - 1 do
		if (((i + seed) % 3) != 0) then
			surface.SetDrawColor(col.r, col.g, col.b, math.floor(fill * 0.35))
			surface.DrawRect(x - 1, y + i, 1, 1)
			surface.DrawRect(x + w, y + i, 1, 1)
		else
			surface.SetDrawColor(0, 0, 0, math.floor(alpha * 0.1))
			surface.DrawRect(x, y + i, 1, 1)
			surface.DrawRect(x + w - 1, y + i, 1, 1)
		end
	end

	-- Very light vertical falloff so the plate feels printed, not UI-chrome.
	surface.SetDrawColor(255, 255, 255, math.floor(alpha * 0.04))
	surface.DrawRect(x, y, w, 1)
	surface.SetDrawColor(0, 0, 0, math.floor(alpha * 0.12))
	surface.DrawRect(x, y + h - 1, w, 1)
end

-- Layout metrics shared by paint + hit proxies ---------------------------------

local function GetBarMetrics(width, height)
	EnsureFonts()
	surface.SetFont("ixSignalisMenuCN")
	local _, cnH = surface.GetTextSize("《开始》")
	local spacing = math.max(2, math.floor(ScreenScale(1.25)))
	local _, enH = MeasureSpacedText("BEGIN", "ixSignalisMenuEN", spacing)

	-- Thinner plates like the game (tight around the type).
	local boxH = math.max(enH + ScreenScale(1), ScreenScale(8))
	local cnGap = ScreenScale(3)
	local barH = cnH + cnGap + 1 + ScreenScale(2) + boxH
	local barW = math.min(width * 0.72, ScreenScale(400))
	local barX = (width - barW) * 0.5
	-- Mid-frame, nudged down from true center.
	local barY = height * 0.5 - barH * 0.5 + 150
	local count = 4
	local gap = ScreenScale(5)
	local btnW = (barW - gap * (count + 1)) / count

	return {
		barX = barX,
		barY = barY,
		barW = barW,
		barH = barH,
		gap = gap,
		btnW = btnW,
		count = count,
		cnH = cnH,
		enH = enH,
		boxH = boxH,
		cnGap = cnGap,
		spacing = spacing,
		ruleY = barY + cnH + cnGap,
	}
end

local function GetButtonFlatRect(index, width, height)
	local m = GetBarMetrics(width, height)
	local x = m.barX + m.gap + (index - 1) * (m.btnW + m.gap)

	return x, m.barY, m.btnW, m.barH
end

-- Paint one button into an absolute 2D context (RT pixels) ----------------------

local function PaintButtonVisual(btn, x, y, w, h, alpha, metrics)
	-- Buttons are VGUI panels (userdata), not plain tables.
	if (!IsValid(btn) or !metrics) then
		return
	end

	EnsureFonts()

	local cn = btn.chinese or (btn.GetChinese and btn:GetChinese()) or ""
	local en = btn.english or (btn.GetEnglish and btn:GetEnglish()) or ""
	local selected = btn.hovered and !btn.disabled
	local normY = (metrics.ruleY) / math.max(metrics.barY + metrics.barH, 1)
	local ox = math.floor(GlitchOffsetX(normY) * ScrW())
	local spacing = metrics.spacing or 2

	local enW, enH = MeasureSpacedText(en, "ixSignalisMenuEN", spacing)

	-- Chinese above the shared top rule.
	local cnColor = Color(RED.r, RED.g, RED.b, alpha)
	DrawLabelText(cn, "ixSignalisMenuCN", x + w * 0.5 + ox, y, cnColor)

	-- English plate below the rule (game: black on red / black on white, ghostly).
	local boxH = metrics.boxH
	local boxW = math.max(enW + ScreenScale(10), w * 0.9)
	local boxX = x + (w - boxW) * 0.5 + ox
	local boxY = metrics.ruleY + ScreenScale(2)
	local plateAlpha = btn.disabled and math.floor(alpha * 0.28) or math.floor(alpha * 0.92)

	if (selected) then
		DrawGhostPlate(boxX, boxY, boxW, boxH, WHITE, plateAlpha)
	else
		DrawGhostPlate(boxX, boxY, boxW, boxH, RED, plateAlpha)
	end

	local enColor = Color(BLACK.r, BLACK.g, BLACK.b, math.floor(alpha * 0.92))

	if (btn.disabled and !selected) then
		enColor = Color(40, 12, 12, math.floor(alpha * 0.45))
	end

	DrawSpacedText(en, "ixSignalisMenuEN", x + w * 0.5 + ox, boxY + (boxH - enH) * 0.5, enColor, spacing)
end

local function DrawScrollingReel(text, font, y, width, height, alpha, speed)
	if (!text or text == "") then
		return
	end

	EnsureFonts()
	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	local padY = math.max(1, ScreenScale(1))
	local boxH = math.max(th + padY * 2, ScreenScale(8))
	local boxW = math.min(width * 0.92, ScreenScale(520))
	local boxX = (width - boxW) * 0.5
	local normY = (y + boxH * 0.5) / math.max(height, 1)
	local gx = math.floor(GlitchOffsetX(normY) * width)
	local plateAlpha = math.floor(alpha * 0.92)

	-- Same ghost red plate language as the menu buttons.
	DrawGhostPlate(boxX + gx, y, boxW, boxH, RED, plateAlpha)

	local gap = math.max(ScreenScale(48), boxW * 0.22)
	local cycle = tw + gap
	local scroll = (CurTime() * speed) % cycle
	local textY = y + (boxH - th) * 0.5
	local color = Color(BLACK.r, BLACK.g, BLACK.b, math.floor(alpha * 0.92))
	local x = boxX + gx - scroll

	-- Clip text to the plate so the ticker reads as chrome, not free-floating type.
	render.SetScissorRect(boxX + gx, y, boxX + gx + boxW, y + boxH, true)

	local strength = GlitchActive() and 2 or 1

	while (x < boxX + gx + boxW) do
		if (x + tw > boxX + gx) then
			draw.SimpleText(text, font, x - strength, textY, Color(255, 45, 45, alpha * 0.28), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(text, font, x + strength, textY, Color(45, 140, 255, alpha * 0.2), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(text, font, x, textY, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end

		x = x + cycle
	end

	render.SetScissorRect(0, 0, 0, 0, false)

	return boxH
end

--- Top newscaster scroll lines (config-driven; omitted when empty).
function ix.signalisMenuFX.PaintNewsreels(width, height, alpha)
	alpha = alpha or 255

	local title = string.Trim(tostring(ix.config.Get("signalisTitleScroll", "") or ""))
	local headline = string.Trim(tostring(ix.config.Get("signalisHeadlineScroll", "") or ""))

	if (title == "" and headline == "") then
		return
	end

	EnsureFonts()

	local y = math.floor(height * 0.055) + 200
	local lineGap = math.max(5, ScreenScale(3.5))

	if (title != "") then
		local th = DrawScrollingReel(title, "ixSignalisMenuEN", y, width, height, alpha, 42) or ScreenScale(8)
		y = y + th + lineGap
	end

	if (headline != "") then
		DrawScrollingReel(headline, "ixSignalisMenuEN", y, width, height, math.floor(alpha * 0.9), 54)
	end
end

--- Drawn inside the backdrop RT so barrel distortion includes the bar.
function ix.signalisMenuFX.PaintMenuBar(width, height, alpha, menu)
	alpha = alpha or 255

	if (alpha <= 0) then
		return
	end

	menu = IsValid(menu) and menu or ix.gui.characterMenu

	if (!IsValid(menu) or !IsValid(menu.signalisBar)) then
		return
	end

	local bar = menu.signalisBar

	if (bar._hiddenForSubmenu) then
		return
	end

	EnsureFonts()

	local m = GetBarMetrics(width, height)
	local ox = math.floor(GlitchOffsetX(m.ruleY / height) * width)

	-- Single top rule only (Signalis has no bottom divider).
	surface.SetDrawColor(RED.r, RED.g, RED.b, math.floor(alpha * 0.55))
	surface.DrawRect(m.barX + ox, m.ruleY - 1, m.barW, 1)
	surface.SetDrawColor(RED.r, RED.g, RED.b, alpha)
	surface.DrawRect(m.barX + ox, m.ruleY, m.barW, 1)

	local tick = ScreenScale(2.5)
	surface.SetDrawColor(190, 190, 190, alpha * 0.35)
	surface.DrawRect(m.barX + ox, m.ruleY - tick, 1, tick * 2)
	surface.DrawRect(m.barX + m.barW - 1 + ox, m.ruleY - tick, 1, tick * 2)

	for i = 1, m.count do
		local btn = bar.buttons and bar.buttons[i]
		local bx = m.barX + m.gap + (i - 1) * (m.btnW + m.gap)
		PaintButtonVisual(btn, bx, m.barY, m.btnW, m.barH, alpha, m)
	end
end

-- Invisible hit proxy ----------------------------------------------------------

local BTN = {}

AccessorFunc(BTN, "chinese", "Chinese", FORCE_STRING)
AccessorFunc(BTN, "english", "English", FORCE_STRING)

function BTN:Init()
	self:SetText("")
	self:SetCursor("hand")
	self:SetPaintBackground(false)
	self.hovered = false
	self.chinese = ""
	self.english = ""
	self.disabled = false
	self.flatIndex = 1
end

function BTN:SetDisabled(b)
	self.disabled = b and true or false
	self:SetCursor(self.disabled and "arrow" or "hand")
	self:SetMouseInputEnabled(!self.disabled)
end

function BTN:IsDisabled()
	return self.disabled
end

function BTN:OnCursorEntered()
	if (self.disabled) then
		return
	end

	self.hovered = true
	LocalPlayer():EmitSound("Helix.Rollover")
end

function BTN:OnCursorExited()
	self.hovered = false
end

function BTN:DoClick()
	if (self.disabled) then
		return
	end

	LocalPlayer():EmitSound("Helix.Press")

	if (self.OnSelected) then
		self:OnSelected()
	end
end

function BTN:Paint(width, height)
	-- Visuals are in the RT; proxies stay invisible.
	return true
end

function BTN:Think()
	local menu = self:GetParent() and self:GetParent():GetParent()
	-- Parent chain: btn → bar → characterMenu
	local bar = self:GetParent()

	if (!IsValid(bar)) then
		return
	end

	local w, h = ScrW(), ScrH()
	local fx, fy, fw, fh = GetButtonFlatRect(self.flatIndex or 1, w, h)
	local k = ix.signalisMenuFX.barrelK or 0.42

	-- Flat RT center → screen position under the UV barrel.
	local cu, cv = (fx + fw * 0.5) / w, (fy + fh * 0.5) / h
	local su, sv = BarrelFlatToScreen(cu, cv, k)
	local cx, cy = su * w, sv * h

	local x, y = cu * 2 - 1, cv * 2 - 1
	local r2 = x * x + y * y
	local f = 1 + k * r2
	local zoom = 1 + 2 * k
	local hitW, hitH = fw * zoom / f, fh * zoom / f

	self:SetSize(hitW, hitH)
	self:SetPos(cx - hitW * 0.5, cy - hitH * 0.5)
end

vgui.Register("ixSignalisMenuButton", BTN, "DButton")

local BAR = {}

function BAR:Init()
	self:SetPaintBackgroundEnabled(false)
	self:Dock(FILL)
	self.buttons = {}
	self._hiddenForSubmenu = false
end

function BAR:AddMenuButton(chinese, english, onSelected)
	local btn = self:Add("ixSignalisMenuButton")
	btn:SetChinese(chinese)
	btn:SetEnglish(english)
	btn.OnSelected = onSelected
	btn.flatIndex = #self.buttons + 1
	self.buttons[#self.buttons + 1] = btn
	return btn
end

function BAR:Paint(width, height)
end

function BAR:SetSubmenuHidden(bHidden)
	self._hiddenForSubmenu = bHidden and true or false
	self:SetMouseInputEnabled(!bHidden)

	for _, btn in ipairs(self.buttons or {}) do
		if (IsValid(btn)) then
			btn:SetVisible(!bHidden)
		end
	end
end

vgui.Register("ixSignalisMenuBar", BAR, "EditablePanel")

local function WireHelixActions(menu, bar)
	local main = menu.mainPanel
	local parent = menu

	local function HideBar()
		if (IsValid(bar)) then
			bar:SetSubmenuHidden(true)
		end
	end

	local function ShowBar()
		if (IsValid(bar)) then
			bar:SetSubmenuHidden(false)
		end
	end

	bar:AddMenuButton("《开始》", "BEGIN", function()
		local maximum = hook.Run("GetMaxPlayerCharacter", LocalPlayer()) or ix.config.Get("maxCharacters", 5)

		if (#ix.characters >= maximum) then
			parent:ShowNotice(3, L("maxCharacters"))
			hook.Run("OnCharacterLimitFailure", maximum)
			return
		end

		HideBar()
		main:Dim()
		parent.newCharacterPanel:SetActiveSubpanel("faction", 0)
		parent.newCharacterPanel:SlideUp()
	end)

	local loadBtn = bar:AddMenuButton("《读取》", "LOAD", function()
		HideBar()
		main:Dim()

		if (IsValid(parent.signalisLoad)) then
			parent.signalisLoad:Open()
		elseif (IsValid(parent.loadCharacterPanel)) then
			parent.loadCharacterPanel:SlideUp()
		end
	end)

	if (#ix.characters == 0) then
		loadBtn:SetDisabled(true)
	end

	bar.loadButton = loadBtn

	local extraURL = ix.config.Get("communityURL", "")
	local communityBtn = bar:AddMenuButton("《百科》", "BSIG WIKI", function()
		if (extraURL != "") then
			gui.OpenURL(extraURL)
		else
			parent:ShowNotice(3, "No community URL configured.")
		end
	end)

	if (extraURL == "") then
		communityBtn:SetDisabled(true)
	end

	bar.returnButton = bar:AddMenuButton("《退出》", "EXIT", function()
		if (main.bUsingCharacter) then
			parent:Close()
		else
			RunConsoleCommand("disconnect")
		end
	end)

	bar.UpdateReturnButton = function(_, bValue)
		if (bValue != nil) then
			main.bUsingCharacter = bValue
		end

		if (IsValid(bar.returnButton)) then
			bar.returnButton:SetEnglish(main.bUsingCharacter and "RETURN" or "EXIT")
			bar.returnButton:SetChinese(main.bUsingCharacter and "《返回》" or "《退出》")
		end
	end

	bar:UpdateReturnButton()

	local oldDeleted = menu.OnCharacterDeleted

	menu.OnCharacterDeleted = function(this, character)
		if (isfunction(oldDeleted)) then
			oldDeleted(this, character)
		end

		if (IsValid(bar.loadButton)) then
			bar.loadButton:SetDisabled(#ix.characters == 0)
		end
	end

	-- Restore bar when returning from create/load submenus.
	local oldUndim = main.OnUndim

	main.OnUndim = function(pnl)
		if (isfunction(oldUndim)) then
			oldUndim(pnl)
		end

		ShowBar()
	end

	local oldDim = main.OnDim

	main.OnDim = function(pnl)
		if (isfunction(oldDim)) then
			oldDim(pnl)
		end

		HideBar()
	end
end

function ix.signalisMenuFX.InstallBar(menu)
	if (!IsValid(menu) or !IsValid(menu.mainPanel)) then
		return
	end

	-- Always kill Helix buttons first — even if we already have a Signalis bar.
	local list = menu.mainPanel.mainButtonList

	if (IsValid(list)) then
		list:SetVisible(false)
		list:SetAlpha(0)
		list:SetMouseInputEnabled(false)
		list:SetKeyboardInputEnabled(false)
	end

	if (IsValid(menu.signalisBar)) then
		menu.signalisBar:Remove()
	end

	local bar = vgui.Create("ixSignalisMenuBar", menu)
	bar:SetZPos(50)
	menu.signalisBar = bar

	WireHelixActions(menu, bar)

	local oldUpdate = menu.mainPanel.UpdateReturnButton

	menu.mainPanel.UpdateReturnButton = function(pnl, bValue)
		if (isfunction(oldUpdate)) then
			oldUpdate(pnl, bValue)
		end

		if (IsValid(bar) and bar.UpdateReturnButton) then
			bar:UpdateReturnButton(bValue)
		end
	end

	-- Hit proxies follow reveal alpha via mouse enable; visuals use RT alpha.
	bar:SetAlpha(255)
end
