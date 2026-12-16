function ix.spy.SaveLogsToStorage(storage, logs, source, devices, deviceKey)
	if (ix.spy.IsLogSourceReceiver(source) and istable(storage) and devices and deviceKey) then
		if (storage.isRadioIntercept) then
			ix.spy.SaveRadioInterceptLogs(storage, logs)
		else
			ix.spy.LogStoreReplaceAll(storage, logs)
		end

		devices[deviceKey] = storage
		ix.spy.SetReceiverDevices(source, devices)
		ix.spy.SaveReceiverSource(source)

		return true
	end

	if (source.uniqueID == "nvs_modul" and istable(storage) and devices and deviceKey) then
		ix.spy.LogStoreReplaceAll(storage, logs, true)
		devices[deviceKey] = storage
		ix.spy.SetItemDataNoEntity(source, "archives", devices)

		return true
	end

	if (storage and storage.SetData) then
		local logKey = source.uniqueID == "kas_band" and "entries" or "logs"
		local store = ix.spy.GetItemLogStore(storage, logKey)

		ix.spy.LogStoreReplaceAll(store, logs)
		ix.spy.SetItemLogStore(storage, store, logKey)

		return true
	end

	return false
end

function ix.spy.ApplyLogNotate(entry, languageUid)
	if (!istable(entry) or !languageUid or languageUid == "") then
		return false
	end

	entry.languageNotated = true
	entry.notatedLanguageUid = languageUid
	entry.notatedLanguageName = ix.spy.GetLogLanguageShortName(languageUid)

	return true
end

function ix.spy.RunLogNotate(viewerChar, logs)
	local notated = 0

	for _, entry in ipairs(logs or {}) do
		if (!ix.spy.CanViewerNotateLogEntry(viewerChar, entry)) then
			continue
		end

		if (ix.spy.ApplyLogNotate(entry, entry.languageUid)) then
			notated = notated + 1
		end
	end

	return notated
end

function ix.spy.RunLogTranslate(viewerChar, logs)
	local defaultName = ix.spy.GetServerDefaultLanguageName()
	local translated = 0

	for _, entry in ipairs(logs or {}) do
		if (!ix.spy.CanViewerTranslateLogEntry(viewerChar, entry)) then
			continue
		end

		entry.translatedText = entry.text
		entry.translationLabel = defaultName

		if (!ix.spy.IsLogEntryNotated(entry)) then
			ix.spy.ApplyLogNotate(entry, entry.languageUid)
		end

		translated = translated + 1
	end

	return translated
end

function ix.spy.RunLogLanguageWork(viewerChar, logs)
	local notated = ix.spy.RunLogNotate(viewerChar, logs)
	local translated = ix.spy.RunLogTranslate(viewerChar, logs)

	return notated, translated
end

function ix.spy.BeginTranslateRecording(client, source, deviceKey)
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

	if (!ix.spy.LogsHaveLanguageWorkRemaining(logs)) then
		client:Notify("There are no foreign-language lines left to notate or translate in this file.")

		return
	end

	if (!ix.spy.LogsViewerCanLanguageWork(logs, character)) then
		client:Notify("You cannot notate or translate any remaining foreign lines in this file.")

		return
	end

	local duration = ix.spy.ComputeTranslateDuration(logs, character)

	if (duration <= 0) then
		client:Notify("You cannot notate or translate any remaining foreign lines in this file.")

		return
	end

	ix.spy.BeginTimedReviewAction(client, "Translating and notating file...", duration, "review", function()
		if (!IsValid(client) or !ix.spy.PlayerCanAccessLogSource(client, source)) then
			return
		end

		local freshLogs, freshStorage, freshDevices, freshKey = ix.spy.GetLogsFromStorage(source, deviceKey)

		if (!freshLogs or !freshStorage) then
			client:Notify("Those recordings are no longer available.")

			return
		end

		local notated, translated = ix.spy.RunLogLanguageWork(character, freshLogs)

		ix.spy.SaveLogsToStorage(freshStorage, freshLogs, source, freshDevices, freshKey)

		if (notated > 0 and translated > 0) then
			client:Notify(string.format(
				"Notated %d line(s) and translated %d line(s) to %s.",
				notated,
				translated,
				ix.spy.GetServerDefaultLanguageName()
			))
		elseif (notated > 0) then
			client:Notify(string.format("Notated %d line(s) with language labels.", notated))
		elseif (translated > 0) then
			client:Notify(string.format("Translated %d line(s) to %s.", translated, ix.spy.GetServerDefaultLanguageName()))
		else
			client:Notify("No foreign-language lines required notating or translating.")
		end

		ix.spy.LogSpy(client, "translate_recording",
			ix.spy.FormatSpyLogSourceRef(source, deviceKey),
			"notated", notated,
			"translated", translated)
		ix.spy.ReopenLogsForClient(client, source, deviceKey)
	end)
end
