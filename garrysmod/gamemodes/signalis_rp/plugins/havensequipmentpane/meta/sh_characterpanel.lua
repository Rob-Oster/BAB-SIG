local META = ix.meta.charPanel or {}
META.__index = META
META.slots = META.slots or {}
META.vars = META.vars or {}
META.receivers = META.receivers or {}

function META:__tostring()
	return "charpanel[" .. (self.id or 0) .. "]"
end

function META:GetID()
	return self.id or 0
end

function META:GetOwner()
	for _, v in ipairs(player.GetAll()) do
		if (v:GetCharacter() and v:GetCharacter().id == self.owner) then
			return v
		end
	end
end

function META:HasEquipped()
	for _ in pairs(self.slots) do
		return true
	end

	return false
end

function META:GetItems()
	local items = {}

	for _, v in pairs(self.slots) do
		local item = ix.charPanel.ResolveSlotItem(v)

		if (item) then
			items[#items + 1] = item
		end
	end

	return items
end

function META:SetOwner(owner, fullUpdate)
	if (type(owner) == "Player" and owner:GetCharacter()) then
		owner = owner:GetCharacter():GetID()
	elseif (!isnumber(owner)) then
		return
	end

	if (SERVER) then
		if (fullUpdate) then
			for _, v in ipairs(player.GetAll()) do
				if (v:GetCharacter() and v:GetCharacter():GetID() == owner) then
					self:Sync(v, true)
					break
				end
			end
		end

		local query = mysql:Update("ix_charpanels")
			query:Update("character_id", owner)
			query:Where("panel_id", self:GetID())
		query:Execute()
	end

	self.owner = owner
end

function META:OnCheckAccess(client)
	for _, v in ipairs(self:GetReceivers()) do
		if (v == client) then
			return true
		end
	end

	return false
end

function META:GetItemAt(category)
	if (self.slots and self.slots[category]) then
		return self.slots[category]
	end
end

function META:Remove(id)
	for k, item in pairs(self.slots) do
		if (item and item.id == id) then
			self.slots[k] = nil
		end
	end

	if (SERVER) then
		local receivers = self:GetReceivers()

		if (istable(receivers)) then
			net.Start("ixCharPanelRemove")
				net.WriteUInt(id, 32)
				net.WriteUInt(self:GetID(), 32)
			net.Send(receivers)
		end
	end
end

function META:AddReceiver(client)
	self.receivers[client] = true
end

function META:RemoveReceiver(client)
	self.receivers[client] = nil
end

function META:GetReceivers()
	local result = {}

	if (self.receivers) then
		for k in pairs(self.receivers) do
			if (IsValid(k) and k:IsPlayer()) then
				result[#result + 1] = k
			end
		end
	end

	return result
end

if (SERVER) then
	local function filterCharPanelItemData(data, uniqueID)
		if (ix.spy and isfunction(ix.spy.FilterItemDataForClient)) then
			return ix.spy.FilterItemDataForClient(data, uniqueID)
		end

		return data
	end

	function META:SendSlot(category, item)
		local receivers = self:GetReceivers()
		local sendData = {}

		if (item and istable(item.data) and !table.IsEmpty(item.data)) then
			sendData = filterCharPanelItemData(item.data, item.uniqueID)
		end

		net.Start("ixCharPanelSet")
			net.WriteUInt(self:GetID(), 32)
			net.WriteString(category)
			net.WriteString(item and item.uniqueID or "")
			net.WriteUInt(item and item.id or 0, 32)
			net.WriteUInt(self.owner or 0, 32)
			net.WriteTable(sendData)
		net.Send(receivers)
	end

	function META:Add(uniqueID, data, category)
		local client = self:GetOwner()
		local item = isnumber(uniqueID) and ix.item.instances[uniqueID] or ix.item.list[uniqueID]

		if (!item or !category) then
			return false, "invalidItem"
		end

		if (!isnumber(uniqueID)) then
			return false, "invalidItem"
		end

		local equipPlugin = ix.plugin.Get("havensequipmentpane")

		if (equipPlugin and equipPlugin.CanEquipItemOnCharPanel) then
			local ok = equipPlugin:CanEquipItemOnCharPanel(self, item)

			if (!ok) then
				if (IsValid(client)) then
					client:Notify("That equipment slot is already occupied.")
				end

				return false, "slotTaken"
			end
		elseif (self:GetItemAt(category)) then
			if (IsValid(client)) then
				client:Notify("That equipment slot is already occupied.")
			end

			return false, "slotTaken"
		end

		local curInv = ix.item.inventories[item.invID or 0]

		if (curInv) then
			curInv:Remove(item.id, false, true, true)
		end

		item.invID = 0
		item.panelID = self:GetID()
		self.slots[category] = item

		local query = mysql:Update("ix_items")
			query:Update("inventory_id", 0)
			query:Update("panel_id", self:GetID())
			query:Where("item_id", item.id)
		query:Execute()

		if (!ix.item.inventories[0]) then
			ix.item.inventories[0] = ix.item.inventories[0] or {}
		end

		ix.item.inventories[0][item.id] = item

		hook.Run("CharPanelItemEquipped", client, item)
		self:SendSlot(category, item)

		return category, self:GetID()
	end

	function META:Transfer(uniqueID, invID, x, y)
		local item = isnumber(uniqueID) and ix.item.instances[uniqueID] or nil
		local inventory = ix.item.inventories[invID or 0]
		local world = 0

		if (!item) then
			return false, "invalidItem"
		end

		local client = self:GetOwner()

		-- Find the slot this item is actually equipped in; refuse anything that is not.
		local equippedCategory

		for category, entry in pairs(self.slots) do
			local slotItem = ix.charPanel.ResolveSlotItem(entry)

			if (slotItem and slotItem.id == item.id) then
				equippedCategory = category
				break
			end
		end

		if (!equippedCategory) then
			return false, "notEquipped"
		end

		-- Validate the destination BEFORE touching the slot. Previously the item was removed
		-- from the pane first, so any refusal (no room, blocked transfer, bad inventory)
		-- left it equipped nowhere and stored nowhere.
		local targetInv, placeX, placeY

		if (invID and invID != world) then
			if (!inventory) then
				return false, "invalidInventory"
			end

			if (hook.Run("CanTransferItem", item, ix.item.inventories[0], inventory) == false) then
				return false, "notAllowed"
			end

			if (inventory.vars and inventory.vars.isBag and item.isBag and item.AllowItemNesting != true) then
				return false, "notAllowed"
			end

			if (inventory.AcceptsItem and !inventory:AcceptsItem(item)) then
				return false, "notAllowed"
			end

			if (x and y and x > 0 and y > 0 and inventory:CanItemFit(x, y, item.width, item.height)) then
				targetInv, placeX, placeY = inventory, x, y
			else
				local fitX, fitY, bagInv = inventory:FindEmptySlot(item.width, item.height, nil, item)

				if (!fitX or !fitY) then
					return false, "noFit"
				end

				targetInv, placeX, placeY = bagInv or inventory, fitX, fitY
			end
		end

		hook.Run("CharPanelItemUnequipped", client, item)
		self:Remove(item.id)

		if (!invID or invID == world) then
			item.invID = world
			item.panelID = nil

			if (!ix.item.inventories[world]) then
				ix.item.inventories[world] = {}
			end

			ix.item.inventories[world][item.id] = item

			local query = mysql:Update("ix_items")
				query:Update("inventory_id", world)
				query:Update("panel_id", 0)
				query:Where("item_id", item.id)
			query:Execute()

			return item:Spawn(client)
		end

		-- Destination and slot were validated above, so this always has somewhere to put it.
		if (IsValid(client)) then
			targetInv:AddReceiver(client)
		end

		item.gridX = placeX
		item.gridY = placeY
		item.invID = targetInv:GetID()
		item.panelID = nil

		for x2 = 0, (item.width or 1) - 1 do
			local index = placeX + x2

			for y2 = 0, (item.height or 1) - 1 do
				targetInv.slots[index] = targetInv.slots[index] or {}
				targetInv.slots[index][placeY + y2] = item
			end
		end

		if (ix.item.inventories[world]) then
			ix.item.inventories[world][item.id] = nil
		end

		-- Always clear panel_id in the database. It used to stay set when the item was placed
		-- automatically, so after a relog the item was restored onto the equipment pane AND
		-- still referenced by its inventory slot, which is how bags/items "disappeared".
		if (!targetInv.noSave) then
			local query = mysql:Update("ix_items")
				query:Update("inventory_id", targetInv:GetID())
				query:Update("panel_id", 0)
				query:Update("x", placeX)
				query:Update("y", placeY)
				query:Where("item_id", item.id)
			query:Execute()
		end

		targetInv:SendSlot(placeX, placeY, item)

		-- Same follow-up a normal inventory transfer does (bag receivers/owner, carry weight,
		-- slot re-send).
		if (item.OnTransferred) then
			local ok, err = pcall(item.OnTransferred, item, ix.item.inventories[world] or {}, targetInv)

			if (!ok) then
				ErrorNoHalt("[CharPanel] OnTransferred failed for " .. tostring(item.uniqueID) .. ": " .. tostring(err) .. "\n")
			end
		end

		hook.Run("OnItemTransferred", item, ix.item.inventories[world] or {}, targetInv)

		return placeX, placeY, targetInv:GetID()
	end

	function META:Sync(receiver, fullUpdate, func)
		local slots = {}

		for k, item in pairs(self.slots) do
			if (istable(item) and item.id) then
				slots[#slots + 1] = {item.uniqueID, item.id, item.outfitCategory or k, filterCharPanelItemData(item.data, item.uniqueID)}
			end
		end

		net.Start("ixCharPanelSync")
			net.WriteTable(slots)
			net.WriteUInt(self:GetID(), 32)
			net.WriteUInt(self.owner or 0, 32)
			net.WriteTable(self.vars or {})
		if (istable(receiver)) then
			net.Send(receiver)
		elseif (IsValid(receiver)) then
			net.Send(receiver)
		else
			net.Broadcast()
		end

		for _, v in pairs(self:GetItems()) do
			v:Call("OnSendData", receiver)
		end

		if (func) then
			func()
		end
	end
end

ix.meta.charPanel = META
