--[[
	User Account Control prompt for elevated programs / software changes.
]]

local PANEL = {}

function PANEL:Init()
	ix.cs.theme.EnsureFonts()

	self:SetSize(420, 280)
	self:SetTitle("")
	self:ShowCloseButton(false)
	self:SetDraggable(true)
	self:SetBackgroundBlur(true)
	self:MakePopup()

	self.programId = nil
	self.purpose = "launch"
	self.authMode = "standalone"
	self.domainName = ""

	self.chrome = self:Add("DPanel")
	self.chrome:Dock(FILL)
	self.chrome:DockPadding(12, 40, 12, 12)
	self.chrome.Paint = function(_, w, h)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.border)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.face)
		surface.DrawRect(2, 2, w - 4, h - 4)
		ix.cs.theme.DrawBevel(2, 2, w - 4, h - 4, false)

		surface.SetDrawColor(C.title)
		surface.DrawRect(4, 4, w - 8, 28)
		draw.SimpleText("USER ACCOUNT CONTROL", "ixCSTitle", w * 0.5, 18, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	self.tip = self.chrome:Add("DLabel")
	self.tip:Dock(TOP)
	self.tip:SetFont("ixCSSmall")
	self.tip:SetTextColor(ix.cs.theme.col.textDark)
	self.tip:SetWrap(true)
	self.tip:SetAutoStretchVertical(true)
	self.tip:DockMargin(0, 0, 0, 8)

	self.user = self.chrome:Add("DTextEntry")
	self.user:Dock(TOP)
	self.user:DockMargin(0, 0, 0, 6)
	self.user:SetTall(28)
	self.user:SetFont("ixCSBody")
	self.user:SetPlaceholderText("Administrator username")

	self.pass = self.chrome:Add("DTextEntry")
	self.pass:Dock(TOP)
	self.pass:DockMargin(0, 0, 0, 10)
	self.pass:SetTall(28)
	self.pass:SetFont("ixCSBody")
	self.pass:SetPlaceholderText("Administrator password")
	if (self.pass.SetPassword) then
		self.pass:SetPassword(true)
	end

	self.err = self.chrome:Add("DLabel")
	self.err:Dock(TOP)
	self.err:SetFont("ixCSSmall")
	self.err:SetTextColor(ix.cs.theme.col.accent)
	self.err:SetText("")
	self.err:SetWrap(true)
	self.err:SetAutoStretchVertical(true)

	local row = self.chrome:Add("DPanel")
	row:Dock(BOTTOM)
	row:SetTall(34)
	row:SetPaintBackground(false)

	local function StyleBtn(btn, label, hover)
		btn:SetText("")
		btn.Paint = function(s, w, h)
			local C = ix.cs.theme.col
			surface.SetDrawColor(s:IsHovered() and (hover or C.startHover) or C.startFace)
			surface.DrawRect(0, 0, w, h)
			ix.cs.theme.DrawBevel(0, 0, w, h, false)
			draw.SimpleText(label, "ixCSMenu", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	self.cancel = row:Add("DButton")
	self.cancel:Dock(RIGHT)
	self.cancel:SetWide(100)
	StyleBtn(self.cancel, "CANCEL", Color(90, 90, 100))
	self.cancel.DoClick = function()
		self:Close()
	end

	self.ok = row:Add("DButton")
	self.ok:Dock(RIGHT)
	self.ok:DockMargin(0, 0, 8, 0)
	self.ok:SetWide(120)
	StyleBtn(self.ok, "ALLOW")
	self.ok.DoClick = function()
		if (!self.programId and self.purpose == "launch") then
			return
		end

		ix.cs.actions.ElevateLaunch(self.programId, self.user:GetText(), self.pass:GetText(), self.purpose)
		self:Close()
	end

	self.pass.OnEnter = function()
		self.ok:DoClick()
	end
end

function PANEL:SetRequest(programId, programName, authMode, domainName, purpose)
	self.programId = programId
	self.purpose = purpose or "launch"
	self.authMode = authMode or "standalone"
	self.domainName = domainName or ""

	local who = "a local administrator"

	if (self.authMode == "domain") then
		who = "a domain administrator"
		if (self.domainName != "") then
			who = "a domain administrator of " .. self.domainName
		end
	end

	local verb = "continue"

	if (self.purpose == "install") then
		verb = "install software for all users on this machine"
	elseif (self.purpose == "domain_install") then
		verb = "install software from the domain catalog"
	elseif (self.purpose == "uninstall") then
		verb = "uninstall software from this machine"
	end

	self.tip:SetText(string.format(
		"\"%s\" needs administrator approval to %s.\nSign in as %s.",
		tostring(programName or programId),
		verb,
		who
	))
end

function PANEL:PerformLayout(w, h)
	self:SetPos((ScrW() - w) * 0.5, (ScrH() - h) * 0.5)
end

vgui.Register("ixCSUAC", PANEL, "DFrame")

ix.cs = ix.cs or {}
ix.cs.uac = ix.cs.uac or {}

function ix.cs.uac.Prompt(programId, programName, authMode, domainName, purpose)
	if (IsValid(ix.cs.uac.frame)) then
		ix.cs.uac.frame:Remove()
	end

	local frame = vgui.Create("ixCSUAC")
	frame:SetRequest(programId, programName, authMode, domainName, purpose)
	ix.cs.uac.frame = frame
end

net.Receive("ixCSUACRequired", function()
	local programId = net.ReadString()
	local programName = net.ReadString()
	local authMode = net.ReadString()
	local domainName = net.ReadString()
	local purpose = net.ReadString()

	if (purpose == "") then
		purpose = "launch"
	end

	ix.cs.uac.Prompt(programId, programName, authMode, domainName, purpose)
end)
