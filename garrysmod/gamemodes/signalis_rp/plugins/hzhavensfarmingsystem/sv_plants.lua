ix.farm = ix.farm or {}

function ix.farm.ResyncZonePlants(zone)
	if not zone then
		return
	end

	for pid, plant in pairs(zone.plants or {}) do
		ix.farm.RemovePlantEntity(pid)
		ix.farm.NormalizePlantFootprint(zone, plant)

		local ent = ix.farm.SpawnPlantEntity(zone, plant, pid)

		if not ent and zone.cells then
			local cell = zone.cells[ix.farm.CellKey(plant.gx, plant.gy)]

			if not cell then
				for key in pairs(zone.cells) do
					local ngx, ngy = ix.farm.ParseCellKey(key)

					if ngx and ngy then
						plant.gx = ngx
						plant.gy = ngy

						break
					end
				end

				ix.farm.NormalizePlantFootprint(zone, plant)
				ix.farm.SpawnPlantEntity(zone, plant, pid)
			end
		end
	end
end

function ix.farm.RemovePlantEntity(plantId)
	local ent = ix.farm.plantEntities and ix.farm.plantEntities[plantId]

	if IsValid(ent) then
		ent:Remove()
	end

	if ix.farm.plantEntities then
		ix.farm.plantEntities[plantId] = nil
	end
end

function ix.farm.RemoveAllPlantsInZone(zone)
	if not zone then
		return
	end

	for pid in pairs(zone.plants or {}) do
		ix.farm.RemovePlantEntity(pid)
	end

	zone.plants = {}
end

function ix.farm.ApplyPlantModel(ent, crop, stage, zone, plant)
	ix.farm.ApplyPlantVisual(ent, crop, stage, zone, plant)
end

function ix.farm.SpawnPlantEntity(zone, plantData, plantId)
	plantId = plantId or plantData.id
	plantData.id = plantId

	local pos = ix.farm.LocalToWorldForCell(zone, plantData.gx, plantData.gy)

	if not pos then
		return
	end
	local ent = ents.Create(ix.farm.PLANT_CLASS)

	if not IsValid(ent) then
		return
	end

	local crop = ix.farm.GetCrop(plantData.crop)

	ent:SetPos(pos + Vector(0, 0, 2))
	ent:SetAngles(Angle(0, math.random(0, 360), 0))
	ent:Spawn()
	ent:Activate()
	ent.ixFarmPlantId = plantId
	ent.ixFarmZoneId = zone.id
	ent.ixFarmCrop = plantData.crop
	ent.ixFarmStage = plantData.stage

	ix.farm.ApplyPlantModel(ent, crop, plantData.stage, zone, plantData)

	if ent.SetCropId then
		ent:SetCropId(plantData.crop or "")
	end

	if ent.SetStage then
		ent:SetStage(plantData.stage or ix.farm.STAGE.PLANTED)
	end

	if ent.SetFarmZoneId then
		ent:SetFarmZoneId(zone.id or "")
	end

	if ent.SetFarmPlantId then
		ent:SetFarmPlantId(plantId or "")
	end

	ix.farm.plantEntities = ix.farm.plantEntities or {}
	ix.farm.plantEntities[plantId] = ent

	return ent
end

function ix.farm.PlantSeed(zone, gx, gy, cropId)
	local ok, footprintOrErr = ix.farm.CanPlantAt(zone, gx, gy, cropId)

	if not ok then
		return false, footprintOrErr
	end

	local footprint = footprintOrErr
	local crop = ix.farm.GetCrop(cropId)
	local soil = ix.farm.GetCombinedCellForFootprint(zone, footprint)

	if not ix.farm.CropMeetsNPK(crop, soil) then
		if ix.farm.IsLargeCrop(crop) then
			return false, "Combined soil quality in the occupied regions does not meet this crop's needs."
		end

		return false, "Soil does not meet this crop's NPK needs."
	end

	local plantId = ix.farm.NewPlantId()
	local plant = {
		id = plantId,
		crop = cropId,
		stage = ix.farm.STAGE.PLANTED,
		ticks = 0,
		gx = gx,
		gy = gy,
		largePlant = ix.farm.IsLargeCrop(crop),
		footprint = footprint,
	}

	zone.plants[plantId] = plant
	ix.farm.SpawnPlantEntity(zone, plant, plantId)
	ix.farm.QueueSave(0.5)

	return true, plant
end

function ix.farm.AdvancePlant(zone, plant)
	if not plant or plant.stage == ix.farm.STAGE.ROTTEN then
		return
	end

	local crop = ix.farm.GetCrop(plant.crop)

	if not crop then
		return
	end

	local function refreshVisual()
		local ent = ix.farm.plantEntities and ix.farm.plantEntities[plant.id]

		if IsValid(ent) then
			ent.ixFarmStage = plant.stage

			if ent.SetStage then
				ent:SetStage(plant.stage)
			end

			ix.farm.ApplyPlantModel(ent, crop, plant.stage, zone, plant)
		end
	end

	local cell = ix.farm.GetPlantSoilCell(zone, plant)
	local water = tonumber(cell and cell.water) or 0

	if water < 15 then
		plant.ticks = (plant.ticks or 0) + 0.25
		refreshVisual()

		return
	end

	if not ix.farm.CropMeetsNPK(crop, cell) then
		plant.ticks = (plant.ticks or 0) + 0.5
		refreshVisual()

		return
	end

	local penalty = 1

	if plant.disease then
		local dis = ix.farm.GetDisease(plant.disease)

		penalty = 1 - (dis and dis.growthPenalty or 0)
	end

	plant.ticks = (plant.ticks or 0) + penalty

	local need = crop.ticksPerStage or 100

	if plant.ticks >= need then
		plant.ticks = 0
		plant.stage = ix.farm.GetNextStage(plant.stage)
	end

	refreshVisual()
end

function ix.farm.SyncPlantEntity(ent, plant)
	if not IsValid(ent) or not plant then
		return
	end

	ent.ixFarmStage = plant.stage

	if ent.SetStage then
		ent:SetStage(plant.stage or "")
	end
end

function ix.farm.BuildPlantDebugInfo(zone, plant)
	local crop = ix.farm.GetCrop(plant.crop)
	local cell = zone and ix.farm.GetPlantSoilCell(zone, plant)
	local footprint = zone and ix.farm.GetPlantFootprint(zone, plant) or {}
	local need = crop and crop.ticksPerStage or 100
	local rate = zone and ix.farm.GetPlantGrowthRate(zone, plant) or 0
	local interval = ix.config.Get("farmGrowthTickInterval", 30)
	local nextTick = SERVER and ix.farm.GetNextGrowthTickAt and ix.farm.GetNextGrowthTickAt() or 0
	local estSeconds = zone and ix.farm.EstimatePlantGrowthSeconds(zone, plant) or 0

	return {
		plantId = plant.id,
		zoneId = zone and zone.id,
		crop = plant.crop,
		cropName = crop and crop.name or plant.crop,
		stage = plant.stage,
		stageName = ix.farm.StageDisplayName(plant.stage),
		ticks = plant.ticks or 0,
		ticksPerStage = need,
		growthRate = rate,
		growthTickInterval = interval,
		globalGrowthTicks = ix.farm._growthTicks or 0,
		secondsUntilNextGrowthTick = math.max(0, nextTick - CurTime()),
		estimatedSecondsToHarvest = estSeconds,
		harvestable = ix.farm.IsHarvestable(plant.stage),
		disease = plant.disease,
		largePlant = plant.largePlant == true,
		footprintCount = #footprint,
		footprint = footprint,
		cell = cell and {
			gx = plant.gx,
			gy = plant.gy,
			n = cell.n,
			p = cell.p,
			k = cell.k,
			water = cell.water,
		} or nil,
		cropNeeds = crop and crop.npk or nil,
		fertilityVersion = zone and zone._fertilityVersion,
	}
end

function ix.farm.AdminFillPlantNeeds(client, zone, plant)
	if not IsValid(client) or not client:IsAdmin() or not zone or not plant then
		return false
	end

	local crop = ix.farm.GetCrop(plant.crop)

	for _, fc in ipairs(ix.farm.GetPlantFootprint(zone, plant)) do
		local cell = ix.farm.GetCell(zone, fc.gx, fc.gy)

		if cell then
			cell.water = 100
			cell.n = 100
			cell.p = 100
			cell.k = 100
		end
	end

	plant.disease = nil
	ix.farm.MarkZoneDirty(zone.id)
	ix.farm.SyncDirtyZones(client)
	ix.farm.QueueSave(0.5)
	client:Notify("Filled plant needs.")

	return true
end

function ix.farm.AdminSkipPlantStage(client, zone, plant)
	if not IsValid(client) or not client:IsAdmin() or not zone or not plant then
		return false
	end

	if plant.stage == ix.farm.STAGE.ROTTEN then
		client:Notify("Rotten plants cannot advance.")

		return false
	end

	local nextStage = ix.farm.GetNextStage(plant.stage)

	if nextStage == plant.stage then
		client:Notify("Plant is already at the final stage.")

		return false
	end

	plant.stage = nextStage
	plant.ticks = 0

	local crop = ix.farm.GetCrop(plant.crop)
	local ent = ix.farm.plantEntities and ix.farm.plantEntities[plant.id]

	if IsValid(ent) then
		ix.farm.SyncPlantEntity(ent, plant)
		ix.farm.ApplyPlantModel(ent, crop, plant.stage, zone, plant)
	end

	ix.farm.MarkZoneDirty(zone.id)
	ix.farm.SyncDirtyZones(client)
	ix.farm.QueueSave(0.5)
	client:Notify("Advanced to " .. ix.farm.StageDisplayName(plant.stage) .. ".")

	return true
end

function ix.farm.SendPlantDebugInfo(client, zone, plant)
	if not IsValid(client) or not client:IsAdmin() then
		return
	end

	net.Start(ix.farm.NET.PLANT_DEBUG)
		net.WriteTable(ix.farm.BuildPlantDebugInfo(zone, plant))
	net.Send(client)
end

function ix.farm.HarvestPlant(client, zone, plant)
	if not ix.farm.IsHarvestable(plant.stage) then
		return false, "This plant is not ready to harvest."
	end

	local crop = ix.farm.GetCrop(plant.crop)

	if not crop then
		return false
	end

	local produce, seeds = ix.farm.YieldProfile(crop, plant.stage)
	local char = client:GetCharacter()
	local inv = char and char:GetInventory()

	if not inv then
		return false
	end

	if produce > 0 and crop.harvestItem and not inv:Add(crop.harvestItem, produce) then
		client:Notify("Not enough inventory space.")

		return false
	end

	if seeds > 0 and crop.seedBearing and crop.seedItem and not inv:Add(crop.seedItem, seeds) then
		client:Notify("Not enough inventory space for seeds.")

		return false
	end

	ix.farm.RemovePlantEntity(plant.id)
	zone.plants[plant.id] = nil
	ix.farm.QueueSave(0.2)
	client:Notify("Harvested " .. (crop.name or plant.crop) .. ".")

	return true
end

function ix.farm.RemoveRottenPlant(zone, plant)
	ix.farm.RemovePlantEntity(plant.id)
	zone.plants[plant.id] = nil
	ix.farm.QueueSave(0.2)
end

function ix.farm.CurePlant(plant, itemUniqueID)
	if not plant or not plant.disease then
		return false, "Plant is healthy."
	end

	if not ix.farm.CureMatchesItem(plant.disease, itemUniqueID) then
		return false, "That treatment does not cure this disease."
	end

	plant.disease = nil

	return true
end
