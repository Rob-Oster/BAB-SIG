local PANEL = {}
local PLUGIN = PLUGIN

ICON_RENDER_QUEUE = ICON_RENDER_QUEUE or {}

local EQUIP_BG_PATH = "havens/vgui/ui_main_inventory_equip.png"
local EQUIP_BG = Material(EQUIP_BG_PATH, "noclamp")

function PLUGIN:RenderNewIcon(panel, itemTable)
	local model = ix.charPanel.GetItemDisplayModel(itemTable)

	if ((itemTable.iconCam and !ICON_RENDER_QUEUE[string.lower(model)]) or itemTable.forceRender) then
		local iconCam = itemTable.iconCam

		iconCam = {
			cam_pos = iconCam.pos,
			cam_ang = iconCam.ang,
			cam_fov = iconCam.fov,
		}

		ICON_RENDER_QUEUE[string.lower(model)] = true

		panel.Icon:RebuildSpawnIconEx(iconCam)
	end
end

function PANEL:Init()
	ix.gui.charPanel = self

	local w, h = PLUGIN:GetEquipmentPaneSize()

	self:SetSize(w, h)
	self.panels = {}

	self:Receiver("ixInventoryItem", self.ReceiveDrop)
end

function PANEL:PerformLayout()
	local w, h = PLUGIN:GetEquipmentPaneSize()

	self:SetSize(w, h)
	self:LayoutEquipmentElements()

	if (IsValid(ix.gui.havenInventoryShell)) then
		ix.gui.havenInventoryShell:LayoutCornerButtons()
	end
end

function PANEL:LayoutEquipmentIcon(panel, slotKey)
	local layout = PLUGIN:GetEquipmentSlotLayout(slotKey)

	if (!layout or !IsValid(panel)) then
		return
	end

	panel.slotKey = slotKey
	panel:SetSize(layout.panelW, layout.panelH)
	panel:SetPos(layout.x, layout.y)
	panel:SetEquipmentImageBounds({
		x = layout.iconX,
		y = layout.iconY,
		w = layout.iconW,
		h = layout.iconH,
	})
end

function PANEL:LayoutEquipmentElements()
	for category, slot in pairs(self.slots or {}) do
		if (IsValid(slot)) then
			slot:ApplyLayout(PLUGIN:GetEquipmentSlotLayout(category))
		end
	end

	for _, panel in pairs(self.panels or {}) do
		if (IsValid(panel) and panel.slotKey) then
			self:LayoutEquipmentIcon(panel, panel.slotKey)
		end
	end
end

function PANEL:SyncSlotEmptyStates()
	for slotKey, slot in pairs(self.slots or {}) do
		if (!IsValid(slot)) then
			continue
		end

		slot.isEmpty = true
		slot.blockedBy = nil
		slot.item = nil
	end

	for _, panel in pairs(self.panels or {}) do
		if (!IsValid(panel) or !panel.slotKey) then
			continue
		end

		local slot = self.slots[panel.slotKey]

		if (IsValid(slot)) then
			slot.isEmpty = false
			slot.item = panel
		end

		local item = panel.itemTable or panel.GetItemTable and panel:GetItemTable()

		if (item) then
			for _, blockedKey in ipairs(PLUGIN:GetItemOccupiedSlotKeys(item)) do
				local blockedSlot = self.slots[blockedKey]

				if (IsValid(blockedSlot)) then
					blockedSlot.isEmpty = false
					blockedSlot.blockedBy = item
				end
			end
		end
	end
end

function PANEL:SetCharacter(character, charPanel)
	self.character = character
	self:SetCharPanel(charPanel or self:GetCharacter():GetCharPanel())
end

function PANEL:GetCharacter()
	return self.character
end

function PANEL:ReceiveDrop()
end

function PANEL:Think()
	local character = self:GetCharacter()

	if (!character) then
		return
	end

	local showSlots = hook.Run("CharPanelCanUse", character:GetPlayer()) != false

	self:ToggleSlots(showSlots)
end

function PANEL:ToggleSlots(bShow)
	for _, slot in pairs(self.slots or {}) do
		if (IsValid(slot)) then
			slot:SetVisible(bShow)
		end
	end
end

function PANEL:SetCharPanel(charPanel)
	if (!charPanel) then
		return
	end

	self.panelID = charPanel:GetID()
	self:BuildSlots()

	for category, entry in pairs(charPanel.slots) do
		local item = ix.charPanel.ResolveSlotItem(entry)

		if (!item) then
			if (entry != nil) then
				charPanel.slots[category] = nil
			end

			continue
		end

		if (entry != item) then
			charPanel.slots[category] = item
		end

		if (IsValid(self.panels[item.id])) then
			continue
		end

		local icon = self:AddIcon(
			item,
			ix.charPanel.GetItemDisplayModel(item),
			item.outfitCategory or category,
			ix.charPanel.GetItemDisplaySkin(item)
		)

		if (IsValid(icon)) then
			if (icon.SetHelixTooltip) then
				icon:SetHelixTooltip(function(tooltip)
					ix.hud.PopulateItemTooltip(tooltip, item)
				end)
			end

			icon.itemID = item.id
			self.panels[item.id] = icon
		end

		local slotKey = PLUGIN:GetEquipmentSlotKey(item.outfitCategory or category)

		if (slotKey and self.slots[slotKey]) then
			self.slots[slotKey].isEmpty = false
		end
	end

	self:SyncSlotEmptyStates()
end

function PANEL:GetIconPlacement(outfitCategory)
	local slotKey = PLUGIN:GetEquipmentSlotKey(outfitCategory)

	if (!slotKey) then
		return
	end

	return PLUGIN:GetEquipmentSlotLayout(slotKey)
end

function PANEL:BuildSlots()
	if (self.slots) then
		for _, slot in pairs(self.slots) do
			if (IsValid(slot)) then
				slot:Remove()
			end
		end
	end

	self.slots = {}

	for category, slotDef in pairs(PLUGIN.equipmentSlots) do
		if (!slotDef.anchor) then
			continue
		end

		local slot = self:Add("ixCharacterEquipmentSlot")
		local layout = PLUGIN:GetEquipmentSlotLayout(category)

		slot.category = category
		slot:ApplyLayout(layout)
		self.slots[category] = slot
		slot:Populate()
	end

	self:SyncSlotEmptyStates()
end

function PANEL:AddIcon(item, model, category, skin)
	local slotKey = PLUGIN:GetEquipmentSlotKey(category)
	local layout = slotKey and PLUGIN:GetEquipmentSlotLayout(slotKey)

	if (!layout) then
		return
	end

	if (!category) then
		category = item.outfitCategory
	end

	local panel = self:Add("ixCharPanelItemIcon")

	panel:SetZPos(999)
	panel:InvalidateLayout(true)
	panel:SetModel(model, skin)
	panel.gridW = item.width or 1
	panel.gridH = item.height or 1
	self:LayoutEquipmentIcon(panel, slotKey)

	local charPanel = ix.charPanels[self.panelID]

	if (!charPanel) then
		return
	end

	panel:SetPanelID(charPanel:GetID())
	panel:SetItemTable(item)

	if (IsValid(self.panels[item:GetID()])) then
		self.panels[item:GetID()]:Remove()
	end

	if (item.exRender and ikon) then
		panel.Icon:SetVisible(false)
		panel.ExtraPaint = function(this, panelX, panelY)
			local bounds = this.equipmentImageBounds
			local drawX = bounds and bounds.x or 0
			local drawY = bounds and bounds.y or 0
			local drawW = bounds and bounds.w or panelX
			local drawH = bounds and bounds.h or panelY
			local exIcon = ikon:GetIcon(item.uniqueID)

			if (exIcon) then
				local texW, texH = drawW, drawH

				if (exIcon:Width() > 0 and exIcon:Height() > 0) then
					local scale = math.min(drawW / exIcon:Width(), drawH / exIcon:Height())
					texW = math.floor(exIcon:Width() * scale)
					texH = math.floor(exIcon:Height() * scale)
					drawX = drawX + math.floor((drawW - texW) * 0.5)
					drawY = drawY + math.floor((drawH - texH) * 0.5)
				end

				surface.SetMaterial(exIcon)
				surface.SetDrawColor(color_white)
				surface.DrawTexturedRect(drawX, drawY, texW, texH)
			else
				ikon:renderIcon(item.uniqueID, item.width, item.height, ix.charPanel.GetItemDisplayModel(item), item.iconCam)
			end
		end
	else
		PLUGIN:RenderNewIcon(panel, item)
	end

	local slot = self.slots[slotKey]

	if (IsValid(slot)) then
		slot.item = panel
		slot.isEmpty = false
	end

	return panel
end

function PANEL:Paint(w, h)
	local drawW, drawH = PLUGIN:GetEquipmentPaneSize()

	render.PushFilterMin(TEXFILTER.NONE)
	render.PushFilterMag(TEXFILTER.NONE)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(EQUIP_BG)
	surface.DrawTexturedRect(0, 0, drawW, drawH)
	render.PopFilterMag()
	render.PopFilterMin()
end

vgui.Register("ixCharacterPane", PANEL, "DPanel")
