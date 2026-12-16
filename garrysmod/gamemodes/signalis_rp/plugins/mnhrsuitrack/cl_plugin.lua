local PLUGIN = PLUGIN

net.Receive("ixMNHRSuitRackNotify", function()
	local message = net.ReadString()

	chat.AddText(Color(150, 200, 255), "[MNHRSuitRack] ", color_white, message)
end)

local function RefreshThirdPersonCamera()
	local commandTable = concommand.GetTable() or {}

	-- Helix third-person: force a quick off/on to refresh camera origin.
	if (ix and ix.option and ix.option.Get and ix.option.Get("thirdpersonEnabled", false) and commandTable["ix_togglethirdperson"]) then
		RunConsoleCommand("ix_togglethirdperson")
		timer.Simple(0, function()
			if (commandTable["ix_togglethirdperson"]) then
				RunConsoleCommand("ix_togglethirdperson")
			end
		end)
		return
	end

	-- Simple Thirdperson addon compatibility.
	if (commandTable["simple_thirdperson_toggle"]) then
		RunConsoleCommand("simple_thirdperson_toggle")
		timer.Simple(0, function()
			if (commandTable["simple_thirdperson_toggle"]) then
				RunConsoleCommand("simple_thirdperson_toggle")
			end
		end)
		return
	end

	local simpleEnabled = GetConVar("simple_thirdperson_enabled")
	if (simpleEnabled and simpleEnabled:GetBool()) then
		RunConsoleCommand("simple_thirdperson_enabled", "0")
		timer.Simple(0, function()
			RunConsoleCommand("simple_thirdperson_enabled", "1")
		end)
	end
end

net.Receive("ixMNHRForceThirdPersonRefresh", function()
	RefreshThirdPersonCamera()
end)

local SERVOSHELL_TOOLTIP_BG = Color(205, 200, 192, 255)

function PLUGIN:PopulateCharacterInfo(client, character, tooltip)
	if (!IsValid(client) or !IsValid(tooltip)) then
		return
	end

	if (client:GetNetVar("mnhrWearingSuit", false) != true) then
		return
	end

	local anchor = "name"

	for _, rowID in ipairs({"injureText", "charsearchPending", "charsearchActive", "chemlight", "ziptie"}) do
		if (IsValid(tooltip:GetRow(rowID))) then
			anchor = rowID
		end
	end

	local panel = tooltip:AddRowAfter(anchor, "mnhrServoshell")
	panel:SetBackgroundColor(SERVOSHELL_TOOLTIP_BG)
	panel:SetTextColor(color_white)
	panel:SetExpensiveShadow(1, color_black)
	panel:SetText("They are wearing a powered servoshell.")
	panel:SizeToContents()

	if (client:GetNetVar("mnhrWearingAmmoBearer", false) == true) then
		local ammoPanel = tooltip:AddRowAfter("mnhrServoshell", "mnhrAmmoBearer")
		ammoPanel:SetBackgroundColor(SERVOSHELL_TOOLTIP_BG)
		ammoPanel:SetTextColor(color_white)
		ammoPanel:SetExpensiveShadow(1, color_black)

		local rounds = tonumber(client:GetNetVar("mnhrAmmoBearerRounds", 0)) or 0
		local capacity = tonumber(client:GetNetVar("mnhrAmmoBearerCapacity", 25000)) or 25000
		local ammoType = client:GetNetVar("mnhrAmmoBearerType", "")
		local ammoLabel = "empty"

		if (rounds > 0 and isstring(ammoType) and ammoType != "" and ix.itemforge and ix.itemforge.GetAmmoTypeDisplayLabel) then
			ammoLabel = ix.itemforge.GetAmmoTypeDisplayLabel(ammoType)
		elseif (rounds > 0) then
			ammoLabel = "unknown"
		end

		ammoPanel:SetText(string.format("They are wearing a Servoshell Munitions Module (%s %s/%s).", ammoLabel, rounds, capacity))
		ammoPanel:SizeToContents()
	elseif (client:GetNetVar("mnhrWearingTankAttachment", false) == true) then
		local tankPanel = tooltip:AddRowAfter("mnhrServoshell", "mnhrTankAttachment")
		tankPanel:SetBackgroundColor(SERVOSHELL_TOOLTIP_BG)
		tankPanel:SetTextColor(color_white)
		tankPanel:SetExpensiveShadow(1, color_black)

		local volume = tonumber(client:GetNetVar("mnhrTankVolume", 0)) or 0
		local capacity = tonumber(client:GetNetVar("mnhrTankCapacity", 500)) or 500
		local substance = client:GetNetVar("mnhrTankSubstance", "")
		local fluidLabel = "empty"

		if (volume > 1e-9 and isstring(substance) and substance != "") then
			local sub = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(substance)
			fluidLabel = (sub and sub.name) or substance
		end

		local amountText = (ix.thermo and ix.thermo.FormatVolume) and string.format("%s / %s", ix.thermo.FormatVolume(volume), ix.thermo.FormatVolume(capacity)) or string.format("%.2f / %.2f L", volume, capacity)
		tankPanel:SetText(string.format("They are wearing a tank module (%s %s).", fluidLabel, amountText))
		tankPanel:SizeToContents()
	end
end

function PLUGIN:GetPlayerEntityMenu(target, options)
	if (!IsValid(target) or !target:IsPlayer() or target == LocalPlayer()) then
		return
	end

	local pendingDoff = target:GetNetVar("mnhrPendingDoff", 0)
	local wearing = target:GetNetVar("mnhrWearingSuit", false)
	local pendingCargoDoff = target:GetNetVar("mnhrPendingCargoDoff", 0)
	local wearingCargo = target:GetNetVar("mnhrWearingCargoAttachment", false)
	local pendingAmmoBearerDoff = target:GetNetVar("mnhrPendingAmmoBearerDoff", 0)
	local wearingAmmoBearer = target:GetNetVar("mnhrWearingAmmoBearer", false)
	local pendingTankDoff = target:GetNetVar("mnhrPendingTankDoff", 0)
	local wearingTank = target:GetNetVar("mnhrWearingTankAttachment", false)

	if (pendingDoff > CurTime() and wearing and self:CanClientDoffSuit(target, false)) then
		options["Assist with Doff"] = function()
			return true
		end
	end

	if ((pendingCargoDoff > CurTime() and wearingCargo)
		or (pendingAmmoBearerDoff > CurTime() and wearingAmmoBearer)
		or (pendingTankDoff > CurTime() and wearingTank)) then
		options["Assist with Module Removal"] = function()
			return true
		end
	end

	if (wearingCargo and target:Crouching()) then
		options["Open Cargo Inventory"] = function()
			return true
		end
	end
end

net.Receive("ixMNHRAmmoBearerMenu", function()
	local current = net.ReadUInt(32)

	Derma_Query(
		"Unpack ammunition into your inventory, or consolidate matching ammo into the magazine.",
		"Servoshell Munitions Module",
		"Unpack",
		function()
			if (current <= 0) then
				LocalPlayer():Notify("The munitions module is empty.")
				return
			end

			Derma_StringRequest(
				"Unpack Ammo",
				"How many rounds would you like to unpack? (1-" .. tostring(current) .. ")",
				tostring(current),
				function(str)
					local amount = math.floor(tonumber(str) or 0)

					if (amount < 1 or amount > current) then
						LocalPlayer():Notify("Invalid unpack amount.")
						return
					end

					net.Start("ixMNHRAmmoBearerWornUnpack")
						net.WriteUInt(amount, 32)
					net.SendToServer()
				end
			)
		end,
		"Consolidate",
		function()
			net.Start("ixMNHRAmmoBearerWornConsolidate")
			net.SendToServer()
		end
	)
end)

net.Receive("ixMNHRAmmoBearerPromptUnpack", function()
	local entity = net.ReadEntity()
	local current = net.ReadUInt(32)

	if (!IsValid(entity) or current <= 0) then
		return
	end

	Derma_StringRequest(
		"Unpack Ammo",
		"How many rounds would you like to unpack? (1-" .. tostring(current) .. ")",
		tostring(current),
		function(str)
			local amount = math.floor(tonumber(str) or 0)

			if (amount < 1 or amount > current) then
				LocalPlayer():Notify("Invalid unpack amount.")
				return
			end

			net.Start("ixMNHRAmmoBearerUnpack")
				net.WriteEntity(entity)
				net.WriteUInt(amount, 32)
			net.SendToServer()
		end
	)
end)
