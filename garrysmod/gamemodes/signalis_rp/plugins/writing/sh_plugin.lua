
PLUGIN.name = "Writing"
PLUGIN.description = "Adds purchasable items which players can write/edit."
PLUGIN.author = "`impulse"
PLUGIN.maxLength = 1024

PLUGIN.WRITING_TOOL_IDS = {
	pen = true,
	pencil = true,
}

local WORLD_ITEM_ACCESS_DIST_SQR = 128 * 128

function PLUGIN:ResolveWritingItem(item)
	if (!item) then
		return
	end

	local itemID = item.GetID and item:GetID() or item.id

	if (IsValid(item.entity) and item.entity.ixItemID) then
		local instance = ix.item.instances[item.entity.ixItemID]

		if (instance) then
			instance.entity = item.entity
			instance.player = item.player

			return instance
		end
	end

	if (itemID) then
		local instance = ix.item.instances[itemID]

		if (instance) then
			instance.player = item.player or instance.player
			instance.entity = item.entity or instance.entity

			return instance
		end
	end

	return item
end

function PLUGIN:FindWritingItemEntity(itemID)
	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	for _, ent in ipairs(ents.FindByClass("ix_item")) do
		if (ent.ixItemID == itemID) then
			return ent
		end
	end
end

function PLUGIN:PlayerCanAccessWritingItem(client, item)
	if (!IsValid(client) or !item) then
		return false
	end

	item = self:ResolveWritingItem(item)

	local character = client:GetCharacter()

	if (character) then
		local itemID = item:GetID()
		local found = false

		-- Main inventory (incl. nested bags) + equipment panel bags — by ID, not
		-- instance reference (lua refresh / merges can break `== item`).
		self:VisitCharacterItems(character, function(invItem)
			if (invItem and invItem.GetID and invItem:GetID() == itemID) then
				found = true
			end
		end)

		if (found) then
			return true
		end
	end

	local entity = item.entity

	if (!IsValid(entity)) then
		entity = self:FindWritingItemEntity(item:GetID())
	end

	if (IsValid(entity) and entity:GetPos():DistToSqr(client:GetPos()) <= WORLD_ITEM_ACCESS_DIST_SQR) then
		return true
	end

	return SERVER and client:IsStaff() or false
end

function PLUGIN:GetContainerInventoryID(item)
	if (!item or !item.GetData) then
		return
	end

	local bagID = item:GetData("id")

	if (!bagID) then
		return
	end

	return tonumber(bagID) or bagID
end

function PLUGIN:VisitCharacterItems(character, visit, visitedInventories)
	if (!character or !isfunction(visit)) then
		return
	end

	visitedInventories = visitedInventories or {}

	local function visitInventory(inventory)
		if (!inventory or !inventory.GetID or !inventory.GetItems) then
			return
		end

		local invID = inventory:GetID()

		if (visitedInventories[invID]) then
			return
		end

		visitedInventories[invID] = true

		for _, invItem in pairs(inventory:GetItems()) do
			visit(invItem)
		end
	end

	local mainInventory = character:GetInventory()

	if (mainInventory) then
		visitInventory(mainInventory)
	end

	local charPanel = character.GetCharPanel and character:GetCharPanel()

	if (charPanel and charPanel.GetItems) then
		for _, panelItem in pairs(charPanel:GetItems()) do
			visit(panelItem)

			local subInvID = self:GetContainerInventoryID(panelItem)
			local subInv = subInvID and ix.item.inventories[subInvID]

			if (subInv) then
				visitInventory(subInv)
			end
		end
	end
end

function PLUGIN:CharacterHasItemUniqueID(character, uniqueIDs)
	if (!character or !uniqueIDs) then
		return false
	end

	local found = false

	self:VisitCharacterItems(character, function(item)
		if (uniqueIDs[item.uniqueID]) then
			found = true
		end
	end)

	return found
end

function PLUGIN:PlayerHasWritingTool(client)
	if (!IsValid(client)) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return false
	end

	-- Pen/pencil must be in the main inventory grid (not inside bags / equipment).
	for uniqueID, _ in pairs(self.WRITING_TOOL_IDS) do
		local items = inventory:GetItemsByUniqueID(uniqueID, true)

		if (istable(items) and #items > 0) then
			return true
		end
	end

	return false
end

PLUGIN.PHOTOCOPIER_MODEL = "models/signalis/furniture/sig_photocopier.mdl"
PLUGIN.PHOTOCOPIER_CLASS = "ix_writing_photocopier"
PLUGIN.PHOTOCOPIER_USE_DIST_SQR = 96 * 96

function PLUGIN:WritingPageHasContent(content)
	if (isstring(content)) then
		return content:Trim() != ""
	end

	return istable(content)
end

function PLUGIN:WritingItemHasContent(item)
	if (!item) then
		return false
	end

	-- Clients never receive page bodies; use the writtenCount index field.
	if (CLIENT) then
		if (ix.writing and ix.writing.ItemHasContent) then
			return ix.writing.ItemHasContent(item)
		end

		return tonumber(item:GetData("writtenCount", 0)) > 0 or item:GetData("owner", 0) != 0
	end

	if (ix.writing and ix.writing.GetWrittenCount) then
		local indexed = item:GetData("writtenCount", nil)

		if (indexed != nil) then
			return tonumber(indexed) > 0 or item:GetData("owner", 0) != 0
		end
	end

	for _, page in pairs(self:GetWritingPages(item, false)) do
		if (self:WritingPageHasContent(page)) then
			return true
		end
	end

	return item:GetData("owner", 0) != 0
end

function PLUGIN:GetWritingMaxPages(item)
	return math.max(1, tonumber(item and item.maxPages) or 1)
end

function PLUGIN:BuildWritingItemDescription(item)
	item = self:ResolveWritingItem(item) or item

	if (!item) then
		return ""
	end

	local baseDesc = tostring(item.description or "")
	local maxPages = self:GetWritingMaxPages(item)
	-- Prefer shadowed index on clients; server may count from page bodies.
	local writtenCount = (ix.writing and ix.writing.GetWrittenCount(item))
		or self:GetWritingContentPageCount(item)
	local isEmpty = writtenCount <= 0
	local owner = item:GetData("owner", 0)
	local lines = {}

	if (baseDesc:find("%%s")) then
		local stateText = ((owner == 0) or isEmpty)
			and "it hasn't been written on"
			or "it has been written on"

		lines[#lines + 1] = string.format(baseDesc, stateText)
	elseif (baseDesc != "") then
		lines[#lines + 1] = baseDesc
	end

	if (writtenCount > 0) then
		lines[#lines + 1] = string.format("%d/%d pages have been written on.", writtenCount, maxPages)
	else
		lines[#lines + 1] = string.format("Has %d pages.", maxPages)
	end

	return table.concat(lines, "\n")
end

function PLUGIN:GetWritingItemDropdownLabel(item)
	if (!item) then
		return "Document"
	end

	local typeName = isfunction(item.GetName) and item:GetName() or item.name or item.uniqueID
	local title = item:GetData("title", nil)

	if (isstring(title) and title:Trim() != "") then
		return string.format("%s | %s", title:Trim(), typeName)
	end

	return typeName
end

function PLUGIN:GetWritingFirstPageIndex(item)
	return item and item.startFromPage0 == true and 0 or 1
end

-- Pre-written ITEM.pages tables are 1-based Lua arrays. startFromPage0 items store and
-- navigate pages at 0..maxPages-1 (cover = 0). Shift legacy 1-based data down once.
-- Also coerces JSON string keys ("0") back to numeric indices.
function PLUGIN:NormalizeWritingPages(pages, startFromPage0)
	pages = pages or {}
	startFromPage0 = startFromPage0 == true

	local numeric = {}
	local changed = false

	for idx, content in pairs(pages) do
		local numIdx = tonumber(idx)

		if (numIdx) then
			numeric[numIdx] = content

			if (isstring(idx) or idx != numIdx) then
				changed = true
			end
		else
			changed = true
		end
	end

	-- Legacy pre-written books: content at 1..n with no cover slot at 0.
	if (startFromPage0 and numeric[0] == nil and numeric[1] != nil) then
		local shifted = {}

		for idx, content in pairs(numeric) do
			shifted[idx - 1] = content
		end

		return shifted, true
	end

	if (changed) then
		return numeric, true
	end

	-- Always return a fresh table so callers never hold the live shadow reference.
	return table.Copy(numeric), false
end

function PLUGIN:GetWritingPages(item, bPersist)
	if (!item) then
		return {}
	end

	-- Instance field first — Helix GetData only sees item.data, which we strip.
	local pages = (SERVER and istable(item.ixWritingWorldShadow) and item.ixWritingWorldShadow.pages)
		or (item.GetData and item:GetData("pages", nil))
		or nil
	local hasStored = false
	local fromNetVar = false

	if (istable(pages)) then
		for _ in pairs(pages) do
			hasStored = true
			break
		end
	else
		pages = {}
	end

	-- Pre-patch world drops may still carry pages only on the entity netvar.
	if (SERVER and !hasStored) then
		local entity = item.entity or (item.GetEntity and item:GetEntity()) or nil

		if (!IsValid(entity) and item.GetID) then
			entity = self:FindWritingItemEntity(item:GetID())
		end

		if (IsValid(entity)) then
			local netData = entity:GetNetVar("data", {})

			if (istable(netData) and istable(netData.pages)) then
				pages = netData.pages
				fromNetVar = true

				for _ in pairs(pages) do
					hasStored = true
					break
				end
			end
		end
	end

	if (!hasStored and item.pages) then
		pages = item.pages
	end

	local normalized, changed = self:NormalizeWritingPages(pages, item.startFromPage0 == true)
	local newCount = ix.writing and ix.writing.CountWrittenPages(normalized) or 0

	-- Persist into the server shadow only (SetData("pages") is intercepted).
	-- NEVER persist an empty read — that wiped real content when View ran before
	-- pages were visible to GetData (especially pre-patch world netvars).
	if (bPersist and SERVER and item.SetData) then
		local shouldPersist = false

		if (fromNetVar and (hasStored or newCount > 0)) then
			shouldPersist = true
		elseif (changed and newCount > 0) then
			shouldPersist = true
		elseif (!hasStored and item.pages and newCount > 0) then
			shouldPersist = true
		end

		if (shouldPersist) then
			item:SetData("pages", normalized, false, false, true)
			item:SetData("writtenCount", newCount, false, false, true)

			if (ix.writing and ix.writing.SyncItemWorldEntity) then
				ix.writing.SyncItemWorldEntity(item)
			end
		end
	end

	return table.Copy(normalized)
end

function PLUGIN:GetWritingContentPageCount(item)
	if (SERVER and ix.writing and ix.writing.GetWrittenCount) then
		return ix.writing.GetWrittenCount(item)
	end

	local indexed = item:GetData("writtenCount", nil)

	if (indexed != nil) then
		local count = math.max(0, tonumber(indexed) or 0)

		-- Client: trust the index field (page bodies are not networked).
		if (CLIENT) then
			return count
		end
	end

	return #(self:GetWritingOrderedPages(item) or {})
end

function PLUGIN:GetWritingOrderedPages(item)
	-- Read-only: descriptions and photocopier UI must not write item data.
	local pages = self:GetWritingPages(item, false)
	local startIndex = self:GetWritingFirstPageIndex(item)
	local indices = {}

	for idx, content in pairs(pages) do
		local numIdx = tonumber(idx)

		if (numIdx and numIdx >= startIndex and self:WritingPageHasContent(content)) then
			indices[#indices + 1] = numIdx
		end
	end

	table.sort(indices)

	local ordered = {}

	for _, idx in ipairs(indices) do
		ordered[#ordered + 1] = pages[idx]
	end

	return ordered
end

function PLUGIN:GetWritingOrderedPagesInRange(item, startPage, endPage)
	local ordered = self:GetWritingOrderedPages(item)

	if (!startPage or !endPage) then
		return ordered
	end

	startPage = math.floor(tonumber(startPage) or 0)
	endPage = math.floor(tonumber(endPage) or 0)

	if (startPage <= 0 or endPage <= 0 or startPage > endPage) then
		return {}
	end

	local slice = {}

	for i = startPage, endPage do
		if (ordered[i]) then
			slice[#slice + 1] = ordered[i]
		end
	end

	return slice
end

function PLUGIN:ParsePhotocopyPageRange(text, maxPage)
	text = string.Trim(tostring(text or ""))
	maxPage = math.max(0, math.floor(tonumber(maxPage) or 0))

	if (text == "") then
		return nil, nil, true
	end

	local startPage, endPage = string.match(text, "^(%d+)%-(%d+)$")

	if (!startPage or !endPage) then
		return nil, nil, false, "Page range must use the format 1-20."
	end

	startPage = math.floor(tonumber(startPage) or 0)
	endPage = math.floor(tonumber(endPage) or 0)

	if (startPage < 1 or endPage < 1 or startPage > endPage) then
		return nil, nil, false, "Invalid page range."
	end

	if (maxPage > 0 and endPage > maxPage) then
		return nil, nil, false, string.format("The source only has %d page%s.", maxPage, maxPage == 1 and "" or "s")
	end

	return startPage, endPage, true
end

function PLUGIN:BuildWritingPagesTable(pageContents, maxPages, startFromPage0)
	maxPages = math.max(1, tonumber(maxPages) or 1)
	startFromPage0 = startFromPage0 == true
	local startIndex = startFromPage0 and 0 or 1
	local pages = {}
	local copyCount = math.min(#(pageContents or {}), maxPages)

	for i = 1, copyCount do
		pages[startIndex + i - 1] = pageContents[i]
	end

	if (copyCount == 0) then
		pages[startIndex] = ""
	end

	return pages, copyCount
end

function PLUGIN:CollectAccessibleWritingItems(client)
	client = client or (CLIENT and LocalPlayer() or nil)
	local options = {}
	local seen = {}
	local character = IsValid(client) and client:GetCharacter()

	local function addItem(item)
		if (!item or item.base != "base_writing" or seen[item:GetID()]) then
			return
		end

		if (!self:PlayerCanAccessWritingItem(client, item)) then
			return
		end

		seen[item:GetID()] = true

		options[#options + 1] = {
			id = item:GetID(),
			label = self:GetWritingItemDropdownLabel(item),
			hasContent = self:WritingItemHasContent(item),
			pageCount = self:GetWritingContentPageCount(item),
			maxPages = math.max(1, tonumber(item.maxPages) or 1),
		}
	end

	if (character) then
		self:VisitCharacterItems(character, addItem)
	end

	for _, ent in ipairs(ents.FindByClass("ix_item")) do
		local item = ent.ixItemID and ix.item.instances[ent.ixItemID]

		if (item) then
			item.entity = ent
			addItem(item)
		end
	end

	table.sort(options, function(a, b)
		return a.label < b.label
	end)

	return options
end

function PLUGIN:PlayerNearPhotocopier(client, copier)
	if (!IsValid(client) or !IsValid(copier)) then
		return false
	end

	return client:GetPos():DistToSqr(copier:GetPos()) <= self.PHOTOCOPIER_USE_DIST_SQR
end

function PLUGIN:PlayerCanPhotocopyToItem(client, item)
	if (!self:PlayerCanAccessWritingItem(client, item)) then
		return false
	end

	if (IsValid(client) and client:IsStaff()) then
		return true
	end

	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	if (!self:WritingItemHasContent(item)) then
		return true
	end

	local owner = item:GetData("owner", 0)

	return owner == 0 or owner == character:GetID()
end

function PLUGIN:PerformPhotocopy(client, sourceItem, targetItem, startPage, endPage)
	if (!IsValid(client) or !sourceItem or !targetItem) then
		return false, "Invalid copy request."
	end

	if (sourceItem:GetID() == targetItem:GetID()) then
		return false, "Choose two different documents."
	end

	if (sourceItem.base != "base_writing" or targetItem.base != "base_writing") then
		return false, "Only written documents can be copied."
	end

	if (!self:PlayerCanAccessWritingItem(client, sourceItem)) then
		return false, "You cannot access the source document."
	end

	if (!self:PlayerCanPhotocopyToItem(client, targetItem)) then
		return false, "You cannot copy onto that document."
	end

	local totalSource = self:GetWritingContentPageCount(sourceItem)

	if (totalSource == 0) then
		return false, "The source document has nothing to copy."
	end

	local maxPages = math.max(1, tonumber(targetItem.maxPages) or 1)
	startPage = startPage and math.floor(tonumber(startPage) or 0) or nil
	endPage = endPage and math.floor(tonumber(endPage) or 0) or nil

	if (startPage and endPage) then
		if (startPage < 1 or endPage < 1 or startPage > endPage or endPage > totalSource) then
			return false, "That page range is invalid."
		end
	elseif (totalSource > maxPages) then
		return false, "The destination does not have enough room. Specify which pages to copy."
	end

	local orderedPages = self:GetWritingOrderedPagesInRange(sourceItem, startPage, endPage)

	if (#orderedPages == 0) then
		return false, "That page range has nothing to copy."
	end

	if (#orderedPages > maxPages) then
		return false, string.format(
			"That range is %d pages but the destination only holds %d.",
			#orderedPages,
			maxPages
		)
	end

	local character = client:GetCharacter()
	local pages, copied = self:BuildWritingPagesTable(orderedPages, maxPages, targetItem.startFromPage0 == true)

	for idx, content in pairs(pages) do
		if (isstring(content)) then
			pages[idx] = content:sub(1, self.maxLength)
		end
	end

	targetItem:SetPages(pages, character)

	local sourceTitle = sourceItem:GetData("title", nil)

	if (isstring(sourceTitle) and sourceTitle:Trim() != "") then
		targetItem:SetTitle(targetItem, sourceTitle:Trim())
	else
		targetItem:SetData("title", nil)

		local itemTable = ix.item.list[targetItem.uniqueID]

		if (itemTable) then
			targetItem.name = itemTable.name
		end
	end

	local message = string.format(
		"Copied %d page%s onto %s.",
		copied,
		copied == 1 and "" or "s",
		isfunction(targetItem.GetName) and targetItem:GetName() or targetItem.name
	)

	if (startPage and endPage) then
		message = string.format(
			"Copied pages %d-%d (%d page%s) onto %s.",
			startPage,
			endPage,
			copied,
			copied == 1 and "" or "s",
			isfunction(targetItem.GetName) and targetItem:GetName() or targetItem.name
		)
	end

	return true, message, copied, 0
end

ix.util.Include("sv_hooks.lua")
ix.util.Include("sv_photocopier.lua")
ix.util.Include("cl_hooks.lua")
