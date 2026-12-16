local PLUGIN = PLUGIN

local function GetSpyItem(client, itemID, uniqueID)
	local item = ix.spy.GetItemInstance(itemID)

	if (!item or (uniqueID and item.uniqueID != uniqueID) or !ix.spy.PlayerCanAccessItem(client, item)) then
		return
	end

	return item
end

local function GetSpyReceiver(client, receiverID, silent)
	receiverID = tostring(receiverID or "")

	if (receiverID == "") then
		if (IsValid(client) and !silent) then
			client:Notify("That receiver is no longer available.")
		end

		return
	end

	local receiver = ix.spy.GetReceiverByID(receiverID)

	if (!ix.spy.IsSpyReceiver(receiver)) then
		if (IsValid(client) and !silent) then
			client:Notify("That receiver is no longer available.")
		end

		return
	end

	if (!ix.spy.PlayerCanAccessReceiver(client, receiver)) then
		if (IsValid(client) and !silent) then
			client:Notify("You are too far from the receiver.")
		end

		return
	end

	return receiver
end

function PLUGIN:PostLoadData()
	timer.Simple(1, function()
		ix.spy.RestoreAllRecordingListeners()

		if (ix.spy.ReconcileAllParasiteHosts) then
			ix.spy.ReconcileAllParasiteHosts()
		end

		if (ix.spy.RestoreAllAdheredItemEntities) then
			ix.spy.RestoreAllAdheredItemEntities()
		end
	end)
end

function PLUGIN:OnSavedItemLoaded(items)
	for _, item in ipairs(items or {}) do
		if (!item) then
			continue
		end

		if (item.uniqueID == "kas_logger") then
			ix.spy.ReconcileLoggerTapeState(item)
		elseif (item.uniqueID == "kas_band") then
			ix.spy.ReconcileTapeInLoggerState(item)
		end

		if (item:GetData("adhered", false)
			and item:GetData("adhereMode", ix.spy.ADHERE_MODE_WORLD) == ix.spy.ADHERE_MODE_WORLD
			and ix.spy.ScheduleAdhereRestore) then
			local entity = IsValid(item.entity) and item.entity or ix.spy.FindItemEntity(item:GetID())

			if (IsValid(entity)) then
				item.entity = entity
				ix.spy.ScheduleAdhereRestore(entity, item)
			end
		end

		if (ix.spy.HostItemHasParasite and ix.spy.ReconcileParasiteHostState and ix.spy.HostItemHasParasite(item)) then
			ix.spy.ReconcileParasiteHostState(item)
		end

		ix.spy.RestoreRecordingListener(item)
	end
end

function PLUGIN:InitializedPlugins()
	ix.spy.InstallNetworkGuards()

	if (ix.spy.InstallChatSendDataCapture) then
		ix.spy.InstallChatSendDataCapture()
	end
end

function PLUGIN:InitPostEntity()
	ix.spy.InstallNetworkGuards()

	timer.Simple(5, function()
		ix.spy.RestoreAllRecordingListeners()
	end)
end

function PLUGIN:PrePlayerLoadedCharacter(client, character, currentChar)
	ix.spy.InstallNetworkGuards()
end

function PLUGIN:PlayerMessageSend(speaker, chatType, text, anonymous, receivers, rawText)
	if (IsValid(speaker) and ix.spy._listenerCaptureFromSend and ix.spy._listenerCaptureFromSend[speaker]) then
		ix.spy._listenerCaptureFromSend[speaker] = nil
		ix.spy.ConsumePendingChatData(speaker)

		return
	end

	local data = ix.spy.ConsumePendingChatData(speaker)

	ix.spy.ProcessChatCapture(speaker, chatType, text or rawText, anonymous, data)
end

function PLUGIN:CanPlayerInteractItem(client, action, item, data)
	local itemID = isnumber(item) and item or (istable(item) and item.id)

	if (!itemID) then
		return
	end

	local instance = ix.item.instances[itemID]

	if (instance and action == "DetachSpyDevice" and ix.spy.PrepareItemInventoryAction) then
		ix.spy.PrepareItemInventoryAction(instance)
	end
end

function PLUGIN:OnItemTransferred(item, curInv, inventory)
	if (!item) then
		return
	end

	timer.Simple(0, function()
		if (!item or !item.GetID) then
			return
		end

		if (item.spyPlacement) then
			ix.spy.SyncListenerState(item)
		end

		if (ix.spy.HostItemHasParasite(item)) then
			local device = ix.spy.GetParasiteDeviceItem(item)

			if (device) then
				ix.spy.SyncListenerState(device)
			end
		end
	end)
end

function PLUGIN:InventoryItemRemoved(inventory, item)
	if (!item or !item.spyPlacement) then
		return
	end

	ix.spy.SyncListenerState(item)
end

function PLUGIN:PlayerLoadedCharacter(client, character, currentChar)
	timer.Simple(1, function()
		if (!IsValid(client) or client:GetCharacter() != character) then
			return
		end

		ix.spy.LoadStowedTapesForCharacter(character, function()
			if (!IsValid(client) or client:GetCharacter() != character) then
				return
			end

			local function reconcileCharacter()
				if (!IsValid(client) or client:GetCharacter() != character) then
					return
				end

				ix.spy.ReconcileCharacterSpyItems(character, client)
			end

			if (ix.spy.LoadStowedParasiteDevicesForCharacter) then
				ix.spy.LoadStowedParasiteDevicesForCharacter(character, reconcileCharacter)
			else
				reconcileCharacter()
			end
		end)
	end)
end

function PLUGIN:PlayerDisconnected(client)
	if (!IsValid(client)) then
		return
	end

	ix.spy.ClearReviewActionState(client)

	if (ix.spy.CancelTapeCopy) then
		ix.spy.CancelTapeCopy(client, nil, true)
	end

	if (ix.spy._pendingChatData) then
		ix.spy._pendingChatData[client] = nil
	end

	if (ix.spy._listenerCaptureFromSend) then
		ix.spy._listenerCaptureFromSend[client] = nil
	end
end

local CLEARABLE_ITEM_LOGS = {
	gest_kabel = true,
	dkr12 = true,
}

netstream.Hook("ixSpySetFrequency", function(client, itemID, frequency)
	local item = GetSpyItem(client, itemID, "fst82")

	if (!item or !ix.spy.CanConfigureFst82Frequency(item, client)) then
		return
	end

	if (item:GetData("recording", false)) then
		client:Notify("Stop recording before changing frequency.")

		return
	end

	local oldFreq = ix.spy.NormalizeFrequency(item:GetData("frequency", ""))
	local newFreq = ix.spy.NormalizeFrequency(frequency)

	item:SetData("frequency", newFreq)
	client:Notify("Frequency set to " .. newFreq .. " MHz.")
	ix.spy.LogSpy(client, "set_frequency", ix.spy.FormatSpyItemRef(item), "from", oldFreq, "to", newFreq)
end)

netstream.Hook("ixSpySetReceiverFrequency", function(client, receiverID, frequency)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver or ix.spy.GetReceiverEnabled(receiver)) then
		if (receiver and ix.spy.GetReceiverEnabled(receiver)) then
			client:Notify("Disarm the receiver before changing frequency.")
		end

		return
	end

	local normalized = ix.spy.NormalizeFrequency(frequency)
	local oldFreq = ix.spy.NormalizeFrequency(
		ix.spy.IsSpyReceiverEntity(receiver) and receiver:GetFrequency() or receiver:GetData("frequency", "")
	)

	if (ix.spy.IsSpyReceiverEntity(receiver)) then
		receiver:SetFrequency(normalized)
	else
		receiver:SetData("frequency", normalized)
	end

	ix.spy.SaveReceiverSource(receiver)
	client:Notify("Receiver frequency set to " .. normalized .. " MHz.")
	ix.spy.LogSpy(client, "set_receiver_frequency", ix.spy.FormatSpyReceiverRef(receiver), "from", oldFreq, "to", normalized)
end)

netstream.Hook("ixSpySetReceiverArmed", function(client, receiverID, armed)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	local wasArmed = ix.spy.GetReceiverEnabled(receiver)
	local armed = tonumber(armed) == 1

	ix.spy.SetReceiverEnabled(receiver, armed)
	ix.spy.SaveReceiverSource(receiver)
	client:Notify(armed and "Receiver armed." or "Receiver disabled.")
	ix.spy.LogSpy(client, armed and "receiver_arm" or "receiver_disarm",
		ix.spy.FormatSpyReceiverRef(receiver),
		"was", wasArmed and 1 or 0)
end)

netstream.Hook("ixSpySetTransmitterArmed", function(client, receiverID, transmitterID, armed)
	local receiver = GetSpyReceiver(client, receiverID)
	local transmitter = ix.spy.GetItemInstance(transmitterID)

	if (!receiver or !transmitter or transmitter.uniqueID != "fst82") then
		if (IsValid(client)) then
			client:Notify("That transmitter is no longer available.")
		end

		return
	end

	if (!ix.spy.PlayerCanRemoteControlTransmitter(client, receiver, transmitter)) then
		client:Notify("You cannot remotely control that transmitter.")

		return
	end

	local state = tonumber(armed) == 1

	if (state and !ix.spy.CanRemotelyArmTransmitter(transmitter)) then
		client:Notify("That transmitter is no longer deployed or attached.")

		return
	end

	ix.spy.SetRecording(transmitter, client, state, {remote = true, receiver = receiver})
	ix.spy.OpenReceiverBrowserForClient(client, receiver)
end)

netstream.Hook("ixSpyClearReceiverIntercepts", function(client, receiverID)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver or ix.spy.GetReceiverEnabled(receiver)) then
		if (receiver and ix.spy.GetReceiverEnabled(receiver)) then
			client:Notify("Disarm the receiver before clearing intercepts.")
		end

		return
	end

	ix.spy.BeginDestroyRecord(client, "Deleting intercept records...", function(ply)
		local freshReceiver = GetSpyReceiver(ply, receiverID, true)

		if (!freshReceiver or ix.spy.GetReceiverEnabled(freshReceiver)) then
			return
		end

		ix.spy.ClearReceiverIntercepts(freshReceiver, ply)
	end)
end)

netstream.Hook("ixSpyClearItemLogs", function(client, itemID)
	local item = GetSpyItem(client, itemID)

	if (!item or !CLEARABLE_ITEM_LOGS[item.uniqueID]) then
		return
	end

	if (item:GetData("recording", false)) then
		client:Notify("Stop recording before clearing logs.")

		return
	end

	ix.spy.BeginDestroyRecord(client, "Clearing device logs...", function(ply)
		local freshItem = GetSpyItem(ply, itemID)

		if (!freshItem or !CLEARABLE_ITEM_LOGS[freshItem.uniqueID]) then
			return
		end

		if (freshItem:GetData("recording", false)) then
			return
		end

		freshItem:SetData("logs", {})
		freshItem:SetData("coldChunks", nil)
		freshItem:SetData("coldCount", nil)
		freshItem:SetData("speakerNames", {})
		ix.spy.SyncStoredCount(freshItem, {ply})
		ix.spy.SyncInventoryItemSlot(freshItem, ply)
		ply:Notify("Device logs cleared.")
		ix.spy.LogSpy(ply, "clear_logs", ix.spy.FormatSpyItemRef(freshItem))
	end)
end)

netstream.Hook("ixSpyEraseTape", function(client, itemID)
	local tape = GetSpyItem(client, itemID, "kas_band")

	if (!tape or tape:GetData("inLogger", false)) then
		return
	end

	ix.spy.BeginDestroyRecord(client, "Erasing cassette...", function(ply)
		local freshTape = GetSpyItem(ply, itemID, "kas_band")

		if (!freshTape or freshTape:GetData("inLogger", false)) then
			return
		end

		freshTape:SetData("entries", {})
		freshTape:SetData("coldChunks", nil)
		freshTape:SetData("coldCount", nil)
		freshTape:SetData("label", "")
		freshTape:SetData("speakerNames", {})
		ix.spy.SyncStoredCount(freshTape, {ply})
		ix.spy.SyncInventoryItemSlot(freshTape, ply)
		ply:Notify("Cassette erased.")
		ix.spy.LogSpy(ply, "erase_tape", "tape", freshTape:GetID())
	end)
end)

netstream.Hook("ixSpySetDeviceName", function(client, itemID, deviceName)
	local item = GetSpyItem(client, itemID, "fst82")

	if (!item or !ix.spy.CanConfigureFst82Device(item, client)) then
		return
	end

	deviceName = string.Trim(tostring(deviceName or "")):sub(1, 48)
	local oldName = item:GetData("deviceName", "")

	if (deviceName == "") then
		deviceName = string.format("FST-82 #%d", item:GetID())
	end

	item:SetData("deviceName", deviceName)
	client:Notify("Transmitter label set to \"" .. deviceName .. "\".")
	ix.spy.LogSpy(client, "set_device_label", ix.spy.FormatSpyItemRef(item), "from", oldName, "to", deviceName)
end)

netstream.Hook("ixSpyOpenReceiverBrowser", function(client, receiverID)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	ix.spy.OpenReceiverBrowserForClient(client, receiver)
end)

netstream.Hook("ixSpyOpenReceiverDevice", function(client, receiverID, deviceKey)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	ix.spy.OpenReceiverDeviceForClient(client, receiver, deviceKey)
end)

netstream.Hook("ixSpySetReceiverRadioLogMerged", function(client, receiverID, merged, deviceKey)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	local oldMerged = ix.spy.GetReceiverRadioLogMerged(receiver)
	local mergedState = tonumber(merged) == 1

	ix.spy.SetReceiverRadioLogMerged(receiver, mergedState)
	deviceKey = tostring(deviceKey or "")

	ix.spy.LogSpy(client, "set_radio_log_merged",
		ix.spy.FormatSpyReceiverRef(receiver),
		"from", oldMerged and 1 or 0,
		"to", mergedState and 1 or 0,
		"file", deviceKey != "" and deviceKey or nil)

	if (deviceKey != "") then
		ix.spy.OpenReceiverDeviceForClient(client, receiver, deviceKey)
	else
		ix.spy.OpenReceiverBrowserForClient(client, receiver)
	end
end)

netstream.Hook("ixSpySetReceiverDeviceAlias", function(client, receiverID, deviceKey, alias)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	ix.spy.SetReceiverDeviceAlias(receiver, deviceKey, alias, client)
end)

netstream.Hook("ixSpyClearReceiverDeviceLogs", function(client, receiverID, deviceKey)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	deviceKey = tostring(deviceKey or "")

	local bucket = select(1, ix.spy.GetReceiverDeviceBucket(ix.spy.GetReceiverDevices(receiver), deviceKey))

	if (!istable(bucket)) then
		return
	end

	ix.spy.BeginDestroyRecord(client, "Deleting intercept record...", function(ply)
		local freshReceiver = GetSpyReceiver(ply, receiverID, true)

		if (!freshReceiver) then
			return
		end

		ix.spy.ClearReceiverDeviceLogs(freshReceiver, deviceKey, ply)
	end)
end)

netstream.Hook("ixSpyClearReceiverDevice", function(client, receiverID, deviceKey)
	local receiver = GetSpyReceiver(client, receiverID)

	if (!receiver) then
		return
	end

	deviceKey = tostring(deviceKey or "")

	local bucket = select(1, ix.spy.GetReceiverDeviceBucket(ix.spy.GetReceiverDevices(receiver), deviceKey))

	if (!istable(bucket)) then
		return
	end

	ix.spy.BeginDestroyRecord(client, "Deleting intercept record...", function(ply)
		local freshReceiver = GetSpyReceiver(ply, receiverID, true)

		if (!freshReceiver) then
			return
		end

		ix.spy.ClearReceiverDevice(freshReceiver, deviceKey, ply)
	end)
end)

netstream.Hook("ixSpyIdentifySpeakers", function(client, itemID, deviceKey, receiverID)
	deviceKey = tostring(deviceKey or "")

	if (deviceKey == "") then
		deviceKey = nil
	end

	local source = select(1, ix.spy.ResolveLogSource(itemID, receiverID))

	if (!source) then
		client:Notify("Those recordings are no longer available.")

		return
	end

	if (ix.spy.IsLogSourceReceiver(source) and !deviceKey) then
		return
	end

	if (!ix.spy.IsLogSourceReceiver(source) and source.uniqueID == "nvs_modul" and !deviceKey) then
		return
	end

	ix.spy.BeginIdentifySpeakers(client, source, deviceKey)
end)

netstream.Hook("ixSpyTranslateRecording", function(client, itemID, deviceKey, receiverID)
	deviceKey = tostring(deviceKey or "")

	if (deviceKey == "") then
		deviceKey = nil
	end

	local source = select(1, ix.spy.ResolveLogSource(itemID, receiverID))

	if (!source) then
		client:Notify("Those recordings are no longer available.")

		return
	end

	if (ix.spy.IsLogSourceReceiver(source) and !deviceKey) then
		return
	end

	if (!ix.spy.IsLogSourceReceiver(source) and source.uniqueID == "nvs_modul" and !deviceKey) then
		return
	end

	ix.spy.BeginTranslateRecording(client, source, deviceKey)
end)

netstream.Hook("ixSpyTranscribeRecording", function(client, itemID, deviceKey, receiverID, targetItemID, startLine, endLine)
	deviceKey = tostring(deviceKey or "")

	if (deviceKey == "") then
		deviceKey = nil
	end

	local source = select(1, ix.spy.ResolveLogSource(itemID, receiverID))

	if (!source) then
		client:Notify("Those recordings are no longer available.")

		return
	end

	if (ix.spy.IsLogSourceReceiver(source) and !deviceKey) then
		return
	end

	if (!ix.spy.IsLogSourceReceiver(source) and source.uniqueID == "nvs_modul" and !deviceKey) then
		return
	end

	ix.spy.BeginTranscribeRecording(client, source, deviceKey, targetItemID, startLine, endLine)
end)

netstream.Hook("ixSpyRequestNvsImportMenu", function(client, nvsID, move)
	local nvsItem = GetSpyItem(client, nvsID, "nvs_modul")

	if (!nvsItem) then
		return
	end

	ix.spy.LogSpy(client, move and "open_nvs_import_move" or "open_nvs_import_copy", "nvs", nvsItem:GetID())
	netstream.Start(client, "ixSpyNvsImportMenu", nvsID, move == true, ix.spy.BuildNvsImportOptions(client, nvsID))
end)

netstream.Hook("ixSpyOpenNvsBrowser", function(client, itemID)
	local item = GetSpyItem(client, itemID, "nvs_modul")

	if (!item) then
		return
	end

	ix.spy.OpenNvsBrowserForClient(client, item)
end)

netstream.Hook("ixSpyOpenNvsArchive", function(client, itemID, archiveKey)
	local item = GetSpyItem(client, itemID, "nvs_modul")

	if (!item) then
		return
	end

	ix.spy.OpenNvsArchiveForClient(client, item, archiveKey)
end)

netstream.Hook("ixSpyNvsImport", function(client, nvsID, sourceID, sourceKey, move, archiveName, receiverID)
	ix.spy.HandleNvsImport(client, nvsID, sourceID, sourceKey, move, archiveName, receiverID)
end)

netstream.Hook("ixSpyNvsExport", function(client, nvsID, archiveKey, targetID, move)
	ix.spy.HandleNvsExport(client, nvsID, archiveKey, targetID, move)
end)

netstream.Hook("ixSpySetNvsArchiveName", function(client, itemID, archiveKey, name)
	local item = GetSpyItem(client, itemID, "nvs_modul")

	if (!item) then
		return
	end

	ix.spy.SetNvsArchiveName(item, archiveKey, name, client)
end)

netstream.Hook("ixSpyDeleteNvsArchive", function(client, itemID, archiveKey)
	local item = GetSpyItem(client, itemID, "nvs_modul")

	if (!item) then
		return
	end

	archiveKey = tostring(archiveKey or "")
	local archives = item:GetData("archives", {})

	if (!archives[archiveKey]) then
		return
	end

	ix.spy.BeginDestroyRecord(client, "Deleting archive record...", function(ply)
		local freshItem = GetSpyItem(ply, itemID, "nvs_modul")

		if (!freshItem) then
			return
		end

		ix.spy.DeleteNvsArchive(freshItem, archiveKey, ply)
	end)
end)

netstream.Hook("ixSpySetTapeLabel", function(client, tapeID, label)
	local tape = GetSpyItem(client, tapeID, "kas_band")

	if (!tape or tape:GetData("inLogger", false)) then
		return
	end

	label = string.Trim(tostring(label or "")):sub(1, 48)
	local oldLabel = tape:GetData("label", "")

	tape:SetData("label", label)
	ix.spy.SyncItemWorldEntity(tape)
	ix.spy.SyncInventoryItemSlot(tape, client)
	client:Notify(label != "" and ("Cassette label set to \"" .. label .. "\".") or "Cassette label cleared.")
	ix.spy.LogSpy(client, "set_tape_label", "tape", tape:GetID(), "from", oldLabel, "to", label)
end)

netstream.Hook("ixSpyInsertTape", function(client, loggerID, tapeID)
	local logger = GetSpyItem(client, loggerID, "kas_logger")
	local tape = GetSpyItem(client, tapeID, "kas_band")

	ix.spy.InsertTapeIntoLogger(client, logger, tape)
end)

netstream.Hook("ixSpyCancelTapeCopy", function(client)
	if (ix.spy.CancelTapeCopy) then
		ix.spy.CancelTapeCopy(client, "Tape copy cancelled.")
	end
end)

