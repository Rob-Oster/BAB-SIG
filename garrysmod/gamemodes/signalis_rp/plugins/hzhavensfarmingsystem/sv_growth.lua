ix.farm = ix.farm or {}

ix.farm._fertilityQueue = ix.farm._fertilityQueue or {}
ix.farm._growthPlantQueue = ix.farm._growthPlantQueue or {}

function ix.farm.GetNextGrowthTickAt()
	return ix.farm._nextGrowthTickAt or CurTime()
end

function ix.farm.StartGrowthTimer()
	if timer.Exists("ixFarmGrowthTick") then
		return
	end

	local interval = ix.config.Get("farmGrowthTickInterval", 30)

	ix.farm._nextGrowthTickAt = CurTime() + interval

	timer.Create("ixFarmGrowthTick", interval, 0, function()
		ix.farm._nextGrowthTickAt = CurTime() + interval
		ix.farm.RunGrowthTick()
	end)
end

function ix.farm.EnsureGrowthProcessTimer()
	if timer.Exists("ixFarmGrowthProcess") then
		return
	end

	timer.Create("ixFarmGrowthProcess", 0, 0, function()
		ix.farm.ProcessGrowthChunk()
	end)
end

function ix.farm.RunGrowthTick()
	ix.farm._growthTicks = (ix.farm._growthTicks or 0) + 1
	ix.farm._growthPlantQueue = {}

	for zoneId, zone in pairs(ix.farm.GetZones()) do
		for plantId, plant in pairs(zone.plants or {}) do
			if plant.stage ~= ix.farm.STAGE.ROTTEN then
				ix.farm._growthPlantQueue[#ix.farm._growthPlantQueue + 1] = {
					zoneId = zoneId,
					plantId = plantId,
				}
			end
		end
	end

	ix.farm._growthTickPendingSave = true
	ix.farm.EnsureGrowthProcessTimer()

	local regenEvery = ix.config.Get("farmFertilityRegenTicks", 10000)

	if ix.farm._growthTicks % regenEvery == 0 then
		ix.farm.QueueFertilityRegen()
	end
end

function ix.farm.ProcessGrowthChunk()
	local chunk = ix.config.Get("farmGrowthPlantsPerTick", 24)

	if not ix.farm._growthPlantQueue or #ix.farm._growthPlantQueue == 0 then
		timer.Remove("ixFarmGrowthProcess")

		if ix.farm._growthTickPendingSave then
			ix.farm._growthTickPendingSave = nil
			ix.farm.QueueSave(5)
		end

		return
	end

	for _ = 1, chunk do
		local entry = table.remove(ix.farm._growthPlantQueue, 1)

		if not entry then
			break
		end

		local zone = ix.farm.GetZone(entry.zoneId)
		local plant = zone and zone.plants and zone.plants[entry.plantId]

		if zone and plant and plant.stage ~= ix.farm.STAGE.ROTTEN then
			ix.farm.RollDiseaseForPlant(plant, zone)
			ix.farm.AdvancePlant(zone, plant)
		end
	end
end

function ix.farm.QueueFertilityRegen()
	ix.farm._fertilityQueue = {}

	for zoneId, zone in pairs(ix.farm.GetZones()) do
		for key in pairs(zone.cells or {}) do
			local gx, gy = ix.farm.ParseCellKey(key)

			if gx and gy then
				ix.farm._fertilityQueue[#ix.farm._fertilityQueue + 1] = {zoneId = zoneId, gx = gx, gy = gy}
			end
		end
	end

	if not timer.Exists("ixFarmFertilityRegen") then
		timer.Create("ixFarmFertilityRegen", 0, 0, function()
			ix.farm.ProcessFertilityRegenChunk()
		end)
	end
end

function ix.farm.ProcessFertilityRegenChunk()
	local chunk = ix.config.Get("farmFertilityRegenChunk", 32)

	if #ix.farm._fertilityQueue == 0 then
		timer.Remove("ixFarmFertilityRegen")
		ix.farm.SyncDirtyZones()

		return
	end

	for _ = 1, chunk do
		local entry = table.remove(ix.farm._fertilityQueue, 1)

		if not entry then
			break
		end

		local zone = ix.farm.GetZone(entry.zoneId)

		if zone then
			local cell = ix.farm.GetCell(zone, entry.gx, entry.gy)

			ix.farm.RegenerateFertilityCell(cell)
			ix.farm.MarkZoneDirty(entry.zoneId)
		end
	end
end

function ix.farm.StartFertilityRegen()
	-- Growth timer handles scheduling.
end
