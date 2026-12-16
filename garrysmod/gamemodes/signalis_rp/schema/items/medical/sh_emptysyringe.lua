ITEM.name = "Medical Syringe Pack"
ITEM.model = "models/medical/signalis_med_syringe/signalis_med_syringe.mdl"
ITEM.category = "Medical"
ITEM.description = "A neatly wrapped packet of syringes. They're sterile and ready to be filled with whatever the situation requires."
ITEM.price = 15
ITEM.flag = "V"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.15
ITEM.addHealth = 0

-- How many syringes are in this packet by default.
ITEM.quantity = 3
ITEM.maxQuantity = 3
-- UniqueID of the single syringe item to give.

ITEM.syringeItemID = "syringe"
function ITEM:GetName()
	return self.name
end

function ITEM:GetDescription()
	local quantity = self:GetData("quantity", self.quantity)
	if quantity and quantity > 0 then
		local label = (quantity == 1) and "syringe" or "syringes"
		return self.description .. " " .. quantity .. " " .. label .. " remaining."
	end
	return self.description
end
ITEM.functions.TakeSyringe = {
	name = "Take Syringe",
	OnRun = function(itemTable)
		local client = itemTable.player
		if not IsValid(client) then return false end
		local character = client:GetCharacter()
		if not character then return false end
		local inventory = character:GetInventory()
		if not inventory then return false end
		local quantity = itemTable:GetData("quantity", itemTable.quantity)
		if not quantity or quantity <= 0 then
			client:Notify("No syringes remaining in the packet.")
			return false
		end
		-- Consume one use.
		quantity = quantity - 1
		itemTable:SetData("quantity", quantity)
		-- Try to give syringe directly.
		local given = inventory:Add(itemTable.syringeItemID or "syringe")
		if not given then
			-- Inventory full fallback: spawn near player.
			local spawnPos = client:GetPos() + client:GetForward() * 20 + Vector(0, 0, 10)
			ix.item.Spawn(itemTable.syringeItemID or "syringe", spawnPos)
		end
		if quantity <= 0 then
			client:Notify("You took the last syringe from the packet.")
			return true -- consume packet item
		end
		client:Notify("You took a syringe. " .. quantity .. " remaining.")
		return false -- keep packet item
	end,
	OnCanRun = function(itemTable)
		local quantity = itemTable:GetData("quantity", itemTable.quantity)
		return quantity and quantity > 0
	end
}