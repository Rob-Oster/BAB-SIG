
local RECEIVER_NAME = "ixInventoryItem"

-- The queue for the rendered icons.
ICON_RENDER_QUEUE = ICON_RENDER_QUEUE or {}

-- The picture stays as it is stored until the drop actually lands.
-- ixDragRotated is only the pending footprint while the mouse is still down.
function ix.item.IconShouldDrawRotated(panel, item)
	if (IsValid(panel) and panel.ixRotateCommitted and panel.ixDragRotated != nil) then
		return panel.ixDragRotated and true or false
	end

	if (item and item.GetData) then
		return item:GetData("rotated", false) and true or false
	end

	return false
end

function ix.item.SetupRotatedIcon(panel, itemTable)
	if (!IsValid(panel) or !itemTable) then
		return
	end

	-- Drop any prior soft-filtered spawnicon handle so the next draw reloads crisp.
	panel.ixSpawnIconMat = nil
	panel.ixSpawnIconMatPath = nil

	-- Re-installing on every inventory sync must not wrap the wrapper. The
	-- captured paint is the real ExtraPaint (ikon bake, or the empty stub).
	local base = panel.ExtraPaint

	if (panel.ixRotatedIconPaint and panel.ExtraPaint == panel.ixRotatedIconPaint) then
		base = panel.ixRotatedIconBase
	end

	local iconClass = vgui.GetControlTable("ixItemIcon")
	local classPaint = iconClass and iconClass.ExtraPaint
	-- Plain items have no exRender painter. The class stub and the forge
	-- placeholder are both truthy, and calling them after hiding the SpawnIcon
	-- leaves the slot blank.
	local function baseDrawsIcon()
		return itemTable.exRender and isfunction(base) and base != classPaint
	end

	local function hideSourceIcon(this)
		if (IsValid(this.Icon) and this.Icon:IsVisible()) then
			-- ModelImage is HTML-backed. Do not resize, PaintManual, or thrash
			-- PaintedManually — that blanks the rotate paint and flashes the
			-- broken-image placeholder when the thumb comes back.
			this.Icon:SetVisible(false)
		end
	end

	local function showSourceIcon(this)
		if (!IsValid(this.Icon)) then
			return
		end

		if (!this.Icon:IsVisible()) then
			this.Icon:SetVisible(true)
		end

		local wide, tall = this:GetWide(), this:GetTall()

		if (this.Icon:GetWide() != wide or this.Icon:GetTall() != tall) then
			this.Icon:SetPos(0, 0)
			this.Icon:SetSize(wide, tall)
		end
	end

	local function drawMaterialRotated(material, width, height)
		if (!material or material == false) then
			return false
		end

		if (material.IsError and material:IsError()) then
			return false
		end

		-- Match ModelImage/spawnicon sampling. "smooth" bilinear turns the same
		-- PNG soft and haloed compared to the upright child thumb.
		render.PushFilterMag(TEXFILTER.POINT)
		render.PushFilterMin(TEXFILTER.POINT)
		surface.SetMaterial(material)
		surface.SetDrawColor(color_white)
		-- Panel size is already the swapped footprint. Draw the unrotated
		-- picture (height x width) turned 90° so it fills that footprint.
		surface.DrawTexturedRectRotated(width * 0.5, height * 0.5, height, width, 90)
		render.PopFilterMin()
		render.PopFilterMag()

		return true
	end

	--- ModelImage cannot be matrix-rotated. Use the same spawnicon PNG path
	--- Helix uses for scoreboard icons (materials/spawnicons/<model>.png).
	local function getSpawnIconMaterial(this)
		local model = (isfunction(itemTable.GetModel) and itemTable:GetModel()) or itemTable.model

		if (!isstring(model) or model == "") then
			return nil
		end

		model = model:gsub("\\", "/"):lower()

		if (!string.EndsWith(model, ".mdl")) then
			return nil
		end

		local skin = (isfunction(itemTable.GetSkin) and itemTable:GetSkin()) or itemTable.skin or 0
		local bodygroups = (isfunction(itemTable.GetBodygroups) and itemTable:GetBodygroups()) or itemTable.bodygroups
		local bg = "000000000"

		if (isstring(bodygroups) and #bodygroups == 9) then
			bg = bodygroups
		elseif (istable(bodygroups)) then
			local chars = {}

			for i = 0, 8 do
				chars[i + 1] = tostring(tonumber(bodygroups[i]) or tonumber(bodygroups[i + 1]) or 0)
			end

			bg = table.concat(chars)
		end

		local path = "materials/spawnicons/" ..
			model:sub(1, #model - 4) ..
			((isnumber(skin) and skin > 0) and ("_skin" .. tostring(skin)) or "") ..
			((bg != "000000000") and ("_" .. bg) or "") ..
			".png"

		if (this.ixSpawnIconMatPath == path and this.ixSpawnIconMat
			and !(this.ixSpawnIconMat.IsError and this.ixSpawnIconMat:IsError())) then
			return this.ixSpawnIconMat
		end

		-- noclamp nomips: same crisp thumb the upright ModelImage shows.
		-- Do not use "smooth" — that is what made flipped icons look soft.
		local material = Material(path, "noclamp nomips")

		this.ixSpawnIconMatPath = path
		this.ixSpawnIconMat = material

		if (material:IsError()) then
			-- Thumb is already generating via the child ModelImage; wait for it.
			if (!this.ixSpawnIconWait and IsValid(this.Icon) and this.Icon.RebuildSpawnIcon) then
				this.ixSpawnIconWait = true
				this.Icon:RebuildSpawnIcon()

				local hookId = "ixSpawnIconRot" .. tostring(this)

				hook.Add("SpawniconGenerated", hookId, function(_, filePath)
					if (!IsValid(this)) then
						hook.Remove("SpawniconGenerated", hookId)
						return
					end

					filePath = tostring(filePath or ""):gsub("\\", "/"):lower()

					if (filePath == path:lower()) then
						hook.Remove("SpawniconGenerated", hookId)
						this.ixSpawnIconMat = Material(path, "noclamp nomips")
						this.ixSpawnIconWait = nil
					end
				end)
			end

			return nil
		end

		return material
	end

	local function paint(this, width, height)
		local rotated = ix.item.IconShouldDrawRotated(this, itemTable)

		if (!rotated) then
			if (baseDrawsIcon()) then
				hideSourceIcon(this)
				base(this, width, height)
				return
			end

			showSourceIcon(this)
			return
		end

		-- The model thumbnail is a child panel. Leave it up and it paints over
		-- or under whichever texture we draw here.
		hideSourceIcon(this)

		local material

		if (itemTable.exRender and ikon and ikon.GetIcon) then
			material = ikon:GetIcon(itemTable.uniqueID)
		end

		if (drawMaterialRotated(material, width, height)) then
			return
		end

		if (baseDrawsIcon()) then
			base(this, width, height)
			return
		end

		if (drawMaterialRotated(getSpawnIconMaterial(this), width, height)) then
			return
		end

		-- No PNG yet — keep the SpawnIcon hidden so we do not flash HTML error art.
	end

	panel.ixRotatedIconBase = base
	panel.ixRotatedIconPaint = paint
	panel.ExtraPaint = paint
end

-- To make making inventory variant, This must be followed up.
local function RenderNewIcon(panel, itemTable)
	local model = itemTable:GetModel()

	-- re-render icons
	if itemTable.iconCam and (!ICON_RENDER_QUEUE[string.lower(model)] or itemTable.forceRender or FORCE_ICONCAM != nil) then
		local iconCam = itemTable.iconCam

		-- for debugging
		if FORCE_ICONCAM then
			iconCam = FORCE_ICONCAM
		end

		iconCam = {
			cam_pos = iconCam.pos,
			cam_ang = iconCam.ang,
			cam_fov = iconCam.fov,
		}

		ICON_RENDER_QUEUE[string.lower(model)] = true

		panel.Icon:RebuildSpawnIconEx(iconCam)
	end

	if not itemTable.iconCam and itemTable.forceRender then
		panel.Icon:RebuildSpawnIcon()
	end
end

-- Client-side mirror of the server's bag-inventory check, used only to decide
-- whether to show the combat Interact consent prompt. The server re-validates.
local function isBagInventoryClient(invID)
	invID = tonumber(invID)
	local character = LocalPlayer() and LocalPlayer():GetCharacter()

	if (!character or !invID) then
		return false
	end

	local function ownsBag(item)
		return item and item.isBag and item.GetData and tonumber(item:GetData("id")) == invID
	end

	local inventory = character.GetInventory and character:GetInventory()

	if (inventory and inventory.GetItems) then
		for _, item in pairs(inventory:GetItems()) do
			if (ownsBag(item)) then
				return true
			end
		end
	end

	local charPanel = character.GetCharPanel and character:GetCharPanel()

	if (charPanel and charPanel.GetItems) then
		for _, item in pairs(charPanel:GetItems()) do
			if (ownsBag(item)) then
				return true
			end
		end
	end

	return false
end

local function sendInventoryAction(action, itemID, invID, data)
	net.Start("ixInventoryAction")
		net.WriteString(action)
		net.WriteUInt(itemID, 32)
		net.WriteUInt(invID, 32)
		net.WriteTable(data or {})
	net.SendToServer()
end

local function InventoryAction(action, itemID, invID, data)
	-- Dropping from a backpack costs an Interact action in combat; the main
	-- inventory stays free. RequestInteractPermit handles consent + pay.
	local rpgRef = ix.haven and ix.haven.rpg

	if (action == "drop" and rpgRef and rpgRef.RequestInteractPermit
		and LocalPlayer():GetNWBool("ixSf2eInCombat", false)
		and isBagInventoryClient(invID)) then
		rpgRef.RequestInteractPermit("drop", {itemID = itemID, invID = invID}, function()
			sendInventoryAction(action, itemID, invID, data)
		end)
		return
	end

	sendInventoryAction(action, itemID, invID, data)
end

local PANEL = {}

AccessorFunc(PANEL, "itemTable", "ItemTable")
AccessorFunc(PANEL, "inventoryID", "InventoryID")

function PANEL:Init()
	self:Droppable(RECEIVER_NAME)
end

function PANEL:OnMousePressed(code)
	if (code == MOUSE_LEFT and self:IsDraggable()) then
		self:MouseCapture(true)
		self:DragMousePress(code)

		self.clickX, self.clickY = input.GetCursorPos()
		ix.item.dragIcon = self
		self.ixRotateCommitted = false

		if (self.itemTable and self.itemTable.GetData) then
			self.ixDragRotated = self.itemTable:GetData("rotated", false) and true or false
		end
	elseif (code == MOUSE_RIGHT and self.DoRightClick) then
		self:DoRightClick()
	end
end

function PANEL:Think()
	if (ix.item.dragIcon != self) then
		return
	end

	local holding = input.IsKeyDown(KEY_R)

	if (holding and !self.ixRHeld) then
		self.ixRHeld = true
		self:ToggleDragRotation()
	elseif (!holding) then
		self.ixRHeld = false
	end
end

function PANEL:GetPendingGridSize()
	local item = self.itemTable
	local width = self.gridW or (item and item.width) or 1
	local height = self.gridH or (item and item.height) or 1

	if (ix.item.dragIcon != self or self.ixDragRotated == nil or !item or !item.GetDefinitionSize) then
		return width, height
	end

	local saved = item.GetData and item:GetData("rotated", false) and true or false
	local want = self.ixDragRotated and true or false

	if (want == saved) then
		return width, height
	end

	width, height = item:GetDefinitionSize()

	if (want and width != height) then
		width, height = height, width
	end

	return width, height
end

function PANEL:ToggleDragRotation()
	local item = self.itemTable

	if (!item or !item.GetDefinitionSize) then
		return
	end

	local current = self.ixDragRotated

	if (current == nil) then
		current = item:GetData("rotated", false) and true or false
	end

	-- Preview only. The icon footprint changes inside Move(), after the drop is accepted.
	self.ixDragRotated = !current
end

function PANEL:OnMouseReleased(code)
	-- move the item into the world if we're dropping on something that doesn't handle inventory item drops
	if (!dragndrop.m_ReceiverSlot or dragndrop.m_ReceiverSlot.Name != RECEIVER_NAME) then
		self:OnDrop(dragndrop.IsDragging())
	end

	self:DragMouseRelease(code)
	self:SetZPos(99)
	self:MouseCapture(false)

	if (ix.item.dragIcon == self) then
		ix.item.dragIcon = nil
	end

	if (!self.ixRotateCommitted) then
		self.ixDragRotated = nil
	end
end

function PANEL:DoRightClick()
	local itemTable = self.itemTable
	local inventory = self.inventoryID

	if (itemTable and inventory) then
		itemTable.player = LocalPlayer()

		local menu = DermaMenu()
		local override = hook.Run("CreateItemInteractionMenu", self, menu, itemTable)

		if (override == true) then
			if (menu.Remove) then
				menu:Remove()
			end

			return
		end

		for k, v in SortedPairs(itemTable.functions) do
			if (k == "drop" or k == "combine" or (v.OnCanRun and v.OnCanRun(itemTable) == false)) then
				continue
			end

			-- is Multi-Option Function
			if (v.isMulti) then
				local subMenu, subMenuOption = menu:AddSubMenu(L(v.name or k), function()
					itemTable.player = LocalPlayer()
						local send = true

						if (v.OnClick) then
							send = v.OnClick(itemTable)
						end

						if (v.sound) then
							surface.PlaySound(v.sound)
						end

						if (send != false) then
							InventoryAction(k, itemTable.id, inventory)
						end
					itemTable.player = nil
				end)
				subMenuOption:SetImage(v.icon or "icon16/brick.png")

				if (v.multiOptions) then
					local options = isfunction(v.multiOptions) and v.multiOptions(itemTable, LocalPlayer()) or v.multiOptions

					for _, sub in pairs(options) do
						subMenu:AddOption(L(sub.name or "subOption"), function()
							itemTable.player = LocalPlayer()
								local send = true

								if (sub.OnClick) then
									send = sub.OnClick(itemTable)
								end

								if (sub.sound) then
									surface.PlaySound(sub.sound)
								end

								if (send != false) then
									InventoryAction(k, itemTable.id, inventory, sub.data)
								end
							itemTable.player = nil
						end)
					end
				end
			else
				menu:AddOption(L(v.name or k), function()
					itemTable.player = LocalPlayer()
						local send = true

						if (v.OnClick) then
							send = v.OnClick(itemTable)
						end

						if (v.sound) then
							surface.PlaySound(v.sound)
						end

						if (send != false) then
							InventoryAction(k, itemTable.id, inventory)
						end
					itemTable.player = nil
				end):SetImage(v.icon or "icon16/brick.png")
			end
		end

		-- we want drop to show up as the last option
		local info = itemTable.functions.drop

		if (info and info.OnCanRun and info.OnCanRun(itemTable) != false) then
			menu:AddOption(L(info.name or "drop"), function()
				itemTable.player = LocalPlayer()
					local send = true

					if (info.OnClick) then
						send = info.OnClick(itemTable)
					end

					if (info.sound) then
						surface.PlaySound(info.sound)
					end

					if (send != false) then
						InventoryAction("drop", itemTable.id, inventory)
					end
				itemTable.player = nil
			end):SetImage(info.icon or "icon16/brick.png")
		end

		menu:Open()
		itemTable.player = nil
	end
end

function PANEL:OnDrop(bDragging, inventoryPanel, inventory, gridX, gridY)
	local item = self.itemTable

	if (!item or !bDragging) then
		return
	end

	local width, height = self:GetPendingGridSize()
	local rotatedNow = self.ixDragRotated != nil and (self.ixDragRotated and true or false) or (item.GetData and item:GetData("rotated", false) and true or false)
	local rotatedChanged = self.ixDragRotated != nil and rotatedNow != (item.GetData and item:GetData("rotated", false) and true or false)

	if (!IsValid(inventoryPanel)) then
		local inventoryID = self.inventoryID

		if (inventoryID) then
			InventoryAction("drop", item.id, inventoryID, {})
		end
	elseif (inventoryPanel:IsAllEmpty(gridX, gridY, width, height, self)) then
		local oldX, oldY = self.gridX, self.gridY

		if (oldX != gridX or oldY != gridY or self.inventoryID != inventoryPanel.invID or rotatedChanged) then
			if (self.ixDragRotated != nil) then
				item._pendingRotate = self.ixDragRotated and true or false
			end

			self:Move(gridX, gridY, inventoryPanel)
		end
	elseif (inventoryPanel.combineItem) then
		local combineItem = inventoryPanel.combineItem
		local inventoryID = combineItem.invID

		if (inventoryID) then
			combineItem.player = LocalPlayer()
				if (combineItem.functions.combine.sound) then
					surface.PlaySound(combineItem.functions.combine.sound)
				end

				InventoryAction("combine", combineItem.id, inventoryID, {item.id})
			combineItem.player = nil
		end
	end
end

function PANEL:Move(newX, newY, givenInventory, bNoSend)
	local iconSize = givenInventory.iconSize
	local oldX, oldY = self.gridX, self.gridY
	local oldParent = self:GetParent()

	if (givenInventory:OnTransfer(oldX, oldY, newX, newY, oldParent, bNoSend) == false) then
		return
	end

	if (!bNoSend and self.GetPendingGridSize) then
		local width, height = self:GetPendingGridSize()

		if (width != self.gridW or height != self.gridH) then
			self.gridW = width
			self.gridH = height
			self:SetSize(width * (iconSize or 64), height * (iconSize or 64))
		end

		self.ixRotateCommitted = self.ixDragRotated != nil
	end

	local x = (newX - 1) * iconSize + 4
	local y = (newY - 1) * iconSize + givenInventory:GetPadding(2)

	self.gridX = newX
	self.gridY = newY

	self:SetParent(givenInventory)
	self:SetPos(x, y)

	if (self.slots) then
		for _, v in ipairs(self.slots) do
			if (IsValid(v) and v.item == self) then
				v.item = nil
			end
		end
	end

	self.slots = {}

	local spanW = self.gridW or 1
	local spanH = self.gridH or 1

	for currentX = 1, spanW do
		for currentY = 1, spanH do
			local column = givenInventory.slots[self.gridX + currentX - 1]
			local slot = column and column[self.gridY + currentY - 1]

			if (IsValid(slot)) then
				slot.item = self
				self.slots[#self.slots + 1] = slot
			end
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
	surface.SetDrawColor(0, 0, 0, 85)
	surface.DrawRect(2, 2, width - 4, height - 4)

	self:ExtraPaint(width, height)
end

vgui.Register("ixItemIcon", PANEL, "SpawnIcon")

PANEL = {}
DEFINE_BASECLASS("DFrame")

AccessorFunc(PANEL, "iconSize", "IconSize", FORCE_NUMBER)
AccessorFunc(PANEL, "bHighlighted", "Highlighted", FORCE_BOOL)

function PANEL:Init()
	self:SetIconSize(64)
	self:ShowCloseButton(false)
	self:SetDraggable(true)
	self:SetSizable(true)
	self:SetTitle(L"inv")
	self:Receiver(RECEIVER_NAME, self.ReceiveDrop)

	self.btnMinim:SetVisible(false)
	self.btnMinim:SetMouseInputEnabled(false)
	self.btnMaxim:SetVisible(false)
	self.btnMaxim:SetMouseInputEnabled(false)

	self.panels = {}
end

function PANEL:GetPadding(index)
	return select(index, self:GetDockPadding())
end

function PANEL:SetTitle(text)
	if (text == nil) then
		self.oldPadding = {self:GetDockPadding()}

		self.lblTitle:SetText("")
		self.lblTitle:SetVisible(false)

		self:DockPadding(5, 5, 5, 5)
	else
		if (self.oldPadding) then
			self:DockPadding(unpack(self.oldPadding))
			self.oldPadding = nil
		end

		BaseClass.SetTitle(self, text)
	end
end

function PANEL:FitParent(invWidth, invHeight)
	local parent = self:GetParent()

	if (!IsValid(parent)) then
		return
	end

	local width, height = parent:GetSize()
	local padding = 4
	local iconSize

	if (invWidth > invHeight) then
		iconSize = (width - padding * 2) / invWidth
	elseif (invHeight > invWidth) then
		iconSize = (height - padding * 2) / invHeight
	else
		-- we use height because the titlebar will make it more tall than it is wide
		iconSize = (height - padding * 2) / invHeight - 4
	end

	self:SetSize(iconSize * invWidth + padding * 2, iconSize * invHeight + padding * 2)
	self:SetIconSize(iconSize)
end

function PANEL:OnRemove()
	if (self.childPanels) then
		for _, v in ipairs(self.childPanels) do
			-- Shell bags are parented outside this panel. Removing them here
			-- closes backpacks a frame after the inventory opens.
			if (v != self and IsValid(v) and v:GetParent() != ix.gui.havenInventoryShell) then
				v:Remove()
			end
		end
	end
end

function PANEL:ViewOnly()
	self.viewOnly = true

	for _, icon in pairs(self.panels) do
		icon.OnMousePressed = nil
		icon.OnMouseReleased = nil
		icon.doRightClick = nil
	end
end

function PANEL:SetInventory(inventory, bFitParent)
	if (inventory.slots) then
		local invWidth, invHeight = inventory:GetSize()
		self.invID = inventory:GetID()

		if (IsValid(ix.gui.inv1) and ix.gui.inv1.childPanels and inventory != LocalPlayer():GetCharacter():GetInventory()) then
			self:SetIconSize(ix.gui.inv1:GetIconSize())
			self:SetPaintedManually(true)
			self.bNoBackgroundBlur = true

			ix.gui.inv1.childPanels[#ix.gui.inv1.childPanels + 1] = self
		elseif (bFitParent) then
			self:FitParent(invWidth, invHeight)
		else
			self:SetSize(self.iconSize, self.iconSize)
		end

		self:SetGridSize(invWidth, invHeight)

		for x, items in pairs(inventory.slots) do
			for y, data in pairs(items) do
				if (!data.id) then continue end

				local item = ix.item.instances[data.id]

				if (item and !IsValid(self.panels[item.id])) then
					local icon = self:AddIcon(item:GetModel() or "models/props_junk/popcan01a.mdl",
						x, y, item.width, item.height, item:GetSkin(), item:GetBodygroups())

					if (IsValid(icon)) then
						icon:SetHelixTooltip(function(tooltip)
							ix.hud.PopulateItemTooltip(tooltip, item)
						end)

						self.panels[item.id] = icon
					end
				end
			end
		end
	end
end

function PANEL:SetGridSize(w, h)
	local iconSize = self.iconSize
	local newWidth = w * iconSize + 8
	local newHeight = h * iconSize + self:GetPadding(2) + self:GetPadding(4)

	self.gridW = w
	self.gridH = h

	self:SetSize(newWidth, newHeight)
	self:SetMinWidth(newWidth)
	self:SetMinHeight(newHeight)
	self:BuildSlots()
end

function PANEL:PerformLayout(width, height)
	BaseClass.PerformLayout(self, width, height)

	if (self.Sizing and self.gridW and self.gridH) then
		local newWidth = (width - 8) / self.gridW
		local newHeight = (height - self:GetPadding(2) + self:GetPadding(4)) / self.gridH

		self:SetIconSize((newWidth + newHeight) / 2)
		self:RebuildItems()
	end
end

function PANEL:BuildSlots()
	local iconSize = self.iconSize

	self.slots = self.slots or {}

	for _, v in ipairs(self.slots) do
		for _, v2 in ipairs(v) do
			v2:Remove()
		end
	end

	self.slots = {}

	for x = 1, self.gridW do
		self.slots[x] = {}

		for y = 1, self.gridH do
			local slot = self:Add("DPanel")
			slot:SetZPos(-999)
			slot.gridX = x
			slot.gridY = y
			slot:SetPos((x - 1) * iconSize + 4, (y - 1) * iconSize + self:GetPadding(2))
			slot:SetSize(iconSize, iconSize)
			slot.Paint = function(panel, width, height)
				derma.SkinFunc("PaintInventorySlot", panel, width, height)
			end

			self.slots[x][y] = slot
		end
	end
end

function PANEL:RebuildItems()
	local iconSize = self.iconSize

	for x = 1, self.gridW do
		for y = 1, self.gridH do
			local slot = self.slots[x][y]

			slot:SetPos((x - 1) * iconSize + 4, (y - 1) * iconSize + self:GetPadding(2))
			slot:SetSize(iconSize, iconSize)
		end
	end

	for _, v in pairs(self.panels) do
		if (IsValid(v)) then
			v:SetPos(self.slots[v.gridX][v.gridY]:GetPos())
			v:SetSize(v.gridW * iconSize, v.gridH * iconSize)
		end
	end
end

function PANEL:PaintDragPreview(width, height, mouseX, mouseY, itemPanel)
	local iconSize = self.iconSize
	local item = itemPanel:GetItemTable()

	if (item) then
		local inventory = ix.item.inventories[self.invID]
		local gridW, gridH = itemPanel.gridW, itemPanel.gridH

		if (itemPanel.GetPendingGridSize) then
			gridW, gridH = itemPanel:GetPendingGridSize()
		end

		local dropX = math.ceil((mouseX - 4 - (gridW - 1) * 32) / iconSize)
		local dropY = math.ceil((mouseY - self:GetPadding(2) - (gridH - 1) * 32) / iconSize)

		local hoveredPanel = vgui.GetHoveredPanel()

		if (IsValid(hoveredPanel) and hoveredPanel != itemPanel and hoveredPanel.GetItemTable) then
			local hoveredItem = hoveredPanel:GetItemTable()

			if (hoveredItem) then
				local info = hoveredItem.functions.combine

				if (info and info.OnCanRun and info.OnCanRun(hoveredItem, {item.id}) != false) then
					surface.SetDrawColor(ColorAlpha(derma.GetColor("Info", self, Color(200, 0, 0)), 20))
					surface.DrawRect(
						hoveredPanel.x,
						hoveredPanel.y,
						hoveredPanel:GetWide(),
						hoveredPanel:GetTall()
					)

					self.combineItem = hoveredItem

					return
				end
			end
		end

		self.combineItem = nil

		-- don't draw grid if we're dragging it out of bounds
		if (inventory) then
			local invWidth, invHeight = inventory:GetSize()

			if (dropX < 1 or dropY < 1 or
				dropX + gridW - 1 > invWidth or
				dropY + gridH - 1 > invHeight) then
				return
			end
		end

		local bEmpty = true

		for x = 0, gridW - 1 do
			for y = 0, gridH - 1 do
				local x2 = dropX + x
				local y2 = dropY + y

				bEmpty = self:IsEmpty(x2, y2, itemPanel)

				if (!bEmpty) then
					-- no need to iterate further since we know something is blocking the hovered grid cells, break through both loops
					goto finish
				end
			end
		end

		::finish::
		local previewColor = ColorAlpha(derma.GetColor(bEmpty and "Success" or "Error", self, Color(200, 0, 0)), 20)

		surface.SetDrawColor(previewColor)
		surface.DrawRect(
			(dropX - 1) * iconSize + 4,
			(dropY - 1) * iconSize + self:GetPadding(2),
			gridW * iconSize,
			gridH * iconSize
		)
	end
end

function PANEL:PaintOver(width, height)
	local panel = self.previewPanel

	if (IsValid(panel)) then
		local itemPanel = (dragndrop.GetDroppable() or {})[1]

		if (IsValid(itemPanel)) then
			self:PaintDragPreview(width, height, self.previewX, self.previewY, itemPanel)
		end
	end

	self.previewPanel = nil
end

function PANEL:IsEmpty(x, y, this)
	return (self.slots[x] and self.slots[x][y]) and (!IsValid(self.slots[x][y].item) or self.slots[x][y].item == this)
end

function PANEL:IsAllEmpty(x, y, width, height, this)
	for x2 = 0, width - 1 do
		for y2 = 0, height - 1 do
			if (!self:IsEmpty(x + x2, y + y2, this)) then
				return false
			end
		end
	end

	return true
end

function PANEL:OnTransfer(oldX, oldY, x, y, oldInventory, noSend)
	local inventories = ix.item.inventories
	local inventory = inventories[oldInventory.invID]
	local inventory2 = inventories[self.invID]
	local item

	if (inventory) then
		item = inventory:GetItemAt(oldX, oldY)
	end

	if (!item and oldInventory and oldInventory.panels) then
		for _, icon in pairs(oldInventory.panels) do
			if (IsValid(icon) and icon.gridX == oldX and icon.gridY == oldY and icon.itemTable) then
				item = icon.itemTable
				break
			end
		end
	end

	if (!item) then
		return false
	end

	if (inventory) then
		if (hook.Run("CanTransferItem", item, inventories[oldInventory.invID], inventories[self.invID]) == false) then
			return false, "notAllowed"
		end

		if (item.CanTransfer and
			item:CanTransfer(inventory, inventory != inventory2 and inventory2 or nil) == false) then
			return false
		end
	end

	if (!item or !inventory2) then
		return false
	end

	local width, height = item.width or 1, item.height or 1
	local drag = ix.item.dragIcon

	if (!noSend and IsValid(drag) and drag.itemTable == item and drag.GetPendingGridSize) then
		width, height = drag:GetPendingGridSize()
	end

	width = math.max(tonumber(width) or 1, 1)
	height = math.max(tonumber(height) or 1, 1)

	-- GetSize returns two numbers. Folding the call into `and`/`or` keeps only the first.
	local invW, invH

	if (inventory2.GetSize) then
		invW, invH = inventory2:GetSize()
	else
		invW, invH = inventory2.w, inventory2.h
	end

	if (!invW or !invH or !x or !y or x < 1 or y < 1 or x + width - 1 > invW or y + height - 1 > invH) then
		return false
	end

	if (!noSend) then
		local rotated = false

		if (item._pendingRotate != nil) then
			rotated = item._pendingRotate and true or false
		elseif (item.GetData) then
			rotated = item:GetData("rotated", false) and true or false
		end

		local function sendMove()
			net.Start("ixInventoryMove")
				net.WriteUInt(oldX, 6)
				net.WriteUInt(oldY, 6)
				net.WriteUInt(x, 6)
				net.WriteUInt(y, 6)
				net.WriteUInt(oldInventory.invID, 32)
				net.WriteUInt(self != oldInventory and self.invID or oldInventory.invID, 32)
				net.WriteBool(rotated)
			net.SendToServer()
		end

		-- Backpack <-> main inventory moves cost an Interact action in combat.
		-- Mirrors the server gate: only crossings involving the character's
		-- main inventory (or bag<->bag) are charged.
		local fromInvID = oldInventory and oldInventory.invID
		local toInvID = self != oldInventory and self.invID or (oldInventory and oldInventory.invID)
		local fromBag = isBagInventoryClient(fromInvID)
		local toBag = isBagInventoryClient(toInvID)
		local gated = false
		local rpgRef = ix.haven and ix.haven.rpg

		if ((fromBag or toBag)
			and rpgRef and rpgRef.RequestInteractPermit
			and LocalPlayer():GetNWBool("ixSf2eInCombat", false)) then
			local character = LocalPlayer():GetCharacter()
			local mainInv = character and character.GetInventory and character:GetInventory()
			local mainInvID = mainInv and mainInv.GetID and mainInv:GetID()
			local crosses = (fromBag and (tonumber(toInvID) == tonumber(mainInvID) or toBag))
				or (toBag and tonumber(fromInvID) == tonumber(mainInvID))

			if (crosses) then
				gated = true
				rpgRef.RequestInteractPermit("move", {
					itemID = item.id,
					fromInv = fromInvID,
					toInv = toInvID
				}, sendMove)
			end
		end

		if (!gated) then
			sendMove()
		end

		item._pendingRotate = nil
	end

	local function clearItem(target)
		if (!target or !target.slots) then
			return
		end

		for _, column in pairs(target.slots) do
			if (istable(column)) then
				for slotY, found in pairs(column) do
					if (found == item or (istable(found) and found.id == item.id)) then
						column[slotY] = nil
					end
				end
			end
		end
	end

	clearItem(inventory)

	if (inventory != inventory2) then
		clearItem(inventory2)
	end

	item.gridX = x
	item.gridY = y
	item.invID = inventory2:GetID()

	for offsetX = 0, width - 1 do
		for offsetY = 0, height - 1 do
			local slotX = x + offsetX
			local slotY = y + offsetY

			inventory2.slots[slotX] = inventory2.slots[slotX] or {}
			inventory2.slots[slotX][slotY] = item
		end
	end
end

function PANEL:AddIcon(model, x, y, w, h, skin, bodygroups)
	local iconSize = self.iconSize

	w = w or 1
	h = h or 1

	if (self.slots[x] and self.slots[x][y]) then
		local panel = self:Add("ixItemIcon")
		panel:SetSize(w * iconSize, h * iconSize)
		panel:SetZPos(999)
		panel:InvalidateLayout(true)
		panel:SetModel(model, skin, bodygroups)

		panel:SetPos(self.slots[x][y]:GetPos())
		panel.gridX = x
		panel.gridY = y
		panel.gridW = w
		panel.gridH = h

		local inventory = ix.item.inventories[self.invID]
		local itemTable = inventory and inventory:GetItemAt(panel.gridX, panel.gridY)

		-- The menu panel's inventory object and ix.item.inventories[id] can diverge.
		-- Old Helix did not destroy the icon in that case.
		if (!istable(itemTable)) then
			local character = LocalPlayer():GetCharacter()
			local main = character and character.GetInventory and character:GetInventory()

			if (main and main.GetItemAt) then
				local found = main:GetItemAt(panel.gridX, panel.gridY)

				if (istable(found)) then
					itemTable = found
				end
			end
		end

		if (!istable(itemTable)) then
			panel:Remove()
			return
		end

		if itemTable.renderModelPanel then
			local mdlPanel = vgui.Create("DModelPanel", panel)
			mdlPanel:Dock(FILL)
			mdlPanel:SetModel(model)

			local ent = mdlPanel:GetEntity()

			if bodygroups then
				ent:SetBodyGroups(bodygroups)
			end

			function mdlPanel:LayoutEntity(entity) return end

			mdlPanel:SetFOV(itemTable.renderModelPanel.fov)

			mdlPanel:SetLookAt(itemTable.renderModelPanel.lookat)
			local camPos = mdlPanel:GetCamPos()
			mdlPanel:SetCamPos(camPos + itemTable.renderModelPanel.offset)
			
			mdlPanel:SetDisabled(true)
			mdlPanel:SetKeyboardInputEnabled(false)
			mdlPanel:SetMouseInputEnabled(false)

			panel.Paint = function(this, width, height) end
			panel.mdlPanel = mdlPanel

		else
			if (itemTable.exRender) then
				panel.Icon:SetVisible(false)
				panel.ExtraPaint = function(this, panelX, panelY)
					if (IsValid(this.Icon)) then
						this.Icon:SetVisible(false)
					end

					local exIcon = ikon:GetIcon(itemTable.uniqueID)
					if (exIcon) then
						surface.SetMaterial(exIcon)
						surface.SetDrawColor(color_white)
						surface.DrawTexturedRect(0, 0, panelX, panelY)
					else
						ikon:renderIcon(
							itemTable.uniqueID,
							itemTable.width,
							itemTable.height,
							itemTable:GetModel(),
							itemTable.iconCam
						)
					end
				end
			else
				-- yeah..
				RenderNewIcon(panel, itemTable)
			end
		end

		panel:SetInventoryID((inventory and inventory.GetID and inventory:GetID()) or self.invID or 0)
		panel:SetItemTable(itemTable)
		ix.item.SetupRotatedIcon(panel, itemTable)

		panel.slots = {}

		for i = 0, w - 1 do
			for i2 = 0, h - 1 do
				local slot = self.slots[x + i] and self.slots[x + i][y + i2]

				if (IsValid(slot)) then
					slot.item = panel
					panel.slots[#panel.slots + 1] = slot
				end
			end
		end

		-- Link whatever cells exist, then drop the previous icon. Destroying this
		-- panel when a forged footprint ran off the grid left the item in the
		-- server inventory with no client icon until relog.
		local previous = self.panels[itemTable:GetID()]

		if (IsValid(previous) and previous != panel) then
			previous:Remove()
		end

		return panel
	end
end

function PANEL:ReceiveDrop(panels, bDropped, menuIndex, x, y)
	local panel = panels[1]

	if (!IsValid(panel)) then
		self.previewPanel = nil
		return
	end

	if (bDropped) then
		local inventory = ix.item.inventories[self.invID]

		if (inventory and panel.OnDrop) then
			local gridW, gridH = panel.gridW, panel.gridH

			if (panel.GetPendingGridSize) then
				gridW, gridH = panel:GetPendingGridSize()
			end

			local dropX = math.ceil((x - 4 - (gridW - 1) * 32) / self.iconSize)
			local dropY = math.ceil((y - self:GetPadding(2) - (gridH - 1) * 32) / self.iconSize)

			panel:OnDrop(true, self, inventory, dropX, dropY)
		end

		self.previewPanel = nil
	else
		self.previewPanel = panel
		self.previewX = x
		self.previewY = y
	end
end

vgui.Register("ixInventory", PANEL, "DFrame")

hook.Add("CreateMenuButtons", "ixInventory", function(tabs)
	if (hook.Run("CanPlayerViewInventory") == false) then
		return
	end

	tabs["inv"] = {
		bDefault = true,
		Create = function(info, container)
			local canvas = container:Add("DTileLayout")
			local canvasLayout = canvas.PerformLayout
			canvas.PerformLayout = nil -- we'll layout after we add the panels instead of each time one is added
			canvas:SetBorder(0)
			canvas:SetSpaceX(2)
			canvas:SetSpaceY(2)
			canvas:Dock(FILL)

			ix.gui.menuInventoryContainer = canvas

			local panel = canvas:Add("ixInventory")
			panel:SetPos(0, 0)
			panel:SetDraggable(false)
			panel:SetSizable(false)
			panel:SetTitle(nil)
			panel.bNoBackgroundBlur = true
			panel.childPanels = {}

			local inventory = LocalPlayer():GetCharacter():GetInventory()

			if (inventory) then
				panel:SetInventory(inventory)
			end

			ix.gui.inv1 = panel

			if (ix.option.Get("openBags", true)) then
				for _, v in pairs(inventory:GetItems()) do
					if (!v.isBag and v.dontShowView != true) then
						continue
					end

					v.functions.View.OnClick(v)
				end
			end

			canvas.PerformLayout = canvasLayout
			canvas:Layout()
		end
	}
end)

hook.Add("PostRenderVGUI", "ixInvHelper", function()
	local pnl = ix.gui.inv1

	hook.Run("PostDrawInventory", pnl)
end)
