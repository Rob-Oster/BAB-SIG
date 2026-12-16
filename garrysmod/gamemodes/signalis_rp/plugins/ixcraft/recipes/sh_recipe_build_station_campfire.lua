RECIPE.name = "Construct Campfire"
RECIPE.description = "Ring stones around a scrappy pile of wood for a crude cooking fire."
RECIPE.model = "models/vj_base/fireplace.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["stone"] = 10,
	["wood_scrap"] = 2,
}
RECIPE.sfCraftSpecialty = "construction"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 11
RECIPE.results = {}
RECIPE.craftingTime = 8
RECIPE.craftingActionText = "Building campfire..."
RECIPE.craftingSoundStart = {
	"physics/concrete/concrete_impact_soft1.wav",
	"physics/wood/wood_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/concrete/concrete_impact_soft2.wav",
	"physics/wood/wood_box_impact_hard1.wav",
	"physics/wood/wood_plank_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/concrete/concrete_break2.wav",
	"ambient/fire/mtov_flame2.wav",
}
RECIPE.build = {
	model = "models/vj_base/fireplace.mdl",
	class = "ix_station_campfire",
	deconstructTool = "sledgehammer",
}
