ix.spy.listeners = ix.spy.listeners or {
	[ix.spy.PLACEMENT.PLANTED] = {},
	[ix.spy.PLACEMENT.WEARABLE] = {},
	[ix.spy.PLACEMENT.FLEXIBLE] = {},
}

function ix.spy.BuildLogEntry(speaker, chatType, text, anonymous, data)
	data = istable(data) and data or {}
	chatType = string.lower(tostring(chatType or ""))

	local languageUid, speechMode, skip = ix.spy.ParseLogLanguage(chatType)

	if (skip) then
		return
	end

	if (!languageUid and isstring(data.lang) and data.lang != "") then
		if (ix.spy.IsSignLanguageUid(data.lang)) then
			return
		end

		languageUid = data.lang
	end

	if (!languageUid and IsValid(speaker)) then
		local character = speaker:GetCharacter()

		if (character and character.GetDefaultSpeakLanguage) then
			local defaultLang = tostring(character:GetDefaultSpeakLanguage() or ""):Trim()

			if (defaultLang != "" and !ix.spy.IsSignLanguageUid(defaultLang)) then
				languageUid = defaultLang
			end
		end
	end

	if (ix.spy.IsRadioEavesdropChatType(chatType)) then
		speechMode = ix.spy.GetRadioEavesdropSpeechMode(chatType)
	end

	local storedChatType = chatType

	if (ix.spy.IsTunedRadioChatType(chatType)) then
		storedChatType = chatType
	elseif (ix.spy.IsRadioEavesdropChatType(chatType)) then
		storedChatType = chatType
	elseif (speechMode) then
		storedChatType = speechMode
	end

	local entry = {
		timeStamp = os.date("%H:%M:%S"),
		chatType = storedChatType,
		text = tostring(text or ""),
		anonymous = anonymous == true,
		languageUid = languageUid,
	}

	if (isstring(data.callsign) and data.callsign != "") then
		entry.speakerLabel = data.callsign
	elseif (anonymous) then
		entry.speakerLabel = L("someone")
		entry.speakerKind = "unknown"
	elseif (IsValid(speaker) and speaker:GetCharacter()) then
		local character = speaker:GetCharacter()
		local snapshot = ix.spy.BuildSpeakerSnapshot(character)

		entry.speakerCharID = character:GetID()
		entry.speakerLabel = ix.spy.GetRecordedSpeakerLabel(character, snapshot)
		entry.speakerKind = ix.spy.GetSpeakerKindFromSnapshot(snapshot)
	else
		entry.speakerLabel = "Unknown"
		entry.speakerKind = "unknown"
	end

	return entry
end

function ix.spy.GetListenerPlacement(item)
	if (!item or !item.spyPlacement) then
		return
	end

	return item.spyPlacement
end

function ix.spy.RegisterListener(item)
	local placement = ix.spy.GetListenerPlacement(item)

	if (!placement) then
		return
	end

	ix.spy.listeners[placement] = ix.spy.listeners[placement] or {}
	ix.spy.listeners[placement][item:GetID()] = true
end

function ix.spy.UnregisterListener(itemID)
	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	for _, bucket in pairs(ix.spy.listeners) do
		bucket[itemID] = nil
	end
end

function ix.spy.SyncListenerState(item)
	if (!item) then
		return
	end

	if (ix.spy.IsItemRecording(item) and ix.spy.ItemPlacementMatches(item, ix.spy.GetListenerPlacement(item))) then
		ix.spy.RegisterListener(item)
	else
		ix.spy.UnregisterListener(item:GetID())
	end
end

function ix.spy.RestoreRecordingListener(item)
	if (!item or !item.spyPlacement or !ix.spy.IsItemRecording(item)) then
		return
	end

	local itemID = item:GetID()

	timer.Simple(0, function()
		local current = ix.spy.GetItemInstance(itemID)

		if (!current or !ix.spy.IsItemRecording(current)) then
			return
		end

		ix.spy.SyncListenerState(current)
	end)
end

function ix.spy.RestoreAllRecordingListeners()
	for _, item in pairs(ix.item.instances) do
		ix.spy.RestoreRecordingListener(item)
	end
end

-- storage hit the byte budget: stop the recording and tell the owner
function ix.spy.HandleRecorderStorageFull(item)
	if (!item or !item:GetData("recording", false)) then
		return
	end

	ix.spy.SetRecording(item, nil, false)

	local owner = item.GetOwner and item:GetOwner() or nil

	if (IsValid(owner)) then
		owner:Notify(string.format("%s storage is full. Recording stopped.", item.name or "The device"))
	end
end

function ix.spy.AppendLocalLogs(item, entry)
	local store = ix.spy.GetItemLogStore(item, "logs")

	if (!ix.spy.LogStoreAppend(store, entry)) then
		ix.spy.HandleRecorderStorageFull(item)
		ix.spy.RestripWorldItem(item) -- GetItemLogStore restored the shadow; don't leave it heavy

		return
	end

	ix.spy.SetItemLogStore(item, store, "logs")
	ix.spy.SyncRecordingStoragePresentation(item)
end

function ix.spy.AppendTapeLogs(tapeID, entry)
	local tape = ix.spy.GetItemInstance(tapeID)

	if (!tape) then
		return
	end

	local loggerID = tape:GetData("inLogger", false) and ix.spy.NormalizeItemID(tape:GetData("loggerID")) or nil
	local logger = loggerID and ix.item.instances[loggerID] or nil
	local client = logger and logger:GetOwner() or tape:GetOwner()

	local store = ix.spy.GetItemLogStore(tape, "entries")

	if (!ix.spy.LogStoreAppend(store, entry)) then
		ix.spy.HandleRecorderStorageFull(logger or tape) -- the logger holds the recording flag
		ix.spy.RestripWorldItem(tape)

		return
	end

	ix.spy.SetItemLogStore(tape, store, "entries")

	ix.spy.SyncStoredCount(tape, IsValid(client) and {client} or nil)

	if (logger) then
		ix.spy.SyncLoggerTapeMeta(logger, IsValid(client) and {client} or nil)
		ix.spy.SyncLoggerInventorySlot(logger, client)
	elseif (IsValid(client)) then
		ix.spy.SyncInventoryItemSlot(tape, client)
	end
end

function ix.spy.SyncInventoryItemSlot(item, client)
	if (!item or !item.invID or item.invID <= 0 or !item.gridX or !item.gridY) then
		return
	end

	local inventory = ix.item.inventories[item.invID]

	if (inventory and inventory.SendSlot and IsValid(client)) then
		inventory:SendSlot(item.gridX, item.gridY, item)
	end
end

function ix.spy.SyncStoredCount(item, receivers)
	if (!item or !item.SetData) then
		return
	end

	local count = ix.spy.ComputeItemStoredCount(item)

	if (item:GetData("storedCount", -1) == count) then
		return
	end

	-- noSave: derived value, recomputed server-side on demand — saving it re-writes the whole
	-- row per captured line. noCheckEntity: never push full item.data onto a world entity.
	item:SetData("storedCount", count, receivers, true, true)
end

function ix.spy.SyncLoggerTapeMeta(logger, receivers)
	if (!logger or logger.uniqueID != "kas_logger") then
		return
	end

	local tape = ix.spy.GetLoggerTape(logger)
	local count = tape and ix.spy.ComputeItemStoredCount(tape) or 0
	local label = tape and tape:GetData("label", "") or ""

	if (logger:GetData("tapeStoredCount", -1) != count) then
		logger:SetData("tapeStoredCount", count, receivers, true, true)
	end

	if (logger:GetData("tapeLabel", "") != label) then
		logger:SetData("tapeLabel", label, receivers, true, true)
	end
end

function ix.spy.SyncRecordingStoragePresentation(item, client)
	if (!item) then
		return
	end

	local receivers = IsValid(client) and {client} or nil

	if (item.uniqueID == "kas_logger") then
		ix.spy.SyncLoggerTapeMeta(item, receivers)
		ix.spy.SyncLoggerInventorySlot(item, client)

		return
	end

	if (ix.spy.GetItemLogDataKey(item.uniqueID)) then
		ix.spy.SyncStoredCount(item, receivers)
		ix.spy.SyncInventoryItemSlot(item, client)
	end
end

function ix.spy.LoadItemInstanceFromDB(itemID, callback)
	itemID = tonumber(itemID)

	if (!itemID) then
		if (callback) then
			callback(nil)
		end

		return
	end

	local existing = ix.item.instances[itemID]

	if (existing) then
		if (callback) then
			callback(existing)
		end

		return
	end

	local query = mysql:Select("ix_items")
		query:Select("unique_id")
		query:Select("data")
		query:Select("inventory_id")
		query:Select("x")
		query:Select("y")
		query:Where("item_id", itemID)
		query:Callback(function(result)
			if (!istable(result) or !result[1]) then
				if (callback) then
					callback(nil)
				end

				return
			end

			local row = result[1]
			local uniqueID = row.unique_id
			local item = ix.item.New(uniqueID, itemID)

			if (!item) then
				if (callback) then
					callback(nil)
				end

				return
			end

			item.data = util.JSONToTable(row.data or "[]") or {}
			item.invID = tonumber(row.inventory_id) or 0
			item.gridX = tonumber(row.x) or nil
			item.gridY = tonumber(row.y) or nil

			-- run the load hook Helix would have run: compacts/freezes legacy raw stores so
			-- the byte budget measures them compressed, not at raw size
			if (item.OnRestored) then
				item:OnRestored()
			end

			if (item.invID == 0) then
				ix.item.inventories[0] = ix.item.inventories[0] or {}
				ix.item.inventories[0][item:GetID()] = item
			end

			if (callback) then
				callback(item)
			end
		end)
	query:Execute()
end

function ix.spy.ForEachCharacterItem(character, callback)
	if (!character or !isfunction(callback)) then
		return
	end

	local inventories = character.GetInventory and character:GetInventory(true) or character.vars.inv

	if (!inventories) then
		return
	end

	for _, inventory in ipairs(inventories) do
		if (inventory and inventory.GetItems) then
			for _, item in pairs(inventory:GetItems()) do
				callback(item)
			end
		end
	end
end

function ix.spy.CollectLoggerTapeIDs(character)
	local tapeIDs = {}
	local seen = {}

	ix.spy.ForEachCharacterItem(character, function(item)
		if (item.uniqueID != "kas_logger") then
			return
		end

		local tapeID = ix.spy.NormalizeItemID(item:GetData("tapeID"))

		if (tapeID and !seen[tapeID]) then
			seen[tapeID] = true
			tapeIDs[#tapeIDs + 1] = tapeID
		end
	end)

	return tapeIDs
end

function ix.spy.LoadStowedTapesForCharacter(character, callback)
	local tapeIDs = ix.spy.CollectLoggerTapeIDs(character)
	local finished = false

	local function finish()
		if (finished) then
			return
		end

		finished = true

		if (callback) then
			callback()
		end
	end

	if (#tapeIDs == 0) then
		finish()

		return
	end

	local pending = #tapeIDs

	local function done()
		pending = pending - 1

		if (pending <= 0) then
			finish()
		end
	end

	-- Fallback: never let the join stall if a database callback is lost.
	timer.Simple(10, finish)

	for _, tapeID in ipairs(tapeIDs) do
		if (ix.item.instances[tapeID]) then
			done()
		else
			ix.spy.LoadItemInstanceFromDB(tapeID, function()
				done()
			end)
		end
	end
end

function ix.spy.SyncCharacterSpyPresentation(character, client)
	if (!character) then
		return
	end

	ix.spy.ForEachCharacterItem(character, function(item)
		if (item.uniqueID == "kas_logger") then
			ix.spy.SyncLoggerTapeMeta(item, IsValid(client) and {client} or nil)
			ix.spy.SyncLoggerInventorySlot(item, client)
		elseif (ix.spy.GetItemLogDataKey(item.uniqueID)) then
			ix.spy.SyncStoredCount(item, IsValid(client) and {client} or nil)
			ix.spy.SyncInventoryItemSlot(item, client)
		end
	end)
end

function ix.spy.ReconcileCharacterSpyItems(character, client, callback)
	callback = callback or function() end

	if (!character) then
		callback()

		return
	end

	local pending = 0

	local function done()
		pending = pending - 1

		if (pending <= 0) then
			ix.spy.SyncCharacterSpyPresentation(character, client)
			callback()
		end
	end

	ix.spy.ForEachCharacterItem(character, function(item)
		if (item.uniqueID == "kas_logger") then
			pending = pending + 1
			ix.spy.ReconcileLoggerTapeState(item, done)
		elseif (item.uniqueID == "kas_band") then
			pending = pending + 1
			ix.spy.ReconcileTapeInLoggerState(item, done)
		elseif (item.spyPlacement) then
			ix.spy.RestoreRecordingListener(item)
		elseif (ix.spy.HostItemHasParasite and ix.spy.HostItemHasParasite(item)) then
			pending = pending + 1
			ix.spy.ReconcileParasiteHostState(item, done)
		end
	end)

	if (pending == 0) then
		ix.spy.SyncCharacterSpyPresentation(character, client)
		callback()
	end
end

function ix.spy.SyncLoggerInventorySlot(logger, client)
	ix.spy.SyncInventoryItemSlot(logger, client)
end

function ix.spy.SyncItemWorldEntity(item)
	if (!item) then
		return
	end

	local entity = item.GetEntity and item:GetEntity() or nil

	if (!IsValid(entity)) then
		entity = ix.spy.FindItemEntity(item:GetID())
	end

	if (IsValid(entity) and entity.SetItem and entity.SetNetVar) then
		-- only sanctioned netvar push: strip first so the heavy keys never ride the entity.
		-- SetNetVar, NOT entity:SetItem — SetItem re-runs OnEntityCreated (kryp_08 would
		-- re-init stripped devices and recurse) and re-inits physics (unfreezes adhered items).
		if (ix.spy.StripWorldItemData) then
			ix.spy.StripWorldItemData(item)
		end

		-- Replace wholesale with light data only (do not merge into an old fat netvar).
		entity:SetNetVar("data", table.Copy(item.data or {}))
	end
end

function ix.spy.SyncLoggerWorldEntity(logger)
	if (!logger or logger.uniqueID != "kas_logger") then
		return
	end

	ix.spy.SyncItemWorldEntity(logger)
end

function ix.spy.ReconcileTapeLoggerLink(tape, logger)
	if (!tape or tape.uniqueID != "kas_band" or !logger or logger.uniqueID != "kas_logger") then
		return false
	end

	local tapeID = tape:GetID()
	local loggerTapeID = ix.spy.NormalizeItemID(logger:GetData("tapeID"))
	local loggerID = logger:GetID()

	if (tape:GetData("inLogger", false) and tape:GetData("loggerID") == loggerID and loggerTapeID == tapeID) then
		if (tape.invID and tape.invID > 0) then
			local inventory = ix.item.inventories[tape.invID]

			if (inventory) then
				inventory:Remove(tapeID, false, true, true)
			end

			tape.invID = 0
			tape.gridX = nil
			tape.gridY = nil

			local query = mysql:Update("ix_items")
				query:Update("inventory_id", 0)
				query:Update("x", 0)
				query:Update("y", 0)
				query:Where("item_id", tapeID)
			query:Execute()
		end

		return true
	end

	return false
end

function ix.spy.ReconcileLoggerTapeState(logger, callback)
	callback = callback or function() end

	if (!logger or logger.uniqueID != "kas_logger") then
		callback()

		return
	end

	local tapeID = ix.spy.NormalizeItemID(logger:GetData("tapeID"))

	if (!tapeID) then
		callback()

		return
	end

	local function continueWithTape(tape)
		if (!tape) then
			logger:SetData("tapeID", nil)
			callback()

			return
		end

		if (tape.uniqueID != "kas_band") then
			logger:SetData("tapeID", nil)
			callback()

			return
		end

		if (!ix.spy.ReconcileTapeLoggerLink(tape, logger)) then
			if (tape:GetData("inLogger", false) and tape:GetData("loggerID") != logger:GetID()) then
				local otherLogger = ix.item.instances[tape:GetData("loggerID")]

				if (otherLogger) then
					otherLogger:SetData("tapeID", nil)
				end

				tape:SetData("inLogger", false)
				tape:SetData("loggerID", nil)
			end

			ix.spy.StowTapeInLogger(tape, logger)
		end

		ix.spy.SyncLoggerTapeMeta(logger)
		ix.spy.SyncStoredCount(tape)
		callback()
	end

	local tape = ix.item.instances[tapeID]

	if (tape) then
		continueWithTape(tape)

		return
	end

	ix.spy.LoadItemInstanceFromDB(tapeID, continueWithTape)
end

function ix.spy.ReconcileTapeInLoggerState(tape, callback)
	callback = callback or function() end

	if (!tape or tape.uniqueID != "kas_band" or !tape:GetData("inLogger", false)) then
		callback()

		return
	end

	local loggerID = ix.spy.NormalizeItemID(tape:GetData("loggerID"))

	if (!loggerID) then
		tape:SetData("inLogger", false)
		callback()

		return
	end

	local function continueWithLogger(logger)
		if (!logger or logger.uniqueID != "kas_logger" or ix.spy.NormalizeItemID(logger:GetData("tapeID")) != tape:GetID()) then
			tape:SetData("inLogger", false)
			tape:SetData("loggerID", nil)
			callback()

			return
		end

		ix.spy.ReconcileTapeLoggerLink(tape, logger)
		ix.spy.SyncLoggerTapeMeta(logger)
		ix.spy.SyncStoredCount(tape)
		callback()
	end

	local logger = ix.item.instances[loggerID]

	if (logger) then
		continueWithLogger(logger)

		return
	end

	ix.spy.LoadItemInstanceFromDB(loggerID, continueWithLogger)
end

function ix.spy.StowTapeInLogger(tape, logger)
	if (!tape or !logger) then
		return false
	end

	local inventory = tape.invID and ix.item.inventories[tape.invID] or nil

	if (inventory) then
		inventory:Remove(tape:GetID(), false, true, true)
	end

	tape.invID = 0
	tape.gridX = nil
	tape.gridY = nil

	local query = mysql:Update("ix_items")
		query:Update("inventory_id", 0)
		query:Update("x", 0)
		query:Update("y", 0)
		query:Where("item_id", tape:GetID())
	query:Execute()

	tape:SetData("inLogger", true)
	tape:SetData("loggerID", logger:GetID())
	logger:SetData("tapeID", tape:GetID())
	ix.spy.SyncLoggerTapeMeta(logger)
	ix.spy.SyncStoredCount(tape)
	ix.spy.SyncLoggerWorldEntity(logger)

	return true
end

function ix.spy.ReleaseTapeFromLogger(client, logger, tape)
	if (!logger) then
		return false, "noLogger"
	end

	tape = tape or ix.spy.GetLoggerTape(logger)

	if (!tape) then
		logger:SetData("tapeID", nil)

		return false, "noTape"
	end

	local inventory

	if (logger.invID and logger.invID > 0) then
		inventory = ix.item.inventories[logger.invID]
	end

	if (!inventory and IsValid(client) and client:GetCharacter()) then
		inventory = client:GetCharacter():GetInventory()
	end

	if (inventory) then
		tape:SetData("inLogger", false)
		tape:SetData("loggerID", nil)
		logger:SetData("tapeID", nil)
		logger:SetData("tapeStoredCount", 0)
		logger:SetData("tapeLabel", "")

		-- let Helix pick the slot; passing bag x/y to main Add() clobbers occupied slots (no fit check).
		local added = inventory:Add(tape:GetID())

		if (added != false) then
			ix.spy.SyncLoggerWorldEntity(logger)

			return true
		end

		tape:SetData("inLogger", true)
		tape:SetData("loggerID", logger:GetID())
		logger:SetData("tapeID", tape:GetID())

		return false, "noFit"
	end

	if (IsValid(client)) then
		tape:SetData("inLogger", false)
		tape:SetData("loggerID", nil)
		logger:SetData("tapeID", nil)
		logger:SetData("tapeStoredCount", 0)
		logger:SetData("tapeLabel", "")
		tape:Spawn(client:GetItemDropPos(), angle_zero)
		ix.spy.SyncLoggerWorldEntity(logger)

		return true
	end

	return false, "noFit"
end

function ix.spy.InsertTapeIntoLogger(client, logger, tape)
	local ok, reason = ix.spy.CanInsertTapeIntoLogger(logger, tape, client)

	if (!ok) then
		if (IsValid(client) and reason) then
			client:Notify(reason)
		end

		return false
	end

	ix.spy.StowTapeInLogger(tape, logger)
	ix.spy.SyncLoggerInventorySlot(logger, client)

	if (IsValid(client)) then
		client:Notify("Cassette inserted.")
		ix.spy.LogSpy(client, "insert_tape", "logger", logger:GetID(), "tape", tape:GetID(), "label", tape:GetData("label", ""))
	end

	return true
end

function ix.spy.EjectTapeFromLogger(client, logger)
	if (!logger or logger.uniqueID != "kas_logger") then
		return false
	end

	if (IsValid(client) and !ix.spy.CanManageDevice(logger, client)) then
		client:Notify("You cannot use that recorder right now.")

		return false
	end

	if (!ix.spy.LoggerAllowsCassetteAccess(logger)) then
		if (IsValid(client)) then
			client:Notify("Pick up the recorder before ejecting the cassette.")
		end

		return false
	end

	if (logger:GetData("recording", false)) then
		if (IsValid(client)) then
			client:Notify("Stop recording before ejecting the cassette.")
		end

		return false
	end

	if (!ix.spy.LoggerTapeSlotFilled(logger)) then
		if (IsValid(client)) then
			client:Notify("No cassette is inserted.")
		end

		return false
	end

	local tape = ix.spy.GetLoggerTape(logger)
	local released, reason = ix.spy.ReleaseTapeFromLogger(client, logger, tape)

	if (!released) then
		if (IsValid(client)) then
			if (reason == "noFit") then
				client:Notify("You need inventory space to eject the cassette.")
			else
				client:Notify("Could not eject the cassette.")
			end
		end

		return false
	end

	ix.spy.SyncLoggerInventorySlot(logger, client)

	if (tape) then
		ix.spy.FreezeItemLogStore(tape, "entries")
		ix.spy.SyncInventoryItemSlot(tape, client)
	end

	if (IsValid(client)) then
		client:Notify("Cassette ejected.")
		ix.spy.LogSpy(client, "eject_tape", "logger", logger:GetID(), "tape", tape and tape:GetID() or 0)
	end

	if (ix.spy.CancelTapeCopyForLogger) then
		ix.spy.CancelTapeCopyForLogger(logger, "Tape copy cancelled because the cassette was ejected.")
	end

	return true
end

function ix.spy.TransmitToReceivers(sourceItem, entry)
	local sourceName = sourceItem:GetData("deviceName", string.format("FST-82 #%d", sourceItem:GetID()))
	local sourceFreq = ix.spy.NormalizeFrequency(sourceItem:GetData("frequency", "100.0"))
	local sourceKey = tostring(sourceItem:GetID())

	ix.spy.ForEachActiveReceiver(function(receiver)
		local receiverFreq = ix.spy.GetReceiverFrequency(receiver)

		if (ix.spy.FrequenciesMatch(sourceFreq, receiverFreq)) then
			ix.spy.AppendReceiverIntercept(receiver, sourceKey, sourceName, entry)
		end
	end)
end

function ix.spy.ProcessListenerCapture(item, speaker, chatType, text, anonymous, data)
	local listenPos = ix.spy.GetItemListenPosition(item)

	if (!listenPos or !ix.spy.CanPositionHearChat(listenPos, speaker, chatType)) then
		return
	end

	local entry = ix.spy.BuildLogEntry(speaker, chatType, text, anonymous, data)

	if (!entry) then
		return
	end

	if (item.uniqueID == "fst82") then
		ix.spy.TransmitToReceivers(item, entry)
		return
	end

	if (item.uniqueID == "kas_logger") then
		local tapeID = item:GetData("tapeID")

		if (tapeID) then
			ix.spy.AppendTapeLogs(tapeID, entry)
		end

		return
	end

	if (item.uniqueID == "dkr12" or item.uniqueID == "gest_kabel") then
		ix.spy.AppendLocalLogs(item, entry)
	end
end

function ix.spy.ProcessChatCapture(speaker, chatType, text, anonymous, data)
	data = istable(data) and data or {}
	chatType = string.lower(tostring(chatType or ""))

	if (ix.spy.IsTunedRadioChatType(chatType)) then
		return
	end

	if (!IsValid(speaker)) then
		return
	end

	if (ix.spy.IsRadioEavesdropChatType(chatType) and ix.spy.IsSignLanguageUid(data.lang)) then
		return
	end

	for _, bucket in pairs(ix.spy.listeners) do
		for itemID in pairs(bucket) do
			local item = ix.item.instances[itemID]

			if (item and ix.spy.IsItemRecording(item) and ix.spy.ItemPlacementMatches(item, ix.spy.GetListenerPlacement(item))) then
				ix.spy.ProcessListenerCapture(item, speaker, chatType, text, anonymous, data)
			else
				ix.spy.UnregisterListener(itemID)
			end
		end
	end
end

function ix.spy.ForEachActiveReceiver(callback)
	if (!isfunction(callback)) then
		return
	end

	for _, className in ipairs({ix.spy.RECEIVER_CLASS, ix.spy.RECEIVER_LEGACY_CLASS}) do
		for _, receiver in ipairs(ents.FindByClass(className)) do
			if (ix.spy.IsSpyReceiverEntity(receiver) and ix.spy.GetReceiverEnabled(receiver)) then
				callback(receiver)
			end
		end
	end

	for _, item in pairs(ix.item.instances) do
		if (ix.spy.IsSpyReceiverItem(item) and item:GetEnabled()) then
			callback(item)
		end
	end
end

function ix.spy.PruneReceiverDevices(receiver)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	local devices = ix.spy.NormalizeReceiverDevices(ix.spy.GetReceiverDevices(receiver))
	local receiverFreq = ix.spy.GetReceiverFrequency(receiver)
	local changed = false

	for key, bucket in pairs(devices) do
		if (!istable(bucket)) then
			devices[key] = nil
			changed = true
			continue
		end

		if (bucket.isRadioIntercept) then
			local count = ix.spy.CountRadioInterceptLogs(bucket)
			local activeOnFreq = ix.spy.FrequencyHasActiveRadios(bucket.frequency or string.sub(key, 7))

			if (count <= 0 and !activeOnFreq) then
				devices[key] = nil
				changed = true
			end
		else
			local transmitter = ix.spy.GetItemInstance(tonumber(key))

			if (!ix.spy.ShouldRetainFst82ReceiverEntry(bucket, transmitter, receiverFreq)) then
				devices[key] = nil
				changed = true
			end
		end
	end

	if (changed) then
		ix.spy.SetReceiverDevices(receiver, devices)
		ix.spy.SaveReceiverSource(receiver)
	elseif (ix.spy.RestripWorldItem) then
		ix.spy.RestripWorldItem(receiver) -- GetReceiverDevices restored the shadow on a no-op prune
	end
end

function ix.spy.BuildReceiverDeviceList(receiver)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return {}
	end

	ix.spy.PruneReceiverDevices(receiver)

	local devices = ix.spy.NormalizeReceiverDevices(ix.spy.GetReceiverDevices(receiver))
	local receiverFreq = ix.spy.GetReceiverFrequency(receiver)
	local seen = {}
	local list = {}

	local function pushFstDevice(key, bucket, transmitter)
		key = tostring(key)

		if (seen[key]) then
			return
		end

		if (!ix.spy.ShouldRetainFst82ReceiverEntry(bucket, transmitter, receiverFreq)) then
			return
		end

		local count = ix.spy.CountFst82ReceiverLogs(bucket)
		local transmitting = ix.spy.IsFst82Transmitting(transmitter)

		seen[key] = true
		bucket = bucket or {
			name = transmitter and transmitter:GetData("deviceName", string.format("FST-82 #%s", key)) or ("Intercept #" .. key),
			logs = {},
			lastSeen = 0,
		}

		-- metadata only; full logs in one netstream overflowed clients. viewer fetches per-device, chunked
		list[#list + 1] = {
			key = key,
			displayName = ix.spy.GetReceiverDeviceDisplayName(bucket, key),
			transmitterLabel = bucket.name or "",
			alias = bucket.alias or "",
			count = count,
			lastSeen = bucket.lastSeen or 0,
			active = transmitting,
			sourceItemID = tonumber(key),
			deviceKind = "fst82",
		}
	end

	local function pushRadioDevice(key, bucket, activeOnFreq)
		key = tostring(key)

		if (seen[key]) then
			return
		end

		bucket = istable(bucket) and bucket or nil
		local count = bucket and ix.spy.CountRadioInterceptLogs(bucket) or 0
		local active = activeOnFreq == true

		if (!active and count <= 0) then
			return
		end

		seen[key] = true
		bucket = bucket or ix.spy.EnsureRadioInterceptBucket({}, receiverFreq)

		list[#list + 1] = {
			key = key,
			displayName = ix.spy.GetReceiverDeviceDisplayName(bucket, key),
			transmitterLabel = bucket.name or "",
			alias = bucket.alias or "",
			count = count,
			lastSeen = bucket.lastSeen or 0,
			active = active,
			deviceKind = "radio",
			isRadioIntercept = true,
		}
	end

	for key, bucket in pairs(devices) do
		if (istable(bucket) and bucket.isRadioIntercept) then
			pushRadioDevice(key, bucket, ix.spy.FrequencyHasActiveRadios(bucket.frequency or receiverFreq))
		else
			pushFstDevice(key, bucket, ix.spy.GetItemInstance(tonumber(key)))
		end
	end

	for _, item in pairs(ix.item.instances) do
		if (item.uniqueID != "fst82") then
			continue
		end

		local freq = ix.spy.NormalizeFrequency(item:GetData("frequency", ""))

		if (!ix.spy.FrequenciesMatch(freq, receiverFreq)) then
			continue
		end

		local key = ix.spy.GetFst82ItemKey(item)

		if (!key or seen[key]) then
			continue
		end

		if (ix.spy.IsFst82RecordingOnFrequency(item, receiverFreq)) then
			pushFstDevice(key, devices[key], item)
		end
	end

	pushRadioDevice(ix.spy.GetRadioInterceptKey(receiverFreq), devices[ix.spy.GetRadioInterceptKey(receiverFreq)], ix.spy.FrequencyHasActiveRadios(receiverFreq))

	table.sort(list, function(a, b)
		if (a.lastSeen == b.lastSeen) then
			return a.displayName < b.displayName
		end

		return a.lastSeen > b.lastSeen
	end)

	return list
end

function ix.spy.OpenReceiverBrowserForClient(client, receiver)
	if (!IsValid(client) or !ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	local devices = ix.spy.BuildReceiverDeviceList(receiver)

	netstream.Start(client, "ixSpyViewLogs", {
		receiverID = ix.spy.GetReceiverID(receiver),
		title = "Intercept Index",
		mode = "receiver_browser",
		devices = ix.spy.SanitizeReceiverBrowserDevices(devices),
		radioLogMerged = ix.spy.GetReceiverRadioLogMerged(receiver),
	})

	ix.spy.LogSpy(client, "view_intercept_index", ix.spy.FormatSpyReceiverRef(receiver), "files", #devices)
end

function ix.spy.OpenReceiverDeviceForClient(client, receiver, deviceKey)
	if (!IsValid(client) or !ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	deviceKey = tostring(deviceKey or "")
	local devices = ix.spy.NormalizeReceiverDevices(ix.spy.GetReceiverDevices(receiver))
	local bucket, _, resolvedKey = ix.spy.GetReceiverDeviceBucket(devices, deviceKey)

	if (!istable(bucket)) then
		client:Notify("That intercept file no longer exists.")

		return
	end

	if (resolvedKey != deviceKey) then
		devices[resolvedKey] = bucket
		ix.spy.SetReceiverDevices(receiver, devices)
	end

	local payload = {
		receiverID = ix.spy.GetReceiverID(receiver),
		title = "Intercept File",
		mode = "receiver_file",
		deviceKey = resolvedKey,
		displayName = ix.spy.GetReceiverDeviceDisplayName(bucket, resolvedKey),
		transmitterLabel = bucket.name or "",
	}

	if (bucket.isRadioIntercept) then
		payload.isRadioIntercept = true
		payload.channels = bucket.channels or {}
		payload.speakerNames = ix.spy.MergeRadioInterceptSpeakerNames(bucket)
		payload.radioLogMerged = ix.spy.GetReceiverRadioLogMerged(receiver)
	else
		payload.logs = ix.spy.LogStoreReadAll(bucket)
		payload.speakerNames = bucket.speakerNames or {}
	end

	local lineCount = bucket.isRadioIntercept and ix.spy.CountRadioInterceptLogs(bucket) or ix.spy.LogStoreCount(bucket)
	ix.spy.LogSpy(client, "view_intercept_file",
		ix.spy.FormatSpyReceiverRef(receiver),
		"file", resolvedKey,
		"name", ix.spy.GetReceiverDeviceDisplayName(bucket, resolvedKey),
		"lines", lineCount)

	netstream.Start(client, "ixSpyViewLogs", payload)
end

function ix.spy.OpenLogsForClient(client, item)
	if (!IsValid(client) or !item) then
		return
	end

	local payload = {
		itemID = item:GetID(),
		title = isfunction(item.GetName) and item:GetName() or item.name,
		mode = "local",
		logs = ix.spy.LogStoreReadAll(ix.spy.GetItemLogStore(item, "logs")),
		speakerNames = item:GetData("speakerNames", {}),
	}

	if (item.uniqueID == "nvs_modul") then
		ix.spy.OpenNvsBrowserForClient(client, item)

		return
	elseif (item.uniqueID == "kas_band") then
		payload.mode = "tape"
		payload.logs = ix.spy.LogStoreReadAll(ix.spy.GetItemLogStore(item, "entries"))
		payload.label = item:GetData("label", "")
		payload.speakerNames = item:GetData("speakerNames", {})
	end

	local lineCount = #(payload.logs or {})
	ix.spy.LogSpy(client, "view_logs", ix.spy.FormatSpyItemRef(item), "mode", payload.mode, "lines", lineCount)

	netstream.Start(client, "ixSpyViewLogs", payload)
end

function ix.spy.SetRecording(item, client, state, logContext)
	state = state == true

	if (item.uniqueID == "kas_logger" and state and !ix.spy.LoggerTapeSlotFilled(item)) then
		if (IsValid(client)) then
			client:Notify("Insert a KAS-Band cassette before recording.")
		end

		return false
	end

	item:SetData("recording", state, nil, nil, true)
	ix.spy.SyncItemWorldEntity(item) -- refresh a dropped device's netvar (stripped) with the new state
	ix.spy.SyncListenerState(item)

	if (IsValid(client)) then
		client:Notify(state and "Recording started." or "Recording stopped.")

		if (logContext and logContext.remote and logContext.receiver) then
			ix.spy.LogSpy(client, state and "recording_start" or "recording_stop",
				ix.spy.FormatSpyItemRef(item),
				"remote", 1,
				"receiver", ix.spy.GetReceiverID(logContext.receiver))
		else
			ix.spy.LogSpy(client, state and "recording_start" or "recording_stop", ix.spy.FormatSpyItemRef(item))
		end
	end

	return true
end
