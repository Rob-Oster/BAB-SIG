function ix.spy.PlayerCanTranscribeToWriting(client, item)
	if (!IsValid(client) or !item or item.base != "base_writing") then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory or inventory:GetItemByID(item:GetID(), false) != item) then
		return false
	end

	local owner = item:GetData("owner", 0)

	if (owner == 0 or owner == character:GetID()) then
		return true
	end

	return client:IsStaff()
end

function ix.spy.PlayerCanTranscribeToStorage(client, item)
	if (!IsValid(client) or !item or !ix.spy.CanExportLogsToItem(item.uniqueID)) then
		return false
	end

	if (!ix.spy.PlayerOwnsInventoryItem(client, item)) then
		return false
	end

	if (item.uniqueID == "kas_band" and item:GetData("inLogger", false)) then
		return false
	end

	if (item.uniqueID == "nvs_modul" and ix.spy.CountNvsArchives(item) >= ix.spy.GetNvsMaxArchives()) then
		return false
	end

	return true
end

function ix.spy.PlayerCanTranscribeToTarget(client, item)
	if (!item) then
		return false
	end

	if (item.base == "base_writing") then
		return ix.spy.PlayerCanTranscribeToWriting(client, item)
	end

	return ix.spy.PlayerCanTranscribeToStorage(client, item)
end

function ix.spy.ApplyTranscriptionToWriting(writingItem, text, entryTitle, character)
	if (!writingItem or writingItem.base != "base_writing") then
		return false
	end

	local writingPlugin = ix.plugin.Get("writing")
	local maxLength = writingPlugin and writingPlugin.maxLength or 512
	local pages = ix.spy.SplitTextForWritingPages(
		text,
		writingItem.maxPages or 1,
		maxLength,
		writingItem.startFromPage0 == true
	)

	writingItem:SetPages(pages, character)

	if (!ix.spy.WritingItemHasCustomTitle(writingItem)) then
		writingItem:SetTitle(writingItem, tostring(entryTitle or "Recording"))
	end

	return true
end

function ix.spy.ApplyTranscriptionToStorage(targetItem, logs, speakerNames, source, deviceKey, character)
	if (!targetItem or !ix.spy.CanExportLogsToItem(targetItem.uniqueID)) then
		return false, "Could not transcribe onto that device."
	end

	logs = ix.spy.CopyLogList(logs)
	speakerNames = speakerNames or {}

	if (#logs == 0) then
		return false, "There is nothing in that line range to transcribe."
	end

	if (targetItem.uniqueID == "nvs_modul") then
		local archiveName = ix.spy.ResolveTranscriptionTitle(source, nil, deviceKey)
		local ok, added, overflow = ix.spy.AppendLogsToStorageItem(targetItem, logs, speakerNames, archiveName)

		if (!ok) then
			return false, "Could not create a new archive on that module."
		end

		return true, string.format("Recording transcribed into archive \"%s\" (%d lines).", archiveName, added)
	end

	local ok, added, overflow = ix.spy.AppendLogsToStorageItem(targetItem, logs, speakerNames)

	if (!ok) then
		return false, "Could not transcribe onto that device."
	end

	local message = string.format("Recording transcribed onto %s (%d lines).", isfunction(targetItem.GetName) and targetItem:GetName() or targetItem.name, added)

	if (overflow > 0) then
		message = message .. string.format(" %d line(s) could not fit.", overflow)
	end

	return true, message
end

function ix.spy.BeginTranscribeRecording(client, source, deviceKey, targetItemID, startLine, endLine)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character or !source) then
		return
	end

	targetItemID = tonumber(targetItemID)

	if (!targetItemID) then
		return
	end

	local targetItem = ix.item.instances[targetItemID]

	if (isfunction(source.GetID) and source:GetID() == targetItemID) then
		client:Notify("You cannot transcribe a recording onto itself.")

		return
	end

	if (!targetItem or !ix.spy.PlayerCanTranscribeToTarget(client, targetItem)) then
		client:Notify("That destination is no longer available.")

		return
	end

	if (targetItem.base == "base_writing" and !ix.spy.PlayerHasTranscribeWritingTool(client)) then
		client:Notify("You need a pen or pencil in your inventory or bags to transcribe a recording.")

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

	if (!ix.spy.PlayerCanAccessLogSource(client, source)) then
		client:Notify("Those recordings are no longer available.")

		return
	end

	local logs, storage, devices, storageKey = ix.spy.GetLogsFromStorage(source, deviceKey)

	if (!logs or !storage) then
		client:Notify("Those recordings are no longer available.")

		return
	end

	if (#logs == 0) then
		client:Notify("There is nothing in this recording to transcribe.")

		return
	end

	local selectedLogs = ix.spy.SliceLogsForTranscribe(logs, startLine, endLine)

	if (#selectedLogs == 0) then
		client:Notify("That line range is invalid.")

		return
	end

	local duration = ix.spy.ComputeTranscribeDuration(selectedLogs)

	if (duration <= 0) then
		client:Notify("There is nothing in that line range to transcribe.")

		return
	end

	local actionText = targetItem.base == "base_writing"
		and "Transcribing recording to paper..."
		or "Transcribing recording to device..."

	ix.spy.BeginTimedReviewAction(client, actionText, duration, "review", function()
		if (!IsValid(client) or !ix.spy.PlayerCanAccessLogSource(client, source)) then
			return
		end

		if (!ix.spy.PlayerCanTranscribeToTarget(client, targetItem)) then
			client:Notify("That destination is no longer available.")

			return
		end

		if (targetItem.base == "base_writing" and !ix.spy.PlayerHasTranscribeWritingTool(client)) then
			client:Notify("You need a pen or pencil in your inventory or bags to transcribe a recording.")

			return
		end

		local freshLogs, freshStorage, _, freshKey = ix.spy.GetLogsFromStorage(source, deviceKey)

		if (!freshLogs or !freshStorage or #freshLogs == 0) then
			client:Notify("Those recordings are no longer available.")

			return
		end

		local rangeLogs = ix.spy.SliceLogsForTranscribe(freshLogs, startLine, endLine)

		if (#rangeLogs == 0) then
			client:Notify("That line range is no longer available.")

			return
		end

		local speakerNames = ix.spy.GetSpeakerNamesTable(freshStorage)
		local heading = ix.spy.ResolveTranscriptionHeading(source, freshStorage)
		local title = ix.spy.ResolveTranscriptionTitle(source, freshStorage, freshKey or deviceKey)

		if (targetItem.base == "base_writing") then
			local text = ix.spy.BuildLogDisplayText(
				rangeLogs,
				speakerNames,
				heading,
				character
			)

			if (ix.spy.ApplyTranscriptionToWriting(targetItem, text, title, character)) then
				client:Notify("Recording transcribed onto " .. targetItem:GetName() .. ".")
				ix.spy.LogSpy(client, "transcribe_recording",
					ix.spy.FormatSpyLogSourceRef(source, deviceKey),
					"writing", targetItem:GetID(),
					"lines", #rangeLogs,
					"from", startLine or 1,
					"to", endLine or #rangeLogs)
			else
				client:Notify("Could not transcribe onto that writing item.")
			end

			return
		end

		local ok, message = ix.spy.ApplyTranscriptionToStorage(targetItem, rangeLogs, speakerNames, source, deviceKey, character)

		if (ok) then
			client:Notify(message)
			ix.spy.SyncInventoryItemSlot(targetItem, client)
			ix.spy.LogSpy(client, "transcribe_recording",
				ix.spy.FormatSpyLogSourceRef(source, deviceKey),
				"target", targetItem.uniqueID,
				"id", targetItem:GetID(),
				"lines", #rangeLogs,
				"from", startLine or 1,
				"to", endLine or #rangeLogs)
		else
			client:Notify(message or "Could not transcribe onto that device.")
		end
	end)
end
