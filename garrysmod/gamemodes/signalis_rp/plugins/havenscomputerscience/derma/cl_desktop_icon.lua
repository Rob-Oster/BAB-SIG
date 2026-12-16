--[[
	Draggable desktop shortcut (XP interaction, Signalis icon styling).
]]

local PANEL = {}
local ICON_W, ICON_H = 96, 112
local TILE = 40
local LABEL_PAD = 2
local MAX_LABEL_LINES = 3

AccessorFunc(PANEL, "iconId", "IconID", FORCE_STRING)
AccessorFunc(PANEL, "label", "Label", FORCE_STRING)
AccessorFunc(PANEL, "programId", "ProgramID", FORCE_STRING)

function PANEL:Init()
	ix.cs.theme.EnsureFonts()

	self:SetSize(ICON_W, ICON_H)
	self:SetMouseInputEnabled(true)
	self:SetCursor("hand")

	self.dragging = false
	self.dragOX = 0
	self.dragOY = 0
	self.selected = false
	self.glyph = "■"
	self.iconMat = nil
end

function PANEL:SetGlyph(g)
	self.glyph = g or "■"
end

function PANEL:SetIconMaterial(mat)
	self.iconMat = mat
end

function PANEL:OnMousePressed(code)
	if (code == MOUSE_LEFT) then
		self.selected = true
		self.dragging = true
		local mx, my = self:CursorPos()
		self.dragOX, self.dragOY = mx, my
		self:MouseCapture(true)
		self:MoveToFront()

		local desk = self:GetParent()

		if (IsValid(desk) and desk.ClearIconSelection) then
			desk:ClearIconSelection(self)
		end
	elseif (code == MOUSE_RIGHT) then
		local desk = self:GetParent()

		if (IsValid(desk) and desk.OpenIconMenu) then
			desk:OpenIconMenu(self)
		end
	end
end

function PANEL:OnMouseReleased(code)
	if (code != MOUSE_LEFT) then
		return
	end

	local wasDrag = self.dragging and self._moved
	self.dragging = false
	self:MouseCapture(false)

	if (wasDrag) then
		local desk = self:GetParent()

		if (IsValid(desk) and desk.OnIconDropped) then
			desk:OnIconDropped(self)
		end
	else
		-- Click without drag: defer double-click detect.
		local now = RealTime()

		if (self._lastClick and (now - self._lastClick) < 0.35) then
			self._lastClick = nil
			local desk = self:GetParent()

			if (IsValid(desk) and desk.OnIconActivated) then
				desk:OnIconActivated(self)
			end
		else
			self._lastClick = now
		end
	end

	self._moved = false
end

function PANEL:Think()
	if (!self.dragging) then
		return
	end

	local desk = self:GetParent()

	if (!IsValid(desk)) then
		return
	end

	-- Parent-local cursor (works while captured / dragged outside the icon).
	local cx, cy = desk:CursorPos()
	local nx = cx - self.dragOX
	local ny = cy - self.dragOY
	local maxX = math.max(0, desk:GetWide() - self:GetWide())
	local maxY = math.max(0, desk:GetTall() - self:GetTall())

	nx = math.Clamp(nx, 0, maxX)
	ny = math.Clamp(ny, 0, maxY)

	local lx, ly = self:GetPos()

	if (math.abs(nx - lx) > 2 or math.abs(ny - ly) > 2) then
		self._moved = true
	end

	self:SetPos(nx, ny)
end

--- Build wrapped lines that never exceed maxW (word wrap, then hard-break).
local function WrapLabel(text, font, maxW)
	text = tostring(text or "")
	surface.SetFont(font)

	local spaceW = select(1, surface.GetTextSize(" "))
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

	local function appendWord(word)
		local ww = select(1, surface.GetTextSize(word))

		if (ww <= maxW) then
			if (cur != "" and curW + spaceW + ww > maxW) then
				pushLine()
			end

			if (cur == "") then
				cur = word
				curW = ww
			else
				cur = cur .. " " .. word
				curW = curW + spaceW + ww
			end

			return
		end

		-- Word alone is wider than the cell: break by character.
		if (cur != "") then
			pushLine()
		end

		for i = 1, #word do
			local ch = string.sub(word, i, i)
			local cw = select(1, surface.GetTextSize(ch))

			if (cur != "" and curW + cw > maxW) then
				pushLine()
			end

			cur = cur .. ch
			curW = curW + cw
		end
	end

	for word in string.gmatch(text, "%S+") do
		appendWord(word)

		if (#lines >= MAX_LABEL_LINES) then
			break
		end
	end

	pushLine()

	if (#lines < 1) then
		lines[1] = text
	end

	-- Soft-cap: merge overflow into last visible line with ellipsis feel (trim).
	if (#lines > MAX_LABEL_LINES) then
		local kept = {}

		for i = 1, MAX_LABEL_LINES do
			kept[i] = lines[i]
		end

		lines = kept
	end

	-- Ensure every stored line still measures <= maxW (defense against font quirks).
	for i, line in ipairs(lines) do
		while (select(1, surface.GetTextSize(line)) > maxW and #line > 1) do
			line = string.sub(line, 1, #line - 1)
		end

		lines[i] = line
	end

	return lines, select(2, surface.GetTextSize("Hg"))
end

function PANEL:Paint(w, h)
	local C = ix.cs.theme.col
	local selected = self.selected
	local tx, ty = (w - TILE) * 0.5, 4
	local font = "ixCSIcon"
	local maxW = math.max(8, w - LABEL_PAD * 2)
	local label = self.label or ""
	local lines, lineH = WrapLabel(label, font, maxW)

	surface.SetDrawColor(selected and Color(90, 28, 34, 220) or Color(40, 50, 52, 200))
	surface.DrawRect(tx, ty, TILE, TILE)
	ix.cs.theme.DrawBevel(tx, ty, TILE, TILE, false)

	local drawn = ix.cs.theme.DrawIconMaterial(self.iconMat, tx + 4, ty + 4, TILE - 8, TILE - 8)

	if (!drawn) then
		draw.SimpleText(self.glyph, "ixCSTitle", tx + TILE * 0.5, ty + TILE * 0.5, C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local ly = ty + TILE + 4
	local boxH = (#lines * lineH) + 2

	if (selected) then
		surface.SetDrawColor(90, 28, 34, 200)
		surface.DrawRect(LABEL_PAD, ly - 1, w - LABEL_PAD * 2, boxH)
	end

	local cx = w * 0.5
	local shadow = C.iconShadow
	local col = C.iconLabel

	for i, line in ipairs(lines) do
		local y = ly + (i - 1) * lineH

		if (shadow) then
			draw.SimpleText(line, font, cx + 1, y + 1, shadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		draw.SimpleText(line, font, cx, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end

vgui.Register("ixCSDesktopIcon", PANEL, "DPanel")
