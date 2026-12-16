if (!CLIENT) then return end

ix.haven = ix.haven or {}
ix.haven.rpgUI = ix.haven.rpgUI or {}

local rpg = ix.haven.rpg
local UI = ix.haven.rpgUI

local BAR_BLUE = Color(92, 155, 215)
local BAR_GREEN = Color(92, 184, 112)
local BAR_OVERFILL = Color(210, 88, 88, 240)
local BAR_UNDERFLOW = Color(168, 108, 220, 240)
local STAT_FRAC = Color(108, 112, 122)
local BAR_RADIUS = 3

local function paintBarFill(barX, barY, barW, barH, fillW, col)
	fillW = math.floor(fillW)

	if (fillW <= 0) then
		return
	end

	if (fillW >= barW) then
		draw.RoundedBox(BAR_RADIUS, barX, barY, barW, barH, col)
	else
		draw.RoundedBoxEx(BAR_RADIUS, barX, barY, fillW, barH, col, true, false, true, false)
	end
end

local function paintBarFillAt(barX, barY, barW, barH, startOffset, fillW, col)
	startOffset = math.Clamp(math.floor(startOffset), 0, barW)
	fillW = math.Clamp(math.floor(fillW), 0, barW - startOffset)

	if (fillW <= 0) then
		return
	end

	local x = barX + startOffset

	if (startOffset <= 0 and fillW >= barW) then
		draw.RoundedBox(BAR_RADIUS, barX, barY, barW, barH, col)
	elseif (startOffset <= 0) then
		draw.RoundedBoxEx(BAR_RADIUS, barX, barY, fillW, barH, col, true, false, true, false)
	elseif (startOffset + fillW >= barW) then
		draw.RoundedBoxEx(BAR_RADIUS, x, barY, fillW, barH, col, false, true, false, true)
	else
		surface.SetDrawColor(col)
		surface.DrawRect(x, barY, fillW, barH)
	end
end

--- Full-height left schema stripe for compact skill rows.
local function paintSchemaStripeMiniRow(h, accent, th)
	local stripeW = 4
	local col = Color(accent.r, accent.g, accent.b, accent.a or 255)

	h = math.max(0, math.floor(h))

	if (h <= 0) then
		return
	end

	-- Single left-rounded capsule (both corners); avoids disjoint arc polys at row height.
	draw.RoundedBoxEx(th.cardRadius, 0, 0, stripeW, h, col, true, false, true, false)
end

local function paintLeftSchemaStripe(x, y, stripeW, stripeH, accent, cornerRadius)
	stripeW = math.max(1, math.floor(stripeW or 4))
	stripeH = math.max(1, math.floor(stripeH))
	cornerRadius = math.min(math.max(tonumber(cornerRadius) or 0, 0), stripeW, stripeH)

	if (cornerRadius > 0) then
		draw.RoundedBoxEx(cornerRadius, x, y, stripeW, stripeH, accent, false, false, true, false)
	else
		surface.SetDrawColor(accent)
		surface.DrawRect(x, y, stripeW, stripeH)
	end
end

local function paintSchemaTopLine(x, y, lineW, lineH, accent)
	lineW = math.max(0, math.floor(lineW))
	lineH = math.max(1, math.floor(lineH or 2))

	if (lineW <= 0) then
		return
	end

	surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
	surface.DrawRect(x, y, lineW, lineH)
end

function UI.Theme()
	local t = (ix.itemforge and ix.itemforge.themes and ix.itemforge.themes.default) or {}

	return {
		frameBg = t.frameBg or Color(28, 30, 36, 252),
		frameRadius = t.frameRadius or 12,
		contentBg = t.contentBg or Color(32, 35, 42, 255),
		cardBg = t.cardBg or Color(40, 44, 52, 255),
		cardRadius = t.cardRadius or 8,
		listHeaderBg = t.listHeaderBg or Color(50, 54, 64, 255),
		listText = t.listText or Color(230, 232, 240),
		listTextDim = t.listTextDim or Color(160, 164, 176),
		inputBg = t.inputBg or Color(24, 26, 32, 255),
		inputBorder = t.inputBorder or Color(70, 74, 88, 255),
	}
end

function UI.Accent()
	return ix.config.Get("color", Color(200, 60, 60))
end

function UI.MenuTitleFont()
	return "ixSf2eTitle"
end

function UI.TraitLabel(def)
	if (!def or !def.name) then
		return "?"
	end

	local ok, phrase = pcall(L, def.name)

	if (!ok or !phrase or phrase == "" or phrase == def.name) then
		return def.name
	end

	return phrase
end

function UI.StyleSlider(slider, th)
	slider.Label:SetVisible(false)
	slider.TextArea:SetVisible(false)

	if (IsValid(slider.Slider)) then
		slider.Slider.Paint = function(me, w, h)
			draw.RoundedBox(4, 0, math.floor(h * 0.5) - 2, w, 4, th.inputBg)
			surface.SetDrawColor(th.inputBorder)
			surface.DrawOutlinedRect(0, math.floor(h * 0.5) - 2, w, 4, 1)
		end
	end
end

function UI.BindScrollPaint(scroll)
	function scroll:Paint(w, h)
		local x, y = self:LocalToScreen(0, 0)
		render.SetScissorRect(x, y, x + w, y + h, true)
	end

	function scroll:PaintOver(w, h)
		render.SetScissorRect(0, 0, 0, 0, false)
	end
end

function UI.OverlevelMaximum()
	return rpg.OverlevelMaximum()
end

function UI.EffectiveMax(baseMax)
	return rpg.EffectiveMax(baseMax)
end

--- Blue below base max, full green at base max, schema overshield from the left for (max .. max*om] only.
-- Derived mode: green fill uses combined total; purple underflow when total < 0 (docked left, shrinks as debt grows).
function UI.PaintProgressBar(barX, barY, barW, barH, value, maximum, accent, th, languageMode, barOpts)
	barOpts = istable(barOpts) and barOpts or {}
	maximum = math.max(tonumber(maximum) or 1, 1)

	draw.RoundedBox(BAR_RADIUS, barX, barY, barW, barH, th.inputBg)

	local function paintUnderflow(debt, baseMax, col)
		debt = math.max(tonumber(debt) or 0, 0)
		baseMax = math.max(tonumber(baseMax) or 1, 1)

		local fillW = barW * math.Clamp((baseMax - debt) / baseMax, 0, 1)

		if (fillW > 0) then
			paintBarFill(barX, barY, barW, barH, fillW, col)
		end
	end

	if (barOpts.derivedMode) then
		local total = math.floor(tonumber(barOpts.total) or tonumber(barOpts.allocated) or tonumber(value) or 0)
		local baseMax = maximum
		local totalMax = math.max(tonumber(barOpts.totalMaximum) or baseMax, baseMax)
		local derivedMax = math.max(totalMax - baseMax, 0)
		local underCol = barOpts.underflowColor or BAR_UNDERFLOW

		if (total < 0) then
			paintUnderflow(-total, baseMax, underCol)
		elseif (total > 0) then
			local greenFill = barW * math.Clamp(total / baseMax, 0, 1)

			if (greenFill > 0) then
				paintBarFill(barX, barY, barW, barH, greenFill, BAR_GREEN)
			end
		end

		if (total > baseMax and derivedMax > 0) then
			local overAmount = math.min(total, totalMax) - baseMax
			local redFill = barW * math.Clamp(overAmount / derivedMax, 0, 1)

			if (redFill > 0) then
				paintBarFill(barX, barY, barW, barH, redFill, BAR_OVERFILL)
			end
		end

		return
	end

	value = math.floor(tonumber(value) or 0)

	if (barOpts.allowNegative and value < 0) then
		paintUnderflow(-value, maximum, barOpts.underflowColor or BAR_OVERFILL)
		return
	end

	value = math.max(value, 0)

	if (languageMode) then
		local ratio = math.Clamp(value / 100, 0, 1)
		local fill = (value >= 100) and BAR_GREEN or BAR_BLUE
		paintBarFill(barX, barY, barW, barH, barW * ratio, fill)
		return
	end

	if (value < maximum) then
		paintBarFill(barX, barY, barW, barH, barW * (value / maximum), BAR_BLUE)
		return
	end

	paintBarFill(barX, barY, barW, barH, barW, BAR_GREEN)

	local om = UI.OverlevelMaximum()

	if (om <= 1 or value <= maximum) then
		return
	end

	local overRange = maximum * (om - 1)

	if (overRange <= 0) then
		return
	end

	local overRatio = math.Clamp((value - maximum) / overRange, 0, 1)
	paintBarFill(barX, barY, barW, barH, barW * overRatio, Color(accent.r, accent.g, accent.b, 240))
end

local function paintHeaderAccents(w, h, accent, th, whiteOutline)
	if (whiteOutline) then
		surface.SetDrawColor(220, 224, 235, 200)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		return
	end

	local r = th.cardRadius
	local stripeW = 4
	local topH = 2
	local stripeCol = Color(accent.r, accent.g, accent.b, 220)

	surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
	surface.DrawRect(0, 0, w, topH)

	if (h > topH) then
		paintLeftSchemaStripe(0, topH, stripeW, h - topH, stripeCol, r)
	end
end

function UI.StyleHelixTooltip(tooltip)
	if (!tooltip) then
		return
	end

	if (tooltip.SetBackgroundColor) then
		tooltip:SetBackgroundColor(Color(18, 22, 30, 252))
	end
end

function UI.AddCategoryHeader(parent, label, accent, th, topMargin, isFirst, opts)
	opts = opts or {}
	local hdr = parent:Add("Panel")
	hdr:Dock(TOP)
	hdr:SetTall(44)
	hdr:DockMargin(0, topMargin or 6, 0, 6)
	local whiteOutline = opts.whiteOutline == true

	hdr.Paint = function(me, w, h)
		local r = th.cardRadius
		local headerBg = IsColor(opts.headerBg) and opts.headerBg or th.listHeaderBg
		draw.RoundedBoxEx(r, 0, 0, w, h, headerBg, false, false, true, true)
		paintHeaderAccents(w, h, accent, th, whiteOutline)
	end

	local catLbl = hdr:Add("DLabel")
	catLbl:SetFont("ixSf2eBody")
	catLbl:SetText(label)
	catLbl:SetTextColor(th.listText)
	catLbl:Dock(FILL)
	catLbl:DockMargin(14, 0, 8, 0)
	catLbl:SetContentAlignment(4)

	if (isstring(opts.rightText) and opts.rightText != "") then
		local rightLbl = hdr:Add("DLabel")
		rightLbl:SetFont("ixSf2eSmall")
		rightLbl:SetText(opts.rightText)
		rightLbl:SetTextColor(th.listTextDim)
		rightLbl:Dock(RIGHT)
		rightLbl:DockMargin(0, 0, 14, 0)
		rightLbl:SetContentAlignment(6)
		surface.SetFont("ixSf2eSmall")
		rightLbl:SetWide(select(1, surface.GetTextSize(opts.rightText)) + 8)
		catLbl:DockMargin(14, 0, 8, 0)
	elseif (opts.rightLabel) then
		local btn = hdr:Add("DButton")
		btn:SetText("")
		btn:SetFont("ixSf2eSmall")
		btn:SetCursor("hand")
		btn:Dock(RIGHT)
		surface.SetFont("ixSf2eSmall")
		local tw = select(1, surface.GetTextSize(opts.rightLabel))
		btn:SetWide(math.Clamp(tw + 28, 108, 156))
		btn:SetTall(math.max(28, hdr:GetTall() - 16))
		btn:DockMargin(0, 8, 14, 8)
		btn._label = opts.rightLabel
		btn.Paint = function(me, bw, bh)
			local hov = me:IsHovered()
			draw.RoundedBox(4, 0, 0, bw, bh, hov and Color(44, 48, 58, 255) or Color(34, 38, 48, 255))
			surface.SetDrawColor(accent.r, accent.g, accent.b, hov and 220 or 150)
			surface.DrawOutlinedRect(0, 0, bw, bh, 1)
			draw.SimpleText(me._label, me:GetFont() or "ixSf2eSmall", bw * 0.5, bh * 0.5, Color(248, 250, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		btn.DoClick = opts.onRightClick or function() end
		catLbl:DockMargin(14, 0, 8, 0)
	end

	return hdr
end

function UI.PaintAllocatePlus(me, w, h, hovered)
	draw.RoundedBox(4, 0, 0, w, h, hovered and Color(38, 72, 48, 255) or Color(28, 52, 36, 255))
	surface.SetDrawColor(92, 184, 112, hovered and 255 or 210)
	surface.DrawOutlinedRect(0, 0, w, h, 1)

	local cx = math.floor(w * 0.5)
	local cy = math.floor(h * 0.5)
	local arm = math.max(3, math.floor(math.min(w, h) * 0.2))

	surface.SetDrawColor(255, 255, 255, 255)
	surface.DrawRect(cx - arm, cy - 1, arm * 2 + 1, 2)
	surface.DrawRect(cx - 1, cy - arm, 2, arm * 2 + 1)
end

function UI.AddLanguageGroupHeader(parent, label, accent, th)
	local hdr = parent:Add("Panel")
	hdr:Dock(TOP)
	hdr:SetTall(32)
	hdr:DockMargin(14, 8, 14, 2)
	hdr.Paint = function(me, w, h)
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, Color(36, 38, 48, 252))
		surface.SetDrawColor(accent.r, accent.g, accent.b, 100)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
		surface.DrawRect(0, 0, 4, h)
		surface.SetDrawColor(0, 0, 0, 72)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	local catLbl = hdr:Add("DLabel")
	catLbl:SetFont("ixSf2eSmall")
	catLbl:SetText(label)
	catLbl:SetTextColor(th.listText)
	catLbl:Dock(FILL)
	catLbl:DockMargin(12, 0, 8, 0)
	catLbl:SetContentAlignment(4)

	return hdr
end

function UI.AddInteractiveLanguageRow(parent, title, value, maximum, detail, accent, th, opts)
	opts = opts or {}
	local row = parent:Add("Panel")
	row:Dock(TOP)
	row:SetTall(42)
	row:DockMargin(14, 0, 14, 6)
	row.title = tostring(title or "?")
	row.value = math.max(tonumber(value) or 0, 0)
	row.maximum = math.max(tonumber(maximum) or 1, 1)
	row.detail = tostring(detail or "")
	row.isDefault = opts.isDefault == true
	row.clickable = opts.clickable == true
	row:SetMouseInputEnabled(row.clickable)

	if (row.clickable) then
		row:SetCursor("hand")
	end

	row.Paint = function(me, w, h)
		local bg = me.isDefault and Color(38, 44, 54, 255) or th.cardBg
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, bg)
		surface.SetDrawColor(0, 0, 0, 35)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		if (me.isDefault) then
			surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
			surface.DrawRect(0, 0, 3, h)
		end

		if (me.clickable and me:IsHovered()) then
			surface.SetDrawColor(255, 255, 255, 12)
			surface.DrawRect(0, 0, w, h)
		end

		local barX, barW = 10, w - 20
		local barY, barH = h - 14, 6
		local sx, sy = me:LocalToScreen(barX, barY)

		render.SetScissorRect(sx, sy, sx + barW, sy + barH, true)
		UI.PaintProgressBar(barX, barY, barW, barH, me.value, me.maximum, accent, th, true)
		render.SetScissorRect(0, 0, 0, 0, false)

		draw.SimpleText(me.title, "ixSf2eSmall", barX, 10, th.listText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if (me.detail != "") then
			draw.SimpleText(me.detail, "ixSf2eSmall", w - 12, 10, STAT_FRAC, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	if (opts.onClick) then
		function row:OnMousePressed(mc)
			if (mc == MOUSE_LEFT and self.clickable) then
				opts.onClick(self)
			end
		end
	end

	return row
end

function UI.AddReadOnlyStatRow(parent, title, value, maximum, detail, accent, th, opts)
	opts = opts or {}
	local nested = opts.nested == true
	local row = parent:Add("Panel")
	row:Dock(TOP)
	row:SetTall(nested and 38 or 42)
	row:DockMargin(nested and 32 or 14, 0, 14, nested and 4 or 6)
	row.title = tostring(title or "?")
	row.maximum = math.max(tonumber(maximum) or 1, 1)
	row.detail = tostring(detail or "")
	row.languageMode = opts.languageMode == true
	row.derivedMode = opts.derivedMode == true

	if (row.derivedMode) then
		row.allocated = math.floor(tonumber(opts.allocated) or tonumber(value) or 0)
		row.total = math.floor(tonumber(opts.total) or row.allocated)
		row.value = row.allocated
	else
		row.value = math.max(tonumber(value) or 0, 0)
		row.allocated = math.max(tonumber(opts.allocated) or row.value, 0)
		row.total = math.max(tonumber(opts.total) or row.allocated, 0)
	end

	row.totalMaximum = math.max(tonumber(opts.totalMaximum) or row.maximum, row.maximum)
	row.nested = nested
	row.schemaStripe = opts.schemaStripe == true

	local barOffset = 10
	local allocSize = 20

	if (isfunction(opts.onAllocate)) then
		local allocX = row.schemaStripe and 18 or 12
		local allocBtn = row:Add("DButton")

		allocBtn:SetText("")
		allocBtn:SetSize(allocSize, allocSize)
		allocBtn:SetPos(allocX, math.floor((row:GetTall() - allocSize) * 0.5))
		allocBtn:SetZPos(20)
		allocBtn:SetMouseInputEnabled(true)
		allocBtn:SetCursor("hand")
		allocBtn:MoveToFront()
		allocBtn.Paint = function(me, bw, bh)
			UI.PaintAllocatePlus(me, bw, bh, me:IsHovered())
		end
		allocBtn.DoClick = opts.onAllocate

		row._allocBtn = allocBtn
		row._allocX = allocX

		function row:PerformLayout(w, h)
			if (IsValid(self._allocBtn)) then
				self._allocBtn:SetSize(allocSize, allocSize)
				self._allocBtn:SetPos(self._allocX, math.floor((h - allocSize) * 0.5))
			end
		end

		row:SetMouseInputEnabled(false)
		barOffset = allocX + allocSize + 8
	else
		row:SetMouseInputEnabled(true)
	end

	row.Paint = function(me, w, h)
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.cardBg)

		if (me.schemaStripe) then
			paintSchemaStripeMiniRow(h, UI.Accent(), th)
		end

		surface.SetDrawColor(0, 0, 0, 35)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		local barX, barW = barOffset, w - barOffset - 10
		local barY, barH = h - 14, 6
		local sx, sy = me:LocalToScreen(barX, barY)

		render.SetScissorRect(sx, sy, sx + barW, sy + barH, true)

		if (me.derivedMode) then
			UI.PaintProgressBar(barX, barY, barW, barH, me.allocated, me.maximum, accent, th, false, {
				derivedMode = true,
				allocated = me.allocated,
				total = me.total,
				totalMaximum = me.totalMaximum,
				underflowColor = BAR_UNDERFLOW
			})
		else
			UI.PaintProgressBar(barX, barY, barW, barH, me.value, me.maximum, accent, th, me.languageMode)
		end

		render.SetScissorRect(0, 0, 0, 0, false)

		local titleColor = me.nested and Color(math.min(th.listText.r + 14, 255), math.min(th.listText.g + 14, 255), math.min(th.listText.b + 14, 255)) or th.listText
		draw.SimpleText(me.title, "ixSf2eSmall", barX, 10, titleColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local rightText = me.detail

		if (rightText == "" and me.derivedMode) then
			rightText = string.format("%d/%d (%d)", me.allocated, me.maximum, me.total)
		elseif (rightText == "" and !me.languageMode and opts.showFraction != false) then
			rightText = string.format("%d/%d", me.value, me.maximum)
		end

		if (rightText != "") then
			draw.SimpleText(rightText, "ixSf2eSmall", w - 12, 10, STAT_FRAC, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	row:InvalidateLayout(true)

	return row
end

function UI.AddTraitListRow(parent, title, th)
	local row = parent:Add("Panel")
	row:Dock(TOP)
	row:SetTall(36)
	row:DockMargin(18, 0, 14, 4)
	row:SetMouseInputEnabled(true)
	row.Paint = function(me, w, h)
		draw.RoundedBox(th.cardRadius, 0, 0, w, h, th.cardBg)
		surface.SetDrawColor(0, 0, 0, 28)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		draw.SimpleText("- " .. tostring(title or "?"), "ixSf2eSmall", 10, h * 0.5, th.listText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	return row
end

function UI.PaintBoolCheck(me, w, h, checked, th, square)
	local pad = 2
	local x, y, cw, ch = pad, pad, w - pad * 2, h - pad * 2
	local border = Color(78, 82, 96, 255)
	local r = square and 0 or 5

	if (!checked) then
		draw.RoundedBox(r, x, y, cw, ch, th.inputBg)
		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
	else
		draw.RoundedBox(r, x, y, cw, ch, Color(28, 48, 34, 255))
		surface.SetDrawColor(120, 210, 140, 255)
		surface.DrawOutlinedRect(x, y, cw, ch, 1)
		draw.SimpleText("✓", "ixSf2eSmall", x + cw * 0.5, y + ch * 0.5 + 1, Color(200, 255, 212, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function UI.StylizePropertyTabs(sheet, accent)
	if (!IsValid(sheet) or !sheet.Items or sheet._havenTabsStyled) then
		return
	end

	sheet._havenTabsStyled = true

	local scrollerTall = 0

	if (IsValid(sheet.tabScroller)) then
		sheet.tabScroller:DockMargin(0, 0, 0, 10)
		sheet.tabScroller:DockPadding(0, 0, 0, 0)
		sheet.tabScroller.Paint = function() end
	end

	for _, item in ipairs(sheet.Items) do
		local tab = item and item.Tab

		if (IsValid(tab)) then
			local label = tab._havenTabLabel

			if (!isstring(label) or label == "") then
				label = tab:GetText() or ""

				if (label == "") then
					label = item.Name or item.name or "?"
				end

				tab._havenTabLabel = label
			end

			tab:SetFont("ixSf2eSmall")
			tab:SetTextColor(color_white)
			tab:SetText(label)
			tab:DockMargin(0, 0, 10, 0)

			surface.SetFont("ixSf2eSmall")
			local tw, th = surface.GetTextSize(label)
			local tabH = math.max(34, th + 16)
			local tabW = math.max(80, tw + 24)

			tab:SetTall(tabH)
			tab:SetWide(tabW)
			scrollerTall = math.max(scrollerTall, tabH)

			local tabLabel = label

			tab.Paint = function(this, w, h)
				local active = this:GetPropertySheet() and this:GetPropertySheet():GetActiveTab() == this
				local paintH = active and math.max(8, h - 2) or h
				local paintW = math.max(8, w - 2)
				local bg = active and Color(accent.r, accent.g, accent.b, 200) or Color(38, 44, 56, 170)

				draw.RoundedBox(4, 0, 0, paintW, paintH, bg)

				if (active) then
					surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
					surface.DrawRect(0, paintH, paintW, 2)
				end

				draw.SimpleText(tabLabel, "ixSf2eSmall", paintW * 0.5, h * 0.5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

				return true
			end
		end
	end

	if (IsValid(sheet.tabScroller)) then
		sheet.tabScroller:SetTall(math.max(34, scrollerTall))
		sheet.tabScroller:InvalidateLayout(true)
	end

	sheet:InvalidateLayout(true)
end

function UI.PaintCharacterPanelShell(panel, title, accent, th)
	local top = panel.paddingTop or 48
	local titleY = math.floor(top * 0.5)
	local lineY = top - 4
	local lineH = 2
	local stripeW = 4
	local stripeCol = Color(accent.r, accent.g, accent.b, 220)

	panel.Paint = function(me, w, h)
		draw.RoundedBox(th.frameRadius, 0, 0, w, h, Color(14, 16, 24, 255))

		surface.SetFont(UI.MenuTitleFont())
		local titleW = surface.GetTextSize(title or "")
		local textStartX = 14
		local solidEnd = textStartX + titleW + 14
		local fadeLen = 40

		surface.SetDrawColor(stripeCol)
		surface.DrawRect(0, 0, stripeW, lineY)

		surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
		surface.DrawRect(0, lineY, solidEnd, lineH)

		for i = 0, fadeLen do
			local t = i / fadeLen
			local alpha = math.floor(255 * (1 - t) * (1 - t))
			surface.SetDrawColor(accent.r, accent.g, accent.b, alpha)
			surface.DrawRect(solidEnd + i, lineY, 1, lineH)
		end

		draw.SimpleText(title, UI.MenuTitleFont(), textStartX, titleY, Color(252, 253, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end
