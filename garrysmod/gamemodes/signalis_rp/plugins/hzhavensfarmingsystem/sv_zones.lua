ix.farm = ix.farm or {}

function ix.farm.CreateGrowingZoneFromPolygon(points, traceFilter, notifyPly)
	if ix.farm.QueueZoneBuildFromPolygon then
		local zoneId, err = ix.farm.QueueZoneBuildFromPolygon(points, notifyPly)

		if not zoneId then
			return nil, err
		end

		return {id = zoneId, _building = true}
	end

	local zone, err = ix.farm.BuildZoneFromPolygon(points, traceFilter)

	if not zone then
		return nil, err
	end

	ix.farm.SyncZone(zone.id)
	ix.farm.QueueSave(0.5)

	return zone
end

function ix.farm.CreateGrowingZone(cornerA, cornerB, normal, traceFilter)
	local zone = ix.farm.BuildZoneFromCorners(cornerA, cornerB, normal, traceFilter)

	ix.farm.SyncZone(zone.id)
	ix.farm.QueueSave(0.5)

	return zone
end

function ix.farm.GetToolDraft(ply)
	if not IsValid(ply) then
		return {}
	end

	ply.ixFarmToolDraft = ply.ixFarmToolDraft or {}

	return ply.ixFarmToolDraft
end

function ix.farm.ClearToolDraft(ply)
	if not IsValid(ply) then
		return
	end

	ply.ixFarmToolDraft = {}

	if ix.farm.SyncToolDraft then
		ix.farm.SyncToolDraft(ply)
	end
end

function ix.farm.AddToolDraftPoint(ply, pos)
	if not IsValid(ply) or not isvector(pos) then
		return false
	end

	local draft = ix.farm.GetToolDraft(ply)

	draft[#draft + 1] = {pos.x, pos.y, pos.z}

	if ix.farm.SyncToolDraft then
		ix.farm.SyncToolDraft(ply)
	end

	return true
end

function ix.farm.UndoToolDraftPoint(ply)
	if not IsValid(ply) then
		return false
	end

	local draft = ix.farm.GetToolDraft(ply)

	if #draft == 0 then
		return false
	end

	draft[#draft] = nil

	if ix.farm.SyncToolDraft then
		ix.farm.SyncToolDraft(ply)
	end

	return true
end

function ix.farm.ConfirmToolDraft(ply)
	if not IsValid(ply) then
		return nil, "Invalid player."
	end

	if not ply:IsAdmin() then
		return nil, "Admin only."
	end

	local draft = ix.farm.GetToolDraft(ply)

	if #draft < 3 then
		return nil, "Place at least three points before confirming."
	end

	local points = {}

	for _, pt in ipairs(draft) do
		points[#points + 1] = Vector(pt[1], pt[2], pt[3])
	end

	local zone, err = ix.farm.CreateGrowingZoneFromPolygon(points, ply, ply)

	if not zone then
		return nil, err or "Could not create growing zone."
	end

	ix.farm.ClearToolDraft(ply)

	return zone
end

function ix.farm.SoftRemoveZone(zoneId)
	local zone = ix.farm.GetZone(zoneId)

	if not zone then
		return false, "Growing zone not found."
	end

	zone.softRemoved = true
	ix.farm.SyncZone(zoneId)
	ix.farm.QueueSave(0.2)

	return true
end

function ix.farm.HardRemoveZone(zoneId)
	local zone = ix.farm.GetZone(zoneId)

	if not zone then
		return false, "Growing zone not found."
	end

	ix.farm.RemoveAllPlantsInZone(zone)
	ix.farm.zones[zoneId] = nil
	ix.farm.BroadcastRemoveZone(zoneId)
	ix.farm.QueueSave(0.2)

	return true
end

function ix.farm.FindZoneAt(worldPos)
	for _, zone in pairs(ix.farm.GetZones()) do
		if ix.farm.PointInZone(zone, worldPos) then
			return zone
		end
	end
end

function ix.farm.FindZoneAndCell(worldPos)
	for _, zone in pairs(ix.farm.GetZones()) do
		local gx, gy, cell = ix.farm.WorldToCell(zone, worldPos)

		if gx then
			return zone, gx, gy, cell
		end
	end
end
