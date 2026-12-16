RECIPE.name = "Fabricate Wood Stove"
RECIPE.description = "Weld a sheet-metal firebox and flue into a standing wood stove."
RECIPE.model = "models/hunter_expanded/furniture/fireplace.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 4,
	["packofnuts"] = 2,
}
RECIPE.tools = {
	"smithinghammer",
	"welder",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {}
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Welding wood stove..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"buttons/button5.wav",
}
RECIPE.build = {
	model = "models/hunter_expanded/furniture/fireplace.mdl",
	class = "ix_station_wood_stove",
	deconstructTool = "blowtorch",
}
