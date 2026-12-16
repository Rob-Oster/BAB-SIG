local PLUGIN = PLUGIN

function PLUGIN:HoursToDays(hours)
	return (tonumber(hours) or 0) / 24
end

function PLUGIN:DaysToSeconds(days)
	return (tonumber(days) or 0) * 86400
end

function PLUGIN:FormatTimestamp(timestamp)
	if (!timestamp or !isnumber(timestamp) or timestamp <= 0) then
		return "Never"
	end

	local date = os.date("*t", timestamp)
	local loreYear = (date.year or 0) - 1948

	return string.format("%02d/%02d/%02d %02d:%02d", date.month or 1, date.day or 1, loreYear, date.hour or 0, date.min or 0)
end

function PLUGIN:FormatRationmarks(amount)
	return ix.currency.Format(amount) .. " rationmarks"
end

function PLUGIN:GetNextPaycheckBonus(character)
	if (!character) then
		return 0
	end

	local bonus = character:GetData("wageNextBonus")

	if (!isnumber(bonus) or bonus <= 0) then
		return 0
	end

	return ix.currency.NormalizeAmount(bonus)
end

function PLUGIN:HasPayrollSetup(character)
	if (!character) then
		return false
	end

	local payRate = character:GetData("wagePayRate")
	local payAmount = character:GetData("wagePayAmount")

	return isnumber(payRate) and payRate > 0 and isnumber(payAmount) and payAmount > 0
end

function PLUGIN:IsIDCardItem(item)
	if (!item) then
		return false
	end

	if (item.base == "base_id_cards") then
		return true
	end

	local itemTable = ix.item.list[item.uniqueID]

	while (itemTable) do
		if (itemTable.uniqueID == "base_id_cards" or itemTable.base == "base_id_cards") then
			return true
		end

		local baseID = itemTable.base

		if (!baseID) then
			break
		end

		itemTable = ix.item.base[baseID]
	end

	return false
end

function PLUGIN:GetContainerInventoryID(item)
	if (!item or !item.GetData) then
		return nil
	end

	local subInvID = item:GetData("id")

	if (subInvID == nil) then
		return nil
	end

	return tonumber(subInvID)
end

function PLUGIN:InventoryContainsIDCard(inventory, visited)
	if (!inventory or !inventory.GetItems) then
		return false
	end

	visited = visited or {}

	local invID = inventory:GetID()

	if (invID) then
		if (visited[invID]) then
			return false
		end

		visited[invID] = true
	end

	for _, item in pairs(inventory:GetItems(true)) do
		if (self:IsIDCardItem(item)) then
			return true
		end

		local subInvID = self:GetContainerInventoryID(item)

		if (subInvID) then
			local subInv = ix.item.inventories[subInvID]

			if (subInv and self:InventoryContainsIDCard(subInv, visited)) then
				return true
			end
		end
	end

	return false
end

function PLUGIN:VisitHeldContainerInventories(character, visit, visited)
	if (!character or !visit) then
		return
	end

	visited = visited or {}

	local function visitInventory(inventory)
		if (!inventory or !inventory.GetID or !inventory.GetItems) then
			return
		end

		local invID = inventory:GetID()

		if (visited[invID]) then
			return
		end

		visited[invID] = true
		visit(inventory)

		for _, item in pairs(inventory:GetItems(true)) do
			local subInvID = self:GetContainerInventoryID(item)
			local subInv = subInvID and ix.item.inventories[subInvID]

			if (subInv) then
				visitInventory(subInv)
			end
		end
	end

	local mainInventory = character:GetInventory()

	if (mainInventory) then
		visitInventory(mainInventory)
	end

	local charPanel = character.GetCharPanel and character:GetCharPanel()

	if (charPanel and charPanel.GetItems) then
		for _, item in pairs(charPanel:GetItems()) do
			local subInvID = self:GetContainerInventoryID(item)
			local subInv = subInvID and ix.item.inventories[subInvID]

			if (subInv) then
				visitInventory(subInv)
			end
		end
	end
end

function PLUGIN:CharacterHasIDCard(character)
	if (!character) then
		return false
	end

	local visited = {}

	local mainInventory = character:GetInventory()

	if (mainInventory and self:InventoryContainsIDCard(mainInventory, visited)) then
		return true
	end

	local charPanel = character.GetCharPanel and character:GetCharPanel()

	if (charPanel and charPanel.GetItems) then
		for _, item in pairs(charPanel:GetItems()) do
			if (self:IsIDCardItem(item)) then
				return true
			end

			local subInvID = self:GetContainerInventoryID(item)
			local subInv = subInvID and ix.item.inventories[subInvID]

			if (subInv and self:InventoryContainsIDCard(subInv, visited)) then
				return true
			end
		end
	end

	return false
end

function PLUGIN:FindCharacterIDCard(character)
	if (!character) then
		return nil
	end

	local found

	local function searchInventory(inventory, visited)
		if (found or !inventory or !inventory.GetItems) then
			return
		end

		visited = visited or {}

		local invID = inventory:GetID()

		if (invID) then
			if (visited[invID]) then
				return
			end

			visited[invID] = true
		end

		for _, item in pairs(inventory:GetItems(true)) do
			if (self:IsIDCardItem(item)) then
				found = item
				return
			end

			local subInvID = self:GetContainerInventoryID(item)
			local subInv = subInvID and ix.item.inventories[subInvID]

			if (subInv) then
				searchInventory(subInv, visited)
			end
		end
	end

	local mainInventory = character:GetInventory()

	if (mainInventory) then
		searchInventory(mainInventory)
	end

	if (found) then
		return found
	end

	local charPanel = character.GetCharPanel and character:GetCharPanel()

	if (charPanel and charPanel.GetItems) then
		for _, item in pairs(charPanel:GetItems()) do
			if (self:IsIDCardItem(item)) then
				return item
			end

			local subInvID = self:GetContainerInventoryID(item)
			local subInv = subInvID and ix.item.inventories[subInvID]

			if (subInv) then
				searchInventory(subInv)
			end

			if (found) then
				return found
			end
		end
	end

	return found
end

function PLUGIN:CalculateBonusPercent(payRateDays)
	payRateDays = tonumber(payRateDays) or 0

	local maxBonusDays = self:HoursToDays(ix.config.Get("wageMaxBonusInterval", 12))
	local noBonusDays = ix.config.Get("wageNoBonusInterval", 7)
	local maxBonus = ix.config.Get("wageMaxBonusPercent", 20)

	if (payRateDays <= maxBonusDays) then
		return maxBonus
	end

	if (payRateDays >= noBonusDays) then
		return 0
	end

	local span = noBonusDays - maxBonusDays

	if (span <= 0) then
		return 0
	end

	local t = (payRateDays - maxBonusDays) / span

	return maxBonus * (1 - t)
end

function PLUGIN:CalculatePaycheck(character)
	if (!self:HasPayrollSetup(character)) then
		return nil
	end

	local payRate = character:GetData("wagePayRate")
	local payAmount = character:GetData("wagePayAmount")
	local payTime = ix.config.Get("wagePayTime", 1)

	if (payTime <= 0) then
		payTime = 1
	end

	local basePay = payAmount * (payRate / payTime)
	local bonusPercent = self:CalculateBonusPercent(payRate)
	local checkPay = ix.currency.NormalizeAmount(basePay * (1 + bonusPercent / 100))
	local nextBonus = self:GetNextPaycheckBonus(character)

	return {
		amount = ix.currency.NormalizeAmount(checkPay + nextBonus),
		checkPay = checkPay,
		basePay = ix.currency.NormalizeAmount(basePay),
		bonusPercent = bonusPercent,
		nextBonus = nextBonus,
		payRate = payRate,
		payAmount = payAmount
	}
end

function PLUGIN:CanCollectPaycheck(character)
	if (!self:HasPayrollSetup(character)) then
		return false, "not_setup"
	end

	local nextPay = character:GetData("wageNextPay")

	if (nextPay and isnumber(nextPay) and os.time() < nextPay) then
		return false, "cooldown", nextPay
	end

	return true
end
