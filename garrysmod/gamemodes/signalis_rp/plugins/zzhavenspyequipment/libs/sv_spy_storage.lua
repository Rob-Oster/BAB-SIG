function ix.spy.PlayerOwnsInventoryItem(client, item)
	if (!IsValid(client) or !item) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return false
	end

	return inventory:GetItemByID(item:GetID(), false) == item
end

function ix.spy.AllocateNvsArchiveKey(item)
	local nextID = math.max(tonumber(item:GetData("nextArchiveID", 1)) or 1, 1)

	item:SetData("nextArchiveID", nextID + 1)

	return tostring(nextID)
end

-- network the counts for tooltips; archives table is server-only so the client can't count it
function ix.spy.SyncNvsCounts(item, receivers)
	if (!item or item.uniqueID != "nvs_modul") then
		return
	end

	-- noSave: derived from archives and re-synced on load, no DB write needed
	ix.spy.SetItemDataNoEntity(item, "nvsArchives", ix.spy.CountNvsArchives(item), receivers, true)
	ix.spy.SetItemDataNoEntity(item, "nvsLines", ix.spy.CountNvsTotalLines(item), receivers, true)
	ix.spy.SetItemDataNoEntity(item, "nvsBytes", ix.spy.CountNvsStoredBytes(item), receivers, true)

	-- slot update so the tooltip rebuilds now; bare SetData refreshes data but not the drawn icon
	ix.spy.SyncInventoryItemSlot(item, item.GetOwner and item:GetOwner() or nil)
end

function ix.spy.CountNvsStoredBytes(item)
	local total = 0

	for _, archive in pairs(item:GetData("archives", {})) do
		if (istable(archive)) then
			total = total + ix.spy.LogStoreBytes(archive)
		end
	end

	return total
end

function ix.spy.ClearItemLogSnapshot(item, sourceKey)
	if (!item) then
		return false
	end

	if (item.uniqueID == "nvs_modul" and sourceKey) then
		local archives = item:GetData("archives", {})
		local archiveKey = tostring(sourceKey)

		if (!archives[archiveKey]) then
			return false
		end

		archives[archiveKey] = nil
		ix.spy.SetItemDataNoEntity(item, "archives", archives)
		ix.spy.SyncNvsCounts(item)

		return true
	end

	local def = ix.spy.GetStorageItemLogDef(item.uniqueID)

	if (!def) then
		return false
	end

	local store = ix.spy.GetItemLogStore(item, def.logKey)

	ix.spy.LogStoreClear(store)
	ix.spy.SetItemLogStore(item, store, def.logKey)
	ix.spy.SetItemDataNoEntity(item, def.speakerKey, {})

	return true
end

function ix.spy.ClearLogSnapshotFromSource(source, sourceKey)
	if (ix.spy.IsLogSourceReceiver(source)) then
		return ix.spy.ClearReceiverLogSnapshot(source, sourceKey)
	end

	return ix.spy.ClearItemLogSnapshot(source, sourceKey)
end

function ix.spy.ImportLogsToNvs(nvsItem, sourceItem, sourceKey, move, archiveName)
	if (!nvsItem or nvsItem.uniqueID != "nvs_modul" or !sourceItem) then
		return false, "Invalid storage module."
	end

	local snapshot = ix.spy.GetLogSnapshotFromSource(sourceItem, sourceKey)

	if (!snapshot or #(snapshot.logs or {}) == 0) then
		return false, "That source has no recordings to archive."
	end

	if (ix.spy.CountNvsArchives(nvsItem) >= ix.spy.GetNvsMaxArchives()) then
		return false, "This NVS-Modul is full. Delete an archive first."
	end

	local archives = nvsItem:GetData("archives", {})
	local archiveKey = ix.spy.AllocateNvsArchiveKey(nvsItem)
	local archive = {
		name = string.Trim(tostring(archiveName or "")):sub(1, 48),
		logs = ix.spy.CopyLogList(snapshot.logs),
		speakerNames = table.Copy(snapshot.speakerNames or {}),
		sourceLabel = snapshot.sourceLabel or snapshot.label or "",
		created = os.time(),
	}

	ix.spy.LogStoreFreeze(archive)

	if (ix.spy.CountNvsStoredBytes(nvsItem) + ix.spy.LogStoreBytes(archive) > ix.spy.LOG_BYTE_BUDGET) then
		return false, "This NVS-Modul's storage is full."
	end

	if (archive.name == "") then
		archive.name = ix.spy.BuildDefaultArchiveName(sourceItem, sourceKey)
	end

	archives[archiveKey] = archive
	ix.spy.SetItemDataNoEntity(nvsItem, "archives", archives)
	ix.spy.SyncNvsCounts(nvsItem)

	if (move) then
		ix.spy.ClearLogSnapshotFromSource(sourceItem, sourceKey)
	end

	return true, archiveKey, ix.spy.LogStoreCount(archive), 0
end

function ix.spy.AppendLogsToStorageItem(targetItem, logs, speakerNames, archiveName)
	if (!targetItem or !ix.spy.CanExportLogsToItem(targetItem.uniqueID)) then
		return false, 0, 0
	end

	logs = ix.spy.CopyLogList(logs)
	speakerNames = speakerNames or {}
	archiveName = string.Trim(tostring(archiveName or ""))

	if (#logs == 0) then
		return false, 0, 0
	end

	if (targetItem.uniqueID == "nvs_modul") then
		if (ix.spy.CountNvsArchives(targetItem) >= ix.spy.GetNvsMaxArchives()) then
			return false, 0, 0
		end

		local archiveKey = ix.spy.AllocateNvsArchiveKey(targetItem)
		local archives = targetItem:GetData("archives", {})
		local archive = {
			name = archiveName != "" and archiveName or "Imported Archive",
			logs = ix.spy.CopyLogList(logs),
			speakerNames = table.Copy(speakerNames),
			sourceLabel = archiveName != "" and archiveName or "Exported copy",
			created = os.time(),
		}

		ix.spy.LogStoreFreeze(archive)

		if (ix.spy.CountNvsStoredBytes(targetItem) + ix.spy.LogStoreBytes(archive) > ix.spy.LOG_BYTE_BUDGET) then
			return false, 0, 0
		end

		archives[archiveKey] = archive
		ix.spy.SetItemDataNoEntity(targetItem, "archives", archives)
		ix.spy.SyncNvsCounts(targetItem)

		return true, ix.spy.LogStoreCount(archive), 0
	end

	local def = ix.spy.GetStorageItemLogDef(targetItem.uniqueID)

	if (!def) then
		return false, 0, 0
	end

	local store = ix.spy.GetItemLogStore(targetItem, def.logKey)
	local before = ix.spy.LogStoreCount(store)

	for _, entry in ipairs(logs) do
		ix.spy.LogStoreAppend(store, table.Copy(entry))
	end

	ix.spy.SetItemLogStore(targetItem, store, def.logKey)

	local added = ix.spy.LogStoreCount(store) - before
	local overflow = math.max(0, #logs - added)
	ix.spy.SetItemDataNoEntity(targetItem, def.speakerKey, ix.spy.MergeSpeakerNames(targetItem:GetData(def.speakerKey, {}), speakerNames))
	ix.spy.SyncStoredCount(targetItem)

	return true, added, overflow
end

function ix.spy.ExportNvsArchive(nvsItem, archiveKey, targetItem, move)
	if (!nvsItem or nvsItem.uniqueID != "nvs_modul" or !targetItem) then
		return false, "Invalid export target."
	end

	archiveKey = tostring(archiveKey or "")
	local archives = nvsItem:GetData("archives", {})
	local archive = archives[archiveKey]

	if (!istable(archive) or ix.spy.LogStoreCount(archive) == 0) then
		return false, "That archive no longer exists."
	end

	if (targetItem:GetID() == nvsItem:GetID()) then
		local ok, newKey, count = ix.spy.ImportLogsToNvs(nvsItem, nvsItem, archiveKey, false, archive.name .. " (copy)")

		if (!ok) then
			return false, newKey or "Could not duplicate archive."
		end

		if (move) then
			ix.spy.ClearItemLogSnapshot(nvsItem, archiveKey)
		end

		return true, string.format("Duplicated %d line(s) into a new archive on this module.", count)
	end

	local ok, added, overflow = ix.spy.AppendLogsToStorageItem(targetItem, ix.spy.LogStoreReadAll(archive), archive.speakerNames)

	if (!ok) then
		return false, "Could not export to that device."
	end

	local message = string.format("Copied %d line(s) onto %s.", added, isfunction(targetItem.GetName) and targetItem:GetName() or targetItem.name)

	if (overflow > 0) then
		message = message .. string.format(" %d line(s) were dropped — the target is at capacity.", overflow)
	end

	if (move) then
		if ((overflow or 0) > 0) then
			-- not everything fit on the target; keep the source or the overflow lines are lost
			message = message .. " The archive was kept on this module because not everything fit."
		else
			ix.spy.ClearItemLogSnapshot(nvsItem, archiveKey)
			message = message .. " The archive was removed from the NVS-Modul."
		end
	end

	return true, message
end

function ix.spy.OpenNvsBrowserForClient(client, nvsItem)
	if (!IsValid(client) or !nvsItem or nvsItem.uniqueID != "nvs_modul") then
		return
	end

	netstream.Start(client, "ixSpyViewLogs", {
		itemID = nvsItem:GetID(),
		title = "NVS-Modul Archive Index",
		mode = "nvs_browser",
		archives = ix.spy.BuildNvsArchiveList(nvsItem:GetData("archives", {})),
	})

	ix.spy.LogSpy(client, "view_nvs_index", "nvs", nvsItem:GetID(), "archives", table.Count(nvsItem:GetData("archives", {})))
end

function ix.spy.OpenNvsArchiveForClient(client, nvsItem, archiveKey)
	if (!IsValid(client) or !nvsItem or nvsItem.uniqueID != "nvs_modul") then
		return
	end

	archiveKey = tostring(archiveKey or "")
	local archives = nvsItem:GetData("archives", {})
	local archive = archives[archiveKey]

	if (!istable(archive)) then
		client:Notify("That archive no longer exists.")

		return
	end

	netstream.Start(client, "ixSpyViewLogs", {
		itemID = nvsItem:GetID(),
		title = "NVS Archive",
		mode = "nvs_file",
		deviceKey = archiveKey,
		displayName = ix.spy.GetNvsArchiveDisplayName(archive, archiveKey),
		sourceLabel = archive.sourceLabel or "",
		logs = ix.spy.LogStoreReadAll(archive),
		speakerNames = archive.speakerNames or {},
	})

	ix.spy.LogSpy(client, "view_nvs_archive",
		"nvs", nvsItem:GetID(),
		"archive", archiveKey,
		"name", ix.spy.GetNvsArchiveDisplayName(archive, archiveKey),
		"lines", ix.spy.LogStoreCount(archive))
end

function ix.spy.SetNvsArchiveName(nvsItem, archiveKey, name, client)
	archiveKey = tostring(archiveKey or "")
	local archives = nvsItem:GetData("archives", {})
	local archive = archives[archiveKey]

	if (!istable(archive)) then
		return false
	end

	name = string.Trim(tostring(name or "")):sub(1, 48)
	local oldName = ix.spy.GetNvsArchiveDisplayName(archive, archiveKey)

	if (name == "") then
		archive.name = archive.sourceLabel != "" and archive.sourceLabel or ("Archive #" .. archiveKey)
	else
		archive.name = name
	end

	archives[archiveKey] = archive
	ix.spy.SetItemDataNoEntity(nvsItem, "archives", archives)

	if (IsValid(client)) then
		client:Notify("Archive renamed.")
		ix.spy.LogSpy(client, "rename_nvs_archive",
			"nvs", nvsItem:GetID(),
			"archive", archiveKey,
			"from", oldName,
			"to", ix.spy.GetNvsArchiveDisplayName(archive, archiveKey))
		ix.spy.OpenNvsBrowserForClient(client, nvsItem)
	end

	return true
end

function ix.spy.DeleteNvsArchive(nvsItem, archiveKey, client)
	archiveKey = tostring(archiveKey or "")
	local archives = nvsItem:GetData("archives", {})

	if (!archives[archiveKey]) then
		return false
	end

	local archive = archives[archiveKey]
	local archiveName = ix.spy.GetNvsArchiveDisplayName(archive, archiveKey)
	local lineCount = ix.spy.LogStoreCount(archive)

	archives[archiveKey] = nil
	ix.spy.SetItemDataNoEntity(nvsItem, "archives", archives)
	ix.spy.SyncNvsCounts(nvsItem)

	if (IsValid(client)) then
		client:Notify("Archive deleted.")
		ix.spy.LogSpy(client, "delete_nvs_archive",
			"nvs", nvsItem:GetID(),
			"archive", archiveKey,
			"name", archiveName,
			"lines", lineCount)
		ix.spy.OpenNvsBrowserForClient(client, nvsItem)
	end

	return true
end

function ix.spy.BuildNvsImportOptions(client, nvsID)
	local options = {}
	local nvsItem = ix.spy.GetItemInstance(nvsID)

	if (!nvsItem) then
		return options
	end

	for _, receiver in ipairs(ix.spy.GetReceiversNearClient(client)) do
		for key, bucket in pairs(ix.spy.GetReceiverDevices(receiver)) do
			if (!istable(bucket)) then
				continue
			end

			local count = bucket.isRadioIntercept and ix.spy.CountRadioInterceptLogs(bucket) or ix.spy.LogStoreCount(bucket)

			if (count > 0) then
				options[#options + 1] = {
					label = "KRYP A3: " .. ix.spy.GetReceiverDeviceDisplayName(bucket, key),
					sourceID = 0,
					sourceKey = tostring(key),
					receiverID = ix.spy.GetReceiverID(receiver),
				}
			end
		end
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	for _, item in pairs(inventory and inventory:GetItems() or {}) do
		if (item:GetID() == nvsID or item:GetData("recording", false)) then
			continue
		end

		if (ix.spy.IsSpyReceiverItem(item)) then
			for key, bucket in pairs(item:GetDevices()) do
				if (!istable(bucket)) then
					continue
				end

				local count = bucket.isRadioIntercept and ix.spy.CountRadioInterceptLogs(bucket) or ix.spy.LogStoreCount(bucket)

				if (count > 0) then
					options[#options + 1] = {
						label = "KRYP-08: " .. ix.spy.GetReceiverDeviceDisplayName(bucket, key),
						sourceID = 0,
						sourceKey = tostring(key),
						receiverID = item:GetReceiverID(),
					}
				end
			end

			continue
		end

		if (item.uniqueID == "nvs_modul") then
			for key, archive in pairs(item:GetData("archives", {})) do
				if (istable(archive) and ix.spy.LogStoreCount(archive) > 0) then
					options[#options + 1] = {
						label = item:GetName() .. ": " .. ix.spy.GetNvsArchiveDisplayName(archive, key),
						sourceID = item:GetID(),
						sourceKey = tostring(key),
						receiverID = "",
					}
				end
			end

			continue
		end

		if (ix.spy.GetStorageItemLogDef(item.uniqueID)) then
			if (item.uniqueID == "kas_band" and item:GetData("inLogger", false)) then
				continue
			end

			local snapshot = ix.spy.GetItemLogSnapshot(item)

			if (snapshot) then
				options[#options + 1] = {
					label = snapshot.label or item:GetName(),
					sourceID = item:GetID(),
					sourceKey = "",
					receiverID = "",
				}
			end
		end
	end

	return options
end

-- Bridge an item's top-level log (log/entries) + cold keys to one store table.
-- GetData/SetData keep these keys in the server shadow — never in networked item.data.
function ix.spy.GetItemLogStore(item, logKey)
	return {
		logs = item:GetData(logKey, {}),
		coldChunks = item:GetData("coldChunks"),
		coldCount = item:GetData("coldCount"),
	}
end

function ix.spy.SetItemLogStore(item, store, logKey)
	-- all noSave; a debounced merged save replaces one full-row write per captured line
	ix.spy.SetItemDataNoEntity(item, logKey, store.logs or {}, nil, true)
	ix.spy.SetItemDataNoEntity(item, "coldChunks", store.coldChunks, nil, true)
	ix.spy.SetItemDataNoEntity(item, "coldCount", store.coldCount, nil, true)
	ix.spy.QueueItemDataSave(item)

	if (IsValid(item.entity) and ix.spy.SyncItemWorldEntity) then
		ix.spy.SyncItemWorldEntity(item)
	end
end

-- Lossless fold of an oversized item log on load. Returns true if it changed.
function ix.spy.CompactItemLogStore(item, logKey)
	local store = ix.spy.GetItemLogStore(item, logKey)

	if (ix.spy.LogStoreCompact(store)) then
		ix.spy.SetItemLogStore(item, store, logKey)

		return true
	end

	return false
end

-- Compress every line into cold storage, emptying the live buffer. Returns true if it folded.
function ix.spy.FreezeItemLogStore(item, logKey)
	local store = ix.spy.GetItemLogStore(item, logKey)

	if (ix.spy.LogStoreFreeze(store)) then
		ix.spy.SetItemLogStore(item, store, logKey)

		return true
	end

	return false
end

function ix.spy.HandleNvsImport(client, nvsID, sourceID, sourceKey, move, archiveName, receiverID)
	local nvsItem = ix.spy.GetItemInstance(nvsID)
	local sourceItem
	receiverID = tostring(receiverID or "")

	if (!ix.spy.PlayerCanAccessItem(client, nvsItem) or !ix.spy.PlayerOwnsInventoryItem(client, nvsItem)) then
		return
	end

	if (receiverID != "") then
		sourceItem = ix.spy.GetReceiverByID(receiverID)

		if (!ix.spy.PlayerCanAccessReceiver(client, sourceItem)) then
			client:Notify("You no longer have access to that receiver.")

			return
		end
	else
		sourceItem = ix.spy.GetItemInstance(sourceID)

		if (!sourceItem or !ix.spy.PlayerCanAccessItem(client, sourceItem) or !ix.spy.PlayerOwnsInventoryItem(client, sourceItem)) then
			client:Notify("You no longer have access to that recording source.")

			return
		end

		if (sourceItem:GetData("recording", false)) then
			client:Notify("Stop recording before archiving from that device.")

			return
		end

		if (sourceItem.uniqueID == "kas_band" and sourceItem:GetData("inLogger", false)) then
			client:Notify("Eject the cassette from the KAS-Logger before archiving it.")

			return
		end
	end

	if (!sourceItem) then
		client:Notify("That recording source is no longer available.")

		return
	end

	local ok, result, count, dropped = ix.spy.ImportLogsToNvs(nvsItem, sourceItem, sourceKey, move == true, archiveName)

	if (!ok) then
		client:Notify(tostring(result or "Could not archive that recording."))

		return
	end

	local verb = move and "Moved" or "Copied"
	local message = string.format("%s %d line(s) into archive \"%s\".", verb, count or 0, ix.spy.GetNvsArchiveDisplayName(nvsItem:GetData("archives", {})[result], result))

	if (dropped and dropped > 0) then
		message = message .. string.format(" %d older line(s) were trimmed to fit archive capacity.", dropped)
	end

	client:Notify(message)
	ix.spy.LogSpy(client, move and "nvs_import_move" or "nvs_import_copy",
		"nvs", nvsItem:GetID(),
		"archive", result,
		"name", ix.spy.GetNvsArchiveDisplayName(nvsItem:GetData("archives", {})[result], result),
		"lines", count or 0,
		"source", receiverID != "" and ("receiver:" .. receiverID) or (sourceItem.uniqueID .. ":" .. sourceItem:GetID()),
		"sourceKey", tostring(sourceKey or ""))
	ix.spy.OpenNvsBrowserForClient(client, nvsItem)
end

function ix.spy.HandleNvsExport(client, nvsID, archiveKey, targetID, move)
	local nvsItem = ix.spy.GetItemInstance(nvsID)
	local targetItem = ix.spy.GetItemInstance(targetID)

	if (!ix.spy.PlayerCanAccessItem(client, nvsItem) or !ix.spy.PlayerOwnsInventoryItem(client, nvsItem)) then
		return
	end

	if (!targetItem or !ix.spy.PlayerCanAccessItem(client, targetItem) or !ix.spy.PlayerOwnsInventoryItem(client, targetItem)) then
		client:Notify("You no longer have access to that export target.")

		return
	end

	if (targetItem:GetData("recording", false)) then
		client:Notify("Stop recording on the target device before exporting.")

		return
	end

	local ok, message = ix.spy.ExportNvsArchive(nvsItem, archiveKey, targetItem, move == true)

	client:Notify(ok and message or tostring(message or "Export failed."))

	if (ok) then
		ix.spy.LogSpy(client, move and "nvs_export_move" or "nvs_export_copy",
			"nvs", nvsItem:GetID(),
			"archive", archiveKey,
			"target", targetItem.uniqueID,
			"targetID", targetItem:GetID())
		if (move) then
			ix.spy.OpenNvsBrowserForClient(client, nvsItem)
		else
			ix.spy.OpenNvsArchiveForClient(client, nvsItem, archiveKey)
		end
	end
end
