local PLUGIN = PLUGIN

PLUGIN.equipmentBgNativeW = 301
PLUGIN.equipmentBgNativeH = 388
PLUGIN.equipmentBgTextureW = 3010
PLUGIN.equipmentBgTextureH = 3880
PLUGIN.equipmentBgScale = 2
PLUGIN.equipmentIconBorder = 2
PLUGIN.equipmentIconAspect = 4 / 3

-- Anchor centers are in native pixels on ui_main_inventory_equip.png (301x388).
PLUGIN.equipmentSlots = {
	mask = {
		anchor = {cx = 34, cy = 84, boxH = 24, boxW = 32},
		accepts = {mask = true, head2 = true, headstrap = true, halo = true},
	},
	mouth = {
		anchor = {cx = 34, cy = 127, boxH = 23, boxW = 32},
		accepts = {mouth = true},
	},
	back = {
		anchor = {cx = 34, cy = 170, boxH = 23, boxW = 32},
		accepts = {back = true, bag = true},
	},
	arms_over = {
		anchor = {cx = 34, cy = 214, boxH = 23, boxW = 32},
		accepts = {arms_over = true, arms_under = true},
	},
	belt = {
		anchor = {cx = 34, cy = 259, boxH = 24, boxW = 32},
		accepts = {belt = true},
	},
	bottom_over = {
		anchor = {cx = 34, cy = 306, boxH = 23, boxW = 32},
		accepts = {bottom_over = true, bottom_under = true, legs = true},
	},
	head = {
		anchor = {cx = 269, cy = 84, boxH = 24, boxW = 32},
		accepts = {head = true, headgear = true, hat = true},
	},
	eyes = {
		anchor = {cx = 269, cy = 127, boxH = 23, boxW = 32},
		accepts = {eyes = true, glasses = true, nvg = true},
	},
	face = {
		anchor = {cx = 269, cy = 170, boxH = 23, boxW = 32},
		accepts = {face = true},
	},
	top_over = {
		anchor = {cx = 269, cy = 214, boxH = 23, boxW = 32},
		accepts = {top_over = true, top_under = true, outerwear = true, kevlar = true, torso = true, body = true},
	},
	hands = {
		anchor = {cx = 269, cy = 259, boxH = 24, boxW = 32},
		accepts = {hands = true, wrist = true, ring = true},
	},
	feet_over = {
		anchor = {cx = 269, cy = 306, boxH = 23, boxW = 32},
		accepts = {feet_over = true, foot_under = true},
	},
}

-- Center points on ui_main_inventory_equip.png texture pixels (3010x3880), before equipmentBgScale.
PLUGIN.equipmentCornerButtons = {
	topLeft = {
		anchor = {texCx = 679, texCy = 735, alignX = "center", alignY = "center"},
	},
	topRight = {
		anchor = {texCx = 2341, texCy = 735, alignX = "center", alignY = "center"},
	},
	bottomRight = {
		anchor = {texCx = 2341, texCy = 3153, alignX = "center", alignY = "center"},
	},
}

-- Texture pixels on ui_main_inventory_equip.png / ui_main_inventory_misc.png (3010x3880).
PLUGIN.equipmentMiscSlide = {
	originTexX = 2469,
	originTexY = 3259,
	underlayEndTexX = 2896,
	miscAnchorTexX = 42,
	miscAnchorTexY = 3259,
	stripRefTexX = 576,
}

-- Texture pixels on ui_main_inventory_equip.png and radio_noradio.png / radio_bg.png (3010x3880).
-- radioRightTexX mates with equipConnectTexX on the equipment texture at connectTexY.
-- radioLeftTexX is the radio texture's own bottom-left at full extension.
PLUGIN.equipmentRadioSlide = {
	equipConnectTexX = 554,
	connectTexX = 554,
	connectTexY = 3259,
	radioLeftTexX = 554,
	radioRightTexX = 2810,
}

-- Texture pixels on ui_main_inventory_equip.png and ui_main_inventory_ammo_base.png (3010x3880).
-- Ammo image top edge (ammoTopTexY) aligns with equip row (equipTopTexY) at the given horizontal bounds.
PLUGIN.equipmentAmmoSlide = {
	equipTopLeftTexX = 550,
	equipTopRightTexX = 2469,
	equipTopTexY = 3259,
	ammoTopLeftTexX = 550,
	ammoTopRightTexX = 2469,
	ammoTopTexY = 600,
}

function PLUGIN:GetEquipmentBgScale()
	return self.equipmentBgScale or 2
end

function PLUGIN:GetEquipmentPaneSize()
	local scale = self:GetEquipmentBgScale()

	return math.Round(self.equipmentBgNativeW * scale), math.Round(self.equipmentBgNativeH * scale)
end

function PLUGIN:ScaleEquipmentCoord(value)
	return math.Round(value * self:GetEquipmentBgScale())
end

function PLUGIN:TextureToEquipmentCoord(texValue, axis)
	if (texValue == nil) then
		return 0
	end

	local texSize = axis == "x" and (self.equipmentBgTextureW or 3010) or (self.equipmentBgTextureH or 3880)
	local nativeSize = axis == "x" and self.equipmentBgNativeW or self.equipmentBgNativeH

	return texValue * nativeSize / texSize
end

function PLUGIN:GetEquipmentSlotLayout(slotKey)
	local slot = self.equipmentSlots[slotKey]

	if (!slot or !slot.anchor) then
		return
	end

	local anchor = slot.anchor
	local scale = self:GetEquipmentBgScale()
	local border = self.equipmentIconBorder or 2
	local aspect = self.equipmentIconAspect or (4 / 3)
	local panelW = math.Round((anchor.boxW or 32) * scale)
	local panelH = math.Round((anchor.boxH or 24) * scale)
	local cx = anchor.cx * scale
	local cy = anchor.cy * scale
	local interiorW = panelW - border * 2
	local interiorH = panelH - border * 2
	local imageH = interiorH
	local imageW = math.floor(imageH * aspect)

	if (imageW > interiorW) then
		imageW = interiorW
		imageH = math.floor(imageW / aspect)
	end

	local imageX = border + math.floor((interiorW - imageW) * 0.5)
	local imageY = border + math.floor((interiorH - imageH) * 0.5)
	local iconSize = math.min(imageW, imageH)
	local iconX = imageX + math.floor((imageW - iconSize) * 0.5)
	local iconY = imageY + math.floor((imageH - iconSize) * 0.5)

	return {
		x = math.Round(cx - panelW * 0.5),
		y = math.Round(cy - panelH * 0.5),
		panelW = panelW,
		panelH = panelH,
		imageX = imageX,
		imageY = imageY,
		imageW = imageW,
		imageH = imageH,
		iconX = iconX,
		iconY = iconY,
		iconW = iconSize,
		iconH = iconSize,
	}
end

function PLUGIN:GetEquipmentSlotKey(outfitCategory)
	if (!outfitCategory or outfitCategory == "") then
		return nil
	end

	outfitCategory = string.lower(outfitCategory)

	for slotKey, slotDef in pairs(self.equipmentSlots) do
		if (slotDef.accepts and slotDef.accepts[outfitCategory]) then
			return slotKey
		end
	end

	if (self.equipmentSlots[outfitCategory]) then
		return outfitCategory
	end

	return nil
end

--- UI slot keys this item occupies while worn (primary + blockedSlots).
function PLUGIN:GetItemOccupiedSlotKeys(item)
	local occupied = {}
	local seen = {}

	if (!item or !item.outfitCategory) then
		return occupied
	end

	local primary = self:GetEquipmentSlotKey(item.outfitCategory)

	if (primary) then
		seen[primary] = true
		occupied[#occupied + 1] = primary
	end

	if (istable(item.blockedSlots)) then
		for _, key in ipairs(item.blockedSlots) do
			local slotKey = self:GetEquipmentSlotKey(key) or string.lower(tostring(key or ""))

			if (slotKey != "" and self.equipmentSlots[slotKey] and !seen[slotKey]) then
				seen[slotKey] = true
				occupied[#occupied + 1] = slotKey
			end
		end
	end

	return occupied
end

function PLUGIN:GetItemPrimarySlotKey(item)
	if (!item or !item.outfitCategory) then
		return nil
	end

	return self:GetEquipmentSlotKey(item.outfitCategory)
end

--- Returns true + blocking item if the UI slot is taken by anything on the panel.
function PLUGIN:CharPanelSlotIsOccupied(charPanel, slotKey, ignoreItem)
	if (!charPanel or !slotKey) then
		return false
	end

	for _, item in pairs(charPanel:GetItems()) do
		if (ignoreItem and (item == ignoreItem or item.id == ignoreItem.id)) then
			continue
		end

		for _, occupied in ipairs(self:GetItemOccupiedSlotKeys(item)) do
			if (occupied == slotKey) then
				return true, item
			end
		end
	end

	return false
end

function PLUGIN:CanEquipItemOnCharPanel(charPanel, item)
	if (!charPanel or !item or !item.outfitCategory) then
		return false, "invalidItem"
	end

	for _, slotKey in ipairs(self:GetItemOccupiedSlotKeys(item)) do
		local taken = self:CharPanelSlotIsOccupied(charPanel, slotKey)

		if (taken) then
			return false, "slotTaken"
		end
	end

	return true
end

function PLUGIN:ItemFitsEquipmentSlot(item, slotCategory)
	if (!item or !item.outfitCategory or !slotCategory) then
		return false
	end

	-- Multi-slot items may only be dropped on their primary home slot.
	return self:GetItemPrimarySlotKey(item) == slotCategory
end

function PLUGIN:GetEquipmentSlotMaterialPath(slotCategory)
	if (!slotCategory or slotCategory == "") then
		return ""
	end

	if (slotCategory == "mask") then
		slotCategory = "head2"
	end

	return string.format("havens/equipmentpane/%s.png", slotCategory)
end
