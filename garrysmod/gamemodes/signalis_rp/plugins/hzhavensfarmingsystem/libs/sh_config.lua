ix.farm = ix.farm or {}

ix.farm.FERTILITY_PLAYER_WIDTH = 32
ix.farm.FERTILITY_REGION_PLAYERS = 2 -- 2x2 players standing in a square (~64u side)
ix.farm.FERTILITY_REGION_SIDE = ix.farm.FERTILITY_PLAYER_WIDTH * ix.farm.FERTILITY_REGION_PLAYERS
ix.farm.FERTILITY_AREA_TARGET = ix.farm.FERTILITY_REGION_SIDE * ix.farm.FERTILITY_REGION_SIDE
ix.farm.FERTILITY_AREA_MIN = math.floor((ix.farm.FERTILITY_REGION_SIDE * 0.85) ^ 2)
ix.farm.FERTILITY_AREA_MAX = math.ceil((ix.farm.FERTILITY_REGION_SIDE * 1.15) ^ 2)
ix.farm.FERTILITY_VERSION = 15
ix.farm.FERTILITY_VORONOI_LLOYD_ITERATIONS = 8
ix.farm.LARGE_PLANT_DISEASE_MULT = 0.35

-- Legacy constant kept for old save normalization only.
ix.farm.CELL_SIZE = 100
ix.farm.FERTILITY_JUMP_MAX = 10
ix.farm.PLANT_CLASS = "ix_farm_plant"
ix.farm.SKILL_KEY = "plants"
ix.farm.SKILL_WATER_TARGET = 2
ix.farm.SKILL_ANALYZER_DETAIL = 1
ix.farm.POISON_POTATO_SKILL_REVEAL = 5

ix.farm.WATER_SUBSTANCES = {
	purified_water = true,
	water = true,
	dirty_water = true,
}

-- Loaded before other libs (Helix IncludeDir is alphabetical); sh_crops.lua needs these at parse time.
ix.farm.STAGE = {
	PLANTED = "planted",
	SEEDLING = "seedling",
	YOUNG = "young",
	MATURE = "mature",
	BLOOMING = "blooming",
	AGING = "aging",
	ROTTEN = "rotten",
}

ix.farm.STAGE_ORDER = {
	ix.farm.STAGE.PLANTED,
	ix.farm.STAGE.SEEDLING,
	ix.farm.STAGE.YOUNG,
	ix.farm.STAGE.MATURE,
	ix.farm.STAGE.BLOOMING,
	ix.farm.STAGE.AGING,
	ix.farm.STAGE.ROTTEN,
}

ix.farm.STAGE_INDEX = {}

for i, id in ipairs(ix.farm.STAGE_ORDER) do
	ix.farm.STAGE_INDEX[id] = i
end

ix.farm.NET = {
	SYNC_ZONES = "ixFarmSyncZones",
	SYNC_ZONE = "ixFarmSyncZone",
	SYNC_ZONE_CELLS = "ixFarmSyncZoneCells",
	SYNC_ZONE_END = "ixFarmSyncZoneEnd",
	REMOVE_ZONE = "ixFarmRemoveZone",
	PLANT_DEBUG = "ixFarmPlantDebug",
	PLANT_INTERACT = "ixFarmPlantInteract",
	OPEN_WATER = "ixFarmOpenWater",
	OPEN_WATER_PICK = "ixFarmOpenWaterPick",
	WATER_CONFIRM = "ixFarmWaterConfirm",
	WATER_MODE = "ixFarmWaterMode",
	WATER_DEPOSIT = "ixFarmWaterDeposit",
	ANALYZE = "ixFarmAnalyze",
	TOOL_DRAFT = "ixFarmToolDraft",
}
