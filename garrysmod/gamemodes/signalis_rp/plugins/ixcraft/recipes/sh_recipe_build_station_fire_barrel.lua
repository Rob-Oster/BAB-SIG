RECIPE.name = "Fabricate Fire Barrel"
RECIPE.description = "Cut and roll sheet metal into a standing burn barrel.."
RECIPE.model = "models/props_junk/barrel_fire.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 2,
}
RECIPE.tools = {
	"smithinghammer",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 11
RECIPE.results = {}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Forming fire barrel..."
RECIPE.craftingSoundStart = {
	"physics/metal/metal_barrel_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
	"physics/metal/metal_canister_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard3.wav",
	"buttons/button5.wav",
}
RECIPE.build = {
	model = "models/props_junk/barrel_fire.mdl",
	class = "ix_station_fire_barrel",
	deconstructTool = "clawhammer",
}
