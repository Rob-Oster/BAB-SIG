-- Copy-pasteable UI presets inspired by ixcraftcooking's Taste help menu:
-- dark panels, accent headers, striped data tables with left color rails.

ix.handbook = ix.handbook or {}
ix.handbook.ui = ix.handbook.ui or {}

local UI = ix.handbook.ui

function UI.Scale()
	return math.Clamp(ScrH() / 1080, 0.92, 1.28)
end

function UI.Accent()
	return ix.config.Get("color") or Color(90, 120, 200)
end

function UI.SearchTheme()
	local t = (ix.itemforge and ix.itemforge.themes and ix.itemforge.themes.default) or {}

	return {
		bg = t.inputBg or Color(22, 24, 30, 255),
		border = t.inputBorder or Color(64, 68, 82, 255),
		focus = UI.Accent(),
		radius = t.btnRadius or 8,
	}
end

local function dockPadding(pnl)
	if (!IsValid(pnl) or !pnl.GetDockPadding) then
		return 0, 0
	end

	local l, _, r, _ = pnl:GetDockPadding()

	return l or 0, r or 0
end

--- Wrapped height via Helix wrap. Avoids DLabel SizeToContents at tiny widths (invisible skyscraper text).
function UI.MeasureWrappedHeight(text, font, maxWidth, lineExtra)
	text = tostring(text or "")
	font = font or "ixSmallFont"
	maxWidth = math.max(tonumber(maxWidth) or 0, 64)
	lineExtra = tonumber(lineExtra) or 2

	surface.SetFont(font)

	local lines

	if (ix.util and isfunction(ix.util.WrapText)) then
		lines = ix.util.WrapText(text, maxWidth, font) or {text}
	else
		lines = {text}
	end

	if (#lines == 0) then
		lines = {""}
	end

	local _, lineH = surface.GetTextSize("Ay")

	return (#lines * (lineH + lineExtra)) - lineExtra, lines
end

local function fitWrappedLabel(lbl, wide)
	if (!IsValid(lbl) or !lbl.GetWrap or !lbl:GetWrap()) then
		return
	end

	wide = math.max(tonumber(wide) or 0, 0)

	if (wide < 64) then
		return
	end

	lbl:SetWide(wide)
	lbl:SetTall(math.max(1, select(1, UI.MeasureWrappedHeight(lbl:GetText() or "", lbl:GetFont() or "ixSmallFont", wide, 1))))
end

--- Force wrapped labels to compute height against a real width, then size parents' HEIGHT only.
-- Never SizeToChildren(true, …): that shrinks panel width to content and collapses the reader chrome.
local function fitPanelTree(pnl, availWide)
	if (!IsValid(pnl) or pnl._handbookNoFit) then
		return
	end

	availWide = tonumber(availWide) or pnl:GetWide() or 0

	if (availWide < 64 and IsValid(pnl:GetParent())) then
		availWide = pnl:GetParent():GetWide() or availWide
	end

	if (availWide < 64) then
		return
	end

	local padL, padR = dockPadding(pnl)
	local innerWide = math.max(64, availWide - padL - padR)

	for _, child in ipairs(pnl:GetChildren()) do
		if (!IsValid(child) or !child:IsVisible() or child._handbookNoFit) then
			continue
		end

		local ml, _, mr = 0, 0, 0

		if (child.GetDockMargin) then
			ml, _, mr = child:GetDockMargin()
		end

		local childWide = math.max(64, innerWide - (ml or 0) - (mr or 0))

		if (isfunction(child._handbookFit)) then
			child:_handbookFit(childWide)
		else
			fitWrappedLabel(child, childWide)
			fitPanelTree(child, childWide)
		end
	end

	if (isfunction(pnl.SizeToChildren)) then
		pnl:SizeToChildren(false, true)
	end

	-- Restore paint-only / chrome panels SizeToChildren may have collapsed.
	for _, child in ipairs(pnl:GetChildren()) do
		if (IsValid(child) and tonumber(child._handbookChromeTall)) then
			child:SetTall(child._handbookChromeTall)
		end
	end
end

--- Size article body panels after wrapped labels settle. Pass bodyHost, not the reader shell.
function UI.SizeSection(wrap, extraPad)
	if (!IsValid(wrap)) then
		return
	end

	local wide = wrap:GetWide()

	if (IsValid(wrap:GetParent())) then
		local parent = wrap:GetParent()
		local pl, pr = dockPadding(parent)
		local ml, _, mr = 0, 0, 0

		if (wrap.GetDockMargin) then
			ml, _, mr = wrap:GetDockMargin()
		end

		local parentInner = math.max(64, parent:GetWide() - pl - pr - (ml or 0) - (mr or 0))

		if (wide < 64 or parentInner > wide) then
			wide = parentInner
		end
	end

	wide = math.max(64, wide or 0)
	fitPanelTree(wrap, wide)

	local pad = (extraPad or 18) * UI.Scale()
	wrap:SetTall(math.max(wrap:GetTall() + pad, 1))
end

--- Height of a reader shell from its docked children (chrome + body), without touching widths.
function UI.SizeReaderShell(reader, extraPad)
	if (!IsValid(reader)) then
		return
	end

	local padL, padT, padR, padB = 0, 0, 0, 0

	if (reader.GetDockPadding) then
		padL, padT, padR, padB = reader:GetDockPadding()
	end

	-- Keep full width of the help scroll container.
	if (IsValid(reader:GetParent())) then
		reader:SetWide(reader:GetParent():GetWide())
	end

	local innerWide = math.max(8, reader:GetWide() - (padL or 0) - (padR or 0))
	local total = (padT or 0) + (padB or 0)

	for _, child in ipairs(reader:GetChildren()) do
		if (!IsValid(child) or !child:IsVisible()) then
			continue
		end

		local cml, cmt, cmr, cmb = 0, 0, 0, 0

		if (child.GetDockMargin) then
			cml, cmt, cmr, cmb = child:GetDockMargin()
		end

		-- Stretch chrome / body to shell width; never shrink them to text size.
		if (child:GetDock() == TOP or child:GetDock() == FILL) then
			child:SetWide(math.max(8, innerWide - (cml or 0) - (cmr or 0)))
		end

		if (tonumber(child._handbookChromeTall)) then
			child:SetTall(child._handbookChromeTall)
		elseif (child._handbookNoFit and (child:GetTall() or 0) < 1 and isfunction(child.SizeToContents)) then
			child:SizeToContents()
		end

		total = total + (cmt or 0) + math.max(child:GetTall() or 0, 0) + (cmb or 0)
	end

	local pad = (extraPad or 12) * UI.Scale()
	reader:SetTall(math.max(total + pad, 1))
end

--- Re-fit article body over a few frames, then size the reader shell height.
function UI.ScheduleFit(bodyHost, extraPad, onDone)
	if (!IsValid(bodyHost)) then
		return
	end

	local delays = {0, 0.05, 0.2}

	for i, delay in ipairs(delays) do
		timer.Simple(delay, function()
			if (!IsValid(bodyHost)) then
				return
			end

			UI.SizeSection(bodyHost, extraPad)

			local reader = bodyHost:GetParent()

			if (IsValid(reader) and reader._handbookReader) then
				UI.SizeReaderShell(reader, 12)
			end

			if (i == #delays and isfunction(onDone)) then
				onDone()
			end
		end)
	end
end

--- Dark inset section with accent title. Returns the section panel.
function UI.AddSection(parent, title)
	local scale = UI.Scale()
	local wrap = parent:Add("DPanel")

	wrap:Dock(TOP)
	wrap:DockMargin(0, 0, 0, 10 * scale)
	wrap:DockPadding(10, 8, 10, 10)
	wrap.Paint = function(_, w, h)
		surface.SetDrawColor(0, 0, 0, 66)
		surface.DrawRect(0, 0, w, h)
	end

	local head = wrap:Add("DLabel")
	head:SetFont("ixMediumLightFont")
	head:SetText(title or "")
	head:SetTextColor(UI.Accent())
	head:SetExpensiveShadow(1, color_black)
	head:Dock(TOP)
	head:SizeToContents()

	return wrap
end

function UI.AddWrappedLabel(parent, text, font, color, marginTop, marginBottom)
	local scale = UI.Scale()
	local lbl = parent:Add("DLabel")

	lbl:SetFont(font or "ixSmallFont")
	lbl:SetText(text or "")
	lbl:SetTextColor(color or color_white)
	lbl:SetWrap(true)
	lbl:SetAutoStretchVertical(true)
	lbl:Dock(TOP)
	lbl:DockMargin(0, (marginTop or 4) * scale, 0, (marginBottom or 2) * scale)
	lbl._baseTextColor = color or color_white

	return lbl
end

local function paintWrappedLines(text, font, x, y, color, maxW)
	local _, lines = UI.MeasureWrappedHeight(text, font, maxW, 1)
	surface.SetFont(font)
	local _, lineH = surface.GetTextSize("Ay")

	for _, line in ipairs(lines) do
		draw.SimpleText(line, font, x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + lineH + 1
	end

	return y
end

--- Paragraph with optional **lead-in** (first bold span rendered in accent).
-- Painted like callouts so text cannot vanish when DLabel auto-stretch fights our fitter.
function UI.AddRichParagraph(parent, text, options)
	options = options or {}
	local scale = UI.Scale()
	local accent = UI.Accent()
	local bodyColor = options.color or Color(220, 222, 230)
	local top = options.marginTop or 8
	local bottom = options.marginBottom or 10
	local bodyFont = options.font or "ixSmallFont"
	local leadFont = options.leadFont or "ixMediumLightFont"
	local HB = ix.handbook
	text = tostring(text or "")

	local lead, rest = string.match(text, "^%*%*(.-)%*%*%s*(.*)$")
	local leadText = lead and HB.StripInlineMarkup(lead) or nil
	local bodyText

	if (leadText and leadText != "") then
		bodyText = (rest and rest != "") and HB.StripInlineMarkup(rest) or ""
	else
		leadText = nil
		bodyText = HB.StripInlineMarkup(text)
	end

	local wrap = parent:Add("Panel")
	wrap:Dock(TOP)
	wrap:DockMargin(0, top * scale, 0, bottom * scale)
	wrap._findText = string.lower((leadText or "") .. " " .. (bodyText or ""))
	wrap._handbookLead = leadText
	wrap._handbookBody = bodyText
	wrap._handbookLeadFont = leadFont
	wrap._handbookBodyFont = bodyFont
	wrap._handbookBodyColor = bodyColor
	wrap._handbookLeadGap = (leadText and leadText != "") and math.floor(4 * scale) or 0

	wrap._handbookFit = function(pnl, wide)
		wide = math.max(tonumber(wide) or pnl:GetWide() or 0, 64)
		local tall = 0

		if (pnl._handbookLead and pnl._handbookLead != "") then
			tall = tall + select(1, UI.MeasureWrappedHeight(pnl._handbookLead, pnl._handbookLeadFont, wide, 1))
			tall = tall + (pnl._handbookLeadGap or 0)
		end

		if (pnl._handbookBody and pnl._handbookBody != "") then
			tall = tall + select(1, UI.MeasureWrappedHeight(pnl._handbookBody, pnl._handbookBodyFont, wide, 1))
		end

		pnl:SetWide(wide)
		pnl:SetTall(math.max(tall, 1))
	end

	wrap.PerformLayout = function(pnl, w, h)
		w = math.max(w or pnl:GetWide() or 0, 0)

		if (w >= 64) then
			pnl:_handbookFit(w)
		elseif ((pnl:GetTall() or 0) < 1) then
			pnl:_handbookFit(math.max(IsValid(pnl:GetParent()) and pnl:GetParent():GetWide() or 0, 320))
		end
	end

	wrap._setFindState = function(pnl, matched, filtering)
		pnl:SetAlpha((filtering and !matched) and 55 or 255)
		pnl._findHit = matched and filtering or false
	end

	wrap.Paint = function(pnl, w, h)
		if (w < 4) then
			return
		end

		if (pnl._findHit) then
			surface.SetDrawColor(accent.r, accent.g, accent.b, 28)
			surface.DrawRect(0, 0, w, h)
		end

		local y = 0

		if (pnl._handbookLead and pnl._handbookLead != "") then
			y = paintWrappedLines(pnl._handbookLead, pnl._handbookLeadFont, 0, y, accent, w)
			y = y + (pnl._handbookLeadGap or 0)
		end

		if (pnl._handbookBody and pnl._handbookBody != "") then
			paintWrappedLines(pnl._handbookBody, pnl._handbookBodyFont, 0, y, pnl._handbookBodyColor or bodyColor, w)
		end
	end

	wrap:_handbookFit(math.max(IsValid(parent) and parent:GetWide() or 0, 320))

	return wrap
end

--- One handbook list item. The marker stays put; wrapped lines hang under the text.
function UI.AddBullet(parent, text)
	local scale = UI.Scale()
	local accent = UI.Accent()
	local HB = ix.handbook
	local bodyColor = Color(220, 222, 230)
	local font = "ixSmallFont"
	text = HB.StripInlineMarkup and HB.StripInlineMarkup(text) or tostring(text or "")

	local wrap = parent:Add("Panel")
	wrap:Dock(TOP)
	wrap:DockMargin(math.floor(4 * scale), math.floor(2 * scale), 0, math.floor(2 * scale))
	wrap._findText = string.lower(text)
	wrap._handbookBody = text
	wrap._handbookFont = font

	wrap._handbookFit = function(pnl, wide)
		wide = math.max(tonumber(wide) or pnl:GetWide() or 0, 64)
		surface.SetFont(font)
		local markerW = surface.GetTextSize("•")
		local indent = markerW + math.floor(8 * scale)
		local textW = math.max(8, wide - indent)
		local tall = select(1, UI.MeasureWrappedHeight(pnl._handbookBody or "", font, textW, 1))
		pnl._handbookIndent = indent
		pnl:SetWide(wide)
		pnl:SetTall(math.max(tall, 1))
	end

	wrap.PerformLayout = function(pnl, w)
		w = math.max(w or pnl:GetWide() or 0, 0)

		if (w >= 64) then
			pnl:_handbookFit(w)
		elseif ((pnl:GetTall() or 0) < 1) then
			pnl:_handbookFit(math.max(IsValid(pnl:GetParent()) and pnl:GetParent():GetWide() or 0, 320))
		end
	end

	wrap._setFindState = function(pnl, matched, filtering)
		pnl:SetAlpha((filtering and !matched) and 55 or 255)
		pnl._findHit = matched and filtering or false
	end

	wrap.Paint = function(pnl, w, h)
		if (w < 4) then
			return
		end

		if (pnl._findHit) then
			surface.SetDrawColor(accent.r, accent.g, accent.b, 28)
			surface.DrawRect(0, 0, w, h)
		end

		local indent = pnl._handbookIndent or 16
		local sx, sy = pnl:LocalToScreen(0, 0)
		render.SetScissorRect(sx, sy, sx + w, sy + h, true)
		draw.SimpleText("•", font, 0, 0, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		paintWrappedLines(pnl._handbookBody or "", font, indent, 0, bodyColor, math.max(8, w - indent))
		render.SetScissorRect(0, 0, 0, 0, false)
	end

	wrap:_handbookFit(math.max(IsValid(parent) and parent:GetWide() or 0, 320))

	return wrap
end

--- AON-style section header bar (h1) or accent section title (h2/h3).
function UI.AddArticleHeading(parent, text, level)
	local scale = UI.Scale()
	local accent = UI.Accent()
	level = tonumber(level) or 2
	local HB = ix.handbook
	text = string.upper(HB.StripInlineMarkup and HB.StripInlineMarkup(text) or tostring(text or ""))
	local font = level == 1 and "ixMediumFont" or "ixMediumLightFont"
	local padX = math.floor(10 * scale)
	local padY = math.floor(8 * scale)

	local wrap = parent:Add("DPanel")
	wrap:Dock(TOP)
	wrap:DockMargin(0, (level == 1 and 4 or 16) * scale, 0, 4 * scale)
	wrap:DockPadding(padX, padY, padX, padY)
	wrap._findText = string.lower(text)
	wrap._handbookTitle = text
	wrap._handbookFont = font
	wrap._handbookLevel = level

	wrap._handbookFit = function(pnl, wide)
		wide = math.max(tonumber(wide) or pnl:GetWide() or 0, 64)
		local inner = math.max(64, wide - padX * 2)
		local textH = select(1, UI.MeasureWrappedHeight(pnl._handbookTitle or "", pnl._handbookFont, inner, 1))
		local minH = math.floor(((pnl._handbookLevel == 1) and 36 or 26) * scale)
		pnl:SetWide(wide)
		pnl:SetTall(math.max(textH + padY * 2, minH))
	end

	wrap.Paint = function(pnl, w, h)
		if (pnl._handbookLevel == 1) then
			surface.SetDrawColor(28, 36, 52, 255)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 90)
			surface.DrawRect(0, 0, w, 2)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 90)
			surface.DrawRect(0, h - 2, w, 2)
			surface.SetDrawColor(50, 58, 74, 255)
			surface.DrawOutlinedRect(0, 0, w, h)
		else
			surface.SetDrawColor(accent.r, accent.g, accent.b, 35)
			surface.DrawRect(0, h - 2, math.min(w, 180 * scale), 2)
		end

		if (w >= 64) then
			paintWrappedLines(pnl._handbookTitle or "", pnl._handbookFont, padX, padY, Color(170, 210, 235), math.max(64, w - padX * 2))
		end
	end

	wrap.PerformLayout = function(pnl, w, h)
		w = math.max(w or pnl:GetWide() or 0, 0)

		if (w >= 64) then
			pnl:_handbookFit(w)
		elseif ((pnl:GetTall() or 0) < 1) then
			pnl:_handbookFit(math.max(IsValid(pnl:GetParent()) and pnl:GetParent():GetWide() or 0, 320))
		end
	end

	wrap._setFindState = function(pnl, matched, filtering)
		pnl:SetAlpha((filtering and !matched) and 70 or 255)
		pnl._findHit = matched and filtering
	end

	wrap:_handbookFit(math.max(IsValid(parent) and parent:GetWide() or 0, 320))

	return wrap
end

function UI.AddSourceLine(parent, text)
	local scale = UI.Scale()
	local accent = UI.Accent()
	local HB = ix.handbook
	text = HB.StripInlineMarkup and HB.StripInlineMarkup(text) or tostring(text or "")

	local wrap = parent:Add("Panel")
	wrap:Dock(TOP)
	wrap:DockMargin(0, 0, 0, 10 * scale)
	wrap._findText = string.lower("source " .. text)

	local prefix = wrap:Add("DLabel")
	prefix:SetFont("ixSmallFont")
	prefix:SetText("Source ")
	prefix:SetTextColor(Color(200, 200, 205))
	prefix:SizeToContents()
	prefix:Dock(LEFT)

	local link = wrap:Add("DLabel")
	link:SetFont("ixSmallFont")
	link:SetText(text)
	link:SetTextColor(Color(110, 190, 220))
	link:SizeToContents()
	link:Dock(LEFT)

	wrap:SetTall(math.max(prefix:GetTall(), link:GetTall()))
	wrap._setFindState = function(pnl, matched, filtering)
		pnl:SetAlpha((filtering and !matched) and 55 or 255)
		pnl._findHit = matched and filtering
	end

	return wrap
end

local function splitParagraphs(text)
	local out = {}
	text = string.gsub(tostring(text or ""), "\r\n", "\n")

	for para in string.gmatch(text .. "\n\n", "(.-)\n\n") do
		para = string.Trim(para)

		if (para != "") then
			out[#out + 1] = para
		end
	end

	if (#out == 0 and string.Trim(text) != "") then
		out[1] = string.Trim(text)
	end

	return out
end

--- Callout / sidebar box (AON "The First Rule" style).
-- Self-sized with MeasureWrappedHeight so body text cannot collapse to an empty frame.
function UI.AddCalloutBox(parent, title, body)
	local scale = UI.Scale()
	local accent = UI.Accent()
	local HB = ix.handbook
	title = HB.StripInlineMarkup and HB.StripInlineMarkup(title) or tostring(title or "Note")
	local rawBody = tostring(body or "")
	local plainBody = HB.StripInlineMarkup and HB.StripInlineMarkup(rawBody) or rawBody
	local paras = splitParagraphs(plainBody)

	local padX = math.floor(12 * scale)
	local padY = math.floor(10 * scale)
	local titleGap = math.floor(8 * scale)
	local paraGap = math.floor(8 * scale)

	local box = parent:Add("DPanel")
	box:Dock(TOP)
	box:DockMargin(0, 10 * scale, 0, 14 * scale)
	box:DockPadding(padX, padY, padX, padY)
	box._findText = string.lower(title .. " " .. plainBody)
	box._handbookTitle = string.upper(title)
	box._handbookParas = paras

	local function paintWrapped(text, font, x, y, color, maxW)
		local _, lines = UI.MeasureWrappedHeight(text, font, maxW, 1)
		surface.SetFont(font)
		local _, lineH = surface.GetTextSize("Ay")

		for _, line in ipairs(lines) do
			draw.SimpleText(line, font, x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + lineH + 1
		end

		return y
	end

	box.Paint = function(pnl, w, h)
		surface.SetDrawColor(22, 30, 44, 245)
		surface.DrawRect(0, 0, w, h)

		if (pnl._findHit) then
			surface.SetDrawColor(accent.r, accent.g, accent.b, 40)
			surface.DrawRect(0, 0, w, h)
		end

		surface.SetDrawColor(accent.r, accent.g, accent.b, 200)
		surface.DrawOutlinedRect(0, 0, w, h)

		if (w < 64) then
			return
		end

		local innerW = math.max(64, w - padX * 2)
		local y = padY
		y = paintWrapped(pnl._handbookTitle or "", "ixMediumLightFont", padX, y, Color(170, 210, 235), innerW)
		y = y + titleGap

		for i, para in ipairs(pnl._handbookParas or {}) do
			y = paintWrapped(para, "ixSmallFont", padX, y, Color(220, 222, 230), innerW)

			if (i < #(pnl._handbookParas or {})) then
				y = y + paraGap
			end
		end
	end

	box._handbookFit = function(pnl, wide)
		wide = math.max(tonumber(wide) or pnl:GetWide() or 0, 64)
		local innerW = math.max(64, wide - padX * 2)
		local tall = padY * 2
		tall = tall + select(1, UI.MeasureWrappedHeight(pnl._handbookTitle or "", "ixMediumLightFont", innerW, 1))
		tall = tall + titleGap

		for i, para in ipairs(pnl._handbookParas or {}) do
			tall = tall + select(1, UI.MeasureWrappedHeight(para, "ixSmallFont", innerW, 1))

			if (i < #(pnl._handbookParas or {})) then
				tall = tall + paraGap
			end
		end

		pnl:SetWide(wide)
		pnl:SetTall(math.max(tall, padY * 2 + 24))
	end

	box.PerformLayout = function(pnl, w, h)
		w = math.max(w or pnl:GetWide() or 0, 0)

		if (w >= 64) then
			pnl:_handbookFit(w)
		end
	end

	box._setFindState = function(pnl, matched, filtering)
		pnl:SetAlpha((filtering and !matched) and 50 or 255)
		pnl._findHit = matched and filtering
	end

	-- Initial estimate from parent width when available.
	local parentW = IsValid(parent) and parent:GetWide() or 0
	box:_handbookFit(math.max(parentW, 320))

	return box
end

--- Render parsed body blocks; returns panels tagged for in-article find.
function UI.AddBodyBlocks(parent, blocks)
	local targets = {}
	local HB = ix.handbook

	for _, block in ipairs(blocks or {}) do
		local kind = block.kind
		local pnl

		if (kind == "h1") then
			pnl = UI.AddArticleHeading(parent, block.text, 1)
		elseif (kind == "h2") then
			pnl = UI.AddArticleHeading(parent, block.text, 2)
		elseif (kind == "h3") then
			pnl = UI.AddArticleHeading(parent, block.text, 3)
		elseif (kind == "source") then
			pnl = UI.AddSourceLine(parent, block.text)
		elseif (kind == "box") then
			pnl = UI.AddCalloutBox(parent, block.title, block.text)
		elseif (kind == "credit") then
			pnl = UI.AddRichParagraph(parent, block.text, {
				marginTop = 16,
				marginBottom = 4,
				color = Color(140, 148, 160),
				font = "ixSmallFont",
			})
		elseif (kind == "li") then
			pnl = UI.AddBullet(parent, block.text)
		else
			pnl = UI.AddRichParagraph(parent, block.text)
		end

		if (IsValid(pnl)) then
			targets[#targets + 1] = pnl
		end
	end

	parent._findTargets = targets

	return targets
end

function UI.ApplyFindFilter(parent, query)
	if (!IsValid(parent)) then
		return 0
	end

	local q = string.lower(string.Trim(tostring(query or "")))
	local filtering = q != ""
	local hits = 0

	for _, pnl in ipairs(parent._findTargets or {}) do
		if (IsValid(pnl)) then
			local hay = tostring(pnl._findText or "")
			local matched = !filtering or string.find(hay, q, 1, true) != nil

			if (matched and filtering) then
				hits = hits + 1
			end

			if (isfunction(pnl._setFindState)) then
				pnl:_setFindState(matched, filtering)
			else
				pnl:SetAlpha((filtering and !matched) and 55 or 255)
			end
		end
	end

	return hits
end

--[[
	Taste-style striped table.

	UI.AddTable(parent, {
		columns = {
			{ id = "flavor", title = "Flavor", width = 0.42 },
			{ id = "attr", title = "Attribute", width = 0.58, accent = true },
		},
		rows = {
			{ flavor = "Sweet", attr = "Logic", color = Color(220, 170, 90) },
			{ flavor = "Sour", attr = "Empathy", color = Color(160, 200, 100) },
		},
		rowHeight = 22, -- optional
	})
]]
function UI.AddTable(parent, def)
	def = def or {}
	local scale = UI.Scale()
	local columns = def.columns or {}
	local rows = def.rows or {}
	local font = "ixSmallFont"
	local padX = math.floor(10 * scale)
	local padY = math.floor(6 * scale)

	if (isstring(def.title) and def.title != "") then
		UI.AddWrappedLabel(parent, def.title, "ixSmallFont", Color(200, 200, 200))
	end

	local function wrapCell(text, maxWidth)
		text = tostring(text or "")
		maxWidth = math.max(tonumber(maxWidth) or 8, 8)
		surface.SetFont(font)

		local lines

		if (ix.util and isfunction(ix.util.WrapText)) then
			lines = ix.util.WrapText(text, maxWidth, font)
		end

		if (!istable(lines) or #lines == 0) then
			lines = {text}
		end

		return lines
	end

	local function columnWidths(wide, cols)
		local widths = {}
		local used = 0
		local count = math.max(#cols, 1)

		for i, col in ipairs(cols) do
			if (i == #cols) then
				widths[i] = math.max(0, wide - used)
			else
				local cw = math.floor(wide * (tonumber(col.width) or (1 / count)))
				cw = math.max(0, math.min(cw, wide - used))
				widths[i] = cw
				used = used + cw
			end
		end

		return widths
	end

	local function scissorLocal(pnl, x, y, cw, ch)
		local x1, y1 = pnl:LocalToScreen(x, y)
		local x2, y2 = pnl:LocalToScreen(x + cw, y + ch)
		local px1, py1 = pnl:LocalToScreen(0, 0)
		local px2, py2 = pnl:LocalToScreen(pnl:GetWide(), pnl:GetTall())

		x1 = math.max(x1, px1)
		y1 = math.max(y1, py1)
		x2 = math.min(x2, px2)
		y2 = math.min(y2, py2)

		if (x2 <= x1 or y2 <= y1) then
			return false
		end

		render.SetScissorRect(x1, y1, x2, y2, true)

		return true
	end

	local chart = parent:Add("DPanel")
	chart:Dock(TOP)
	chart:DockMargin(0, 6, 0, 6)
	chart._columns = columns
	chart._rows = rows

	-- Paint-only. Fit writes _handbookChromeTall so the reader fitter does not squash wrapped rows.
	chart._handbookFit = function(pnl, wide)
		wide = math.max(math.floor(tonumber(wide) or 0), 64)

		if (pnl._fitWide and math.abs(pnl._fitWide - wide) < 1 and pnl._layout) then
			return
		end

		surface.SetFont(font)
		local _, lineH = surface.GetTextSize("Ay")
		local lineStep = lineH + 1
		local widths = columnWidths(wide, columns)
		local headerLines = {}
		local headerH = lineH + padY * 2

		for i, col in ipairs(columns) do
			local inner = math.max(8, widths[i] - padX * 2)
			local lines = wrapCell(col.title or col.id or "", inner)
			headerLines[i] = lines
			headerH = math.max(headerH, #lines * lineStep + padY * 2)
		end

		local laidRows = {}
		local total = headerH

		for _, row in ipairs(rows) do
			local cells = {}
			local rh = lineH + padY * 2

			for i, col in ipairs(columns) do
				local inner = math.max(8, widths[i] - padX - 14)
				local lines = wrapCell(row[col.id] != nil and row[col.id] or "", inner)
				cells[i] = lines
				rh = math.max(rh, #lines * lineStep + padY * 2)
			end

			laidRows[#laidRows + 1] = {
				h = rh,
				cells = cells,
				color = row.color,
				textColor = row.textColor,
			}
			total = total + rh
		end

		pnl._layout = {
			widths = widths,
			headerLines = headerLines,
			headerH = headerH,
			rows = laidRows,
			lineStep = lineStep,
		}
		pnl._fitWide = wide
		pnl._handbookChromeTall = total
		pnl:SetWide(wide)
		pnl:SetTall(total)
	end

	chart.PerformLayout = function(pnl, w)
		w = math.max(w or pnl:GetWide() or 0, 0)

		if (w >= 64) then
			pnl:_handbookFit(w)
		elseif (!pnl._layout) then
			pnl:_handbookFit(math.max(IsValid(pnl:GetParent()) and pnl:GetParent():GetWide() or 0, 320))
		end
	end

	chart.Paint = function(pnl, w, h)
		local layout = pnl._layout
		local accent = UI.Accent()

		surface.SetDrawColor(20, 22, 28, 220)
		surface.DrawRect(0, 0, w, h)

		if (!layout) then
			return
		end

		local cols = pnl._columns or {}
		local widths = layout.widths or {}
		local hh = layout.headerH or 22
		local lineStep = layout.lineStep or 16

		surface.SetDrawColor(40, 44, 54, 255)
		surface.DrawRect(0, 0, w, hh)

		local x = 0

		for i, _ in ipairs(cols) do
			local cw = widths[i] or 0

			if (scissorLocal(pnl, x, 0, cw, hh)) then
				local ty = padY

				for _, line in ipairs(layout.headerLines[i] or {}) do
					draw.SimpleText(line, font, x + padX, ty, Color(200, 200, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					ty = ty + lineStep
				end

				render.SetScissorRect(0, 0, 0, 0, false)
			end

			x = x + cw
		end

		local y = hh

		for i, row in ipairs(layout.rows or {}) do
			local rh = row.h or 22

			if (i % 2 == 0) then
				surface.SetDrawColor(28, 30, 38, 180)
				surface.DrawRect(0, y, w, rh)
			end

			if (istable(row.color)) then
				surface.SetDrawColor(row.color.r, row.color.g, row.color.b, 255)
				surface.DrawRect(0, y + 4, 4, math.max(4, rh - 8))
			end

			x = 0

			for ci, col in ipairs(cols) do
				local cw = widths[ci] or 0
				local textCol = color_white

				if (col.accent) then
					textCol = accent
				elseif (istable(row.textColor)) then
					textCol = row.textColor
				end

				if (scissorLocal(pnl, x, y, cw, rh)) then
					local ty = y + padY

					for _, line in ipairs(row.cells[ci] or {}) do
						draw.SimpleText(line, font, x + 14, ty, textCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
						ty = ty + lineStep
					end

					render.SetScissorRect(0, 0, 0, 0, false)
				end

				x = x + cw
			end

			y = y + rh
		end

		surface.SetDrawColor(60, 64, 76, 255)
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	chart:_handbookFit(math.max(IsValid(parent) and parent:GetWide() or 0, 320))

	return chart
end

--- Search field shell matching the cooking Handbook look. Returns the DTextEntry.
function UI.AddSearchBar(parent, placeholder, onChange)
	local scale = UI.Scale()
	local theme = UI.SearchTheme()
	local accent = UI.Accent()

	local searchShell = parent:Add("Panel")
	searchShell:Dock(TOP)
	searchShell:DockMargin(0, math.floor(4 * scale), 0, math.floor(10 * scale))
	searchShell:SetTall(math.floor(38 * scale))
	searchShell._handbookNoFit = true
	searchShell._handbookChromeTall = math.floor(38 * scale)
	searchShell.Paint = function(_, w, h)
		local r = theme.radius
		draw.RoundedBox(r, 0, 0, w, h, accent)
		draw.RoundedBox(math.max(2, r - 1), 1, 1, w - 2, h - 2, theme.bg)
	end

	local search = searchShell:Add("DTextEntry")
	search:Dock(FILL)
	search:DockMargin(math.floor(10 * scale), math.floor(6 * scale), math.floor(10 * scale), math.floor(6 * scale))
	search:SetFont("ixMediumLightFont")
	search:SetDrawLanguageID(false)
	search:SetPaintBackground(false)
	search:SetTextColor(Color(236, 238, 245))
	search:SetCursorColor(Color(236, 238, 245))
	search:SetHighlightColor(Color(60, 110, 200, 90))
	search:SetUpdateOnType(true)

	function search:Paint(w, h)
		local r = math.max(2, theme.radius - 2)
		draw.RoundedBox(r, 0, 0, w, h, theme.bg)
		self:DrawTextEntryText(self:GetTextColor(), self:GetHighlightColor(), self:GetCursorColor())
	end

	function search:PaintOver(w, h)
		if (tostring(self:GetValue() or "") != "" or self:HasFocus()) then
			return
		end

		draw.SimpleText(
			placeholder or "Search…",
			self:GetFont() or "ixMediumLightFont",
			2,
			h * 0.5,
			Color(120, 128, 145),
			TEXT_ALIGN_LEFT,
			TEXT_ALIGN_CENTER
		)
	end

	search.OnChange = function(me)
		if (isfunction(onChange)) then
			onChange(me:GetValue())
		end
	end

	return search, searchShell
end
