--[[
	Drei-Sterne-OS desktop shell.
	XP interaction (draggable shortcuts, Start, taskbar) + Signalis chrome.
]]

local PANEL = {}

local TASKBAR_H = 42
local ICON_GAP_Y = 120
local COOKIE_W = "ix_cs_desktop_w"
local COOKIE_H = "ix_cs_desktop_h"
local COOKIE_X = "ix_cs_desktop_x"
local COOKIE_Y = "ix_cs_desktop_y"
local MIN_W, MIN_H = 640, 420
local DESK_GRIP = 18

local function GlyphFor(programId)
	if (programId == "network") then return "▣" end
	if (programId == "explorer") then return "▣" end
	if (programId == "notepad") then return "≡" end
	if (programId == "installer") then return "＋" end
	if (programId == "cmd") then return ">" end
	if (programId == "domain_controller") then return "◈" end
	if (programId == "control") then return "⚙" end
	if (programId == "telescope") then return "◈" end
	return "■"
end

local function LoadSavedGeom()
	local w = cookie.GetNumber(COOKIE_W, 0)
	local h = cookie.GetNumber(COOKIE_H, 0)

	if (w < MIN_W or h < MIN_H) then
		w = math.min(ScrW() * 0.78, 1180)
		h = math.min(ScrH() * 0.82, 760)
	end

	-- Allow true fullscreen; old cookies used ScrW/H-20 which left a dead strip.
	w = math.Clamp(w, MIN_W, ScrW())
	h = math.Clamp(h, MIN_H, ScrH())

	if (w >= ScrW() - 8) then
		w = ScrW()
	end

	if (h >= ScrH() - 8) then
		h = ScrH()
	end

	local x = cookie.GetNumber(COOKIE_X, -1)
	local y = cookie.GetNumber(COOKIE_Y, -1)

	if (x < 0 or y < 0) then
		x = math.floor((ScrW() - w) * 0.5)
		y = math.floor((ScrH() - h) * 0.5)
	end

	if (w >= ScrW()) then
		x = 0
	end

	if (h >= ScrH()) then
		y = 0
	end

	x = math.Clamp(x, 0, math.max(0, ScrW() - w))
	y = math.Clamp(y, 0, math.max(0, ScrH() - h))

	return w, h, x, y
end

function PANEL:PersistGeom()
	cookie.Set(COOKIE_W, tostring(math.floor(self:GetWide())))
	cookie.Set(COOKIE_H, tostring(math.floor(self:GetTall())))
	cookie.Set(COOKIE_X, tostring(math.floor(self.x)))
	cookie.Set(COOKIE_Y, tostring(math.floor(self.y)))
end

function PANEL:Init()
	ix.cs.theme.EnsureFonts()

	local w, h, x, y = LoadSavedGeom()
	self:SetSize(w, h)
	self:SetPos(x, y)
	self:SetTitle("")
	self:ShowCloseButton(false)
	self:SetDraggable(true)
	-- Chrome fills the frame, so stock DFrame sizing is unreachable — custom grip below.
	self:SetSizable(false)
	self:SetMinWidth(MIN_W)
	self:SetMinHeight(MIN_H)
	self:DockPadding(0, 0, 0, 0)

	self.session = nil
	self.entity = nil
	self.startMenu = nil
	self.iconPanels = {}
	self.windowPanels = {}
	self.windowGeom = {} -- [windowId] and ["p:" .. programId] live geometry cache
	self.taskButtons = {}
	self.windowUiState = {} -- [windowId] = {minimized, maximized, restore}
	self.layoutDirty = false
	self._saveAt = 0
	self._sizeSaveAt = 0
	self._winLayoutDirty = {} -- [windowId] = true → flush after debounce
	self._winLayoutSaveAt = 0
	self._deskResizing = false
	self._deskDragging = false
	self.fsListeners = {}

	-- Outer frame (physical monitor bezel around the OS).
	self.chrome = self:Add("DPanel")
	self.chrome:Dock(FILL)
	self.chrome:SetMouseInputEnabled(true)
	self.chrome.OnMousePressed = function(_, code)
		if (code != MOUSE_LEFT or self._deskResizing) then
			return
		end

		local mx, my = self.chrome:CursorPos()

		-- Title band only (leave power button alone).
		if (my > 28 or mx >= self.chrome:GetWide() - 32) then
			return
		end

		self._deskDragging = true
		self._deskDragOX = gui.MouseX() - self.x
		self._deskDragOY = gui.MouseY() - self.y
		self.chrome:MouseCapture(true)
	end
	self.chrome.OnMouseReleased = function(_, code)
		if (code != MOUSE_LEFT) then
			return
		end

		if (self._deskDragging) then
			self._deskDragging = false
			self.chrome:MouseCapture(false)
			self:PersistGeom()
		end
	end
	self.chrome.Paint = function(_, cw, ch)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.border)
		surface.DrawRect(0, 0, cw, ch)
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(2, 2, cw - 4, ch - 4)
		ix.cs.theme.DrawBevel(2, 2, cw - 4, ch - 4, false)

		surface.SetDrawColor(C.title)
		surface.DrawRect(4, 4, cw - 8, 24)

		local host = (self.session and self.session.hostname) or "DREI-STERNE-OS"
		draw.SimpleText(string.upper(host), "ixCSTitle", 12, 16, C.titleText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	self.desktop = self.chrome:Add("DPanel")
	self.desktop:Dock(FILL)
	-- Bottom margin 0: taskbar is Dock(BOTTOM) and already reserves its strip.
	-- (Old TASKBAR_H+4 inset stacked with the dock and left a dead grey band.)
	self.desktop:DockMargin(4, 30, 4, 0)
	self.desktop:SetMouseInputEnabled(true)
	self.desktop.Paint = function(_, dw, dh)
		local wallId = self.session and self.session.wallpaper or (ix.cs.DEFAULT_WALLPAPER or "default")
		ix.cs.theme.PaintDesktopBackdrop(dw, dh, wallId)
	end
	self.desktop.OnMousePressed = function(_, code)
		if (code == MOUSE_LEFT) then
			self:ClearIconSelection()
			self:CloseStartMenu()
		end
	end
	-- Windows parent here (not a FILL overlay) so empty desktop clicks reach shortcuts.
	self.desktop.RememberWindowGeom = function(_, frame)
		self:RememberWindowGeom(frame)
	end
	self.desktop.OnWindowMinimized = function(_, frame)
		self:RebuildTaskbar()
	end

	self.iconLayer = self.desktop:Add("DPanel")
	self.iconLayer:Dock(FILL)
	self.iconLayer:SetPaintBackground(false)
	self.iconLayer:SetMouseInputEnabled(true)
	self.iconLayer:SetZPos(1)
	self.iconLayer.Paint = nil
	self.iconLayer.OnMousePressed = function(_, code)
		if (code == MOUSE_LEFT) then
			self:ClearIconSelection()
			self:CloseStartMenu()
		end
	end
	self.iconLayer.ClearIconSelection = function(_, keep)
		self:ClearIconSelection(keep)
	end
	self.iconLayer.OnIconDropped = function(_, icon)
		self:OnIconDropped(icon)
	end
	self.iconLayer.OnIconActivated = function(_, icon)
		self:OnIconActivated(icon)
	end
	self.iconLayer.OpenIconMenu = function(_, icon)
		self:OpenIconMenu(icon)
	end

	-- Logical host for open app windows (siblings of iconLayer on desktop).
	self.windowLayer = self.desktop

	self.taskbar = self.chrome:Add("DPanel")
	self.taskbar:Dock(BOTTOM)
	self.taskbar:SetTall(TASKBAR_H)
	-- Match side inset; no extra bottom pad (desktop sits flush above taskbar).
	self.taskbar:DockMargin(4, 0, 4, 0)
	-- Above the login gate so floppy insert/eject works before sign-in.
	self.taskbar:SetZPos(80)
	self.taskbar.Paint = function(_, tw, th)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.taskbar)
		surface.DrawRect(0, 0, tw, th)
		surface.SetDrawColor(C.taskbarEdge)
		surface.DrawRect(0, 0, tw, 1)
	end

	self.startBtn = self.taskbar:Add("DButton")
	self.startBtn:SetText("")
	self.startBtn:SetSize(110, TASKBAR_H - 10)
	self.startBtn:SetPos(4, 6)
	self.startBtn.Paint = function(btn, bw, bh)
		local C = ix.cs.theme.col
		local col = btn:IsHovered() and C.startHover or C.startFace
		surface.SetDrawColor(col)
		surface.DrawRect(0, 0, bw, bh)
		ix.cs.theme.DrawBevel(0, 0, bw, bh, false)

		local iconMat = ix.cs.theme.GetIconMaterial("signalis_os/icons/start.png")
		local textX = bw * 0.5

		if (iconMat) then
			ix.cs.theme.DrawIconMaterial(iconMat, 8, (bh - 18) * 0.5, 18, 18)
			textX = 32 + (bw - 32) * 0.5
			draw.SimpleText("START", "ixCSStart", textX, bh * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		else
			draw.SimpleText("★ START", "ixCSStart", textX, bh * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	self.startBtn.DoClick = function()
		self:ToggleStartMenu()
	end

	self.taskStrip = self.taskbar:Add("DPanel")
	self.taskStrip:SetPaintBackground(false)
	self.taskStrip:SetMouseInputEnabled(true)

	-- System tray (floppy / network / clock inhabit the tray well).
	self.tray = self.taskbar:Add("DPanel")
	self.tray:SetWide(188)
	self.tray:SetPaintBackground(false)
	self.tray.Paint = function(_, tw, th)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(0, 0, tw, th)
		ix.cs.theme.DrawBevel(0, 0, tw, th, true)

		-- Heimat Standard Time (in-game Signalis clock), not real-world os.date.
		local clock = (ix.date and ix.date.GetHeimatTimeString and ix.date.GetHeimatTimeString()) or "??:?? HST"
		draw.SimpleText(clock, "ixCSClock", tw - 8, th * 0.5, C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	self.trayDisk = self.tray:Add("DButton")
	self.trayDisk:SetText("")
	self.trayDisk:SetSize(28, 28)
	self.trayDisk:SetPos(4, 4)
	self.trayDisk:SetTooltip("Floppy drive")
	self.trayDisk.Paint = function(btn, bw, bh)
		local C = ix.cs.theme.col
		local drives = self.session and self.session.drives
		local loaded = false

		if (drives and drives.slots) then
			for _, slot in pairs(drives.slots) do
				if (istable(slot) and slot.empty == false) then
					loaded = true
					break
				end
			end
		end

		surface.SetDrawColor(btn:IsHovered() and C.startHover or C.taskbar)
		surface.DrawRect(0, 0, bw, bh)
		ix.cs.theme.DrawBevel(0, 0, bw, bh, false)

		local iconMat = ix.cs.theme.GetIconMaterial("signalis_os/icons/floppy.png")

		if (!ix.cs.theme.DrawIconMaterial(iconMat, 4, 4, bw - 8, bh - 8, loaded and color_white or C.muted)) then
			draw.SimpleText(loaded and "▣" or "□", "ixCSMenu", bw * 0.5, bh * 0.5, loaded and C.gold or C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	self.trayDisk.DoClick = function()
		self:OpenDisketteTrayMenu()
	end

	self.trayNet = self.tray:Add("DButton")
	self.trayNet:SetText("")
	self.trayNet:SetSize(28, 28)
	self.trayNet:SetPos(34, 4)
	self.trayNet.Paint = function(btn, bw, bh)
		local C = ix.cs.theme.col
		local link = self.session and self.session.net and self.session.net.link
		local online = link and link != "disconnected"
		surface.SetDrawColor(btn:IsHovered() and C.startHover or C.taskbar)
		surface.DrawRect(0, 0, bw, bh)
		ix.cs.theme.DrawBevel(0, 0, bw, bh, false)

		local iconMat = ix.cs.theme.GetIconMaterial("signalis_os/icons/network.png")

		if (!ix.cs.theme.DrawIconMaterial(iconMat, 4, 4, bw - 8, bh - 8, online and color_white or C.muted)) then
			draw.SimpleText(online and "⌁" or "×", "ixCSMenu", bw * 0.5, bh * 0.5, online and C.gold or C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	self.trayNet.DoClick = function()
		if (self.session and self.session.loggedIn and ix.cs.actions) then
			ix.cs.actions.Launch("network")
		end
	end

	self.trayVol = self.tray:Add("DButton")
	self.trayVol:SetText("")
	self.trayVol:SetSize(28, 28)
	self.trayVol:SetPos(64, 4)
	self.trayVol:SetTooltip("Speaker volume")
	self.trayVol.Paint = function(btn, bw, bh)
		local C = ix.cs.theme.col
		local audio = self.session and self.session.audio
		local muted = audio and audio.muted
		local vol = audio and tonumber(audio.volume) or 0.7
		surface.SetDrawColor(btn:IsHovered() and C.startHover or C.taskbar)
		surface.DrawRect(0, 0, bw, bh)
		ix.cs.theme.DrawBevel(0, 0, bw, bh, false)

		local iconMat = ix.cs.theme.GetIconMaterial("signalis_os/icons/volume.png")
		local tint = muted and C.muted or ((vol < 0.05) and C.muted or color_white)

		if (!ix.cs.theme.DrawIconMaterial(iconMat, 4, 4, bw - 8, bh - 8, tint)) then
			local glyph = muted and "✕" or (vol < 0.05 and "·" or "♪")
			draw.SimpleText(glyph, "ixCSMenu", bw * 0.5, bh * 0.5, muted and C.muted or C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	self.trayVol.DoClick = function()
		self:OpenVolumePopup()
	end
	self.trayVol.DoRightClick = function()
		local audio = self.session and self.session.audio or {volume = 0.7, muted = false}
		if (ix.cs.actions and ix.cs.actions.SetAudio) then
			ix.cs.actions.SetAudio(audio.volume, !(audio.muted == true))
		end
	end

	-- Auth / setup gate covers desktop until unlocked.
	self.loginGate = self.chrome:Add("ixCSLoginGate")
	self.loginGate:SetDesktop(self)
	self.loginGate:SetVisible(false)
	self.loginGate:SetZPos(50)

	self.powerBtn = self.chrome:Add("DButton")
	self.powerBtn:SetText("")
	self.powerBtn:SetSize(20, 20)
	self.powerBtn:SetZPos(90)
	self.powerBtn.Paint = function(btn, bw, bh)
		local C = ix.cs.theme.col
		surface.SetDrawColor(btn:IsHovered() and Color(160, 40, 40) or C.titleDark)
		surface.DrawRect(0, 0, bw, bh)
		ix.cs.theme.DrawBevel(0, 0, bw, bh, false)
		draw.SimpleText("X", "ixCSSmall", bw * 0.5, bh * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	self.powerBtn.DoClick = function()
		if (ix.cs.shell and ix.cs.shell.Close) then
			ix.cs.shell.Close(true)
		else
			self:Remove()
		end
	end

	-- Explicit size grip above login gate / taskbar so the computer frame is always resizable.
	self.resizeGrip = self.chrome:Add("DPanel")
	self.resizeGrip:SetSize(DESK_GRIP, DESK_GRIP)
	self.resizeGrip:SetZPos(120)
	self.resizeGrip:SetCursor("sizenwse")
	self.resizeGrip:SetMouseInputEnabled(true)
	self.resizeGrip.Paint = function(_, gw, gh)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.bevelDark)

		for i = 0, 2 do
			local o = 4 + i * 3
			surface.DrawRect(gw - o - 2, gh - 5, 2, 2)
			surface.DrawRect(gw - 5, gh - o - 2, 2, 2)
		end
	end
	self.resizeGrip.OnMousePressed = function(_, code)
		if (code != MOUSE_LEFT) then
			return
		end

		self._deskResizing = true
		self._deskResizeMX, self._deskResizeMY = gui.MouseX(), gui.MouseY()
		self._deskStartW, self._deskStartH = self:GetWide(), self:GetTall()
		self.resizeGrip:MouseCapture(true)
	end
	self.resizeGrip.OnMouseReleased = function(_, code)
		if (code != MOUSE_LEFT) then
			return
		end

		self._deskResizing = false
		self.resizeGrip:MouseCapture(false)
		self:PersistGeom()
		self._sizeSaveAt = 0
	end
end

function PANEL:PerformLayout(w, h)
	if (IsValid(self.powerBtn)) then
		self.powerBtn:SetPos(w - 28, 6)
	end

	if (IsValid(self.resizeGrip)) then
		self.resizeGrip:SetPos(w - DESK_GRIP - 2, h - DESK_GRIP - 2)
	end

	if (IsValid(self.loginGate)) then
		-- Flush to the taskbar top (no bare wallpaper strip between gate and tray).
		local gateH = math.max(120, h - 30 - TASKBAR_H)
		self.loginGate:SetPos(4, 30)
		self.loginGate:SetSize(w - 8, gateH)
	end

	self:RaiseChromeControls()

	if (IsValid(self.taskStrip) and IsValid(self.startBtn) and IsValid(self.tray)) then
		local trayW = self.tray:GetWide()
		self.tray:SetPos(self.taskbar:GetWide() - trayW - 4, 4)
		self.tray:SetTall(TASKBAR_H - 8)
		self.taskStrip:SetPos(self.startBtn:GetWide() + 12, 4)
		self.taskStrip:SetSize(math.max(0, self.taskbar:GetWide() - self.startBtn:GetWide() - 20 - trayW), TASKBAR_H - 8)
		self:LayoutTaskButtons()
	end

	-- Debounce cookie write while the user is dragging the size grip.
	if (!self._deskResizing) then
		self._sizeSaveAt = RealTime() + 0.35
	end
end

function PANEL:Think()
	if (self.layoutDirty and RealTime() >= self._saveAt) then
		self.layoutDirty = false
		self:FlushIconLayout()
	end

	if (self._winLayoutSaveAt > 0 and RealTime() >= self._winLayoutSaveAt) then
		self._winLayoutSaveAt = 0
		self:FlushWindowLayouts()
	end

	if (self._deskDragging) then
		local nx = math.Clamp(gui.MouseX() - self._deskDragOX, 0, math.max(0, ScrW() - self:GetWide()))
		local ny = math.Clamp(gui.MouseY() - self._deskDragOY, 0, math.max(0, ScrH() - self:GetTall()))
		self:SetPos(nx, ny)
		self._sizeSaveAt = RealTime() + 0.35
	elseif (self._deskResizing) then
		local mx, my = gui.MouseX(), gui.MouseY()
		local maxW = math.max(MIN_W, ScrW() - math.max(0, self.x))
		local maxH = math.max(MIN_H, ScrH() - math.max(0, self.y))
		local nw = math.Clamp(self._deskStartW + (mx - self._deskResizeMX), MIN_W, maxW)
		local nh = math.Clamp(self._deskStartH + (my - self._deskResizeMY), MIN_H, maxH)

		-- Snap to edges so "fill the screen" actually fills (no leftover strip).
		if (self.x <= 2 and nw >= ScrW() - 8) then
			nw = ScrW()
			self:SetPos(0, self.y)
		end

		if (self.y <= 2 and nh >= ScrH() - 8) then
			nh = ScrH()
			self:SetPos(self.x, 0)
		end

		self:SetSize(nw, nh)
		self._sizeSaveAt = RealTime() + 0.35
	elseif (self._sizeSaveAt > 0 and RealTime() >= self._sizeSaveAt) then
		self._sizeSaveAt = 0
		self:PersistGeom()
	end
end

function PANEL:CloseVolumePopup()
	if (IsValid(self._volPopup)) then
		self._volPopup:Remove()
	end

	self._volPopup = nil
end

--- Tray speaker control — persists on the machine (affects PRISM sound_play).
function PANEL:OpenVolumePopup()
	self:CloseVolumePopup()

	if (!self.session) then
		return
	end

	local audio = self.session.audio or {volume = 0.7, muted = false}
	local popup = vgui.Create("DPanel")
	popup:SetSize(168, 72)
	popup:SetZPos(300)
	popup:MakePopup()
	popup:SetKeyboardInputEnabled(false)

	local bx, by = self.trayVol:LocalToScreen(0, 0)
	popup:SetPos(math.max(4, bx - 70), math.max(4, by - 78))

	popup.Paint = function(_, pw, ph)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.taskbar or Color(40, 48, 40))
		surface.DrawRect(0, 0, pw, ph)
		ix.cs.theme.DrawBevel(0, 0, pw, ph, true)
		draw.SimpleText("SPEAKERS", "ixCSSmall", 8, 6, C.text or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	local slider = popup:Add("DNumSlider")
	slider:SetPos(8, 22)
	slider:SetSize(152, 28)
	slider:SetText("")
	slider:SetMin(0)
	slider:SetMax(100)
	slider:SetDecimals(0)
	slider:SetValue((tonumber(audio.volume) or 0.7) * 100)
	slider.Label:SetVisible(false)
	slider.TextArea:SetVisible(false)

	local mute = popup:Add("DButton")
	mute:SetPos(8, 48)
	mute:SetSize(72, 18)
	mute:SetText(audio.muted and "Unmute" or "Mute")
	mute.DoClick = function()
		local nextMuted = !(self.session.audio and self.session.audio.muted)
		local vol = (slider:GetValue() or 70) / 100

		if (ix.cs.actions and ix.cs.actions.SetAudio) then
			ix.cs.actions.SetAudio(vol, nextMuted)
		end

		mute:SetText(nextMuted and "Unmute" or "Mute")
	end

	local applyTimer
	slider.OnValueChanged = function(_, val)
		if (applyTimer) then
			timer.Remove(applyTimer)
		end

		applyTimer = "ixCSVol" .. tostring(self)
		timer.Create(applyTimer, 0.2, 1, function()
			if (!IsValid(self) or !ix.cs.actions) then
				return
			end

			local muted = self.session and self.session.audio and self.session.audio.muted == true
			ix.cs.actions.SetAudio((tonumber(val) or 70) / 100, muted)
		end)
	end

	popup.Think = function()
		if (!IsValid(self) or !IsValid(self.trayVol)) then
			popup:Remove()
			return
		end

		-- DNumSlider children steal hover; use screen bounds so dragging the knob
		-- does not count as an outside click and close the tray.
		if (!input.IsMouseDown(MOUSE_LEFT)) then
			return
		end

		local mx, my = gui.MousePos()
		local px, py = popup:LocalToScreen(0, 0)
		local pw, ph = popup:GetSize()
		local insidePopup = mx >= px and mx <= px + pw and my >= py and my <= py + ph
		local tx, ty = self.trayVol:LocalToScreen(0, 0)
		local tw, th = self.trayVol:GetSize()
		local insideTray = mx >= tx and mx <= tx + tw and my >= ty and my <= ty + th

		if (!insidePopup and !insideTray) then
			popup:Remove()
		end
	end

	popup.OnRemove = function()
		if (applyTimer) then
			timer.Remove(applyTimer)
		end

		if (self._volPopup == popup) then
			self._volPopup = nil
		end
	end

	self._volPopup = popup
end

function PANEL:SetSession(session, entity)
	local hadIcons = next(self.iconPanels) != nil
	local wasUnlocked = self._authUnlocked == true
	self.session = session
	self.entity = entity

	-- Handheld PDAs have no floppy bay — pack tray icons leftward.
	if (IsValid(self.trayDisk)) then
		local showFloppy = !(session and (session.noFloppy or session.handheld or (session.drives and tonumber(session.drives.count) == 0)))
		self.trayDisk:SetVisible(showFloppy)

		local x = 4

		if (showFloppy) then
			self.trayDisk:SetPos(x, 4)
			x = x + 30
		end

		if (IsValid(self.trayNet)) then
			self.trayNet:SetPos(x, 4)
			x = x + 30
		end

		if (IsValid(self.trayVol)) then
			self.trayVol:SetPos(x, 4)
		end
	end

	self:UpdateAuthGate()

	local unlocked = session and session.loggedIn and !session.mustChangePassword
	self._authUnlocked = unlocked == true

	if (unlocked) then
		if (!hadIcons or !self.layoutDirty) then
			self:RebuildIcons()
		else
			self:EnsureMissingIcons()
		end

		self:RebuildWindows()
		self:RebuildTaskbar()
	else
		self:ClearDesktopChrome()
	end

	if (IsValid(self.startMenu)) then
		self:CloseStartMenu()
	end

	-- Keep loadscreen above the login gate if a logoff cover is already playing.
	if (IsValid(self._loadScreen)) then
		self._loadScreen:MoveToFront()
	end

	-- Login / remember-me unlock: instant loadscreen, hold 0.5s, fade out to desktop.
	-- Log Off plays its own 1s safetoclose cover before the sync clears the session.
	if (unlocked and !wasUnlocked) then
		self:PlayLogonSound()
		self:PlayLoadScreen(0.5, nil, "login", true)
	end
end

--- Play a UI jingle through the machine speakers if volume is up.
function PANEL:PlayUiSound(path)
	local audio = self.session and self.session.audio

	if (audio and audio.muted) then
		return
	end

	local vol = math.Clamp(audio and tonumber(audio.volume) or 0.7, 0, 1)

	if (vol <= 0.001 or !isstring(path) or path == "") then
		return
	end

	local level = (ix.cs.audio and ix.cs.audio.WORLD_LEVEL) or 65
	local ent = IsValid(self.entity) and self.entity or LocalPlayer()

	if (IsValid(ent)) then
		ent:EmitSound(path, level, 100, vol)
	else
		surface.PlaySound(path)
	end
end

--- Play logon jingle through the machine speakers if volume is up.
function PANEL:PlayLogonSound()
	self:PlayUiSound((ix.cs.audio and ix.cs.audio.LOGON_PATH) or "havens/effects/3SOS_LogOn.wav")
end

function PANEL:PlayLogoffSound()
	self:PlayUiSound((ix.cs.audio and ix.cs.audio.LOGOFF_PATH) or "havens/ui/3SOS_Logoff.wav")
end

function PANEL:PlayErrorSound()
	self:PlayUiSound((ix.cs.audio and ix.cs.audio.ERROR_PATH) or "havens/effects/3SOS_Error.wav")
end

--- Explicit logoff (Start menu / cmd). Window close with remember-me skips this.
function PANEL:RequestLogout()
	if (self._logoutBusy) then
		return
	end

	self._logoutBusy = true
	self:CloseStartMenu()
	self:PlayLogoffSound()

	-- Log Off uses safetoclose (not the login loadscreen / not a wallpaper).
	self:PlayLoadScreen(1, function()
		self._logoutBusy = nil
	end, "safe")

	-- Fire logout once the cover is opaque so the gate swap is hidden.
	timer.Simple(0.28, function()
		if (!IsValid(self) or !ix.cs.actions) then
			return
		end

		ix.cs.actions.Logout()
	end)
end

--- Full-chrome cover: hold → fade out (optional fade-in). Closing the window skips this.
-- @tparam number holdSeconds full-opacity hold time
-- @tparam[opt] function onDone called after fade-out completes
-- @tparam[opt] string kind "login" (dsloadscreen) or "safe" (safetoclose)
-- @tparam[opt] boolean instantIn skip fade-in (boot sequence)
function PANEL:PlayLoadScreen(holdSeconds, onDone, kind, instantIn)
	holdSeconds = tonumber(holdSeconds) or 0.5

	if (IsValid(self._loadScreen)) then
		self._loadScreen:Remove()
	end

	local mat

	if (kind == "safe") then
		mat = ix.cs.theme.GetSafeToClose and ix.cs.theme.GetSafeToClose() or nil
	else
		mat = ix.cs.theme.GetLoadScreen and ix.cs.theme.GetLoadScreen() or nil
	end

	local overlay = self.chrome:Add("DPanel")
	overlay:SetZPos(5000)
	overlay:SetMouseInputEnabled(true)
	overlay:SetKeyboardInputEnabled(false)
	overlay:MoveToFront()
	overlay._hold = holdSeconds
	overlay._holdUntil = 0
	overlay._fadeSec = 0.28
	overlay._t0 = RealTime()
	overlay._onDone = onDone

	if (instantIn) then
		overlay:SetAlpha(255)
		overlay._phase = "hold"
		overlay._holdUntil = RealTime() + holdSeconds
	else
		overlay:SetAlpha(0)
		overlay._phase = "in"
	end

	overlay.PerformLayout = function(pnl)
		pnl:SetPos(0, 0)
		pnl:SetSize(self.chrome:GetWide(), self.chrome:GetTall())
	end

	overlay:InvalidateLayout(true)

	overlay.Paint = function(pnl, w, h)
		if (mat) then
			surface.SetMaterial(mat)
			surface.SetDrawColor(255, 255, 255, 255)
			surface.DrawTexturedRect(0, 0, w, h)
		else
			surface.SetDrawColor(12, 14, 16, 255)
			surface.DrawRect(0, 0, w, h)
		end
	end

	overlay.Think = function(pnl)
		if (!IsValid(self) or !IsValid(self.chrome)) then
			pnl:Remove()
			return
		end

		pnl:SetSize(self.chrome:GetWide(), self.chrome:GetTall())

		local now = RealTime()
		local fade = pnl._fadeSec

		if (pnl._phase == "in") then
			local a = math.Clamp((now - pnl._t0) / fade, 0, 1)
			pnl:SetAlpha(a * 255)

			if (a >= 1) then
				pnl._phase = "hold"
				pnl._holdUntil = now + pnl._hold
			end
		elseif (pnl._phase == "hold") then
			pnl:SetAlpha(255)

			if (now >= pnl._holdUntil) then
				pnl._phase = "out"
				pnl._t0 = now
			end
		elseif (pnl._phase == "out") then
			local a = 1 - math.Clamp((now - pnl._t0) / fade, 0, 1)
			pnl:SetAlpha(a * 255)

			if (a <= 0) then
				local cb = pnl._onDone
				pnl:Remove()

				if (isfunction(cb)) then
					cb()
				end
			end
		end
	end

	self._loadScreen = overlay
end

function PANEL:ClearDesktopChrome()
	for _, pnl in pairs(self.iconPanels) do
		if (IsValid(pnl)) then
			pnl:Remove()
		end
	end

	self.iconPanels = {}

	for _, frame in pairs(self.windowPanels) do
		if (IsValid(frame)) then
			frame:Remove()
		end
	end

	self.windowPanels = {}
	self:RebuildTaskbar()
end

function PANEL:UpdateAuthGate()
	if (!IsValid(self.loginGate)) then
		return
	end

	local session = self.session

	if (!session) then
		self.loginGate:SetVisible(false)
		return
	end

	if (session.loggedIn and session.mustChangePassword) then
		self.loginGate:SetVisible(true)
		self.loginGate:SetMessage("")
		self.loginGate:SetMode("changepass")
		self.loginGate:MoveToFront()
		self:RaiseChromeControls()
		return
	end

	if (session.loggedIn) then
		self.loginGate:SetVisible(false)
		return
	end

	self.loginGate:SetVisible(true)
	self.loginGate:SetMessage("")
	self.loginGate:SetMode(session.needsSetup and "setup" or "login")
	self.loginGate:MoveToFront()
	self:RaiseChromeControls()
end

--- Keep power / tray / grip clickable above the login gate.
function PANEL:RaiseChromeControls()
	if (IsValid(self.taskbar)) then
		self.taskbar:MoveToFront()
	end

	if (IsValid(self.powerBtn)) then
		self.powerBtn:MoveToFront()
	end

	if (IsValid(self.resizeGrip)) then
		self.resizeGrip:MoveToFront()
	end

	if (IsValid(self._loadScreen)) then
		self._loadScreen:MoveToFront()
	end
end

function PANEL:IsUnlocked()
	return self.session and self.session.loggedIn != nil and !self.session.mustChangePassword
end

function PANEL:OpenDisketteTrayMenu()
	-- Floppy tray works at the login gate (session open, not necessarily signed in).
	if (!self.session or !ix.cs.actions) then
		return
	end

	if (self.session.noFloppy or self.session.handheld) then
		return
	end

	local menu = DermaMenu()
	local drives = (self.session and self.session.drives) or {count = 1, slots = {}}
	local count = tonumber(drives.count) or 1

	if (count < 1) then
		return
	end

	for i = 1, count do
		local slot = (drives.slots and drives.slots[i]) or {empty = true, letter = "A"}
		local letter = slot.letter or "A"

		if (slot.empty == false) then
			menu:AddOption(string.format("Eject %s: %s", letter, tostring(slot.label or "Diskette")), function()
				ix.cs.actions.EjectDiskette(i)
			end)
		else
			local sub = menu:AddSubMenu(string.format("Insert into %s:", letter))
			local any = false
			local char = LocalPlayer():GetCharacter()
			local inv = char and char:GetInventory()

			if (inv) then
				for _, item in pairs(inv:GetItems() or {}) do
					if (!item.isCSDiskette) then
						continue
					end

					any = true
					local name = (item.GetName and item:GetName()) or item.uniqueID or "Diskette"
					sub:AddOption(name, function()
						ix.cs.actions.InsertDiskette(item:GetID(), i)
					end)
				end
			end

			if (!any) then
				sub:AddOption("(no diskettes in inventory)", function() end):SetEnabled(false)
			end
		end
	end

	menu:Open()
end

function PANEL:RegisterFsListener(path, fn)
	self.fsListeners[path] = self.fsListeners[path] or {}
	self.fsListeners[path][#self.fsListeners[path] + 1] = fn
end

function PANEL:RegisterCmdListener(kind, fn)
	self.cmdListeners = self.cmdListeners or {}
	self.cmdListeners[kind] = self.cmdListeners[kind] or {}
	self.cmdListeners[kind][#self.cmdListeners[kind] + 1] = fn
end

function PANEL:DispatchCmdReply(kind, payload)
	if (kind == "login_error") then
		local msg = tostring((istable(payload) and payload.error) or "Incorrect username or password.")

		if (IsValid(self.loginGate)) then
			self.loginGate:SetMessage(msg)
			self.loginGate:Rebuild()
		end

		self:PlayErrorSound()
		return
	end

	local list = self.cmdListeners and self.cmdListeners[kind]

	if (!list) then
		list = self.cmdListeners and self.cmdListeners["*"]
	end

	if (!list) then
		return
	end

	for _, fn in ipairs(list) do
		fn(kind, payload)
	end

	if (self.cmdListeners) then
		self.cmdListeners[kind] = nil
	end
end

function PANEL:RegisterPrismListener(fn)
	self.prismListeners = self.prismListeners or {}
	self.prismListeners[#self.prismListeners + 1] = fn
end

function PANEL:DispatchPrismResult(result)
	if (istable(result) and result.error) then
		self:PlayErrorSound()
	end

	for _, fn in ipairs(self.prismListeners or {}) do
		fn(result)
	end
end

function PANEL:DispatchAppResult(kind, payload)
	local fn = self.appListeners and self.appListeners[kind]

	if (isfunction(fn)) then
		fn(payload)
	end
end

function PANEL:DispatchImageStream(phase, path, meta)
	local paint = self._paintState

	if (!paint) then
		return
	end

	if (phase == "begin" and paint.beginStream) then
		paint.beginStream(meta or {})
	elseif (phase == "band" and paint.band) then
		paint.band(meta or {})
	elseif (phase == "end") then
		-- fully revealed via band updates
	end
end

function PANEL:DispatchFsList(path, entries)
	local list = self.fsListeners[path]

	if (!list) then
		-- Also notify listeners that asked for any path via wildcard key.
		list = self.fsListeners["*"]
	end

	if (!list) then
		return
	end

	for _, fn in ipairs(list) do
		fn(path, entries)
	end

	-- One-shot path listeners.
	if (self.fsListeners[path]) then
		self.fsListeners[path] = nil
	end
end

function PANEL:ClearIconSelection(keep)
	for _, pnl in pairs(self.iconPanels) do
		if (IsValid(pnl)) then
			pnl.selected = (pnl == keep)
		end
	end
end

function PANEL:DefaultIconLayout()
	return {
		{
			id = "sys:computer",
			x = 16,
			y = 16,
			programId = "explorer",
			label = "Computer",
			glyph = "▣"
		}
	}
end

function PANEL:ResolveIconDefs()
	local session = self.session
	local layout = (session and session.desktopIcons) or {}

	if (#layout == 0) then
		layout = self:DefaultIconLayout()
	end

	local byId = {}

	for _, entry in ipairs(layout) do
		byId[entry.id] = entry
	end

	local installed = session and session.installed or {}
	local nextY = 16 + ICON_GAP_Y

	for _, entry in ipairs(installed) do
		if (entry.system) then
			continue
		end

		local id = "app:" .. entry.id

		if (!byId[id]) then
			layout[#layout + 1] = {
				id = id,
				x = 16,
				y = nextY,
				programId = entry.id,
				label = entry.name or entry.id,
				glyph = GlyphFor(entry.id)
			}
			nextY = nextY + ICON_GAP_Y
		end
	end

	return layout
end

function PANEL:SpawnIcon(def)
	local icon = self.iconLayer:Add("ixCSDesktopIcon")
	icon:SetIconID(def.id)
	icon:SetLabel(def.label or def.programId or def.id)
	icon:SetProgramID(def.programId or "")
	icon:SetGlyph(def.glyph or GlyphFor(def.programId))

	local mat

	if (def.id == "sys:computer") then
		mat = ix.cs.theme.GetIconMaterial("signalis_os/icons/computer.png")
	else
		mat = ix.cs.theme.GetProgramIcon(def.programId)
	end

	icon:SetIconMaterial(mat)
	icon:SetPos(tonumber(def.x) or 16, tonumber(def.y) or 16)
	self.iconPanels[def.id] = icon
	return icon
end

function PANEL:RebuildIcons()
	if (!IsValid(self.iconLayer)) then
		return
	end

	for _, pnl in pairs(self.iconPanels) do
		if (IsValid(pnl)) then
			pnl:Remove()
		end
	end

	self.iconPanels = {}

	for _, def in ipairs(self:ResolveIconDefs()) do
		self:SpawnIcon(def)
	end
end

function PANEL:EnsureMissingIcons()
	if (!IsValid(self.iconLayer)) then
		return
	end

	local valid = {}

	for _, def in ipairs(self:ResolveIconDefs()) do
		valid[def.id] = def
	end

	for id, pnl in pairs(self.iconPanels) do
		if (!valid[id]) then
			if (IsValid(pnl)) then
				pnl:Remove()
			end

			self.iconPanels[id] = nil
		end
	end

	for id, def in pairs(valid) do
		if (!IsValid(self.iconPanels[id])) then
			self:SpawnIcon(def)
		end
	end
end

function PANEL:OnIconDropped()
	self.layoutDirty = true
	self._saveAt = RealTime() + 0.45
end

function PANEL:FlushIconLayout()
	if (!ix.cs.actions or !ix.cs.actions.SaveLayout) then
		return
	end

	local layout = {}

	for id, pnl in pairs(self.iconPanels) do
		if (IsValid(pnl)) then
			local x, y = pnl:GetPos()
			layout[#layout + 1] = {
				id = id,
				x = math.floor(x),
				y = math.floor(y),
				programId = pnl:GetProgramID(),
				label = pnl:GetLabel(),
				glyph = pnl.glyph
			}
		end
	end

	if (self.session) then
		self.session.desktopIcons = layout
	end

	ix.cs.actions.SaveLayout(layout)
end

function PANEL:OnIconActivated(icon)
	if (!self:IsUnlocked()) then
		return
	end

	local programId = icon:GetProgramID()

	if (programId != "" and ix.cs.actions) then
		ix.cs.actions.Launch(programId)
	end
end

function PANEL:FindInstalledEntry(programId)
	for _, entry in ipairs((self.session and self.session.installed) or {}) do
		if (entry.id == programId) then
			return entry
		end
	end
end

function PANEL:OpenPrismServiceMenu(parentMenu, programId)
	local entry = self:FindInstalledEntry(programId)

	if (!entry or !entry.prism or !ix.cs.actions) then
		return
	end

	parentMenu:AddSpacer()

	if (entry.serviceArmed) then
		parentMenu:AddOption("Stop background service", function()
			ix.cs.actions.ServiceDisarm(programId)
		end)
	else
		parentMenu:AddOption("Run in background (30s)", function()
			ix.cs.actions.ServiceArm(programId, 30)
		end)
		parentMenu:AddOption("Run in background (60s)", function()
			ix.cs.actions.ServiceArm(programId, 60)
		end)
	end
end

function PANEL:OpenIconMenu(icon)
	local menu = DermaMenu()
	menu:AddOption("Open", function()
		self:OnIconActivated(icon)
	end)

	local programId = icon:GetProgramID()
	local isApp = string.StartWith(icon:GetIconID() or "", "app:")

	if (isApp and programId != "" and ix.cs.actions) then
		self:OpenPrismServiceMenu(menu, programId)
		menu:AddSpacer()
		menu:AddOption("Uninstall", function()
			ix.cs.actions.Uninstall(programId)
		end)
	end

	menu:Open()
end

function PANEL:RememberWindowGeom(frame)
	if (!IsValid(frame)) then
		return
	end

	local id = frame:GetWindowID()

	if (!id or id == "") then
		return
	end

	local x, y = frame:GetPos()
	local geom = {
		x = math.floor(x),
		y = math.floor(y),
		w = math.floor(frame:GetWide()),
		h = math.floor(frame:GetTall()),
		maximized = frame.maximized == true
	}

	-- If maximized, persist restore size so relaunch isn't fullscreen forever.
	if (geom.maximized and istable(frame.restoreGeom)) then
		geom.x = math.floor(frame.restoreGeom.x or geom.x)
		geom.y = math.floor(frame.restoreGeom.y or geom.y)
		geom.w = math.floor(frame.restoreGeom.w or geom.w)
		geom.h = math.floor(frame.restoreGeom.h or geom.h)
	end

	local programId

	for _, win in ipairs((self.session and self.session.windows) or {}) do
		if (win.id == id) then
			programId = win.programId
			win.x, win.y, win.w, win.h = geom.x, geom.y, geom.w, geom.h
			win.maximized = geom.maximized
			break
		end
	end

	geom.programId = programId
	self.windowGeom[id] = geom

	if (isstring(programId) and programId != "") then
		self.windowGeom["p:" .. programId] = geom
	end

	self._winLayoutDirty = self._winLayoutDirty or {}
	self._winLayoutDirty[id] = true
	self._winLayoutSaveAt = RealTime() + 0.4
end

function PANEL:FlushWindowLayouts()
	if (!ix.cs.actions or !ix.cs.actions.SaveWindowLayout) then
		self._winLayoutDirty = {}
		return
	end

	local dirty = self._winLayoutDirty or {}
	self._winLayoutDirty = {}

	for windowId, _ in pairs(dirty) do
		local geom = self.windowGeom[windowId]

		if (istable(geom)) then
			ix.cs.actions.SaveWindowLayout(windowId, geom)
		end
	end
end

function PANEL:ApplyDomainDirectory(directory)
	self.domainDirectory = directory

	for _, fn in ipairs(self.domainDirectoryListeners or {}) do
		fn(directory)
	end
end

function PANEL:RegisterDomainDirectoryListener(fn)
	self.domainDirectoryListeners = self.domainDirectoryListeners or {}
	self.domainDirectoryListeners[#self.domainDirectoryListeners + 1] = fn

	if (self.domainDirectory) then
		fn(self.domainDirectory)
	end
end

function PANEL:FillProgramBody(content, win)
	content:Clear()

	if (win.programId == "installer") then
		self:BuildInstallerUI(content)
		return
	end

	if (win.programId == "explorer") then
		self:BuildExplorerUI(content, win)
		return
	end

	if (win.programId == "domain_controller") then
		self:BuildDomainControllerUI(content, win)
		return
	end

	if (win.programId == "cmd") then
		self:BuildCmdUI(content, win)
		return
	end

	if (win.programId == "control") then
		self:BuildControlPanelUI(content, win)
		return
	end

	if (win.programId == "telescope") then
		self:BuildTelescopeUI(content, win)
		return
	end

	if (win.programId == "email") then
		ix.cs.ui.BuildEmailUI(self, content)
		return
	end

	if (win.programId == "email_server") then
		ix.cs.ui.BuildEmailServerUI(self, content)
		return
	end

	if (win.programId == "npd_viewer") then
		if (ix.cs.ui and ix.cs.ui.BuildNpdViewerUI) then
			ix.cs.ui.BuildNpdViewerUI(self, content)
		else
			local err = content:Add("DLabel")
			err:Dock(FILL)
			err:DockMargin(8, 8, 8, 8)
			err:SetFont("ixCSBody")
			err:SetTextColor(ix.cs.theme.col.textDark)
			err:SetWrap(true)
			err:SetText("NPD Viewer UI failed to load. Rejoin or check client console for cl_program_apps errors.")
		end
		return
	end

	if (win.programId == "ua_management") then
		if (ix.cs.ui and ix.cs.ui.BuildUaManagementUI) then
			ix.cs.ui.BuildUaManagementUI(self, content)
		end
		return
	end

	if (win.programId == "chess") then
		if (ix.cs.ui and ix.cs.ui.BuildChessUI) then
			ix.cs.ui.BuildChessUI(self, content)
		end
		return
	end

	if (win.programId == "spreadsheet") then
		ix.cs.ui.BuildSpreadsheetUI(self, content)
		return
	end

	if (win.programId == "storage_mgr") then
		ix.cs.ui.BuildStorageUI(self, content)
		return
	end

	if (win.programId == "storage_catalogue") then
		if (ix.cs.ui.BuildStorageCatalogueUI) then
			ix.cs.ui.BuildStorageCatalogueUI(self, content)
		else
			local err = content:Add("DLabel")
			err:Dock(FILL)
			err:DockMargin(8, 8, 8, 8)
			err:SetFont("ixCSBody")
			err:SetTextColor(ix.cs.theme.col.accent)
			err:SetWrap(true)
			err:SetText("Storage Catalogue UI failed to load.")
		end
		return
	end

	if (win.programId == "paint") then
		ix.cs.ui.BuildPaintUI(self, content)
		return
	end

	if (win.programId == "notepad") then
		if (ix.cs.ui and ix.cs.ui.BuildNotepadUI) then
			ix.cs.ui.BuildNotepadUI(self, content)
		else
			local err = content:Add("DLabel")
			err:Dock(FILL)
			err:DockMargin(8, 8, 8, 8)
			err:SetFont("ixCSBody")
			err:SetTextColor(ix.cs.theme.col.accent)
			err:SetWrap(true)
			err:SetText("Notepad UI failed to load.")
		end
		return
	end

	local installedEntry = nil

	for _, entry in ipairs((self.session and self.session.installed) or {}) do
		if (entry.id == win.programId and entry.prism) then
			installedEntry = entry
			break
		end
	end

	if (installedEntry or string.StartWith(tostring(win.programId or ""), "prism_")) then
		self:BuildPrismAppUI(content, win, installedEntry)
		return
	end

	local body = content:Add("DLabel")
	body:Dock(FILL)
	body:DockMargin(8, 8, 8, 8)
	body:SetFont("ixCSBody")
	body:SetTextColor(ix.cs.theme.col.textDark)
	body:SetWrap(true)
	body:SetContentAlignment(7)

	if (win.programId == "network") then
		local netInfo = self.session and self.session.net or {}
		local online = netInfo.link and netInfo.link != "disconnected"
		local lines = {
			"NETWORK CONNECTIONS",
			"",
			"Wireless LAN adapter",
			string.format("  Status     %s", online and "Connected" or "Disconnected"),
			string.format("  SSID       %s", tostring(netInfo.ssid or "—")),
			string.format("  Signal     %s", online and (tostring(math.floor((netInfo.signal or 0) * 100)) .. "%") or "—")
		}
		body:SetText(table.concat(lines, "\n"))
	else
		body:SetText(string.upper(tostring(win.programId or "")))
	end
end

function PANEL:BuildTelescopeUI(content, win)
	local C = ix.cs.theme.col
	local filePath = "/Projects/main.prm"
	local sample = [[;; Telescope Studio - PRISM (Nation dialect)
relay main() {
    emit("PRISM online");
    emit("Host: " + hostname());
    emit("Clock: " + clock());

    bind i = 3;
    cycle (i > 0) {
        emit(i);
        i = i - 1;
    }

    emit("ok");
}
]]

	local tabs = content:Add("DPropertySheet")
	tabs:Dock(FILL)
	tabs:DockMargin(2, 2, 2, 2)

	-- EDITOR
	local editorPage = vgui.Create("DPanel", tabs)
	editorPage:SetPaintBackground(false)

	local toolbar = editorPage:Add("DPanel")
	toolbar:Dock(TOP)
	toolbar:SetTall(34)
	toolbar:DockMargin(4, 4, 4, 2)
	toolbar.Paint = function(_, w, h)
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(0, 0, w, h)
	end

	local pathEntry = toolbar:Add("DTextEntry")
	pathEntry:Dock(FILL)
	pathEntry:DockMargin(4, 4, 4, 4)
	pathEntry:SetFont("ixCSSmall")
	pathEntry:SetText(filePath)

	local function StyleToolBtn(btn, label)
		btn:SetText("")
		btn:SetWide(64)
		btn.Paint = function(s, w, h)
			surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, false)
			draw.SimpleText(label, "ixCSSmall", w * 0.5, h * 0.5, s:IsHovered() and C.titleText or C.textDark, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	local nameEntry = editorPage:Add("DTextEntry")
	nameEntry:Dock(TOP)
	nameEntry:DockMargin(4, 0, 4, 2)
	nameEntry:SetTall(24)
	nameEntry:SetFont("ixCSSmall")
	nameEntry:SetPlaceholderText("EXE display name (for Compile)")
	nameEntry:SetText("My PRISM App")

	local runBtn = toolbar:Add("DButton")
	runBtn:Dock(RIGHT)
	runBtn:DockMargin(2, 4, 4, 4)
	StyleToolBtn(runBtn, "RUN")

	local compileBtn = toolbar:Add("DButton")
	compileBtn:Dock(RIGHT)
	compileBtn:DockMargin(2, 4, 2, 4)
	compileBtn:SetWide(72)
	StyleToolBtn(compileBtn, "COMPILE")

	local saveBtn = toolbar:Add("DButton")
	saveBtn:Dock(RIGHT)
	saveBtn:DockMargin(2, 4, 2, 4)
	StyleToolBtn(saveBtn, "SAVE")

	local loadBtn = toolbar:Add("DButton")
	loadBtn:Dock(RIGHT)
	loadBtn:DockMargin(2, 4, 2, 4)
	StyleToolBtn(loadBtn, "LOAD")

	local editor = editorPage:Add("DTextEntry")
	editor:Dock(FILL)
	editor:DockMargin(4, 2, 4, 4)
	editor:SetMultiline(true)
	editor:SetFont("ixCSSmall")
	editor:SetText(sample)
	ix.cs.ui.BindEditorIndent(editor, "\t")
	ix.cs.ui.BindTabCycle({pathEntry, nameEntry})
	editor:SetUpdateOnType(true)

	-- OUTPUT
	local outPage = vgui.Create("DPanel", tabs)
	outPage:SetPaintBackground(false)

	local outBox = outPage:Add("RichText")
	outBox:Dock(FILL)
	outBox:DockMargin(4, 4, 4, 4)

	local function WriteOut(line)
		if (outBox.InsertColorChange) then
			outBox:InsertColorChange(40, 40, 40, 255)
		end

		if (outBox.AppendText) then
			outBox:AppendText(tostring(line) .. "\n")
		end
	end

	local function ClearOut()
		if (outBox.SetText) then
			outBox:SetText("")
		end
	end

	local function ShowOutputTab()
		local items = tabs:GetItems()

		-- Sheets: 1 Docs, 2 Editor, 3 Output
		if (items and items[3] and IsValid(items[3].Panel) and IsValid(items[3].Tab)) then
			tabs:SetActiveTab(items[3].Tab)
		elseif (items) then
			for _, item in ipairs(items) do
				if (IsValid(item.Panel) and item.Panel == outPage and IsValid(item.Tab)) then
					tabs:SetActiveTab(item.Tab)
					break
				end
			end
		end
	end

	-- HELP / DOCS: same markup stack as the Helix chatbox (ix.markup + ix.chat.format).
	local helpPage = vgui.Create("DPanel", tabs)
	helpPage:SetPaintBackground(false)

	local navCol = helpPage:Add("DPanel")
	navCol:Dock(LEFT)
	navCol:SetWide(168)
	navCol:DockMargin(4, 4, 2, 4)
	navCol.Paint = function(_, w, h)
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(0, 0, w, h)
	end

	local search = navCol:Add("DTextEntry")
	search:Dock(TOP)
	search:SetTall(22)
	search:DockMargin(4, 4, 4, 4)
	search:SetPlaceholderText("Search docs...")

	local navList = navCol:Add("DScrollPanel")
	navList:Dock(FILL)
	navList:DockMargin(2, 0, 2, 4)

	local articlePane = helpPage:Add("DScrollPanel")
	articlePane:Dock(FILL)
	articlePane:DockMargin(2, 4, 4, 4)

	local selectedId = "overview"
	local navButtons = {}
	local docCol = C.textDark or Color(40, 40, 40)

	--- Render article body the way chat messages do (bold/italic/color/font/links).
	local function AddMarkupBody(rawText)
		local panel = articlePane:Add("DPanel")
		panel:Dock(TOP)
		panel:SetPaintBackground(false)
		panel:DockMargin(6, 0, 6, 8)
		panel:SetMouseInputEnabled(true)

		local function BuildMarkup(maxW)
			maxW = math.max(80, math.floor(tonumber(maxW) or 200))
			local src = tostring(rawText or "")

			if (ix.chat.format and isfunction(ix.chat.format.Sanitize)) then
				src = ix.chat.format.Sanitize(src)
			else
				src = src:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
			end

			if (ix.chat.format and isfunction(ix.chat.format.FixLinkPunctuation)) then
				src = ix.chat.format.FixLinkPunctuation(src)
			end

			src = string.format(
				"<font=ixCSSmall><color=%d,%d,%d>%s</color></font>",
				docCol.r or 40, docCol.g or 40, docCol.b or 40, src
			)

			if (!ix.markup or !isfunction(ix.markup.Parse)) then
				return nil
			end

			local ok, markup = pcall(ix.markup.Parse, src, maxW)

			if (!ok or !markup) then
				local safe = tostring(rawText or ""):gsub("<.->", "")
				safe = safe:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
				ok, markup = pcall(ix.markup.Parse,
					string.format("<font=ixCSSmall><color=%d,%d,%d>%s</color></font>",
						docCol.r or 40, docCol.g or 40, docCol.b or 40, safe),
					maxW)
			end

			return (ok and markup) or nil
		end

		panel._rebuild = function(s)
			local wrapW = math.max(80, (IsValid(articlePane) and articlePane:GetCanvas():GetWide() or s:GetWide()) - 8)
			s._markup = BuildMarkup(wrapW)
			s:SetTall(s._markup and math.max(24, s._markup:GetHeight() + 4) or 24)
		end

		panel.PerformLayout = function(s)
			s:_rebuild()
		end

		panel.Paint = function(s, w, h)
			if (s._markup and s._markup.Draw) then
				s._markup:Draw(0, 0, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
		end

		-- Clickable <a=url> like the chatbox.
		panel.OnMousePressed = function(s, key)
			if (key != MOUSE_LEFT or !s._markup or !s._markup.blocks) then
				return
			end

			local mx, my = s:CursorPos()

			for _, blk in ipairs(s._markup.blocks) do
				if (!blk.href or !blk.text) then
					continue
				end

				local x = blk.offset and blk.offset.x or 0
				local y = ((blk.height or blk.thisY or 0) - (blk.thisY or 0)) + (blk.offset and blk.offset.y or 0)
				local bw = blk.thisX or 0
				local bh = blk.thisY or blk.height or 12

				if (mx >= x and mx <= x + bw and my >= y and my <= y + bh) then
					local url = tostring(blk.href)
					if (!string.find(url, "^https?://")) then
						url = "https://" .. url
					end
					SetClipboardText(url)
					LocalPlayer():Notify("URL copied to clipboard.")
					break
				end
			end
		end

		panel:_rebuild()
		return panel
	end

	local function ShowArticle(article)
		if (!IsValid(articlePane)) then
			return
		end

		articlePane:Clear()

		if (!article) then
			AddMarkupBody("No article selected.")
			return
		end

		selectedId = article.id

		local title = articlePane:Add("DLabel")
		title:Dock(TOP)
		title:SetFont("ixCSMenu")
		title:SetTextColor(docCol)
		title:SetWrap(true)
		title:SetAutoStretchVertical(true)
		title:DockMargin(6, 6, 6, 8)
		title:SetText(tostring(article.title or article.id))

		AddMarkupBody(article.body or "")

		for id, btn in pairs(navButtons) do
			if (IsValid(btn)) then
				btn._selected = (id == selectedId)
			end
		end
	end

	local function ListArticles(query)
		if (ix.cs.prism and isfunction(ix.cs.prism.SearchArticles)) then
			return ix.cs.prism.SearchArticles(query) or {}
		end

		if (istable(ix.cs.prism) and istable(ix.cs.prism.ARTICLES)) then
			return ix.cs.prism.ARTICLES
		end

		return {}
	end

	local function RebuildNav(query)
		navList:Clear()
		navButtons = {}
		local articles = ListArticles(query)

		for _, article in ipairs(articles) do
			local btn = navList:Add("DButton")
			btn:Dock(TOP)
			btn:SetTall(26)
			btn:DockMargin(2, 1, 2, 1)
			btn:SetText("")
			btn._selected = article.id == selectedId
			btn.Paint = function(s, w, h)
				surface.SetDrawColor(s._selected and C.title or (s:IsHovered() and C.face or C.faceDark))
				surface.DrawRect(0, 0, w, h)
				draw.SimpleText(article.title or article.id, "ixCSSmall", 6, h * 0.5,
					s._selected and C.titleText or C.textDark, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			btn.DoClick = function()
				ShowArticle(article)
			end
			navButtons[article.id] = btn
		end

		if (#articles == 0) then
			local empty = navList:Add("DLabel")
			empty:Dock(TOP)
			empty:SetWrap(true)
			empty:SetAutoStretchVertical(true)
			empty:SetTextColor(C.textDark)
			empty:DockMargin(6, 8, 6, 0)

			if (!istable(ix.cs.prism) or !istable(ix.cs.prism.ARTICLES)) then
				empty:SetText("Docs missing. sh_prism ARTICLES did not load on this client.")
				ShowArticle({
					id = "missing",
					title = "Docs unavailable",
					body = "ix.cs.prism.ARTICLES is missing. Rejoin or ask an admin to refresh Haven CS (sh_prism.lua)."
				})
			else
				empty:SetText("No matches.")
				ShowArticle({
					id = "nomatch",
					title = "No matches",
					body = "No articles match that search."
				})
			end
		elseif (query and query != "" and !navButtons[selectedId]) then
			ShowArticle(articles[1])
		elseif (ix.cs.prism and isfunction(ix.cs.prism.GetArticle) and ix.cs.prism.GetArticle(selectedId)) then
			ShowArticle(ix.cs.prism.GetArticle(selectedId))
		else
			ShowArticle(articles[1])
		end
	end

	search.OnChange = function()
		RebuildNav(search:GetText())
	end

	-- Sheet first so Docs is obvious; rebuild once the sheet exists.
	tabs:AddSheet("PRISM Docs", helpPage, "icon16/book_open.png")
	tabs:AddSheet("Editor", editorPage, "icon16/page_white_edit.png")
	tabs:AddSheet("Output", outPage, "icon16/application_osx_terminal.png")

	RebuildNav("")

	self:RegisterPrismListener(function(result)
		if (!IsValid(outBox)) then
			return
		end

		if (result.load and result.source) then
			editor:SetText(result.source)
			if (result.path) then
				pathEntry:SetText(result.path)
			end
		end

		ClearOut()
		ShowOutputTab()

		if (result.error) then
			WriteOut("ERROR: " .. tostring(result.error))
		elseif (result.saved) then
			WriteOut("Saved.")
		elseif (result.load) then
			WriteOut("Loaded into editor.")
		else
			WriteOut("Run completed.")
		end

		for _, line in ipairs(result.output or {}) do
			WriteOut(line)
		end

		if (result.instructions) then
			WriteOut(string.format("-- %d instructions", result.instructions))
		end
	end)

	runBtn.DoClick = function()
		ClearOut()
		WriteOut("Running sandboxed PRISM on this terminal...")
		ShowOutputTab()
		filePath = pathEntry:GetText()
		ix.cs.actions.PrismRun(editor:GetText(), filePath)
	end

	compileBtn.DoClick = function()
		local menu = DermaMenu()
		menu:AddOption("Compile + install on this PC", function()
			ClearOut()
			WriteOut("Compiling EXE (source will not be embedded)...")
			ShowOutputTab()
			ix.cs.actions.PrismCompile(editor:GetText(), nameEntry:GetText(), true, false)
		end)
		menu:AddOption("Compile + install + publish to inserted diskette", function()
			ClearOut()
			WriteOut("Compiling EXE and publishing to the inserted diskette (A:)...")
			ShowOutputTab()
			ix.cs.actions.PrismCompile(editor:GetText(), nameEntry:GetText(), true, true)
		end)
		menu:AddOption("Compile only (Projects marker)", function()
			ClearOut()
			WriteOut("Compiling EXE marker into /Projects...")
			ShowOutputTab()
			ix.cs.actions.PrismCompile(editor:GetText(), nameEntry:GetText(), false, false)
		end)
		menu:Open()
	end

	saveBtn.DoClick = function()
		filePath = pathEntry:GetText()
		ClearOut()
		WriteOut("Saving " .. tostring(filePath) .. "...")
		ShowOutputTab()
		ix.cs.actions.PrismSave(editor:GetText(), filePath)
	end

	loadBtn.DoClick = function()
		filePath = pathEntry:GetText()
		ClearOut()
		WriteOut("Loading " .. tostring(filePath) .. "...")
		ShowOutputTab()
		ix.cs.actions.PrismLoad(filePath)
	end
end

--- Decode CRT sprite blob once; cache on the desktop.
function PANEL:CacheCrtSprite(programId, id, def)
	self._crtSprites = self._crtSprites or {}
	self._crtSprites[programId] = self._crtSprites[programId] or {}

	if (!istable(def) or !isstring(def.blob)) then
		return
	end

	local compressed = util.Base64Decode(def.blob)
	local raw = compressed and util.Decompress(compressed)

	if (!isstring(raw)) then
		return
	end

	local w = tonumber(def.w) or 0
	local h = tonumber(def.h) or 0
	local pixels = {}

	for i = 1, w * h do
		pixels[i] = string.byte(raw, i) or 0
	end

	self._crtSprites[programId][id] = {
		w = w,
		h = h,
		palette = def.palette or {},
		pixels = pixels
	}
end

function PANEL:GetCrtSprite(programId, id)
	return self._crtSprites and self._crtSprites[programId] and self._crtSprites[programId][id]
end

--- Letterbox transform for crt_resolution(w,h). ox/oy/sc map virtual → panel pixels.
local function CrtViewTransform(crtState, cw, ch)
	local vw = math.max(0, tonumber(crtState and crtState.vw) or 0)
	local vh = math.max(0, tonumber(crtState and crtState.vh) or 0)

	if (vw <= 0 or vh <= 0 or cw <= 0 or ch <= 0) then
		return 0, 0, 1, 0, 0
	end

	local sc = math.min(cw / vw, ch / vh)
	local ox = math.floor((cw - vw * sc) * 0.5)
	local oy = math.floor((ch - vh * sc) * 0.5)

	return ox, oy, sc, vw, vh
end

local function PaintCrtOps(desktop, programId, crtState, cw, ch)
	local bg = crtState.bg or {20, 24, 18}
	-- Outer letterbox (dimmer) when a virtual resolution is active.
	local ox, oy, sc, vw, vh = CrtViewTransform(crtState, cw, ch)

	if (vw > 0 and vh > 0) then
		surface.SetDrawColor(8, 10, 8)
		surface.DrawRect(0, 0, cw, ch)
		surface.SetDrawColor(bg[1] or 20, bg[2] or 24, bg[3] or 18)
		surface.DrawRect(ox, oy, math.floor(vw * sc + 0.5), math.floor(vh * sc + 0.5))
	else
		surface.SetDrawColor(bg[1] or 20, bg[2] or 24, bg[3] or 18)
		surface.DrawRect(0, 0, cw, ch)
	end

	local function PX(x)
		return ox + (tonumber(x) or 0) * sc
	end

	local function PY(y)
		return oy + (tonumber(y) or 0) * sc
	end

	local function PS(v)
		return math.max(1, math.floor((tonumber(v) or 0) * sc + 0.5))
	end

	for _, op in ipairs(crtState.ops or {}) do
		if (op.t == "rect") then
			surface.SetDrawColor(op.r or 0, op.g or 0, op.b or 0)
			surface.DrawRect(PX(op.x), PY(op.y), PS(op.w), PS(op.h))
		elseif (op.t == "pixel") then
			surface.SetDrawColor(op.r or 0, op.g or 0, op.b or 0)
			surface.DrawRect(PX(op.x), PY(op.y), math.max(1, math.floor(sc + 0.5)), math.max(1, math.floor(sc + 0.5)))
		elseif (op.t == "text") then
			draw.SimpleText(tostring(op.s or ""), "ixCSSmall", PX(op.x), PY(op.y),
				Color(op.r or 255, op.g or 255, op.b or 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		elseif (op.t == "spr") then
			local spr = desktop:GetCrtSprite(programId, op.id)

			if (spr) then
				local sx = math.max(0, tonumber(op.sx) or 0)
				local sy = math.max(0, tonumber(op.sy) or 0)
				local sw = math.min(spr.w - sx, tonumber(op.sw) or spr.w)
				local sh = math.min(spr.h - sy, tonumber(op.sh) or spr.h)
				local dx = PX(op.x)
				local dy = PY(op.y)
				local cell = math.max(1, math.floor(sc + 0.5))
				local isClear = ix.cs.image and ix.cs.image.IsTransparent

				for row = 0, sh - 1 do
					for col = 0, sw - 1 do
						local idx = spr.pixels[(sy + row) * spr.w + (sx + col) + 1] or 0

						if (isClear and isClear(idx)) then
							-- Index 0 = transparent key (skip).
						else
							local rgb = spr.palette[idx + 1] or spr.palette[idx]

							if (istable(rgb)) then
								surface.SetDrawColor(rgb[1] or 0, rgb[2] or 0, rgb[3] or 0)
								surface.DrawRect(dx + col * sc, dy + row * sc, cell, cell)
							end
						end
					end
				end
			end
		elseif (op.t == "mat") then
			local path = tostring(op.p or "")
			local mat = path != "" and Material(path, "smooth") or nil

			if (mat and !mat:IsError()) then
				surface.SetMaterial(mat)
				surface.SetDrawColor(255, 255, 255, 255)
				surface.DrawTexturedRect(PX(op.x), PY(op.y), PS(op.w), PS(op.h))
			end
		end
	end
end

function PANEL:CloseCrtFullscreen()
	if (IsValid(self._crtOverlay)) then
		self._crtOverlay:Remove()
	end

	self._crtOverlay = nil
	self._crtOverlayProgram = nil
end

--- Fullscreen = entire computer window (ixCSDesktop), never ScrW/ScrH.
-- onExit: optional callback when the user dismisses via ESC / EXIT (not when closed by CRT state).
function PANEL:OpenCrtFullscreen(programId, crtState, onClick, onTick, onExit)
	self:CloseCrtFullscreen()

	local overlay = self:Add("DPanel")
	overlay:SetZPos(200)
	overlay:SetMouseInputEnabled(true)
	overlay:SetKeyboardInputEnabled(true)
	overlay:Dock(FILL)
	overlay:MoveToFront()

	self._crtOverlay = overlay
	self._crtOverlayProgram = programId
	overlay._crtState = crtState or {ops = {}, widgets = {}, bg = {20, 24, 18}}
	overlay._onTick = onTick
	overlay._onUserExit = onExit

	local canvas = overlay:Add("DPanel")
	canvas:Dock(FILL)
	canvas:SetMouseInputEnabled(true)
	canvas:SetKeyboardInputEnabled(true)
	canvas.Paint = function(_, cw, ch)
		PaintCrtOps(self, programId, overlay._crtState, cw, ch)
	end

	overlay.Think = function()
		if (isfunction(overlay._onTick) and overlay._crtState and overlay._crtState.live) then
			overlay._onTick()
		end
	end

	local function userExit()
		local cb = overlay._onUserExit
		self:CloseCrtFullscreen()

		if (isfunction(cb)) then
			cb()
		end
	end

	local exitBtn = overlay:Add("DButton")
	exitBtn:SetSize(72, 22)
	exitBtn:SetText("")
	exitBtn.Paint = function(s, w, h)
		surface.SetDrawColor(s:IsHovered() and 120 or 60, 40, 40, 220)
		surface.DrawRect(0, 0, w, h)
		draw.SimpleText("ESC EXIT", "ixCSSmall", w * 0.5, h * 0.5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	exitBtn.DoClick = userExit

	overlay.PerformLayout = function(_, w)
		exitBtn:SetPos(w - 76, 4)
	end

	overlay.OnKeyCodePressed = function(_, key)
		if (key == KEY_ESCAPE) then
			userExit()
			return
		end

		-- Forward game keys (SPACE etc.) — overlay holds focus in fullscreen.
		if (isfunction(overlay._onKey)) then
			overlay._onKey(key)
		end
	end

	local function rebuildWidgets()
		if (IsValid(overlay._widgetLayer)) then
			overlay._widgetLayer:Remove()
		end

		local layer = canvas:Add("DPanel")
		layer:Dock(FILL)
		layer:SetPaintBackground(false)
		-- Parent must not eat clicks when there are no widgets (keys/focus).
		layer:SetMouseInputEnabled(false)
		overlay._widgetLayer = layer

		local st = overlay._crtState or {}
		local pw, ph = canvas:GetSize()
		local ox, oy, sc = CrtViewTransform(st, pw, ph)

		for _, wdg in ipairs(st.widgets or {}) do
			local btn = layer:Add("DButton")
			btn:SetText("")
			btn:SetPos(ox + (tonumber(wdg.x) or 0) * sc, oy + (tonumber(wdg.y) or 0) * sc)
			btn:SetSize(
				math.max(16, math.floor((tonumber(wdg.w) or 40) * sc + 0.5)),
				math.max(14, math.floor((tonumber(wdg.h) or 20) * sc + 0.5))
			)
			btn:SetMouseInputEnabled(true)
			btn.Paint = function(s, bw, bh)
				surface.SetDrawColor(s:IsHovered() and 110 or 70, s:IsHovered() and 140 or 90, 50)
				surface.DrawRect(0, 0, bw, bh)
				draw.SimpleText(tostring(wdg.label or wdg.id), "ixCSSmall", 4, bh * 0.5,
					Color(230, 240, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			btn.DoClick = function()
				if (isfunction(onClick)) then
					onClick(wdg.id)
				end
			end
		end
	end

	overlay.ApplyCrt = function(_, nextState)
		overlay._crtState = nextState or overlay._crtState
		rebuildWidgets()
		canvas:InvalidateLayout(true)
	end

	rebuildWidgets()
	overlay:RequestFocus()
	return overlay
end

local CRT_KEY_MAP = {
	[KEY_LEFT] = "left", [KEY_RIGHT] = "right", [KEY_UP] = "up", [KEY_DOWN] = "down",
	[KEY_SPACE] = "space", [KEY_ENTER] = "enter", [KEY_W] = "w", [KEY_A] = "a",
	[KEY_S] = "s", [KEY_D] = "d", [KEY_E] = "e", [KEY_Q] = "q", [KEY_R] = "r",
	[KEY_F] = "f", [KEY_Z] = "z", [KEY_X] = "x", [KEY_C] = "c"
}

function PANEL:BuildPrismAppUI(content, win, meta)
	local C = ix.cs.theme.col
	local crtState = {ops = {}, widgets = {}, bg = {20, 24, 18}, fullscreen = false, live = false}
	local widgetLayer
	local desktop = self
	local liveOn = false
	local suppressFullscreen = false
	local lastAuthAt = 0
	local lastAuthReal = RealTime()
	local keyQueue = {}
	local pushAuthority

	local header = content:Add("DPanel")
	header:Dock(TOP)
	header:SetTall(36)
	header:DockMargin(4, 4, 4, 2)
	header.Paint = nil

	local title = header:Add("DLabel")
	title:Dock(FILL)
	title:SetFont("ixCSSmall")
	title:SetTextColor(C.textDark)
	title:SetText(string.format("%s  ·  %s",
		tostring((meta and meta.name) or win.title or win.programId),
		tostring((meta and meta.author) or "unknown")))

	local runBtn = header:Add("DButton")
	runBtn:Dock(RIGHT)
	runBtn:SetWide(64)
	runBtn:SetText("")
	runBtn.Paint = function(btn, w, h)
		surface.SetDrawColor(btn:IsHovered() and C.startHover or C.startFace)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText("RUN", "ixCSSmall", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local split = content:Add("DPanel")
	split:Dock(FILL)
	split:DockMargin(4, 0, 4, 4)
	split.Paint = nil

	local outBox = split:Add("RichText")
	outBox:Dock(BOTTOM)
	outBox:SetTall(72)
	outBox:DockMargin(0, 4, 0, 0)

	local canvas = split:Add("DPanel")
	canvas:Dock(FILL)
	canvas:SetMouseInputEnabled(true)
	canvas:SetKeyboardInputEnabled(true)

	local function mouseExtra()
		local panel = canvas

		if (IsValid(desktop._crtOverlay) and desktop._crtOverlayProgram == win.programId) then
			panel = desktop._crtOverlay
		end

		local mx, my = panel:CursorPos()
		local pw, ph = panel:GetSize()
		local ox, oy, sc, vw = CrtViewTransform(crtState, pw, ph)

		if (vw > 0 and sc > 0) then
			mx = (mx - ox) / sc
			my = (my - oy) / sc
		end

		return {mx = mx, my = my}
	end

	local function RebuildWidgets()
		if (IsValid(widgetLayer)) then
			widgetLayer:Remove()
		end

		widgetLayer = canvas:Add("DPanel")
		widgetLayer:Dock(FILL)
		widgetLayer:SetPaintBackground(false)
		-- Empty layer used to steal mouse/focus from the canvas (SPACE never fired).
		widgetLayer:SetMouseInputEnabled(false)

		local pw, ph = canvas:GetSize()
		local ox, oy, sc = CrtViewTransform(crtState, pw, ph)

		for _, wdg in ipairs(crtState.widgets or {}) do
			local btn = widgetLayer:Add("DButton")
			btn:SetText("")
			btn:SetPos(ox + (tonumber(wdg.x) or 0) * sc, oy + (tonumber(wdg.y) or 0) * sc)
			btn:SetSize(
				math.max(16, math.floor((tonumber(wdg.w) or 40) * sc + 0.5)),
				math.max(14, math.floor((tonumber(wdg.h) or 20) * sc + 0.5))
			)
			btn:SetMouseInputEnabled(true)
			btn.Paint = function(s, bw, bh)
				surface.SetDrawColor(s:IsHovered() and 110 or 70, s:IsHovered() and 140 or 90, 50)
				surface.DrawRect(0, 0, bw, bh)
				draw.SimpleText(tostring(wdg.label or wdg.id), "ixCSSmall", 4, bh * 0.5,
					Color(230, 240, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			btn.DoClick = function()
				ix.cs.actions.PrismExec(win.programId, "click", wdg.id, mouseExtra())
			end
		end
	end

	local function onWidgetClick(id)
		ix.cs.actions.PrismExec(win.programId, "click", id, mouseExtra())
	end

	local function ExitFullscreen()
		suppressFullscreen = true
		liveOn = false
		crtState.fullscreen = false
		crtState.live = false
		keyQueue = {}
		desktop:CloseCrtFullscreen()
		RebuildWidgets()
	end

	local function HandleCrtKey(key)
		if (key == KEY_ESCAPE and (crtState.fullscreen or IsValid(desktop._crtOverlay))) then
			ExitFullscreen()
			return
		end

		local name = CRT_KEY_MAP[key]

		if (name) then
			pushAuthority("key", name)
		end
	end

	-- Client present: always paint last authority frame (greedy local OK).
	canvas.Paint = function(_, cw, ch)
		PaintCrtOps(desktop, win.programId, crtState, cw, ch)
	end

	local function WriteOut(line)
		if (outBox.AppendText) then
			outBox:AppendText(tostring(line) .. "\n")
		end
	end

	local function ApplyCrt(crt)
		crtState.ops = crt.ops or crtState.ops or {}
		crtState.widgets = crt.widgets or crtState.widgets or {}
		crtState.bg = crt.bg or crtState.bg
		crtState.vw = tonumber(crt.vw) or crtState.vw or 0
		crtState.vh = tonumber(crt.vh) or crtState.vh or 0

		-- User ESC/EXIT: ignore authority still requesting fullscreen until next RUN.
		if (suppressFullscreen) then
			crtState.fullscreen = false
			liveOn = false
			crtState.live = false
		else
			crtState.fullscreen = crt.fullscreen == true
			liveOn = crt.live == true
			crtState.live = liveOn
		end

		for id, def in pairs(crt.sprites or {}) do
			desktop:CacheCrtSprite(win.programId, id, def)
		end

		if (crtState.fullscreen) then
			local overlay = desktop._crtOverlay

			if (!IsValid(overlay) or desktop._crtOverlayProgram != win.programId) then
				overlay = desktop:OpenCrtFullscreen(win.programId, crtState, onWidgetClick, function()
					pushAuthority("tick", "")
				end, ExitFullscreen)
			else
				overlay._onTick = function()
					pushAuthority("tick", "")
				end
				overlay._onUserExit = ExitFullscreen
			end

			if (IsValid(overlay)) then
				overlay._onKey = HandleCrtKey

				if (overlay.ApplyCrt) then
					overlay:ApplyCrt(crtState)
				end
			end
		else
			if (desktop._crtOverlayProgram == win.programId) then
				desktop:CloseCrtFullscreen()
			end

			RebuildWidgets()
			canvas:InvalidateLayout(true)
		end
	end

	pushAuthority = function(kind, id, extra)
		if (suppressFullscreen and (kind == "tick" or kind == "key")) then
			return
		end

		local minIv = (ix.cs.prism.LIMITS and ix.cs.prism.LIMITS.crtTickMinInterval) or 0.2
		local now = RealTime()

		if (kind == "tick" or kind == "key") and (now - lastAuthAt) < minIv then
			if (kind == "key" and id and id != "") then
				keyQueue[#keyQueue + 1] = id

				if (#keyQueue > 8) then
					table.remove(keyQueue, 1)
				end
			end

			return
		end

		local dt = math.Clamp(now - lastAuthReal, 0, 1)
		lastAuthAt = now
		lastAuthReal = now
		extra = extra or mouseExtra()
		extra.dt = dt

		if (kind == "tick" and #keyQueue > 0) then
			local key = table.remove(keyQueue, 1)
			ix.cs.actions.PrismExec(win.programId, "key", key, extra)
			return
		end

		ix.cs.actions.PrismExec(win.programId, kind, id or "", extra)
	end

	-- Live authority ticks while focused, hovered, or fullscreen (server-rate limited).
	canvas.Think = function()
		if (!liveOn or suppressFullscreen) then
			return
		end

		local overlayLive = IsValid(desktop._crtOverlay) and desktop._crtOverlayProgram == win.programId
		local active = canvas:HasFocus() or canvas:IsHovered() or overlayLive or crtState.fullscreen

		if (!active) then
			return
		end

		pushAuthority("tick", "")
	end

	canvas.OnKeyCodePressed = function(_, key)
		HandleCrtKey(key)
	end

	canvas.OnMousePressed = function()
		canvas:RequestFocus()
	end

	canvas.OnCursorEntered = function()
		if (liveOn) then
			canvas:RequestFocus()
		end
	end

	self:RegisterPrismListener(function(result)
		if (!IsValid(outBox) or !IsValid(canvas)) then
			return
		end

		if (result.programId and result.programId != win.programId and !result.compiled) then
			return
		end

		if (istable(result.crt)) then
			ApplyCrt(result.crt)
		end

		local hasOut = result.error or (istable(result.output) and #result.output > 0)

		if (hasOut) then
			if (outBox.SetText and !liveOn) then
				outBox:SetText("")
			end

			if (result.error) then
				WriteOut("ERROR: " .. tostring(result.error))
			end

			for _, line in ipairs(result.output or {}) do
				WriteOut(line)
			end
		end
	end)

	runBtn.DoClick = function()
		if (outBox.SetText) then
			outBox:SetText("")
		end

		suppressFullscreen = false
		WriteOut("Running...")
		lastAuthAt = 0
		ix.cs.actions.PrismExec(win.programId)
		canvas:RequestFocus()
	end

	timer.Simple(0.05, function()
		if (IsValid(runBtn)) then
			runBtn:DoClick()
		end
	end)
end

function PANEL:BuildControlPanelUI(content, win)
	local C = ix.cs.theme.col
	local host = (self.session and self.session.hostname) or ""
	local netInfo = self.session and self.session.net or {}
	local isAdmin = self.session and self.session.loggedIn and self.session.loggedIn.isAdmin == true
	local currentWall = (self.session and self.session.wallpaper) or (ix.cs.DEFAULT_WALLPAPER or "default")

	local tip = content:Add("DLabel")
	tip:Dock(TOP)
	tip:DockMargin(8, 8, 8, 6)
	tip:SetFont("ixCSBody")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("Computer Name\nChange the hostname shown on this terminal.")

	local nameLabel = content:Add("DLabel")
	nameLabel:Dock(TOP)
	nameLabel:DockMargin(8, 4, 8, 2)
	nameLabel:SetFont("ixCSSmall")
	nameLabel:SetTextColor(C.textDark)
	nameLabel:SetText("COMPUTER NAME")
	nameLabel:SizeToContents()

	local nameEntry = content:Add("DTextEntry")
	nameEntry:Dock(TOP)
	nameEntry:DockMargin(8, 0, 8, 6)
	nameEntry:SetTall(28)
	nameEntry:SetFont("ixCSBody")
	nameEntry:SetText(host)

	local apply = content:Add("DButton")
	apply:Dock(TOP)
	apply:DockMargin(8, 0, 8, 8)
	apply:SetTall(32)
	apply:SetText("")
	apply.Paint = function(btn, w, h)
		surface.SetDrawColor(btn:IsHovered() and C.startHover or C.startFace)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText("APPLY", "ixCSMenu", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	apply.DoClick = function()
		if (ix.cs.actions) then
			ix.cs.actions.SetHostname(nameEntry:GetText())
		end
	end

	local wallTip = content:Add("DLabel")
	wallTip:Dock(TOP)
	wallTip:DockMargin(8, 12, 8, 4)
	wallTip:SetFont("ixCSBody")
	wallTip:SetTextColor(C.textDark)
	wallTip:SetWrap(true)
	wallTip:SetAutoStretchVertical(true)
	wallTip:SetText("Desktop Wallpaper\nSaved to your account on this device or domain.")

	local wallLabel = content:Add("DLabel")
	wallLabel:Dock(TOP)
	wallLabel:DockMargin(8, 4, 8, 2)
	wallLabel:SetFont("ixCSSmall")
	wallLabel:SetTextColor(C.textDark)
	wallLabel:SetText("WALLPAPER")
	wallLabel:SizeToContents()

	local wallCombo = content:Add("DComboBox")
	wallCombo:Dock(TOP)
	wallCombo:DockMargin(8, 0, 8, 8)
	wallCombo:SetTall(28)
	wallCombo:SetFont("ixCSBody")
	wallCombo:SetTextColor(C.textDark)
	wallCombo:SetSortItems(false)

	local choices = (ix.cs.GetWallpaperChoices and ix.cs.GetWallpaperChoices(isAdmin)) or {}
	local selectedIdx = 1

	for i, entry in ipairs(choices) do
		wallCombo:AddChoice(entry.name, entry.id, entry.id == currentWall)

		if (entry.id == currentWall) then
			selectedIdx = i
		end
	end

	if (#choices > 0) then
		wallCombo:ChooseOptionID(selectedIdx)
	end

	wallCombo.OnSelect = function(_, _, _, data)
		if (ix.cs.actions and ix.cs.actions.SetWallpaper and isstring(data)) then
			ix.cs.actions.SetWallpaper(data)
		end
	end

	local meta = content:Add("DLabel")
	meta:Dock(TOP)
	meta:DockMargin(8, 8, 8, 8)
	meta:SetFont("ixCSSmall")
	meta:SetTextColor(C.textDark)
	meta:SetWrap(true)
	meta:SetAutoStretchVertical(true)
	meta:SetText(string.format(
		"Physical address (MAC)\n  %s\n\nThis identifier is burned into the wireless adapter and cannot be changed here.",
		tostring(netInfo.mac or "—")
	))
end

function PANEL:BuildDomainControllerUI(content, win)
	local C = ix.cs.theme.col
	local selectedUser = nil
	local setup = self.session and self.session.setup or {}
	local isController = setup.isController == true
	local isDomain = setup.mode == "domain"

	local function StyleMiniBtn(btn, label)
		btn:SetText("")
		btn:SetTall(28)
		btn.Paint = function(s, w, h)
			surface.SetDrawColor(s:IsHovered() and C.title or C.faceDark)
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, false)
			draw.SimpleText(label, "ixCSSmall", w * 0.5, h * 0.5, s:IsHovered() and C.titleText or C.textDark, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- Standalone host with the package: must promote before directory tools exist.
	if (!isDomain) then
		local tip = content:Add("DLabel")
		tip:Dock(TOP)
		tip:DockMargin(10, 10, 10, 8)
		tip:SetFont("ixCSBody")
		tip:SetTextColor(C.textDark)
		tip:SetWrap(true)
		tip:SetAutoStretchVertical(true)
		tip:SetText("This machine is standalone. Enter a domain name to promote it into a Domain Controller. Local accounts become domain accounts; this host becomes DHCP + DNS authority.")

		local domain = content:Add("DTextEntry")
		domain:Dock(TOP)
		domain:DockMargin(10, 4, 10, 4)
		domain:SetTall(28)
		domain:SetPlaceholderText("Domain name (e.g. AEON)")

		local go = content:Add("DButton")
		go:Dock(TOP)
		go:DockMargin(10, 8, 10, 4)
		StyleMiniBtn(go, "PROMOTE TO DOMAIN CONTROLLER")
		go.DoClick = function()
			if (ix.cs.actions and ix.cs.actions.DomainPromote) then
				ix.cs.actions.DomainPromote(domain:GetText())
			end
		end

		return
	end

	-- Domain-joined: management UI works on any PC for users with domain.manage.
	-- DHCP/DNS role + catalog publishing stay on the controller host.
	if (!isController) then
		local banner = content:Add("DLabel")
		banner:Dock(TOP)
		banner:DockMargin(8, 6, 8, 4)
		banner:SetFont("ixCSSmall")
		banner:SetTextColor(C.textDark)
		banner:SetWrap(true)
		banner:SetAutoStretchVertical(true)
		banner:SetText("Managing domain " .. tostring(setup.domainName or "?") .. " from a member workstation. DHCP/DNS and program publishing run on the Domain Controller host.")

		local hasPkg = false

		for _, entry in ipairs((self.session and self.session.installed) or {}) do
			if (entry.id == "domain_controller") then
				hasPkg = true
				break
			end
		end

		if (hasPkg) then
			local go = content:Add("DButton")
			go:Dock(TOP)
			go:DockMargin(8, 2, 8, 6)
			StyleMiniBtn(go, "ENABLE CONTROLLER ROLE ON THIS HOST")
			go.DoClick = function()
				if (ix.cs.actions and ix.cs.actions.DomainPromote) then
					ix.cs.actions.DomainPromote(setup.domainName or "")
				end
			end
		end
	end

	local header = content:Add("DLabel")
	header:Dock(TOP)
	header:DockMargin(8, 6, 8, 4)
	header:SetFont("ixCSBody")
	header:SetTextColor(C.textDark)
	header:SetWrap(true)
	header:SetAutoStretchVertical(true)
	header:SetText("Loading domain directory…")

	local split = content:Add("DPanel")
	split:Dock(FILL)
	split:DockMargin(4, 2, 4, 4)
	split:SetPaintBackground(false)

	local left = split:Add("DScrollPanel")
	left:Dock(LEFT)
	left:SetWide(200)
	left:DockMargin(0, 0, 4, 0)

	local right = split:Add("DScrollPanel")
	right:Dock(FILL)

	local function AddCheckRow(parent, label, checked)
		local row = parent:Add("DPanel")
		row:Dock(TOP)
		row:DockMargin(4, 2, 4, 2)
		row:SetTall(22)
		row:SetPaintBackground(false)

		local box = row:Add("DCheckBox")
		box:SetPos(0, 2)
		box:SetChecked(checked == true)

		local lbl = row:Add("DLabel")
		lbl:SetPos(22, 0)
		lbl:SetSize(280, 22)
		lbl:SetFont("ixCSSmall")
		lbl:SetTextColor(C.textDark)
		lbl:SetText(label)
		lbl:SetMouseInputEnabled(true)
		lbl.DoClick = function()
			box:SetChecked(!box:GetChecked())
		end

		return box
	end

	local function RebuildShareSection(directory)
		if (!(directory and directory.isController) and !isController) then
			return
		end

		local shareTitle = right:Add("DLabel")
		shareTitle:Dock(TOP)
		shareTitle:DockMargin(4, 12, 4, 2)
		shareTitle:SetFont("ixCSTitle")
		shareTitle:SetTextColor(C.textDark)
		shareTitle:SetText("DOMAIN SOFTWARE CATALOG")
		shareTitle:SizeToContents()

		local shareTip = right:Add("DLabel")
		shareTip:Dock(TOP)
		shareTip:DockMargin(4, 2, 4, 6)
		shareTip:SetFont("ixCSSmall")
		shareTip:SetTextColor(C.textDark)
		shareTip:SetWrap(true)
		shareTip:SetAutoStretchVertical(true)
		shareTip:SetText("Publish programs installed here into the domain catalog. Members install or update them from Add or Remove Programs.")

		local sharedMap = {}

		for _, row in ipairs((directory and directory.sharedPrograms) or {}) do
			sharedMap[row.id] = true
		end

		local anyShareable = false

		for _, entry in ipairs((self.session and self.session.installed) or {}) do
			if (entry.system or entry.localInstall == false) then
				continue
			end

			anyShareable = true
			local pid = entry.id
			local published = sharedMap[pid] == true
			local row = right:Add("DButton")
			row:Dock(TOP)
			row:DockMargin(4, 2, 4, 0)
			row:SetTall(30)
			row:SetText("")
			row.Paint = function(btn, w, h)
				surface.SetDrawColor(btn:IsHovered() and C.title or C.faceDark)
				surface.DrawRect(0, 0, w, h)
				ix.cs.theme.DrawBevel(0, 0, w, h, false)
				local col = btn:IsHovered() and C.titleText or C.textDark
				draw.SimpleText(entry.name or pid, "ixCSSmall", 8, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(published and "UNPUBLISH" or "PUBLISH", "ixCSSmall", w - 8, h * 0.5, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
			row.DoClick = function()
				if (ix.cs.actions and ix.cs.actions.DomainShareProgram) then
					ix.cs.actions.DomainShareProgram(pid, !published)
				end
			end
		end

		if (!anyShareable) then
			local empty = right:Add("DLabel")
			empty:Dock(TOP)
			empty:DockMargin(8, 2, 4, 2)
			empty:SetFont("ixCSSmall")
			empty:SetTextColor(C.textDark)
			empty:SetText("Install programs on this controller to publish them.")
			empty:SizeToContents()
		end
	end

	local function RebuildRight(directory)
		right:Clear()

		local rolesBox = right:Add("DLabel")
		rolesBox:Dock(TOP)
		rolesBox:DockMargin(4, 4, 4, 6)
		rolesBox:SetFont("ixCSSmall")
		rolesBox:SetTextColor(C.textDark)
		rolesBox:SetWrap(true)
		rolesBox:SetAutoStretchVertical(true)

		local roleLines = {"ROLE PRESETS"}

		for _, role in ipairs((directory and directory.roles) or {}) do
			local perms = table.concat(role.permissions or {}, ", ")
			if (perms == "*") then perms = "ALL" end
			roleLines[#roleLines + 1] = string.format("%s — %s [%s]", role.name, role.description or "", perms != "" and perms or "none")
		end

		rolesBox:SetText(table.concat(roleLines, "\n"))

		local polTitle = right:Add("DLabel")
		polTitle:Dock(TOP)
		polTitle:DockMargin(4, 8, 4, 2)
		polTitle:SetFont("ixCSTitle")
		polTitle:SetTextColor(C.textDark)
		polTitle:SetText("DOMAIN POLICY")
		polTitle:SizeToContents()

		local allowCreate = AddCheckRow(right, "Allow new users from member login screens",
			directory and directory.settings and directory.settings.allowClientUserCreate)
		allowCreate.OnChange = function(_, val)
			if (ix.cs.actions and ix.cs.actions.DomainSetSettings) then
				ix.cs.actions.DomainSetSettings({allowClientUserCreate = val})
			end
		end

		local createTitle = right:Add("DLabel")
		createTitle:Dock(TOP)
		createTitle:DockMargin(4, 8, 4, 2)
		createTitle:SetFont("ixCSTitle")
		createTitle:SetTextColor(C.textDark)
		createTitle:SetText("NEW USER")
		createTitle:SizeToContents()

		local newUser = right:Add("DTextEntry")
		newUser:Dock(TOP)
		newUser:DockMargin(4, 2, 4, 2)
		newUser:SetTall(26)
		newUser:SetPlaceholderText("Username")

		local newPass = right:Add("DTextEntry")
		newPass:Dock(TOP)
		newPass:DockMargin(4, 2, 4, 2)
		newPass:SetTall(26)
		newPass:SetPlaceholderText("Password")
		if (newPass.SetPassword) then newPass:SetPassword(true) end

		local roleCombo = right:Add("DComboBox")
		roleCombo:Dock(TOP)
		roleCombo:DockMargin(4, 2, 4, 2)
		roleCombo:SetTall(26)
		roleCombo:SetValue("Standard User")
		roleCombo._roleId = "user"

		for _, role in ipairs((directory and directory.roles) or {}) do
			roleCombo:AddChoice(role.name, role.id)
		end

		roleCombo.OnSelect = function(_, _, _, data)
			roleCombo._roleId = data or "user"
		end

		local mustChangeNew = AddCheckRow(right, "User must change password at next logon", true)

		local createBtn = right:Add("DButton")
		createBtn:Dock(TOP)
		createBtn:DockMargin(4, 4, 4, 8)
		StyleMiniBtn(createBtn, "CREATE USER")
		createBtn.DoClick = function()
			ix.cs.actions.DomainUserCreate(newUser:GetText(), newPass:GetText(), roleCombo._roleId or "user", mustChangeNew:GetChecked())
		end

		RebuildShareSection(directory)

		if (!selectedUser) then
			local hint = right:Add("DLabel")
			hint:Dock(TOP)
			hint:DockMargin(4, 8, 4, 4)
			hint:SetFont("ixCSSmall")
			hint:SetTextColor(C.textDark)
			hint:SetText("Select a user on the left to change password, role, or delete.")
			hint:SetWrap(true)
			hint:SetAutoStretchVertical(true)
			return
		end

		local editTitle = right:Add("DLabel")
		editTitle:Dock(TOP)
		editTitle:DockMargin(4, 8, 4, 2)
		editTitle:SetFont("ixCSTitle")
		editTitle:SetTextColor(C.textDark)
		editTitle:SetText("EDIT  " .. string.upper(selectedUser.username))
		editTitle:SizeToContents()

		if (selectedUser.mustChangePassword) then
			local flag = right:Add("DLabel")
			flag:Dock(TOP)
			flag:DockMargin(4, 2, 4, 2)
			flag:SetFont("ixCSSmall")
			flag:SetTextColor(C.accent)
			flag:SetText("Must change password at next logon.")
			flag:SizeToContents()
		end

		local passEntry = right:Add("DTextEntry")
		passEntry:Dock(TOP)
		passEntry:DockMargin(4, 2, 4, 2)
		passEntry:SetTall(26)
		passEntry:SetPlaceholderText("New / temporary password")
		if (passEntry.SetPassword) then passEntry:SetPassword(true) end

		local mustChangeEdit = AddCheckRow(right, "User must change password at next logon", true)

		local setPass = right:Add("DButton")
		setPass:Dock(TOP)
		setPass:DockMargin(4, 4, 4, 6)
		StyleMiniBtn(setPass, "SET PASSWORD")
		setPass.DoClick = function()
			ix.cs.actions.DomainUserSetPassword(selectedUser.username, passEntry:GetText(), mustChangeEdit:GetChecked())
		end

		local editRole = right:Add("DComboBox")
		editRole:Dock(TOP)
		editRole:DockMargin(4, 2, 4, 2)
		editRole:SetTall(26)
		editRole:SetValue(selectedUser.roleName or selectedUser.roleId or "user")
		editRole._roleId = selectedUser.roleId or "user"

		for _, role in ipairs((directory and directory.roles) or {}) do
			editRole:AddChoice(role.name, role.id)
		end

		editRole.OnSelect = function(_, _, _, data)
			editRole._roleId = data or "user"
		end

		local setRole = right:Add("DButton")
		setRole:Dock(TOP)
		setRole:DockMargin(4, 2, 4, 6)
		StyleMiniBtn(setRole, "SET ROLE")
		setRole.DoClick = function()
			ix.cs.actions.DomainUserSetRole(selectedUser.username, editRole._roleId or "user")
		end

		local delBtn = right:Add("DButton")
		delBtn:Dock(TOP)
		delBtn:DockMargin(4, 8, 4, 4)
		StyleMiniBtn(delBtn, "DELETE USER")
		delBtn.DoClick = function()
			local name = selectedUser.username
			selectedUser = nil
			ix.cs.actions.DomainUserDelete(name)
		end
	end

	local function RebuildLeft(directory)
		left:Clear()

		for _, user in ipairs((directory and directory.users) or {}) do
			local row = left:Add("DButton")
			row:Dock(TOP)
			row:DockMargin(0, 0, 0, 2)
			row:SetTall(32)
			row:SetText("")
			row.Paint = function(btn, w, h)
				local active = selectedUser and selectedUser.username == user.username
				surface.SetDrawColor((btn:IsHovered() or active) and C.title or C.faceDark)
				surface.DrawRect(0, 0, w, h)
				local col = (btn:IsHovered() or active) and C.titleText or C.textDark
				draw.SimpleText(user.username, "ixCSMenu", 8, h * 0.35, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(user.roleName or user.roleId or "user", "ixCSSmall", 8, h * 0.72, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			row.DoClick = function()
				selectedUser = user
				RebuildRight(directory)
				RebuildLeft(directory)
			end
		end
	end

	self:RegisterDomainDirectoryListener(function(directory)
		if (!IsValid(content)) then
			return
		end

		local svc = directory.controller
		local hostKind = (directory.isController or isController) and "CONTROLLER HOST" or "MEMBER WORKSTATION"
		header:SetText(string.format(
			"DOMAIN  %s  (%s)\nDHCP  %s    DNS  %s\nUsers and roles. Publish catalog packages from the controller host.",
			tostring(directory.name or "?"),
			hostKind,
			(svc and svc.dhcp) and "AUTHORITATIVE" or "—",
			(svc and svc.dns) and "AUTHORITATIVE" or "—"
		))

		if (selectedUser) then
			local found = nil

			for _, user in ipairs(directory.users or {}) do
				if (user.username == selectedUser.username) then
					found = user
					break
				end
			end

			selectedUser = found
		end

		RebuildLeft(directory)
		RebuildRight(directory)
	end)

	if (ix.cs.actions) then
		ix.cs.actions.DomainDirectory()
	end
end

function PANEL:BuildCmdUI(content, win)
	local lines = {}
	local cwd = "/"
	local CMD_FG = Color(255, 255, 255)
	local CMD_BG = Color(0, 0, 0)

	-- Iconic DOS / cmd look: black field, white glyphs.
	content.Paint = function(_, w, h)
		surface.SetDrawColor(CMD_BG)
		surface.DrawRect(0, 0, w, h)
	end

	local function ResolvePath(rel)
		rel = tostring(rel or "")

		if (rel == "" or rel == ".") then
			return cwd
		end

		if (string.StartWith(rel, "/") or string.StartWith(rel, "\\")) then
			rel = string.gsub(rel, "\\", "/")
			rel = string.gsub(rel, "/+", "/")
			if (#rel > 1 and string.EndsWith(rel, "/")) then
				rel = string.sub(rel, 1, -2)
			end
			return rel
		end

		if (rel == "..") then
			if (cwd == "/") then return "/" end
			local trimmed = string.gsub(cwd, "/+$", "")
			local slash = string.find(string.reverse(trimmed), "/", 1, true)
			if (!slash) then return "/" end
			local parent = string.sub(trimmed, 1, #trimmed - slash)
			return parent == "" and "/" or parent
		end

		local joined = (cwd == "/" and "/" or (cwd .. "/")) .. rel
		joined = string.gsub(joined, "\\", "/")
		joined = string.gsub(joined, "/+", "/")
		if (#joined > 1 and string.EndsWith(joined, "/")) then
			joined = string.sub(joined, 1, -2)
		end
		return joined
	end

	local output = content:Add("RichText")
	output:Dock(FILL)
	output:DockMargin(4, 4, 4, 2)
	output:SetVerticalScrollbarEnabled(true)
	output:SetPaintBackgroundEnabled(false)
	output.Paint = function(_, w, h)
		surface.SetDrawColor(CMD_BG)
		surface.DrawRect(0, 0, w, h)
	end
	output.PerformLayout = function(s)
		if (s.SetFontInternal) then
			s:SetFontInternal("ixCSBody")
		end
		if (s.SetFGColor) then
			s:SetFGColor(CMD_FG)
		end
	end

	if (output.InsertColorChange) then
		output:InsertColorChange(CMD_FG.r, CMD_FG.g, CMD_FG.b, 255)
	end

	local function WriteLine(text)
		lines[#lines + 1] = text

		if (output.AppendText) then
			if (output.InsertColorChange) then
				output:InsertColorChange(CMD_FG.r, CMD_FG.g, CMD_FG.b, 255)
			end
			output:AppendText(tostring(text) .. "\n")
		end
	end

	local function AwaitCmd(kind, fn)
		self:RegisterCmdListener(kind, function(_, payload)
			if (IsValid(output)) then
				fn(payload or {})
			end
		end)
	end

	local host = (self.session and self.session.hostname) or "DS"
	local user = self.session and self.session.loggedIn and self.session.loggedIn.username or "user"
	local elevated = win.elevated == true or (self.session and self.session.loggedIn and self.session.loggedIn.elevated)

	WriteLine("Drei-Sterne Command Prompt [Version 1.1]")
	WriteLine(elevated and "(Administrator)" or "(limited)")
	WriteLine("Type HELP for a list of commands.")
	WriteLine("")

	local inputRow = content:Add("DPanel")
	inputRow:Dock(BOTTOM)
	inputRow:SetTall(28)
	inputRow:DockMargin(4, 0, 4, 4)
	inputRow.Paint = function(_, w, h)
		surface.SetDrawColor(CMD_BG)
		surface.DrawRect(0, 0, w, h)
	end

	local prompt = inputRow:Add("DLabel")
	prompt:Dock(LEFT)
	prompt:SetWide(120)
	prompt:SetFont("ixCSSmall")
	prompt:SetTextColor(CMD_FG)
	prompt:SetContentAlignment(4)
	prompt:DockMargin(4, 0, 4, 0)

	local function RefreshPrompt()
		host = (self.session and self.session.hostname) or host
		prompt:SetText(string.format("%s:%s>", host, cwd))
		surface.SetFont("ixCSSmall")
		prompt:SetWide(select(1, surface.GetTextSize(prompt:GetText())) + 12)
	end

	RefreshPrompt()

	local entry = inputRow:Add("DTextEntry")
	entry:Dock(FILL)
	entry:SetFont("ixCSSmall")
	entry:SetTextColor(CMD_FG)
	entry:SetCursorColor(CMD_FG)
	entry:SetHighlightColor(Color(80, 80, 80))
	entry:SetPaintBackground(false)
	entry:RequestFocus()

	local function RunCommand(raw)
		raw = string.Trim(tostring(raw or ""))
		WriteLine(prompt:GetText() .. " " .. raw)

		if (raw == "") then
			return
		end

		local cmd, arg = string.match(raw, "^(%S+)%s*(.*)$")
		cmd = string.lower(cmd or "")
		arg = string.Trim(arg or "")

		-- Two-word commands: net user, net localgroup
		local cmd2

		if (cmd == "net") then
			local sub, rest = string.match(arg, "^(%S+)%s*(.*)$")
			cmd2 = string.lower(sub or "")
			arg = string.Trim(rest or "")
		end

		local helpTopics = {
			help = {
				"Lists commands, or explains one command.",
				"HELP",
				"HELP <command>",
				"<command> /?"
			},
			cls = {"Clears the console screen.", "CLS", "CLEAR"},
			clear = {"Clears the console screen.", "CLS", "CLEAR"},
			hostname = {"Prints this computer's hostname.", "HOSTNAME"},
			whoami = {"Shows the signed-in user, domain, role, and elevation.", "WHOAMI"},
			ver = {"Displays the Drei-Sterne-OS version.", "VER"},
			date = {"Shows the current Signalis / Heimat calendar date.", "DATE"},
			time = {"Shows Heimat Standard Time (MHST/NHST or HST).", "TIME"},
			set = {"Lists environment-style variables for this session.", "SET"},
			systeminfo = {"Prints a system summary (name, domain, MAC, storage).", "SYSTEMINFO"},
			vol = {"Shows used / free space on the machine volume.", "VOL"},
			echo = {"Writes text back to the console.", "ECHO [message]"},
			cd = {"Prints or changes the current directory.", "CD", "CD <path>", "CD ..", "CHDIR <path>"},
			chdir = {"Prints or changes the current directory.", "CD", "CD <path>", "CHDIR <path>"},
			dir = {"Lists files and folders in a directory.", "DIR", "DIR <path>"},
			tree = {"Shows a folder tree (limited depth).", "TREE", "TREE <path>"},
			type = {"Displays the contents of a text file.", "TYPE <file>", "CAT <file>"},
			cat = {"Displays the contents of a text file.", "TYPE <file>", "CAT <file>"},
			mkdir = {"Creates a directory (and parents if needed).", "MKDIR <path>", "MD <path>"},
			md = {"Creates a directory (and parents if needed).", "MKDIR <path>", "MD <path>"},
			del = {"Deletes a file or folder tree. Protected system paths are blocked.", "DEL <path>", "ERASE <path>", "RD <path>", "RMDIR <path>"},
			erase = {"Deletes a file or folder tree.", "DEL <path>", "ERASE <path>"},
			rd = {"Deletes a file or folder tree.", "RD <path>", "RMDIR <path>", "DEL <path>"},
			rmdir = {"Deletes a file or folder tree.", "RMDIR <path>", "DEL <path>"},
			ipconfig = {"Shows wireless adapter addressing (IP, gateway, DNS, MAC).", "IPCONFIG"},
			getmac = {"Shows the adapter physical address (MAC).", "GETMAC"},
			ping = {
				"Tests whether a host is reachable on this terminal's network model.",
				"PING <address>",
				"PING localhost",
				"PING gateway",
				"PING <hostname>"
			},
			tasklist = {"Lists open application windows on this desktop.", "TASKLIST"},
			taskkill = {"Closes an open window by program id or title substring.", "TASKKILL <programId|title>", "TASKKILL /IM notepad"},
			start = {"Launches a registered program by id or name.", "START <program>", "START  (lists programs)"},
			net = {
				"Network / account utilities.",
				"NET USER              List accounts (domain listing may require elevation)",
				"NET USER <name>       Show one account",
				"NET LOCALGROUP        List role presets / permissions",
				"NET GROUP             Same as LOCALGROUP"
			},
			logoff = {"Signs out of this computer session.", "LOGOFF", "LOGOUT"},
			logout = {"Signs out of this computer session.", "LOGOFF", "LOGOUT"},
			exit = {"Closes this Command Prompt window.", "EXIT"}
		}

		local function PrintHelpTopic(topic)
			topic = string.lower(tostring(topic or ""))
			topic = string.gsub(topic, "%.exe$", "")

			-- Allow "help net user"
			if (string.StartWith(topic, "net ")) then
				topic = "net"
			end

			local info = helpTopics[topic]

			if (!info) then
				WriteLine("This command is not supported by the help utility.")
				WriteLine("Type HELP for a list of supported commands.")
				return
			end

			WriteLine(string.upper(topic))
			WriteLine(info[1] or "")

			if (#info > 1) then
				WriteLine("")
				WriteLine("Syntax:")

				for i = 2, #info do
					WriteLine("  " .. info[i])
				end
			end
		end

		-- Support: HELP, HELP ping, ping /?
		if ((cmd == "help" or cmd == "/?") and arg != "") then
			PrintHelpTopic(arg)
		elseif (arg == "/?" or arg == "-?" or arg == "--help") then
			PrintHelpTopic(cmd == "net" and ("net " .. (cmd2 or "")) or cmd)
		elseif (cmd == "help" or cmd == "/?") then
			WriteLine("For more information on a specific command, type HELP command-name")
			WriteLine("")
			WriteLine("CLS / CLEAR     Clear screen")
			WriteLine("HELP            List commands / explain one")
			WriteLine("HOSTNAME        Show computer name")
			WriteLine("WHOAMI          Show signed-in identity")
			WriteLine("VER             OS version")
			WriteLine("DATE / TIME     Heimat / Signalis clock")
			WriteLine("SET             Show environment variables")
			WriteLine("SYSTEMINFO      System summary")
			WriteLine("VOL             Disk volume usage")
			WriteLine("ECHO            Print text")
			WriteLine("CD / CHDIR      Print or change directory")
			WriteLine("DIR             List directory")
			WriteLine("TREE            Directory tree")
			WriteLine("TYPE            Display a text file")
			WriteLine("MKDIR / MD      Create directory")
			WriteLine("DEL / ERASE     Delete file or folder")
			WriteLine("IPCONFIG        Adapter / address summary")
			WriteLine("GETMAC          Physical address (MAC)")
			WriteLine("PING            Test reachability")
			WriteLine("TASKLIST        List open windows")
			WriteLine("TASKKILL        Close a window by title")
			WriteLine("START           Launch a program (id or name)")
			WriteLine("NET USER        List accounts")
			WriteLine("LOGOFF          Sign out")
			WriteLine("EXIT            Close this window")
		elseif (cmd == "cls" or cmd == "clear") then
			if (output.SetText) then output:SetText("") end
			lines = {}
			if (output.InsertColorChange) then
				output:InsertColorChange(200, 220, 180, 255)
			end
		elseif (cmd == "hostname") then
			WriteLine(host)
		elseif (cmd == "whoami") then
			local login = self.session and self.session.loggedIn or {}
			WriteLine(string.format("%s\\%s", login.domainName or host, login.username or user))
			WriteLine(string.format("role=%s  admin=%s  elevated=%s",
				tostring(login.roleName or login.roleId or "?"),
				tostring(login.isAdmin == true),
				tostring(elevated == true)
			))
		elseif (cmd == "ver") then
			WriteLine("Drei-Sterne-OS [Version 1.1]")
			WriteLine("(C) Nation terminal software — Drei-Sterne Command Processor")
		elseif (cmd == "date") then
			local dateStr = (ix.date and ix.date.GetFormatted and ix.date.GetFormatted("%A, %B %d, %Y")) or "?"
			WriteLine("The current date is: " .. dateStr)
		elseif (cmd == "time") then
			local timeStr = (ix.date and ix.date.GetHeimatTimeString and ix.date.GetHeimatTimeString()) or "?"
			WriteLine("The current time is: " .. timeStr)
		elseif (cmd == "set") then
			local login = self.session and self.session.loggedIn or {}
			local netInfo = self.session and self.session.net or {}
			WriteLine("COMPUTERNAME=" .. host)
			WriteLine("USERNAME=" .. tostring(login.username or user))
			WriteLine("USERDOMAIN=" .. tostring(login.domainName or host))
			WriteLine("USERROLE=" .. tostring(login.roleName or login.roleId or "user"))
			WriteLine("HOMEDRIVE=/")
			WriteLine("HOMEPATH=/Documents")
			WriteLine("OS=Drei-Sterne-OS")
			WriteLine("PROCESSOR=AEON-TERMINAL")
			if (netInfo.localAddress or netInfo.address) then
				WriteLine("IPADDRESS=" .. tostring(netInfo.localAddress or netInfo.address))
			end
		elseif (cmd == "systeminfo") then
			local login = self.session and self.session.loggedIn or {}
			local netInfo = self.session and self.session.net or {}
			local setup = self.session and self.session.setup or {}
			local storage = self.session and self.session.storage or {}
			WriteLine("Host Name:                 " .. host)
			WriteLine("OS Name:                   Drei-Sterne-OS")
			WriteLine("OS Version:                1.1")
			WriteLine("System Type:               AEON terminal")
			WriteLine("Registered Owner:          " .. tostring(login.username or user))
			WriteLine("Domain:                    " .. tostring(setup.domainName or "WORKGROUP"))
			WriteLine("Logon Server:              " .. tostring(setup.mode == "domain" and setup.domainName or host))
			WriteLine("Network Card:              Wireless LAN")
			WriteLine("Physical Address:          " .. tostring(netInfo.mac or "—"))
			WriteLine("IP Address:                " .. tostring(netInfo.localAddress or netInfo.address or "0.0.0.0"))
			WriteLine("Total Physical Storage:    " .. (ix.cs.FormatBytes and ix.cs.FormatBytes(storage.capacity or 0) or tostring(storage.capacity or 0)))
			WriteLine("Used Storage:              " .. (ix.cs.FormatBytes and ix.cs.FormatBytes(storage.used or 0) or tostring(storage.used or 0)))
		elseif (cmd == "vol") then
			local storage = self.session and self.session.storage or {}
			local cap = tonumber(storage.capacity) or 0
			local used = tonumber(storage.used) or 0
			WriteLine("Volume in drive / is DREI-STERNE")
			WriteLine("Volume Serial Number is CS-" .. string.upper(string.sub(tostring(self.session and self.session.machineId or "0000"), -4)))
			WriteLine(string.format("  %s total", ix.cs.FormatBytes and ix.cs.FormatBytes(cap) or cap))
			WriteLine(string.format("  %s used", ix.cs.FormatBytes and ix.cs.FormatBytes(used) or used))
			WriteLine(string.format("  %s free", ix.cs.FormatBytes and ix.cs.FormatBytes(math.max(0, cap - used)) or math.max(0, cap - used)))
		elseif (cmd == "echo") then
			WriteLine(arg)
		elseif (cmd == "getmac") then
			local netInfo = self.session and self.session.net or {}
			WriteLine("Physical Address    Transport Name")
			WriteLine(string.format("%-20s Wireless LAN", tostring(netInfo.mac or "—")))
		elseif (cmd == "ipconfig") then
			local netInfo = self.session and self.session.net or {}
			WriteLine("")
			WriteLine("Wireless LAN adapter Local Area Connection:")
			WriteLine("")
			WriteLine("   Connection-specific DNS Suffix  . :")
			WriteLine("   Physical Address. . . . . . . . . : " .. tostring(netInfo.mac or "—"))
			WriteLine("   DHCP Enabled. . . . . . . . . . . : " .. ((netInfo.dhcp and "Yes") or "No"))
			WriteLine("   IPv4 Address. . . . . . . . . . . : " .. tostring(netInfo.localAddress or netInfo.address or "0.0.0.0"))
			WriteLine("   Subnet Mask . . . . . . . . . . . : 255.255.255.0")
			WriteLine("   Default Gateway . . . . . . . . . : " .. tostring(netInfo.gateway or ""))
			WriteLine("   DNS Servers . . . . . . . . . . . : " .. tostring(netInfo.dns or ""))
			if (netInfo.dnsNation) then
				WriteLine("   Nation DNS (BNCD relay). . . . . : " .. tostring(netInfo.dnsNation) .. " via " .. tostring(netInfo.uplink or "BNCD"))
			end
			if (netInfo.globalAddress) then
				WriteLine("   Global Address . . . . . . . . . : " .. tostring(netInfo.globalAddress))
			end
			WriteLine("   Loopback. . . . . . . . . . . . . : " .. tostring(netInfo.loopback or "127.0.0.1"))
		elseif (cmd == "ping") then
			if (arg == "") then
				WriteLine("Usage: ping <address|hostname|gateway|localhost>")
			else
				WriteLine(string.format("Pinging %s with 32 bytes of data:", arg))
				AwaitCmd("ping", function(payload)
					if (!payload.ok) then
						WriteLine("Ping request could not find host " .. tostring(payload.target or arg))
						WriteLine(tostring(payload.error or "Unreachable."))
						return
					end

					for _, reply in ipairs(payload.replies or {}) do
						WriteLine(string.format("Reply from %s: bytes=%d time=%dms TTL=64",
							tostring(payload.target), reply.bytes or 32, reply.timeMs or 1))
					end

					WriteLine("")
					WriteLine(string.format("Ping statistics for %s:", tostring(payload.target)))
					WriteLine("    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)")
				end)
				ix.cs.actions.CmdPing(arg)
			end
		elseif (cmd == "cd" or cmd == "chdir") then
			if (arg == "" or arg == ".") then
				WriteLine(cwd)
			else
				cwd = ResolvePath(arg)
				RefreshPrompt()
			end
		elseif (cmd == "dir") then
			local at = (arg != "" and ResolvePath(arg)) or cwd
			WriteLine("Directory of " .. at)
			self:RegisterFsListener(at, function(_, entries)
				if (!IsValid(output)) then return end
				if (!entries or #entries == 0) then
					WriteLine("  (empty)")
					return
				end
				for _, e in ipairs(entries) do
					WriteLine(string.format("  %-6s %s", e.kind == "dir" and "<DIR>" or "", e.name))
				end
			end)
			ix.cs.actions.ListFs(at)
		elseif (cmd == "tree") then
			local at = (arg != "" and ResolvePath(arg)) or cwd
			AwaitCmd("tree", function(payload)
				for _, line in ipairs(payload.lines or {}) do
					WriteLine(line)
				end
			end)
			ix.cs.actions.CmdTree(at)
		elseif (cmd == "type" or cmd == "cat") then
			if (arg == "") then
				WriteLine("Usage: type <file>")
			else
				local path = ResolvePath(arg)
				AwaitCmd("type", function(payload)
					if (!payload.ok) then
						WriteLine("The system cannot find the file specified.")
						WriteLine(tostring(payload.error or ""))
						return
					end

					local body = tostring(payload.text or "")

					if (body == "") then
						return
					end

					for line in string.gmatch(body .. "\n", "(.-)\n") do
						WriteLine(line)
					end
				end)
				ix.cs.actions.CmdType(path)
			end
		elseif (cmd == "mkdir" or cmd == "md") then
			if (arg == "") then
				WriteLine("Usage: mkdir <path>")
			else
				local path = ResolvePath(arg)
				AwaitCmd("mkdir", function(payload)
					if (payload.ok) then
						WriteLine("Directory created: " .. tostring(payload.path))
					else
						WriteLine("A subdirectory or file already exists, or access denied.")
						WriteLine(tostring(payload.error or ""))
					end
				end)
				ix.cs.actions.CmdMkdir(path)
			end
		elseif (cmd == "del" or cmd == "erase" or cmd == "rd" or cmd == "rmdir") then
			if (arg == "") then
				WriteLine("Usage: del <path>")
			else
				local path = ResolvePath(arg)
				AwaitCmd("del", function(payload)
					if (payload.ok) then
						WriteLine("Deleted: " .. tostring(payload.path))
					else
						WriteLine("Could not delete.")
						WriteLine(tostring(payload.error or ""))
					end
				end)
				ix.cs.actions.CmdDel(path)
			end
		elseif (cmd == "tasklist") then
			WriteLine(string.format("%-28s %s", "Image Name", "Window Title"))
			WriteLine(string.rep("=", 52))
			for _, w in ipairs((self.session and self.session.windows) or {}) do
				WriteLine(string.format("%-28s %s", tostring(w.programId) .. ".exe", tostring(w.title or w.programId)))
			end
		elseif (cmd == "taskkill") then
			local target = arg
			target = string.gsub(target, "^/im%s+", "")
			target = string.gsub(target, "%.exe$", "")
			target = string.lower(string.Trim(target))

			if (target == "") then
				WriteLine("Usage: taskkill <programId|title>")
			else
				local killed = false
				for _, w in ipairs((self.session and self.session.windows) or {}) do
					local id = string.lower(tostring(w.programId or ""))
					local title = string.lower(tostring(w.title or ""))
					if (id == target or string.find(title, target, 1, true)) then
						ix.cs.actions.CloseWindow(w.id)
						WriteLine("SUCCESS: Sent termination signal to \"" .. tostring(w.title or w.programId) .. "\".")
						killed = true
						break
					end
				end
				if (!killed) then
					WriteLine("ERROR: The process \"" .. target .. "\" not found.")
				end
			end
		elseif (cmd == "start") then
			if (arg == "") then
				WriteLine("Usage: start <program>")
				WriteLine("Programs:")
				for _, p in pairs(ix.cs.GetPrograms() or {}) do
					WriteLine("  " .. p.id .. "  (" .. tostring(p.name) .. ")")
				end
			else
				local want = string.lower(arg)
				want = string.gsub(want, "%.exe$", "")
				local found = ix.cs.GetProgram(want)

				if (!found) then
					for _, p in pairs(ix.cs.GetPrograms() or {}) do
						if (string.lower(p.name or "") == want or string.find(string.lower(p.name or ""), want, 1, true)) then
							found = p
							break
						end
					end
				end

				if (found) then
					ix.cs.actions.Launch(found.id)
					WriteLine("Starting " .. tostring(found.name or found.id) .. "...")
				else
					WriteLine("The system cannot find the program specified.")
				end
			end
		elseif (cmd == "net" and cmd2 == "user") then
			AwaitCmd("netuser", function(payload)
				if (!payload.ok) then
					WriteLine("Access denied.")
					return
				end

				WriteLine(string.format("User accounts for \\\\%s", tostring(payload.domainName or host)))
				WriteLine(string.rep("-", 40))
				for _, u in ipairs(payload.users or {}) do
					WriteLine(string.format("%-16s %s%s", u.username, u.roleName or u.roleId or "", u.isAdmin and " *" or ""))
				end
				if (payload.limited) then
					WriteLine("(limited listing — elevate for full directory)")
				end
				WriteLine("The command completed successfully.")
			end)
			ix.cs.actions.CmdNetUser(arg)
		elseif (cmd == "net" and (cmd2 == "localgroup" or cmd2 == "group")) then
			WriteLine("Aliases for \\\\" .. host)
			WriteLine(string.rep("-", 40))
			for _, role in ipairs((ix.cs.GetRoleList and ix.cs.GetRoleList()) or {}) do
				WriteLine(string.format("%-16s %s", role.name, table.concat(role.permissions or {}, ", ")))
			end
			WriteLine("The command completed successfully.")
		elseif (cmd == "logoff" or cmd == "logout") then
			WriteLine("Signing out...")
			self:RequestLogout()
		elseif (cmd == "exit") then
			if (win.id and ix.cs.actions) then
				ix.cs.actions.CloseWindow(win.id)
			end
		else
			WriteLine("'" .. cmd .. "' is not recognized as an internal or external command.")
			WriteLine("Type HELP for a list of supported commands.")
		end
	end

	entry.OnEnter = function(s)
		RunCommand(s:GetText())
		s:SetText("")
		s:RequestFocus()
	end
end

function PANEL:BuildExplorerUI(content, win)
	local C = ix.cs.theme.col
	local path = "Computer"
	local navigate

	local toolbar = content:Add("DPanel")
	toolbar:Dock(TOP)
	toolbar:SetTall(34)
	toolbar:DockMargin(4, 4, 4, 2)
	toolbar.Paint = function(_, w, h)
		surface.SetDrawColor(C.faceDark)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, true)
	end

	local pathLabel = toolbar:Add("DLabel")
	pathLabel:Dock(FILL)
	pathLabel:DockMargin(8, 0, 8, 0)
	pathLabel:SetFont("ixCSBody")
	pathLabel:SetTextColor(C.textDark)
	pathLabel:SetContentAlignment(4)
	pathLabel:SetText(path)

	local upBtn = toolbar:Add("DButton")
	upBtn:Dock(LEFT)
	upBtn:SetWide(56)
	upBtn:SetText("")
	upBtn.Paint = function(btn, w, h)
		surface.SetDrawColor(btn:IsHovered() and C.title or C.faceDark)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText("UP", "ixCSSmall", w * 0.5, h * 0.5, btn:IsHovered() and C.titleText or C.textDark, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local list = content:Add("DScrollPanel")
	list:Dock(FILL)
	list:DockMargin(4, 2, 4, 4)

	local function parentPath(p)
		if (p == "Computer" or p == "" or p == "/") then
			return "Computer"
		end

		local letter = string.match(p, "^([A-Za-z]):")

		if (letter and (p == letter .. ":" or p == letter .. ":/")) then
			return "Computer"
		end

		local trimmed = string.gsub(p, "/+$", "")
		local slash = string.find(string.reverse(trimmed), "/", 1, true)

		if (!slash) then
			return letter and (letter .. ":/") or "Computer"
		end

		local parent = string.sub(trimmed, 1, #trimmed - slash)

		if (letter and (parent == letter .. ":" or parent == "")) then
			return letter .. ":/"
		end

		return parent == "" and "Computer" or parent
	end

	local function firstLoadedFloppyLetter()
		local drives = self.session and self.session.drives

		if (!drives or !drives.slots) then
			return nil
		end

		for i = 1, tonumber(drives.count) or 1 do
			local slot = drives.slots[i]

			if (istable(slot) and slot.empty == false) then
				return slot.letter or "A"
			end
		end
	end

	local function fileNameOf(p)
		local name = string.match(tostring(p or ""), "([^/]+)$")
		return name or "file"
	end

	local function renderEntries(atPath, entries)
		path = atPath
		pathLabel:SetText(path)
		list:Clear()

		table.sort(entries or {}, function(a, b)
			local ka = (a.kind == "drive" and 0) or (a.kind == "dir" and 1) or 2
			local kb = (b.kind == "drive" and 0) or (b.kind == "dir" and 1) or 2

			if (ka != kb) then
				return ka < kb
			end

			return tostring(a.name) < tostring(b.name)
		end)

		if (!entries or #entries == 0) then
			local empty = list:Add("DLabel")
			empty:Dock(TOP)
			empty:DockMargin(8, 8, 8, 8)
			empty:SetFont("ixCSSmall")
			empty:SetTextColor(C.textDark)
			empty:SetText("(empty folder)")
			empty:SizeToContents()
			return
		end

		for _, entry in ipairs(entries) do
			local row = list:Add("DButton")
			row:Dock(TOP)
			row:DockMargin(2, 2, 2, 0)
			row:SetTall(30)
			row:SetText("")
			row.Paint = function(btn, w, h)
				if (btn:IsHovered()) then
					surface.SetDrawColor(C.title)
					surface.DrawRect(0, 0, w, h)
				end

				local col = btn:IsHovered() and C.titleText or C.textDark
				local glyph = "[FILE]"

				if (entry.kind == "drive") then
					glyph = entry.empty and "[FLOPPY]" or "[DISK]"
				elseif (entry.kind == "dir") then
					glyph = "[DIR]"
				elseif (entry.executable or entry.programId) then
					glyph = "[EXE]"
				end

				draw.SimpleText(glyph .. "  " .. tostring(entry.name), "ixCSMenu", 8, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			row.DoClick = function()
				if (entry.kind == "drive" or entry.kind == "dir") then
					if (entry.empty) then
						LocalPlayer():Notify("Drive is empty. Use the tray floppy button to insert a diskette.")
						return
					end

					navigate(entry.path)
				elseif (entry.programId and ix.cs.actions) then
					ix.cs.actions.Launch(entry.programId)
				else
					LocalPlayer():Notify("Open with: file handlers come next (" .. tostring(entry.name) .. ")")
				end
			end
			row.DoRightClick = function()
				if (entry.kind == "drive" or entry.kind == "dir" or entry.executable or entry.programId) then
					return
				end

				local floppy = firstLoadedFloppyLetter()
				local menu = DermaMenu()
				local onFloppy = isstring(path) and string.match(path, "^[A-Za-z]:") and string.upper(string.sub(path, 1, 1)) != "C"
				local src = entry.path
				local added = false

				if (floppy and !onFloppy) then
					menu:AddOption("Copy to " .. floppy .. ":", function()
						ix.cs.actions.CopyFs(src, floppy .. ":/" .. fileNameOf(src))
					end)
					added = true
				end

				if (onFloppy) then
					menu:AddOption("Copy to C:/Projects/", function()
						ix.cs.actions.CopyFs(src, "C:/Projects/" .. fileNameOf(src))
					end)
					added = true
				end

				if (added) then
					menu:Open()
				else
					menu:Remove()
					LocalPlayer():Notify(floppy and "Nothing to copy." or "Insert a diskette first (tray floppy button).")
				end
			end
		end
	end

	navigate = function(toPath)
		path = toPath or "Computer"
		pathLabel:SetText(path)

		self:RegisterFsListener(path, function(at, entries)
			if (IsValid(list)) then
				renderEntries(at, entries)
			end
		end)

		-- Also accept Computer root under either key the server may echo.
		if (path == "Computer") then
			self:RegisterFsListener("Computer", function(at, entries)
				if (IsValid(list)) then
					renderEntries(at, entries)
				end
			end)
		end

		ix.cs.actions.ListFs(path)
	end

	upBtn.DoClick = function()
		navigate(parentPath(path))
	end

	navigate("Computer")
end

function PANEL:BuildInstallerUI(content)
	local C = ix.cs.theme.col
	local scroll = content:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(4, 4, 4, 4)

	local header = scroll:Add("DLabel")
	header:Dock(TOP)
	header:DockMargin(4, 4, 4, 8)
	header:SetFont("ixCSBody")
	header:SetTextColor(C.textDark)
	header:SetWrap(true)
	header:SetAutoStretchVertical(true)
	header:SetText("Installed software, domain catalog packages, and packages on inserted diskettes.")

	local installedMap = {}

	for _, entry in ipairs((self.session and self.session.installed) or {}) do
		if (!entry.system) then
			installedMap[entry.id] = entry
		end
	end

	local media = (self.session and self.session.mediaPackages) or {}
	local catalog = (self.session and self.session.domainCatalog) or {}

	local function addRow(label, actionText, onClick)
		local row = scroll:Add("DButton")
		row:Dock(TOP)
		row:DockMargin(2, 2, 2, 0)
		row:SetTall(36)
		row:SetText("")
		row.Paint = function(btn, w, h)
			if (btn:IsHovered()) then
				surface.SetDrawColor(C.title)
				surface.DrawRect(0, 0, w, h)
			else
				surface.SetDrawColor(C.faceDark)
				surface.DrawRect(0, 0, w, h)
			end

			ix.cs.theme.DrawBevel(0, 0, w, h, false)
			local col = btn:IsHovered() and C.titleText or C.textDark
			draw.SimpleText(label, "ixCSMenu", 10, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(actionText, "ixCSSmall", w - 10, h * 0.5, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		row.DoClick = onClick
	end

	local section = scroll:Add("DLabel")
	section:Dock(TOP)
	section:DockMargin(4, 8, 4, 2)
	section:SetFont("ixCSTitle")
	section:SetTextColor(C.textDark)
	section:SetText("INSTALLED")
	section:SizeToContents()

	local anyInstalled = false

	for id, entry in pairs(installedMap) do
		anyInstalled = true
		local label = entry.name or id

		if (entry.updateAvailable) then
			label = label .. "  [UPDATE AVAILABLE]"
			addRow(label, "UPDATE", function()
				if (ix.cs.actions and ix.cs.actions.InstallFromDomain) then
					ix.cs.actions.InstallFromDomain(id)
				end
			end)
		else
			addRow(label, "REMOVE", function()
				if (ix.cs.actions) then
					ix.cs.actions.Uninstall(id)
				end
			end)
		end
	end

	if (!anyInstalled) then
		local empty = scroll:Add("DLabel")
		empty:Dock(TOP)
		empty:DockMargin(8, 2, 4, 2)
		empty:SetFont("ixCSSmall")
		empty:SetTextColor(C.textDark)
		empty:SetText("(none)")
		empty:SizeToContents()
	end

	if (#catalog > 0) then
		local sectionDom = scroll:Add("DLabel")
		sectionDom:Dock(TOP)
		sectionDom:DockMargin(4, 14, 4, 2)
		sectionDom:SetFont("ixCSTitle")
		sectionDom:SetTextColor(C.textDark)
		sectionDom:SetText("FROM DOMAIN")
		sectionDom:SizeToContents()

		for _, pkg in ipairs(catalog) do
			if (pkg.installed and !pkg.updateAvailable) then
				continue
			end

			local sizeLabel = ix.cs.FormatBytes and ix.cs.FormatBytes(pkg.size or 0) or ""
			local label = string.format("%s  (r%s, %s)", pkg.name or pkg.id, tostring(pkg.revision or 1), sizeLabel)
			local action = pkg.updateAvailable and "UPDATE" or "INSTALL"

			addRow(label, action, function()
				if (ix.cs.actions and ix.cs.actions.InstallFromDomain) then
					ix.cs.actions.InstallFromDomain(pkg.id)
				end
			end)
		end
	end

	local section2 = scroll:Add("DLabel")
	section2:Dock(TOP)
	section2:DockMargin(4, 14, 4, 2)
	section2:SetFont("ixCSTitle")
	section2:SetTextColor(C.textDark)
	section2:SetText("FROM MEDIA")
	section2:SizeToContents()

	local anyMedia = false

	for _, pkg in ipairs(media) do
		if (installedMap[pkg.id]) then
			continue
		end

		anyMedia = true
		local sizeLabel = ix.cs.FormatBytes and ix.cs.FormatBytes(pkg.size or 0) or ""
		local label = string.format("%s  (%s)", pkg.name or pkg.id, sizeLabel)

		if (pkg.prism) then
			label = string.format("%s  [PRISM EXE]%s  (%s)",
				pkg.name or pkg.id,
				pkg.author and ("  by " .. tostring(pkg.author)) or "",
				sizeLabel)
		end

		addRow(label, "INSTALL", function()
			if (ix.cs.actions) then
				ix.cs.actions.Install(pkg.id)
			end
		end)
	end

	if (!anyMedia) then
		local empty = scroll:Add("DLabel")
		empty:Dock(TOP)
		empty:DockMargin(8, 2, 4, 2)
		empty:SetFont("ixCSSmall")
		empty:SetTextColor(C.textDark)
		empty:SetWrap(true)
		empty:SetAutoStretchVertical(true)
		empty:SetText("No install media detected.")
	end
end

function PANEL:RebuildWindows()
	if (!IsValid(self.desktop)) then
		return
	end

	self.domainDirectoryListeners = {}
	self.cmdListeners = {}
	self.prismListeners = {}

	-- Remember live geometry / chrome state before wipe.
	for id, frame in pairs(self.windowPanels) do
		if (IsValid(frame)) then
			self:RememberWindowGeom(frame)
			self.windowUiState[id] = {
				minimized = frame.minimized == true,
				maximized = frame.maximized == true,
				restore = frame.restoreGeom
			}
			frame:Remove()
		end
	end

	self.windowPanels = {}

	local windows = self.session and self.session.windows or {}

	for i, win in ipairs(windows) do
		-- Parent to desktop (alongside iconLayer) so shortcuts stay clickable/draggable.
		local frame = self.desktop:Add("ixCSWindow")
		frame:SetZPos(100 + i)
		frame:SetWindowID(win.id)
		frame:SetTitleText(win.title or win.programId or "WINDOW")

		-- Prefer live cache → session fields (from DB) → programId cache → cascade default.
		local geom = self.windowGeom[win.id]
			or (win.w and {
				x = tonumber(win.x) or (48 + ((i - 1) % 2) * 420),
				y = tonumber(win.y) or (36 + math.floor((i - 1) / 2) * 40),
				w = tonumber(win.w) or 440,
				h = tonumber(win.h) or 320,
				maximized = win.maximized == true
			})
			or (win.programId and self.windowGeom["p:" .. win.programId])
			or nil
		local ui = self.windowUiState[win.id]
		local wantMax = (ui and ui.maximized) or (geom and geom.maximized) or win.maximized == true

		if (geom) then
			frame:SetSize(math.max(240, geom.w), math.max(180, geom.h))
			frame:SetPos(geom.x, geom.y)
			self.windowGeom[win.id] = geom

			if (win.programId) then
				self.windowGeom["p:" .. win.programId] = geom
			end
		else
			frame:SetSize(440, 320)
			frame:SetPos(48 + ((i - 1) % 2) * 420, 36 + math.floor((i - 1) / 2) * 40)
		end

		if (wantMax) then
			frame.maximized = true
			frame.restoreGeom = (ui and ui.restore) or (geom and {
				x = geom.x, y = geom.y, w = geom.w, h = geom.h
			}) or {x = frame.x, y = frame.y, w = frame:GetWide(), h = frame:GetTall()}
			frame:SetPos(0, 0)
			frame:SetSize(self.desktop:GetWide(), self.desktop:GetTall())
		end

		if (ui and ui.minimized) then
			frame.minimized = true
			frame:SetVisible(false)
		elseif (frame.FocusWindow) then
			frame:FocusWindow()
		else
			frame:MoveToFront()
		end

		self:FillProgramBody(frame:GetContent(), win)

		frame.OnClose = function()
			self:RememberWindowGeom(frame)
			-- Flush now — CloseWindow removes the id before a debounced save would land.
			self:FlushWindowLayouts()
			self.windowUiState[win.id] = nil

			if (ix.cs.actions) then
				ix.cs.actions.CloseWindow(win.id)
			end
		end

		frame.OnMinimize = function(f)
			f.minimized = true
			f:SetVisible(false)
			self.windowUiState[win.id] = self.windowUiState[win.id] or {}
			self.windowUiState[win.id].minimized = true
			self:RebuildTaskbar()
		end

		self.windowPanels[win.id] = frame
	end
end

function PANEL:LayoutTaskButtons()
	if (!IsValid(self.taskStrip)) then
		return
	end

	local x = 0
	local h = self.taskStrip:GetTall()
	local maxW = self.taskStrip:GetWide()

	for _, btn in ipairs(self.taskButtons) do
		if (IsValid(btn)) then
			-- Real XP: button grows with the window title (floor 90, no hard 150 cap).
			local bw = math.max(90, btn._labelW or 120)

			if (x + bw > maxW) then
				btn:SetVisible(false)
			else
				btn:SetVisible(true)
				btn:SetPos(x, 0)
				btn:SetSize(bw, h)
				x = x + bw + 4
			end
		end
	end
end

function PANEL:RebuildTaskbar()
	for _, btn in ipairs(self.taskButtons) do
		if (IsValid(btn)) then
			btn:Remove()
		end
	end

	self.taskButtons = {}

	if (!IsValid(self.taskStrip)) then
		return
	end

	local C = ix.cs.theme.col
	local windows = self.session and self.session.windows or {}

	for _, win in ipairs(windows) do
		local btn = self.taskStrip:Add("DButton")
		btn:SetText("")
		btn._winId = win.id
		btn._iconMat = ix.cs.theme.GetProgramIcon(win.programId)
		local label = string.upper(win.title or win.programId or "APP")
		surface.SetFont("ixCSSmall")
		-- Padding matches paint inset (icon + text breathing room).
		btn._labelW = select(1, surface.GetTextSize(label)) + (btn._iconMat and 44 or 28)
		btn.Paint = function(b, w, h)
			local frame = self.windowPanels[win.id]
			local minimized = IsValid(frame) and frame.minimized
			local active = IsValid(frame) and !minimized
			surface.SetDrawColor(b:IsHovered() and C.startHover or (active and C.faceDark or C.taskbar))
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, minimized)

			local textX = 10

			if (ix.cs.theme.DrawIconMaterial(b._iconMat, 6, (h - 16) * 0.5, 16, 16)) then
				textX = 26
			end

			draw.SimpleText(label, "ixCSSmall", textX, h * 0.5, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		btn.DoClick = function()
			local frame = self.windowPanels[win.id]

			if (!IsValid(frame)) then
				return
			end

			-- XP-style: visible window toggles minimize; minimized restores.
			if (frame:IsVisible() and !frame.minimized) then
				frame:OnMinimize()
			else
				frame:RestoreFromTaskbar()
				self.windowUiState[win.id] = self.windowUiState[win.id] or {}
				self.windowUiState[win.id].minimized = false
				self:RebuildTaskbar()
			end
		end

		self.taskButtons[#self.taskButtons + 1] = btn
	end

	self:LayoutTaskButtons()
end

function PANEL:CloseStartMenu()
	if (IsValid(self.startMenu)) then
		self.startMenu:Remove()
	end

	self.startMenu = nil
end

function PANEL:ToggleStartMenu()
	if (IsValid(self.startMenu)) then
		self:CloseStartMenu()
		return
	end

	if (!self:IsUnlocked()) then
		return
	end

	local C = ix.cs.theme.col
	-- Parent to chrome (not desktop) and sit above iconLayer/windows — otherwise
	-- the FILL iconLayer (ZPos 1) / window ZPos 100+ steal hover and clicks.
	local menu = self.chrome:Add("DScrollPanel")
	local deskX, deskY = self.desktop:GetPos()
	local deskH = self.desktop:GetTall()
	menu:SetSize(300, math.min(400, deskH - 8))
	menu:SetPos(deskX + 8, deskY + math.max(0, deskH - menu:GetTall() - 4))
	menu:SetZPos(400)
	menu:SetMouseInputEnabled(true)
	menu:MoveToFront()
	menu.Paint = function(_, w, h)
		surface.SetDrawColor(C.face)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.border)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		ix.cs.theme.DrawBevel(1, 1, w - 2, h - 2, false)

		surface.SetDrawColor(C.title)
		surface.DrawRect(2, 2, w - 4, 28)

		local user = self.session.loggedIn and self.session.loggedIn.username or ""
		draw.SimpleText("DREI-STERNE-OS  ·  " .. string.upper(user), "ixCSTitle", 10, 16, C.titleText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	local canvas = menu:GetCanvas()
	canvas:DockPadding(4, 34, 4, 4)

	local installedMap = {}
	local entries = {}

	for _, entry in ipairs((self.session and self.session.installed) or {}) do
		if (entry.system) then
			entries[#entries + 1] = entry
		else
			installedMap[entry.id] = true
			entries[#entries + 1] = entry
		end
	end

	-- System tools always listed even if not in installedMeta yet.
	for _, prog in pairs(ix.cs.GetPrograms()) do
		if (prog.system) then
			local found = false

			for _, e in ipairs(entries) do
				if (e.id == prog.id) then
					found = true
					break
				end
			end

			if (!found) then
				entries[#entries + 1] = {
					id = prog.id,
					name = prog.name,
					system = true
				}
			end
		end
	end

	table.sort(entries, function(a, b)
		if (a.system != b.system) then
			return a.system and !b.system
		end

		return tostring(a.name) < tostring(b.name)
	end)

	for _, entry in ipairs(entries) do
		-- Only launchable: system tools + actually installed apps.
		if (!entry.system and !installedMap[entry.id]) then
			continue
		end

		local row = menu:Add("DButton")
		row:Dock(TOP)
		row:DockMargin(2, 2, 2, 0)
		row:SetTall(38)
		row:SetText("")
		row._iconMat = ix.cs.theme.GetProgramIcon(entry.id)
		row.Paint = function(btn, w, h)
			if (btn:IsHovered()) then
				surface.SetDrawColor(C.title)
				surface.DrawRect(0, 0, w, h)
			end

			local col = btn:IsHovered() and C.titleText or C.textDark
			local suffix = entry.system and "  [sys]" or ""
			local textX = 10

			if (entry.serviceArmed) then
				suffix = suffix .. "  [svc]"
			end

			if (ix.cs.theme.DrawIconMaterial(btn._iconMat, 8, (h - 22) * 0.5, 22, 22)) then
				textX = 36
			end

			draw.SimpleText((entry.name or entry.id) .. suffix, "ixCSMenu", textX, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		row.DoClick = function()
			if (ix.cs.actions) then
				ix.cs.actions.Launch(entry.id)
			end

			self:CloseStartMenu()
		end
		row.DoRightClick = function()
			if (!ix.cs.actions or entry.system or !installedMap[entry.id]) then
				return
			end

			-- Keep Start open while the context menu is used (real XP behavior).
			local ctx = DermaMenu()
			self:OpenPrismServiceMenu(ctx, entry.id)
			ctx:AddSpacer()
			ctx:AddOption("Uninstall", function()
				ix.cs.actions.Uninstall(entry.id)
				self:CloseStartMenu()
			end)
			ctx:Open()
		end
	end

	local spacer = menu:Add("DPanel")
	spacer:Dock(TOP)
	spacer:SetTall(10)
	spacer:SetPaintBackground(false)

	local logoff = menu:Add("DButton")
	logoff:Dock(TOP)
	logoff:DockMargin(2, 2, 2, 2)
	logoff:SetTall(38)
	logoff:SetText("")
	logoff.Paint = function(btn, w, h)
		surface.SetDrawColor(btn:IsHovered() and C.startHover or C.startFace)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText("Log Off", "ixCSMenu", 10, h * 0.5, C.titleText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	logoff.DoClick = function()
		self:RequestLogout()
	end

	self.startMenu = menu
end

function PANEL:OnRemove()
	self:PersistGeom()
	self:FlushWindowLayouts()
	self:CloseCrtFullscreen()
	self:CloseVolumePopup()
	self._logoutBusy = nil
	self._crtSprites = nil -- drop client sprite cache with the session (no cross-machine leak)

	if (IsValid(self._loadScreen)) then
		self._loadScreen:Remove()
	end

	if (ix.cs.shell and ix.cs.shell.frame == self) then
		ix.cs.shell.frame = nil
		net.Start("ixCSCloseDesktop")
		net.SendToServer()
		ix.cs.shell.session = nil
		ix.cs.shell.entity = nil
	end
end

vgui.Register("ixCSDesktop", PANEL, "DFrame")
