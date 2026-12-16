ix.haven = ix.haven or {}
ix.haven.bagUI = ix.haven.bagUI or {}

local BAGUI = ix.haven.bagUI
local SHELL = ix.haven.invShell

function BAGUI.QueueSave(state)
	state = BAGUI.NormalizeState(state)
	state.saved = true
	BAGUI._pendingState = state

	timer.Create("ixHavenBagUISave", 0.2, 1, function()
		if (!BAGUI._pendingState) then
			return
		end

		net.Start("ixHavenBagUISet")
			net.WriteTable(BAGUI._pendingState)
		net.SendToServer()

		BAGUI._pendingState = nil
	end)
end

function BAGUI.SaveState(state)
	BAGUI.QueueSave(state)
end

function BAGUI.FlushSave(state)
	state = BAGUI.NormalizeState(state)
	state.saved = true
	BAGUI._pendingState = nil

	timer.Remove("ixHavenBagUISave")

	local character = LocalPlayer():GetCharacter()

	if (!character) then
		return
	end

	character.vars.data = character.vars.data or {}
	character:GetData()[BAGUI.DATA_KEY] = state

	net.Start("ixHavenBagUISet")
		net.WriteTable(state)
	net.SendToServer()
end

function BAGUI.GetLocalState()
	local character = LocalPlayer():GetCharacter()

	return BAGUI.GetState(character)
end

function BAGUI.WriteLocalState(state)
	state = BAGUI.NormalizeState(state)
	state.saved = true

	local character = LocalPlayer():GetCharacter()

	if (character) then
		character.vars.data = character.vars.data or {}
		character:GetData()[BAGUI.DATA_KEY] = state
	end

	BAGUI.SaveState(state)
end

function BAGUI.SetBagOpen(invID, isOpen)
	invID = tonumber(invID)

	if (!invID) then
		return
	end

	local state = BAGUI.GetLocalState()
	local open = state.open
	local seen = {}

	for _, existingID in ipairs(open) do
		seen[existingID] = true
	end

	if (isOpen) then
		if (!seen[invID]) then
			open[#open + 1] = invID
		end
	else
		local filtered = {}

		for _, existingID in ipairs(open) do
			if (existingID != invID) then
				filtered[#filtered + 1] = existingID
			end
		end

		open = filtered
	end

	state.open = open
	BAGUI.WriteLocalState(state)
end

function BAGUI.IsValidBagPosition(x, y, shell, w, h)
	if (!isnumber(x) or !isnumber(y) or (x <= 1 and y <= 1)) then
		return false
	end

	shell = shell or ix.gui.havenInventoryShell

	if (!IsValid(shell)) then
		return true
	end

	w = math.max(tonumber(w) or 64, 1)
	h = math.max(tonumber(h) or 64, 1)

	local shellW, shellH = shell:GetWide(), shell:GetTall()

	if (x + w < -8 or y + h < -8 or x > shellW + 8 or y > shellH + 8) then
		return false
	end

	return true
end

function BAGUI.MergeBagPosition(posTable, invID, x, y)
	local key = tostring(invID)

	if (BAGUI.IsValidBagPosition(x, y)) then
		posTable[key] = {
			x = math.Round(x),
			y = math.Round(y),
		}

		return true
	end

	return posTable[key] != nil
end

function BAGUI.SetBagPosition(invID, x, y)
	invID = tonumber(invID)

	if (!invID or !BAGUI.IsValidBagPosition(x, y)) then
		return
	end

	local shell = ix.gui.havenInventoryShell
	local panel = ix.gui["inv" .. invID]

	if (SHELL and SHELL.ClampBagPositionToShell) then
		local w = IsValid(panel) and panel:GetWide() or nil
		local h = IsValid(panel) and panel:GetTall() or nil

		x, y = SHELL.ClampBagPositionToShell(x, y, w, h, shell)
	end

	if (!BAGUI.IsValidBagPosition(x, y, shell, IsValid(panel) and panel:GetWide() or nil, IsValid(panel) and panel:GetTall() or nil)) then
		return
	end

	local state = BAGUI.GetLocalState()

	state.pos[tostring(invID)] = {
		x = math.Round(x),
		y = math.Round(y),
	}

	BAGUI.WriteLocalState(state)
end

function BAGUI.HookBagCloseButton(panel)
	if (!IsValid(panel) or !IsValid(panel.btnClose)) then
		return
	end

	local invID = tonumber(panel._havenBagInvID or panel.invID)

	if (!invID) then
		return
	end

	if (panel._havenBagCloseHooked) then
		return
	end

	panel._havenBagCloseHooked = true

	local oldDoClick = panel.btnClose.DoClick

	panel.btnClose.DoClick = function(button)
		panel._havenBagUserClosed = true
		BAGUI.SetBagOpen(invID, false)

		if (oldDoClick) then
			oldDoClick()
		else
			panel:Remove()
		end
	end
end

function BAGUI.AttachPanelHooks(panel, invID)
	invID = tonumber(invID)

	if (!IsValid(panel) or !invID) then
		return
	end

	panel._havenBagInvID = invID

	timer.Simple(0, function()
		if (!IsValid(panel)) then
			return
		end

		BAGUI.HookBagCloseButton(panel)
	end)

	BAGUI.InstallBagBorderHighlightHook(panel)

	local oldOnRemove = panel.OnRemove

	panel.OnRemove = function(self, ...)
		if (self._havenBagUserClosed) then
			BAGUI.SetBagOpen(invID, false)
		elseif (!BAGUI._menuClosing and IsValid(ix.gui.havenInventoryShell) and IsValid(self:GetParent())) then
			local shell = ix.gui.havenInventoryShell
			local x, y

			if (SHELL and SHELL.GetBagPanelShellPosition) then
				x, y = SHELL.GetBagPanelShellPosition(self, shell)
			else
				x, y = self:GetPos()
			end

			if (BAGUI.IsValidBagPosition(x, y)) then
				BAGUI.SetBagPosition(invID, x, y)
			end
		end

		ix.gui["inv" .. invID] = nil

		if (oldOnRemove) then
			return oldOnRemove(self, ...)
		end
	end
end

function BAGUI.CancelPendingInventoryLayout()
	if (SHELL and SHELL.CancelPendingInventoryLayout) then
		SHELL.CancelPendingInventoryLayout(SHELL.IsMenuInventoryActive())
	end
end

function BAGUI.PreserveMenuBagStateOnMenuClose()
	if (!SHELL or !SHELL.CollectMenuBagPanels) then
		return
	end

	local shell = ix.gui.havenInventoryShell
	local state = BAGUI.GetLocalState()
	local open = {}
	local pos = istable(state.pos) and table.Copy(state.pos) or {}
	local seen = {}

	for _, invID in ipairs(state.open or {}) do
		invID = tonumber(invID)

		if (invID and !seen[invID]) then
			seen[invID] = true
			open[#open + 1] = invID
		end
	end

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		local invID = tonumber(bag.invID)

		if (!invID) then
			continue
		end

		if (!seen[invID]) then
			seen[invID] = true
			open[#open + 1] = invID
		end

		if (bag._havenBagUserPositioned and IsValid(shell) and SHELL.CanSnapshotBagPanel(bag, shell)) then
			local x, y = SHELL.GetBagPanelShellPosition(bag, shell)

			BAGUI.MergeBagPosition(pos, invID, x, y)
		end
	end

	if (#open == 0) then
		return
	end

	state.open = open
	state.pos = pos
	state.saved = true

	local character = LocalPlayer():GetCharacter()

	if (character) then
		character.vars.data = character.vars.data or {}
		character:GetData()[BAGUI.DATA_KEY] = BAGUI.NormalizeState(state)
	end

	BAGUI.FlushSave(state)
end

function BAGUI.RegisterMenuCloseHook()
	if (BAGUI._menuCloseHooked) then
		return
	end

	local menuMeta = vgui.GetControlTable("ixMenu")

	if (!menuMeta or menuMeta._havenBagPreserve) then
		return
	end

	local oldRemove = menuMeta.Remove

	menuMeta.Remove = function(panel, ...)
		BAGUI._menuClosing = true
		BAGUI.PreserveMenuBagStateOnMenuClose()
		BAGUI.CancelPendingInventoryLayout()

		local result

		if (oldRemove) then
			result = oldRemove(panel, ...)
		end

		BAGUI._menuClosing = false

		return result
	end

	menuMeta._havenBagPreserve = true
	BAGUI._menuCloseHooked = true
end

--- True for bags, containers, envelopes, etc. that store a nested inventory id.
function BAGUI.HasNestedInventory(item)
	if (!item or !item.GetData) then
		return false
	end

	local invID = item:GetData("id", nil)

	return invID != nil and invID != ""
end

--- Opens a nested inventory inside an active character-search window (not the local inventory shell).
--- Keep char-search bag/container popups above the search frame.
function BAGUI.RaiseCharSearchFloatingPanels()
	if (!IsValid(ix.gui.charSearchFrame) or !istable(ix.gui)) then
		return
	end

	for key, panel in pairs(ix.gui) do
		if (isstring(key) and string.sub(key, 1, 3) == "inv" and IsValid(panel) and panel.bCharSearchFloating) then
			panel:MoveToFront()
		end
	end
end

local function isPanelUnderCharSearchFrame(panel)
	local frame = ix.gui.charSearchFrame

	if (!IsValid(frame) or !IsValid(panel)) then
		return false
	end

	while (IsValid(panel)) do
		if (panel == frame) then
			return true
		end

		if (panel.bCharSearchFloating) then
			return false
		end

		panel = panel:GetParent()
	end

	return false
end

hook.Add("VGUIMousePressed", "ixCharSearchKeepBagsOnTop", function(panel)
	if (!IsValid(ix.gui.charSearchFrame)) then
		return
	end

	-- Clicking the search window (not a floating bag) brings the frame forward;
	-- re-raise bags on the next tick so they stay visible on top.
	if (isPanelUnderCharSearchFrame(panel)) then
		timer.Simple(0, function()
			if (ix.haven.bagUI and ix.haven.bagUI.RaiseCharSearchFloatingPanels) then
				ix.haven.bagUI.RaiseCharSearchFloatingPanels()
			end
		end)
	end
end)

-- Must not touch bagUI open-state persistence or inv1.childPanels.
-- Works for base_bags, base_containers, envelopes (isBag false), etc.
function BAGUI.OpenCharSearchBag(item)
	if (!BAGUI.HasNestedInventory(item)) then
		return false
	end

	local frame = ix.gui.charSearchFrame

	if (!IsValid(frame)) then
		LocalPlayer():Notify("No active search window to open that bag in.")
		return false
	end

	local invID = tonumber(item:GetData("id", ""))

	if (!invID) then
		LocalPlayer():Notify("That bag has no inventory id.")
		return false
	end

	local function placePanel(panel)
		if (!IsValid(panel) or !IsValid(frame)) then
			return
		end

		local fx, fy = frame:LocalToScreen(0, 0)
		local x = fx + math.max(20, math.floor((frame:GetWide() - panel:GetWide()) * 0.5))
		local y = fy + math.max(40, math.floor((frame:GetTall() - panel:GetTall()) * 0.3))

		panel:SetPos(x, y)
		panel:MakePopup()
		BAGUI.RaiseCharSearchFloatingPanels()
		panel:MoveToFront()
	end

	local function createSearchBagPanel(inventory)
		if (!inventory or !inventory.slots or !IsValid(frame)) then
			return false
		end

		-- Unparented + screen positioning. Parenting to the frame and using screen
		-- coords put the panel far off-screen (nothing appeared on View).
		local panel = vgui.Create("ixInventory")
		panel.bCharSearchPanel = true
		panel.bCharSearchFloating = true
		panel:SetInventory(inventory)
		panel:ShowCloseButton(true)
		panel:SetTitle(item.GetName and item:GetName() or L(item.name))
		panel:SetPaintedManually(false)
		panel:SetVisible(true)

		ix.gui["inv" .. invID] = panel
		placePanel(panel)

		panel.OnRemove = function(self)
			if (ix.gui["inv" .. invID] == self) then
				ix.gui["inv" .. invID] = nil
			end
		end

		-- Frame-validity Think first so ApplyBagPanelDrag can wrap it for dragging.
		panel.Think = function(self)
			if (!IsValid(frame)) then
				self:Remove()
			end
		end

		if (ix.haven.invShell and ix.haven.invShell.ApplyBagPanelDrag) then
			ix.haven.invShell.ApplyBagPanelDrag(panel)
		end

		if (ix.haven.invShell and ix.haven.invShell.ApplyInventoryCloseButtonLayout) then
			ix.haven.invShell.ApplyInventoryCloseButtonLayout(panel)
		end

		return true
	end

	local existing = ix.gui["inv" .. invID]

	if (IsValid(existing)) then
		if (existing.bCharSearchPanel) then
			existing.bCharSearchFloating = true
			placePanel(existing)

			if (ix.haven.invShell and ix.haven.invShell.ApplyBagPanelDrag) then
				ix.haven.invShell.ApplyBagPanelDrag(existing)
			end

			return false
		end

		-- Stale/invisible leftover from a bad open — recycle it for search.
		existing:Remove()
		ix.gui["inv" .. invID] = nil
	end

	local inventory = ix.item.inventories[invID]

	if (inventory and inventory.slots) then
		createSearchBagPanel(inventory)
		return false
	end

	-- Bag inventory often is not on the searcher yet; ask the server and retry.
	LocalPlayer():Notify("Requesting bag contents…")

	net.Start("ixCharSearchSyncBag")
		net.WriteUInt(invID, 32)
		net.WriteUInt(tonumber(item.id) or 0, 32)
	net.SendToServer()

	local attempts = 0

	timer.Create("ixCharSearchOpenBag_" .. invID, 0.15, 20, function()
		attempts = attempts + 1

		if (!IsValid(frame)) then
			timer.Remove("ixCharSearchOpenBag_" .. invID)
			return
		end

		if (IsValid(ix.gui["inv" .. invID])) then
			timer.Remove("ixCharSearchOpenBag_" .. invID)
			return
		end

		local inv = ix.item.inventories[invID]

		if (inv and inv.slots) then
			timer.Remove("ixCharSearchOpenBag_" .. invID)
			createSearchBagPanel(inv)
			return
		end

		if (attempts >= 20) then
			LocalPlayer():Notify("That bag never finished syncing. Close search and try again.")
		end
	end)

	return false
end

function BAGUI.OpenMenuBag(item, bRestoring)
	if (!BAGUI.HasNestedInventory(item)) then
		return false
	end

	-- During an active search, open nested inventories on the search frame — never the local shell.
	if (!bRestoring and IsValid(ix.gui.charSearchFrame) and BAGUI.OpenCharSearchBag) then
		return BAGUI.OpenCharSearchBag(item)
	end

	local invID = tonumber(item:GetData("id", ""))

	if (!invID) then
		return false
	end

	local inventory = ix.item.inventories[invID]

	if (!inventory or !inventory.slots) then
		ErrorNoHalt("[Helix] Attempt to view an uninitialized inventory '" .. invID .. "'\n")
		return false
	end

	-- Envelopes and other isBag=false containers are not managed by the inventory shell
	-- (the shell only lays out / reveals panels for isBag items), so a shell-parented panel
	-- would stay hidden. Open them as a standalone draggable popup instead.
	if (!item.isBag) then
		if (bRestoring) then
			return false
		end

		local looseExisting = ix.gui["inv" .. invID]

		if (IsValid(looseExisting)) then
			if (looseExisting.bHavenLoosePanel) then
				looseExisting:MakePopup()
				looseExisting:MoveToFront()

				return false
			end

			looseExisting:Remove()
		end

		local loose = vgui.Create("ixInventory")

		loose.bHavenLoosePanel = true
		loose:SetInventory(inventory)
		loose:ShowCloseButton(true)
		loose:SetTitle(item.GetName and item:GetName() or L(item.name))
		loose:SetVisible(true)
		loose:SetPaintedManually(false)
		loose:Center()
		loose:MakePopup()

		ix.gui["inv" .. invID] = loose

		loose.OnRemove = function(self)
			if (ix.gui["inv" .. invID] == self) then
				ix.gui["inv" .. invID] = nil
			end
		end

		-- Close with the inventory menu, or if the item gets sealed.
		loose.Think = function(self)
			if (!IsValid(ix.gui.havenInventoryShell) and !IsValid(ix.gui.menuInventoryContainer)
				and !IsValid(ix.gui.openedStorage) and !IsValid(ix.gui.charSearchFrame)) then
				self:Remove()

				return
			end

			if (item.GetData and item:GetData("sealed", false)) then
				self:Remove()
			end
		end

		if (SHELL and SHELL.ApplyInventoryCloseButtonLayout) then
			SHELL.ApplyInventoryCloseButtonLayout(loose)
		end

		loose:MoveToFront()

		-- The menu re-raises itself right after the click that opened us; come back on top.
		for _, delay in ipairs({0, 0.1}) do
			timer.Simple(delay, function()
				if (IsValid(loose)) then
					loose:MakePopup()
					loose:MoveToFront()
				end
			end)
		end

		return false
	end

	local existing = ix.gui["inv" .. invID]

	if (IsValid(existing)) then
		if (IsValid(ix.gui.havenInventoryShell)) then
			SHELL.EnsureBagPanelOnShell(existing, ix.gui.havenInventoryShell)
			BAGUI.AttachPanelHooks(existing, invID)

			if (bRestoring) then
				local saved = BAGUI.GetLocalState().pos[tostring(invID)]

				if (saved and BAGUI.IsValidBagPosition(saved.x, saved.y, ix.gui.havenInventoryShell, existing:GetWide(), existing:GetTall())) then
					local x, y = SHELL.ClampBagPositionToShell(saved.x, saved.y, existing:GetWide(), existing:GetTall(), ix.gui.havenInventoryShell)
					existing:SetPos(x, y)
					existing._havenBagUserPositioned = true
					existing._havenBagPendingLayout = nil
					SHELL.SetBagPanelReady(existing, true)
				else
					existing._havenBagPendingLayout = true
					existing._havenBagUserPositioned = false
				end
			else
				existing:MoveToFront()

				if (SHELL.BagPanelNeedsLayoutSetup(existing)) then
					existing._havenBagPendingLayout = true
					SHELL.SetBagPanelReady(existing, false)
					SHELL._syncAfterLayout = true
					SHELL.RequestFinalizeMenuBagPanels(0)
				else
					SHELL.SetBagPanelReady(existing, true)
				end
			end

			return false
		end

		if (!bRestoring) then
			existing:Remove()
		else
			BAGUI.AttachPanelHooks(existing, invID)

			return false
		end
	end

	local shell = ix.gui.havenInventoryShell
	local parent

	if (IsValid(shell)) then
		parent = shell
	elseif (IsValid(ix.gui.menuInventoryContainer)) then
		parent = ix.gui.menuInventoryContainer
	else
		parent = ix.gui.openedStorage
	end

	local panel = vgui.Create("ixInventory", IsValid(parent) and parent or nil)

	panel:SetInventory(inventory)
	panel:ShowCloseButton(true)
	panel:SetTitle(item.GetName and item:GetName() or L(item.name))
	panel:SetVisible(false)
	panel:SetPaintedManually(true)

	if (parent == shell) then
		if (bRestoring) then
			local saved = BAGUI.GetLocalState().pos[tostring(invID)]

			if (saved and BAGUI.IsValidBagPosition(saved.x, saved.y, shell, panel:GetWide(), panel:GetTall())) then
				local x, y = SHELL.ClampBagPositionToShell(saved.x, saved.y, panel:GetWide(), panel:GetTall(), shell)
				panel:SetPos(x, y)
				panel._havenBagUserPositioned = true
				panel._havenBagPendingLayout = nil
				SHELL.SetBagPanelReady(panel, true)
			else
				panel._havenBagPendingLayout = true
				panel._havenBagUserPositioned = false
			end
		else
			panel._havenBagPendingLayout = true
			panel._havenBagUserPositioned = false
		end

		panel:SetZPos(100)
	elseif (parent == ix.gui.menuInventoryContainer) then
		panel:MoveToFront()
	else
		panel:Center()

		if (parent == ix.gui.openedStorage) then
			panel:MakePopup()
		end

		panel:SetVisible(true)
		panel:SetPaintedManually(false)
	end

	ix.gui["inv" .. invID] = panel
	BAGUI.AttachPanelHooks(panel, invID)

	if (!bRestoring) then
		-- Only persist open-state for real bags (not envelopes / loose containers).
		if (item.isBag) then
			BAGUI.SetBagOpen(invID, true)
		end

		if (SHELL) then
			SHELL._syncAfterLayout = true
			SHELL.RequestFinalizeMenuBagPanels(0)
		end
	end

	return false
end

function BAGUI.OnBagPanelClosed(invID)
	BAGUI.SetBagOpen(invID, false)
end

function BAGUI.SyncMenuBagState()
	if (BAGUI._menuClosing or !SHELL or !SHELL.CollectMenuBagPanels or !IsValid(ix.gui.havenInventoryShell)) then
		return
	end

	if (SHELL._inventorySetupActive) then
		return
	end

	if (SHELL._restoreSyncPending and SHELL.NeedsBagRestoreRetry) then
		local character = LocalPlayer():GetCharacter()

		if (character and SHELL.NeedsBagRestoreRetry(character)) then
			return
		end
	end

	local shell = ix.gui.havenInventoryShell
	local state = BAGUI.GetLocalState()
	local open = {}
	local seen = {}
	local pos = istable(state.pos) and table.Copy(state.pos) or {}

	for _, invID in ipairs(state.open or {}) do
		invID = tonumber(invID)

		if (invID and !seen[invID]) then
			seen[invID] = true
			open[#open + 1] = invID
		end
	end

	for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
		local invID = tonumber(bag.invID)

		if (!invID) then
			continue
		end

		if (!seen[invID]) then
			seen[invID] = true
			open[#open + 1] = invID
		end

		if (bag._havenBagUserPositioned and SHELL.CanSnapshotBagPanel(bag, shell)) then
			local x, y = SHELL.GetBagPanelShellPosition(bag, shell)

			BAGUI.MergeBagPosition(pos, invID, x, y)
		end
	end

	if (#open == 0 and #(state.open or {}) > 0 and (SHELL._restoreSyncPending or SHELL.HasPendingBagLayout())) then
		return
	end

	state.open = open
	state.pos = pos
	state.saved = true

	local character = LocalPlayer():GetCharacter()

	if (character) then
		character.vars.data = character.vars.data or {}
		character:GetData()[BAGUI.DATA_KEY] = BAGUI.NormalizeState(state)
	end

	BAGUI.QueueSave(state)
end

function BAGUI.SnapshotOpenMenuBags()
	BAGUI.SyncMenuBagState()
end

function BAGUI.OpenDefaultMenuBags(character, bSkipFinalize)
	if (!character) then
		return
	end

	local function tryOpen(item)
		if (item and item.isBag) then
			BAGUI.OpenMenuBag(item, true)
		end
	end

	local inventory = character:GetInventory()

	if (inventory) then
		for _, item in pairs(inventory:GetItems()) do
			tryOpen(item)
		end
	end

	local charPanel = character.GetCharPanel and character:GetCharPanel()

	if (charPanel) then
		for _, item in pairs(charPanel:GetItems()) do
			tryOpen(item)
		end
	end

	if (SHELL) then
		SHELL._snapshotAfterLayout = true

		if (!bSkipFinalize) then
			SHELL.RequestFinalizeMenuBagPanels(0)
		end
	end
end

function BAGUI.EnsureMenuBagsRestored(character, bSkipFinalize)
	if (!character or !SHELL) then
		return
	end

	if (!BAGUI.HasSavedState(character)) then
		if (ix.option.Get("openBags", true)) then
			BAGUI.OpenDefaultMenuBags(character, bSkipFinalize)
		end

		return
	end

	local state = BAGUI.GetState(character)

	for _, invID in ipairs(state.open) do
		invID = tonumber(invID)

		if (!invID) then
			continue
		end

		local existing = ix.gui["inv" .. invID]

		if (IsValid(existing) and SHELL.IsBagInventoryPanel(existing)) then
			if (IsValid(ix.gui.havenInventoryShell)) then
				SHELL.EnsureBagPanelOnShell(existing, ix.gui.havenInventoryShell)
				BAGUI.AttachPanelHooks(existing, invID)
			end

			continue
		end

		local item = SHELL.GetBagItemForInventory(invID)

		if (item) then
			BAGUI.OpenMenuBag(item, true)
		end
	end

	SHELL._restoreSyncPending = true

	if (!bSkipFinalize) then
		SHELL.RequestFinalizeMenuBagPanels(0)
	end
end

function BAGUI.RestoreMenuBags(character, bSkipFinalize)
	BAGUI.EnsureMenuBagsRestored(character, bSkipFinalize)
end

function BAGUI.GetBagBorderColor()
	return ix.config.Get("color") or color_white
end

function BAGUI.InvertColor(color)
	color = color or color_white

	return Color(255 - color.r, 255 - color.g, 255 - color.b, color.a)
end

function BAGUI.PaintHighlightBorder(panel, width, height)
	if (!panel._havenBagBorderHighlight) then
		return
	end

	surface.SetDrawColor(BAGUI.InvertColor(BAGUI.GetBagBorderColor()))
	surface.DrawOutlinedRect(0, 0, width, height)
end

function BAGUI.InstallBagBorderHighlightHook(panel)
	if (!IsValid(panel) or panel._havenBagBorderHooked) then
		return
	end

	panel._havenBagBorderHooked = true

	local oldPaintOver = panel.PaintOver

	panel.PaintOver = function(self, width, height)
		if (oldPaintOver) then
			oldPaintOver(self, width, height)
		end

		BAGUI.PaintHighlightBorder(self, width, height)
	end
end

function BAGUI.GetHoveredBagInvID()
	local hovered = vgui.GetHoveredPanel()

	while (IsValid(hovered)) do
		local itemTable = hovered.GetItemTable and hovered:GetItemTable() or hovered.itemTable

		if (itemTable and itemTable.isBag) then
			return tonumber(itemTable:GetData("id"))
		end

		hovered = hovered:GetParent()
	end
end

function BAGUI.UpdateBagHighlights()
	if (!IsValid(ix.gui.havenInventoryShell) and !IsValid(ix.gui.menuInventoryContainer)) then
		return
	end

	local targetID = BAGUI.GetHoveredBagInvID()
	local seen = {}

	local function applyHighlight(panel)
		if (!IsValid(panel)) then
			return
		end

		local invID = tonumber(panel.invID or panel._havenBagInvID)

		if (!invID or seen[invID]) then
			return
		end

		seen[invID] = true
		BAGUI.InstallBagBorderHighlightHook(panel)
		panel._havenBagBorderHighlight = targetID == invID

		if (panel.SetHighlighted) then
			panel:SetHighlighted(false)
		end
	end

	if (SHELL and SHELL.CollectMenuBagPanels) then
		for _, bag in ipairs(SHELL.CollectMenuBagPanels()) do
			applyHighlight(bag)
		end
	end

	for _, invID in ipairs(BAGUI.GetLocalState().open or {}) do
		applyHighlight(ix.gui["inv" .. invID])
	end
end

function BAGUI.DisableBrokenBagPaintOver(itemTable)
	if (!itemTable or !itemTable.isBag or itemTable._havenBagHoverHandled) then
		return
	end

	itemTable._havenBagHoverHandled = true

	-- Base Helix uses the wrong self reference here and clears highlights every frame.
	itemTable.PaintOver = function() end
end

function BAGUI.InstallBagHoverHighlight()
	if (BAGUI._hoverInstalled) then
		return
	end

	BAGUI._hoverInstalled = true

	for _, itemTable in pairs(ix.item.list or {}) do
		BAGUI.DisableBrokenBagPaintOver(itemTable)
	end

	hook.Add("Think", "ixHavenBagUIHighlight", function()
		if (!IsValid(ix.gui.havenInventoryShell) and !IsValid(ix.gui.menuInventoryContainer)) then
			return
		end

		BAGUI.UpdateBagHighlights()
	end)
end

BAGUI.InstallBagHoverHighlight()
