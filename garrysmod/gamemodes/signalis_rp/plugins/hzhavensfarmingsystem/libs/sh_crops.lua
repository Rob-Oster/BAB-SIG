ix.farm = ix.farm or {}
ix.farm.crops = ix.farm.crops or {}

local ST = ix.farm.STAGE

local YARDSTICK = "models/mosi/fallout4/props/junk/yardstick.mdl"
local MUTFRUIT = "models/a31/fallout4/props/plants/mutfruit_plant.mdl"
local CORN = "models/a31/fallout4/props/plants/corn_stalk01.mdl"
local TATO2 = "models/a31/fallout4/props/plants/tatoplant02.mdl"
local TATO1 = "models/a31/fallout4/props/plants/tatoplant01.mdl"
local MELON_VINE = "models/a31/fallout4/props/plants/melon_vine.mdl"
local MELON_FULL = "models/a31/fallout4/props/plants/melon_vinefull.mdl"

ix.farm.DEFAULT_YARDSTICK = YARDSTICK

function ix.farm.DefaultYoungVisual(zone, plant)
	local unhealthy = ix.farm.PlantLooksUnhealthy(zone, plant)

	return {
		model = CORN,
		skin = unhealthy and 0 or 1,
		bodygroups = {body = 2},
	}
end

local function stagesYardCornMutfruit()
	return {
		[ST.PLANTED] = YARDSTICK,
		[ST.SEEDLING] = YARDSTICK,
		[ST.YOUNG] = ix.farm.DefaultYoungVisual,
		[ST.MATURE] = MUTFRUIT,
		[ST.BLOOMING] = MUTFRUIT,
		[ST.AGING] = MUTFRUIT,
		[ST.ROTTEN] = MUTFRUIT,
	}
end

local function stagesTomatoLike()
	return {
		[ST.PLANTED] = YARDSTICK,
		[ST.SEEDLING] = YARDSTICK,
		[ST.YOUNG] = {model = TATO2, bodygroups = {body = 0}},
		[ST.MATURE] = TATO2,
		[ST.BLOOMING] = TATO2,
		[ST.AGING] = TATO1,
		[ST.ROTTEN] = TATO1,
	}
end

local function stagesWatermelon()
	return {
		[ST.PLANTED] = YARDSTICK,
		[ST.SEEDLING] = {model = MELON_VINE, bodygroups = {body = 0}},
		[ST.YOUNG] = MELON_VINE,
		[ST.MATURE] = MELON_FULL,
		[ST.BLOOMING] = {model = MELON_FULL, skin = 1},
		[ST.AGING] = MELON_FULL,
		[ST.ROTTEN] = {model = MELON_FULL, skin = 2},
	}
end

local CROP_DEFS = {
	apple = {
		name = "Apple",
		seedItem = "farm_seed_apple",
		seedSkin = 0,
		seedBearing = true,
		largePlant = true,
		ticksPerStage = 120,
		npk = {n = 12, p = 8, k = 14},
		models = stagesYardCornMutfruit(),
		yields = {mature = 4, blooming = 2, bloomingSeeds = 3, aging = 1},
		harvestItem = "farm_crop_apple",
	},
	orange = {
		name = "Orange",
		seedItem = "farm_seed_orange",
		seedSkin = 1,
		seedBearing = true,
		largePlant = true,
		ticksPerStage = 130,
		npk = {n = 14, p = 10, k = 12},
		models = stagesYardCornMutfruit(),
		yields = {mature = 4, blooming = 2, bloomingSeeds = 3, aging = 1},
		harvestItem = "orange",
	},
	tomato = {
		name = "Tomato",
		seedItem = "farm_seed_tomato",
		seedSkin = 2,
		seedBearing = true,
		ticksPerStage = 90,
		npk = {n = 18, p = 12, k = 10},
		models = stagesTomatoLike(),
		yields = {mature = 5, blooming = 3, bloomingSeeds = 4, aging = 1},
		harvestItem = "tritip_raw",
	},
	watermelon = {
		name = "Watermelon",
		seedItem = "farm_seed_watermelon",
		seedSkin = 3,
		seedBearing = true,
		largePlant = true,
		ticksPerStage = 160,
		npk = {n = 10, p = 14, k = 16},
		models = stagesWatermelon(),
		yields = {mature = 2, blooming = 1, bloomingSeeds = 2, aging = 1},
		harvestItem = "melon",
	},
	cucumber = {
		name = "Cucumber",
		seedItem = "farm_seed_cucumber",
		seedSkin = 4,
		seedBearing = true,
		ticksPerStage = 85,
		npk = {n = 16, p = 10, k = 12},
		models = stagesTomatoLike(),
		yields = {mature = 4, blooming = 2, bloomingSeeds = 3, aging = 1},
		harvestItem = "cucumber",
	},
	banana = {
		name = "Banana",
		seedItem = "farm_seed_banana",
		seedSkin = 5,
		seedBearing = true,
		largePlant = true,
		ticksPerStage = 140,
		npk = {n = 15, p = 9, k = 18},
		models = stagesYardCornMutfruit(),
		yields = {mature = 3, blooming = 2, bloomingSeeds = 2, aging = 1},
		harvestItem = "farm_crop_banana",
	},
	cabbage = {
		name = "Cabbage",
		seedItem = "farm_seed_cabbage",
		seedSkin = 6,
		seedBearing = true,
		ticksPerStage = 95,
		npk = {n = 14, p = 8, k = 10},
		models = stagesTomatoLike(),
		yields = {mature = 2, blooming = 1, bloomingSeeds = 3, aging = 1},
		harvestItem = "farm_crop_cabbage",
	},
	onion = {
		name = "Onion",
		seedItem = "farm_seed_onion",
		seedSkin = 7,
		seedBearing = true,
		ticksPerStage = 80,
		npk = {n = 12, p = 10, k = 8},
		models = stagesTomatoLike(),
		yields = {mature = 4, blooming = 2, bloomingSeeds = 4, aging = 1},
		harvestItem = "fish_steak",
	},
	potato = {
		name = "Potato",
		seedItem = "farm_seed_potato",
		seedSkin = 8,
		seedBearing = false,
		ticksPerStage = 100,
		npk = {n = 10, p = 14, k = 12},
		models = stagesTomatoLike(),
		yields = {mature = 5, blooming = 2, bloomingSeeds = 0, aging = 0},
		harvestItem = "sandwich",
	},
	garlic = {
		name = "Garlic",
		seedItem = "farm_seed_garlic",
		seedSkin = 9,
		seedBearing = true,
		ticksPerStage = 75,
		npk = {n = 11, p = 9, k = 9},
		models = stagesTomatoLike(),
		yields = {mature = 3, blooming = 1, bloomingSeeds = 3, aging = 1},
		harvestItem = "farm_crop_garlic",
	},
}

function ix.farm.RegisterCrops()
	for id, def in pairs(CROP_DEFS) do
		def.id = id
		ix.farm.crops[id] = def
	end
end

function ix.farm.GetCrop(id)
	return ix.farm.crops[id]
end

function ix.farm.GetCropBySeedItem(uniqueID)
	for id, def in pairs(ix.farm.crops) do
		if def.seedItem == uniqueID then
			return def, id
		end
	end
end

function ix.farm.CropMeetsNPK(crop, cell)
	if not crop or not cell then
		return false
	end

	local req = crop.npk or {}
	local n = tonumber(cell.n) or 0
	local p = tonumber(cell.p) or 0
	local k = tonumber(cell.k) or 0

	return n >= (req.n or 0) and p >= (req.p or 0) and k >= (req.k or 0)
end

function ix.farm.CropMeetsNPKForPlant(zone, plant)
	local crop = ix.farm.GetCrop(plant and plant.crop)

	if not crop then
		return false
	end

	return ix.farm.CropMeetsNPK(crop, ix.farm.GetPlantSoilCell(zone, plant))
end
