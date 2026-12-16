local function GetPlugin()
	return ix.plugin.Get("havensequipmentpane")
end

ix.charPanel = ix.charPanel or {}
ix.charPanel.pendingSync = ix.charPanel.pendingSync or {}

local function ApplyCharPanelSync(slots, id, ownerCharID, vars)
	local character

	if (ownerCharID and ownerCharID > 0) then
		character = ix.char.loaded[ownerCharID]
	end

	if (!character and IsValid(LocalPlayer())) then
		local active = LocalPlayer():GetCharacter()

		if (active and (!ownerCharID or ownerCharID == 0 or active:GetID() == ownerCharID)) then
			character = active
		end
	end

	if (!character) then
		ix.charPanel.pendingSync[ownerCharID or 0] = {
			slots = slots,
			id = id,
			ownerCharID = ownerCharID,
			vars = vars
		}

		return false
	end

	if (ix.haven.invShell and ix.haven.invShell.EnsureCharacterInventoryRef) then
		ix.haven.invShell.EnsureCharacterInventoryRef(character)
	end

	local charPanel = ix.charPanel.CreatePanel(id)

	charPanel.slots = {}
	charPanel.vars = vars or {}

	for _, v in ipairs(slots or {}) do
		local itemID = tonumber(v[2])
		local uniqueID = v[1]
		local item

		if (itemID and ix.item.instances[itemID] and ix.item.instances[itemID].uniqueID == uniqueID) then
			item = ix.item.instances[itemID]
		elseif (uniqueID and itemID) then
			item = ix.item.New(uniqueID, itemID)
		end

		if (item) then
			item.data = table.Merge(item.data or {}, istable(v[4]) and v[4] or {})
			item.panelID = id
			item.invID = 0
			charPanel.slots[v[3]] = item
		end
	end

	for category, entry in pairs(charPanel.slots) do
		if (!ix.charPanel.ResolveSlotItem(entry)) then
			charPanel.slots[category] = nil
		end
	end

	character.vars.charPanel = charPanel
	ix.charPanel.pendingSync[character:GetID()] = nil
	ix.charPanel.pendingSync[0] = nil

	local plugin = GetPlugin()

	if (plugin and plugin.RefreshInventoryEquipmentPane) then
		plugin:RefreshInventoryEquipmentPane()
	end

	return true
end

function ix.charPanel.TryApplyPending(characterID)
	local pending = ix.charPanel.pendingSync[characterID] or ix.charPanel.pendingSync[0]

	if (!pending) then
		return false
	end

	return ApplyCharPanelSync(pending.slots, pending.id, pending.ownerCharID, pending.vars)
end

net.Receive("ixCharPanelSync", function()
	local slots = net.ReadTable()
	local id = net.ReadUInt(32)
	local ownerCharID = net.ReadUInt(32)
	local vars = net.ReadTable()

	ApplyCharPanelSync(slots, id, ownerCharID, vars)
end)

hook.Add("CharacterLoaded", "HavenEquipPanePendingSync", function(character)
	if (!character or character:GetPlayer() != LocalPlayer()) then
		return
	end

	ix.charPanel.TryApplyPending(character:GetID())
end)

net.Receive("ixCharPanelSet", function()
	local panelID = net.ReadUInt(32)
	local category = net.ReadString()
	local uniqueID = net.ReadString()
	local id = net.ReadUInt(32)
	local owner = net.ReadUInt(32)
	local data = net.ReadTable()

	local character = owner != 0 and ix.char.loaded[owner] or LocalPlayer():GetCharacter()
	local charPanel = ix.charPanels[panelID]

	if (!character or !charPanel) then
		return
	end

	local item

	if (uniqueID != "" and id != 0) then
		if (ix.item.instances[id] and ix.item.instances[id].uniqueID == uniqueID) then
			item = ix.item.instances[id]
		else
			item = ix.item.New(uniqueID, id)
		end

		if (item) then
			item.data = table.Merge(item.data or {}, data or {})
			item.panelID = panelID
			item.invID = 0
		end
	end

	charPanel.slots[category] = item

	local panel = ix.gui.charPanel

	if (!IsValid(panel)) then
		return
	end

	if (item) then
		local plugin = GetPlugin()
		local slotKey = plugin and plugin:GetEquipmentSlotKey(category)
		local icon = panel:AddIcon(
			item,
			ix.charPanel.GetItemDisplayModel(item),
			category,
			ix.charPanel.GetItemDisplaySkin(item)
		)

		if (IsValid(icon)) then
			if (icon.SetHelixTooltip) then
				icon:SetHelixTooltip(function(tooltip)
					ix.hud.PopulateItemTooltip(tooltip, item)
				end)
			end

			icon.itemID = item.id
			panel.panels[item.id] = icon

			if (slotKey and panel.slots and panel.slots[slotKey]) then
				panel.slots[slotKey].isEmpty = false
			end

			if (panel.SyncSlotEmptyStates) then
				panel:SyncSlotEmptyStates()
			end
		end
	end
end)

net.Receive("ixCharPanelRemove", function()
	local id = net.ReadUInt(32)
	local panelID = net.ReadUInt(32)
	local charPanel = ix.charPanels[panelID]

	if (!charPanel) then
		return
	end

	charPanel:Remove(id)

	local panel = ix.gui.charPanel

	if (!IsValid(panel)) then
		return
	end

	local icon = panel.panels[id]

	if (IsValid(icon)) then
		for _, slot in pairs(panel.slots or {}) do
			if (IsValid(slot) and slot.item == icon) then
				slot.item = nil
				slot.isEmpty = true
			end
		end

		icon:Remove()
		panel.panels[id] = nil

		if (panel.SyncSlotEmptyStates) then
			panel:SyncSlotEmptyStates()
		end
	end
end)
