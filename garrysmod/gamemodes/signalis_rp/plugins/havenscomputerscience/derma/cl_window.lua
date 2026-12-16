--[[
	Signalis-style application window.
	Minimize / Maximize / Close on the right; draggable title; resize grip.
]]

local PANEL = {}
local TITLE_H = 26
local GRIP = 18
local BTN = 18
local BTN_GAP = 2

AccessorFunc(PANEL, "titleText", "TitleText", FORCE_STRING)
AccessorFunc(PANEL, "minW", "MinWidth", FORCE_NUMBER)
AccessorFunc(PANEL, "minH", "MinHeight", FORCE_NUMBER)
AccessorFunc(PANEL, "windowId", "WindowID", FORCE_STRING)

function PANEL:Init()
	ix.cs.theme.EnsureFonts()

	self:SetTitleText("WINDOW")
	self:SetMinWidth(240)
	self:SetMinHeight(180)
	self:SetSize(380, 280)
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)

	self.dragging = false
	self.resizing = false
	self.maximized = false
	self.minimized = false
	self.restoreGeom = nil
	self.dragOX = 0
	self.dragOY = 0

	local function PaintWinBtn(btn, w, h, glyph, hoverCol)
		local C = ix.cs.theme.col
		surface.SetDrawColor(btn:IsHovered() and (hoverCol or Color(160, 40, 40)) or C.titleDark)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText(glyph, "ixCSSmall", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	self.closeBtn = self:Add("DButton")
	self.closeBtn:SetText("")
	self.closeBtn:SetSize(BTN, BTN)
	self.closeBtn:SetZPos(20)
	self.closeBtn.Paint = function(btn, w, h)
		PaintWinBtn(btn, w, h, "X", Color(160, 40, 40))
	end
	self.closeBtn.DoClick = function()
		self:OnClose()
	end

	self.minBtn = self:Add("DButton")
	self.minBtn:SetText("")
	self.minBtn:SetSize(BTN, BTN)
	self.minBtn:SetZPos(20)
	self.minBtn.Paint = function(btn, w, h)
		PaintWinBtn(btn, w, h, "_", Color(90, 90, 100))
	end
	self.minBtn.DoClick = function()
		self:OnMinimize()
	end

	self.maxBtn = self:Add("DButton")
	self.maxBtn:SetText("")
	self.maxBtn:SetSize(BTN, BTN)
	self.maxBtn:SetZPos(20)
	self.maxBtn.Paint = function(btn, w, h)
		PaintWinBtn(btn, w, h, self.maximized and "▣" or "□", Color(90, 90, 100))
	end
	self.maxBtn.DoClick = function()
		self:OnMaximize()
	end

	self.content = self:Add("DPanel")
	self.content:Dock(FILL)
	self.content:DockMargin(6, TITLE_H + 4, 6, GRIP + 2)
	self.content:SetZPos(1)
	self.content:SetMouseInputEnabled(true)
	self.content.Paint = function(_, w, h)
		surface.SetDrawColor(ix.cs.theme.col.face)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, true)
	end
	-- Empty content area (children still need the Think hover path below).
	self.content.OnMousePressed = function(_, code)
		if (code == MOUSE_LEFT) then
			self:FocusWindow()
		end
	end

	-- Dedicated grip so content children cannot steal resize hits.
	self.resizeGrip = self:Add("DPanel")
	self.resizeGrip:SetSize(GRIP, GRIP)
	self.resizeGrip:SetZPos(30)
	self.resizeGrip:SetCursor("sizenwse")
	self.resizeGrip:SetMouseInputEnabled(true)
	self.resizeGrip.Paint = function(_, gw, gh)
		if (self.maximized) then
			return
		end

		local C = ix.cs.theme.col
		surface.SetDrawColor(C.bevelDark)

		for i = 0, 2 do
			local o = 4 + i * 3
			surface.DrawRect(gw - o - 2, gh - 5, 2, 2)
			surface.DrawRect(gw - 5, gh - o - 2, 2, 2)
		end
	end
	self.resizeGrip.OnMousePressed = function(_, code)
		if (code != MOUSE_LEFT or self.maximized) then
			return
		end

		self:FocusWindow()
		self.resizing = true
		self._resizeMX, self._resizeMY = gui.MouseX(), gui.MouseY()
		self._startW, self._startH = self:GetWide(), self:GetTall()
		self.resizeGrip:MouseCapture(true)
	end
	self.resizeGrip.OnMouseReleased = function(_, code)
		if (code != MOUSE_LEFT) then
			return
		end

		self.resizing = false
		self.resizeGrip:MouseCapture(false)

		local parent = self:GetParent()

		if (IsValid(parent) and parent.RememberWindowGeom) then
			parent:RememberWindowGeom(self)
		end
	end
end

function PANEL:GetContent()
	return self.content
end

function PANEL:ChromeButtonWidth()
	return 6 + (BTN + BTN_GAP) * 3
end

function PANEL:OnClose()
	self:Remove()
end

function PANEL:OnMinimize()
	self.minimized = true
	self:SetVisible(false)

	local parent = self:GetParent()

	if (IsValid(parent) and parent.OnWindowMinimized) then
		parent:OnWindowMinimized(self)
	end
end

function PANEL:RestoreFromTaskbar()
	self.minimized = false
	self:SetVisible(true)
	self:FocusWindow()
end

--- Raise this window above sibling app windows (title, content, or any child click).
function PANEL:FocusWindow()
	if (self.minimized or !self:IsVisible()) then
		return
	end

	self:MoveToFront()

	local parent = self:GetParent()
	local z = 100

	if (IsValid(parent)) then
		for _, child in ipairs(parent:GetChildren() or {}) do
			if (IsValid(child) and child != self and isfunction(child.GetWindowID) and child:GetWindowID()) then
				z = math.max(z, tonumber(child:GetZPos()) or 0)
			end
		end
	end

	self:SetZPos(z + 1)
end

function PANEL:OnMaximize()
	local parent = self:GetParent()

	if (!IsValid(parent)) then
		return
	end

	if (self.maximized) then
		self.maximized = false

		if (self.restoreGeom) then
			self:SetPos(self.restoreGeom.x, self.restoreGeom.y)
			self:SetSize(self.restoreGeom.w, self.restoreGeom.h)
		end
	else
		local x, y = self:GetPos()
		self.restoreGeom = {x = x, y = y, w = self:GetWide(), h = self:GetTall()}
		self.maximized = true
		self:SetPos(0, 0)
		self:SetSize(parent:GetWide(), parent:GetTall())
	end

	if (IsValid(self.resizeGrip)) then
		self.resizeGrip:SetVisible(!self.maximized)
	end

	if (IsValid(parent) and parent.RememberWindowGeom) then
		parent:RememberWindowGeom(self)
	end
end

function PANEL:OnMousePressed(code)
	if (code != MOUSE_LEFT) then
		return
	end

	local mx, my = self:CursorPos()

	self:FocusWindow()

	local w = self:GetWide()

	-- Title drag excludes the right-hand chrome buttons.
	if (my <= TITLE_H and mx < w - self:ChromeButtonWidth()) then
		if (self.maximized) then
			return
		end

		self.dragging = true
		self.dragOX, self.dragOY = mx, my
		self:MouseCapture(true)
	end
end

function PANEL:OnMouseReleased(code)
	if (code == MOUSE_LEFT) then
		self.dragging = false
		self:MouseCapture(false)

		local parent = self:GetParent()

		if (IsValid(parent) and parent.RememberWindowGeom) then
			parent:RememberWindowGeom(self)
		end
	end
end

function PANEL:Think()
	-- Child panels (editors, lists, CRT) eat OnMousePressed — raise on any click
	-- while this window (or a child) is the topmost hovered surface.
	if (self:IsVisible() and !self.minimized) then
		if (input.IsMouseDown(MOUSE_LEFT)) then
			if (!self._raisedThisClick and self:IsHovered()) then
				self._raisedThisClick = true
				self:FocusWindow()
			end
		else
			self._raisedThisClick = false
		end
	else
		self._raisedThisClick = false
	end

	local parent = self:GetParent()

	if (!IsValid(parent) or self.maximized) then
		return
	end

	if (self.dragging) then
		local cx, cy = parent:CursorPos()
		local nx = cx - self.dragOX
		local ny = cy - self.dragOY
		local maxX = math.max(0, parent:GetWide() - self:GetWide())
		local maxY = math.max(0, parent:GetTall() - self:GetTall())
		self:SetPos(math.Clamp(nx, 0, maxX), math.Clamp(ny, 0, maxY))
	elseif (self.resizing) then
		local mx, my = gui.MouseX(), gui.MouseY()
		local nw = math.max(self.minW or 240, self._startW + (mx - self._resizeMX))
		local nh = math.max(self.minH or 180, self._startH + (my - self._resizeMY))
		local maxW = math.max(self.minW or 240, parent:GetWide() - self.x)
		local maxH = math.max(self.minH or 180, parent:GetTall() - self.y)
		self:SetSize(math.min(nw, maxW), math.min(nh, maxH))
	end
end

function PANEL:Paint(w, h)
	local C = ix.cs.theme.col

	surface.SetDrawColor(C.border)
	surface.DrawRect(0, 0, w, h)

	surface.SetDrawColor(C.face)
	surface.DrawRect(1, 1, w - 2, h - 2)
	ix.cs.theme.DrawBevel(1, 1, w - 2, h - 2, false)

	surface.SetDrawColor(C.title)
	surface.DrawRect(3, 3, w - 6, TITLE_H)

	draw.SimpleText(string.upper(self.titleText or ""), "ixCSTitle", w * 0.5, 3 + TITLE_H * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function PANEL:PerformLayout(w, h)
	local y = 5
	-- Windows order on the right: minimize, maximize, close.
	local x = w - 6 - BTN

	if (IsValid(self.closeBtn)) then
		self.closeBtn:SetPos(x, y)
		x = x - (BTN + BTN_GAP)
	end

	if (IsValid(self.maxBtn)) then
		self.maxBtn:SetPos(x, y)
		x = x - (BTN + BTN_GAP)
	end

	if (IsValid(self.minBtn)) then
		self.minBtn:SetPos(x, y)
	end

	if (IsValid(self.resizeGrip)) then
		self.resizeGrip:SetPos(w - GRIP - 2, h - GRIP - 2)
		self.resizeGrip:SetVisible(!self.maximized)
	end
end

vgui.Register("ixCSWindow", PANEL, "EditablePanel")
