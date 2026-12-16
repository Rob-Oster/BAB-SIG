
function ix.weight.CalculateWeight(character) -- Calculates the total weight of all items a character is carrying.
	local inventory = character:GetInventory()

	if (not inventory or not inventory.GetItems) then
		return 0
	end

	local weight = 0

	for i, v in pairs(inventory:GetItems()) do
		if (v:GetWeight()) then
			if v.ShouldCalculateWeight and v:ShouldCalculateWeight(v, character) != true then
				continue
			end
			weight = weight + v:GetWeight()
		end
	end

	return weight
end


function ix.weight.Update(character) -- Updates the specified character's current carry weight.
	if (not character) then
		return
	end

	character:SetData("carry", ix.weight.CalculateWeight(character))
end

function PLUGIN:CharacterLoaded(character) -- This is just a safety net to make sure the carry weight data is up-to-date.
	ix.weight.Update(character)
end

function PLUGIN:CanTransferItem(item, old, inv) -- When a player attempts to take an item out of a container.
	-- World drops use invID 0; inventories[0] may be nil or a plain table without .owner.
	if (not inv or not inv.owner or not item or not item.GetWeight) then
		return
	end

	if (item:GetWeight() and (old and old.owner != inv.owner)) then
		local character = ix.char.loaded[inv.owner]

		if (not character or not character.CanCarry) then
			return
		end

		if (!character:CanCarry(item)) then
			local client = character.GetPlayer and character:GetPlayer()

			if (IsValid(client)) then
				client:NotifyLocalized("You are carrying too much weight to take that.")
			end

			return false
		end
	end
end

function PLUGIN:OnItemTransferred(item, old, new)
	if (not item or not item.GetWeight or not item:GetWeight()) then
		return
	end

	-- World inventory is often a plain table without .owner.
	local oldOwner = istable(old) and old.owner or nil
	local newOwner = istable(new) and new.owner or nil

	if (oldOwner and not newOwner) then -- Removing item from inventory.
		local character = ix.char.loaded[oldOwner]

		if (character) then
			ix.weight.Update(character)
		end
	elseif (not oldOwner and newOwner) then -- Adding item to inventory.
		local character = ix.char.loaded[newOwner]

		if (character) then
			ix.weight.Update(character)
		end
	end
end

function PLUGIN:InventoryItemAdded(old, new, item)
	if not item or not item.GetWeight then
		return
	end

	if (item:GetWeight()) then
		if (not old and istable(new) and new.owner) then -- When an item is directly created in their inventory.
			local character = ix.char.loaded[new.owner]

			if (character) then
				ix.weight.Update(character)
			end
		end
	end
end

function PLUGIN:CanPlayerTakeItem(client, item)
	local character = client:GetCharacter()

	if (not character) then
		return
	end

	local itm = item.GetItemTable and item:GetItemTable() or item

	if (itm and itm.GetWeight and itm:GetWeight()) then
		if (!character:CanCarry(itm)) then
			client:NotifyLocalized("You are carrying too much weight to pick that up.")
			return false
		end
	end
end

function PLUGIN:CanPlayerTradeWithVendor(client, entity, uniqueID, selling)
	if (!selling) then
		local item = ix.item.list[uniqueID]
		local character = client:GetCharacter()

		if (item and item.GetWeight and item:GetWeight() and character and !character:CanCarry(item)) then
			client:NotifyLocalized("You are carrying too much weight to buy that.")
			return false
		end
	end
end

function PLUGIN:CharacterVendorTraded(client, entity, uniqueID, selling)
	local character = IsValid(client) and client:GetCharacter() or nil

	if (character and character.UpdateWeight) then
		character:UpdateWeight()
	elseif (character) then
		ix.weight.Update(character)
	end
end

-- Helix world inventory bucket; Transfer(nil) / drop indexes inventories[0].
hook.Add("InitializedPlugins", "ixWeightEnsureWorldInventory", function()
	ix.item = ix.item or {}
	ix.item.inventories = ix.item.inventories or {}
	ix.item.inventories[0] = ix.item.inventories[0] or {}
end)
