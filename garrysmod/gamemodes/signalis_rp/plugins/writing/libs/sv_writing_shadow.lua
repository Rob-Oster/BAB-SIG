-- Server-only writing shadow + migration. See sh_writing_shadow.lua.
--
-- Long-uptime rule: page bodies may exist in SQL (merged save) and in
-- item.ixWritingWorldShadow, but must NEVER remain in item.data / entity
-- netvars. Saves build a temporary merge table for SQL only — that merge is
-- never written back into live item.data.

if (!SERVER) then return end

ix.writing = ix.writing or {}

ix.writing.HYGIENE_INTERVAL = 300 -- seconds; re-strip live instances on long uptimes
ix.writing.DATA_BYTE_BUDGET = 60000 -- ix_items.data is MySQL TEXT (~64KB)

function ix.writing.BuildItemDataForSave(item)
	-- Ephemeral merge for SQL only. Callers must not assign this to item.data.
	local saveData = {}

	for key, value in pairs(item.data or {}) do
		if (!ix.writing.IsServerOnlyItemDataKey(key)) then
			saveData[key] = value
		end
	end

	if (istable(item.ixWritingWorldShadow)) then
		for key, value in pairs(item.ixWritingWorldShadow) do
			-- Copy pages so a cleared netstream buffer cannot empty the SQL payload.
			if (key == "pages" and istable(value)) then
				saveData[key] = (ix.writing.PagesToJsonSafe and ix.writing.PagesToJsonSafe(value))
					or table.Copy(value)
			else
				saveData[key] = value
			end
		end
	end

	return saveData
end

-- Deep-copy pages into the server shadow. Netstream reuses/clears the client table
-- after ixWritingEdit returns — storing by reference wiped shadow + later DB saves
-- while writtenCount (a number) survived, causing "2/2 pages" with blank View.
function ix.writing.SetShadowPages(item, pages)
	if (!istable(item)) then
		return
	end

	item.ixWritingWorldShadow = item.ixWritingWorldShadow or {}
	item.ixWritingWorldShadow.pages = istable(pages) and table.Copy(pages) or {}

	if (istable(item.data)) then
		item.data.pages = nil
	end
end

function ix.writing.SaveItemDataWithShadow(item)
	if (!item or !item.GetID or !ix.db) then
		return
	end

	-- Ensure live networked data is clean before/after the SQL write.
	ix.writing.StripWorldItemData(item)

	-- Last-chance guard: never flush an empty pages shadow if item.data somehow
	-- still holds richer content this frame (Strip should have moved it already).
	local shadow = item.ixWritingWorldShadow
	local shadowPages = istable(shadow) and shadow.pages or nil

	if (istable(item.data) and istable(item.data.pages) and ix.writing.PagesTableHasContent(item.data.pages)) then
		if (!ix.writing.PagesTableHasContent(shadowPages)) then
			ix.writing.SetShadowPages(item, item.data.pages)
			shadowPages = item.ixWritingWorldShadow.pages
		end
	end

	local saveData = ix.writing.BuildItemDataForSave(item)
	local writtenCount = tonumber(saveData.writtenCount) or 0

	-- Never persist a contradictory row (count > 0, no page bodies).
	if (writtenCount > 0 and !ix.writing.PagesTableHasContent(saveData.pages)) then
		ErrorNoHalt(string.format(
			"[writing] Refusing to save item #%s with writtenCount=%d but empty pages (shadow was cleared?).\n",
			tostring(item:GetID()),
			writtenCount
		))

		return
	end

	local encoded = util.TableToJSON(saveData)

	if (!isstring(encoded) or encoded == "" or encoded == "[]") then
		ErrorNoHalt(string.format(
			"[writing] TableToJSON failed for item #%s writing save.\n",
			tostring(item:GetID())
		))

		return
	end

	-- Helix ix_items.data is TEXT (~64KB). A truncated JSON row can fail
	-- util.JSONToTable on restore and Helix silently skips placing the item.
	local budget = tonumber(ix.writing.DATA_BYTE_BUDGET) or 60000

	if (#encoded > budget) then
		ErrorNoHalt(string.format(
			"[writing] Refusing to save item #%s: data JSON is %d bytes (budget %d). Item row left unchanged.\n",
			tostring(item:GetID()),
			#encoded,
			budget
		))

		return
	end

	local query = mysql:Update("ix_items")
		query:Update("data", encoded)
		query:Where("item_id", item:GetID())
	query:Execute()

	-- Never leave a post-save path that could have rehydrated pages into data.
	ix.writing.StripWorldItemData(item)
end

-- Move pages out of networked item.data into the server-only shadow.
function ix.writing.StripWorldItemData(item)
	if (!ix.writing.IsWritingItem(item) or !istable(item.data)) then
		return false
	end

	local moved = false
	local shadow = item.ixWritingWorldShadow

	for key in pairs(ix.writing.SERVER_ONLY_ITEM_DATA_KEYS) do
		local value = item.data[key]

		if (value != nil) then
			shadow = shadow or {}

			-- Prefer the richer copy. An empty {} shadow must NEVER discard real pages
			-- still sitting in item.data (that was a wipe bug).
			local shadowValue = shadow[key]
			local shadowHas = (key == "pages") and ix.writing.PagesTableHasContent(shadowValue)
				or (shadowValue != nil and shadowValue != {})
			local dataHas = (key == "pages") and ix.writing.PagesTableHasContent(value)
				or true

			if (shadowValue == nil) then
				shadow[key] = (key == "pages" and istable(value)) and table.Copy(value) or value
			elseif (key == "pages" and dataHas and !shadowHas) then
				shadow[key] = table.Copy(value)
			elseif (key == "pages" and dataHas and shadowHas) then
				-- Both have content: keep whichever has more written pages.
				if (ix.writing.CountWrittenPages(value) > ix.writing.CountWrittenPages(shadowValue)) then
					shadow[key] = table.Copy(value)
				end
			end

			item.data[key] = nil
			moved = true
		end
	end

	item.ixWritingWorldShadow = shadow

	return moved
end

function ix.writing.SyncItemWorldEntity(item)
	if (!istable(item)) then
		return
	end

	ix.writing.StripWorldItemData(item)

	local entity = item.GetEntity and item:GetEntity() or item.entity

	if (!IsValid(entity)) then
		return
	end

	-- Replace netvar wholesale with light data only (do not merge into old fat netvar).
	entity:SetNetVar("data", table.Copy(item.data or {}))
end

function ix.writing.RefreshWrittenCount(item, noSave)
	if (!ix.writing.IsWritingItem(item) or !item.SetData) then
		return 0
	end

	local pages = item:GetData("pages", nil)

	if (pages == nil and item.pages) then
		pages = item.pages
	end

	local count = ix.writing.CountWrittenPages(pages)

	item:SetData(ix.writing.LIGHT_INDEX_KEY, count, false, noSave != false, true)

	return count
end

-- After DB load / legacy fat rows: keep only index fields in item.data.
function ix.writing.FinalizeWritingItemLoad(item, bSaveIfMigrated)
	if (!ix.writing.IsWritingItem(item)) then
		return false
	end

	local migrated = ix.writing.StripWorldItemData(item)

	ix.writing.RefreshWrittenCount(item, true)

	-- Never UPDATE ix_items from inside Helix's inventory SELECT callback
	-- (OnRestored). Nested queries can invalidate the result set and skip items.
	if (migrated and bSaveIfMigrated == true) then
		ix.writing.SaveItemDataWithShadow(item)
	else
		ix.writing.StripWorldItemData(item)
	end

	return migrated
end

function ix.writing.MigrateAllWritingItemInstances()
	if (!ix.item or !ix.item.instances) then
		return 0
	end

	local count = 0

	for _, item in pairs(ix.item.instances) do
		if (ix.writing.IsWritingItem(item)) then
			ix.writing.FinalizeWritingItemLoad(item, false)
			ix.writing.SyncItemWorldEntity(item)
			count = count + 1
		end
	end

	return count
end

function ix.writing.MigrateWorldWritingItemEntities()
	local count = 0

	for _, entity in ipairs(ents.FindByClass("ix_item")) do
		if (!IsValid(entity)) then
			continue
		end

		local item = entity.ixItemID and ix.item.instances[entity.ixItemID]

		if (!ix.writing.IsWritingItem(item)) then
			continue
		end

		item.entity = entity
		ix.writing.FinalizeWritingItemLoad(item, false)
		ix.writing.SyncItemWorldEntity(item)
		count = count + 1
	end

	return count
end

function ix.writing.RunWritingItemDataMigration()
	local instances = ix.writing.MigrateAllWritingItemInstances()
	local entities = ix.writing.MigrateWorldWritingItemEntities()

	return instances, entities
end

-- Lightweight pass for long uptimes: strip leaks + rewrite world netvars.
-- Does not spam SQL unless pages were actually found back in item.data.
function ix.writing.RunWritingShadowHygiene()
	if (!ix.item or !ix.item.instances) then
		return 0
	end

	local cleaned = 0

	for _, item in pairs(ix.item.instances) do
		if (!ix.writing.IsWritingItem(item)) then
			continue
		end

		local leaked = ix.writing.StripWorldItemData(item)
		local entity = item.GetEntity and item:GetEntity() or item.entity
		local fatNetVar = false

		if (IsValid(entity)) then
			local netData = entity:GetNetVar("data", {})
			fatNetVar = istable(netData) and netData.pages != nil
		end

		if (leaked) then
			ix.writing.RefreshWrittenCount(item, true)
			ix.writing.SaveItemDataWithShadow(item)
			cleaned = cleaned + 1
		end

		-- Only touch netvars when something actually went wrong.
		if (leaked or fatNetVar) then
			ix.writing.SyncItemWorldEntity(item)
		end
	end

	return cleaned
end

function ix.writing.StripCharacterWritingItems(character)
	if (!character or !character.GetInventory) then
		return
	end

	local plugin = ix.plugin.Get("writing")

	local function finalize(item)
		if (ix.writing.IsWritingItem(item)) then
			ix.writing.FinalizeWritingItemLoad(item, false)
		end
	end

	if (plugin and plugin.VisitCharacterItems) then
		plugin:VisitCharacterItems(character, finalize)
		return
	end

	for _, inventory in ipairs(character:GetInventory(true) or {}) do
		if (!inventory or !inventory.GetItems) then
			continue
		end

		for _, item in pairs(inventory:GetItems(true)) do
			finalize(item)
		end
	end
end

function ix.writing.PrepareInventoryItemsForSync(inventory)
	if (!istable(inventory) or !inventory.GetItems) then
		return
	end

	for _, item in pairs(inventory:GetItems(true)) do
		if (ix.writing.IsWritingItem(item)) then
			ix.writing.StripWorldItemData(item)
		end
	end
end

function ix.writing.InstallItemDataNetworkGuard()
	local itemMeta = ix.meta.item

	if (!itemMeta or !itemMeta.SetData or !itemMeta.GetData) then
		return
	end

	-- Version bump forces reinstall after logic changes / lua refresh.
	local guardVersion = 6

	if (itemMeta._writingShadowGuardsVersion == guardVersion) then
		return
	end

	local prevGetData = itemMeta.GetData
	local prevSetData = itemMeta.SetData

	function itemMeta:GetData(key, default)
		if (ix.writing.IsWritingItem(self) and ix.writing.IsServerOnlyItemDataKey(key)) then
			self.data = self.data or {}

			-- Pull page bodies from every legacy location into the shadow.
			local shadow = self.ixWritingWorldShadow
			local shadowPages = istable(shadow) and shadow[key] or nil

			if (self.data[key] != nil) then
				ix.writing.StripWorldItemData(self)
				shadow = self.ixWritingWorldShadow
				shadowPages = istable(shadow) and shadow[key] or nil
			end

			if (key == "pages" and !ix.writing.PagesTableHasContent(shadowPages)) then
				local entity = self.entity or (self.GetEntity and self:GetEntity()) or nil

				if (IsValid(entity)) then
					local netData = entity:GetNetVar("data", {})

					if (istable(netData) and ix.writing.PagesTableHasContent(netData.pages)) then
						ix.writing.SetShadowPages(self, netData.pages)
						shadowPages = self.ixWritingWorldShadow.pages

						if (ix.writing.SyncItemWorldEntity) then
							ix.writing.SyncItemWorldEntity(self)
						end
					end
				end
			end

			if (shadowPages != nil) then
				return shadowPages
			end

			shadow = self.ixWritingWorldShadow

			if (istable(shadow) and shadow[key] != nil) then
				return shadow[key]
			end

			return default
		end

		return prevGetData(self, key, default)
	end

	function itemMeta:SetData(key, value, receivers, noSave, noCheckEntity)
		if (!ix.writing.IsWritingItem(self)) then
			return prevSetData(self, key, value, receivers, noSave, noCheckEntity)
		end

		-- Writing items never call Helix/spy SetData for persistence: Helix would
		-- util.TableToJSON(self.data) without the page shadow and wipe text on relog.

		-- Page bodies: server shadow only.
		if (ix.writing.IsServerOnlyItemDataKey(key)) then
			self.ixWritingWorldShadow = self.ixWritingWorldShadow or {}

			if (key == "pages") then
				local incomingHas = ix.writing.PagesTableHasContent(value)
				local existingHas = ix.writing.PagesTableHasContent(self.ixWritingWorldShadow.pages)

				if (!incomingHas and existingHas and !self._ixWritingAllowEmptyPages) then
					if (istable(self.data)) then
						self.data[key] = nil
					end

					return
				end
			end

			self.ixWritingWorldShadow[key] = (key == "pages" and istable(value)) and table.Copy(value) or value
			self._ixWritingAllowEmptyPages = nil

			if (istable(self.data)) then
				self.data[key] = nil
			end

			if (!noSave) then
				ix.writing.SaveItemDataWithShadow(self)
			else
				ix.writing.StripWorldItemData(self)
			end

			return
		end

		-- Light keys: update in-memory + replicate, then merge-save with shadow.
		self.data = self.data or {}
		self.data[key] = value

		ix.writing.StripWorldItemData(self)

		if (SERVER) then
			if (!noCheckEntity) then
				ix.writing.SyncItemWorldEntity(self)
			end

			if (receivers != false and (receivers or self:GetOwner())) then
				net.Start("ixInventoryData")
					net.WriteUInt(self:GetID(), 32)
					net.WriteString(key)
					net.WriteType(value)
				net.Send(receivers or self:GetOwner())
			end

			if (!noSave) then
				ix.writing.SaveItemDataWithShadow(self)
			end
		end
	end

	itemMeta._writingShadowGuardsInstalled = true
	itemMeta._writingShadowGuardsVersion = guardVersion
end

function ix.writing.InstallItemLoadHooks()
	if (!ix.item or !ix.item.list) then
		return
	end

	for _, itemTable in pairs(ix.item.list) do
		if (!istable(itemTable) or itemTable.base != "base_writing" or itemTable._writingHeavyLoadWrapped) then
			continue
		end

		local prev = itemTable.OnRestored

		itemTable.OnRestored = function(self, ...)
			if (isfunction(prev)) then
				prev(self, ...)
			end

			ix.writing.FinalizeWritingItemLoad(self)
		end

		itemTable._writingHeavyLoadWrapped = true
	end
end

function ix.writing.InstallItemSpawnGuard()
	local itemMeta = ix.meta.item

	if (!itemMeta or !itemMeta.Spawn or itemMeta._writingSpawnWrapped) then
		return
	end

	local baseSpawn = itemMeta.Spawn

	function itemMeta:Spawn(position, angles)
		if (ix.writing.IsWritingItem(self)) then
			ix.writing.FinalizeWritingItemLoad(self, false)
		end

		return baseSpawn(self, position, angles)
	end

	itemMeta._writingSpawnWrapped = true
end

-- Spy owns inventory Sync filtering; strip `pages` from every client-bound payload.
function ix.writing.InstallClientDataFilter()
	if (!ix.spy or !isfunction(ix.spy.FilterItemDataForClient)) then
		return
	end

	if (!ix.spy._writingPagesFilterWrapped) then
		local prev = ix.spy.FilterItemDataForClient

		function ix.spy.FilterItemDataForClient(data, uniqueID)
			local filtered = prev(data, uniqueID)

			if (istable(filtered) and filtered.pages != nil) then
				filtered.pages = nil
			end

			return filtered
		end

		ix.spy._writingPagesFilterWrapped = true
	end

	-- Also strip writing items in-memory before every inventory Sync build.
	if (isfunction(ix.spy.PrepareInventoryItemsForSync) and !ix.spy._writingPrepareSyncWrapped) then
		local prevPrepare = ix.spy.PrepareInventoryItemsForSync

		function ix.spy.PrepareInventoryItemsForSync(inventory)
			prevPrepare(inventory)
			ix.writing.PrepareInventoryItemsForSync(inventory)
		end

		ix.spy._writingPrepareSyncWrapped = true
	end
end

function ix.writing.StripLoadedWritingItemInstances()
	if (!ix.item or !ix.item.instances) then
		return
	end

	for _, item in pairs(ix.item.instances) do
		if (ix.writing.IsWritingItem(item)) then
			ix.writing.FinalizeWritingItemLoad(item, false)
		end
	end
end

function ix.writing.StartHygieneTimer()
	if (timer.Exists("ixWritingShadowHygiene")) then
		return
	end

	timer.Create("ixWritingShadowHygiene", ix.writing.HYGIENE_INTERVAL, 0, function()
		ix.writing.RunWritingShadowHygiene()
	end)
end

function ix.writing.InstallNetworkGuards()
	ix.writing.InstallItemDataNetworkGuard()
	ix.writing.InstallItemSpawnGuard()
	ix.writing.InstallItemLoadHooks()
	ix.writing.InstallClientDataFilter()
	ix.writing.StripLoadedWritingItemInstances()
	ix.writing.StartHygieneTimer()
end

hook.Add("InitializedPlugins", "ixWritingShadowGuardsInit", function()
	ix.writing.InstallNetworkGuards()
end)

-- Run after spy's timer.Simple(0) InstallNetworkGuards so we wrap outermost SetData
-- when registration order puts spy first, and so FilterItemDataForClient exists.
timer.Simple(0, function()
	if (ix.meta and ix.meta.item) then
		ix.writing.InstallNetworkGuards()
	end
end)

-- Stay outermost after other plugins finish wrapping item metas.
timer.Simple(1, function()
	if (ix.meta and ix.meta.item) then
		-- Force reinstall even if version matches by bumping briefly.
		ix.meta.item._writingShadowGuardsVersion = nil
		ix.writing.InstallNetworkGuards()
	end
end)

hook.Add("PrePlayerLoadedCharacter", "ixWritingShadowGuardsFirst", function(client, character)
	ix.writing.InstallNetworkGuards()

	if (character) then
		ix.writing.StripCharacterWritingItems(character)
	end
end, 999)

-- After the character is live and inventories sync, strip again so join payloads stay lean.
hook.Add("PlayerLoadedCharacter", "ixWritingShadowAfterCharLoad", function(client, character)
	if (character) then
		ix.writing.StripCharacterWritingItems(character)
	end

	timer.Simple(0, function()
		ix.writing.MigrateWorldWritingItemEntities()
	end)
end)

-- Flush writing shadows before unload so a raw Helix path cannot race the disconnect.
local function flushWritingItemShadow(item)
	if (ix.writing.IsWritingItem(item) and ix.writing.SaveItemDataWithShadow) then
		ix.writing.StripWorldItemData(item)
		ix.writing.SaveItemDataWithShadow(item)
	end
end

-- Character inventories only. World drops are flushed in SaveData/ShutDown below.
hook.Add("CharacterPreSave", "ixWritingShadowFlushOnSave", function(character)
	if (!character) then
		return
	end

	local plugin = ix.plugin.Get("writing")

	if (plugin and plugin.VisitCharacterItems) then
		plugin:VisitCharacterItems(character, flushWritingItemShadow)
	end
end)

-- World-dropped papers/books/journals are not on a character. Without this, a
-- Helix/light SetData after StripWorldItemData can leave SQL without pages and
-- the next restart loads blank writables.
function ix.writing.FlushAllWritingItemShadows()
	if (!ix.item or !ix.item.instances) then
		return 0
	end

	local count = 0

	for _, item in pairs(ix.item.instances) do
		if (ix.writing.IsWritingItem(item)) then
			flushWritingItemShadow(item)
			count = count + 1
		end
	end

	return count
end

hook.Add("SaveData", "ixWritingShadowFlushWorld", function()
	ix.writing.FlushAllWritingItemShadows()
end)

hook.Add("ShutDown", "ixWritingShadowFlushWorld", function()
	ix.writing.FlushAllWritingItemShadows()
end)

hook.Add("OnItemSpawned", "ixWritingWorldStrip", function(entity)
	local item = entity.ixItemID and ix.item.instances[entity.ixItemID]

	if (!ix.writing.IsWritingItem(item)) then
		return
	end

	item.entity = entity
	-- Strip fat netvars, then immediately merge-save so a later Helix/light
	-- SetData cannot leave SQL without pages before the next restart.
	ix.writing.SyncItemWorldEntity(item)
	ix.writing.SaveItemDataWithShadow(item)
end)

hook.Add("OnItemTransferred", "ixWritingShadowFlushTransfer", function(item, curInv, inventory)
	if (!ix.writing.IsWritingItem(item)) then
		return
	end

	-- Dropping to world (inv 0) or bag moves: keep SQL merged with shadow.
	ix.writing.StripWorldItemData(item)
	ix.writing.SaveItemDataWithShadow(item)
end)

hook.Add("OnSavedItemLoaded", "ixWritingSavedItemStrip", function(items)
	for _, item in ipairs(items or {}) do
		if (ix.writing.IsWritingItem(item)) then
			ix.writing.FinalizeWritingItemLoad(item)
			ix.writing.SyncItemWorldEntity(item)
		end
	end
end)

hook.Add("InitPostEntity", "ixWritingLegacyDataMigration", function()
	timer.Simple(1, function()
		ix.writing.RunWritingItemDataMigration()
	end)

	timer.Simple(3, function()
		ix.writing.RunWritingItemDataMigration()
	end)

	ix.writing.StartHygieneTimer()
end)

hook.Add("PlayerInitialSpawn", "ixWritingStripWorldForJoiner", function()
	timer.Simple(0, function()
		ix.writing.MigrateWorldWritingItemEntities()
	end)
end)
