do
	local COMMAND = {}
	COMMAND.arguments = ix.type.text

	function COMMAND:OnRun(client, message)
		if (!client:IsRestricted()) then
			ix.chat.Send(client, "dispatch", message)
		else
			return "@notNow"
		end
	end

	ix.command.Add("Dispatch", COMMAND)
end

do
	local COMMAND = {}
	COMMAND.arguments = ix.type.text
	COMMAND.alias = {"r"}

	function COMMAND:OnRun(client, message)
		local character = client:GetCharacter()
		if not character then return end

		local inventory = character:GetInventory()
		if not inventory then return end

		local radios = inventory:GetItemsByUniqueID("module_radio", true)
		local item

		for k, v in ipairs(radios) do
			if v:GetData("equip", false) and v:GetData("enabled", false) then
				item = v
				break
			end
		end

		if (item) then
			if (!client:IsRestricted()) then
				ix.chat.Send(client, "radio", message)
				ix.chat.Send(client, "radio_eavesdrop", message)
			else
				return "@notNow"
			end
		elseif (#radios > 0) then
			return "@radioNotOn"
		else
			return "@radioRequired"
		end
	end

	ix.command.Add("Radio", COMMAND)
end

do
	local COMMAND = {}
	COMMAND.arguments = ix.type.text

	function COMMAND:OnRun(client, message)
		if (!client:IsRestricted()) then
			ix.chat.Send(client, "broadcast", message)
		else
			return "@notNow"
		end
	end

	ix.command.Add("Broadcast", COMMAND)
end

do
	local COMMAND = {}
	COMMAND.adminOnly = true
	COMMAND.arguments = {
		ix.type.character,
		ix.type.text
	}

	function COMMAND:OnRun(client, target, permit)
		local itemTable = ix.item.Get("permit_" .. permit:lower())

		if (itemTable) then
			target:GetInventory():Add(itemTable.uniqueID)
		end
	end

	ix.command.Add("PermitGive", COMMAND)
end

do
	local COMMAND = {}
	COMMAND.adminOnly = true
	COMMAND.arguments = {
		ix.type.character,
		ix.type.text
	}
	COMMAND.syntax = "<string name> <string permit>"

	function COMMAND:OnRun(client, target, permit)
		local inventory = target:GetInventory()
		local itemTable = inventory:HasItem("permit_" .. permit:lower())

		if (itemTable) then
			inventory:Remove(itemTable.id)
		end
	end

	ix.command.Add("PermitTake", COMMAND)
end

do
	local COMMAND = {}

	function COMMAND:OnRun(client, arguments)
		local data = {}
			data.start = client:GetShootPos()
			data.endpos = data.start + client:GetAimVector() * 96
			data.filter = client
		local target = util.TraceLine(data).Entity

		if (IsValid(target) and target:IsPlayer() and target:IsRestricted()) then
			if (!client:IsRestricted()) then
				Schema:SearchPlayer(client, target)
			else
				return "@notNow"
			end
		end
	end

	ix.command.Add("CharSearch", COMMAND)
end

-- make character bioresonant
do
	local COMMAND = {}
	COMMAND.adminOnly = true
	COMMAND.arguments = {
		ix.type.character
	}
	COMMAND.syntax = "<string name>"

	function COMMAND:OnRun(client, target)
		if target:GetData("bioresonance", 0) == 1 then
			return "@alreadyHasBioresonance", target:GetName()
		end

		target:SetData("bioresonance", 1)

		for _, v in ipairs(player.GetAll()) do
			if (self:OnCheckAccess(v) or v == client) then
				v:NotifyLocalized("addBioresonance", client:GetName(), target:GetName())
			end
		end
	end

	ix.command.Add("AddCharBioresonance", COMMAND)
end

-- remove character bioresonance
do
	ix.command.Add("RemoveCharBioresonance", {
		description = "@cmdRemoveCharBioresonance",
		superAdminOnly = true,
		syntax = "<string name>",
		arguments = {
			ix.type.character,
		},
		OnRun = function(self, client, target, name)
			if target:GetData("bioresonance", 0) == 0 then
				return "@noBioresonance", target:GetName()
			end

			target:SetData("bioresonance", 0)
	
			for _, v in ipairs(player.GetAll()) do
				if (self:OnCheckAccess(v) or v == client) then
					v:NotifyLocalized("removeBioresonance", client:GetName(), target:GetName())
				end
			end
		end
	})
end

-- allow admins to enable or disable ai thinking rather than give them panel access yippee ~Haven
do
	local COMMAND = {}
	COMMAND.adminOnly = true
	COMMAND.arguments = ix.type.text
	COMMAND.syntax = "[string 0|1|on|off]"

	function COMMAND:OnRun(client, value)
		value = value and value:lower() or ""
		local num
		if value == "1" or value == "on" or value == "enable" then
			num = "1"
		elseif value == "0" or value == "off" or value == "disable" then
			num = "0"
		else
			return "Use 0/1 or on/off (e.g. /AIDisable 1)"
		end
		RunConsoleCommand("ai_disable", num)
		local label = num == "1" and "disabled" or "enabled"
		return "Server AI " .. label .. " (ai_disable " .. num .. ")."
	end

	ix.command.Add("AIDisable", COMMAND)
end

do
	local COMMAND = {}
	COMMAND.description = "Print the current networked edict count."
	COMMAND.adminOnly = true

	function COMMAND:OnRun(client)
		local count = ents.GetEdictCount()
		local max = (isnumber(MAX_EDICT_BITS) and bit.lshift(1, MAX_EDICT_BITS)) or 8192

		client:Notify(string.format("Edict count: %d / %d", count, max))
	end

	ix.command.Add("EdictCount", COMMAND)
end

/*
lua_run player.GetBySteamID64('76561198014356895'):GetCharacter():SetData("bioresonance", 1)
*/

function Schema:RegisterMoneyCommands()
	local MONEY_NAME = string.gsub(ix.util.ExpandCamelCase(ix.currency.plural), "%s", "")
	local MAX_DROP = ix.currency.maxDrop or 1000
	local MIN_AMOUNT = ix.currency.minAmount or 0.01
	local INVALID_AMOUNT_MSG = "That amount must be divisible down to a pointmark (0.01)."

	ix.command.Add("Give" .. MONEY_NAME, {
		alias = {"GiveMoney"},
		description = "@cmdGiveMoney",
		arguments = ix.type.number,
		OnRun = function(self, client, amount)
			if (!ix.currency.IsValidAmount(amount)) then
				return INVALID_AMOUNT_MSG
			end

			amount = ix.currency.NormalizeAmount(amount)

			if (amount <= 0) then
				return L("invalidArg", client, 1)
			end

			local data = {}
				data.start = client:GetShootPos()
				data.endpos = data.start + client:GetAimVector() * 96
				data.filter = client
			local target = util.TraceLine(data).Entity

			if (IsValid(target) and target:IsPlayer() and target:GetCharacter()) then
				if (!client:GetCharacter():HasMoney(amount)) then
					return
				end

				target:GetCharacter():GiveMoney(amount)
				client:GetCharacter():TakeMoney(amount)

				target:NotifyLocalized("moneyTaken", ix.currency.Get(amount))
				client:NotifyLocalized("moneyGiven", ix.currency.Get(amount))
			end
		end
	})

	ix.command.Add("CharSet" .. MONEY_NAME, {
		alias = {"CharSetMoney"},
		description = "@cmdCharSetMoney",
		adminOnly = true,
		arguments = {
			ix.type.character,
			ix.type.number
		},
		OnRun = function(self, client, target, amount)
			if (!ix.currency.IsValidAmount(amount)) then
				return INVALID_AMOUNT_MSG
			end

			amount = ix.currency.NormalizeAmount(amount)

			if (amount <= 0) then
				return "@invalidArg", 2
			end

			target:SetMoney(amount)
			client:NotifyLocalized("setMoney", target:GetName(), ix.currency.Get(amount))
		end
	})

	ix.command.Add("Drop" .. MONEY_NAME, {
		alias = {"DropMoney"},
		description = "Drop rationmarks as a single neat bundle.",
		arguments = ix.type.number,
		OnRun = function(self, client, amount)
			if (!ix.currency.IsValidAmount(amount)) then
				return INVALID_AMOUNT_MSG
			end

			amount = ix.currency.NormalizeAmount(amount)

			if (amount < MIN_AMOUNT) then
				return "@belowMinMoneyDrop", MIN_AMOUNT
			end

			if (amount > MAX_DROP) then
				return "You cannot drop more than " .. MAX_DROP .. " rationmarks at once."
			end

			if (!client:GetCharacter():HasMoney(amount)) then
				return "@insufficientMoney"
			end

			if (!isfunction(ix.currency.GetNeatBoxModel) or !isfunction(ix.currency.SpawnDroppedRationmarks)) then
				return "Rationmark drop handlers are not loaded."
			end

			local model = ix.currency.GetNeatBoxModel(amount)

			if (!model) then
				return "Could not find a bundle model for that amount."
			end

			client:GetCharacter():TakeMoney(amount)
			ix.currency.SpawnDroppedRationmarks(client, amount, model)
			client:Notify("You dropped " .. ix.currency.Get(amount) .. " as a neat bundle.")
		end
	})

	ix.command.Add("DropRationmarkbill", {
		alias = {"DropRationmarkBill"},
		description = "Drop the fewest bills and coins needed to match the given amount.",
		arguments = ix.type.number,
		OnRun = function(self, client, amount)
			if (!ix.currency.IsValidAmount(amount)) then
				return INVALID_AMOUNT_MSG
			end

			amount = ix.currency.NormalizeAmount(amount)

			if (amount < MIN_AMOUNT) then
				return "@belowMinMoneyDrop", MIN_AMOUNT
			end

			if (amount > MAX_DROP) then
				return "You cannot drop more than " .. MAX_DROP .. " rationmarks at once."
			end

			if (!client:GetCharacter():HasMoney(amount)) then
				return "@insufficientMoney"
			end

			if (!isfunction(ix.currency.MoneySortBills) or !isfunction(ix.currency.SpawnDroppedRationmarks)) then
				return "Rationmark drop handlers are not loaded."
			end

			client:GetCharacter():TakeMoney(amount)

			local bills = ix.currency.MoneySortBills(amount)
			local addPos = 0

			for _, bill in ipairs(bills) do
				local money = ix.currency.SpawnDroppedRationmarks(client, bill.value, bill.mdl)

				if (IsValid(money)) then
					money:SetPos(money:GetPos() + Vector(0, 0, addPos))
					addPos = addPos + 5
				end
			end

			client:Notify("You dropped " .. ix.currency.Get(amount) .. ".")
		end
	})
end

Schema:RegisterMoneyCommands()

hook.Add("InitializedConfig", "SignalisMoneyCommands", function()
	Schema:RegisterMoneyCommands()
end)
