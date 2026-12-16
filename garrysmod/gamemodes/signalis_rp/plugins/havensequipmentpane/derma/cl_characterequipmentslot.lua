local PANEL = {}
local PLUGIN = PLUGIN

local function DrawFittedMaterial(material, x, y, maxW, maxH)
	local matW, matH = material:Width(), material:Height()

	if (matW <= 0 or matH <= 0) then
		surface.SetMaterial(material)
		surface.DrawTexturedRect(x, y, maxW, maxH)
		return
	end

	local scale = math.min(maxW / matW, maxH / matH)
	local drawW = math.floor(matW * scale)
	local drawH = math.floor(matH * scale)
	local drawX = x + math.floor((maxW - drawW) * 0.5)
	local drawY = y + math.floor((maxH - drawH) * 0.5)

	surface.SetMaterial(material)
	surface.DrawTexturedRect(drawX, drawY, drawW, drawH)
end

function PANEL:Init()
	self.previewPanel = nil
	self.equipment = true
	self.isEmpty = true

	self:SetPos(0, 0)
	self:Receiver("ixInventoryItem", self.ReceiveDrop)
end

function PANEL:ApplyLayout(layout)
	if (!layout) then
		return
	end

	self.layout = layout
	self:SetSize(layout.panelW, layout.panelH)
	self:SetPos(layout.x, layout.y)
end

function PANEL:Populate()
	local materialPath = PLUGIN:GetEquipmentSlotMaterialPath(self.category)

	if (materialPath == "") then
		self.useMaterial = false
		return
	end

	self.slotMaterial = Material(materialPath, "noclamp")
	self.useMaterial = self.slotMaterial != nil and !self.slotMaterial:IsError()
end

function PANEL:PaintEmptyIcon(width, height)
	if (!self.isEmpty or !self.useMaterial or !self.slotMaterial) then
		return
	end

	local layout = self.layout

	if (!layout) then
		return
	end

	render.PushFilterMin(TEXFILTER.NONE)
	render.PushFilterMag(TEXFILTER.NONE)
	surface.SetDrawColor(255, 255, 255, 255)
	DrawFittedMaterial(
		self.slotMaterial,
		layout.iconX,
		layout.iconY,
		layout.iconW,
		layout.iconH
	)
	render.PopFilterMag()
	render.PopFilterMin()
end

function PANEL:PaintDragPreview(width, height, mouseX, mouseY, itemPanel)
	local item = itemPanel:GetItemTable()
	local character = self:GetParent() and self:GetParent():GetCharacter()
	local canUse = !character or hook.Run("CharPanelCanUse", character:GetPlayer()) != false
	local state = "error"

	if (!item) then
		return
	end

	local fits = PLUGIN:ItemFitsEquipmentSlot(item, self.category)
	local canEquip = true

	if (fits and character and character.GetCharPanel) then
		canEquip = PLUGIN:CanEquipItemOnCharPanel(character:GetCharPanel(), item)
	end

	if (fits and canUse and canEquip) then
		state = self.isEmpty and "success" or "warn"
	end

	if (ix.haven and ix.haven.PaintDragOverlay) then
		ix.haven.PaintDragOverlay(self, 0, 0, width, height, state, true)
	else
		if (state == "success") then
			surface.SetDrawColor(0, 255, 0, 40)
		elseif (state == "warn") then
			surface.SetDrawColor(255, 255, 0, 40)
		else
			surface.SetDrawColor(255, 0, 0, 40)
		end

		surface.DrawRect(0, 0, width, height)
	end
end

function PANEL:PaintOver(width, height)
	if (IsValid(self.previewPanel)) then
		local itemPanel = (dragndrop.GetDroppable() or {})[1]

		if (IsValid(itemPanel)) then
			self:PaintDragPreview(width, height, self.previewX, self.previewY, itemPanel)
		end
	end

	self.previewPanel = nil
end

function PANEL:Paint(width, height)
	self:PaintEmptyIcon(width, height)
end

function PANEL:ReceiveDrop(panels, bDropped, menuIndex, x, y)
	local panel = panels[1]

	if (!IsValid(panel)) then
		self.previewPanel = nil
		return
	end

	if (!bDropped) then
		self.previewPanel = panel
		self.previewX = x
		self.previewY = y
		return
	end

	self.previewPanel = nil

	local item = panel.itemTable
	local character = LocalPlayer():GetCharacter()
	local charPanelData = character and character:GetCharPanel()

	if (!item or !character or !charPanelData) then
		return
	end

	if (!PLUGIN:ItemFitsEquipmentSlot(item, self.category)) then
		return
	end

	if (hook.Run("CharPanelCanUse", character:GetPlayer()) == false) then
		return
	end

	if (!PLUGIN:CanEquipItemOnCharPanel(charPanelData, item)) then
		return
	end

	local function sendEquip()
		-- Mark this drag so the inventory icon does not also fire a world-drop OnRelease.
		ix.haven = ix.haven or {}
		ix.haven.suppressItemWorldDrop = item.id

		timer.Simple(0, function()
			if (ix.haven.suppressItemWorldDrop == item.id) then
				ix.haven.suppressItemWorldDrop = nil
			end
		end)

		net.Start("ixCharPanelReceiveItem")
			net.WriteUInt(item.id, 32)
			net.WriteUInt(character:GetInventory():GetID(), 32)
			net.WriteUInt(charPanelData:GetID(), 32)
		net.SendToServer()

		self.isEmpty = false
	end

	-- Equipping in combat costs Interact actions and armor is blocked;
	-- rpg.RequestInteractPermit handles the consent + pre-payment.
	if (LocalPlayer():GetNWBool("ixSf2eInCombat", false) and rpg and rpg.RequestInteractPermit) then
		local isArmor = item.sfArmorCategory ~= nil
			or string.lower(tostring(item.category or "")) == "armor"

		if (isArmor) then
			LocalPlayer():Notify("Armor cannot be equipped in combat.")
			return
		end

		rpg.RequestInteractPermit("equip", {itemID = item.id}, sendEquip)
		return
	end

	sendEquip()
end

vgui.Register("ixCharacterEquipmentSlot", PANEL, "DPanel")
