RECIPE.name = "Assemble Cardboard Box, Medium"
RECIPE.description = "Fold and tape scrap cardboard into a medium shipping box."
RECIPE.model = "models/cardboardboxmid/cardboardboxmid.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["cardboardscraps"] = 6,
}
RECIPE.results = {
	["cardboxmid"] = 1,
}

RECIPE.craftingTime = 2
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard7.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break3.wav",
	"physics/cardboard/cardboard_box_break2.wav",
	"physics/cardboard/cardboard_box_break1.wav",
}
