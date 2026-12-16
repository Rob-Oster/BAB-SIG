local PANEL = {}

function PANEL:Init()
	self.theme = TELEDOOR_UI.Theme()
	self.scale = TELEDOOR_UI.Scale()
	local sc = self.scale
	local th = self.theme

	-- Tall enough for title band + label + field + gap + button; short frames collapse DockMargins and stack controls flush.
	local minH = math.ceil((54 + 36 + 8 + 40 + 18 + 12 + 38 + 18) * sc)
	self:SetSize(
		math.min(440 * sc, ScrW() * 0.85),
		math.min(math.max(268 * sc, minH), ScrH() * 0.5)
	)
	self:SetTitle("")
	self:ShowCloseButton(true)
	self:SetDraggable(true)
	self:SetSizable(false)
	self:SetPaintShadow(true)

	self.lbl = self:Add("DLabel")
	self.lbl:SetText("Enter password.")
	self.lbl:SetFont(th.fontSmall or "ixSmallFont")
	self.lbl:SetTextColor(th.listText or color_white)
	self.lbl:Dock(TOP)
	self.lbl:SetTall(math.ceil(36 * sc))
	self.lbl:DockMargin(math.ceil(18 * sc), math.ceil(54 * sc), math.ceil(18 * sc), math.ceil(8 * sc))
	self.lbl:SetWrap(true)

	-- Order: label → field → spacer → button. Spacer reserves real pixels (margins alone get crushed if the frame is too short).
	self.entry = self:Add("DTextEntry")
	self.entry:Dock(TOP)
	self.entry:SetTall(math.ceil(40 * sc))
	self.entry:DockMargin(math.ceil(18 * sc), 0, math.ceil(18 * sc), 0)
	self.entry:SetFont(th.fontSmall or "ixSmallFont")
	TELEDOOR_UI.StyleTextEntry(self.entry, th, sc)

	self.entryGap = self:Add("Panel")
	self.entryGap:Dock(TOP)
	self.entryGap:SetTall(math.ceil(18 * sc))
	self.entryGap:DockMargin(math.ceil(18 * sc), 0, math.ceil(18 * sc), 0)
	self.entryGap.Paint = function() end

	self.btn = self:Add("DButton")
	self.btn:SetText("Submit")
	self.btn:Dock(BOTTOM)
	self.btn:SetTall(math.ceil(38 * sc))
	self.btn:DockMargin(math.ceil(18 * sc), math.ceil(12 * sc), math.ceil(18 * sc), math.ceil(18 * sc))
	TELEDOOR_UI.StyleButton(self.btn, th, sc, "primary")
	self.btn.DoClick = function()
		self:Submit()
	end

	self.Paint = function(s, w, h)
		s.theme = TELEDOOR_UI.Theme()
		TELEDOOR_UI.PaintFrame(s, w, h, "TeleDoor — Access", s.theme, s.scale, 48)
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

function PANEL:SetContext(entrance, dest, bDestPwd, destTeleId)
	self.Entrance = entrance
	self.Dest = dest
	self.DestPwd = bDestPwd
	self.DestTeleId = destTeleId or ""
	if bDestPwd then
		self.lbl:SetText("This destination requires a password.")
	else
		local noun = ""
		if IsValid(entrance) then noun = entrance:GetTDNoun() or "" end
		noun = string.Trim(noun)
		if noun == "" then noun = "door" end
		self.lbl:SetText("Enter the password for this " .. string.lower(noun) .. ".")
	end
	self.entry:SetText("")
	self.entry:RequestFocus()
end

function PANEL:Submit()
	local pwd = self.entry:GetValue() or ""
	if not IsValid(self.Entrance) then self:Remove() return end
	net.Start("ixTeleDoor_PasswordSubmit")
		net.WriteEntity(self.Entrance)
		net.WriteEntity(IsValid(self.Dest) and self.Dest or self.Entrance)
		net.WriteBool(self.DestPwd and true or false)
		net.WriteString(string.sub(self.DestTeleId or "", 1, TELEDOOR.MAX_STR or 512))
		net.WriteString(pwd)
	net.SendToServer()
	self:Remove()
end

function PANEL:OnClose()
end

vgui.Register("ixTeleDoorPassword", PANEL, "DFrame")

net.Receive("ixTeleDoor_PasswordOpen", function()
	local entrance = net.ReadEntity()
	local dest = net.ReadEntity()
	local bDest = net.ReadBool()
	local destTeleId = net.ReadString()
	if not IsValid(entrance) then return end
	local f = vgui.Create("ixTeleDoorPassword")
	f:Center()
	f:SetContext(entrance, dest, bDest, destTeleId)
	f:MakePopup()
end)
