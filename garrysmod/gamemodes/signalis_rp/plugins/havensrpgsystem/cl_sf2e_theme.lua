if (!CLIENT) then return end

-- Signalis-flavoured chrome for the SF2e sheet, respec wizard, and combat HUD.
-- Black facility panels, signal-red accents, cool grey text. Geometric corners only;
-- no fantasy filigree. Icons stay optional: cards fall back to monograms.

ix.haven = ix.haven or {}
ix.haven.sf2eUI = ix.haven.sf2eUI or {}

local UI = ix.haven.sf2eUI

UI.colors = {
	backdrop = Color(4, 2, 3, 240),
	panel = Color(14, 10, 12),
	panelLight = Color(28, 16, 18),
	panelDark = Color(8, 5, 6),
	inset = Color(6, 4, 5),
	-- Kept as "brass" keys for existing callers; values are signal red.
	brass = Color(176, 36, 42),
	brassDim = Color(96, 22, 28),
	brassBright = Color(220, 64, 70),
	text = Color(232, 228, 224),
	textDim = Color(196, 186, 182),
	textFaint = Color(160, 148, 146),
	crimson = Color(168, 28, 36),
	crimsonBright = Color(230, 52, 58),
	verdigris = Color(88, 132, 118),
	azure = Color(120, 140, 156),
	violet = Color(148, 72, 92),
	gold = Color(196, 72, 64),
	success = Color(110, 150, 112),
	danger = Color(210, 48, 52)
}

--- Proficiency rank -> colour.
UI.rankColors = {
	[0] = Color(72, 60, 62),
	[1] = Color(140, 120, 120),
	[2] = Color(150, 70, 78),
	[3] = Color(188, 48, 56),
	[4] = Color(230, 72, 78)
}

local C = UI.colors

--- Recreate SF2e UI fonts from Helix config.
--- `font` = large text (ix.config "font"); `genericFont` = small/body (ix.config "genericFont").
function UI.LoadFonts(font, genericFont)
	font = font or (ix.config and ix.config.Get("font")) or "Roboto"
	genericFont = genericFont or (ix.config and ix.config.Get("genericFont")) or "Roboto"

	local large = {
		{"ixSf2eTitle", 32, 500},
		{"ixSf2eHeader", 24, 500},
		{"ixSf2eSubheader", 20, 500},
		{"ixSf2eNumber", 34, 500},
		{"ixSf2eNumberSmall", 22, 500},
		{"ixSf2eMonogram", 26, 500}
	}

	local small = {
		{"ixSf2eBody", 18, 500},
		{"ixSf2eBodyBold", 18, 700},
		{"ixSf2eSmall", 17, 500},
		{"ixSf2eSmallBold", 17, 700},
		{"ixSf2eTiny", 15, 500}
	}

	local function create(list, face)
		for _, f in ipairs(list) do
			local size = f[2]

			if (ix.accessibility and ix.accessibility.ScaleFontSize) then
				size = ix.accessibility.ScaleFontSize(size)
			end

			surface.CreateFont(f[1], {
				font = face,
				extended = true,
				size = size,
				weight = f[3],
				antialias = true
			})
		end
	end

	create(large, font)
	create(small, genericFont)
end

UI.LoadFonts()

--- Blurred, darkened backdrop behind modal frames.
function UI.PaintBackdrop(panel, alpha)
	local w, h = panel:GetWide(), panel:GetTall()

	surface.SetDrawColor(0, 0, 0, alpha or 210)
	surface.DrawRect(0, 0, w, h)
end

--- Hard L-bracket corner. Angular, no ornamental ticks.
function UI.DrawCorner(x, y, size, flipX, flipY, color)
	local sx = flipX and -1 or 1
	local sy = flipY and -1 or 1
	local arm = math.max(8, size)

	surface.SetDrawColor(color or C.brass)
	surface.DrawRect(x, y, sx > 0 and arm or -arm, sy > 0 and 2 or -2)
	surface.DrawRect(x, y, sx > 0 and 2 or -2, sy > 0 and arm or -arm)
end

--- Panel plate: flat fill, red hairline, optional hard corners.
function UI.PaintPlate(w, h, opts)
	opts = opts or {}

	local fill = opts.fill or C.panel
	local border = opts.border or C.brassDim
	local cornerSize = opts.corners

	surface.SetDrawColor(fill)
	surface.DrawRect(0, 0, w, h)

	surface.SetDrawColor(C.crimson.r, C.crimson.g, C.crimson.b, 18)
	surface.DrawRect(0, 0, w, 1)

	surface.SetDrawColor(0, 0, 0, 110)
	surface.DrawRect(0, h - 1, w, 1)

	surface.SetDrawColor(border)
	surface.DrawOutlinedRect(0, 0, w, h)

	if (cornerSize) then
		UI.DrawCorner(2, 2, cornerSize, false, false, C.brass)
		UI.DrawCorner(w - 3, 2, cornerSize, true, false, C.brass)
		UI.DrawCorner(2, h - 3, cornerSize, false, true, C.brass)
		UI.DrawCorner(w - 3, h - 3, cornerSize, true, true, C.brass)
	end
end

--- Recessed well used for scroll bodies and stat blocks.
function UI.PaintInset(w, h, color)
	surface.SetDrawColor(color or C.inset)
	surface.DrawRect(0, 0, w, h)

	surface.SetDrawColor(0, 0, 0, 140)
	surface.DrawRect(0, 0, w, 1)

	surface.SetDrawColor(C.crimson.r, C.crimson.g, C.crimson.b, 20)
	surface.DrawRect(0, h - 1, w, 1)

	surface.SetDrawColor(C.brassDim.r, C.brassDim.g, C.brassDim.b, 160)
	surface.DrawOutlinedRect(0, 0, w, h)
end

--- Thin red rule (no diamond ornament).
function UI.PaintDivider(w, y, color)
	color = color or C.brassDim

	surface.SetDrawColor(color.r, color.g, color.b, 140)
	surface.DrawRect(0, y, w, 1)

	surface.SetDrawColor(C.brassBright.r, C.brassBright.g, C.brassBright.b, 200)
	surface.DrawRect(w * 0.5 - 10, y, 20, 1)
end

--- Section heading: uppercase monospace label, red left rail.
function UI.PaintSectionHeader(w, h, label, accent)
	accent = accent or C.brass

	surface.SetDrawColor(accent.r, accent.g, accent.b, 28)
	surface.DrawRect(0, 0, w, h)

	surface.SetDrawColor(accent)
	surface.DrawRect(0, 0, 2, h)
	surface.DrawRect(0, h - 1, w, 1)

	draw.SimpleText(string.upper(label or ""), "ixSf2eSubheader", 12, h * 0.5,
		C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Monogram fallback used wherever an icon would go.
--- `lettersOverride` draws that text instead of initials taken from `label`.
function UI.PaintMonogram(x, y, size, label, color, lettersOverride)
	local letters = lettersOverride

	if (!isstring(letters) or letters == "") then
		letters = string.upper(string.sub(label or "?", 1, 1))
		local second = string.match(label or "", "%s(%a)")

		if (second) then
			letters = letters .. string.upper(second)
		end
	end

	local font = "ixSf2eMonogram"

	if (#letters > 2) then
		font = "ixSf2eTiny"
	elseif (#letters > 1) then
		font = "ixSf2eSmallBold"
	end

	surface.SetDrawColor(C.panelDark)
	surface.DrawRect(x, y, size, size)

	surface.SetDrawColor(color or C.brassDim)
	surface.DrawOutlinedRect(x, y, size, size)

	draw.SimpleText(letters, font, x + size * 0.5, y + size * 0.5,
		color or C.brass, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Hexagonal attribute badge: big modifier number over a small caps label.
function UI.PaintAttributeBadge(x, y, w, h, label, modifier, accent, hovered)
	accent = accent or C.brass

	local cx = x + w * 0.5

	surface.SetDrawColor(hovered and C.panelLight or C.panelDark)
	surface.DrawRect(x, y, w, h)

	surface.SetDrawColor(accent.r, accent.g, accent.b, hovered and 255 or 170)
	surface.DrawOutlinedRect(x, y, w, h)

	-- Angled shoulders sell the hex silhouette without a texture.
	draw.NoTexture()
	surface.SetDrawColor(C.panel)
	surface.DrawPoly({
		{x = x, y = y},
		{x = x + 8, y = y},
		{x = x, y = y + 8}
	})
	surface.DrawPoly({
		{x = x + w, y = y + h},
		{x = x + w - 8, y = y + h},
		{x = x + w, y = y + h - 8}
	})

	local sign = modifier >= 0 and "+" or ""

	draw.SimpleText(sign .. modifier, "ixSf2eNumber", cx, y + h * 0.42,
		C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(string.upper(label), "ixSf2eTiny", cx, y + h - 14,
		accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Five-pip proficiency track (Untrained through Legendary).
function UI.PaintRankPips(x, y, rank, pipSize, gap)
	pipSize = pipSize or 7
	gap = gap or 3

	for i = 1, 4 do
		local filled = rank >= i
		local px = x + (i - 1) * (pipSize + gap)

		surface.SetDrawColor(filled and (UI.rankColors[rank] or C.brass) or C.panelDark)
		surface.DrawRect(px, y, pipSize, pipSize)

		surface.SetDrawColor(filled and C.brassBright or C.textFaint)
		surface.DrawOutlinedRect(px, y, pipSize, pipSize)
	end
end

--- Value bar with a notched frame.
-- opts.adminFraction (0-1): staff-locked portion drawn in crimson on the left.
function UI.PaintMeter(x, y, w, h, fraction, color, label, opts)
	opts = istable(opts) and opts or {}
	fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)

	local adminFrac = math.Clamp(tonumber(opts.adminFraction) or 0, 0, fraction)
	local innerW = math.max(0, w - 2)
	local innerH = math.max(0, h - 2)
	local adminW = math.floor(innerW * adminFrac)
	local totalW = math.floor(innerW * fraction)
	local playerW = math.max(0, totalW - adminW)

	surface.SetDrawColor(C.inset)
	surface.DrawRect(x, y, w, h)

	if (adminW > 0) then
		local adminColor = opts.adminColor or C.crimson or Color(160, 40, 40)

		surface.SetDrawColor(adminColor)
		surface.DrawRect(x + 1, y + 1, adminW, innerH)

		surface.SetDrawColor(255, 255, 255, 22)
		surface.DrawRect(x + 1, y + 1, adminW, math.max(1, math.floor(h * 0.35)))
	end

	if (playerW > 0) then
		surface.SetDrawColor(color or C.crimson)
		surface.DrawRect(x + 1 + adminW, y + 1, playerW, innerH)

		surface.SetDrawColor(255, 255, 255, 26)
		surface.DrawRect(x + 1 + adminW, y + 1, playerW, math.max(1, math.floor(h * 0.35)))
	end

	surface.SetDrawColor(C.brassDim)
	surface.DrawOutlinedRect(x, y, w, h)

	if (label) then
		draw.SimpleText(label, "ixSf2eSmallBold", x + w * 0.5, y + h * 0.5,
			C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

--- Styles a DFrame into a Signalis modal: black plate, red rail, monospace title.
function UI.SkinFrame(frame, title, subtitle)
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:SetDraggable(true)
	frame:SetSizable(false)
	frame.lblTitle:SetVisible(false)

	frame.sf2eTitle = title or ""
	frame.sf2eSubtitle = subtitle

	local close = frame:Add("DButton")
	close:SetText("")
	close:SetSize(26, 26)
	close.DoClick = function()
		frame:Remove()
	end
	close.Paint = function(me, w, h)
		local hovered = me:IsHovered()

		surface.SetDrawColor(hovered and C.crimson or C.panelDark)
		surface.DrawRect(0, 0, w, h)

		surface.SetDrawColor(hovered and C.crimsonBright or C.brassDim)
		surface.DrawOutlinedRect(0, 0, w, h)

		draw.SimpleText("X", "ixSf2eSmallBold", w * 0.5, h * 0.5,
			hovered and C.text or C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	frame.PerformLayout = function(me, w)
		close:SetPos(w - 34, 8)
	end

	frame.Paint = function(me, w, h)
		UI.PaintBackdrop(me, 0)

		surface.SetDrawColor(C.panelDark)
		surface.DrawRect(0, 0, w, h)

		-- Title band.
		surface.SetDrawColor(C.panel)
		surface.DrawRect(0, 0, w, 62)
		surface.SetDrawColor(C.brass)
		surface.DrawRect(0, 61, w, 1)

		surface.SetDrawColor(C.brass)
		surface.DrawOutlinedRect(0, 0, w, h)
		surface.SetDrawColor(C.brassDim.r, C.brassDim.g, C.brassDim.b, 140)
		surface.DrawOutlinedRect(2, 2, w - 4, h - 4)

		UI.DrawCorner(3, 3, 14, false, false)
		UI.DrawCorner(w - 4, 3, 14, true, false)
		UI.DrawCorner(3, h - 4, 14, false, true)
		UI.DrawCorner(w - 4, h - 4, 14, true, true)

		local titleY = me.sf2eSubtitle and 20 or 31

		draw.SimpleText(me.sf2eTitle, "ixSf2eTitle", 22, titleY,
			C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if (me.sf2eSubtitle) then
			draw.SimpleText(me.sf2eSubtitle, "ixSf2eSmall", 22, 42,
				C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	return frame
end

--- Helix tooltip using plain rows only (no colored important/title backdrop).
--- `lines` may be a string (split on newlines) or a list of strings.
function UI.SetTooltip(panel, lines)
	if (!IsValid(panel) or lines == nil) then return end

	local textLines = {}

	if (istable(lines)) then
		for _, line in ipairs(lines) do
			line = tostring(line or "")

			if (line != "") then
				textLines[#textLines + 1] = line
			end
		end
	else
		for _, line in ipairs(string.Explode("\n", tostring(lines))) do
			if (line != "") then
				textLines[#textLines + 1] = line
			end
		end
	end

	if (#textLines == 0) then return end

	panel:SetTooltip(false)
	panel:SetHelixTooltip(function(tooltip)
		for i, line in ipairs(textLines) do
			local row = tooltip:AddRow("sf2eTip" .. i)

			row:SetFont("ixSf2eSmall")
			row:SetText(line)
			row:SizeToContents()
		end
	end)
end

--- Signal-red action button. `style` may be "primary", "ghost", or "danger".
--- The engine label is blanked and the caption drawn manually, so update
--- `button.sf2eText` (not SetText) to relabel one in place.
function UI.Button(parent, text, style, onClick)
	local button = parent:Add("DButton")

	button:SetText("")
	button:SetTall(38)
	button.sf2eText = text or ""
	button.sf2eStyle = style or "ghost"
	button.DoClick = onClick or function() end

	button.Paint = function(me, w, h)
		local hovered = me:IsHovered() and me:IsEnabled()
		local fill, border, textColor = C.panel, C.brassDim, C.text

		if (me.sf2eStyle == "primary") then
			fill = hovered and Color(74, 60, 34) or Color(52, 42, 25)
			border = hovered and C.brassBright or C.brass
			textColor = hovered and C.brassBright or C.gold
		elseif (me.sf2eStyle == "danger") then
			fill = hovered and Color(78, 26, 26) or Color(50, 20, 20)
			border = hovered and C.crimsonBright or C.crimson
			textColor = hovered and C.text or Color(216, 150, 146)
		elseif (hovered) then
			fill = C.panelLight
			border = C.brass
		end

		if (!me:IsEnabled()) then
			fill = C.panelDark
			border = C.textFaint
			textColor = C.textFaint
		end

		surface.SetDrawColor(fill)
		surface.DrawRect(0, 0, w, h)

		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(0, 0, w, h)

		if (hovered) then
			UI.DrawCorner(3, 3, 10, false, false, border)
			UI.DrawCorner(w - 4, h - 4, 10, true, true, border)
		end

		local textX = w * 0.5

		if ((tonumber(me.sf2eAttention) or 0) > 0) then
			textX = (w - 20) * 0.5
		end

		draw.SimpleText(string.upper(me.sf2eText or ""), "ixSf2eSmallBold", textX, h * 0.5,
			textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

--- Basic / Advanced / Master crafting ladder. Those lists are long enough to sit in their own band.
function UI.IsCraftLadderFeat(id, feat)
	if (istable(feat) and (feat.craftSpecialty or tonumber(feat.craftRank))) then
		return true
	end

	if (isstring(id) and string.sub(id, 1, 6) == "craft_") then
		return true
	end

	local name = istable(feat) and feat.name or ""

	return string.find(name, "(Basic)", 1, true)
		or string.find(name, "(Advanced)", 1, true)
		or string.find(name, "(Master)", 1, true)
end

function UI.SearchNeedle(text)
	text = string.Trim(string.lower(tostring(text or "")))

	if (text == "") then
		return nil
	end

	return text
end

function UI.SearchHit(needle, ...)
	if (!needle) then
		return true
	end

	for i = 1, select("#", ...) do
		local value = select(i, ...)

		if (value != nil and string.find(string.lower(tostring(value)), needle, 1, true)) then
			return true
		end
	end

	return false
end

--- 1 available, 2 crafting ladder, 3 previous picks, 4 locked.
function UI.PickBand(row)
	row = row or {}

	if (row.taken) then
		return 3
	end

	if (row.craft) then
		return 2
	end

	if (row.canTake) then
		return 1
	end

	return 4
end

function UI.OrderedPicks(query, rows)
	local needle = UI.SearchNeedle(query)
	local out = {}

	for _, row in ipairs(rows or {}) do
		if (UI.SearchHit(needle, row.title, row.subtitle, row.body, row.id)) then
			row.sortName = string.lower(tostring(row.title or row.id or ""))
			row.band = UI.PickBand(row)
			out[#out + 1] = row
		end
	end

	table.sort(out, function(a, b)
		if (a.band != b.band) then
			return a.band < b.band
		end

		return (a.sortName or "") < (b.sortName or "")
	end)

	return out, needle
end

--- Red count pip, same idea as an unread Discord badge, drawn on the corner of a button.
function UI.AttachAttention(button, count)
	count = math.floor(tonumber(count) or 0)

	if (!IsValid(button) or count < 1) then
		return
	end

	local label = count > 9 and "9+" or tostring(count)
	local previous = button.Paint

	button.sf2eAttention = count

	button.Paint = function(me, w, h)
		if (previous) then
			previous(me, w, h)
		end

		surface.SetFont("ixSf2eTiny")

		local tw = surface.GetTextSize(label)
		local bw = math.max(16, tw + 8)
		local bh = 16
		local bx = w - bw - 2
		local by = 1

		draw.RoundedBox(8, bx, by, bw, bh, Color(237, 66, 69))
		draw.SimpleText(label, "ixSf2eTiny", bx + bw * 0.5, by + bh * 0.5,
			color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

--- One search field that survives Rebuild so typing does not steal focus.
function UI.InstallSearchBar(panel, parent)
	local bar = parent:Add("DTextEntry")

	bar:Dock(TOP)
	bar:SetTall(0)
	bar:DockMargin(14, 0, 14, 0)
	bar:SetFont("ixSf2eSmall")
	bar:SetUpdateOnType(true)
	bar:SetVisible(false)

	if (bar.SetPlaceholderText) then
		bar:SetPlaceholderText("Search")
	end

	panel.listQuery = ""
	panel._searchMute = true
	bar:SetText("")
	panel._searchMute = false
	panel.search = bar

	bar.OnValueChange = function(_, value)
		if (panel._searchMute) then
			return
		end

		value = tostring(value or "")

		if (value == (panel.listQuery or "")) then
			return
		end

		panel.listQuery = value
		panel:Rebuild()
	end

	function panel:UseListSearch(show)
		if (!IsValid(self.search)) then
			return
		end

		self.search:SetVisible(show == true)
		self.search:SetTall(show and 28 or 0)
		self.search:DockMargin(14, 0, 14, show and 6 or 0)
	end

	function panel:ClearListSearch()
		self._searchMute = true
		self.listQuery = ""

		if (IsValid(self.search)) then
			self.search:SetText("")
		end

		self._searchMute = false
	end

	return bar
end

--- Scroll panel with a slim red bar.
function UI.Scroll(parent)
	local scroll = parent:Add("DScrollPanel")
	local bar = scroll:GetVBar()

	bar:SetWide(9)
	bar:SetHideButtons(true)

	bar.Paint = function(me, w, h)
		surface.SetDrawColor(C.inset)
		surface.DrawRect(0, 0, w, h)
	end

	bar.btnGrip.Paint = function(me, w, h)
		surface.SetDrawColor(me:IsHovered() and C.brassBright or C.brassDim)
		surface.DrawRect(1, 0, w - 2, h)
	end

	return scroll
end

--- Selectable card: monogram, title, subtitle, wrapped body, selection glow.
--- Returns the card so callers can stash extra fields on it.
function UI.Card(parent, data)
	data = data or {}

	local card = parent:Add("DButton")

	card:SetText("")
	card:SetTall(data.tall or 74)
	card.sf2eTitle = data.title or "?"
	card.sf2eSubtitle = data.subtitle
	card.sf2eBody = data.body
	card.sf2eAccent = data.accent or C.brass
	card.sf2eSelected = false
	card.sf2eLocked = data.locked or false
	card.DoClick = data.onClick or function() end

	if (data.body and data.body != "") then
		UI.SetTooltip(card, data.body)
	end

	card.Paint = function(me, w, h)
		local hovered = me:IsHovered() and !me.sf2eLocked
		local accent = me.sf2eLocked and C.textFaint or me.sf2eAccent

		surface.SetDrawColor(me.sf2eSelected and Color(46, 38, 24) or (hovered and C.panelLight or C.panel))
		surface.DrawRect(0, 0, w, h)

		-- Selection / hover edge.
		surface.SetDrawColor(me.sf2eSelected and C.brassBright or (hovered and C.brass or C.brassDim))
		surface.DrawOutlinedRect(0, 0, w, h)

		surface.SetDrawColor(accent)
		surface.DrawRect(0, 0, 3, h)

		if (me.sf2eSelected) then
			UI.DrawCorner(4, 4, 12, false, false, C.brassBright)
			UI.DrawCorner(w - 5, h - 5, 12, true, true, C.brassBright)
		end

		UI.PaintMonogram(10, (h - 42) * 0.5, 42, me.sf2eTitle, accent)

		local textX = 62
		local titleColor = me.sf2eLocked and C.textFaint or C.text

		draw.SimpleText(me.sf2eTitle, "ixSf2eSubheader", textX, 12, titleColor,
			TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if (me.sf2eSubtitle) then
			draw.SimpleText(me.sf2eSubtitle, "ixSf2eTiny", textX, 30, accent,
				TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		if (me.sf2eBody) then
			local wrapped = UI.WrapText(me.sf2eBody, "ixSf2eSmall", w - textX - 14)
			local y = me.sf2eSubtitle and 44 or 34

			for i = 1, math.min(#wrapped, 2) do
				local line = wrapped[i]

				if (i == 2 and #wrapped > 2) then
					line = string.sub(line, 1, math.max(0, #line - 3)) .. "..."
				end

				draw.SimpleText(line, "ixSf2eSmall", textX, y, C.textDim,
					TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

				y = y + 16
			end
		end

		if (me.sf2eLocked) then
			draw.SimpleText("LOCKED", "ixSf2eTiny", w - 12, 12, C.textFaint,
				TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	return card
end

--- Greedy word wrap. Returns a table of lines that fit `maxWidth` in `font`.
function UI.WrapText(text, font, maxWidth)
	local lines = {}

	if (!isstring(text) or text == "") then
		return lines
	end

	surface.SetFont(font)

	local line = ""

	for word in string.gmatch(text, "%S+") do
		local candidate = line == "" and word or (line .. " " .. word)

		if (surface.GetTextSize(candidate) > maxWidth and line != "") then
			lines[#lines + 1] = line
			line = word
		else
			line = candidate
		end
	end

	if (line != "") then
		lines[#lines + 1] = line
	end

	return lines
end

--- Read-only stat row: label, rank pips, and a signed modifier.
function UI.StatRow(parent, data)
	data = data or {}

	local row = parent:Add("DPanel")

	row:SetTall(36)
	row.sf2eLabel = data.label or "?"
	row.sf2eRank = data.rank or 0
	row.sf2eModifier = data.modifier
	row.sf2eNote = data.note

	if (data.tooltip) then
		UI.SetTooltip(row, data.tooltip)
	end

	if (isfunction(data.onClick)) then
		row:SetMouseInputEnabled(true)
		row:SetCursor("hand")
		row.OnMousePressed = function(_, code)
			if (code == MOUSE_LEFT) then
				data.onClick()
			end
		end
	end

	row.Paint = function(me, w, h)
		if (me:IsHovered()) then
			surface.SetDrawColor(255, 255, 255, 10)
			surface.DrawRect(0, 0, w, h)
		end

		surface.SetDrawColor(C.brassDim.r, C.brassDim.g, C.brassDim.b, 50)
		surface.DrawRect(0, h - 1, w, 1)

		UI.PaintRankPips(6, (h - 7) * 0.5, me.sf2eRank)

		draw.SimpleText(me.sf2eLabel, "ixSf2eBody", 54, h * 0.5, C.text,
			TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if (me.sf2eNote) then
			draw.SimpleText(me.sf2eNote, "ixSf2eTiny", w - 62, h * 0.5, C.textFaint,
				TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		if (me.sf2eModifier) then
			local sign = me.sf2eModifier >= 0 and "+" or ""

			draw.SimpleText(sign .. me.sf2eModifier, "ixSf2eBodyBold", w - 10, h * 0.5,
				UI.rankColors[me.sf2eRank] or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	return row
end

--- Compact "label: value" plaque used across the sheet header.
function UI.Plaque(parent, label, value, accent)
	local plaque = parent:Add("DPanel")

	plaque:SetTall(46)
	plaque.sf2eLabel = label
	plaque.sf2eValue = value
	plaque.sf2eAccent = accent or C.brass

	plaque.Paint = function(me, w, h)
		UI.PaintInset(w, h)

		surface.SetDrawColor(me.sf2eAccent)
		surface.DrawRect(0, 0, w, 2)

		draw.SimpleText(string.upper(me.sf2eLabel), "ixSf2eTiny", w * 0.5, 13,
			C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(tostring(me.sf2eValue), "ixSf2eNumberSmall", w * 0.5, 31,
			C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return plaque
end

--- Step rail for the respec wizard: numbered nodes on a red guide line.
function UI.StepRail(parent, steps)
	local rail = parent:Add("DPanel")

	rail:SetTall(52)
	rail.sf2eSteps = steps or {}
	rail.sf2eCurrent = 1

	rail.Paint = function(me, w, h)
		local count = #me.sf2eSteps

		if (count == 0) then
			return
		end

		local spacing = w / count
		local centerY = 20

		surface.SetDrawColor(C.brassDim.r, C.brassDim.g, C.brassDim.b, 120)
		surface.DrawRect(spacing * 0.5, centerY, w - spacing, 1)

		for i, label in ipairs(me.sf2eSteps) do
			local cx = spacing * (i - 0.5)
			local done = i < me.sf2eCurrent
			local active = i == me.sf2eCurrent
			local radius = active and 13 or 10

			surface.SetDrawColor(active and C.brass or (done and C.brassDim or C.panelDark))
			surface.DrawRect(cx - radius, centerY - radius, radius * 2, radius * 2)

			surface.SetDrawColor(active and C.brassBright or C.brassDim)
			surface.DrawOutlinedRect(cx - radius, centerY - radius, radius * 2, radius * 2)

			draw.SimpleText(done and "*" or tostring(i), "ixSf2eSmallBold", cx, centerY,
				active and C.text or (done and C.text or C.textDim),
				TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

			draw.SimpleText(string.upper(label), "ixSf2eTiny", cx, h - 9,
				active and C.text or C.textFaint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	return rail
end

--- Budget chip: "3 / 5 CLASS FEATS", red when overspent, green when exactly spent.
function UI.BudgetChip(parent, label, spent, total)
	local chip = parent:Add("DPanel")

	chip:SetTall(26)
	chip.sf2eLabel = label
	chip.sf2eSpent = spent or 0
	chip.sf2eTotal = total or 0

	chip.Paint = function(me, w, h)
		local over = me.sf2eSpent > me.sf2eTotal
		local exact = me.sf2eSpent == me.sf2eTotal
		local accent = over and C.danger or (exact and C.success or C.brass)

		surface.SetDrawColor(C.panelDark)
		surface.DrawRect(0, 0, w, h)

		surface.SetDrawColor(accent)
		surface.DrawOutlinedRect(0, 0, w, h)

		draw.SimpleText(string.format("%d / %d  %s", me.sf2eSpent, me.sf2eTotal, string.upper(me.sf2eLabel)),
			"ixSf2eTiny", w * 0.5, h * 0.5, accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return chip
end

--- Rank label helper shared by every panel.
function UI.RankName(rank)
	local rpg = ix.haven.rpg

	return (rpg and rpg.RANK_NAMES[rank]) or "Untrained"
end

--- Clickable read-only language row for the character sheet (set default speech).
-- Signature matches the older rpgUI helper so sheet call sites stay stable.
-- opts.adminFloor = locked staff % shown as the red left segment.
function UI.AddInteractiveLanguageRow(parent, title, value, maximum, detail, accent, th, opts)
	opts = istable(opts) and opts or {}
	th = istable(th) and th or {}

	local row = parent:Add("DPanel")

	row:Dock(TOP)
	row:SetTall(48)
	row:DockMargin(6, 0, 6, 4)
	row.title = tostring(title or "?")
	row.value = math.max(0, math.floor(tonumber(value) or 0))
	row.maximum = math.max(1, math.floor(tonumber(maximum) or 100))
	row.detail = tostring(detail or "")
	row.adminFloor = math.Clamp(math.floor(tonumber(opts.adminFloor) or 0), 0, 100)
	row.isDefault = opts.isDefault == true
	row.barAccent = accent or C.azure
	row.clickable = opts.clickable == true
	row:SetMouseInputEnabled(row.clickable)

	if (row.clickable) then
		row:SetCursor("hand")
	end

	row.Paint = function(me, w, h)
		local fill = me.isDefault and (C.panelLight or C.panel) or (th.cardBg or C.panelDark or C.panel)

		surface.SetDrawColor(fill)
		surface.DrawRect(0, 0, w, h)

		local barColor = me.barAccent or accent or C.azure

		surface.SetDrawColor(me.isDefault and barColor or C.brassDim)
		surface.DrawOutlinedRect(0, 0, w, h)

		if (me.isDefault) then
			surface.SetDrawColor(barColor)
			surface.DrawRect(0, 0, 3, h)
		end

		if (me.clickable and me:IsHovered()) then
			surface.SetDrawColor(255, 255, 255, 14)
			surface.DrawRect(0, 0, w, h)
		end

		local barX, barY, barW, barH = 10, h - 16, w - 20, 8
		local frac = math.Clamp(me.value / me.maximum, 0, 1)
		local adminFrac = math.Clamp(me.adminFloor / me.maximum, 0, 1)

		draw.SimpleText(me.title, "ixSf2eSmall", barX, 12,
			th.listText or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if (me.detail != "") then
			draw.SimpleText(me.detail, "ixSf2eTiny", w - 12, 12,
				C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		UI.PaintMeter(barX, barY, barW, barH, frac, barColor, nil, {
			adminFraction = adminFrac
		})
	end

	if (isfunction(opts.onClick)) then
		function row:OnMousePressed(mc)
			if (mc == MOUSE_LEFT and self.clickable) then
				opts.onClick(self)
			end
		end
	end

	return row
end

--- Shared language spend rows (chargen / level-up / language respec).
-- `allocation` is mutated in place: languageId -> 0-100 fluency.
-- @tparam Panel scroll parent scroll panel
-- @tparam table allocation fluency map
-- @tparam[opt] table opts `{ onChanged = function(), adminFloors = { [uid]=pct } }`
function UI.PopulateLanguageSpendList(scroll, allocation, opts)
	local rpg = ix.haven.rpg

	opts = istable(opts) and opts or {}
	allocation = istable(allocation) and allocation or {}
	local adminFloors = istable(opts.adminFloors) and opts.adminFloors or {}

	if (!IsValid(scroll) or !rpg) then
		return
	end

	-- Ensure allocation never sits below locked floors before drawing.
	if (rpg.ClampLanguageAllocToAdminFloors) then
		local clamped = rpg.ClampLanguageAllocToAdminFloors(allocation, adminFloors)

		for uid, pct in pairs(clamped) do
			allocation[uid] = pct
		end
	end

	-- Include hidden languages so known ones show in the list.
	local groups = rpg.BuildLanguageCategoryGroups and rpg.BuildLanguageCategoryGroups({includeHidden = true}) or {}

	if (#groups == 0) then
		local empty = scroll:Add("DLabel")

		empty:Dock(TOP)
		empty:SetTall(28)
		empty:DockMargin(4, 8, 0, 2)
		empty:SetFont("ixSf2eSmall")
		empty:SetTextColor(C.textDim)
		empty:SetText("No languages are registered.")

		return
	end

	for _, group in ipairs(groups) do
		local header = scroll:Add("DLabel")

		header:Dock(TOP)
		header:SetTall(22)
		header:DockMargin(4, 8, 0, 2)
		header:SetFont("ixSf2eSmallBold")
		header:SetTextColor(C.brassBright or C.brass)
		header:SetText(string.upper(tostring(group.name or group.ck or "Languages")))

		for _, entry in ipairs(group.entries or {}) do
			local uid = entry.uid
			local def = entry.def or {}
			local langDef = entry.langDef or {}
			local floorPct = math.Clamp(math.floor(tonumber(adminFloors[uid]) or 0), 0, 100)

			-- Admin floor implies recognized; absence from the map = not recognized (not the same as 0%).
			if (floorPct > 0 and allocation[uid] == nil) then
				allocation[uid] = floorPct
			end

			local function isRecognized()
				return allocation[uid] ~= nil
			end

			local isHidden = langDef.isHidden == true and !isRecognized()

			local row = scroll:Add("DPanel")

			if (!IsValid(row)) then
				continue
			end

			row:Dock(TOP)
			row:SetTall(56)
			row:DockMargin(0, 0, 6, 4)
			row._adminFloor = floorPct
			row._isHidden = isHidden
			row:SetMouseInputEnabled(!isHidden)

			local function syncRowFromAlloc()
				if (!IsValid(row)) then
					return
				end

				if (!isRecognized()) then
					row._percent = nil
					return
				end

				local pct = math.max(floorPct, math.Clamp(math.floor(tonumber(allocation[uid]) or 0), 0, 100))

				allocation[uid] = pct
				row._percent = pct
			end

			syncRowFromAlloc()

			local function fluencyTierLabel(percent)
				percent = math.Clamp(math.floor(tonumber(percent) or 0), 0, 100)

				if (ix.languages and ix.languages.GetFluencyLabel) then
					local label = ix.languages.GetFluencyLabel(def, percent)

					if (isstring(label) and label != "") then
						return label
					end
				end

				return nil
			end

			-- Declare before closures that close over it (Lua scope starts at the local line).
			local slider = row:Add("DNumSlider")

			local function forgetRecognition()
				if (floorPct > 0 or !isRecognized()) then
					return false
				end

				if (math.floor(tonumber(allocation[uid]) or 0) != 0) then
					return false
				end

				allocation[uid] = nil
				syncRowFromAlloc()

				if (IsValid(slider)) then
					slider:SetVisible(false)
				end

				if (isfunction(opts.onChanged)) then
					opts.onChanged(uid, nil)
				end

				return true
			end

			row.Paint = function(me, w, h)
				local recognized = isRecognized()
				local isHidden = me._isHidden == true

				-- Whited out / dimmed rendering for hidden languages not yet recognized.
				if (isHidden and !recognized) then
					surface.SetDrawColor(C.panel)
					surface.DrawRect(0, 0, w, h)
					surface.SetDrawColor(C.textDim)
					surface.DrawOutlinedRect(0, 0, w, h)
				else
					surface.SetDrawColor(me:IsHovered() and C.panelLight or C.panel)
					surface.DrawRect(0, 0, w, h)
					surface.SetDrawColor(C.brassDim)
					surface.DrawOutlinedRect(0, 0, w, h)
				end

				local percent = recognized and math.Clamp(math.floor(tonumber(me._percent) or 0), 0, 100) or nil
				local admin = math.Clamp(math.floor(tonumber(me._adminFloor) or 0), 0, 100)
				local barX, barY, barW, barH = 12, 30, w - 24, 16

				local textColor = (isHidden and !recognized) and C.textDim or C.text
				draw.SimpleText(def.name or uid, "ixSf2eBody", 12, 14,
					textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

				if (admin > 0) then
					draw.SimpleText(string.format("Forced Allocation: %d%%", admin), "ixSf2eTiny", w - 12, 14,
						C.crimson or C.danger, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				elseif (isHidden and !recognized) then
					draw.SimpleText("Hidden Lore", "ixSf2eTiny", w - 12, 14,
						C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				elseif (!recognized) then
					draw.SimpleText("Click to recognize", "ixSf2eTiny", w - 12, 14,
						C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				elseif (percent == 0) then
					draw.SimpleText("Click to unrecognize", "ixSf2eTiny", w - 12, 14,
						C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				else
					local tier = fluencyTierLabel(percent)

					if (tier) then
						draw.SimpleText(tier, "ixSf2eTiny", w - 12, 14,
							C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					end
				end

				local barLabel = recognized and string.format("%d%%", percent or 0) or "—"

				UI.PaintMeter(barX, barY, barW, barH, (percent or 0) / 100, C.azure,
					barLabel, {
						adminFraction = admin / 100
					})

				if (recognized and me:IsHovered()) then
					surface.SetDrawColor(255, 255, 255, recognized and 10 or 18)
					surface.DrawRect(barX, barY, barW, barH)
				end
			end

			local tip = def.description or ""

			tip = (tip != "" and (tip .. "\n\n") or "")

			if (row._isHidden and !isRecognized()) then
				tip = tip .. "This is a hidden lore language. You cannot recognize it without staff approval.\n\n"
			else
				tip = tip .. "Left-click the row to recognize a language (15 pool points at 0% fluency).\n"
					.. "At 0% fluency, left-click the row (or the bar without dragging) to forget recognition (when no forced allocation).\n\n"
			end

			if (floorPct > 0) then
				tip = tip .. string.format("Forced Allocation: %d%% (staff only can lower).", floorPct)
			end

			UI.SetTooltip(row, tip)

			slider:SetMin(math.max(floorPct, 0))
			slider:SetMax(100)
			slider:SetDecimals(0)
			slider:SetText("")
			slider:SetVisible(isRecognized() and !row._isHidden)

			if (isRecognized()) then
				slider:SetValue(row._percent or math.max(floorPct, 0))
			end

			slider.Label:SetVisible(false)

			if (IsValid(slider.TextArea)) then
				slider.TextArea:SetVisible(false)
				slider.TextArea:SetWide(0)
			end

			if (IsValid(slider.Slider)) then
				slider.Slider.Paint = function() end

				if (IsValid(slider.Slider.Knob)) then
					slider.Slider.Knob.Paint = function(knob, kw, kh)
						local hovered = knob:IsHovered() or slider.Dragging

						surface.SetDrawColor(hovered and (C.gold or C.brassBright) or (C.brass or color_white))
						surface.DrawRect(math.floor(kw * 0.5) - 1, 0, 3, kh)
					end
				end
			end

			slider.Paint = function() end
			slider.OnValueChanged = function(_, value)
				if (!isRecognized()) then
					return
				end

				local percent = math.max(floorPct, math.Clamp(math.floor(value), 0, 100))

				allocation[uid] = percent
				row._percent = percent

				if (isfunction(opts.onChanged)) then
					opts.onChanged(uid, percent)
				end
			end

			-- At 0%: left-click the bar/knob without dragging forgets recognition.
			local clickTrack = nil

			local function markClickPress()
				clickTrack = {
					x = gui.MouseX(),
					y = gui.MouseY(),
					value = math.floor(tonumber(slider:GetValue()) or 0)
				}
			end

			local function finishClickRelease()
				local track = clickTrack
				clickTrack = nil

				if (!track) then
					return
				end

				if (math.abs(gui.MouseX() - track.x) > 5 or math.abs(gui.MouseY() - track.y) > 5) then
					return
				end

				if (track.value != 0 or math.floor(tonumber(allocation[uid]) or 0) != 0) then
					return
				end

				forgetRecognition()
			end

			local function hookClickPanel(panel)
				if (!IsValid(panel)) then
					return
				end

				local oldPressed = panel.OnMousePressed
				local oldReleased = panel.OnMouseReleased

				panel.OnMousePressed = function(me, code)
					if (code == MOUSE_LEFT) then
						markClickPress()
					end

					if (isfunction(oldPressed)) then
						return oldPressed(me, code)
					end
				end

				panel.OnMouseReleased = function(me, code)
					if (isfunction(oldReleased)) then
						oldReleased(me, code)
					end

					if (code == MOUSE_LEFT) then
						finishClickRelease()
					end
				end
			end

			if (IsValid(slider.Slider)) then
				hookClickPanel(slider.Slider)
				hookClickPanel(slider.Slider.Knob)
			end

			function row:OnMousePressed(mc)
				if (mc != MOUSE_LEFT) then
					return
				end

				-- Hidden languages cannot be recognized by players.
				if (row._isHidden and !isRecognized()) then
					return
				end

				-- Whole row frame: recognize, or unrecognize when still at 0%.
				if (!isRecognized() and floorPct <= 0) then
					allocation[uid] = 0
					syncRowFromAlloc()
					slider:SetVisible(true)
					slider:SetValue(row._percent or 0)

					if (isfunction(opts.onChanged)) then
						opts.onChanged(uid, 0)
					end

					return
				end

				if (isRecognized() and floorPct <= 0
					and math.floor(tonumber(allocation[uid]) or 0) == 0) then
					forgetRecognition()
				end
			end

			row.PerformLayout = function(me, w, h)
				slider:SetPos(8, 26)
				slider:SetSize(math.max(40, w - 16), 24)
			end
		end
	end
end
