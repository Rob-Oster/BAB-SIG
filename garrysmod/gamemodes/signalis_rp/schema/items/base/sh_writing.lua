
ITEM.name = "Writing Base"
ITEM.model = Model("models/props_c17/paper01.mdl")
ITEM.description = "Something that can be written on."
ITEM.width = 1
ITEM.height = 1
ITEM.business = true
ITEM.bAllowMultiCharacterInteraction = true
ITEM.category = "Documents"

ITEM.weight = 0.1

ITEM.maxPages = 3
ITEM.startFromPage0 = false

ITEM.canChangeTitle = false

local function GetWritingPlugin()
	return ix.plugin.Get("writing")
end

-- Helix instances do `setmetatable({id, data}, {__index = stockItem})`.
-- Methods on this base therefore win over ix.meta.item. Wrapping the meta is
-- useless here: zzhavenspyequipment recaptures meta GetData/SetData and jumps
-- straight to Helix, which only sees stripped item.data (empty pages) while
-- writtenCount still nets. Override on the item class instead.
local HelixGetData = ix.meta.item.GetData
local HelixSetData = ix.meta.item.SetData

function ITEM:GetData(key, default)
	if (key == "pages") then
		if (SERVER) then
			local shadow = self.ixWritingWorldShadow

			if (istable(shadow) and shadow.pages != nil) then
				if (istable(self.data)) then
					self.data.pages = nil
				end

				return shadow.pages
			end
		end
	end

	return HelixGetData(self, key, default)
end

function ITEM:SetData(key, value, receivers, noSave, noCheckEntity)
	if (key == "pages") then
		if (SERVER and ix.writing and ix.writing.SetShadowPages) then
			ix.writing.SetShadowPages(self, istable(value) and value or {})

			if (!noSave and ix.writing.SaveItemDataWithShadow) then
				ix.writing.SaveItemDataWithShadow(self)
			end
		elseif (SERVER) then
			self.ixWritingWorldShadow = self.ixWritingWorldShadow or {}
			self.ixWritingWorldShadow.pages = istable(value) and table.Copy(value) or {}

			if (istable(self.data)) then
				self.data.pages = nil
			end
		else
			self.data = self.data or {}
			self.data.pages = value
		end

		return
	end

	-- Light keys: Helix replicate/netvar, but never Helix's SQL of item.data
	-- (that JSON would omit the page shadow and wipe text on relog).
	HelixSetData(self, key, value, receivers, true, noCheckEntity)

	if (SERVER and !noSave and ix.writing and ix.writing.SaveItemDataWithShadow) then
		ix.writing.SaveItemDataWithShadow(self)
	end
end

function ITEM:GetName()
    if self:GetData("title", nil) then return self:GetData("title", nil) end

	return (CLIENT and L(self.name) or self.name)
end

function ITEM:SetTitle(item, text)
    item.name = text
    item:SetData("title", text)
end

ITEM.functions.SetTitle = {
	OnRun = function(item)
		local plugin = GetWritingPlugin()

		if (!plugin) then
			return false
		end

		item = plugin:ResolveWritingItem(item) or item

		if (!plugin:PlayerHasWritingTool(item.player)) then
			item.player:Notify("You need a pen or pencil in your inventory to write on that.")

			return false
		end

		if (!plugin:PlayerCanAccessWritingItem(item.player, item)) then
			item.player:Notify("You cannot reach that writing item.")

			return false
		end

		netstream.Start(item.player, "ixEditTitlePaper", item:GetID())

		return false
	end,
	OnCanRun = function(item)
		if (!item.canChangeTitle) then
			return false
		end

		local client = item.player or (CLIENT and LocalPlayer() or nil)

		if (!IsValid(client)) then
			return false
		end

		local plugin = GetWritingPlugin()

		if (!plugin) then
			return false
		end

		item = plugin:ResolveWritingItem(item) or item

		if (!plugin:PlayerHasWritingTool(client)) then
			return false
		end

		return plugin:PlayerCanAccessWritingItem(client, item)
	end
}

function ITEM:GetDescription()
	local plugin = GetWritingPlugin()

	if (plugin and plugin.BuildWritingItemDescription) then
		return plugin:BuildWritingItemDescription(self)
	end

	local writtenCount = ix.writing and ix.writing.GetWrittenCount(self) or 0
	local isEmpty = writtenCount <= 0
	local maxPages = math.max(1, tonumber(self.maxPages) or 1)
	local baseDesc = ((self:GetData("owner", 0) == 0) or isEmpty)
		and string.format(self.description, "it hasn't been written on")
		or string.format(self.description, "it has been written on")

	return baseDesc .. string.format("\nHas %d pages.", maxPages)
end

function ITEM:SetPages(pages, character)
	-- Atomic shadow write + one merged SQL save. Never use Helix SetData for pages
	-- (it would persist item.data without the shadow and wipe text on relog).
	pages = istable(pages) and pages or {}

	-- IMPORTANT: copy now. ixWritingEdit's pages table is owned by netstream and
	-- is cleared after the hook — a bare reference left shadow/DB saves empty
	-- while writtenCount (a number) still looked correct.
	pages = table.Copy(pages)

	local incomingHas = ix.writing and ix.writing.PagesTableHasContent(pages)
	local existingHas = ix.writing and ix.writing.PagesTableHasContent(
		(self.ixWritingWorldShadow and self.ixWritingWorldShadow.pages)
			or (self.GetData and self:GetData("pages", nil))
	)

	-- Blank editor / failed read must not erase real content.
	if (!incomingHas and existingHas and !self._ixWritingAllowEmptyPages) then
		return false
	end

	self._ixWritingAllowEmptyPages = nil

	local ownerID = character and character:GetID() or 0
	local writtenCount = ix.writing and ix.writing.CountWrittenPages(pages) or 0

	if (ix.writing and ix.writing.SetShadowPages) then
		ix.writing.SetShadowPages(self, pages)
	else
		self.ixWritingWorldShadow = self.ixWritingWorldShadow or {}
		self.ixWritingWorldShadow.pages = pages
	end

	self.data = self.data or {}
	self.data.pages = nil
	self.data.owner = ownerID
	self.data.writtenCount = writtenCount

	if (SERVER and ix.writing and ix.writing.SaveItemDataWithShadow) then
		ix.writing.StripWorldItemData(self)
		ix.writing.SaveItemDataWithShadow(self)

		local owner = self.GetOwner and self:GetOwner() or nil

		if (IsValid(owner)) then
			net.Start("ixInventoryData")
				net.WriteUInt(self:GetID(), 32)
				net.WriteString("owner")
				net.WriteType(ownerID)
			net.Send(owner)

			net.Start("ixInventoryData")
				net.WriteUInt(self:GetID(), 32)
				net.WriteString("writtenCount")
				net.WriteType(writtenCount)
			net.Send(owner)
		end

		if (ix.writing.SyncItemWorldEntity) then
			ix.writing.SyncItemWorldEntity(self)
		end
	end

	return true
end

function ITEM:OnInstanced(invID, x, y, item)
	if (!item.pages) then
		return
	end

	local plugin = GetWritingPlugin()
	local pages = item.pages

	if (plugin and plugin.NormalizeWritingPages) then
		pages = plugin:NormalizeWritingPages(pages, item.startFromPage0 == true)
	end

	-- Prefer SetPages so lore books land in the shadow + writtenCount index.
	if (item.SetPages) then
		item:SetPages(pages, nil)
	else
		item:SetData("pages", pages)
	end
end

-- Strip page bodies into the server shadow only. Do not SQL-save here:
-- Helix restores items inside a mysql SELECT callback.
function ITEM:OnRestored(item, invID)
	item = item or self

	if (!SERVER) then
		return
	end

	if (!istable(item.data)) then
		item.data = {}
	end

	if (ix.writing and ix.writing.FinalizeWritingItemLoad) then
		pcall(ix.writing.FinalizeWritingItemLoad, item, false)
	end
end

ITEM.functions.View = {
	OnRun = function(item)
		local plugin = GetWritingPlugin()
		item = plugin and plugin:ResolveWritingItem(item) or item

		-- Read only — never persist on open (that wiped content when the read missed).
		local pages = plugin and plugin:GetWritingPages(item, false) or item:GetData("pages", {})

		if (ix.writing and ix.writing.OpenPaperForClient) then
			ix.writing.OpenPaperForClient(item.player, item.maxPages, item.startFromPage0, item.backgroundPhoto, item:GetID(), pages, 0)
		else
			netstream.Start(item.player, "ixViewPaper", item.maxPages, item.startFromPage0, item.backgroundPhoto, item:GetID(), pages, 0)
		end

		return false
	end,
	OnCanRun = function(item)
		local plugin = GetWritingPlugin()
		item = plugin and plugin:ResolveWritingItem(item) or item

		if (plugin and plugin.WritingItemHasContent) then
			return plugin:WritingItemHasContent(item)
		end

		if (ix.writing and ix.writing.ItemHasContent) then
			return ix.writing.ItemHasContent(item)
		end

		return item:GetData("owner", 0) != 0
	end
}

ITEM.functions.Edit = {
	OnRun = function(item)
		local plugin = GetWritingPlugin()
		item = plugin and plugin:ResolveWritingItem(item) or item

		if (!plugin) then
			return false
		end

		if (!plugin:PlayerHasWritingTool(item.player)) then
			item.player:Notify("You need a pen or pencil in your inventory to write on that.")

			return false
		end

		if (!plugin:PlayerCanAccessWritingItem(item.player, item)) then
			item.player:Notify("You cannot reach that writing item.")

			return false
		end

		-- Read only — never persist on open.
		local pages = plugin:GetWritingPages(item, false)

		if (ix.writing and ix.writing.OpenPaperForClient) then
			ix.writing.OpenPaperForClient(item.player, item.maxPages, item.startFromPage0, item.backgroundPhoto, item:GetID(), pages, 1)
		else
			netstream.Start(item.player, "ixViewPaper", item.maxPages, item.startFromPage0, item.backgroundPhoto, item:GetID(), pages, 1)
		end

		return false
	end,
	OnCanRun = function(item)
		local client = item.player or (CLIENT and LocalPlayer() or nil)

		if (!IsValid(client)) then
			return false
		end

		local plugin = GetWritingPlugin()

		if (!plugin) then
			return false
		end

		item = plugin:ResolveWritingItem(item) or item

		if (!plugin:PlayerHasWritingTool(client)) then
			return false
		end

		return plugin:PlayerCanAccessWritingItem(client, item)
	end
}

ITEM.functions.take.OnCanRun = function(item)
	local owner = item:GetData("owner", 0)
	return IsValid(item.entity) and (owner == 0 or owner == item.player:GetCharacter():GetID())
end


-- Organization label/color (opt-in via ITEM.organizationenabled on concrete items).
-- Defined here like SetTitle so they always exist on writing items after register.
local function OrgClient(item)
	return item.player or (CLIENT and LocalPlayer() or nil)
end

local function OrgCan(item)
	if (item.organizationenabled != true) then
		return false
	end

	local client = OrgClient(item)

	if (!IsValid(client) or !ix.functionality) then
		return false
	end

	return ix.functionality.CanAccessItem(client, item)
end

ITEM.functions.SetLabel = {
	name = "Set Label",
	tip = "Choose an organization icon (requires a pen or pencil).",
	icon = "icon16/tag_blue.png",
	isMulti = true,
	multiOptions = function(item, client)
		local options = {}

		if (!ix.functionality or !ix.functionality.LABELS) then
			return options
		end

		for _, entry in ipairs(ix.functionality.LABELS) do
			local labelID = entry.id

			options[#options + 1] = {
				name = entry.name,
				data = { labelID },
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
		if (!OrgCan(item)) then
			return false
		end

		local label = item:GetData("orgLabel", nil)

		if (isstring(label) and label != "" and ix.functionality.GetLabel(label)) then
			return false
		end

		return ix.functionality.PlayerHasPen(OrgClient(item))
	end,
	OnRun = function(item)
		return false
	end,
}

ITEM.functions.ClearLabel = {
	name = "Clear Label",
	tip = "Remove this item's label (requires an eraser).",
	icon = "icon16/tag_blue.png",
	OnCanRun = function(item)
		if (!OrgCan(item)) then
			return false
		end

		local label = item:GetData("orgLabel", nil)

		if (!isstring(label) or label == "" or !ix.functionality.GetLabel(label)) then
			return false
		end

		return ix.functionality.PlayerHasEraser(OrgClient(item))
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
	tip = "Choose an organization color marker (requires a pen or pencil).",
	icon = "icon16/color_swatch.png",
	isMulti = true,
	multiOptions = function(item, client)
		local options = {}

		if (!ix.functionality or !ix.functionality.COLORS) then
			return options
		end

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
		if (!OrgCan(item)) then
			return false
		end

		local colorID = item:GetData("orgColor", nil)

		if (isstring(colorID) and colorID != "" and ix.functionality.GetColor(colorID)) then
			return false
		end

		return ix.functionality.PlayerHasPen(OrgClient(item))
	end,
	OnRun = function(item)
		return false
	end,
}

ITEM.functions.ClearColor = {
	name = "Clear Color",
	tip = "Remove this item's color marker (requires an eraser).",
	icon = "icon16/color_swatch.png",
	OnCanRun = function(item)
		if (!OrgCan(item)) then
			return false
		end

		local colorID = item:GetData("orgColor", nil)

		if (!isstring(colorID) or colorID == "" or !ix.functionality.GetColor(colorID)) then
			return false
		end

		return ix.functionality.PlayerHasEraser(OrgClient(item))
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
