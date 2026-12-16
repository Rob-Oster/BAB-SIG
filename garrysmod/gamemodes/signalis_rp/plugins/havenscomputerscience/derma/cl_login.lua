--[[
	Setup wizard + login gate for Drei-Sterne-OS.
]]

local PANEL = {}

function PANEL:Init()
	ix.cs.theme.EnsureFonts()

	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)
	self.mode = "login" -- login | setup
	self.desktop = nil
	self.message = ""

	self.card = self:Add("DPanel")
	self.card:SetSize(420, 320)
	self.card.Paint = function(_, w, h)
		local C = ix.cs.theme.col
		surface.SetDrawColor(C.border)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.face)
		surface.DrawRect(2, 2, w - 4, h - 4)
		ix.cs.theme.DrawBevel(2, 2, w - 4, h - 4, false)

		surface.SetDrawColor(C.title)
		surface.DrawRect(4, 4, w - 8, 28)
		local title = "LOG ON"

		if (self.mode == "setup") then
			title = "SYSTEM SETUP"
		elseif (self.mode == "changepass") then
			title = "CHANGE PASSWORD"
		end

		draw.SimpleText(title, "ixCSTitle", w * 0.5, 18, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	self.body = self.card:Add("DPanel")
	self.body:Dock(FILL)
	self.body:DockMargin(12, 40, 12, 12)
	self.body:SetPaintBackground(false)
end

function PANEL:SetDesktop(desk)
	self.desktop = desk
end

function PANEL:SetMode(mode)
	self.mode = mode or "login"
	self:Rebuild()
end

function PANEL:SetMessage(msg)
	self.message = msg or ""
end

function PANEL:PerformLayout(w, h)
	if (IsValid(self.card)) then
		self.card:SetPos((w - self.card:GetWide()) * 0.5, (h - self.card:GetTall()) * 0.5)
	end
end

function PANEL:Paint(w, h)
	surface.SetDrawColor(0, 0, 0, 220)
	surface.DrawRect(0, 0, w, h)

	-- Fine grid like the CRT desk.
	surface.SetDrawColor(18, 18, 18, 90)

	for gy = 0, h, 3 do
		surface.DrawRect(0, gy, w, 1)
	end
end

local function StyleEntry(entry)
	entry:SetFont("ixCSBody")
	entry:SetTall(28)
	entry.Paint = function(s, w, h)
		local C = ix.cs.theme.col
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, true)

		local value = s:GetText() or ""

		if (value == "" and !s:HasFocus()) then
			local hint = s._ixCSHint or s:GetPlaceholderText() or ""

			if (hint != "") then
				draw.SimpleText(hint, "ixCSSmall", 6, h * 0.5, Color(120, 120, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end

		s:DrawTextEntryText(C.textDark, C.title, C.textDark)
	end
end

local function AddLabeledEntry(parent, labelText, placeholder)
	local C = ix.cs.theme.col
	local label = parent:Add("DLabel")
	label:Dock(TOP)
	label:DockMargin(0, 4, 0, 2)
	label:SetFont("ixCSSmall")
	label:SetTextColor(C.textDark)
	label:SetText(string.upper(labelText))
	label:SizeToContents()

	local entry = parent:Add("DTextEntry")
	entry:Dock(TOP)
	entry:DockMargin(0, 0, 0, 4)
	entry:SetPlaceholderText(placeholder or labelText)
	entry._ixCSHint = placeholder or labelText
	StyleEntry(entry)

	return entry
end

local function StyleButton(btn, label)
	btn:SetText("")
	btn:SetTall(32)
	btn.Paint = function(s, w, h)
		local C = ix.cs.theme.col
		surface.SetDrawColor(s:IsHovered() and C.startHover or C.startFace)
		surface.DrawRect(0, 0, w, h)
		ix.cs.theme.DrawBevel(0, 0, w, h, false)
		draw.SimpleText(label, "ixCSMenu", w * 0.5, h * 0.5, C.titleText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function PANEL:Rebuild()
	self.body:Clear()
	local C = ix.cs.theme.col
	local session = self.desktop and self.desktop.session
	local setup = session and session.setup or {}

	local info = self.body:Add("DLabel")
	info:Dock(TOP)
	info:SetFont("ixCSSmall")
	info:SetTextColor(C.textDark)
	info:SetWrap(true)
	info:SetAutoStretchVertical(true)
	info:DockMargin(0, 0, 0, 8)

	if (self.mode == "setup") then
		local handheld = session and (session.handheld or session.noFloppy)

		if (handheld) then
			info:SetText("This handheld terminal has not been configured.\nPDAs must join an existing domain — standalone setup is not available.")
			self.card:SetTall(320)

			local btnDom = self.body:Add("DButton")
			btnDom:Dock(TOP)
			btnDom:DockMargin(0, 4, 0, 4)
			StyleButton(btnDom, "JOIN DOMAIN")
			btnDom.DoClick = function()
				self:ShowDomainForm()
			end
		else
			info:SetText("This computer has not been configured.\nChoose standalone local accounts, or join an existing domain.\nTo host a domain: set up standalone, install Domain Controller, then promote.")
			self.card:SetTall(360)

			local btnStand = self.body:Add("DButton")
			btnStand:Dock(TOP)
			btnStand:DockMargin(0, 4, 0, 4)
			StyleButton(btnStand, "SET UP AS STANDALONE")
			btnStand.DoClick = function()
				self:ShowStandaloneForm()
			end

			local btnDom = self.body:Add("DButton")
			btnDom:Dock(TOP)
			btnDom:DockMargin(0, 4, 0, 4)
			StyleButton(btnDom, "JOIN DOMAIN")
			btnDom.DoClick = function()
				self:ShowDomainForm()
			end
		end
	elseif (self.mode == "changepass") then
		info:SetText("Your administrator requires you to change your password before continuing.")
		self.card:SetTall(420)
		self:ShowChangePasswordForm()
	else
		local host = (session and session.hostname) or "WORKSTATION"
		local modeLabel = setup.mode == "domain" and ("Domain: " .. tostring(setup.domainName or "?")) or "Standalone"
		info:SetText(string.format("%s\n%s", host, modeLabel))
		self.card:SetTall(420)
		self:ShowLoginForm()
	end

	if (self.message != "") then
		local err = self.body:Add("DLabel")
		err:Dock(BOTTOM)
		err:SetFont("ixCSSmall")
		err:SetTextColor(C.accent)
		err:SetWrap(true)
		err:SetAutoStretchVertical(true)
		err:SetText(self.message)
	end
end

function PANEL:AddBackButton(toMode)
	local back = self.body:Add("DButton")
	back:Dock(BOTTOM)
	back:DockMargin(0, 8, 0, 0)
	StyleButton(back, "BACK")
	back.DoClick = function()
		if (toMode == "login") then
			self:SetMode("login")
		else
			self:SetMode("setup")
		end
	end

	return back
end

function PANEL:ShowStandaloneForm()
	self.body:Clear()
	local C = ix.cs.theme.col
	self.card:SetTall(460)

	local tip = self.body:Add("DLabel")
	tip:Dock(TOP)
	tip:SetFont("ixCSSmall")
	tip:SetTextColor(C.textDark)
	tip:SetText("Create the local administrator account.")
	tip:SizeToContents()
	tip:DockMargin(0, 0, 0, 4)

	local user = AddLabeledEntry(self.body, "Username", "e.g. admin")
	local pass = AddLabeledEntry(self.body, "Password", "Enter password")
	if (pass.SetPassword) then pass:SetPassword(true) end

	local pass2 = AddLabeledEntry(self.body, "Confirm password", "Re-enter password")
	if (pass2.SetPassword) then pass2:SetPassword(true) end

	if (ix.cs.ui and ix.cs.ui.BindTabCycle) then
		ix.cs.ui.BindTabCycle({user, pass, pass2})
	end

	local go = self.body:Add("DButton")
	go:Dock(TOP)
	go:DockMargin(0, 6, 0, 0)
	StyleButton(go, "FINISH SETUP")

	self:AddBackButton("setup")

	local errLbl = self.body:Add("DLabel")
	errLbl:Dock(BOTTOM)
	errLbl:SetFont("ixCSSmall")
	errLbl:SetTextColor(C.accent)
	errLbl:SetText("")
	errLbl:SetWrap(true)
	errLbl:SetAutoStretchVertical(true)

	go.DoClick = function()
		if (pass:GetText() != pass2:GetText()) then
			errLbl:SetText("Passwords do not match.")
			return
		end

		ix.cs.actions.SetupStandalone(user:GetText(), pass:GetText())
	end
end

function PANEL:ShowDomainForm()
	self.body:Clear()
	local C = ix.cs.theme.col
	self.card:SetTall(480)

	local tip = self.body:Add("DLabel")
	tip:Dock(TOP)
	tip:SetFont("ixCSSmall")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText("Join a domain that already exists. Requires a network link and valid domain credentials.")
	tip:DockMargin(0, 0, 0, 4)

	local domain = AddLabeledEntry(self.body, "Domain name", "e.g. AEON")
	local user = AddLabeledEntry(self.body, "Domain username", "e.g. admin")
	local pass = AddLabeledEntry(self.body, "Password", "Enter password")
	if (pass.SetPassword) then pass:SetPassword(true) end

	if (ix.cs.ui and ix.cs.ui.BindTabCycle) then
		ix.cs.ui.BindTabCycle({domain, user, pass})
	end

	local go = self.body:Add("DButton")
	go:Dock(TOP)
	go:DockMargin(0, 6, 0, 0)
	StyleButton(go, "JOIN DOMAIN")
	go.DoClick = function()
		ix.cs.actions.SetupDomain(domain:GetText(), user:GetText(), pass:GetText())
	end

	self:AddBackButton("setup")
end

function PANEL:ShowChangePasswordForm()
	local C = ix.cs.theme.col
	local oldPass = AddLabeledEntry(self.body, "Current password", "Temporary password")
	if (oldPass.SetPassword) then oldPass:SetPassword(true) end

	local pass = AddLabeledEntry(self.body, "New password", "Choose a new password")
	if (pass.SetPassword) then pass:SetPassword(true) end

	local pass2 = AddLabeledEntry(self.body, "Confirm new password", "Re-enter new password")
	if (pass2.SetPassword) then pass2:SetPassword(true) end

	if (ix.cs.ui and ix.cs.ui.BindTabCycle) then
		ix.cs.ui.BindTabCycle({oldPass, pass, pass2})
	end

	local errLbl = self.body:Add("DLabel")
	errLbl:Dock(TOP)
	errLbl:DockMargin(0, 4, 0, 0)
	errLbl:SetFont("ixCSSmall")
	errLbl:SetTextColor(C.accent)
	errLbl:SetText("")
	errLbl:SetWrap(true)
	errLbl:SetAutoStretchVertical(true)

	local go = self.body:Add("DButton")
	go:Dock(TOP)
	go:DockMargin(0, 6, 0, 0)
	StyleButton(go, "CHANGE PASSWORD")
	go.DoClick = function()
		if (pass:GetText() != pass2:GetText()) then
			errLbl:SetText("New passwords do not match.")
			return
		end

		if (ix.cs.actions and ix.cs.actions.ChangeOwnPassword) then
			ix.cs.actions.ChangeOwnPassword(oldPass:GetText(), pass:GetText())
		end
	end

	pass2.OnEnter = function()
		go:DoClick()
	end
end

function PANEL:ShowCreateProfileForm()
	self.body:Clear()
	local C = ix.cs.theme.col
	local session = self.desktop and self.desktop.session
	local isDomain = session and session.setup and session.setup.mode == "domain"
	self.card:SetTall(460)

	local tip = self.body:Add("DLabel")
	tip:Dock(TOP)
	tip:SetFont("ixCSSmall")
	tip:SetTextColor(C.textDark)
	tip:SetWrap(true)
	tip:SetAutoStretchVertical(true)
	tip:SetText(isDomain
		and "Create a new domain user account (standard user)."
		or "Create a new local user profile on this computer.")
	tip:DockMargin(0, 0, 0, 4)

	local user = AddLabeledEntry(self.body, "Username", "Account name")
	local pass = AddLabeledEntry(self.body, "Password", "Enter password")
	if (pass.SetPassword) then pass:SetPassword(true) end

	local pass2 = AddLabeledEntry(self.body, "Confirm password", "Re-enter password")
	if (pass2.SetPassword) then pass2:SetPassword(true) end

	if (ix.cs.ui and ix.cs.ui.BindTabCycle) then
		ix.cs.ui.BindTabCycle({user, pass, pass2})
	end

	local errLbl = self.body:Add("DLabel")
	errLbl:Dock(TOP)
	errLbl:DockMargin(0, 4, 0, 0)
	errLbl:SetFont("ixCSSmall")
	errLbl:SetTextColor(C.accent)
	errLbl:SetText("")
	errLbl:SetWrap(true)
	errLbl:SetAutoStretchVertical(true)

	local go = self.body:Add("DButton")
	go:Dock(TOP)
	go:DockMargin(0, 6, 0, 0)
	StyleButton(go, "CREATE PROFILE")
	go.DoClick = function()
		if (pass:GetText() != pass2:GetText()) then
			errLbl:SetText("Passwords do not match.")
			return
		end

		ix.cs.actions.CreateLocalProfile(user:GetText(), pass:GetText())
		self:SetMode("login")
	end

	self:AddBackButton("login")
end

function PANEL:ShowLoginForm()
	local C = ix.cs.theme.col
	local session = self.desktop and self.desktop.session
	local user = AddLabeledEntry(self.body, "Username", "Account name")
	local pass = AddLabeledEntry(self.body, "Password", "Account password")
	if (pass.SetPassword) then pass:SetPassword(true) end

	local keepRow = self.body:Add("DPanel")
	keepRow:Dock(TOP)
	keepRow:DockMargin(0, 2, 0, 0)
	keepRow:SetTall(24)
	keepRow:SetPaintBackground(false)

	local keep = keepRow:Add("DCheckBox")
	keep:SetPos(0, 4)
	keep:SetChecked(false)

	local keepLbl = keepRow:Add("DLabel")
	keepLbl:SetPos(24, 0)
	keepLbl:SetSize(360, 24)
	keepLbl:SetFont("ixCSSmall")
	keepLbl:SetTextColor(C.textDark)
	keepLbl:SetText("Keep Me Signed In")
	keepLbl:SetMouseInputEnabled(true)
	keepLbl.DoClick = function()
		keep:SetChecked(!keep:GetChecked())
	end

	if (ix.cs.ui and ix.cs.ui.BindTabCycle) then
		ix.cs.ui.BindTabCycle({user, pass})
	end

	local go = self.body:Add("DButton")
	go:Dock(TOP)
	go:DockMargin(0, 6, 0, 0)
	StyleButton(go, "OK")
	go.DoClick = function()
		ix.cs.actions.Login(user:GetText(), pass:GetText(), keep:GetChecked())
	end

	pass.OnEnter = function()
		go:DoClick()
	end

	if (session and session.canCreateProfile) then
		local create = self.body:Add("DButton")
		create:Dock(TOP)
		create:DockMargin(0, 8, 0, 0)
		StyleButton(create, "CREATE NEW PROFILE")
		create.DoClick = function()
			self:ShowCreateProfileForm()
		end
	end
end

vgui.Register("ixCSLoginGate", PANEL, "EditablePanel")
