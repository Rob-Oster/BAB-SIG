local PANEL = {}

local function FormatTimestamp(timestamp)
	local plugin = ix.plugin.Get("havenswages")

	if (plugin and plugin.FormatTimestamp) then
		return plugin:FormatTimestamp(timestamp)
	end

	return "Never"
end

function PANEL:Init()
	self:SetSize(460, 470)
	self:Center()
	self:MakePopup()
	self:SetTitle("Payroll Management Terminal")

	self.entries = {}

	self.combo = self:Add("DComboBox")
	self.combo:Dock(TOP)
	self.combo:DockMargin(8, 8, 8, 0)
	self.combo:SetValue("Select nearby personnel...")

	self.statusLabel = self:Add("DLabel")
	self.statusLabel:Dock(TOP)
	self.statusLabel:DockMargin(8, 8, 8, 0)
	self.statusLabel:SetWrap(true)
	self.statusLabel:SetAutoStretchVertical(true)
	self.statusLabel:SetText("Only personnel within 1000 units without an ID card are listed.")

	self.rateLabel = self:Add("DLabel")
	self.rateLabel:Dock(TOP)
	self.rateLabel:DockMargin(8, 12, 8, 0)
	self.rateLabel:SetText("Pay rate (days)")

	self.rateEntry = self:Add("DTextEntry")
	self.rateEntry:Dock(TOP)
	self.rateEntry:DockMargin(8, 4, 8, 0)
	self.rateEntry:SetPlaceholderText("Example: 0.5 for 12 hours, 1 for one day")

	self.amountLabel = self:Add("DLabel")
	self.amountLabel:Dock(TOP)
	self.amountLabel:DockMargin(8, 8, 8, 0)
	self.amountLabel:SetText("Pay amount (rationmarks per pay period)")

	self.amountEntry = self:Add("DTextEntry")
	self.amountEntry:Dock(TOP)
	self.amountEntry:DockMargin(8, 4, 8, 0)
	self.amountEntry:SetPlaceholderText("Example: 10")

	self.bonusLabel = self:Add("DLabel")
	self.bonusLabel:Dock(TOP)
	self.bonusLabel:DockMargin(8, 8, 8, 0)
	self.bonusLabel:SetText("Next paycheck bonus (rationmarks)")

	self.bonusEntry = self:Add("DTextEntry")
	self.bonusEntry:Dock(TOP)
	self.bonusEntry:DockMargin(8, 4, 8, 0)
	self.bonusEntry:SetPlaceholderText("One-time bonus added to their next collection. Leave blank for none.")

	self.historyLabel = self:Add("DLabel")
	self.historyLabel:Dock(TOP)
	self.historyLabel:DockMargin(8, 12, 8, 0)
	self.historyLabel:SetWrap(true)
	self.historyLabel:SetAutoStretchVertical(true)
	self.historyLabel:SetText("Last paid: Never\nNext pay: Never")

	self.saveButton = self:Add("DButton")
	self.saveButton:Dock(BOTTOM)
	self.saveButton:DockMargin(8, 8, 8, 8)
	self.saveButton:SetTall(32)
	self.saveButton:SetText("Save Payroll")

	self.combo.OnSelect = function(_, _, _, charID)
		self:SelectCharacter(tonumber(charID))
	end
end

function PANEL:SelectCharacter(charID)
	local entry

	for _, candidate in ipairs(self.entries) do
		if (candidate.charID == charID) then
			entry = candidate
			break
		end
	end

	if (!entry) then
		return
	end

	self.selectedCharID = charID
	self.rateEntry:SetValue(tostring(entry.payRate > 0 and entry.payRate or ""))
	self.amountEntry:SetValue(entry.payAmount > 0 and ix.currency.Format(entry.payAmount) or "")
	self.bonusEntry:SetValue(entry.nextBonus > 0 and ix.currency.Format(entry.nextBonus) or "")

	local historyText = "Last paid: " .. FormatTimestamp(entry.lastPaid) .. "\n" ..
		"Next pay: " .. FormatTimestamp(entry.nextPay)

	if (entry.nextBonus > 0) then
		historyText = historyText .. "\nNext paycheck bonus: " .. ix.currency.Format(entry.nextBonus) .. " rationmarks"
	end

	self.historyLabel:SetText(historyText)
end

function PANEL:SetData(data)
	self.terminal = data.terminal
	self.entries = data.entries or {}

	for _, entry in ipairs(self.entries) do
		self.combo:AddChoice(entry.name, entry.charID)
	end

	if (#self.entries == 0) then
		self.statusLabel:SetText("No eligible personnel nearby. They must be nearby, and make sure they've handed you all of their IDs!")
		self.saveButton:SetEnabled(false)
	else
		self.statusLabel:SetText(#self.entries .. " personnel available within 1000 units without an ID card.")
	end

	self.saveButton.DoClick = function()
		if (!self.selectedCharID or !IsValid(self.terminal)) then
			LocalPlayer():Notify("Select personnel first.")
			return
		end

		local payRate = tonumber(self.rateEntry:GetValue())
		local payAmount = tonumber(self.amountEntry:GetValue())
		local bonusText = string.Trim(self.bonusEntry:GetValue() or "")
		local nextBonus = bonusText == "" and 0 or tonumber(bonusText)

		if (!payRate or !payAmount) then
			LocalPlayer():Notify("Enter valid pay rate and pay amount.")
			return
		end

		if (nextBonus == nil or nextBonus < 0) then
			LocalPlayer():Notify("Enter a valid next paycheck bonus, or leave it blank.")
			return
		end

		net.Start("ixWagesSetPay")
			net.WriteEntity(self.terminal)
			net.WriteUInt(self.selectedCharID, 32)
			net.WriteFloat(payRate)
			net.WriteFloat(payAmount)
			net.WriteFloat(nextBonus)
		net.SendToServer()

		self:Remove()
	end
end

vgui.Register("ixWagesPersonnelPanel", PANEL, "DFrame")

net.Receive("ixWagesOpenPersonnel", function()
	if (IsValid(ix.gui.wagesPersonnel)) then
		ix.gui.wagesPersonnel:Remove()
	end

	local panel = vgui.Create("ixWagesPersonnelPanel")
	local terminal = net.ReadEntity()
	local count = net.ReadUInt(8)
	local entries = {}

	for _ = 1, count do
		entries[#entries + 1] = {
			charID = net.ReadUInt(32),
			name = net.ReadString(),
			payRate = net.ReadFloat(),
			payAmount = net.ReadFloat(),
			nextBonus = net.ReadFloat(),
			lastPaid = net.ReadUInt(32),
			nextPay = net.ReadUInt(32)
		}
	end

	ix.gui.wagesPersonnel = panel
	panel:SetData({
		terminal = terminal,
		entries = entries
	})
end)

net.Receive("ixWagesTerminalPassword", function()
	local terminal = net.ReadEntity()

	if (!IsValid(terminal)) then
		return
	end

	Derma_StringRequest(
		"Terminal Password",
		"Enter the terminal password.",
		"",
		function(val)
			net.Start("ixWagesTerminalPassword")
				net.WriteEntity(terminal)
				net.WriteString(val)
			net.SendToServer()
		end
	)
end)
