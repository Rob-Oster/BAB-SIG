
ITEM.name = "Drinkable Base"
ITEM.model = "models/props/cs_office/water_bottle.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Consumables"
ITEM.description = "Base drinkable item"

ITEM.addHunger = 0
ITEM.addThirst = 0
ITEM.addHealth = 0
ITEM.addStamina = 0
ITEM.eatSound = nil

if (CLIENT) then
	local NEED_GREEN = Color(90, 200, 110)
	local NEED_RED = Color(220, 90, 90)

	local function addNeedRow(tooltip, afterKey, rowId, label, amount)
		amount = tonumber(amount) or 0

		if (amount == 0) then
			return afterKey
		end

		local row = tooltip:AddRowAfter(afterKey, rowId)

		if (!row) then
			return afterKey
		end

		local sign = amount > 0 and "+" or ""
		row:SetText(string.format("%s: %s%d", label, sign, amount))
		row:SetBackgroundColor(Color(0, 0, 0, 0))
		row:SetTextColor(amount < 0 and NEED_GREEN or NEED_RED)
		row:SizeToContents()

		return rowId
	end

	function ITEM:PopulateTooltip(tooltip, ...)
		if (self.canThermoConsume or self.fluidCapacity) then
			return
		end

		local hunger = self.GetData and self:GetData("addHunger", self.addHunger) or self.addHunger
		local thirst = self.GetData and self:GetData("addThirst", self.addThirst) or self.addThirst
		local anchor = "description"

		if (tooltip.GetRow and !tooltip:GetRow("description") and tooltip:GetRow("name")) then
			anchor = "name"
		end

		anchor = addNeedRow(tooltip, anchor, "needHunger", "Hunger", hunger)
		addNeedRow(tooltip, anchor, "needThirst", "Thirst", thirst)
	end
end

ITEM.functions.Drink = {
	OnRun = function(itemTable)
		local hunger = itemTable:GetData("addHunger", itemTable.addHunger)
		local thirst = itemTable:GetData("addThirst", itemTable.addThirst)
		local eatSound = itemTable:GetData("eatSound", itemTable.eatSound)
		local addStamina = itemTable:GetData("addStamina", itemTable.addStamina)

		local client = itemTable.player

		if ix.config.Get("hungerThirstSystemEnabled", true) then
			if client.thirst / client:GetMaxThirst() > 0.9 then
				client:NotifyLocalized("You don't need to drink right now.")
				return false
			end

			client:AddHunger(hunger)
			client:AddThirst(thirst)
		end

		client:RestoreStamina(addStamina)

		if eatSound then
			client:EmitSound(eatSound)
		end

		client:SetHealth(math.min(client:Health() + itemTable.addHealth, client:GetMaxHealth()))

		return true
	end,
}
