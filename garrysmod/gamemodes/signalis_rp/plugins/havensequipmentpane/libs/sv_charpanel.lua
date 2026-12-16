if (!SERVER) then return end

util.AddNetworkString("ixCharPanelSync")
util.AddNetworkString("ixCharPanelReceiveItem")
util.AddNetworkString("ixCharPanelSet")
util.AddNetworkString("ixCharPanelTransfer")
util.AddNetworkString("ixCharPanelRemove")

function ix.charPanel.RestoreCharPanel(panelID, callback)
	if (!isnumber(panelID) or panelID < 0) then
		error("Attempt to restore character panel with an invalid ID!")
	end

	ix.charPanel.CreatePanel(panelID)

	local query = mysql:Select("ix_items")
		query:Select("item_id")
		query:Select("inventory_id")
		query:Select("panel_id")
		query:Select("unique_id")
		query:Select("data")
		query:Select("character_id")
		query:Select("player_id")
		query:Where("panel_id", panelID)
		query:Callback(function(result)
			if (istable(result) and #result > 0) then
				local equippedSlots = {}

				for _, row in ipairs(result) do
					local itemPanelID = tonumber(row.panel_id)

					if (!itemPanelID) then
						continue
					end

					local itemID = tonumber(row.item_id)
					local data = util.JSONToTable(row.data or "[]")
					local characterID = tonumber(row.character_id)
					local playerID = tostring(row.player_id)

					if (itemID) then
						local restoredItem = ix.item.New(row.unique_id, itemID)

						if (restoredItem) then
							restoredItem.data = data or {}
							restoredItem.invID = 0
							restoredItem.panelID = panelID
							restoredItem.characterID = characterID
							restoredItem.playerID = (playerID == "" or playerID == "NULL") and nil or playerID

							if (restoredItem.outfitCategory) then
								equippedSlots[restoredItem.outfitCategory] = restoredItem
							end
						end
					end
				end

				ix.charPanels[panelID].slots = equippedSlots
			end

			if (callback) then
				callback(ix.charPanels[panelID])
			end
		end)
	query:Execute()
end

function ix.charPanel.HasIntegrity(client, item, invID, panelID, checkInventory)
	local inventory = ix.item.inventories[invID or 0]
	local charPanel = ix.charPanels[panelID or 0]

	if (!client:GetCharacter()) then
		return false
	end

	if (!inventory or !charPanel) then
		return false
	end

	if (!inventory:OnCheckAccess(client) and !charPanel:OnCheckAccess(client)) then
		return false
	end

	if (isnumber(item)) then
		item = ix.item.instances[item]

		if (!item) then
			return false
		end
	end

	if (checkInventory and !inventory:GetItemByID(item.id)) then
		return false
	end

	return true
end

net.Receive("ixCharPanelReceiveItem", function(length, client)
	local itemID = net.ReadUInt(32)
	local invID = net.ReadUInt(32)
	local panelID = net.ReadUInt(32)

	if (!ix.charPanel.HasIntegrity(client, itemID, invID, panelID, true)) then
		return
	end

	local charPanel = ix.charPanels[panelID]
	local item = ix.item.instances[itemID]

	if (!charPanel or !item or !item.outfitCategory) then
		return
	end

	-- Equipping in combat costs Interact actions (2 from a backpack, 1 from the
	-- main inventory) and armor cannot be equipped at all. The client shows a
	-- consent prompt and pre-pays via ixSf2eInteractPermit; this is the
	-- authoritative check.
	if (client:GetNWBool("ixSf2eInCombat", false)) then
		local isArmor = item.sfArmorCategory ~= nil
			or string.lower(tostring(item.category or "")) == "armor"

		if (isArmor) then
			client:Notify("Armor cannot be equipped in combat.")
			return
		end

		local char = client:GetCharacter()
		local bagUI = ix.haven and ix.haven.bagUI
		local fromBag = bagUI and bagUI.CharacterOwnsBagInventory
			and bagUI.CharacterOwnsBagInventory(char, item.invID) == true

		if (!rpg or !rpg.ConsumeInteractPermit
			or !rpg.ConsumeInteractPermit(client, "equip", {itemID = itemID})) then
			client:Notify("Equipping in combat costs an Interact action" .. (fromBag and " (2 from your backpack)." or "."))
			return
		end
	end

	charPanel:Add(item.id, {}, item.outfitCategory)
end)

net.Receive("ixCharPanelTransfer", function(length, client)
	local itemID = net.ReadUInt(32)
	local invID = net.ReadUInt(32)
	local panelID = net.ReadUInt(32)
	local x, y = net.ReadUInt(6), net.ReadUInt(6)

	if (ix.charPanel.HasIntegrity(client, itemID, invID, panelID, false)) then
		local charPanel = ix.charPanels[panelID]
		local item = ix.item.instances[itemID]

		if (charPanel and item) then
			local result, reason = charPanel:Transfer(item.id, invID, x, y)

			-- Refused (no room, not allowed, ...): the item stays equipped. The client already
			-- cleared its slot optimistically, so push the real pane state back.
			if (result == false) then
				local messages = {
					noFit = "There is no room for that.",
					notAllowed = "You can't put that there.",
					invalidInventory = "That isn't a valid place to put it.",
					notEquipped = "That item isn't equipped."
				}

				client:Notify(messages[reason] or "You can't take that off right now.")
				charPanel:Sync(client, true)
			end
		end
	end
end)
