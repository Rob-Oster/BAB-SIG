function ix.spy.GetSpeakerNamesTable(storage)
	if (istable(storage) and storage.isRadioIntercept) then
		return ix.spy.MergeRadioInterceptSpeakerNames(storage)
	end

	if (istable(storage) and storage.logs != nil) then
		return ix.spy.NormalizeSpeakerNames(storage.speakerNames)
	end

	if (storage and storage.GetData) then
		return ix.spy.NormalizeSpeakerNames(storage:GetData("speakerNames", {}))
	end

	return {}
end

function ix.spy.GetLogsFromStorage(source, deviceKey)
	if (!source) then
		return
	end

	if (ix.spy.IsLogSourceReceiver(source)) then
		if (!deviceKey) then
			return
		end

		local devices = ix.spy.NormalizeReceiverDevices(source:GetDevices())
		local bucket = select(1, ix.spy.GetReceiverDeviceBucket(devices, deviceKey))

		if (!istable(bucket)) then
			return
		end

		deviceKey = select(3, ix.spy.GetReceiverDeviceBucket(devices, deviceKey))

		if (bucket.isRadioIntercept) then
			return ix.spy.FlattenRadioInterceptLogs(bucket), bucket, devices, deviceKey
		end

		return ix.spy.LogStoreReadAll(bucket), bucket, devices, deviceKey
	end

	if (source.uniqueID == "nvs_modul" and deviceKey) then
		local archives = source:GetData("archives", {})
		local archive = archives[tostring(deviceKey)]

		if (!istable(archive)) then
			return
		end

		return ix.spy.LogStoreReadAll(archive), archive, archives, tostring(deviceKey)
	end

	if (source.uniqueID == "kas_band") then
		return ix.spy.LogStoreReadAll(ix.spy.GetItemLogStore(source, "entries")), source
	end

	return ix.spy.LogStoreReadAll(ix.spy.GetItemLogStore(source, "logs")), source
end

function ix.spy.SaveSpeakerNamesToStorage(storage, speakerNames, source, devices, deviceKey)
	speakerNames = istable(speakerNames) and speakerNames or {}

	if (ix.spy.IsLogSourceReceiver(source) and istable(storage) and devices and deviceKey) then
		storage.speakerNames = speakerNames
		devices[deviceKey] = storage
		ix.spy.SetReceiverDevices(source, devices)
		ix.spy.SaveReceiverSource(source)

		return true
	end

	if (source.uniqueID == "nvs_modul" and istable(storage) and devices and deviceKey) then
		storage.speakerNames = speakerNames
		devices[deviceKey] = storage
		ix.spy.SetItemDataNoEntity(source, "archives", devices)

		return true
	end

	if (storage and storage.SetData) then
		ix.spy.SetItemDataNoEntity(storage, "speakerNames", speakerNames)

		return true
	end

	return false
end

function ix.spy.DoesViewerRecognizeCharID(viewerChar, speakerCharID, speakerRow)
	if (!viewerChar or !speakerCharID) then
		return false
	end

	speakerCharID = tonumber(speakerCharID)
	local replikaSpeaker = ix.spy.IsReplikaSpeakerCharID(speakerCharID, speakerRow)

	if (viewerChar:GetID() == speakerCharID) then
		return true
	end

	local recognized = viewerChar:GetData("rgn", "")

	if (recognized != "" and recognized:find("," .. speakerCharID .. ",", 1, true)) then
		return true
	end

	local loaded = ix.char.loaded[speakerCharID]

	if (loaded) then
		local recogPlugin = ix.plugin.Get("recognition")

		if (recogPlugin and recogPlugin.IsCharacterRecognized) then
			return recogPlugin:IsCharacterRecognized(viewerChar, speakerCharID) == true
		end

		if (!replikaSpeaker) then
			local faction = ix.faction.indices[loaded:GetFaction()]

			if (faction and faction.isGloballyRecognized) then
				return true
			end
		end
	end

	if (!replikaSpeaker) then
		local factionUID = speakerRow and speakerRow.faction

		if (isstring(factionUID) and factionUID != "") then
			for _, faction in ipairs(ix.faction.indices) do
				if (faction.uniqueID == factionUID and faction.isGloballyRecognized) then
					return true
				end
			end
		end
	end

	if (hook.Run("IsCharacterRecognized", viewerChar, speakerCharID) == true) then
		return true
	end

	return false
end

function ix.spy.FetchCharacterRows(charIDs, callback)
	charIDs = charIDs or {}

	if (#charIDs == 0) then
		callback({})

		return
	end

	local query = mysql:Select("ix_characters")
		query:Select("id")
		query:Select("name")
		query:Select("faction")
		query:Select("class")
		query:Select("model")
		query:WhereIn("id", charIDs)
		query:Callback(function(result)
			local rows = {}

			if (istable(result)) then
				for _, row in ipairs(result) do
					local id = tonumber(row.id)

					if (id) then
						rows[id] = row
					end
				end
			end

			callback(rows)
		end)
	query:Execute()
end

function ix.spy.CollectSpeakerRows(charIDs)
	local rows = {}
	local pending = {}

	for _, speakerCharID in ipairs(charIDs) do
		local loaded = ix.char.loaded[speakerCharID]

		if (loaded) then
			local snapshot = ix.spy.BuildSpeakerSnapshot(loaded)

			rows[speakerCharID] = {
				id = speakerCharID,
				name = loaded:GetName(),
				faction = snapshot and snapshot.faction or nil,
				class = snapshot and snapshot.class or nil,
				model = snapshot and snapshot.model or nil,
			}
		else
			pending[#pending + 1] = speakerCharID
		end
	end

	return rows, pending
end

function ix.spy.RunSpeakerIdentification(viewerChar, logs, speakerNames, callback)
	speakerNames = istable(speakerNames) and table.Copy(speakerNames) or {}

	local uniqueIDs = {}
	local charIDList = {}

	for _, entry in ipairs(logs or {}) do
		local charID = entry.speakerCharID and tonumber(entry.speakerCharID)

		if (charID and !entry.anonymous and !uniqueIDs[charID]) then
			uniqueIDs[charID] = true
			charIDList[#charIDList + 1] = charID
		end
	end

	local function finish(rows)
		local identified = 0

		for charID in pairs(uniqueIDs) do
			local row = rows[charID]

			if (row and ix.spy.DoesViewerRecognizeCharID(viewerChar, charID, row)) then
				local name = tostring(row.name or ""):Trim()

				if (name != "") then
					speakerNames[tostring(charID)] = name
					identified = identified + 1
				end
			end
		end

		callback(speakerNames, identified)
	end

	local rows, pending = ix.spy.CollectSpeakerRows(charIDList)

	if (#pending == 0) then
		finish(rows)

		return
	end

	ix.spy.FetchCharacterRows(pending, function(fetched)
		for id, row in pairs(fetched) do
			rows[id] = row
		end

		finish(rows)
	end)
end

function ix.spy.BeginIdentifySpeakers(client, source, deviceKey)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character or !source) then
		return
	end

	local steamID = client:SteamID64()

	if (ix.spy.reviewBusy[steamID]) then
		client:Notify("You are already reviewing a recording.")

		return
	end

	if (ix.spy.deleteBusy[steamID]) then
		client:Notify("You are already deleting a recording.")

		return
	end

	local logs, storage = ix.spy.GetLogsFromStorage(source, deviceKey)

	if (!logs or !storage) then
		client:Notify("Those recordings are no longer available.")

		return
	end

	if (!ix.spy.LogsHaveIdentifiableSpeakers(logs, ix.spy.GetSpeakerNamesTable(storage))) then
		client:Notify("There are no speakers to identify in this recording.")

		return
	end

	local duration = ix.spy.ComputeIdentifyDuration(logs, ix.spy.GetSpeakerNamesTable(storage))

	if (duration <= 0) then
		client:Notify("There are no speakers to identify in this recording.")

		return
	end

	ix.spy.BeginTimedReviewAction(client, "Identifying and noting speakers...", duration, "review", function()
		if (!IsValid(client) or !ix.spy.PlayerCanAccessLogSource(client, source)) then
			return
		end

		local freshLogs, freshStorage, freshDevices, freshKey = ix.spy.GetLogsFromStorage(source, deviceKey)

		if (!freshLogs or !freshStorage) then
			client:Notify("Those recordings are no longer available.")

			return
		end

		local speakerNames = ix.spy.GetSpeakerNamesTable(freshStorage)

		ix.spy.RunSpeakerIdentification(character, freshLogs, speakerNames, function(updatedNames, count)
			if (!IsValid(client)) then
				return
			end

			ix.spy.SaveSpeakerNamesToStorage(freshStorage, updatedNames, source, freshDevices, freshKey)
			client:Notify(count > 0 and ("Identified " .. count .. " speaker(s) in the recording.") or "No speakers in this recording matched anyone you recognize.")
			ix.spy.LogSpy(client, "identify_speakers", ix.spy.FormatSpyLogSourceRef(source, deviceKey), "identified", count)
			ix.spy.ReopenLogsForClient(client, source, deviceKey)
		end)
	end)
end

function ix.spy.ReopenLogsForClient(client, source, deviceKey)
	if (!IsValid(client) or !source) then
		return
	end

	if (ix.spy.IsLogSourceReceiver(source) and deviceKey) then
		ix.spy.OpenReceiverDeviceForClient(client, source, deviceKey)

		return
	end

	if (source.uniqueID == "nvs_modul" and deviceKey) then
		ix.spy.OpenNvsArchiveForClient(client, source, deviceKey)

		return
	end

	ix.spy.OpenLogsForClient(client, source)
end
