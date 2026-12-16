ix.farm = ix.farm or {}

function ix.farm.IsLargeCrop(crop)
	return istable(crop) and crop.largePlant == true
end

function ix.farm.BuildPlantFootprint(zone, gx, gy, crop)
	local footprint = {{gx = gx, gy = gy}}

	if not ix.farm.IsLargeCrop(crop) then
		return footprint
	end

	for _, adj in ipairs(ix.farm.GetAdjacentCells(zone, gx, gy)) do
		footprint[#footprint + 1] = {gx = adj.gx, gy = adj.gy}
	end

	return footprint
end

function ix.farm.GetPlantFootprint(zone, plant)
	if istable(plant.footprint) and #plant.footprint > 0 then
		return plant.footprint
	end

	local crop = ix.farm.GetCrop(plant.crop)

	return ix.farm.BuildPlantFootprint(zone, plant.gx, plant.gy, crop)
end

function ix.farm.NormalizePlantFootprint(zone, plant)
	if not zone or not plant then
		return
	end

	local crop = ix.farm.GetCrop(plant.crop)

	plant.largePlant = ix.farm.IsLargeCrop(crop)
	plant.footprint = ix.farm.BuildPlantFootprint(zone, plant.gx, plant.gy, crop)
end

function ix.farm.PlantOccupiesCell(plant, gx, gy)
	if not plant then
		return false
	end

	if plant.gx == gx and plant.gy == gy then
		return true
	end

	for _, cell in ipairs(plant.footprint or {}) do
		if cell.gx == gx and cell.gy == gy then
			return true
		end
	end

	return false
end

function ix.farm.FindPlantInCell(zone, gx, gy)
	for _, plant in pairs(zone.plants or {}) do
		if ix.farm.PlantOccupiesCell(plant, gx, gy) then
			return plant
		end
	end
end

function ix.farm.GetCombinedCellForFootprint(zone, footprint)
	local n, p, k, water, count = 0, 0, 0, 0, 0

	for _, fc in ipairs(footprint or {}) do
		local cell = ix.farm.GetCell(zone, fc.gx, fc.gy)

		if cell then
			n = n + (tonumber(cell.n) or 0)
			p = p + (tonumber(cell.p) or 0)
			k = k + (tonumber(cell.k) or 0)
			water = water + (tonumber(cell.water) or 0)
			count = count + 1
		end
	end

	if count == 0 then
		return nil
	end

	return {
		n = n / count,
		p = p / count,
		k = k / count,
		water = water / count,
	}
end

function ix.farm.GetCombinedCellForPlant(zone, plant)
	return ix.farm.GetCombinedCellForFootprint(zone, ix.farm.GetPlantFootprint(zone, plant))
end

function ix.farm.GetPlantSoilCell(zone, plant)
	if plant and plant.largePlant then
		return ix.farm.GetCombinedCellForPlant(zone, plant)
	end

	return ix.farm.GetCell(zone, plant.gx, plant.gy)
end

function ix.farm.GetLargePlantDiseaseMultiplier(plant)
	local footprint = plant and plant.footprint

	if not plant or not plant.largePlant or not istable(footprint) then
		return 1
	end

	local extra = math.max(#footprint - 1, 0)
	local perCell = ix.farm.LARGE_PLANT_DISEASE_MULT or 0.35

	return 1 + extra * perCell
end

function ix.farm.CanPlantAt(zone, gx, gy, cropId)
	if zone.softRemoved then
		return false, "This plot is closed to new planting."
	end

	local crop = ix.farm.GetCrop(cropId)

	if not crop then
		return false, "Unknown crop."
	end

	if not ix.farm.HasCell(zone, gx, gy) then
		return false, "No fertility region here."
	end

	if ix.farm.FindPlantInCell(zone, gx, gy) then
		return false, "Something is already growing in this fertility region."
	end

	local footprint = ix.farm.BuildPlantFootprint(zone, gx, gy, crop)

	for _, fc in ipairs(footprint) do
		if not ix.farm.HasCell(zone, fc.gx, fc.gy) then
			return false, "This crop needs neighboring fertility regions that are not available here."
		end

		if ix.farm.FindPlantInCell(zone, fc.gx, fc.gy) then
			return false, "One of the required fertility regions is already occupied."
		end
	end

	return true, footprint
end

function ix.farm.PlantLooksUnhealthy(zone, plant)
	if not plant then
		return false
	end

	if plant.disease then
		return true
	end

	if not zone then
		return false
	end

	local cell = ix.farm.GetPlantSoilCell(zone, plant)
	local water = tonumber(cell and cell.water) or 0

	if water < 15 then
		return true
	end

	local crop = ix.farm.GetCrop(plant.crop)

	return not ix.farm.CropMeetsNPK(crop, cell)
end

function ix.farm.ResolvePlantVisual(crop, stage, zone, plant)
	local spec = crop and crop.models and crop.models[stage]

	if isfunction(spec) then
		spec = spec(zone, plant, stage)
	end

	if spec == nil then
		if stage == ix.farm.STAGE.PLANTED or stage == ix.farm.STAGE.SEEDLING then
			spec = ix.farm.DEFAULT_YARDSTICK
		elseif stage == ix.farm.STAGE.YOUNG and ix.farm.DefaultYoungVisual then
			spec = ix.farm.DefaultYoungVisual(zone, plant, stage)
		end
	end

	if isstring(spec) then
		return {model = spec}
	end

	return spec
end

function ix.farm.ApplyPlantVisual(ent, crop, stage, zone, plant)
	if not IsValid(ent) or not crop then
		return
	end

	local vis = ix.farm.ResolvePlantVisual(crop, stage, zone, plant)

	if not vis or not vis.model then
		return
	end

	if ent:GetModel() ~= vis.model then
		ent:SetModel(vis.model)
	end

	ent:SetSkin(tonumber(vis.skin) or 0)

	for name, value in pairs(vis.bodygroups or {}) do
		local id = ent.FindBodygroupByName and ent:FindBodygroupByName(name) or -1

		if id >= 0 then
			ent:SetBodygroup(id, value)
		end
	end
end

function ix.farm.ConsumeSeedFromItem(item, amount)
	amount = math.max(tonumber(amount) or 1, 1)

	if not item then
		return false
	end

	if ix.itemforge and ix.itemforge.ApplyStackConsume then
		return ix.itemforge.ApplyStackConsume(item, amount)
	end

	item:Remove(amount)

	return true
end
