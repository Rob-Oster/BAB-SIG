local RECEIVER_NAME = "ixInventoryItem"
local PLUGIN = PLUGIN

ICON_RENDER_QUEUE = ICON_RENDER_QUEUE or {}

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

local function CharPanelDropToWorld(item, panelID)
	if (!item or !panelID) then
		return
	end

	if (item.dropSound) then
		if (istable(item.dropSound)) then
			surface.PlaySound(item.dropSound[math.random(1, #item.dropSound)])
		else
			surface.PlaySound(item.dropSound)
		end
	end

	net.Start("ixCharPanelTransfer")
		net.WriteUInt(item.id, 32)
		net.WriteUInt(0, 32)
		net.WriteUInt(panelID, 32)
		net.WriteUInt(0, 6)
		net.WriteUInt(0, 6)
	net.SendToServer()

	if (IsValid(ix.gui.charPanel) and ix.gui.charPanel.slots and item.outfitCategory) then
		local slotKey = PLUGIN:GetEquipmentSlotKey(item.outfitCategory)
		local slot = slotKey and ix.gui.charPanel.slots[slotKey]

		if (IsValid(slot)) then
			slot.isEmpty = true
			slot.item = nil
		end
	end
end

local PANEL = {}

AccessorFunc(PANEL, "itemTable", "ItemTable")
AccessorFunc(PANEL, "panelID", "PanelID")

function PANEL:Init()
	self:Droppable(RECEIVER_NAME)

	if (IsValid(self.Icon)) then
		self.Icon:SetMouseInputEnabled(false)
	end
end

function PANEL:SetItemTable(itemTable)
	self.itemTable = itemTable

	if (itemTable) then
		self.gridW = itemTable.width or 1
		self.gridH = itemTable.height or 1
	end
end

function PANEL:SetEquipmentImageBounds(bounds)
	self.equipmentImageBounds = bounds
	self:InvalidateLayout(true)
end

function PANEL:PerformLayout()
	local bounds = self.equipmentImageBounds

	if (bounds and IsValid(self.Icon)) then
		self.Icon:SetPos(bounds.x, bounds.y)
		self.Icon:SetSize(bounds.w, bounds.h)
		self.Icon:SetMouseInputEnabled(false)
	elseif (IsValid(self.Icon)) then
		local border = PLUGIN.equipmentIconBorder or 2

		self.Icon:SetPos(border, border)
		self.Icon:SetSize(self:GetWide() - border * 2, self:GetTall() - border * 2)
		self.Icon:SetMouseInputEnabled(false)
	end
end

function PANEL:OnMousePressed(code)
	-- SpawnIcon is not a DFrame — no SetDraggable. Drag via Droppable + DragMousePress.
	if (code == MOUSE_LEFT) then
		self:MouseCapture(true)
		self:DragMousePress(code)
		self.clickX, self.clickY = input.GetCursorPos()
	elseif (code == MOUSE_RIGHT and self.DoRightClick) then
		self:DoRightClick()
	end
end

function PANEL:OnMouseReleased(code)
	if (!dragndrop.m_ReceiverSlot or dragndrop.m_ReceiverSlot.Name != RECEIVER_NAME) then
		self:OnDrop(dragndrop.IsDragging())
	end

	self:DragMouseRelease(code)
	self:SetZPos(99)
	self:MouseCapture(false)
end

function PANEL:OnDrop(bDragging, inventoryPanel, inventory, gridX, gridY)
	local item = self.itemTable

	if (!item or !bDragging) then
		return
	end

	local invID = 0

	if (IsValid(inventoryPanel) and inventoryPanel.IsAllEmpty and inventoryPanel:IsAllEmpty(gridX, gridY, item.width, item.height, self)) then
		invID = inventoryPanel.invID
	end

	if (item.dropSound and invID == 0) then
		if (istable(item.dropSound)) then
			surface.PlaySound(item.dropSound[math.random(1, #item.dropSound)])
		else
			surface.PlaySound(item.dropSound)
		end
	end

	net.Start("ixCharPanelTransfer")
		net.WriteUInt(item.id, 32)
		net.WriteUInt(invID, 32)
		net.WriteUInt(self:GetPanelID(), 32)
		net.WriteUInt(gridX or 0, 6)
		net.WriteUInt(gridY or 0, 6)
	net.SendToServer()

	if (IsValid(ix.gui.charPanel) and ix.gui.charPanel.slots and item.outfitCategory) then
		local slotKey = PLUGIN:GetEquipmentSlotKey(item.outfitCategory)
		local slot = slotKey and ix.gui.charPanel.slots[slotKey]

		if (IsValid(slot)) then
			slot.isEmpty = true
			slot.item = nil
		end
	end
end

function PANEL:PaintOver(width, height)
	local itemTable = self.itemTable

	if (itemTable and itemTable.PaintOver) then
		itemTable.PaintOver(self, itemTable, width, height)
	end
end

function PANEL:ExtraPaint(width, height)
end

function PANEL:Paint(width, height)
	local schemaColor = ix.config.Get("color") or color_white

	surface.SetDrawColor(schemaColor.r, schemaColor.g, schemaColor.b, 180)
	surface.DrawOutlinedRect(0, 0, width, height)
end

function PANEL:DoRightClick()
	local itemTable = self.itemTable
	local panelID = self:GetPanelID()

	if (!itemTable or !panelID) then
		return
	end

	itemTable.player = LocalPlayer()

	local menu = DermaMenu()
	local override = hook.Run("CreateItemInteractionMenu", self, menu, itemTable, panelID, true)

	if (override == true) then
		if (menu.Remove) then
			menu:Remove()
		end

		itemTable.player = nil
		return
	end

	-- Equipped items are not in a normal inventory, so only client OnClick actions
	-- (View, etc.) and drop-via-char-panel are supported here.
	for k, v in SortedPairs(itemTable.functions or {}) do
		if (k == "drop" or k == "combine" or k == "take") then
			continue
		end

		if (!v.OnClick) then
			continue
		end

		if (v.OnCanRun and v.OnCanRun(itemTable) == false) then
			continue
		end

		if (v.isMulti) then
			local subMenu, subMenuOption = menu:AddSubMenu(L(v.name or k), function()
				itemTable.player = LocalPlayer()

				if (v.OnClick) then
					v.OnClick(itemTable)
				end

				if (v.sound) then
					surface.PlaySound(v.sound)
				end

				itemTable.player = nil
			end)
			subMenuOption:SetImage(v.icon or "icon16/brick.png")

			if (v.multiOptions) then
				local options = isfunction(v.multiOptions) and v.multiOptions(itemTable, LocalPlayer()) or v.multiOptions

				for _, sub in pairs(options) do
					subMenu:AddOption(L(sub.name or "subOption"), function()
						itemTable.player = LocalPlayer()

						if (sub.OnClick) then
							sub.OnClick(itemTable)
						end

						if (sub.sound) then
							surface.PlaySound(sub.sound)
						end

						itemTable.player = nil
					end)
				end
			end
		else
			menu:AddOption(L(v.name or k), function()
				itemTable.player = LocalPlayer()

				if (v.OnClick) then
					v.OnClick(itemTable)
				end

				if (v.sound) then
					surface.PlaySound(v.sound)
				end

				itemTable.player = nil
			end):SetImage(v.icon or "icon16/brick.png")
		end
	end

	local info = itemTable.functions and itemTable.functions.drop

	if (info and (!info.OnCanRun or info.OnCanRun(itemTable) != false)) then
		menu:AddOption(L(info.name or "drop"), function()
			itemTable.player = LocalPlayer()
				local send = true

				if (info.OnClick) then
					send = info.OnClick(itemTable)
				end

				if (send != false) then
					CharPanelDropToWorld(itemTable, panelID)
				end
			itemTable.player = nil
		end):SetImage(info.icon or "icon16/world.png")
	end

	menu:Open()
	itemTable.player = nil
end

vgui.Register("ixCharPanelItemIcon", PANEL, "SpawnIcon")
