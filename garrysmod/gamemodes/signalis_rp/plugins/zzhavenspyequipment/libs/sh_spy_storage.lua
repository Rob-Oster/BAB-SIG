ix.spy = ix.spy or {}

-- recording items the NVS module imports/exports.
ix.spy.STORAGE_LOG_ITEMS = {
	gest_kabel = {logKey = "logs", speakerKey = "speakerNames"},
	dkr12 = {logKey = "logs", speakerKey = "speakerNames"},
	kas_band = {logKey = "entries", speakerKey = "speakerNames", labelKey = "label"},
}

ix.spy.STORAGE_EXPORT_ITEMS = {
	gest_kabel = true,
	dkr12 = true,
	kas_band = true,
	nvs_modul = true,
}

function ix.spy.GetNvsMaxLogEntries()
	return math.max(100, ix.config.Get("spyNvsMaxLogEntries", 5000))
end

function ix.spy.GetNvsMaxArchives()
	return math.max(1, ix.config.Get("spyNvsMaxArchives", 64))
end

function ix.spy.CopyLogList(logs)
	local out = {}

	for _, entry in ipairs(logs or {}) do
		if (istable(entry)) then
			out[#out + 1] = table.Copy(entry)
		end
	end

	return out
end

function ix.spy.MergeSpeakerNames(base, add)
	base = istable(base) and base or {}

	for key, value in pairs(add or {}) do
		if (isstring(value) and value != "") then
			base[key] = value
		end
	end

	return base
end

function ix.spy.GetNvsArchives(item)
	if (!item or item.uniqueID != "nvs_modul") then
		return {}
	end

	return item:GetData("archives", {})
end

function ix.spy.CountNvsArchives(item)
	if (CLIENT) then
		return math.max(tonumber(item:GetData("nvsArchives", 0)) or 0, 0)
	end

	return table.Count(ix.spy.GetNvsArchives(item))
end

function ix.spy.CountNvsTotalLines(item)
	if (CLIENT) then
		return math.max(tonumber(item:GetData("nvsLines", 0)) or 0, 0)
	end

	local total = 0

	for _, archive in pairs(ix.spy.GetNvsArchives(item)) do
		if (istable(archive)) then
			total = total + ix.spy.LogStoreCount(archive)
		end
	end

	return total
end

function ix.spy.GetReceiverDeviceDisplayName(bucket, deviceKey)
	if (!istable(bucket)) then
		return "Intercept #" .. tostring(deviceKey)
	end

	local alias = bucket.alias

	if (isstring(alias) and alias != "") then
		return alias
	end

	return bucket.name or ("Intercept #" .. tostring(deviceKey))
end

function ix.spy.GetNvsArchiveDisplayName(archive, archiveKey)
	if (!istable(archive)) then
		return "Archive #" .. tostring(archiveKey)
	end

	if (isstring(archive.name) and archive.name != "") then
		return archive.name
	end

	return "Archive #" .. tostring(archiveKey)
end

function ix.spy.BuildNvsArchiveList(archives)
	local list = {}

	for key, archive in pairs(archives or {}) do
		if (istable(archive)) then
			list[#list + 1] = {
				key = tostring(key),
				displayName = ix.spy.GetNvsArchiveDisplayName(archive, key),
				sourceLabel = archive.sourceLabel or "",
				count = ix.spy.LogStoreCount(archive),
				created = archive.created or 0,
			}
		end
	end

	table.sort(list, function(a, b)
		if (a.created == b.created) then
			return a.displayName < b.displayName
		end

		return a.created > b.created
	end)

	return list
end

function ix.spy.GetStorageItemLogDef(uniqueID)
	return ix.spy.STORAGE_LOG_ITEMS[uniqueID]
end

function ix.spy.CanExportLogsToItem(uniqueID)
	return ix.spy.STORAGE_EXPORT_ITEMS[uniqueID] == true
end

function ix.spy.GetItemLogSnapshot(item, sourceKey)
	if (!item) then
		return
	end

	if (item.uniqueID == "nvs_modul" and sourceKey) then
		local archives = item:GetData("archives", {})
		local archive = archives[tostring(sourceKey)]

		if (!istable(archive) or ix.spy.LogStoreCount(archive) == 0) then
			return
		end

		return {
			logs = ix.spy.LogStoreReadAll(archive),
			speakerNames = archive.speakerNames or {},
			label = archive.sourceLabel or "",
			sourceLabel = archive.sourceLabel or "",
		}
	end

	local def = ix.spy.GetStorageItemLogDef(item.uniqueID)

	if (!def) then
		return
	end

	local logs = ix.spy.LogStoreReadAll(ix.spy.GetItemLogStore(item, def.logKey))

	if (#logs == 0) then
		return
	end

	local label = isfunction(item.GetName) and item:GetName() or item.name

	if (def.labelKey) then
		local tapeLabel = item:GetData(def.labelKey, "")

		if (tapeLabel != "") then
			label = label .. " (" .. tapeLabel .. ")"
		end
	end

	return {
		logs = logs,
		speakerNames = item:GetData(def.speakerKey, {}),
		label = label,
		sourceLabel = label,
	}
end

function ix.spy.GetLogSnapshotFromSource(source, sourceKey)
	if (ix.spy.IsLogSourceReceiver(source)) then
		return ix.spy.GetReceiverLogSnapshot(source, sourceKey)
	end

	return ix.spy.GetItemLogSnapshot(source, sourceKey)
end

function ix.spy.BuildDefaultArchiveName(source, sourceKey)
	local snapshot = ix.spy.GetLogSnapshotFromSource(source, sourceKey)

	if (snapshot and snapshot.label and snapshot.label != "") then
		return snapshot.label
	end

	if (isfunction(source.GetName)) then
		return source:GetName()
	end

	return source.name or "Recording"
end

function ix.spy.FormatNvsStoragePercent(item)
	local maxArchives = ix.spy.GetNvsMaxArchives()
	local archiveCount = ix.spy.CountNvsArchives(item)
	local archivePct = maxArchives > 0 and math.floor((archiveCount / maxArchives) * 1000) / 10 or 0
	local totalLines = ix.spy.CountNvsTotalLines(item)
	local lineCap = ix.spy.GetNvsMaxLogEntries() * maxArchives
	local linePct = lineCap > 0 and math.min(100, math.floor((totalLines / lineCap) * 1000) / 10) or 0

	return archivePct, linePct, archiveCount, maxArchives, totalLines, lineCap
end

function ix.spy.GetNvsGatedTooltipLines(item, character)
	character = character or ix.spy.GetTooltipViewerCharacter(item)

	if (!item or !ix.spy.ViewerMeetsRequirement(character, "systems_storage")) then
		return {}
	end

	local linePct = select(2, ix.spy.FormatNvsStoragePercent(item))

	return {
		string.format("Storage: %.1f%%", linePct),
	}
end

function ix.spy.BuildNvsItemDescription(item)
	local lines = {
		item.description or "",
		"Experimental flash storage. Cannot record — only archives existing recordings.",
	}

	local archiveCount = ix.spy.CountNvsArchives(item)
	local totalLines = ix.spy.CountNvsTotalLines(item)
	local bytes = tonumber(item:GetData("nvsBytes", 0)) or 0
	local budget = ix.spy.LOG_BYTE_BUDGET

	lines[#lines + 1] = string.format("Archives: %d / %d", archiveCount, ix.spy.GetNvsMaxArchives())
	lines[#lines + 1] = string.format("Stored lines: %d", totalLines)
	-- unclamped on purpose; legacy modules over the cap should read >100%
	lines[#lines + 1] = string.format("Storage: %.1f / %.1f KB (%d%%)", bytes / 1024, budget / 1024, math.floor(bytes / budget * 100 + 0.5))

	return table.concat(lines, "\n")
end
