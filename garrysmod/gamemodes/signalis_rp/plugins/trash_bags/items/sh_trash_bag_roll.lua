ITEM.name = "Trash Bag Roll"
ITEM.description = "A roll of trash bags. Unpack to get individual garbage bags."
ITEM.model = Model("models/mulsack.mdl")
ITEM.width = 2
ITEM.height = 2
ITEM.category = "Tools"
ITEM.weight = 0.5

-- Default quantity
ITEM.quantity = 10
ITEM.maxQuantity = 10

-- Ensure name doesn't show quantity
function ITEM:GetName()
	return self.name
end

-- Display description with remaining count
function ITEM:GetDescription()
	local quantity = self:GetData("quantity", self.quantity)
	if quantity and quantity > 0 then
		return self.description .. " " .. quantity .. " bags remaining."
	end
	return self.description
end

-- Get weight based on quantity
function ITEM:GetWeight()
	local quantity = self:GetData("quantity", self.quantity)
	local baseWeight = 0.05 -- Weight per bag
	local boxWeight = 0.1 -- Weight of empty box
	return (quantity * baseWeight) + boxWeight
end

ITEM.functions.Take = {
	name = "Take One",
	OnRun = function(itemTable)
		local client = itemTable.player
		if not IsValid(client) then return false end
		
		local character = client:GetCharacter()
		if not character then return false end
		
		local inventory = character:GetInventory()
		if not inventory then return false end
		
		-- Get current quantity
		local quantity = itemTable:GetData("quantity", itemTable.quantity)
		if not quantity or quantity <= 0 then
			client:Notify("No bags remaining in the roll.")
			return false
		end
		
		-- Decrement quantity first to ensure it updates
		quantity = quantity - 1
		itemTable:SetData("quantity", quantity)
		
		-- Try to add one bag to inventory
		local bag = inventory:Add("garbage")
		
		if bag then
			-- Successfully added to inventory
			-- If no bags left, replace with empty box
			if quantity <= 0 then
				-- Try to add empty box to inventory
				local emptyBox = inventory:Add("trash_bag_roll_empty")
				if not emptyBox then
					-- If inventory is full (e.g., the garbage bag filled it), spawn on ground
					local emptyBoxPos = client:GetPos() + client:GetForward() * 20 + Vector(0, 0, 10)
					ix.item.Spawn("trash_bag_roll_empty", emptyBoxPos)
				end
				client:Notify("Took the last bag from the roll.")
				return true -- Remove the roll and replace with empty box
			else
				client:Notify("Took a trash bag. " .. quantity .. " bags remaining.")
				return false -- Keep the roll
			end
		else
			-- Inventory is full, spawn on ground
			local spawnPos = client:GetPos() + client:GetForward() * 20 + Vector(0, 0, 10)
			ix.item.Spawn("garbage", spawnPos)
			
			-- Send notification immediately when inventory is full
			if quantity <= 0 then
				client:Notify("Took a trash bag (inventory full, bag spawned on ground). This was the last bag from the roll.")
			else
				client:Notify("Took a trash bag (inventory full, bag spawned on ground). " .. quantity .. " bags remaining.")
			end
			
			-- If no bags left, replace with empty box
			if quantity <= 0 then
				-- Try to add empty box to inventory
				local emptyBox = inventory:Add("trash_bag_roll_empty")
				if not emptyBox then
					-- If inventory is full, spawn on ground
					local emptyBoxPos = client:GetPos() + client:GetForward() * 20 + Vector(0, 0, 10)
					ix.item.Spawn("trash_bag_roll_empty", emptyBoxPos)
				end
				return true -- Remove the roll and replace with empty box
			else
				return false -- Keep the roll
			end
		end
	end,
	OnCanRun = function(itemTable)
		local quantity = itemTable:GetData("quantity", itemTable.quantity)
		return quantity and quantity > 0
	end
}


