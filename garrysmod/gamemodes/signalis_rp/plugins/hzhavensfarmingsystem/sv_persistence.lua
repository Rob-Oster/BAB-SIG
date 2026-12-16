ix.farm = ix.farm or {}

function ix.farm.PackPlantForSave(plant)
	return {
		id = plant.id,
		crop = plant.crop,
		stage = plant.stage,
		ticks = plant.ticks or 0,
		gx = plant.gx,
		gy = plant.gy,
		disease = plant.disease,
		largePlant = plant.largePlant == true,
		footprint = plant.footprint,
	}
end

function ix.farm.PackZoneForSave(zone)
	local plants = {}

	for pid, plant in pairs(zone.plants or {}) do
		plants[pid] = ix.farm.PackPlantForSave(plant)
	end

	return {
		id = zone.id,
		origin = zone.origin,
		normal = zone.normal,
		axisU = zone.axisU,
		axisV = zone.axisV,
		gridW = zone.gridW,
		gridH = zone.gridH,
		polygon = zone.polygon,
		poly2d = zone.poly2d,
		cells = zone.cells,
		heights = zone.heights,
		plants = plants,
		softRemoved = zone.softRemoved == true,
		_fertilityVersion = zone._fertilityVersion,
		fertilityDefaults = zone.fertilityDefaults,
	}
end

function ix.farm.PackZoneForNet(zone)
	local packed = ix.farm.PackZoneForSave(zone)
	packed.plantEnts = nil

	return packed
end

function ix.farm.PackAllZonesForNet()
	local out = {}

	for id, zone in pairs(ix.farm.GetZones()) do
		out[id] = ix.farm.PackZoneForNet(zone)
	end

	return out
end

function ix.farm.CollectSave()
	local zones = {}

	for id, zone in pairs(ix.farm.GetZones()) do
		zones[id] = ix.farm.PackZoneForSave(zone)
	end

	return {
		nextZoneId = tonumber(ix.farm._saveMeta and ix.farm._saveMeta.nextZoneId) or 1,
		nextPlantId = tonumber(ix.farm._saveMeta and ix.farm._saveMeta.nextPlantId) or 1,
		growthTicks = tonumber(ix.farm._growthTicks) or 0,
		zones = zones,
	}
end

function ix.farm.NewPlantId()
	local meta = ix.farm._saveMeta or {}
	local nextId = tonumber(meta.nextPlantId) or 1
	local id = "plant_" .. nextId

	meta.nextPlantId = nextId + 1
	ix.farm._saveMeta = meta

	return id
end

function ix.farm.ApplySave(data)
	ix.farm.zones = {}
	ix.farm._saveMeta = {
		nextZoneId = tonumber(data.nextZoneId) or 1,
		nextPlantId = tonumber(data.nextPlantId) or 1,
	}
	ix.farm._growthTicks = tonumber(data.growthTicks) or 0
	ix.farm.plantEntities = {}

	for _, ent in ipairs(ents.FindByClass(ix.farm.PLANT_CLASS)) do
		if IsValid(ent) then
			ent:Remove()
		end
	end

	for id, zdata in pairs(data.zones or {}) do
		local zone = table.Copy(zdata)
		zone.id = id
		zone.plants = zone.plants or {}
		zone._cellsBuilt = false

		if zone.polygon and not zone.poly2d then
			ix.farm.RebuildPoly2D(zone)
		end

		zone.plants = zone.plants or {}

		for pid, pdata in pairs(zone.plants) do
			local plant = table.Copy(pdata)
			plant.id = pid
			zone.plants[pid] = plant
		end

		ix.farm.NormalizeCellMetrics(zone)
		ix.farm.EnsureZoneFertilityDefaults(zone)
		ix.farm.EnsureZoneCells(zone)
		ix.farm.zones[id] = zone

		if zone._regeneratingFertility or zone._buildQueued then
			zone._pendingPlantSpawn = true
		else
			ix.farm.ResyncZonePlants(zone)
		end
	end

	ix.farm.SyncAllZones()
	ix.farm.StartGrowthTimer()
	ix.farm.StartFertilityRegen()
end

function ix.farm.QueueSave(delay)
	delay = delay or 2

	if ix.farm._saveTimer then
		return
	end

	ix.farm._saveTimer = true

	timer.Create("ixFarmSave_" .. tostring(CurTime()), delay, 1, function()
		ix.farm._saveTimer = nil

		local plugin = ix.plugin.list.hzhavensfarmingsystem

		if plugin and plugin.SaveData then
			plugin:SaveData()
		end
	end)
end
