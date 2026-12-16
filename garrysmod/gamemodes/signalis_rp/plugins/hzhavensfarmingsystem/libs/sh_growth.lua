ix.farm = ix.farm or {}

function ix.farm.GetStageIndex(stage)
	return ix.farm.STAGE_INDEX[stage] or 1
end

function ix.farm.GetNextStage(stage)
	local idx = ix.farm.GetStageIndex(stage)

	if idx >= #ix.farm.STAGE_ORDER then
		return stage
	end

	return ix.farm.STAGE_ORDER[idx + 1]
end

function ix.farm.IsHarvestable(stage)
	return stage == ix.farm.STAGE.MATURE or stage == ix.farm.STAGE.BLOOMING or stage == ix.farm.STAGE.AGING
end

function ix.farm.YieldProfile(crop, stage)
	if not crop then
		return 0, 0
	end

	local yields = crop.yields or {}

	if stage == ix.farm.STAGE.MATURE then
		return yields.mature or 3, 0
	elseif stage == ix.farm.STAGE.BLOOMING then
		local seeds = (crop.seedBearing and (yields.bloomingSeeds or 2)) or 0

		return yields.blooming or 2, seeds
	elseif stage == ix.farm.STAGE.AGING then
		local seeds = (crop.seedBearing and 1) or 0

		return yields.aging or 1, seeds
	end

	return 0, 0
end

function ix.farm.StageDisplayName(stage)
	local names = {
		planted = "Planted",
		seedling = "Seedling",
		young = "Growing",
		mature = "Mature",
		blooming = "Blooming",
		aging = "Aging",
		rotten = "Rotten",
	}

	return names[stage] or stage
end

function ix.farm.GetPlantGrowthRate(zone, plant)
	local crop = ix.farm.GetCrop(plant and plant.crop)

	if not crop or not zone then
		return 0
	end

	local cell = ix.farm.GetPlantSoilCell(zone, plant)
	local water = tonumber(cell and cell.water) or 0

	if water < 15 then
		return 0.25
	end

	if not ix.farm.CropMeetsNPK(crop, cell) then
		return 0.5
	end

	if plant.disease then
		local dis = ix.farm.GetDisease(plant.disease)

		return 1 - (dis and dis.growthPenalty or 0)
	end

	return 1
end

function ix.farm.CountStagesUntilHarvest(stage)
	local harvestIndex = math.max(
		ix.farm.GetStageIndex(ix.farm.STAGE.MATURE),
		ix.farm.GetStageIndex(ix.farm.STAGE.BLOOMING)
	)
	local currentIndex = ix.farm.GetStageIndex(stage)

	if currentIndex >= harvestIndex then
		return 0
	end

	return harvestIndex - currentIndex
end

function ix.farm.EstimatePlantGrowthSeconds(zone, plant)
	local crop = ix.farm.GetCrop(plant and plant.crop)

	if not crop or not plant then
		return 0
	end

	if plant.stage == ix.farm.STAGE.ROTTEN then
		return 0
	end

	if ix.farm.IsHarvestable(plant.stage) then
		return 0
	end

	local need = crop.ticksPerStage or 100
	local rate = math.max(ix.farm.GetPlantGrowthRate(zone, plant), 0.01)
	local stagesLeft = ix.farm.CountStagesUntilHarvest(plant.stage)
	local ticksLeft = math.max(need - (plant.ticks or 0), 0) + stagesLeft * need
	local interval = ix.config.Get("farmGrowthTickInterval", 30)

	return (ticksLeft / rate) * interval
end
