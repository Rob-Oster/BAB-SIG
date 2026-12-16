ix.farm = ix.farm or {}

if SERVER then
	for _, id in pairs(ix.farm.NET) do
		util.AddNetworkString(id)
	end
end

local function recipients(recipient)
	if recipient == nil then
		return player.GetAll()
	end

	if istable(recipient) then
		return recipient
	end

	return {recipient}
end

function ix.farm.SyncToolDraft(ply)
	if not SERVER or not IsValid(ply) then
		return
	end

	local draft = ix.farm.GetToolDraft and ix.farm.GetToolDraft(ply) or {}

	net.Start(ix.farm.NET.TOOL_DRAFT)
		net.WriteUInt(#draft, 16)

		for _, pt in ipairs(draft) do
			net.WriteVector(Vector(pt[1], pt[2], pt[3]))
		end
	net.Send(ply)
end

function ix.farm.EnsureNetSyncTimer()
	if timer.Exists("ixFarmNetSync") then
		return
	end

	timer.Create("ixFarmNetSync", 0, 0, function()
		ix.farm.ProcessNetSyncChunk()
	end)
end

function ix.farm.QueueZoneSync(zoneId, recipient)
	if not SERVER then
		return
	end

	local zone = ix.farm.GetZone(zoneId)

	if not zone then
		return
	end

	ix.farm._netSyncQueue = ix.farm._netSyncQueue or {}
	ix.farm._netSyncQueue[#ix.farm._netSyncQueue + 1] = {
		zoneId = zoneId,
		recipients = recipients(recipient),
		cellKeys = ix.farm.CollectZoneCellKeys(zone),
		cellIndex = 1,
		metaSent = false,
	}

	ix.farm.EnsureNetSyncTimer()
end

function ix.farm.ProcessNetSyncChunk()
	local job = ix.farm._netSyncQueue and ix.farm._netSyncQueue[1]

	if not job then
		timer.Remove("ixFarmNetSync")

		return
	end

	local zone = ix.farm.GetZone(job.zoneId)

	if not zone then
		table.remove(ix.farm._netSyncQueue, 1)

		return
	end

	if not job.metaSent then
		net.Start(ix.farm.NET.SYNC_ZONE)
			net.WriteString(job.zoneId)
			ix.farm.NetWriteZoneMeta(ix.farm.PackZoneForNet(zone))
		net.Send(job.recipients)

		job.metaSent = true

		if #job.cellKeys == 0 then
			net.Start(ix.farm.NET.SYNC_ZONE_END)
				net.WriteString(job.zoneId)
			net.Send(job.recipients)

			table.remove(ix.farm._netSyncQueue, 1)
		end

		return
	end

	local batchSize = ix.config.Get("farmZoneSyncCellsPerTick", 20)
	local keysToSend = {}

	while #keysToSend < batchSize and job.cellIndex <= #job.cellKeys do
		local key = job.cellKeys[job.cellIndex]
		local gx, gy = ix.farm.ParseCellKey(key)

		if gx and gy and zone.cells[key] then
			keysToSend[#keysToSend + 1] = key
		end

		job.cellIndex = job.cellIndex + 1
	end

	net.Start(ix.farm.NET.SYNC_ZONE_CELLS)
		net.WriteString(job.zoneId)
		net.WriteUInt(#keysToSend, 16)

		for _, key in ipairs(keysToSend) do
			local gx, gy = ix.farm.ParseCellKey(key)

			ix.farm.NetWriteZoneCell(zone.cells[key], gx, gy)
		end
	net.Send(job.recipients)

	if job.cellIndex > #job.cellKeys then
		net.Start(ix.farm.NET.SYNC_ZONE_END)
			net.WriteString(job.zoneId)
		net.Send(job.recipients)

		table.remove(ix.farm._netSyncQueue, 1)
	end
end

function ix.farm.SyncZone(zoneId, recipient)
	ix.farm.QueueZoneSync(zoneId, recipient)
end

function ix.farm.SyncAllZones(recipient)
	if not SERVER then
		return
	end

	local targets = recipients(recipient)

	net.Start(ix.farm.NET.SYNC_ZONES)
		net.WriteBool(true)
	net.Send(targets)

	for zoneId in pairs(ix.farm.GetZones()) do
		ix.farm.QueueZoneSync(zoneId, targets)
	end
end

function ix.farm.SyncDirtyZones(recipient)
	if not SERVER then
		return
	end

	local dirty = ix.farm._netDirtyZones

	if not dirty or table.IsEmpty(dirty) then
		return
	end

	for zoneId in pairs(dirty) do
		ix.farm.QueueZoneSync(zoneId, recipient)
	end

	ix.farm._netDirtyZones = {}
end

function ix.farm.MarkZoneDirty(zoneId)
	if not SERVER or not zoneId then
		return
	end

	ix.farm._netDirtyZones = ix.farm._netDirtyZones or {}
	ix.farm._netDirtyZones[tostring(zoneId)] = true
end

function ix.farm.BroadcastRemoveZone(zoneId)
	net.Start(ix.farm.NET.REMOVE_ZONE)
		net.WriteString(zoneId)
	net.Broadcast()
end
