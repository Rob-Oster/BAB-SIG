ix.farm = ix.farm or {}
ix.farm.diseases = ix.farm.diseases or {}
ix.farm.cures = ix.farm.cures or {}

local DISEASE_DEFS = {
	blight = {
		name = "Blight",
		growthPenalty = 0.35,
		chancePerTick = 0.002,
	},
	rust = {
		name = "Rust",
		growthPenalty = 0.25,
		chancePerTick = 0.0015,
	},
	mildew = {
		name = "Mildew",
		growthPenalty = 0.2,
		chancePerTick = 0.001,
	},
}

local CURE_DEFS = {
	farm_fungicide = {blight = true, mildew = true},
	farm_copper_spray = {rust = true},
}

function ix.farm.RegisterDiseases()
	for id, def in pairs(DISEASE_DEFS) do
		def.id = id
		ix.farm.diseases[id] = def
	end

	for id, targets in pairs(CURE_DEFS) do
		ix.farm.cures[id] = targets
	end
end

function ix.farm.GetDisease(id)
	return ix.farm.diseases[id]
end

function ix.farm.CureMatchesItem(diseaseId, itemUniqueID)
	local map = ix.farm.cures[itemUniqueID]

	return map and map[diseaseId] == true
end

function ix.farm.RollDiseaseForPlant(plant, zone)
	if not plant or plant.disease then
		return
	end

	if zone and zone.softRemoved then
		return
	end

	local multiplier = ix.farm.GetLargePlantDiseaseMultiplier and ix.farm.GetLargePlantDiseaseMultiplier(plant) or 1

	for id, def in pairs(ix.farm.diseases) do
		if math.Rand(0, 1) < (def.chancePerTick or 0) * multiplier then
			plant.disease = id

			return id
		end
	end
end
