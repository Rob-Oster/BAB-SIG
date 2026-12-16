ix.spy.TAPE_COPY_TIMEOUT = 60
ix.spy.tapeCopyPending = ix.spy.tapeCopyPending or {}

function ix.spy.GetTapeCopyTimerName(client)
	if (!IsValid(client)) then
		return
	end

	return "ixSpyTapeCopy_" .. client:SteamID64()
end

function ix.spy.SyncTapeCopyState(client, active, loggerID)
	if (!IsValid(client)) then
		return
	end

	netstream.Start(client, "ixSpyTapeCopyState", active == true, tonumber(loggerID) or 0, ix.spy.TAPE_COPY_TIMEOUT)
end

function ix.spy.CancelTapeCopy(client, reason, silent)
	if (!IsValid(client)) then
		return
	end

	local steamID = client:SteamID64()

	if (!ix.spy.tapeCopyPending[steamID]) then
		return
	end

	timer.Remove(ix.spy.GetTapeCopyTimerName(client))
	ix.spy.tapeCopyPending[steamID] = nil
	ix.spy.SyncTapeCopyState(client, false)

	if (isstring(reason) and reason != "" and !silent) then
		client:Notify(reason)
	end
end

function ix.spy.CancelTapeCopyForLogger(logger, reason)
	if (!logger) then
		return
	end

	local loggerID = logger:GetID()

	for _, client in ipairs(player.GetAll()) do
		local pending = ix.spy.tapeCopyPending[client:SteamID64()]

		if (pending and pending.loggerID == loggerID) then
			ix.spy.CancelTapeCopy(client, reason)
		end
	end
end

function ix.spy.TapeIsEmpty(tape)
	if (!tape or tape.uniqueID != "kas_band") then
		return false
	end

	return ix.spy.ComputeItemStoredCount(tape) == 0
end

function ix.spy.CanBeginTapeCopy(client, logger)
	if (!IsValid(client) or !logger or logger.uniqueID != "kas_logger") then
		return false, "Invalid recorder."
	end

	if (!ix.spy.CanManageDevice(logger, client)) then
		return false, "You cannot use that recorder right now."
	end

	if (!ix.spy.LoggerAllowsCassetteAccess(logger)) then
		return false, "Pick up the recorder before copying a cassette."
	end

	if (logger:GetData("recording", false)) then
		return false, "Stop recording before copying a cassette."
	end

	local tape = ix.spy.GetLoggerTape(logger)

	if (!tape) then
		return false, "Insert a cassette before copying."
	end

	if (ix.spy.ComputeItemStoredCount(tape) == 0) then
		return false, "The inserted cassette has no recordings to copy."
	end

	return true, tape
end

function ix.spy.BeginTapeCopy(client, logger)
	local ok, tapeOrReason = ix.spy.CanBeginTapeCopy(client, logger)

	if (!ok) then
		client:Notify(tapeOrReason)

		return false
	end

	local tape = tapeOrReason
	local steamID = client:SteamID64()

	ix.spy.CancelTapeCopy(client, nil, true)

	ix.spy.tapeCopyPending[steamID] = {
		loggerID = logger:GetID(),
		sourceTapeID = tape:GetID(),
		expires = CurTime() + ix.spy.TAPE_COPY_TIMEOUT,
	}

	timer.Create(ix.spy.GetTapeCopyTimerName(client), ix.spy.TAPE_COPY_TIMEOUT, 1, function()
		if (IsValid(client)) then
			ix.spy.CancelTapeCopy(client, "Tape copy timed out.")
		end
	end)

	ix.spy.SyncTapeCopyState(client, true, logger:GetID())
	netstream.Start(client, "ixSpyTapeCopyStarted")
	client:Notify("Select an empty KAS-Band and choose Finish Copying Tape.")

	return true
end

function ix.spy.CanFinishTapeCopy(client, targetTape)
	if (!IsValid(client) or !targetTape or targetTape.uniqueID != "kas_band") then
		return false, "Invalid cassette."
	end

	local steamID = client:SteamID64()
	local pending = ix.spy.tapeCopyPending[steamID]

	if (!pending) then
		return false, "You are not copying a cassette."
	end

	if (pending.expires and pending.expires <= CurTime()) then
		ix.spy.CancelTapeCopy(client, nil, true)

		return false, "Tape copy timed out."
	end

	if (!ix.spy.PlayerOwnsInventoryItem(client, targetTape)) then
		return false, "That cassette is no longer available."
	end

	if (targetTape:GetData("inLogger", false)) then
		return false, "That cassette is inserted in a recorder."
	end

	if (!ix.spy.TapeIsEmpty(targetTape)) then
		return false, "That cassette is not empty."
	end

	local logger = ix.item.instances[pending.loggerID]

	if (!logger or logger.uniqueID != "kas_logger") then
		ix.spy.CancelTapeCopy(client, nil, true)

		return false, "The source recorder is no longer available."
	end

	if (!ix.spy.CanManageDevice(logger, client)) then
		ix.spy.CancelTapeCopy(client, "Tape copy cancelled.")

		return false, "You cannot use the source recorder anymore."
	end

	if (!ix.spy.LoggerAllowsCassetteAccess(logger)) then
		ix.spy.CancelTapeCopy(client, "Tape copy cancelled because the recorder was dropped.")

		return false, "The source recorder must stay in your inventory."
	end

	local sourceTape = ix.spy.GetLoggerTape(logger)

	if (!sourceTape or sourceTape:GetID() != pending.sourceTapeID) then
		ix.spy.CancelTapeCopy(client, "Tape copy cancelled because the source cassette changed.")

		return false, "The source cassette is no longer inserted."
	end

	if (ix.spy.ComputeItemStoredCount(sourceTape) == 0) then
		ix.spy.CancelTapeCopy(client, nil, true)

		return false, "The source cassette no longer has recordings."
	end

	return true, sourceTape
end

function ix.spy.FinishTapeCopy(client, targetTapeID)
	targetTapeID = tonumber(targetTapeID)

	if (!targetTapeID) then
		return
	end

	local targetTape = ix.item.instances[targetTapeID]
	local ok, sourceOrReason = ix.spy.CanFinishTapeCopy(client, targetTape)

	if (!ok) then
		client:Notify(sourceOrReason)

		return
	end

	local sourceTape = sourceOrReason
	local entries = ix.spy.CopyLogList(ix.spy.LogStoreReadAll(ix.spy.GetItemLogStore(sourceTape, "entries")))
	local speakerNames = table.Copy(sourceTape:GetData("speakerNames", {}) or {})
	local store = ix.spy.GetItemLogStore(targetTape, "entries")

	ix.spy.LogStoreReplaceAll(store, entries)
	ix.spy.SetItemLogStore(targetTape, store, "entries")
	targetTape:SetData("speakerNames", speakerNames)
	ix.spy.SyncStoredCount(targetTape, {client})

	ix.spy.SyncInventoryItemSlot(targetTape, client)
	ix.spy.CancelTapeCopy(client, nil, true)

	client:Notify(string.format("Cassette copied (%d lines).", #entries))
	ix.spy.LogSpy(client, "copy_tape",
		"source", sourceTape:GetID(),
		"target", targetTape:GetID(),
		"lines", #entries)
end

function ix.spy.PlayerHasTapeCopyPending(client)
	if (!IsValid(client)) then
		return false
	end

	local pending = ix.spy.tapeCopyPending[client:SteamID64()]

	return istable(pending) and pending.loggerID != nil
end
