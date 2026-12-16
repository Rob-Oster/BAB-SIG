local PANEL = {}

local function FormatTimestamp(timestamp)
	local plugin = ix.plugin.Get("havenswages")

	if (plugin and plugin.FormatTimestamp) then
		return plugin:FormatTimestamp(timestamp)
	end

	return "Never"
end

function PANEL:Init()
	self:SetSize(420, 360)
	self:Center()
	self:MakePopup()
	self:SetTitle("Payroll Terminal")

	self.scroll = self:Add("DScrollPanel")
	self.scroll:Dock(FILL)
	self.scroll:DockMargin(8, 8, 8, 8)

	self.collectButton = self:Add("DButton")
	self.collectButton:Dock(BOTTOM)
	self.collectButton:DockMargin(8, 0, 8, 8)
	self.collectButton:SetTall(32)
end

function PANEL:SetData(data)
	self.terminal = data.terminal
	self.canCollect = data.canCollect
	self.reason = data.reason

	self.scroll:Clear()

	local function AddLine(text)
		local label = self.scroll:Add("DLabel")
		label:Dock(TOP)
		label:DockMargin(0, 0, 0, 6)
		label:SetWrap(true)
		label:SetAutoStretchVertical(true)
		label:SetText(text)
	end

	AddLine("Pay rate: " .. tostring(data.payRate) .. " day(s)")
	AddLine("Pay amount: " .. ix.currency.Format(data.payAmount) .. " rationmarks per pay period")
	AddLine("Last paid: " .. FormatTimestamp(data.lastPaid))
	AddLine("Next available: " .. FormatTimestamp(data.nextPay))
	AddLine("Base check: " .. ix.currency.Format(data.basePay) .. " rationmarks")

	if (data.bonusPercent and data.bonusPercent > 0) then
		AddLine(string.format("National payroll bonus for diligent persons: +%.1f%%", data.bonusPercent))
	end

	if (data.nextBonus and data.nextBonus > 0) then
		AddLine("Next paycheck bonus: " .. ix.currency.Format(data.nextBonus) .. " rationmarks")
	end

	AddLine("Total payout: " .. ix.currency.Format(data.amount) .. " rationmarks")

	if (!data.canCollect) then
		if (data.reason == "cooldown") then
			AddLine("You must wait until the next available time before collecting.")
		else
			AddLine("You cannot collect a paycheck right now.")
		end
	end

	self.collectButton:SetText(data.canCollect and "Collect Paycheck" or "Unavailable")
	self.collectButton:SetEnabled(data.canCollect)

	self.collectButton.DoClick = function()
		if (!data.canCollect or !IsValid(self.terminal)) then
			return
		end

		net.Start("ixWagesRequestCollect")
			net.WriteEntity(self.terminal)
		net.SendToServer()

		self:Remove()
	end
end

vgui.Register("ixWagesCollectPanel", PANEL, "DFrame")

net.Receive("ixWagesOpenCollect", function()
	if (IsValid(ix.gui.wagesCollect)) then
		ix.gui.wagesCollect:Remove()
	end

	local panel = vgui.Create("ixWagesCollectPanel")

	ix.gui.wagesCollect = panel
	panel:SetData({
		terminal = net.ReadEntity(),
		canCollect = net.ReadBool(),
		reason = net.ReadString(),
		amount = ix.currency.FromUnits(net.ReadUInt(32)),
		basePay = net.ReadFloat(),
		bonusPercent = net.ReadFloat(),
		payRate = net.ReadFloat(),
		payAmount = net.ReadFloat(),
		nextBonus = net.ReadFloat(),
		lastPaid = net.ReadUInt(32),
		nextPay = net.ReadUInt(32)
	})
end)
