RECIPE.name = "Assemble Cardboard Box, Small"
RECIPE.description = "Fold and tape scrap cardboard into a small shipping box."
RECIPE.model = "models/cardboardboxsmall/cardboardboxsmall.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["cardboardscraps"] = 4,
}
RECIPE.results = {
	["cardboxsmall"] = 1,
}

RECIPE.craftingTime = 1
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
