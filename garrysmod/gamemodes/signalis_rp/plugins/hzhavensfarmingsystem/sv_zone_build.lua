ix.farm = ix.farm or {}

ix.farm._zoneBuildQueue = ix.farm._zoneBuildQueue or {}

local function traceFilterFromJob(job)
	if IsValid(job.notifyPly) then
		return job.notifyPly
	end
end

local function notifyJob(job, message)
	if IsValid(job.notifyPly) then
		job.notifyPly:Notify(message)
	end
end

local function failJob(job, message)
	if job.zone and job.zone.id then
		ix.farm._buildingZones = ix.farm._buildingZones or {}
		ix.farm._buildingZones[job.zone.id] = nil
	end

	notifyJob(job, message or "Could not build growing zone.")

	if job.onFail then
		job.onFail(message)
	end
end

local function completeJob(job)
	local zone = job.zone

	if not zone then
		return
	end

	local finalized, err = ix.farm.FinalizeZoneShell(zone)

	if not finalized then
		failJob(job, err)

		return
	end

	ix.farm._buildingZones = ix.farm._buildingZones or {}
	ix.farm._buildingZones[zone.id] = nil

	notifyJob(job, string.format("Growing zone %s ready (%d fertility cells).", zone.id, table.Count(zone.cells or {})))

	if ix.farm.QueueZoneSync then
		ix.farm.QueueZoneSync(zone.id)
	end

	ix.farm.QueueSave(0.5)

	if job.onComplete then
		job.onComplete(zone)
	end
end

function ix.farm.EnsureZoneBuildTimer()
	if timer.Exists("ixFarmZoneBuild") then
		return
	end

	timer.Create("ixFarmZoneBuild", 0, 0, function()
		ix.farm.ProcessZoneBuildChunk()
	end)
end

function ix.farm.QueueZoneBuildFromPolygon(points, notifyPly, onComplete, onFail)
	local zone, poly2d, err = ix.farm.PrepareZoneShellFromPolygon(points)

	if not zone then
		return nil, err
	end

	local job = {
		kind = "create",
		phase = "voronoi",
		zone = zone,
		poly2d = poly2d,
		voronoiJob = ix.farm.CreateVoronoiBuildJob(poly2d, zone and zone.id),
		heightKeys = nil,
		heightIndex = 1,
		notifyPly = notifyPly,
		onComplete = onComplete,
		onFail = onFail,
	}

	ix.farm._buildingZones = ix.farm._buildingZones or {}
	ix.farm._buildingZones[zone.id] = zone

	ix.farm._zoneBuildQueue[#ix.farm._zoneBuildQueue + 1] = job
	ix.farm.EnsureZoneBuildTimer()

	if IsValid(notifyPly) then
		notifyPly:Notify(string.format("Building growing zone %s…", zone.id))
	end

	return zone.id, nil
end

function ix.farm.QueueZoneRegenBuild(zone)
	if not zone or zone._regeneratingFertility or zone._buildQueued then
		return false
	end

	zone._buildQueued = true
	zone._regeneratingFertility = true

	local nutrientSnapshots = ix.farm.SnapshotZoneCellNutrients(zone)
	local plantPositions = {}

	for pid, plant in pairs(zone.plants or {}) do
		local cell = zone.cells and zone.cells[ix.farm.CellKey(plant.gx, plant.gy)]
		local pos = ix.farm.LocalToWorldForCell and ix.farm.LocalToWorldForCell(zone, plant.gx, plant.gy)

		if not pos and cell then
			local cx, cy

			if istable(cell.seed) then
				cx, cy = cell.seed[1], cell.seed[2]
			else
				cx = (cell.lu or 0) + (cell.w or 0) * 0.5
				cy = (cell.lv or 0) + (cell.h or 0) * 0.5
			end

			if cx then
				pos = ix.farm.LocalToWorldFlat(zone, cx, cy)
			end
		end

		if pos then
			plantPositions[pid] = pos
		end
	end

	if zone.polygon then
		ix.farm.RebuildPoly2D(zone)
	end

	if not zone.poly2d then
		zone._buildQueued = nil

		return false
	end

	local job = {
		kind = "regen",
		phase = "voronoi",
		zone = zone,
		poly2d = zone.poly2d,
		voronoiJob = ix.farm.CreateVoronoiBuildJob(zone.poly2d, zone.id),
		heightKeys = nil,
		heightIndex = 1,
		plantPositions = plantPositions,
		nutrientSnapshots = nutrientSnapshots,
	}

	ix.farm._zoneBuildQueue[#ix.farm._zoneBuildQueue + 1] = job
	ix.farm.EnsureZoneBuildTimer()

	return true
end

function ix.farm.ProcessZoneBuildChunk()
	local job = ix.farm._zoneBuildQueue[1]

	if not job then
		timer.Remove("ixFarmZoneBuild")

		return
	end

	local zone = job.zone

	if not zone then
		table.remove(ix.farm._zoneBuildQueue, 1)

		return
	end

	if job.phase == "voronoi" then
		local lloydPerTick = ix.config.Get("farmZoneBuildLloydPerTick", 1)
		local clipPerTick = ix.config.Get("farmZoneBuildClipPerTick", 12)
		local done = ix.farm.StepVoronoiBuildJob(job.voronoiJob, lloydPerTick, clipPerTick)

		if done then
			zone.cells = {}
			zone.cellIndex = {}
			ix.farm.AssignVoronoiCells(zone, job.voronoiJob.cells)

			if job.nutrientSnapshots then
				ix.farm.RestoreZoneCellNutrients(zone, job.nutrientSnapshots)
			end

			zone._cellsBuilt = true
			zone._fertilityVersion = ix.farm.FERTILITY_VERSION

			if table.IsEmpty(zone.cells) then
				table.remove(ix.farm._zoneBuildQueue, 1)

				if job.kind == "regen" then
					zone._regeneratingFertility = nil
					zone._buildQueued = nil
					notifyJob(job, "Fertility rebuild failed for " .. tostring(zone.id) .. ".")
				else
					failJob(job, "Growing zone is too small for fertility zones.")
				end

				return
			end

			job.heightKeys = ix.farm.CollectZoneCellKeys(zone)
			job.heightIndex = 1
			job.phase = "heights"

			if job.kind == "regen" and job.plantPositions then
				for pid, pos in pairs(job.plantPositions) do
					local ngx, ngy = ix.farm.WorldToCell(zone, pos)

					if ngx and ngy and zone.plants[pid] then
						zone.plants[pid].gx = ngx
						zone.plants[pid].gy = ngy
					end
				end
			end
		end

		return
	end

	if job.phase == "heights" then
		local heightsPerTick = ix.config.Get("farmZoneBuildHeightsPerTick", 16)
		local _, finished = ix.farm.SampleHeightsChunk(zone, traceFilterFromJob(job), job.heightKeys, job.heightIndex, heightsPerTick)

		job.heightIndex = job.heightIndex + heightsPerTick

		if finished then
			job.phase = "done"
		end

		return
	end

	if job.phase == "done" then
		table.remove(ix.farm._zoneBuildQueue, 1)

		if job.kind == "regen" then
			zone._regeneratingFertility = nil
			zone._buildQueued = nil

			if ix.farm.ResyncZonePlants then
				ix.farm.ResyncZonePlants(zone)
			end

			zone._pendingPlantSpawn = nil

			if ix.farm.QueueZoneSync then
				ix.farm.QueueZoneSync(zone.id)
			end

			ix.farm.QueueSave()
		else
			completeJob(job)
		end
	end
end

function ix.farm.GetBuildingZone(zoneId)
	return ix.farm._buildingZones and ix.farm._buildingZones[tostring(zoneId or "")]
end
