local PANEL = {}
local ROW_R = 8
--- Left hover strip (not schema accent): explicit saturated mid-dark red.
local TRAVEL_ROW_HOVER_ACCENT = Color(145, 12, 37, 235)
--- Matches TeleDoor entity tooltip locked / inaccessible row text.
local TELEDOOR_ALERT_TEXT = Color(255, 0, 72, 255)
--- Hover fill when destination is listed but not usable (inaccessible, not hidden).
local TRAVEL_ROW_HOVER_INACCESS = Color(78, 44, 60, 255)

local function teledoorDrawFatLine(x1, y1, x2, y2, thick)
	thick = math.Clamp(math.Round(thick), 1, 3)
	surface.DrawLine(x1, y1, x2, y2)
	if thick >= 2 then
		surface.DrawLine(x1 + 1, y1, x2 + 1, y2)
		surface.DrawLine(x1, y1 + 1, x2, y2 + 1)
	end
	if thick >= 3 then
		surface.DrawLine(x1 - 1, y1, x2 - 1, y2)
		surface.DrawLine(x1, y1 - 1, x2, y2 - 1)
	end
end

--- Padlock in the icon box: centered stack, rounded body/shackle, soft ring + halos (GMod has no real AA).
local function teledoorDrawTravelLockIcon(px, py, sz, col)
	if sz < 8 then return end
	col = col or Color(230, 232, 240, 220)
	local cx = px + sz * 0.5
	local cy = py + sz * 0.5
	local function colA(c, a)
		a = math.Clamp(math.Round(a), 0, 255)
		return Color(c.r, c.g, c.b, a)
	end

	local ringR = sz * 0.44
	local nRing = math.Clamp(math.Round(sz * 1.15), 48, 72)
	local fat = math.max(2, math.floor(sz * 0.062 + 0.5))

	-- Wider, faint ring pass (reads smoother than a single hard stroke)
	surface.SetDrawColor(col.r, col.g, col.b, math.floor(col.a * 0.22))
	for i = 0, nRing - 1 do
		local a0 = (i / nRing) * math.pi * 2
		local a1 = ((i + 1) / nRing) * math.pi * 2
		teledoorDrawFatLine(
			math.Round(cx + math.cos(a0) * (ringR + 1.25)),
			math.Round(cy + math.sin(a0) * (ringR + 1.25)),
			math.Round(cx + math.cos(a1) * (ringR + 1.25)),
			math.Round(cy + math.sin(a1) * (ringR + 1.25)),
			math.max(1, fat - 1)
		)
	end

	surface.SetDrawColor(col.r, col.g, col.b, col.a)
	for i = 0, nRing - 1 do
		local a0 = (i / nRing) * math.pi * 2
		local a1 = ((i + 1) / nRing) * math.pi * 2
		teledoorDrawFatLine(
			math.Round(cx + math.cos(a0) * ringR),
			math.Round(cy + math.sin(a0) * ringR),
			math.Round(cx + math.cos(a1) * ringR),
			math.Round(cy + math.sin(a1) * ringR),
			fat
		)
	end

	-- Vertically center cap + legs + body as one glyph (fixes top-left bias from py-anchored body)
	local bh = math.max(6, math.Round(sz * 0.30))
	local legH = math.max(5, math.Round(sz * 0.19))
	local capH = math.max(3, math.Round(sz * 0.088))
	local stack = capH + legH + bh
	local bodyBtm = math.Round(cy + stack * 0.5)
	local btop = bodyBtm - bh
	local legTop = btop - legH
	local capTop = legTop - capH
	local bw = math.max(6, math.Round(sz * 0.40))
	local bleft = math.Round(cx - bw * 0.5)
	local br = math.max(3, math.Round(sz * 0.11))

	draw.RoundedBox(br + 1, bleft - 1, btop - 1, bw + 2, bh + 2, colA(col, col.a * 0.2))
	draw.RoundedBox(br, bleft, btop, bw, bh, col)

	local kh = math.max(2, math.Round(sz * 0.056))
	surface.SetDrawColor(
		math.Clamp(col.r - 55, 0, 255),
		math.Clamp(col.g - 55, 0, 255),
		math.Clamp(col.b - 55, 0, 255),
		col.a
	)
	surface.DrawRect(math.Round(cx - kh * 0.5), btop + math.Round(bh * 0.52), kh, kh)
	surface.SetDrawColor(col.r, col.g, col.b, col.a)

	local stem = math.max(3, math.Round(sz * 0.10))
	local gapInner = math.max(3, math.Round(sz * 0.15))
	local xL = math.Round(cx - gapInner * 0.5 - stem)
	local xR = math.Round(cx + gapInner * 0.5)
	local capW = (xR + stem) - xL
	local legRad = math.max(1, math.min(math.floor(stem * 0.5), math.max(2, math.Round(sz * 0.06))))
	local capRad = math.min(math.max(2, math.Round(sz * 0.07)), math.floor(capH * 0.55))

	draw.RoundedBox(legRad + 1, xL - 1, legTop - 1, stem + 2, legH + 2, colA(col, col.a * 0.18))
	draw.RoundedBox(legRad + 1, xR - 1, legTop - 1, stem + 2, legH + 2, colA(col, col.a * 0.18))
	draw.RoundedBox(capRad + 1, xL - 1, capTop - 1, capW + 2, capH + 2, colA(col, col.a * 0.18))

	draw.RoundedBox(legRad, xL, legTop, stem, legH, col)
	draw.RoundedBox(legRad, xR, legTop, stem, legH, col)
	draw.RoundedBox(capRad, xL, capTop, capW, capH, col)
end

--- Word-wrap to any number of lines (no ellipsis cap). Returns { lines }, lineHeightPx.
local function teledoorWrapText(text, font, maxWidth)
	surface.SetFont(font)
	local _, lineH = surface.GetTextSize(" ")
	lineH = math.max(lineH or 14, 14)
	maxWidth = math.max(48, maxWidth)
	text = string.Trim(text or "")
	if text == "" then return {}, lineH end

	local words = {}
	for w in string.gmatch(text, "%S+") do
		words[#words + 1] = w
	end
	if #words == 0 then
		return { text }, lineH
	end

	local lines = {}
	local i = 1
	while i <= #words do
		local line = ""
		while i <= #words do
			local trial = line == "" and words[i] or (line .. " " .. words[i])
			if surface.GetTextSize(trial) <= maxWidth then
				line = trial
				i = i + 1
			else
				break
			end
		end
		if line == "" then
			local wLong = words[i]
			local w0 = wLong
			while #w0 > 1 and surface.GetTextSize(w0) > maxWidth do
				w0 = string.sub(w0, 1, #w0 - 1)
			end
			line = w0
			if #w0 < #wLong then
				words[i] = w0
				table.insert(words, i + 1, string.sub(wLong, #w0 + 1))
			end
			i = i + 1
		end
		lines[#lines + 1] = line
	end
	return lines, lineH
end

--- Re-wrap description / inaccessible lines to the row’s real width so text never spills past the rounded panel.
local function teledoorApplyRowLayout(btn)
	if not IsValid(btn) or not btn._td then return end
	local w = btn:GetWide()
	if w < 48 then return end
	local td = btn._td
	local sc = td.sc
	local padL = math.ceil(18 * sc)
	local padR = math.ceil(14 * sc)
	local maxW = w - padL - padR - td.lockReserve
	maxW = math.max(48, maxW)

	surface.SetFont(td.font)
	local _, lineH0 = surface.GetTextSize(" ")
	local lineH = math.max(lineH0 or 14, 14)

	local descLines, lhDesc = teledoorWrapText(td.sub, td.font, maxW)
	if lhDesc then lineH = lhDesc end
	local warnLines = {}
	if td.warnListedInaccess and td.accessRaw ~= "" then
		warnLines = teledoorWrapText(td.accessRaw, td.font, maxW)
	end

	local numDesc, numWarn = #descLines, #warnLines
	local lockY = td.padT + math.floor((lineH - td.lockSz) / 2)
	lockY = math.max(math.ceil(2 * sc), lockY)
	local titleBandBottom = td.padT + lineH
	if td.hasPwd then
		titleBandBottom = math.max(titleBandBottom, lockY + td.lockSz)
	end
	local yAfterTitle = titleBandBottom
	local yAfterDesc = yAfterTitle
	if numDesc > 0 then
		yAfterDesc = yAfterTitle + td.gap + numDesc * lineH
	end
	local yWarnStart = 0
	if numWarn > 0 then
		yWarnStart = (numDesc > 0) and (yAfterDesc + td.gapWarn) or (yAfterTitle + td.gapWarn)
	end
	local rowH = yAfterDesc + td.padB
	if numWarn > 0 then
		rowH = yWarnStart + numWarn * lineH + td.padB
	end

	btn._paint = {
		lineH = lineH,
		descLines = descLines,
		warnLines = warnLines,
		numDesc = numDesc,
		numWarn = numWarn,
		lockY = lockY,
		yAfterTitle = yAfterTitle,
		yWarnStart = yWarnStart,
		padL = padL,
	}
	btn:SetTall(math.ceil(rowH))
	btn._tdLayoutW = w
end

function PANEL:Init()
	self.theme = TELEDOOR_UI.Theme()
	self.scale = TELEDOOR_UI.Scale()
	local sc = self.scale
	local th = self.theme

	self:SetSize(math.min(520 * sc, ScrW() * 0.9), math.min(480 * sc, ScrH() * 0.88))
	self:SetTitle("")
	self:ShowCloseButton(true)
	self:SetDraggable(true)
	self:SetSizable(false)
	self:SetPaintShadow(true)

	self.searchWrap = self:Add("Panel")
	self.searchWrap:Dock(TOP)
	self.searchWrap:SetTall(math.ceil(42 * sc))
	self.searchWrap:DockMargin(math.ceil(16 * sc), math.ceil(54 * sc), math.ceil(16 * sc), math.ceil(10 * sc))
	self.searchWrap.Paint = function() end

	self.search = self.searchWrap:Add("DTextEntry")
	self.search:Dock(FILL)
	self.search:DockMargin(math.ceil(10 * sc), math.ceil(8 * sc), math.ceil(10 * sc), math.ceil(8 * sc))
	self.search:SetDrawLanguageID(false)
	self.search:SetPlaceholderText("Search Destinations…")
	self.search:SetFont(th.fontSmall or "ixSmallFont")
	TELEDOOR_UI.StyleTextEntry(self.search, th, sc)
	self.search.OnChange = function()
		self:RefreshList()
	end

	self.scroll = self:Add("DScrollPanel")
	self.scroll:Dock(FILL)
	self.scroll:DockMargin(math.ceil(16 * sc), 0, math.ceil(16 * sc), math.ceil(16 * sc))
	self.scroll.Paint = function(s, w, h)
		draw.RoundedBox((th.contentRadius or 10) * sc, 0, 0, w, h, th.contentBg or Color(32, 35, 42))
	end
	TELEDOOR_UI.StyleScrollBar(self.scroll:GetVBar(), th, sc)
	local canvas = self.scroll:GetCanvas()
	if IsValid(canvas) and canvas.DockPadding then
		canvas:DockPadding(4 * sc, 4 * sc, 4 * sc, 4 * sc)
	end

	self.Paint = function(s, w, h)
		s.theme = TELEDOOR_UI.Theme()
		TELEDOOR_UI.PaintFrame(s, w, h, "Select Destination", s.theme, s.scale, 48)
	end

	timer.Simple(0, function()
		if not IsValid(self) then return end
		if IsValid(self.lblTitle) then
			self.lblTitle:SetVisible(false)
			self.lblTitle:SetTall(0)
		end
		if IsValid(self.btnClose) then
			TELEDOOR_UI.StyleFrameClose(self.btnClose, self.theme, self.scale)
		end
	end)
end

function PANEL:PerformLayout(w, h)
	local sc = self.scale or 1
	local band = math.ceil(48 * sc)
	local bh = math.ceil(22 * sc)
	if IsValid(self.btnClose) then
		self.btnClose:SetPos(w - math.ceil(38 * sc), math.max(0, math.floor((band - bh) / 2)))
		self.btnClose:SetSize(bh, bh)
	end
end

function PANEL:SetSource(ent, destTable)
	self.Entrance = ent
	self.AllDests = destTable or {}
	self:RefreshList()
end

function PANEL:RefreshList()
	if not IsValid(self.scroll) then return end
	self.scroll:Clear()
	local th = self.theme
	local sc = self.scale

	local q = string.lower(string.Trim(self.search:GetValue() or ""))
	for _, row in ipairs(self.AllDests or {}) do
		local name = string.lower(row.name or "")
		local desc = string.lower(row.desc or "")
		local am = string.lower(row.accessMsg or "")
		if q == "" or name:find(q, 1, true) or desc:find(q, 1, true) or am:find(q, 1, true) then
			local b = self.scroll:Add("DButton")
			b:SetText("")
			b:Dock(TOP)
			b:DockMargin(0, 0, 0, math.ceil(8 * sc))
			b:SetCursor("hand")

			local title = row.name or "Destination"
			local sub = row.desc or ""
			local font = th.fontSmall or "ixSmallFont"
			local hasPwd = row.hasPassword and true or false
			local acc = row.accessible
			if acc == nil then acc = true end
			local warnListedInaccess = not acc
			local accessRaw = warnListedInaccess and string.Trim(row.accessMsg or "") or ""
			if warnListedInaccess and accessRaw == "" then
				accessRaw = "This door is inaccessible."
			end

			local lockSz = math.max(28, math.ceil(26 * sc))
			local lockReserve = hasPwd and (lockSz + math.ceil(12 * sc)) or 0
			local padT = math.ceil(12 * sc)
			local gap = math.ceil(6 * sc)
			local gapWarn = math.ceil(6 * sc)
			local padB = math.ceil(10 * sc)

			b._td = {
				th = th,
				sc = sc,
				font = font,
				title = title,
				sub = sub,
				accessRaw = accessRaw,
				hasPwd = hasPwd,
				lockSz = lockSz,
				lockReserve = lockReserve,
				warnListedInaccess = warnListedInaccess,
				padT = padT,
				gap = gap,
				gapWarn = gapWarn,
				padB = padB,
			}
			b._tdLayoutW = nil
			b:SetTall(math.ceil(padT + 40 + padB))

			b.Paint = function(s, pw, ph)
				if pw >= 48 and s._tdLayoutW ~= pw then
					teledoorApplyRowLayout(s)
				end
				local td = s._td
				local pl = s._paint
				local hov = s:IsHovered()
				local base
				if hov then
					base = td.warnListedInaccess and TRAVEL_ROW_HOVER_INACCESS or (td.th.listRowHover or Color(58, 62, 74))
				else
					base = td.th.listRowEven or Color(38, 41, 50)
				end
				draw.RoundedBox(ROW_R * td.sc, 0, 0, pw, ph, base)
				if hov then
					surface.SetDrawColor(TRAVEL_ROW_HOVER_ACCENT.r, TRAVEL_ROW_HOVER_ACCENT.g, TRAVEL_ROW_HOVER_ACCENT.b, TRAVEL_ROW_HOVER_ACCENT.a)
					local insetV = math.max(math.ceil(6 * td.sc), math.floor(ROW_R * td.sc * 0.65))
					local barH = math.max(math.ceil(8 * td.sc), ph - insetV * 2)
					surface.DrawRect(math.ceil(4 * td.sc), insetV, math.ceil(3 * td.sc), barH)
				end
				if not pl then return end
				draw.SimpleText(td.title, td.font, pl.padL, td.padT, td.th.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				if td.hasPwd then
					local lx = pw - td.lockSz - math.ceil(12 * td.sc)
					local c = td.th.listText or color_white
					teledoorDrawTravelLockIcon(lx, pl.lockY, td.lockSz, Color(c.r, c.g, c.b, 228))
				end
				local yd = pl.yAfterTitle + td.gap
				local dim = td.th.listTextDim or Color(160, 164, 176)
				for li = 1, pl.numDesc do
					draw.SimpleText(pl.descLines[li], td.font, pl.padL, yd, dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					yd = yd + pl.lineH
				end
				if pl.numWarn > 0 then
					local yw = pl.yWarnStart
					for wi = 1, pl.numWarn do
						draw.SimpleText(pl.warnLines[wi], td.font, pl.padL, yw, TELEDOOR_ALERT_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
						yw = yw + pl.lineH
					end
				end
			end

			b.DoClick = function()
				if not acc then
					surface.PlaySound("buttons/button10.wav")
					return
				end
				surface.PlaySound("ui/buttonclick.wav")
				if not IsValid(self.Entrance) then return end
				net.Start("ixTeleDoor_TravelPick")
					net.WriteEntity(self.Entrance)
					net.WriteString(row.id or "")
				net.SendToServer()
				self:Remove()
			end

			if row.isRemote then
				b:SetTooltip((row.map and row.map ~= "" and ("Map: " .. row.map)) or "Remote node destination")
			end
		end
	end
end

vgui.Register("ixTeleDoorTravel", PANEL, "DFrame")

net.Receive("ixTeleDoor_TravelOpen", function()
	local entrance = net.ReadEntity()
	local tbl = net.ReadTable()
	if not IsValid(entrance) then return end
	local f = vgui.Create("ixTeleDoorTravel")
	f:Center()
	f:SetSource(entrance, tbl)
	f:MakePopup()
end)
