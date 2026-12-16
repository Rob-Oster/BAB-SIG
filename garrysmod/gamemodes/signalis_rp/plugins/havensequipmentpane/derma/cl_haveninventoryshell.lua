local PLUGIN = PLUGIN
local SHELL = ix.haven and ix.haven.invShell or {}

local PANEL = {}

function PANEL:Init()
	self:SetPaintBackground(false)
	self.Paint = function() end

	self.slideLeftOpen = false
	self.slideRightOpen = false
	self.slideBottomOpen = false
	self.animLeftW = 0
	self.animRightW = 0
	self.animBottomH = 0
	self.targetLeftW = 0
	self.targetRightW = 0
	self.targetBottomH = 0
	self._slideTargetsDirty = true

	self.underlayLeftExt = self:Add("DPanel")
	self.underlayLeftExt:SetPaintBackground(false)
	self.underlayLeftExt:SetZPos(8)

	self.rowHost = self:Add("DPanel")
	self.rowHost:SetPaintBackground(false)
	self.rowHost:SetZPos(10)
	self.rowHost.Paint = function() end

	self.underlayRight = self.rowHost:Add("DPanel")
	self.underlayRight:SetPaintBackground(false)
	self.underlayRight:SetZPos(15)

	self.underlayRightExt = self.rowHost:Add("DPanel")
	self.underlayRightExt:SetPaintBackground(false)
	self.underlayRightExt:SetZPos(25)

	self.underlayLeft = self.rowHost:Add("DPanel")
	self.underlayLeft:SetPaintBackground(false)
	self.underlayLeft:SetZPos(15)

	self.equipmentHost = self.rowHost:Add("DPanel")
	self.equipmentHost:SetPaintBackground(false)
	self.equipmentHost:SetZPos(20)
	self.equipmentHost.Paint = function() end

	self.equipmentContent = self.equipmentHost:Add("DPanel")
	self.equipmentContent:Dock(FILL)
	self.equipmentContent:SetPaintBackground(false)
	self.equipmentContent:SetZPos(0)
	self.equipmentContent.Paint = function() end

	self.inventoryHost = self.rowHost:Add("DPanel")
	self.inventoryHost:SetPaintBackground(false)
	self.inventoryHost:SetZPos(30)
	self.inventoryHost.Paint = function() end

	self.underlayBottom = self.rowHost:Add("DPanel")
	self.underlayBottom:SetPaintBackground(false)
	self.underlayBottom:SetZPos(12)

	ix.gui.havenInventoryShell = self
end

function PANEL:DestroyCornerButtons()
	for _, buttonName in ipairs({"btnTopLeft", "btnTopRight", "btnBottomRight"}) do
		if (IsValid(self[buttonName])) then
			self[buttonName]:Remove()
		end

		self[buttonName] = nil
	end

	self.cornerButtonHost = nil
end

function PANEL:EnsureCornerButtons(charPanel)
	if (!IsValid(charPanel)) then
		self:DestroyCornerButtons()
		return
	end

	if (IsValid(self.cornerButtonHost) and self.cornerButtonHost != charPanel) then
		self:DestroyCornerButtons()
	end

	self.cornerButtonHost = charPanel

	if (!IsValid(self.btnTopLeft)) then
		local shell = self

		self.btnTopLeft = charPanel:Add("DButton")
		self.btnTopRight = charPanel:Add("DButton")
		self.btnBottomRight = charPanel:Add("DButton")

		for _, button in ipairs({self.btnTopLeft, self.btnTopRight, self.btnBottomRight}) do
			button:SetText("")
			button:SetPaintBackground(false)
			button:SetMouseInputEnabled(true)
			button:SetZPos(10000)
		end

		self.btnTopLeft.DoClick = function()
			shell:ToggleSlide("left")
		end

		self.btnTopRight.DoClick = function()
			shell:ToggleSlide("right")
		end

		self.btnBottomRight.DoClick = function()
			shell:ToggleSlide("bottom")
		end
	end

	self:LayoutCornerButtons()
end

function PANEL:PaintUnderlay(panel, path, opts)
	local w, h = panel:GetWide(), panel:GetTall()

	if (w <= 0 or h <= 0 or !path) then
		return
	end

	opts = opts or {}
	local align = opts.align or "fill"
	local fullW = opts.fullWidth or w
	local fullH = opts.fullHeight or h
	local u0 = opts.u0 or 0
	local v0 = opts.v0 or 0
	local u1 = opts.u1 or 1
	local v1 = opts.v1 or 1

	if (align == "right") then
		SHELL.PaintMaterial(path, w - fullW, 0, fullW, h, false, u0, v0, u1, v1)
	elseif (align == "left") then
		SHELL.PaintMaterial(path, 0, 0, fullW, h, false, u0, v0, u1, v1)
	elseif (align == "bottom") then
		SHELL.PaintMaterial(path, 0, h - fullH, w, fullH, false, u0, v0, u1, v1)
	else
		SHELL.PaintMaterial(path, 0, 0, w, h, false, u0, v0, u1, v1)
	end
end

function PANEL:PaintRadioUnderlay(panel, w, h, sliceStartW, sliceEndW)
	local metrics = SHELL.GetRadioSlideMetrics()

	if (!metrics or w <= 0 or h <= 0) then
		return
	end

	local character = LocalPlayer():GetCharacter()
	local totalU = metrics.u1 - metrics.u0
	local u0 = metrics.u0 + totalU * (sliceStartW / metrics.fullW)
	local u1 = metrics.u0 + totalU * (sliceEndW / metrics.fullW)

	SHELL.PaintMaterial(SHELL.GetRadioSlideMaterial(character), 0, 0, w, h, false, u0, metrics.v0, u1, metrics.v1)
end

function PANEL:PaintAmmoUnderlay(panel, w, h, sliceStartH, sliceEndH)
	local metrics = SHELL.GetAmmoSlideMetrics()

	if (!metrics or w <= 0 or h <= 0) then
		return
	end

	local totalV = metrics.v1 - metrics.v0
	local v0 = metrics.v0 + totalV * (sliceStartH / metrics.fullH)
	local v1 = metrics.v0 + totalV * (sliceEndH / metrics.fullH)

	SHELL.PaintMaterial(SHELL.MAT.ammo, 0, 0, w, h, false, metrics.u0, v0, metrics.u1, v1)
end

function PANEL:PaintMiscUnderlay(panel, w, h, sliceStartW, sliceEndW)
	local metrics = SHELL.GetMiscSlideMetrics()

	if (!metrics or w <= 0 or h <= 0) then
		return
	end

	local totalU = metrics.u1 - metrics.u0
	local u0 = metrics.u0 + totalU * (sliceStartW / metrics.fullW)
	local u1 = metrics.u0 + totalU * (sliceEndW / metrics.fullW)

	SHELL.PaintMaterial(SHELL.MAT.misc, 0, 0, w, h, false, u0, metrics.v0, u1, metrics.v1)
end

function PANEL:MarkSlideTargetsDirty()
	self._slideTargetsDirty = true
end

function PANEL:RefreshSlideTargets()
	if (!self._slideTargetsDirty) then
		return
	end

	local _, equipH = PLUGIN:GetEquipmentPaneSize()
	local miscMetrics = SHELL.GetMiscSlideMetrics()
	local radioMetrics = SHELL.GetRadioSlideMetrics()
	local ammoMetrics = SHELL.GetAmmoSlideMetrics()

	self.targetLeftW = radioMetrics and radioMetrics.fullW or 0
	self.targetRightW = miscMetrics and miscMetrics.fullW or 0
	self.targetBottomH = ammoMetrics and ammoMetrics.fullH or 0
	self._slideTargetsDirty = false
end

function PANEL:ToggleSlide(side)
	if (side == "left") then
		self.slideLeftOpen = !self.slideLeftOpen
	elseif (side == "right") then
		self.slideRightOpen = !self.slideRightOpen
	elseif (side == "bottom") then
		self.slideBottomOpen = !self.slideBottomOpen
	end

	self:MarkSlideTargetsDirty()
	self:RefreshSlideTargets()
	self:LayoutCornerButtons()
	self:AnimateSlide(side)
end

function PANEL:AnimateSlide(side)
	local index = side == "left" and 9001 or side == "right" and 9002 or 9003
	local target = {}

	if (side == "left") then
		target.animLeftW = self.slideLeftOpen and self.targetLeftW or 0
	elseif (side == "right") then
		target.animRightW = self.slideRightOpen and self.targetRightW or 0
	else
		target.animBottomH = self.slideBottomOpen and self.targetBottomH or 0
	end

	self:CreateAnimation(SHELL.ANIM_TIME, {
		index = index,
		target = target,
		easing = side == "bottom" and "inOutQuint" or "outQuint",

		Think = function(_, panel)
			panel:InvalidateLayout(true)
		end,

		OnComplete = function(_, panel)
			panel:InvalidateLayout(true)

			if (ix.haven.invShell and ix.haven.invShell.RequestFinalizeMenuBagPanels and ix.haven.invShell.IsMenuInventoryActive()) then
				ix.haven.invShell.RequestFinalizeMenuBagPanels(0)
			end
		end
	})
end

function PANEL:ShouldCheckBagCollisions()
	return self.slideLeftOpen or self.slideRightOpen or self.slideBottomOpen
		or self.animLeftW > 0 or self.animRightW > 0 or self.animBottomH > 0
end

function PANEL:ResolveBagCollisions()
	if (!self:ShouldCheckBagCollisions() or !IsValid(self.canvas)) then
		return
	end

	local maxX = self.inventoryHost:GetWide()
	local maxY = self.inventoryHost:GetTall()

	SHELL.CloseCollidingBagPanels(self.canvas, maxX, maxY)
end

function PANEL:ApplyCornerButton(button, key, getMaterial)
	if (!IsValid(button)) then
		return
	end

	local path = getMaterial()
	local layout = SHELL.GetEquipmentCornerLayout(key, path)

	if (!layout) then
		return
	end

	button:SetSize(layout.w, layout.h)
	button:SetPos(layout.x, layout.y)

	button.Paint = function(_, w, h)
		SHELL.PaintMaterial(getMaterial(), 0, 0, w, h)
	end
end

function PANEL:LayoutCornerButtons()
	if (!IsValid(self.cornerButtonHost) or !IsValid(self.btnTopLeft) or !IsValid(self.btnTopRight) or !IsValid(self.btnBottomRight)) then
		return
	end

	local shell = self

	self:ApplyCornerButton(self.btnTopLeft, "topLeft", function()
		return SHELL.GetCornerButtonMaterial("left", shell.slideLeftOpen)
	end)

	self:ApplyCornerButton(self.btnTopRight, "topRight", function()
		return SHELL.GetCornerButtonMaterial("right", shell.slideRightOpen)
	end)

	self:ApplyCornerButton(self.btnBottomRight, "bottomRight", function()
		return SHELL.GetCornerButtonMaterial("bottom", shell.slideBottomOpen)
	end)
end

function PANEL:OnRemove()
	self:DestroyCornerButtons()

	if (ix.gui.havenInventoryShell == self) then
		ix.gui.havenInventoryShell = nil
	end
end

function PANEL:PerformLayout(width, height)
	width = width or self:GetWide()
	height = height or self:GetTall()

	self:RefreshSlideTargets()

	local equipW, equipH = PLUGIN:GetEquipmentPaneSize()
	local equipX = SHELL.BASELINE_OFFSET_X + (SHELL.EQUIPMENT_PANEL_OFFSET_X or 0)
	local gap = SHELL.CONTENT_GAP
	local miscMetrics = SHELL.GetMiscSlideMetrics()
	local miscOriginX = miscMetrics and miscMetrics.originX or 0
	local miscOffsetX = SHELL.MISC_PANEL_OFFSET_X or 0
	local miscPanelH = miscMetrics and miscMetrics.panelH or equipH
	local miscPushW = miscMetrics and SHELL.GetMiscSlidePushWidth(self.animRightW, equipW, miscOriginX) or 0
	local underlapW = math.max(0, equipW - miscOriginX)
	local underlayRightW = math.min(self.animRightW, underlapW)
	local radioMetrics = SHELL.GetRadioSlideMetrics()
	local ammoMetrics = SHELL.GetAmmoSlideMetrics()
	local radioConnectX = radioMetrics and radioMetrics.connectX or 0
	local radioPanelH = radioMetrics and radioMetrics.panelH or equipH
	local radioFullW = radioMetrics and radioMetrics.fullW or 0
	local radioVisibleLeftW = radioMetrics and SHELL.GetRadioSlideVisibleWidth(self.animLeftW, radioConnectX) or 0
	local radioPushW = radioVisibleLeftW
	local radioOffsetX = SHELL.RADIO_PANEL_OFFSET_X or 0
	local mateX = radioConnectX + radioOffsetX
	local panelLeft = mateX - self.animLeftW
	local underlayPos = math.max(0, panelLeft)
	local underlayLeftW = math.min(mateX, panelLeft + self.animLeftW) - underlayPos
	local visibleLeftW = math.max(0, -panelLeft)
	local radioSliceStart = radioFullW - self.animLeftW
	local underlaySliceStart = radioSliceStart + (underlayPos - panelLeft)
	local ammoTopY = ammoMetrics and ammoMetrics.originY or equipH
	local invPanel = ix.gui.inv1
	local invH = IsValid(invPanel) and invPanel:GetTall() or equipH
	local rowW = math.max(0, width - equipX - radioPushW)
	local rowH = math.max(equipH, invH, ammoTopY + self.animBottomH)
	local inventoryX = equipW + miscPushW + gap + (SHELL.INVENTORY_PANEL_OFFSET_X or 0)
	local inventoryW = math.max(0, rowW - equipW - gap - miscPushW - (SHELL.INVENTORY_PANEL_OFFSET_X or 0))

	local ammoPanelW = ammoMetrics and ammoMetrics.panelW or inventoryW
	local ammoOriginX = ammoMetrics and ammoMetrics.originX or 0
	local equipVisualLift = math.max(tonumber(SHELL.EQUIPMENT_PANEL_VISUAL_LIFT) or 0, 0)
	local rowTop = (SHELL.BASELINE_OFFSET_Y or 0) - equipVisualLift
	local equipOffsetY = SHELL.EQUIPMENT_PANEL_OFFSET_Y or 0
	local inventoryOffsetY = equipVisualLift

	rowH = math.max(rowH, invH + inventoryOffsetY)

	self.rowHost:SetPos(equipX + radioPushW, rowTop)
	self.rowHost:SetSize(rowW, rowH)

	self.underlayLeftExt:SetPos(equipX + radioPushW - visibleLeftW, rowTop)
	self.underlayLeftExt:SetSize(visibleLeftW, radioPanelH)
	self.underlayLeftExt:SetVisible(visibleLeftW > 0)

	self.underlayLeft:SetPos(underlayPos, 0)
	self.underlayLeft:SetSize(underlayLeftW, radioPanelH)
	self.underlayLeft:SetVisible(underlayLeftW > 0)

	self.underlayRight:SetPos(miscOriginX + miscOffsetX, 0)
	self.underlayRight:SetSize(underlayRightW, miscPanelH)
	self.underlayRight:SetVisible(underlayRightW > 0)

	self.underlayRightExt:SetPos(equipW + miscOffsetX, 0)
	self.underlayRightExt:SetSize(miscPushW, miscPanelH)
	self.underlayRightExt:SetVisible(miscPushW > 0)

	self.equipmentHost:SetPos(0, equipOffsetY)
	self.equipmentHost:SetSize(equipW, equipH)

	self.inventoryHost:SetPos(inventoryX, inventoryOffsetY)
	self.inventoryHost:SetSize(inventoryW, math.max(0, rowH - inventoryOffsetY))

	self.underlayBottom:SetPos(ammoOriginX, ammoTopY)
	self.underlayBottom:SetSize(ammoPanelW, self.animBottomH)
	self.underlayBottom:SetVisible(self.animBottomH > 0)

	self.underlayLeftExt.Paint = function(panel, w, h)
		self:PaintRadioUnderlay(panel, w, h, radioSliceStart, radioSliceStart + visibleLeftW)
	end

	self.underlayLeft.Paint = function(panel, w, h)
		self:PaintRadioUnderlay(panel, w, h, underlaySliceStart, underlaySliceStart + underlayLeftW)
	end

	self.underlayRight.Paint = function(panel, w, h)
		self:PaintMiscUnderlay(panel, w, h, 0, underlayRightW)
	end

	self.underlayRightExt.Paint = function(panel, w, h)
		self:PaintMiscUnderlay(panel, w, h, underlapW, underlapW + miscPushW)
	end

	self.underlayBottom.Paint = function(panel, w, h)
		self:PaintAmmoUnderlay(panel, w, h, 0, self.animBottomH)
	end

	self:LayoutCornerButtons()

	if (ix.haven.invShell and ix.haven.invShell.IsMenuInventoryActive() and ix.haven.invShell.IsShellLayoutReady()) then
		if (ix.haven.invShell.HasPendingBagLayout and ix.haven.invShell.HasPendingBagLayout()) then
			ix.haven.invShell.RequestFinalizeMenuBagPanels(0.03)
		else
			for _, bag in ipairs(ix.haven.invShell.CollectMenuBagPanels()) do
				if (!bag._havenBagPendingLayout) then
					ix.haven.invShell.ClampBagPanelPosition(bag)
				end
			end
		end
	end
end

function PANEL:SetupInventoryCanvas(canvas)
	self.canvas = canvas
	canvas:SetParent(self.inventoryHost)
	canvas:Dock(FILL)
	self:MarkSlideTargetsDirty()
end

vgui.Register("ixHavenInventoryShell", PANEL, "DPanel")
