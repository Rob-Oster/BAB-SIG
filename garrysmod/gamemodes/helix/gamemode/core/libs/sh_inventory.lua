
--[[--
Inventory manipulation and helper functions.
]]
-- @module ix.inventory

ix.inventory = ix.inventory or {}

ix.util.Include("helix/gamemode/core/meta/sh_inventory.lua")

--- Retrieves an inventory table.
-- @realm shared
-- @number invID Index of the inventory
-- @treturn Inventory Inventory table
function ix.inventory.Get(invID)
	return ix.item.inventories[invID]
end

function ix.inventory.Create(width, height, id)
	local inventory = ix.meta.inventory:New(id, width, height)
		ix.item.inventories[id] = inventory
	return inventory
end

--- Loads an inventory and associated items from the database into memory. If you are passing a table into `invID`, it
-- requires a table where the key is the inventory ID, and the value is a table of the width and height values. See below
-- for an example.
-- @realm server
-- @param invID Inventory ID or table of inventory IDs
-- @number width Width of inventory (this is not used when passing a table to `invID`)
-- @number height Height of inventory (this is not used when passing a table to `invID`)
-- @func callback Function to call when inventory is restored
-- @usage ix.inventory.Restore({
-- 	[10] = {5, 5},
-- 	[11] = {7, 4}
-- })
-- -- inventories 10 and 11 with sizes (5, 5) and (7, 4) will be loaded
function ix.inventory.Restore(invID, width, height, callback)
	local inventories = {}

	-- Restoring an inventory that is already loaded (a character load after someone
	-- opened the container holding that bag, or a no-cache rejoin) must not reset
	-- who is viewing it or shrink it, and its items are rebuilt from the database below.
	local function createForRestore(id, w, h)
		local previous = ix.item.inventories[id]

		if (istable(previous) and previous.slots) then
			w = math.max(tonumber(w) or 0, tonumber(previous.w) or 0)
			h = math.max(tonumber(h) or 0, tonumber(previous.h) or 0)
		end

		local inventory = ix.inventory.Create(w, h, id)

		if (istable(previous) and previous.slots and previous != inventory) then
			inventory.slots = previous.slots
			inventory.owner = previous.owner
			inventory.noSave = previous.noSave
			inventory.storageInfo = previous.storageInfo

			if (istable(previous.vars)) then
				inventory.vars = inventory.vars or {}

				for k, v in pairs(previous.vars) do
					if (inventory.vars[k] == nil) then
						inventory.vars[k] = v
					end
				end
			end

			if (istable(previous.receivers)) then
				inventory.receivers = inventory.receivers or {}

				for k, v in pairs(previous.receivers) do
					inventory.receivers[k] = v
				end
			end
		end

		return w, h
	end

	if (!istable(invID)) then
		if (!isnumber(invID) or invID < 0) then
			error("Attempt to restore inventory with an invalid ID!")
		end

		local w, h = createForRestore(invID, width, height)
		inventories[invID] = {w, h}
	else
		for k, v in pairs(invID) do
			local w, h = createForRestore(k, v[1], v[2])
			inventories[k] = {w, h}
		end
	end

	local query = mysql:Select("ix_items")
		query:Select("item_id")
		query:Select("inventory_id")
		query:Select("unique_id")
		query:Select("data")
		query:Select("character_id")
		query:Select("player_id")
		query:Select("x")
		query:Select("y")
		query:WhereIn("inventory_id", table.GetKeys(inventories))
		query:Callback(function(result)
			local invSlots = {}

			if (istable(result) and #result > 0) then
				for _, item in ipairs(result) do
					local itemInvID = tonumber(item.inventory_id)
					local invInfo = inventories[itemInvID]

					if (!itemInvID or !invInfo) then
						-- don't restore items with an invalid inventory id or type
						continue
					end

					local inventory = ix.item.inventories[itemInvID]
					local x, y = tonumber(item.x), tonumber(item.y)
					local itemID = tonumber(item.item_id)
					local data = util.JSONToTable(item.data or "[]")
					local characterID, playerID = tonumber(item.character_id), tostring(item.player_id)

					if (itemID) then
						local wasLive = ix.item.instances[itemID] != nil
						local item2 = ix.item.New(item.unique_id, itemID)

						-- Only skip a row when this item is live in a different inventory that
						-- is not part of this restore. Inventories in this batch are being rebuilt,
						-- so their items must be placed again or the inventory comes back empty.
						if (item2 and wasLive and item2.invID and item2.invID != itemInvID and !inventories[item2.invID]) then
							local liveInv = ix.item.inventories[item2.invID]

							if (item2.invID == 0) then
								if (IsValid(item2.GetEntity and item2:GetEntity())) then
									continue
								end
							elseif (istable(liveInv) and liveInv.slots and liveInv.GetItemByID and liveInv:GetItemByID(itemID, true)) then
								continue
							end
						end

						if (item2) then
							invSlots[itemInvID] = invSlots[itemInvID] or {}
							local slots = invSlots[itemInvID]

							item2.data = data or {}
							item2.invID = itemInvID
							item2.characterID = characterID
							item2.playerID = (playerID == "" or playerID == "NULL") and nil or playerID

							if (item2.ApplyGridOrientation) then
								item2:ApplyGridOrientation()
							end

							local footprintW = item2.width or 1
							local footprintH = item2.height or 1
							local invW, invH = inventory.w, inventory.h

							local function footprintFits(originX, originY, width, height)
								if (originX < 1 or originY < 1 or originX + width - 1 > invW or originY + height - 1 > invH) then
									return false
								end

								for offsetX = 0, width - 1 do
									for offsetY = 0, height - 1 do
										local column = slots[originX + offsetX]

										if (column and column[originY + offsetY]) then
											return false
										end
									end
								end

								return true
							end

							local function findSpot(width, height)
								if (width > invW or height > invH) then
									return
								end

								for spotY = 1, invH - (height - 1) do
									for spotX = 1, invW - (width - 1) do
										if (footprintFits(spotX, spotY, width, height)) then
											return spotX, spotY
										end
									end
								end
							end

							local placeX, placeY = x, y
							local moved = false
							local flipped = false

							if (!placeX or !placeY or !footprintFits(placeX, placeY, footprintW, footprintH)) then
								placeX, placeY = findSpot(footprintW, footprintH)

								if (!placeX and footprintW != footprintH and item2.ApplyGridOrientation) then
									item2.data.rotated = !item2:GetData("rotated", false)
									item2:ApplyGridOrientation()
									footprintW, footprintH = item2.width or 1, item2.height or 1
									placeX, placeY = findSpot(footprintW, footprintH)

									if (placeX) then
										flipped = true
									else
										item2.data.rotated = !item2:GetData("rotated", false)
										item2:ApplyGridOrientation()
										footprintW, footprintH = item2.width or 1, item2.height or 1
									end
								end

								if (!placeX) then
									if (!wasLive) then
										ix.item.instances[itemID] = nil
									end

									ErrorNoHalt(string.format(
										"[Helix] Inventory %s has no room for item %s (%s). It is still saved.\n",
										tostring(itemInvID), tostring(itemID), tostring(item.unique_id)
									))
									continue
								end

								moved = true
							end

							item2.gridX = placeX
							item2.gridY = placeY

							for x2 = 0, footprintW - 1 do
								for y2 = 0, footprintH - 1 do
									slots[placeX + x2] = slots[placeX + x2] or {}
									slots[placeX + x2][placeY + y2] = item2
								end
							end

							if (moved and !inventory.noSave) then
								local update = mysql:Update("ix_items")
									update:Update("x", placeX)
									update:Update("y", placeY)
									update:Where("item_id", item2.id)
								update:Execute()

								if (flipped) then
									item2:SetData("rotated", item2:GetData("rotated", false))
								end
							end

							if (item2.OnRestored) then
								item2:OnRestored(item2, itemInvID)
							end
						end
					end
				end
			end

			for k, _ in pairs(inventories) do
				local inventory = ix.item.inventories[k]

				if (inventory) then
					inventory.slots = invSlots[k] or {}
				end
			end

			if (callback) then
				for k, _ in pairs(inventories) do
					callback(ix.item.inventories[k])
				end
			end
		end)
	query:Execute()
end

function ix.inventory.New(owner, invType, callback)
	local invData = ix.item.inventoryTypes[invType] or {w = 1, h = 1}

	local query = mysql:Insert("ix_inventories")
		query:Insert("inventory_type", invType)
		query:Insert("character_id", owner)
		query:Callback(function(result, status, lastID)
			local inventory = ix.inventory.Create(invData.w, invData.h, lastID)

			if (invType) then
				inventory.vars.isBag = invType
			end

			if (isnumber(owner) and owner > 0) then
				local character = ix.char.loaded[owner]
				local client = character:GetPlayer()

				inventory:SetOwner(owner)

				if (IsValid(client)) then
					inventory:Sync(client)
				end
			end

			if (callback) then
				callback(inventory)
			end
		end)
	query:Execute()
end

function ix.inventory.Register(invType, w, h, isBag)
	ix.item.inventoryTypes[invType] = {w = w, h = h}

	if (isBag) then
		ix.item.inventoryTypes[invType].isBag = invType
	end

	return ix.item.inventoryTypes[invType]
end
