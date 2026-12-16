-- Spy storage payloads (logs, entries, devices, archives, cold chunks, speaker names)
-- must never ride inventory:Sync, ixInventoryData, or entity netvars — they overflow the
-- reliable channel on join. Heavy keys live in item.ixSpyWorldShadow on the server only.
-- item.data keeps presentation index fields (storedCount, nvsArchives, nvsLines, flags).
--
-- GetData/SetData guards in sh_spy_common.lua read/write the shadow for server-only keys.
-- DB saves merge shadow + light data into a temporary table for SQL only — that merge is
-- never assigned back onto live item.data. Verbose log bodies are streamed only when a
-- player explicitly opens a recording (ixSpyViewLogs).

if (!SERVER) then return end

ix.spy.HYGIENE_INTERVAL = ix.spy.HYGIENE_INTERVAL or 300 -- seconds

local function isSpyItem(uniqueID)
	return ix.spy.CLIENT_ITEM_DATA_WHITELIST
		and ix.spy.CLIENT_ITEM_DATA_WHITELIST[tostring(uniqueID or "")] ~= nil
end

function ix.spy.IsSpyStorageItem(uniqueID)
	return isSpyItem(uniqueID)
end

-- Ephemeral merge for SQL only. Callers must not assign this to item.data.
function ix.spy.BuildItemDataForSave(item)
	local saveData = {}

	for key, value in pairs(item.data or {}) do
		if (!ix.spy.IsServerOnlyItemDataKey or !ix.spy.IsServerOnlyItemDataKey(key)) then
			saveData[key] = value
		end
	end

	if (istable(item.ixSpyWorldShadow)) then
		for key, value in pairs(item.ixSpyWorldShadow) do
			saveData[key] = value
		end
	end

	return saveData
end

function ix.spy.SaveItemDataWithShadow(item)
	if (!item or !item.GetID or !ix.db) then
		return
	end

	ix.spy.StripWorldItemData(item)

	local query = mysql:Update("ix_items")
		query:Update("data", util.TableToJSON(ix.spy.BuildItemDataForSave(item)))
		query:Where("item_id", item:GetID())
	query:Execute()

	-- Never leave a post-save path that could have rehydrated heavy keys into data.
	ix.spy.StripWorldItemData(item)
end

-- After noSave SetData bursts (logs + coldChunks + coldCount, or devices), write the
-- merged shadow+light row to SQL once. Memory shadow is already current; this is the
-- single immediate DB flush so we do not fire one Update per key (or leave rows unsaved).
function ix.spy.QueueItemDataSave(item)
	ix.spy.SaveItemDataWithShadow(item)
end

-- Move heavy keys out of item.data into the server-only shadow.
-- Returns true if anything was removed from networked item.data.
function ix.spy.StripWorldItemData(item)
	if (!istable(item) or !istable(item.data) or !isSpyItem(item.uniqueID)) then
		return false
	end

	local moved = false
	local shadow = item.ixSpyWorldShadow

	for key in pairs(ix.spy.SERVER_ONLY_ITEM_DATA_KEYS or {}) do
		local value = item.data[key]

		if (value ~= nil) then
			shadow = shadow or {}

			-- Prefer existing shadow if both exist — do not clobber newer shadow
			-- with a stale networked leak copy.
			if (shadow[key] == nil) then
				shadow[key] = value
			end

			item.data[key] = nil
			moved = true
		end
	end

	item.ixSpyWorldShadow = shadow

	return moved
end

-- DEPRECATED: never rehydrate heavy keys into networked item.data.
-- Kept as a no-op restripe so any legacy caller cannot undo the shadow.
function ix.spy.RestoreWorldItemData(item)
	if (istable(item)) then
		ix.spy.StripWorldItemData(item)
	end
end

-- After load/compact: keep only index fields in item.data for the next inventory:Sync.
function ix.spy.FinalizeSpyItemLoad(item)
	if (!item or !isSpyItem(item.uniqueID)) then
		return
	end

	ix.spy.StripWorldItemData(item)

	if (item.uniqueID == "nvs_modul") then
		item:SetData("nvsArchives", ix.spy.CountNvsArchives(item), false, true, true)
		item:SetData("nvsLines", ix.spy.CountNvsTotalLines(item), false, true, true)
	elseif (ix.spy.GetItemLogDataKey and ix.spy.GetItemLogDataKey(item.uniqueID)) then
		item:SetData("storedCount", ix.spy.ComputeItemStoredCount(item), false, true, true)
	end
end

-- Re-strip after a caller briefly restored (legacy paths). Always safe.
function ix.spy.RestripWorldItem(item)
	if (istable(item)) then
		ix.spy.StripWorldItemData(item)
	end
end

-- Strip every loaded spy instance and refresh any world entity netvar so pre-shadow DB
-- rows cannot push logs/entries/archives through SetNetVar("data") on join/PVS.
function ix.spy.MigrateAllSpyItemInstances()
	if (!ix.item or !ix.item.instances or !isfunction(ix.spy.FinalizeSpyItemLoad)) then
		return 0
	end

	local count = 0

	for _, item in pairs(ix.item.instances) do
		if (istable(item) and isSpyItem(item.uniqueID)) then
			ix.spy.FinalizeSpyItemLoad(item)

			if (isfunction(ix.spy.SyncItemWorldEntity)) then
				ix.spy.SyncItemWorldEntity(item)
			end

			count = count + 1
		end
	end

	return count
end

function ix.spy.MigrateWorldSpyItemEntities()
	if (!SERVER) then
		return 0
	end

	local count = 0

	for _, entity in ipairs(ents.FindByClass("ix_item")) do
		if (!IsValid(entity)) then
			continue
		end

		local item = entity.ixItemID and ix.item.instances[entity.ixItemID]

		if (!istable(item) or !isSpyItem(item.uniqueID)) then
			continue
		end

		item.entity = entity
		ix.spy.FinalizeSpyItemLoad(item)
		ix.spy.SyncItemWorldEntity(item)
		count = count + 1
	end

	return count
end

function ix.spy.RunSpyItemDataMigration()
	local instances = ix.spy.MigrateAllSpyItemInstances()
	local entities = ix.spy.MigrateWorldSpyItemEntities()

	return instances, entities
end

-- Lightweight long-uptime pass: strip leaks + rewrite fat world netvars only when needed.
function ix.spy.RunSpyShadowHygiene()
	if (!ix.item or !ix.item.instances) then
		return 0
	end

	local cleaned = 0

	for _, item in pairs(ix.item.instances) do
		if (!istable(item) or !isSpyItem(item.uniqueID)) then
			continue
		end

		local leaked = ix.spy.StripWorldItemData(item) == true
		local entity = item.GetEntity and item:GetEntity() or item.entity
		local fatNetVar = false

		if (IsValid(entity)) then
			local netData = entity:GetNetVar("data", {})

			if (istable(netData) and ix.spy.SERVER_ONLY_ITEM_DATA_KEYS) then
				for key in pairs(ix.spy.SERVER_ONLY_ITEM_DATA_KEYS) do
					if (netData[key] != nil) then
						fatNetVar = true
						break
					end
				end
			end
		end

		if (leaked) then
			if (item.uniqueID == "nvs_modul") then
				item:SetData("nvsArchives", ix.spy.CountNvsArchives(item), false, true, true)
				item:SetData("nvsLines", ix.spy.CountNvsTotalLines(item), false, true, true)
			elseif (ix.spy.GetItemLogDataKey and ix.spy.GetItemLogDataKey(item.uniqueID)) then
				item:SetData("storedCount", ix.spy.ComputeItemStoredCount(item), false, true, true)
			end

			ix.spy.SaveItemDataWithShadow(item)
			cleaned = cleaned + 1
		end

		if ((leaked or fatNetVar) and isfunction(ix.spy.SyncItemWorldEntity)) then
			ix.spy.SyncItemWorldEntity(item)
		end
	end

	return cleaned
end

function ix.spy.StartHygieneTimer()
	if (timer.Exists("ixSpyShadowHygiene")) then
		return
	end

	timer.Create("ixSpyShadowHygiene", ix.spy.HYGIENE_INTERVAL, 0, function()
		ix.spy.RunSpyShadowHygiene()
	end)
end

function ix.spy.StripCharacterSpyItems(character)
	if (!character or !character.GetInventory) then
		return
	end

	for _, inventory in ipairs(character:GetInventory(true) or {}) do
		if (!inventory or !inventory.GetItems) then
			continue
		end

		for _, item in pairs(inventory:GetItems(true)) do
			if (istable(item) and isSpyItem(item.uniqueID) and isfunction(ix.spy.FinalizeSpyItemLoad)) then
				ix.spy.FinalizeSpyItemLoad(item)
			end
		end
	end
end

hook.Add("OnItemSpawned", "ixSpyWorldStrip", function(entity)
	local itemID = entity.ixItemID
	local item = itemID and ix.item.instances[itemID]

	if (!item or !isSpyItem(item.uniqueID)) then
		return
	end

	item.entity = entity
	ix.spy.SyncItemWorldEntity(item)
end)

hook.Add("OnSavedItemLoaded", "ixSpySavedItemStrip", function(items)
	for _, item in ipairs(items or {}) do
		if (istable(item) and isSpyItem(item.uniqueID)) then
			ix.spy.FinalizeSpyItemLoad(item)
			ix.spy.SyncItemWorldEntity(item)
		end
	end
end)

hook.Add("InitPostEntity", "ixSpyLegacyDataMigration", function()
	timer.Simple(1, function()
		ix.spy.RunSpyItemDataMigration()
	end)

	timer.Simple(3, function()
		ix.spy.RunSpyItemDataMigration()
	end)

	ix.spy.StartHygieneTimer()
end)

-- Before a joiner's entity/PVS snapshot: ensure world spy items never push fat logs through SetNetVar("data").
hook.Add("PlayerInitialSpawn", "ixSpyStripWorldForJoiner", function()
	timer.Simple(0, function()
		if (ix.spy.MigrateWorldSpyItemEntities) then
			ix.spy.MigrateWorldSpyItemEntities()
		end
	end)
end)

hook.Add("PlayerLoadedCharacter", "ixSpyShadowAfterCharLoad", function(client, character)
	if (character and ix.spy.StripCharacterSpyItems) then
		ix.spy.StripCharacterSpyItems(character)
	end

	timer.Simple(0, function()
		if (ix.spy.MigrateWorldSpyItemEntities) then
			ix.spy.MigrateWorldSpyItemEntities()
		end
	end)
end)

-- Do not restore heavy keys on pickup — they stay in the shadow for inventory items too.
