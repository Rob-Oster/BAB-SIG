local PLUGIN = PLUGIN

if (!CLIENT) then
	return
end

local function FormatVolume(liters)
	if (ix.thermo and ix.thermo.FormatVolume) then
		return ix.thermo.FormatVolume(liters)
	end

	return string.format("%.2f L", tonumber(liters) or 0)
end

local function FormatSubstance(id)
	if (!id or id == "") then
		return "Empty"
	end

	local sub = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(id)

	return (sub and sub.name) or id
end

local function ReadContainerList()
	local count = net.ReadUInt(16)
	local list = {}

	for i = 1, count do
		list[i] = {
			kind = net.ReadUInt(8),
			id = net.ReadUInt(32),
			name = net.ReadString(),
			volume = net.ReadFloat(),
			capacity = net.ReadFloat(),
			substance = net.ReadString(),
			substanceName = net.ReadString(),
			maxLiters = net.ReadFloat()
		}
	end

	return list
end

function PLUGIN:OpenTankFluidPanel(entity, tankSubstance, tankVolume, tankCapacity, fromList, toList)
	if (IsValid(self.tankFluidFrame)) then
		self.tankFluidFrame:Remove()
	end

	local frame = vgui.Create("DFrame")
	frame:SetSize(460, 330)
	frame:Center()
	frame:SetTitle("Fluid Container Access")
	frame:MakePopup()
	self.tankFluidFrame = frame

	local tankLabel = frame:Add("DLabel")
	tankLabel:Dock(TOP)
	tankLabel:DockMargin(8, 8, 8, 4)
	tankLabel:SetTall(22)
	tankLabel:SetText(string.format("Tank: %s  %s / %s", FormatSubstance(tankSubstance), FormatVolume(tankVolume), FormatVolume(tankCapacity)))
	tankLabel:SetTextColor(color_white)

	local direction = frame:Add("DComboBox")
	direction:Dock(TOP)
	direction:DockMargin(8, 4, 8, 4)
	direction:SetTall(24)
	direction:AddChoice("Transfer from (container into tank)", "from", true)
	direction:AddChoice("Transfer to (tank into container)", "to")

	local container = frame:Add("DComboBox")
	container:Dock(TOP)
	container:DockMargin(8, 4, 8, 4)
	container:SetTall(24)

	local amountLabel = frame:Add("DLabel")
	amountLabel:Dock(TOP)
	amountLabel:DockMargin(8, 8, 8, 2)
	amountLabel:SetTall(16)
	amountLabel:SetText("Amount (liters)")
	amountLabel:SetTextColor(Color(210, 210, 210))

	local amount = frame:Add("DTextEntry")
	amount:Dock(TOP)
	amount:DockMargin(8, 0, 8, 8)
	amount:SetTall(24)
	amount:SetNumeric(true)

	local transfer = frame:Add("DButton")
	transfer:Dock(BOTTOM)
	transfer:DockMargin(8, 8, 8, 8)
	transfer:SetTall(28)
	transfer:SetText("Transfer")

	local status = frame:Add("DLabel")
	status:Dock(FILL)
	status:DockMargin(8, 0, 8, 8)
	status:SetWrap(true)
	status:SetContentAlignment(7)
	status:SetTextColor(Color(210, 210, 210))
	status:SetText("")

	local selectedID
	local selectedKind = 0
	local maxLiters = 0

	local function GetDirection()
		local _, data = direction:GetSelected()
		return data or "from"
	end

	local function RefreshContainers()
		container:Clear()
		selectedID = nil
		selectedKind = 0
		maxLiters = 0

		local list = (GetDirection() == "from") and fromList or toList

		if (!istable(list) or #list == 0) then
			container:SetValue("No compatible containers")
			amount:SetText("")
			status:SetText("Empty containers only appear for Transfer to when they can hold what is already in the tank. Nearby sinks appear under Transfer from.")
			return
		end

		for i, info in ipairs(list) do
			local text

			if ((tonumber(info.kind) or 0) == 1) then
				text = string.format("%s  -  tap (%s, up to %s)", info.name, info.substanceName or "Water", FormatVolume(info.maxLiters))
			else
				text = string.format("%s  -  %s / %s (%s)", info.name, FormatVolume(info.volume), FormatVolume(info.capacity), info.substanceName or "Empty")
			end

			container:AddChoice(text, info, i == 1)
		end

		container:ChooseOptionID(1)
	end

	container.OnSelect = function(_, _, _, info)
		if (!istable(info)) then
			return
		end

		selectedID = info.id
		selectedKind = tonumber(info.kind) or 0
		maxLiters = tonumber(info.maxLiters) or 0
		amount:SetText(string.format("%.2f", maxLiters))

		if (selectedKind == 1) then
			status:SetText("Max from tap: " .. FormatVolume(maxLiters))
		else
			status:SetText("Max: " .. FormatVolume(maxLiters))
		end
	end

	direction.OnSelect = function()
		RefreshContainers()
	end

	transfer.DoClick = function()
		if (!IsValid(entity) or !selectedID) then
			LocalPlayer():Notify("Choose a compatible container.")
			return
		end

		local liters = tonumber(amount:GetValue()) or 0

		if (ix.option and ix.option.Get and ix.option.Get("thermoAlwaysTransferAll", false)) then
			liters = maxLiters
		end

		if (liters <= 0) then
			LocalPlayer():Notify("Enter a transfer amount.")
			return
		end

		net.Start("ixMNHRTankFluidTransfer")
			net.WriteEntity(entity)
			net.WriteBool(GetDirection() == "from")
			net.WriteUInt(selectedKind or 0, 8)
			net.WriteUInt(selectedID, 32)
			net.WriteFloat(liters)
		net.SendToServer()

		frame:Close()
	end

	if ((!istable(fromList) or #fromList == 0) and istable(toList) and #toList > 0) then
		direction:ChooseOptionID(2)
	end

	RefreshContainers()
end

net.Receive("ixMNHRTankFluidOpen", function()
	local entity = net.ReadEntity()
	local tankSubstance = net.ReadString()
	local tankVolume = net.ReadFloat()
	local tankCapacity = net.ReadFloat()
	local fromList = ReadContainerList()
	local toList = ReadContainerList()
	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (plugin) then
		plugin:OpenTankFluidPanel(entity, tankSubstance, tankVolume, tankCapacity, fromList, toList)
	end
end)
