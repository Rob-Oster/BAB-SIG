--[[
	Item organization / rename helpers.

	Opt-in per item (set on each item file, do not put on shared bases):
		ITEM.canrename = true            -- Set Title / Clear Title (pen / eraser)
		ITEM.organizationenabled = true  -- Set Label / Set Color (pen) + clears (eraser)

	Instance data:
		title  (string)  -- display name override (same key writing already uses)
		orgLabel (string) -- label id from ix.functionality.LABELS (e.g. "tag_red")
		orgColor (string) -- color id key from ix.functionality.COLORS
]]

ix.functionality = ix.functionality or {}

-- Helix defines chatMax as default 256 with slider max 1024 (gamemode/config/sh_config.lua).
-- Re-register so this schema defaults to 1024 and allows up to 102400.
ix.config.Add("chatMax", 1024, "The maximum amount of characters that can be sent in chat.", nil, {
	data = {min = 32, max = 102400},
	category = "chat"
})

-- Ensure the F1 slider bound updates even if Add already existed (some Helix builds keep the first data table).
do
	local stored = ix.config.stored and ix.config.stored.chatMax

	if (istable(stored)) then
		stored.default = 1024
		stored.data = stored.data or {}
		stored.data.min = 32
		stored.data.max = 102400
	end
end

ix.functionality.TITLE_MIN = 3
ix.functionality.TITLE_MAX = 32
ix.functionality.ERASER_ID = "eraser"
ix.functionality.PEN_IDS = {
	pen = true,
	pencil = true,
}

-- 32 organization labels (standard GMod icon16 / Silk icons).
ix.functionality.LABELS = {
	{ id = "tag_red", name = "Red Tag", icon = "icon16/tag_red.png" },
	{ id = "tag_blue", name = "Blue Tag", icon = "icon16/tag_blue.png" },
	{ id = "tag_green", name = "Green Tag", icon = "icon16/tag_green.png" },
	{ id = "tag_orange", name = "Orange Tag", icon = "icon16/tag_orange.png" },
	{ id = "tag_yellow", name = "Yellow Tag", icon = "icon16/tag_yellow.png" },
	{ id = "tag_purple", name = "Purple Tag", icon = "icon16/tag_purple.png" },
	{ id = "tag_pink", name = "Pink Tag", icon = "icon16/tag_pink.png" },
	{ id = "flag_red", name = "Red Flag", icon = "icon16/flag_red.png" },
	{ id = "flag_blue", name = "Blue Flag", icon = "icon16/flag_blue.png" },
	{ id = "flag_green", name = "Green Flag", icon = "icon16/flag_green.png" },
	{ id = "star", name = "Star", icon = "icon16/star.png" },
	{ id = "heart", name = "Heart", icon = "icon16/heart.png" },
	{ id = "exclamation", name = "Important", icon = "icon16/exclamation.png" },
	{ id = "error", name = "Alert", icon = "icon16/error.png" },
	{ id = "accept", name = "Approved", icon = "icon16/accept.png" },
	{ id = "cancel", name = "Rejected", icon = "icon16/cancel.png" },
	{ id = "lock", name = "Locked", icon = "icon16/lock.png" },
	{ id = "key", name = "Key", icon = "icon16/key.png" },
	{ id = "folder", name = "Folder", icon = "icon16/folder.png" },
	{ id = "page", name = "Document", icon = "icon16/page_white.png" },
	{ id = "book", name = "Book", icon = "icon16/book.png" },
	{ id = "email", name = "Mail", icon = "icon16/email.png" },
	{ id = "box", name = "Box", icon = "icon16/box.png" },
	{ id = "briefcase", name = "Briefcase", icon = "icon16/briefcase.png" },
	{ id = "wrench", name = "Tools", icon = "icon16/wrench.png" },
	{ id = "cog", name = "Technical", icon = "icon16/cog.png" },
	{ id = "user", name = "Personal", icon = "icon16/user.png" },
	{ id = "group", name = "Group", icon = "icon16/group.png" },
	{ id = "shield", name = "Security", icon = "icon16/shield.png" },
	{ id = "bell", name = "Notice", icon = "icon16/bell.png" },
	{ id = "time", name = "Timed", icon = "icon16/time.png" },
	{ id = "transmit", name = "Radio", icon = "icon16/transmit.png" },
}

-- 16 organization colors (bottom-right inventory cube).
ix.functionality.COLORS = {
	{ id = "white", name = "White", color = Color(240, 240, 240) },
	{ id = "gray", name = "Gray", color = Color(140, 140, 140) },
	{ id = "black", name = "Black", color = Color(30, 30, 30) },
	{ id = "red", name = "Red", color = Color(220, 50, 50) },
	{ id = "orange", name = "Orange", color = Color(230, 130, 40) },
	{ id = "yellow", name = "Yellow", color = Color(230, 210, 50) },
	{ id = "lime", name = "Lime", color = Color(140, 220, 50) },
	{ id = "green", name = "Green", color = Color(50, 180, 70) },
	{ id = "teal", name = "Teal", color = Color(40, 170, 160) },
	{ id = "cyan", name = "Cyan", color = Color(60, 200, 230) },
	{ id = "blue", name = "Blue", color = Color(50, 110, 220) },
	{ id = "indigo", name = "Indigo", color = Color(80, 70, 180) },
	{ id = "purple", name = "Purple", color = Color(150, 70, 200) },
	{ id = "magenta", name = "Magenta", color = Color(210, 60, 170) },
	{ id = "pink", name = "Pink", color = Color(240, 120, 170) },
	{ id = "brown", name = "Brown", color = Color(140, 90, 50) },
}

local LABELS_BY_ID = {}
local COLORS_BY_ID = {}

for _, entry in ipairs(ix.functionality.LABELS) do
	LABELS_BY_ID[entry.id] = entry
end

for _, entry in ipairs(ix.functionality.COLORS) do
	COLORS_BY_ID[entry.id] = entry
end

function ix.functionality.GetLabel(id)
	return LABELS_BY_ID[id]
end

function ix.functionality.GetColor(id)
	return COLORS_BY_ID[id]
end

--- Pen / eraser presence: main inventory grid only (not nested bags or equipment).
function ix.functionality.CharacterHasUniqueID(character, uniqueIDs)
	if (!character or !uniqueIDs) then
		return false
	end

	if (isstring(uniqueIDs)) then
		uniqueIDs = {[uniqueIDs] = true}
	end

	local inventory = character:GetInventory()

	if (!inventory) then
		return false
	end

	for uniqueID, _ in pairs(uniqueIDs) do
		local items = inventory:GetItemsByUniqueID(uniqueID, true)

		if (istable(items) and #items > 0) then
			return true
		end
	end

	return false
end

function ix.functionality.InventoryHasUniqueID(client, uniqueID)
	if (!IsValid(client) or !uniqueID) then
		return false
	end

	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	return ix.functionality.CharacterHasUniqueID(character, uniqueID)
end

function ix.functionality.PlayerHasPen(client)
	if (!IsValid(client)) then
		return false
	end

	-- Same rule as writing Set Title / Edit: pen must be in main inventory.
	local writing = ix.plugin and ix.plugin.Get and ix.plugin.Get("writing")

	if (writing and writing.PlayerHasWritingTool) then
		return writing:PlayerHasWritingTool(client)
	end

	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	return ix.functionality.CharacterHasUniqueID(character, ix.functionality.PEN_IDS)
end

function ix.functionality.PlayerHasEraser(client)
	return ix.functionality.InventoryHasUniqueID(client, ix.functionality.ERASER_ID)
end

function ix.functionality.CanAccessItem(client, item)
	if (!IsValid(client) or !item) then
		return false
	end

	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	local writing = ix.plugin and ix.plugin.Get and ix.plugin.Get("writing")
	-- Only real writing items use the writing plugin path (world entity reach, etc.).
	-- Do NOT route organizationenabled bags/containers through it — that check only
	-- looks at the main inventory with strict instance equality, so equipment-panel
	-- bags and many containers fail OnCanRun and lose Set Title / Label / Color.
	local isWritingItem = (item.base == "base_writing") or (item.canChangeTitle == true)

	if (isWritingItem and writing and writing.PlayerCanAccessWritingItem) then
		if (writing.ResolveWritingItem) then
			item = writing:ResolveWritingItem(item) or item
		end

		return writing:PlayerCanAccessWritingItem(client, item)
	end

	-- Non-writing rename/org items: inventory ownership only, not world props.
	if (IsValid(item.entity)) then
		return false
	end

	if (item.GetOwner and item:GetOwner() == client) then
		return true
	end

	if (item.invID and ix.item and ix.item.inventories) then
		local inv = ix.item.inventories[item.invID]

		if (inv and inv.GetOwner and inv:GetOwner() == client) then
			return true
		end
	end

	local inventory = character:GetInventory()

	if (inventory and inventory:GetItemByID(item:GetID(), false) != nil) then
		return true
	end

	-- Equipment panel + nested bag inventories (same visitor as writing pens).
	if (writing and writing.VisitCharacterItems) then
		local itemID = item:GetID()
		local found = false

		writing:VisitCharacterItems(character, function(invItem)
			if (invItem and invItem.GetID and invItem:GetID() == itemID) then
				found = true
			end
		end)

		if (found) then
			return true
		end
	else
		local charPanel = character.GetCharPanel and character:GetCharPanel()

		if (charPanel and charPanel.GetItems) then
			local itemID = item:GetID()

			for _, panelItem in pairs(charPanel:GetItems()) do
				if (panelItem and panelItem.GetID and panelItem:GetID() == itemID) then
					return true
				end
			end
		end
	end

	return false
end

local function hasTitle(item)
	local title = item:GetData("title", nil)

	return isstring(title) and string.Trim(title) != ""
end

local function hasLabel(item)
	local label = item:GetData("orgLabel", nil)

	return isstring(label) and label != "" and LABELS_BY_ID[label] != nil
end

local function hasColor(item)
	local colorID = item:GetData("orgColor", nil)

	return isstring(colorID) and colorID != "" and COLORS_BY_ID[colorID] != nil
end

function ix.functionality.PaintLabel(itemPanel, item, width, height)
	if (!item or !hasLabel(item)) then
		return
	end

	local entry = LABELS_BY_ID[item:GetData("orgLabel")]

	if (!entry) then
		return
	end

	local mat = Material(entry.icon)

	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(mat)
	surface.DrawTexturedRect(width - 18, 2, 16, 16)
end

function ix.functionality.PaintColor(itemPanel, item, width, height)
	if (!item or !hasColor(item)) then
		return
	end

	local entry = COLORS_BY_ID[item:GetData("orgColor")]

	if (!entry or !entry.color) then
		return
	end

	local c = entry.color

	-- Same bottom-right slot as radio/flashlight status cubes (draws after them via icon patch).
	surface.SetDrawColor(c.r, c.g, c.b, 220)
	surface.DrawRect(width - 14, height - 14, 8, 8)
end

function ix.functionality.PaintOver(itemPanel, item, width, height)
	ix.functionality.PaintColor(itemPanel, item, width, height)
	ix.functionality.PaintLabel(itemPanel, item, width, height)
end

--- Resolve the live instance for icon painting (icons can hold stale table refs).
function ix.functionality.ResolvePaintItem(item)
	if (!item) then
		return nil
	end

	if (item.id and ix.item.instances and ix.item.instances[item.id]) then
		return ix.item.instances[item.id]
	end

	return item
end

function ix.functionality.ShouldPaintOrganization(item)
	item = ix.functionality.ResolvePaintItem(item)

	if (!item or !item.uniqueID) then
		return false
	end

	local def = ix.item.list and ix.item.list[item.uniqueID]

	return istable(def) and def.organizationenabled == true
end

function ix.functionality.PaintOrganizationMarkers(itemPanel, item, width, height)
	item = ix.functionality.ResolvePaintItem(item)

	if (!ix.functionality.ShouldPaintOrganization(item)) then
		return
	end

	ix.functionality.PaintColor(itemPanel, item, width, height)
	ix.functionality.PaintLabel(itemPanel, item, width, height)
end

--- Apply organization / rename item functions to a definition that opted in via flags.
function ix.functionality.Apply(ITEM)
	if (!istable(ITEM)) then
		return
	end

	if (!ITEM.canrename and !ITEM.organizationenabled) then
		return
	end

	ITEM.functions = ITEM.functions or {}

	-- Rename (skip if this item already has writing SetTitle — leave that alone).
	if (ITEM.canrename and !ITEM.canChangeTitle) then
		if (!ITEM._ixOrgOldGetName) then
			ITEM._ixOrgOldGetName = ITEM.GetName
		end

		local oldGetName = ITEM._ixOrgOldGetName

		function ITEM:GetName()
			local title = self:GetData("title", nil)

			if (isstring(title) and string.Trim(title) != "") then
				return title
			end

			if (isfunction(oldGetName)) then
				return oldGetName(self)
			end

			return (CLIENT and L(self.name) or self.name)
		end

		ITEM.functions.SetTitle = {
			name = "Set Title",
			tip = "Rename this item with a pen or pencil.",
			icon = "icon16/pencil.png",
			OnCanRun = function(item)
				local client = item.player or (CLIENT and LocalPlayer() or nil)

				if (!IsValid(client) or !ix.functionality.CanAccessItem(client, item)) then
					return false
				end

				if (hasTitle(item)) then
					return false
				end

				return ix.functionality.PlayerHasPen(client)
			end,
			OnRun = function(item)
				local client = item.player

				if (!IsValid(client)) then
					return false
				end

				if (!ix.functionality.PlayerHasPen(client)) then
					client:Notify("You need a pen or pencil in your inventory to set a title.")
					return false
				end

				netstream.Start(client, "ixFunctionalityEditTitle", item:GetID())

				return false
			end,
		}

		ITEM.functions.ClearTitle = {
			name = "Clear Title",
			tip = "Erase this item's title (requires an eraser).",
			icon = "icon16/cross.png",
			OnCanRun = function(item)
				local client = item.player or (CLIENT and LocalPlayer() or nil)

				if (!IsValid(client) or !ix.functionality.CanAccessItem(client, item)) then
					return false
				end

				if (!hasTitle(item)) then
					return false
				end

				return ix.functionality.PlayerHasEraser(client)
			end,
			OnRun = function(item)
				local client = item.player

				if (!IsValid(client) or !ix.functionality.PlayerHasEraser(client)) then
					if (IsValid(client)) then
						client:Notify("You need an eraser in your inventory to clear the title.")
					end

					return false
				end

				item:SetData("title", nil)
				client:Notify("Title cleared.")

				return false
			end,
		}
	end

	if (ITEM.organizationenabled) then
		ix.functionality.AttachOrganizationFunctions(ITEM)
	end

	ITEM._ixFunctionalityApplied = true
end

--- Attach Label/Color menu actions. Safe to call on base_writing (OnCanRun gates on organizationenabled).
function ix.functionality.AttachOrganizationFunctions(ITEM)
	if (!istable(ITEM)) then
		return
	end

	ITEM.functions = ITEM.functions or {}

	ITEM.functions.SetLabel = {
		name = "Set Label",
		tip = "Choose an organization icon for this item (requires a pen or pencil).",
		icon = "icon16/tag_blue.png",
		isMulti = true,
		multiOptions = function(item, client)
			local options = {}

			for _, entry in ipairs(ix.functionality.LABELS) do
				local labelID = entry.id

				options[#options + 1] = {
					name = entry.name,
					data = { labelID },
					-- Netstream path (same reliability as Set Title); skip Helix InventoryAction data.
					OnClick = function(clickedItem)
						if (CLIENT) then
							netstream.Start("ixFunctionalitySetLabel", clickedItem:GetID(), labelID)
						end

						return false
					end,
				}
			end

			return options
		end,
		OnCanRun = function(item)
			if (!item.organizationenabled) then
				return false
			end

			local client = item.player or (CLIENT and LocalPlayer() or nil)

			if (!IsValid(client) or !ix.functionality.CanAccessItem(client, item)) then
				return false
			end

			if (hasLabel(item)) then
				return false
			end

			return ix.functionality.PlayerHasPen(client)
		end,
		OnRun = function(item, data)
			-- Prefer netstream OnClick; keep InventoryAction as fallback.
			local client = item.player
			local labelID = istable(data) and (data[1] or data.id) or data

			if (!IsValid(client)) then
				return false
			end

			if (!item.organizationenabled or !ix.functionality.PlayerHasPen(client)) then
				client:Notify("You need a pen or pencil in your inventory to set a label.")
				return false
			end

			if (!isstring(labelID) or !LABELS_BY_ID[labelID]) then
				return false
			end

			item:SetData("orgLabel", labelID)
			client:Notify("Label set to " .. LABELS_BY_ID[labelID].name .. ".")

			return false
		end,
	}

	ITEM.functions.ClearLabel = {
		name = "Clear Label",
		tip = "Remove this item's label (requires an eraser).",
		icon = "icon16/tag_blue.png",
		OnCanRun = function(item)
			if (!item.organizationenabled) then
				return false
			end

			local client = item.player or (CLIENT and LocalPlayer() or nil)

			if (!IsValid(client) or !ix.functionality.CanAccessItem(client, item)) then
				return false
			end

			if (!hasLabel(item)) then
				return false
			end

			return ix.functionality.PlayerHasEraser(client)
		end,
		OnRun = function(item)
			local client = item.player

			if (!IsValid(client) or !ix.functionality.PlayerHasEraser(client)) then
				if (IsValid(client)) then
					client:Notify("You need an eraser in your inventory to clear the label.")
				end

				return false
			end

			item:SetData("orgLabel", nil)
			client:Notify("Label cleared.")

			return false
		end,
	}

	ITEM.functions.SetColor = {
		name = "Set Color",
		tip = "Choose an organization color marker for this item (requires a pen or pencil).",
		icon = "icon16/color_swatch.png",
		isMulti = true,
		multiOptions = function(item, client)
			local options = {}

			for _, entry in ipairs(ix.functionality.COLORS) do
				local colorID = entry.id

				options[#options + 1] = {
					name = entry.name,
					data = { colorID },
					OnClick = function(clickedItem)
						if (CLIENT) then
							netstream.Start("ixFunctionalitySetColor", clickedItem:GetID(), colorID)
						end

						return false
					end,
				}
			end

			return options
		end,
		OnCanRun = function(item)
			if (!item.organizationenabled) then
				return false
			end

			local client = item.player or (CLIENT and LocalPlayer() or nil)

			if (!IsValid(client) or !ix.functionality.CanAccessItem(client, item)) then
				return false
			end

			if (hasColor(item)) then
				return false
			end

			return ix.functionality.PlayerHasPen(client)
		end,
		OnRun = function(item, data)
			local client = item.player
			local colorID = istable(data) and (data[1] or data.id) or data

			if (!IsValid(client)) then
				return false
			end

			if (!item.organizationenabled or !ix.functionality.PlayerHasPen(client)) then
				client:Notify("You need a pen or pencil in your inventory to set a color.")
				return false
			end

			if (!isstring(colorID) or !COLORS_BY_ID[colorID]) then
				return false
			end

			item:SetData("orgColor", colorID)
			client:Notify("Color set to " .. COLORS_BY_ID[colorID].name .. ".")

			return false
		end,
	}

	ITEM.functions.ClearColor = {
		name = "Clear Color",
		tip = "Remove this item's color marker (requires an eraser).",
		icon = "icon16/color_swatch.png",
		OnCanRun = function(item)
			if (!item.organizationenabled) then
				return false
			end

			local client = item.player or (CLIENT and LocalPlayer() or nil)

			if (!IsValid(client) or !ix.functionality.CanAccessItem(client, item)) then
				return false
			end

			if (!hasColor(item)) then
				return false
			end

			return ix.functionality.PlayerHasEraser(client)
		end,
		OnRun = function(item)
			local client = item.player

			if (!IsValid(client) or !ix.functionality.PlayerHasEraser(client)) then
				if (IsValid(client)) then
					client:Notify("You need an eraser in your inventory to clear the color.")
				end

				return false
			end

			item:SetData("orgColor", nil)
			client:Notify("Color cleared.")

			return false
		end,
	}
end

function ix.functionality.ApplyAll()
	for _, itemTable in pairs(ix.item.list or {}) do
		if (itemTable.canrename or itemTable.organizationenabled) then
			ix.functionality.Apply(itemTable)
		end
	end

	-- Writing items inherit from base_writing; ensure base (and thus fresh reloads) always have org actions.
	local writingBase = ix.item and ix.item.base and ix.item.base.base_writing

	if (writingBase) then
		ix.functionality.AttachOrganizationFunctions(writingBase)
	end
end

local function ScheduleApplyAll()
	-- Debounce: schema + plugins + include used to schedule many full-list walks
	-- into the same character-menu window.
	if (ix.functionality._applyAllPending) then
		return
	end

	ix.functionality._applyAllPending = true

	timer.Simple(0, function()
		ix.functionality._applyAllPending = nil
		ix.functionality.ApplyAll()
	end)

	timer.Simple(1, ix.functionality.ApplyAll)
end

hook.Add("InitializedSchema", "ixFunctionalityApplyItemsSchema", ScheduleApplyAll)
hook.Add("InitializedPlugins", "ixFunctionalityApplyItems", ScheduleApplyAll)

-- Autorefresh: InitializedPlugins will not fire again.
ScheduleApplyAll()

local function trySetOrganization(client, itemID, key, value, lookup, successPrefix)
	local item = ix.item.instances[itemID]

	if (!IsValid(client) or !item) then
		return
	end

	local def = ix.item.list[item.uniqueID]

	if (!def or !def.organizationenabled) then
		return
	end

	if (!ix.functionality.CanAccessItem(client, item)) then
		client:Notify("You cannot reach that item.")
		return
	end

	if (!ix.functionality.PlayerHasPen(client)) then
		client:Notify("You need a pen or pencil in your inventory to set that.")
		return
	end

	if (key == "orgLabel" and hasLabel(item)) then
		client:Notify("Clear the existing label with an eraser first.")
		return
	end

	if (key == "orgColor" and hasColor(item)) then
		client:Notify("Clear the existing color with an eraser first.")
		return
	end

	if (!isstring(value) or !lookup[value]) then
		return
	end

	item:SetData(key, value)
	client:Notify(successPrefix .. lookup[value].name .. ".")
end

-- Schema libs load before sh_schema includes netstream — defer hooks until netstream exists.
local function RegisterFunctionalityNetstream()
	if (!netstream or !netstream.Hook) then
		return false
	end

	if (SERVER) then
		netstream.Hook("ixFunctionalitySetTitle", function(client, itemID, text)
			local character = client:GetCharacter()
			local item = ix.item.instances[itemID]

			if (!character or !item) then
				return
			end

			local def = ix.item.list[item.uniqueID]

			if (!def or !def.canrename or def.canChangeTitle) then
				return
			end

			if (!ix.functionality.CanAccessItem(client, item)) then
				client:Notify("You cannot reach that item.")
				return
			end

			if (!ix.functionality.PlayerHasPen(client)) then
				client:Notify("You need a pen or pencil in your inventory to set a title.")
				return
			end

			if (hasTitle(item)) then
				client:Notify("Clear the existing title with an eraser first.")
				return
			end

			text = string.Trim(tostring(text or ""))

			if (string.len(text) < ix.functionality.TITLE_MIN) then
				client:Notify("The title is too short.")
				return
			end

			if (string.len(text) > ix.functionality.TITLE_MAX) then
				text = text:sub(1, ix.functionality.TITLE_MAX)
			end

			item:SetData("title", text)
			client:Notify("Title set.")
		end)

		netstream.Hook("ixFunctionalitySetLabel", function(client, itemID, labelID)
			trySetOrganization(client, itemID, "orgLabel", labelID, LABELS_BY_ID, "Label set to ")
		end)

		netstream.Hook("ixFunctionalitySetColor", function(client, itemID, colorID)
			trySetOrganization(client, itemID, "orgColor", colorID, COLORS_BY_ID, "Color set to ")
		end)
	end

	if (CLIENT) then
		netstream.Hook("ixFunctionalityEditTitle", function(itemID)
			local panel = vgui.Create("ixItemRename")
			panel:SetItemID(itemID)
		end)
	end

	return true
end

-- Always try now; also keep hooks for cold boot before netstream exists.
RegisterFunctionalityNetstream()
hook.Add("InitializedSchema", "ixFunctionalityNetstream", RegisterFunctionalityNetstream)
hook.Add("InitializedPlugins", "ixFunctionalityNetstream", RegisterFunctionalityNetstream)
timer.Simple(0, RegisterFunctionalityNetstream)

if (CLIENT) then
	local function patchItemIconPaintOver(className)
		local meta = vgui.GetControlTable(className)

		if (!meta or meta._ixOrgPaintOverPatched) then
			return
		end

		local oldPaintOver = meta.PaintOver

		function meta:PaintOver(width, height)
			if (isfunction(oldPaintOver)) then
				oldPaintOver(self, width, height)
			end

			local itemTable = self.itemTable or (self.GetItemTable and self:GetItemTable())

			ix.functionality.PaintOrganizationMarkers(self, itemTable, width, height)
		end

		meta._ixOrgPaintOverPatched = true
	end

	local function patchOrganizationIconPaint()
		patchItemIconPaintOver("ixItemIcon")
		patchItemIconPaintOver("ixCharPanelItemIcon")
	end

	hook.Add("InitializedPlugins", "ixFunctionalityPatchItemIcons", function()
		patchOrganizationIconPaint()
	end)

	-- Autorefresh / late panel registration.
	timer.Simple(0, patchOrganizationIconPaint)
	timer.Simple(1, patchOrganizationIconPaint)

	-- Before Helix builds the right-click menu, re-apply rename + org actions on the
	-- live definition / instance (covers lua-refresh + shadowed instance.functions).
	hook.Add("CreateItemInteractionMenu", "ixFunctionalityEnsureOrgMenu", function(panel, menu, item)
		if (!item or !ix.functionality.Apply) then
			return
		end

		if (item.canrename != true and item.organizationenabled != true and item.canChangeTitle != true) then
			return
		end

		local def = ix.item.list and ix.item.list[item.uniqueID]

		if (def) then
			ix.functionality.Apply(def)
		end

		-- If this instance has its own functions table, it shadows the definition.
		if (rawget(item, "functions")) then
			ix.functionality.Apply(item)
		end
	end)
end
