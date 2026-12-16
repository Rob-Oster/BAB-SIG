local PLUGIN = PLUGIN

ix.haven = ix.haven or {}
ix.haven.invShell = ix.haven.invShell or {}

local SHELL = ix.haven.invShell

SHELL.ANIM_TIME = 0.35
SHELL.BASELINE_OFFSET_X = 16
SHELL.BASELINE_OFFSET_Y = 25
SHELL.EQUIPMENT_PANEL_OFFSET_X = -50
SHELL.EQUIPMENT_PANEL_OFFSET_Y = 0
-- ui_main_inventory_equip.png includes transparent padding above the visible frame.
SHELL.EQUIPMENT_PANEL_VISUAL_LIFT = 119
SHELL.CONTENT_GAP = 8
SHELL.INVENTORY_PANEL_OFFSET_X = 0
SHELL.BAG_PANEL_GAP = 8
SHELL.MISC_PANEL_OFFSET_X = -20
SHELL.RADIO_PANEL_OFFSET_X = 0
SHELL.CORNER_BUTTON_SIZE = 28
SHELL.CORNER_BUTTON_NATIVE_H = 32
SHELL.CORNER_BUTTON_SCALE = 0.85
SHELL.MINIMISE_BUTTON_SIZE = 20
SHELL.DISPLAY_SCALE = 0.5

SHELL.MAT = {
	logoLeft = "havens/vgui/storage_box_logo_openleft.png",
	logoRight = "havens/vgui/storage_box_logo_openright.png",
	logoBottomClosed = "havens/vgui/storage_box_logo_opendown.png",
	logoBottomOpen = "havens/vgui/storage_box_logo_openup.png",
	minimise = "havens/vgui/minimise.png",
	radioNone = "havens/vgui/radio_noradio.png",
	radioBg = "havens/vgui/radio_bg.png",
	misc = "havens/vgui/ui_main_inventory_misc.png",
	ammo = "havens/vgui/ui_main_inventory_ammo_base.png",
}

SHELL.RADIO_UNIQUE_IDS = {
	"module_radio",
	"handheld_radio",
	"walkietalkie",
	"longrange",
	"duplexradio",
	"duplexwalkie",
	"hybridradio",
	"hybridwalkie",
}

local materialCache = {}

function SHELL.GetMaterial(path)
	if (materialCache[path] == nil) then
		materialCache[path] = Material(path, "noclamp smooth")
	end

	return materialCache[path]
end

function SHELL.GetMaterialSize(path)
	local material = SHELL.GetMaterial(path)

	if (!material or material:IsError()) then
		return 64, 64
	end

	local w, h = material:Width(), material:Height()

	if (w <= 0 or h <= 0) then
		return 64, 64
	end

	return w, h
end

function SHELL.ScaleMaterialToHeight(path, targetHeight, maxScale)
	local nativeW, nativeH = SHELL.GetMaterialSize(path)

	if (nativeH <= 0) then
		return 64, targetHeight
	end

	local scale = targetHeight / nativeH

	if (maxScale) then
		scale = math.min(scale, maxScale)
	end

	return math.max(1, math.Round(nativeW * scale)), math.max(1, math.Round(nativeH * scale))
end

function SHELL.ScaleMaterialToWidth(path, targetWidth, maxScale)
	local nativeW, nativeH = SHELL.GetMaterialSize(path)

	if (nativeW <= 0) then
		return targetWidth, 64
	end

	local scale = targetWidth / nativeW

	if (maxScale) then
		scale = math.min(scale, maxScale)
	end

	return math.max(1, math.Round(nativeW * scale)), math.max(1, math.Round(nativeH * scale))
end

function SHELL.GetCornerButtonSize(path)
	path = path or SHELL.MAT.logoLeft

	local targetH = SHELL.CORNER_BUTTON_NATIVE_H * (SHELL.CORNER_BUTTON_SCALE or 1)

	if (PLUGIN and PLUGIN.ScaleEquipmentCoord) then
		targetH = PLUGIN:ScaleEquipmentCoord(targetH)
	elseif (PLUGIN and PLUGIN.GetEquipmentBgScale) then
		targetH = math.Round(targetH * PLUGIN:GetEquipmentBgScale())
	end

	return SHELL.ScaleMaterialToHeight(path, targetH)
end

function SHELL.GetCornerButtonMaterial(side, isOpen)
	if (side == "left") then
		return isOpen and SHELL.MAT.logoRight or SHELL.MAT.logoLeft
	elseif (side == "right") then
		return isOpen and SHELL.MAT.logoLeft or SHELL.MAT.logoRight
	end

	return isOpen and SHELL.MAT.logoBottomOpen or SHELL.MAT.logoBottomClosed
end

function SHELL.GetMiscSlideMetrics()
	if (!PLUGIN or !PLUGIN.equipmentMiscSlide) then
		return
	end

	local slide = PLUGIN.equipmentMiscSlide
	local equipW, equipH = PLUGIN:GetEquipmentPaneSize()
	local originX = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(slide.originTexX, "x"))
	-- Full misc panel width (same canvas as equip); slides from originTexX and extends past equip edge.
	local fullW = equipW

	return {
		originX = originX,
		originY = 0,
		panelH = equipH,
		fullW = fullW,
		u0 = 0,
		v0 = 0,
		u1 = 1,
		v1 = 1,
	}
end

function SHELL.GetMiscSlidePushWidth(animRightW, equipW, originX)
	return math.max(0, originX + animRightW - equipW)
end

function SHELL.GetRadioSlideMetrics()
	if (!PLUGIN or !PLUGIN.equipmentRadioSlide) then
		return
	end

	local slide = PLUGIN.equipmentRadioSlide
	local texW = PLUGIN.equipmentBgTextureW or 3010
	local _, equipH = PLUGIN:GetEquipmentPaneSize()
	local equipConnectTexX = slide.equipConnectTexX or slide.connectTexX or 554
	local radioLeftTexX = slide.radioLeftTexX or equipConnectTexX
	local radioRightTexX = slide.radioRightTexX or 2810
	local connectX = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(equipConnectTexX, "x"))
	local stripTexW = radioRightTexX - radioLeftTexX
	local fullW = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(stripTexW, "x"))

	return {
		connectX = connectX,
		originY = 0,
		panelH = equipH,
		fullW = fullW,
		u0 = radioLeftTexX / texW,
		v0 = 0,
		u1 = radioRightTexX / texW,
		v1 = 1,
	}
end

function SHELL.GetRadioSlideVisibleWidth(animLeftW, connectX)
	return math.max(0, animLeftW - connectX)
end

function SHELL.GetRadioSlidePushWidth(animLeftW, connectX)
	return SHELL.GetRadioSlideVisibleWidth(animLeftW, connectX)
end

function SHELL.GetAmmoSlideMetrics()
	if (!PLUGIN or !PLUGIN.equipmentAmmoSlide) then
		return
	end

	local slide = PLUGIN.equipmentAmmoSlide
	local texW = PLUGIN.equipmentBgTextureW or 3010
	local texH = PLUGIN.equipmentBgTextureH or 3880
	local equipW = select(1, PLUGIN:GetEquipmentPaneSize())
	local panelW = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(slide.equipTopRightTexX - slide.equipTopLeftTexX, "x"))
	local originX = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(slide.equipTopLeftTexX, "x"))
	local fullH = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(texH - slide.ammoTopTexY, "y"))

	return {
		originX = originX,
		originY = PLUGIN:ScaleEquipmentCoord(PLUGIN:TextureToEquipmentCoord(slide.equipTopTexY, "y")),
		panelW = math.min(panelW, equipW - originX),
		fullH = fullH,
		u0 = slide.ammoTopLeftTexX / texW,
		v0 = slide.ammoTopTexY / texH,
		u1 = slide.ammoTopRightTexX / texW,
		v1 = 1,
	}
end

function SHELL.GetEquipmentCornerLayout(key, materialPath)
	if (!PLUGIN or !PLUGIN.equipmentCornerButtons) then
		return
	end

	local corner = PLUGIN.equipmentCornerButtons[key]

	if (!corner or !corner.anchor) then
		return
	end

	local anchor = corner.anchor
	local btnW, btnH = SHELL.GetCornerButtonSize(materialPath)
	local cx, cy

	if (anchor.texCx != nil) then
		cx = PLUGIN:TextureToEquipmentCoord(anchor.texCx, "x")
		cy = PLUGIN:TextureToEquipmentCoord(anchor.texCy or 0, "y")
	elseif (anchor.cx != nil) then
		cx = anchor.cx
		cy = anchor.cy or 0
	else
		cx = anchor.x or 0
		cy = anchor.y or 0
	end

	local x = PLUGIN:ScaleEquipmentCoord(cx)
	local y = PLUGIN:ScaleEquipmentCoord(cy)

	if (anchor.texCx == nil and anchor.cx == nil) then
		if (anchor.alignX == "right") then
			x = x - btnW
		end

		if (anchor.alignY == "bottom") then
			y = y - btnH
		end
	else
		x = x - (anchor.alignX == "right" and btnW or anchor.alignX == "center" and btnW * 0.5 or 0)
		y = y - (anchor.alignY == "bottom" and btnH or anchor.alignY == "center" and btnH * 0.5 or 0)
	end

	return {
		x = x,
		y = y,
		w = btnW,
		h = btnH,
	}
end

function SHELL.PaintMaterial(path, x, y, w, h, flipX, u0, v0, u1, v1)
	local material = SHELL.GetMaterial(path)

	if (!material or material:IsError()) then
		return
	end

	u0 = u0 or 0
	v0 = v0 or 0
	u1 = u1 or 1
	v1 = v1 or 1

	if (flipX) then
		u0, u1 = u1, u0
	end

	render.PushFilterMin(TEXFILTER.NONE)
	render.PushFilterMag(TEXFILTER.NONE)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(material)
	surface.DrawTexturedRectUV(x, y, w, h, u0, v0, u1, v1)
	render.PopFilterMag()
	render.PopFilterMin()
end

function SHELL.CharacterHasInventoryRadio(character)
	if (!character) then
		return false
	end

	local inventory = character:GetInventory()

	if (!inventory) then
		return false
	end

	for _, uniqueID in ipairs(SHELL.RADIO_UNIQUE_IDS) do
		local items = inventory:GetItemsByUniqueID(uniqueID, true)

		if (items and next(items) != nil) then
			return true
		end
	end

	return false
end

function SHELL.GetRadioSlideMaterial(character)
	if (SHELL.CharacterHasInventoryRadio(character)) then
		return SHELL.MAT.radioBg
	end

	return SHELL.MAT.radioNone
end

function SHELL.CustomizeInventoryCloseButton(panel)
	if (!IsValid(panel) or !IsValid(panel.btnClose)) then
		return
	end

	local size = SHELL.MINIMISE_BUTTON_SIZE
	local material = SHELL.GetMaterial(SHELL.MAT.minimise)

	if (material and !material:IsError()) then
		local matW, matH = material:Width(), material:Height()
		local scale = size / math.max(matW, matH)

		size = math.max(12, math.Round(math.max(matW, matH) * scale))
	end

	panel.btnClose:SetText("")
	panel.btnClose:SetSize(size, size)
	panel.btnClose:SetZPos(9999)

	panel.btnClose.Paint = function(button, width, height)
		SHELL.PaintMaterial(SHELL.MAT.minimise, 0, 0, width, height)
	end

	-- DFrame:PerformLayout pins btnClose at Y=0, which merges with our 1px chrome.
	local rightInset = 4
	local topInset = 4

	panel.btnClose:SetPos(panel:GetWide() - size - rightInset, topInset)

	if (!panel._havenCloseLayoutHooked) then
		panel._havenCloseLayoutHooked = true

		local oldPerformLayout = panel.PerformLayout

		panel.PerformLayout = function(self, width, height)
			if (oldPerformLayout) then
				oldPerformLayout(self, width, height)
			end

			if (IsValid(self.btnClose) and self.btnClose:IsVisible()) then
				SHELL.CustomizeInventoryCloseButton(self)
			end
		end
	end
end

function SHELL.ApplyInventoryCloseButtonLayout(panel)
	if (!IsValid(panel) or !IsValid(panel.btnClose) or !panel.btnClose:IsVisible()) then
		return
	end

	SHELL.CustomizeInventoryCloseButton(panel)

	if ((SHELL.IsBagInventoryPanel(panel) or SHELL.IsStorageBagInventoryPanel(panel)) and ix.haven.bagUI) then
		ix.haven.bagUI.HookBagCloseButton(panel)
	end
end

function SHELL.CloseCollidingBagPanels(canvas, maxX, maxY)
	if (!IsValid(canvas) or !IsValid(ix.gui.inv1)) then
		return
	end

	for _, child in pairs(canvas:GetChildren()) do
		if (!IsValid(child) or child == ix.gui.inv1) then
			continue
		end

		local x, y = child:GetPos()
		local childW, childH = child:GetWide(), child:GetTall()

		if (x < -1 or y < -1 or x + childW > maxX + 1 or y + childH > maxY + 1) then
			if (child.invID) then
				ix.gui["inv" .. child.invID] = nil
			end

			if (child.Close) then
				child:Close()
			else
				child:Remove()
			end
		end
	end
end

function SHELL.GetBagItemForInventory(invID)
	if (!invID) then
		return
	end

	for _, item in pairs(ix.item.instances) do
		if (item.isBag and item:GetData("id") == invID) then
			return item
		end
	end
end

function SHELL.IsStorageInventoryPanel(panel)
	if (!IsValid(panel)) then
		return false
	end

	local current = panel

	while (IsValid(current)) do
		if (current:GetClassName() == "ixStorageView" or current == ix.gui.openedStorage) then
			return true
		end

		current = current:GetParent()
	end

	return false
end

function SHELL.IsStorageBagInventoryPanel(panel)
	if (!IsValid(panel) or !panel.bHavenInventoryStyle or !panel.invID) then
		return false
	end

	if (!IsValid(ix.gui.openedStorage) or panel:GetParent() != ix.gui.openedStorage) then
		return false
	end

	local storageView = ix.gui.openedStorage

	if (panel == storageView.storageInventory or panel == storageView.playerInventoryPanel) then
		return false
	end

	return SHELL.GetBagItemForInventory(panel.invID) != nil
end

function SHELL.IsBagInventoryPanel(panel)
	if (!IsValid(panel) or !panel.bHavenInventoryStyle or !panel.invID) then
		return false
	end

	-- Character-search panels must never be treated as local menu bags.
	if (panel.bCharSearchPanel) then
		return false
	end

	if (SHELL.IsStorageInventoryPanel(panel)) then
		return false
	end

	return SHELL.GetBagItemForInventory(panel.invID) != nil
end

function SHELL.IsInventoryItemIcon(panel)
	if (!IsValid(panel)) then
		return false
	end

	if (panel.itemTable) then
		return true
	end

	if (panel.GetItemTable and panel:GetItemTable()) then
		return true
	end

	return panel.GetName and panel:GetName() == "ixItemIcon"
end

function SHELL.IsCharSearchFloatingPanel(panel)
	return IsValid(panel) and panel.bCharSearchPanel and panel.bCharSearchFloating == true
end

function SHELL.ShouldStartBagDrag(panel, hovered)
	if (!SHELL.IsBagInventoryPanel(panel)
		and !SHELL.IsStorageBagInventoryPanel(panel)
		and !SHELL.IsCharSearchFloatingPanel(panel)) then
		return false
	end

	while (IsValid(hovered) and hovered != panel) do
		if (hovered == panel.btnClose) then
			return false
		end

		if (SHELL.IsInventoryItemIcon(hovered)) then
			return false
		end

		hovered = hovered:GetParent()
	end

	return true
end

function SHELL.ClampBagPanelPosition(panel)
	if (!IsValid(panel)) then
		return
	end

	local parent = panel:GetParent()
	local w, h = panel:GetWide(), panel:GetTall()
	local x, y = panel:GetPos()

	-- Char-search bag popups are unparented MakePopup panels — clamp to the screen.
	if (SHELL.IsCharSearchFloatingPanel(panel) or !IsValid(parent) or parent == vgui.GetWorldPanel()) then
		panel:SetPos(
			math.Clamp(x, 0, math.max(0, ScrW() - w)),
			math.Clamp(y, 0, math.max(0, ScrH() - h))
		)
		return
	end

	if (parent == ix.gui.havenInventoryShell and SHELL.ClampBagPositionToShell) then
		x, y = SHELL.ClampBagPositionToShell(x, y, w, h, parent)
	else
		local maxX = math.max(0, parent:GetWide() - w)
		local maxY = math.max(0, parent:GetTall() - h)

		x = math.Clamp(x, 0, maxX)
		y = math.Clamp(y, 0, maxY)
	end

	panel:SetPos(x, y)
end

function SHELL.ClampBagPositionToShell(x, y, w, h, shell)
	shell = shell or ix.gui.havenInventoryShell

	if (!IsValid(shell) or !isnumber(x) or !isnumber(y)) then
		return x, y
	end

	w = math.max(tonumber(w) or 0, 1)
	h = math.max(tonumber(h) or 0, 1)

	local maxX = math.max(0, shell:GetWide() - w)
	local maxY = math.max(0, shell:GetTall() - h)

	return math.Clamp(x, 0, maxX), math.Clamp(y, 0, maxY)
end

function SHELL.SetBagPanelReady(panel, bReady)
	if (!IsValid(panel)) then
		return
	end

	panel:SetVisible(bReady != false)
	panel:SetPaintedManually(bReady == false)
end

function SHELL.GetMainInventoryShellRect()
	local mainInv = ix.gui.inv1
	local shell = ix.gui.havenInventoryShell

	if (!IsValid(mainInv) or !IsValid(shell)) then
		return
	end

	local x, y = mainInv:GetPos()
	local parent = mainInv:GetParent()

	while (IsValid(parent) and parent != shell) do
		local px, py = parent:GetPos()

		x = x + px
		y = y + py
		parent = parent:GetParent()
	end

	if (parent == shell) then
		local mainW, mainH = mainInv:GetWide(), mainInv:GetTall()

		if (mainW >= 32) then
			return x, y, mainW, mainH
		end
	end

	local screenX, screenY = mainInv:LocalToScreen(0, 0)
	local shellX, shellY = shell:ScreenToLocal(screenX, screenY)
	local mainW, mainH = mainInv:GetWide(), mainInv:GetTall()

	if (mainW < 32) then
		return
	end

	return shellX, shellY, mainW, mainH
end

function SHELL.IsMainInventoryReady(panel)
	panel = panel or ix.gui.inv1

	return IsValid(panel)
		and isnumber(panel.gridH) and panel.gridH > 0
		and isnumber(panel.iconSize) and panel.iconSize > 0
		and panel:GetWide() >= 32
		and panel:GetTall() >= 32
end

function SHELL.IsShellLayoutReady()
	local shell = ix.gui.havenInventoryShell
	local anchorX, _, mainW, mainH = SHELL.GetMainInventoryShellRect()

	return IsValid(shell) and isnumber(anchorX) and isnumber(mainW) and mainW >= 32 and isnumber(mainH) and mainH >= 32
end

function SHELL.IsMenuInventoryActive()
	return IsValid(ix.gui.menu) and !ix.gui.menu.bClosing and IsValid(ix.gui.havenInventoryShell)
end

function SHELL.EnsureCharacterInventoryRef(character)
	character = character or (LocalPlayer().GetCharacter and LocalPlayer():GetCharacter())

	if (!character) then
		return false
	end

	local inventory = character.vars.inv and character.vars.inv[1]

	if (inventory) then
		return true
	end

	local charID = character:GetID()

	-- Prefer inventories still owned by this character.
	for _, candidate in pairs(ix.item.inventories) do
		if (candidate and candidate.owner == charID and !(candidate.vars and candidate.vars.isBag)) then
			character.vars.inv = {candidate}

			return true
		end
	end

	-- Fallback: inventory UI may still hold the live object after a Sync wipe.
	if (IsValid(ix.gui.inv1) and ix.gui.inv1.GetInventory) then
		local panelInv = ix.gui.inv1:GetInventory()

		if (panelInv and (panelInv.owner == charID or panelInv.owner == nil)) then
			character.vars.inv = {panelInv}

			return true
		end
	end

	return false
end

function SHELL.RefreshAfterCharacterResync(character)
	character = character or (LocalPlayer().GetCharacter and LocalPlayer():GetCharacter())

	if (!character or LocalPlayer():GetCharacter() != character) then
		return
	end

	SHELL.EnsureCharacterInventoryRef(character)
	SHELL.CancelPendingInventoryLayout(SHELL.IsMenuInventoryActive())

	if (IsValid(ix.gui.inv1)) then
		local inventory = character:GetInventory()

		if (inventory) then
			ix.gui.inv1:SetInventory(inventory)
		end
	end

	local plugin = ix.plugin.Get("havensequipmentpane")

	if (plugin and plugin.RefreshInventoryEquipmentPane) then
		plugin:RefreshInventoryEquipmentPane()
	end

	if (SHELL.IsMenuInventoryActive()) then
		SHELL.RequestInventoryTabSetup({
			shell = ix.gui.havenInventoryShell,
			panel = ix.gui.inv1,
			character = character,
			plugin = plugin,
		})
	end
end

function SHELL.GetBagPanelShellPosition(bag, shell)
	shell = shell or ix.gui.havenInventoryShell

	if (!IsValid(bag) or !IsValid(shell)) then
		return
	end

	if (bag:GetParent() == shell) then
		return bag:GetPos()
	end

	local parent = bag:GetParent()

	if (!IsValid(parent)) then
		return
	end

	local px, py = bag:GetPos()
	local sx, sy = parent:LocalToScreen(px, py)

	return shell:ScreenToLocal(sx, sy)
end

function SHELL.CancelPendingInventoryLayout(bKeepBagRestore)
	SHELL._setupGeneration = (SHELL._setupGeneration or 0) + 1
	SHELL._inventorySetupActive = false

	if (!bKeepBagRestore) then
		SHELL._restoreSyncPending = nil
		SHELL._syncAfterLayout = nil
		SHELL._snapshotAfterLayout = nil
	end

	timer.Remove("ix.haven.InventoryTabSetup")
	timer.Remove("ix.haven.FinalizeMenuBagPanels")

	if (ix.haven.bagUI) then
		timer.Remove("ixHavenBagUISave")
		ix.haven.bagUI._pendingState = nil
	end
end

function SHELL.GetSavedBagPositionTable(character)
	character = character or (LocalPlayer().GetCharacter and LocalPlayer():GetCharacter())

	if (!character or !ix.haven.bagUI or !ix.haven.bagUI.HasSavedState(character)) then
		return
	end

	return ix.haven.bagUI.GetState(character).pos
end

function SHELL.NeedsBagRestoreRetry(character)
	if (!SHELL._restoreSyncPending) then
		return false
	end

	character = character or (LocalPlayer().GetCharacter and LocalPlayer():GetCharacter())

	if (!character or !ix.haven.bagUI) then
		return false
	end

	local state = ix.haven.bagUI.GetState(character)

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		local invID = tonumber(bag.invID)
		local saved = invID and state.pos[tostring(invID)]

		if (!saved or !ix.haven.bagUI.IsValidBagPosition(saved.x, saved.y)) then
			continue
		end

		if (!bag._havenBagUserPositioned) then
			return true
		end

		local x, y = bag:GetPos()

		if (math.abs(x - saved.x) > 4 or math.abs(y - saved.y) > 4) then
			return true
		end
	end

	return false
end

function SHELL.EnsureShellLayout(shell)
	shell = shell or ix.gui.havenInventoryShell

	if (!IsValid(shell)) then
		return false
	end

	shell:InvalidateLayout(true)

	if (shell.PerformLayout) then
		shell:PerformLayout(shell:GetWide(), shell:GetTall())
	end

	return true
end

function SHELL.FixZeroBagPositions()
	local shell = ix.gui.havenInventoryShell
	local anchorX, anchorY, mainW = SHELL.GetMainInventoryShellRect()
	local savedPosTable = SHELL.GetSavedBagPositionTable()

	if (!anchorX or !mainW or !IsValid(shell)) then
		return
	end

	local gap = SHELL.BAG_PANEL_GAP
	local cursorX = anchorX + mainW + gap
	local cursorY = anchorY

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		if (bag._havenBagUserPositioned) then
			continue
		end

		local invID = tonumber(bag.invID)
		local saved = invID and savedPosTable and savedPosTable[tostring(invID)]

		if (saved and ix.haven.bagUI and ix.haven.bagUI.IsValidBagPosition(saved.x, saved.y)) then
			continue
		end

		local x, y = bag:GetPos()

		if (x > 1 or y > 1) then
			continue
		end

		SHELL.EnsureBagPanelOnShell(bag, shell)

		local w, h = bag:GetWide(), bag:GetTall()

		if (w <= 0 or h <= 0) then
			continue
		end

		bag:SetPos(cursorX, cursorY)
		bag._havenBagPendingLayout = nil
		cursorX = cursorX + w + gap
	end
end

function SHELL.HasPendingBagLayout()
	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		if (bag._havenBagPendingLayout and !bag._havenBagUserPositioned) then
			return true
		end
	end

	return false
end

function SHELL.BagPanelNeedsLayoutSetup(panel)
	if (!SHELL.IsBagInventoryPanel(panel)) then
		return false
	end

	local shell = ix.gui.havenInventoryShell

	if (!IsValid(shell) or panel:GetParent() != shell) then
		return true
	end

	if (panel._havenBagPendingLayout or panel:GetWide() <= 0 or panel:GetTall() <= 0) then
		return true
	end

	if (panel._havenBagUserPositioned) then
		return false
	end

	local x, y = panel:GetPos()

	if (x > 1 or y > 1) then
		return false
	end

	return true
end

function SHELL.EnsureBagPanelOnShell(panel, shell)
	shell = shell or ix.gui.havenInventoryShell

	if (!SHELL.IsBagInventoryPanel(panel) or !IsValid(shell)) then
		return false
	end

	if (panel:GetParent() == shell) then
		panel:SetZPos(100)
		SHELL.SetBagPanelReady(panel, panel._havenBagPendingLayout != true)

		return true
	end

	local x, y = SHELL.GetBagPanelShellPosition(panel, shell)
	local wasReady = panel:IsVisible() and panel._havenBagPendingLayout != true

	panel:SetParent(shell)

	if (isnumber(x) and isnumber(y)) then
		panel:SetPos(x, y)
	end

	panel:SetZPos(100)
	SHELL.SetBagPanelReady(panel, wasReady and !panel._havenBagPendingLayout)

	return true
end

function SHELL.RequestFinalizeMenuBagPanels(delay)
	if (!SHELL.IsMenuInventoryActive()) then
		return
	end

	delay = delay or 0
	SHELL._finalizeGeneration = (SHELL._finalizeGeneration or 0) + 1

	local generation = SHELL._finalizeGeneration

	timer.Create("ix.haven.FinalizeMenuBagPanels", delay, 1, function()
		if (generation != SHELL._finalizeGeneration or !SHELL.IsMenuInventoryActive()) then
			return
		end

		if (SHELL._inventorySetupActive or !SHELL.IsShellLayoutReady()) then
			SHELL.RequestFinalizeMenuBagPanels(0.05)

			return
		end

		SHELL.FinalizeMenuBagPanels()
	end)
end

SHELL._setupGeneration = 0
SHELL.MAX_SETUP_ATTEMPTS = 24

function SHELL.RequestInventoryTabSetup(opts, delay, attempts)
	delay = delay or 0
	attempts = attempts or 0
	opts = istable(opts) and opts or {}

	SHELL._setupGeneration = SHELL._setupGeneration + 1
	opts.generation = SHELL._setupGeneration
	opts.attempts = attempts

	timer.Create("ix.haven.InventoryTabSetup", delay, 1, function()
		SHELL.RunInventoryTabSetup(opts)
	end)
end

function SHELL.RunInventoryTabSetup(opts)
	opts = istable(opts) and opts or {}

	if (opts.generation and opts.generation != SHELL._setupGeneration) then
		return
	end

	if (!SHELL.IsMenuInventoryActive()) then
		SHELL._inventorySetupActive = false
		return
	end

	local shell = opts.shell or ix.gui.havenInventoryShell
	local panel = opts.panel or ix.gui.inv1
	local character = opts.character or (LocalPlayer().GetCharacter and LocalPlayer():GetCharacter())
	local container = opts.container
	local plugin = opts.plugin
	local attempts = opts.attempts or 0

	SHELL.EnsureCharacterInventoryRef(character)

	if (!IsValid(shell) or !IsValid(panel)) then
		return
	end

	SHELL._inventorySetupActive = true
	SHELL.EnsureShellLayout(shell)

	if (plugin and plugin.AlignInventorySubpanel and IsValid(container)) then
		plugin:AlignInventorySubpanel(container)
	end

	if (!SHELL.IsMainInventoryReady(panel)) then
		SHELL._inventorySetupActive = false

		if (attempts < SHELL.MAX_SETUP_ATTEMPTS and SHELL.IsMenuInventoryActive()) then
			SHELL.RequestInventoryTabSetup(opts, 0.05, attempts + 1)
		end

		return
	end

	if (IsValid(panel) and panel.bHavenInventoryStyle) then
		ix.haven.RefreshInventoryGridLayout(panel)
	end

	if (character and ix.weight and ix.weight.BuildInventoryBar) then
		ix.weight.BuildInventoryBar(panel, character)
	end

	shell:MarkSlideTargetsDirty()
	SHELL.EnsureShellLayout(shell)

	if (character and ix.haven.bagUI and ix.haven.bagUI.EnsureMenuBagsRestored) then
		ix.haven.bagUI.EnsureMenuBagsRestored(character, true)
	elseif (character and ix.haven.bagUI and ix.haven.bagUI.RestoreMenuBags) then
		ix.haven.bagUI.RestoreMenuBags(character, true)
	end

	SHELL._inventorySetupActive = false
	SHELL.RequestFinalizeMenuBagPanels(0)
end

function SHELL.CollectMenuBagPanels()
	local bags = {}
	local seenPanels = {}
	local seenInvIDs = {}

	local function add(panel)
		if (!IsValid(panel) or seenPanels[panel] or !SHELL.IsBagInventoryPanel(panel)) then
			return
		end

		local invID = tonumber(panel.invID)

		if (invID and seenInvIDs[invID]) then
			return
		end

		seenPanels[panel] = true

		if (invID) then
			seenInvIDs[invID] = panel
		end

		bags[#bags + 1] = panel
	end

	local canvas = ix.gui.menuInventoryContainer

	if (IsValid(canvas)) then
		for _, child in pairs(canvas:GetChildren()) do
			add(child)
		end
	end

	local shell = ix.gui.havenInventoryShell

	if (IsValid(shell)) then
		for _, child in pairs(shell:GetChildren()) do
			add(child)
		end
	end

	table.sort(bags, function(a, b)
		return (a.invID or 0) < (b.invID or 0)
	end)

	return bags
end

function SHELL.ReparentOrphanCanvasBags()
	local shell = ix.gui.havenInventoryShell
	local canvas = ix.gui.menuInventoryContainer

	if (!IsValid(shell) or !IsValid(canvas)) then
		return
	end

	for _, child in pairs(canvas:GetChildren()) do
		if (IsValid(child) and child != ix.gui.inv1 and SHELL.IsBagInventoryPanel(child)) then
			SHELL.EnsureBagPanelOnShell(child, shell)
		end
	end
end

function SHELL.DeduplicateMenuBagPanels()
	local shell = ix.gui.havenInventoryShell
	local canvas = ix.gui.menuInventoryContainer
	local keepers = {}

	local function consider(panel)
		if (!IsValid(panel) or !SHELL.IsBagInventoryPanel(panel)) then
			return
		end

		local invID = tonumber(panel.invID)

		if (!invID) then
			return
		end

		local existing = keepers[invID]

		if (!IsValid(existing)) then
			keepers[invID] = panel
			ix.gui["inv" .. invID] = panel

			return
		end

		local drop = panel
		local keep = existing

		if (existing:GetParent() != shell and panel:GetParent() == shell) then
			drop = existing
			keep = panel
		end

		keepers[invID] = keep
		ix.gui["inv" .. invID] = keep

		if (IsValid(drop)) then
			drop:Remove()
		end
	end

	if (IsValid(canvas)) then
		for _, child in pairs(canvas:GetChildren()) do
			consider(child)
		end
	end

	if (IsValid(shell)) then
		for _, child in pairs(shell:GetChildren()) do
			consider(child)
		end
	end
end

function SHELL.CanSnapshotBagPanel(bag, shell)
	if (!IsValid(bag) or !IsValid(shell)) then
		return false
	end

	if (ix.haven.bagUI and ix.haven.bagUI._menuClosing) then
		return false
	end

	if (SHELL._inventorySetupActive or bag._havenBagPendingLayout or bag:GetWide() <= 0 or bag:GetTall() <= 0) then
		return false
	end

	if (bag:GetParent() != shell) then
		return false
	end

	local x, y = bag:GetPos()

	if (x <= 1 and y <= 1 and !bag._havenBagUserPositioned) then
		return false
	end

	return true
end

function SHELL.AreMenuBagPanelsReadyForSync()
	local shell = ix.gui.havenInventoryShell

	if (!IsValid(shell)) then
		return false
	end

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		if (!SHELL.CanSnapshotBagPanel(bag, shell)) then
			return false
		end
	end

	return true
end

function SHELL.ApplySavedBagPositions(character, bForce)
	character = character or (LocalPlayer().GetCharacter and LocalPlayer():GetCharacter())

	if (!character or !ix.haven.bagUI) then
		return
	end

	local state = ix.haven.bagUI.GetState(character)
	local shell = ix.gui.havenInventoryShell

	if (!state.pos or !IsValid(shell)) then
		return
	end

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		local invID = tonumber(bag.invID)

		if (!invID) then
			continue
		end

		local pos = state.pos[tostring(invID)]

		if (!pos or !ix.haven.bagUI.IsValidBagPosition(pos.x, pos.y, shell, bag:GetWide(), bag:GetTall())) then
			if (!bForce) then
				bag._havenBagUserPositioned = false
			end

			continue
		end

		if (!bForce and bag._havenBagUserPositioned) then
			local x, y = bag:GetPos()

			if (math.abs(x - pos.x) <= 4 and math.abs(y - pos.y) <= 4) then
				continue
			end
		end

		SHELL.EnsureBagPanelOnShell(bag, shell)

		local x, y = SHELL.ClampBagPositionToShell(pos.x, pos.y, bag:GetWide(), bag:GetTall(), shell)
		bag:SetPos(x, y)
		bag._havenBagUserPositioned = true
		bag._havenBagPendingLayout = nil
	end
end

function SHELL.LayoutMenuBagPanels()
	local shell = ix.gui.havenInventoryShell
	local anchorX, anchorY, mainW = SHELL.GetMainInventoryShellRect()

	if (!anchorX or !mainW or mainW < 32) then
		return false
	end

	local gap = SHELL.BAG_PANEL_GAP
	local bags = SHELL.CollectMenuBagPanels()
	local cursorX = anchorX + mainW + gap
	local cursorY = anchorY
	local rowH = 0
	local maxX = shell:GetWide()
	local startX = cursorX

	if (startX >= maxX) then
		startX = math.max(0, math.min(anchorX, maxX - 1))
		cursorX = startX
	end
	local savedPosTable = SHELL.GetSavedBagPositionTable()

	for _, bag in ipairs(bags) do
		if (bag._havenBagUserPositioned) then
			local x, y = bag:GetPos()

			if (ix.haven.bagUI and ix.haven.bagUI.IsValidBagPosition(x, y, shell, bag:GetWide(), bag:GetTall())) then
				SHELL.EnsureBagPanelOnShell(bag, shell)
				x, y = SHELL.ClampBagPositionToShell(x, y, bag:GetWide(), bag:GetTall(), shell)
				bag:SetPos(x, y)
				continue
			end

			if (savedPosTable) then
				local saved = savedPosTable[tostring(bag.invID)]

				if (saved and ix.haven.bagUI.IsValidBagPosition(saved.x, saved.y, shell, bag:GetWide(), bag:GetTall())) then
					SHELL.EnsureBagPanelOnShell(bag, shell)
					x, y = SHELL.ClampBagPositionToShell(saved.x, saved.y, bag:GetWide(), bag:GetTall(), shell)
					bag:SetPos(x, y)
					bag._havenBagPendingLayout = nil
					continue
				end
			end

			bag._havenBagUserPositioned = false
		end

		if (!bag._havenBagUserPositioned and savedPosTable) then
			local pos = savedPosTable[tostring(bag.invID)]

			if (pos and ix.haven.bagUI.IsValidBagPosition(pos.x, pos.y, shell, bag:GetWide(), bag:GetTall())) then
				SHELL.EnsureBagPanelOnShell(bag, shell)
				local x, y = SHELL.ClampBagPositionToShell(pos.x, pos.y, bag:GetWide(), bag:GetTall(), shell)
				bag:SetPos(x, y)
				bag._havenBagUserPositioned = true
				bag._havenBagPendingLayout = nil

				continue
			end
		end

		SHELL.EnsureBagPanelOnShell(bag, shell)

		local w, h = bag:GetWide(), bag:GetTall()

		if (w <= 0 or h <= 0) then
			bag._havenBagPendingLayout = true
			continue
		end

		if (cursorX + w > maxX and cursorX > startX) then
			cursorX = startX
			cursorY = cursorY + rowH + gap
			rowH = 0
		end

		bag:SetPos(cursorX, cursorY)
		bag._havenBagPendingLayout = nil
		cursorX = cursorX + w + gap
		rowH = math.max(rowH, h)
	end

	for _, bag in ipairs(bags) do
		SHELL.ClampBagPanelPosition(bag)
	end

	return true
end

function SHELL.LayoutCanvasBags()
	return SHELL.LayoutMenuBagPanels()
end

function SHELL.ReparentBagPanel(panel, shell)
	return SHELL.EnsureBagPanelOnShell(panel, shell)
end

function SHELL.FinalizeMenuBagPanels(bDeferStateSync)
	if (!SHELL.IsMenuInventoryActive()) then
		timer.Remove("ix.haven.FinalizeMenuBagPanels")
		return
	end

	if (!SHELL.IsShellLayoutReady()) then
		if (!SHELL._inventorySetupActive) then
			SHELL.RequestFinalizeMenuBagPanels(0.05)
		end

		return
	end

	local shell = ix.gui.havenInventoryShell
	local canvas = ix.gui.menuInventoryContainer
	local mainInv = ix.gui.inv1
	local character = LocalPlayer():GetCharacter()

	if (!IsValid(shell) or !IsValid(canvas) or !IsValid(mainInv)) then
		if (!SHELL._inventorySetupActive and SHELL.IsMenuInventoryActive()) then
			SHELL.RequestFinalizeMenuBagPanels(0.05)
		end

		return
	end

	SHELL.EnsureShellLayout(shell)
	SHELL.ReparentOrphanCanvasBags()
	SHELL.DeduplicateMenuBagPanels()

	SHELL.ApplySavedBagPositions(character, SHELL._restoreSyncPending == true)

	if (!SHELL.LayoutMenuBagPanels()) then
		if (!SHELL._inventorySetupActive) then
			SHELL.RequestFinalizeMenuBagPanels(0.05)
		end

		return
	end

	SHELL.FixZeroBagPositions()

	if (SHELL.HasPendingBagLayout() and !SHELL._inventorySetupActive) then
		SHELL.RequestFinalizeMenuBagPanels(0.05)

		return
	end

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		SHELL.ApplyBagPanelDrag(bag)
		SHELL.ClampBagPanelPosition(bag)

		if (!bag._havenBagPendingLayout) then
			SHELL.SetBagPanelReady(bag, true)
		else
			SHELL.SetBagPanelReady(bag, false)
		end
	end

	if (bDeferStateSync) then
		return
	end

	if (!SHELL.AreMenuBagPanelsReadyForSync()) then
		if (!SHELL._inventorySetupActive) then
			SHELL.RequestFinalizeMenuBagPanels(0.05)
		end

		return
	end

	if (SHELL._snapshotAfterLayout and ix.haven.bagUI and ix.haven.bagUI.SnapshotOpenMenuBags) then
		ix.haven.bagUI.SnapshotOpenMenuBags()
		SHELL._snapshotAfterLayout = nil
	elseif (SHELL._restoreSyncPending or SHELL._syncAfterLayout) then
		if (SHELL._restoreSyncPending and SHELL.NeedsBagRestoreRetry(character)) then
			SHELL.ApplySavedBagPositions(character, true)

			if (SHELL.NeedsBagRestoreRetry(character)) then
				SHELL.RequestFinalizeMenuBagPanels(0.05)

				return
			end
		end

		if (ix.haven.bagUI and ix.haven.bagUI.SyncMenuBagState) then
			ix.haven.bagUI.SyncMenuBagState()
		end

		SHELL._restoreSyncPending = nil
		SHELL._syncAfterLayout = nil
	end
end

function SHELL.ApplyBagPanelDrag(panel)
	if (panel._havenBagDrag) then
		return
	end

	if (!SHELL.IsBagInventoryPanel(panel)
		and !SHELL.IsStorageBagInventoryPanel(panel)
		and !SHELL.IsCharSearchFloatingPanel(panel)) then
		return
	end

	panel._havenBagDrag = true
	panel:SetDraggable(false)

	local oldOnMousePressed = panel.OnMousePressed
	local oldOnMouseReleased = panel.OnMouseReleased
	local oldThink = panel.Think

	panel.OnMousePressed = function(self, code)
		if (code == MOUSE_LEFT and SHELL.ShouldStartBagDrag(self, vgui.GetHoveredPanel())) then
			local x, y = self:GetPos()

			self._havenBagDragState = {
				mouseX = gui.MouseX(),
				mouseY = gui.MouseY(),
				panelX = x,
				panelY = y,
			}

			self:MouseCapture(true)
			self:MoveToFront()
			return
		end

		if (oldOnMousePressed) then
			oldOnMousePressed(self, code)
		end
	end

	panel.OnMouseReleased = function(self, code)
		if (self._havenBagDragState) then
			self._havenBagDragState = nil
			self._havenBagUserPositioned = true
			self:MouseCapture(false)
			SHELL.ClampBagPanelPosition(self)

			if (!self.bCharSearchFloating and ix.haven.bagUI and self.invID) then
				local x, y = self:GetPos()
				ix.haven.bagUI.SetBagPosition(self.invID, x, y)
			end

			return
		end

		if (oldOnMouseReleased) then
			oldOnMouseReleased(self, code)
		end
	end

	panel.Think = function(self)
		if (self._havenBagDragState) then
			local drag = self._havenBagDragState
			local newX = drag.panelX + gui.MouseX() - drag.mouseX
			local newY = drag.panelY + gui.MouseY() - drag.mouseY

			self:SetPos(newX, newY)
			SHELL.ClampBagPanelPosition(self)
		end

		if (oldThink) then
			oldThink(self)
		end
	end
end

function SHELL.SetupStorageBagPanel(panel)
	if (!SHELL.IsStorageBagInventoryPanel(panel)) then
		return
	end

	SHELL.ApplyBagPanelDrag(panel)
	SHELL.ClampBagPanelPosition(panel)
end

function SHELL.SetupBagPanel(panel)
	if (!SHELL.IsBagInventoryPanel(panel)) then
		return
	end

	if (!SHELL.BagPanelNeedsLayoutSetup(panel)) then
		SHELL.SetBagPanelReady(panel, true)

		return
	end

	panel._havenBagPendingLayout = true
	SHELL.SetBagPanelReady(panel, false)
	SHELL.RequestFinalizeMenuBagPanels(0)
end
