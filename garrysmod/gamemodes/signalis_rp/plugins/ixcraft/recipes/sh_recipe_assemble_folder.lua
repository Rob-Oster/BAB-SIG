RECIPE.name = "Assemble Folder"
RECIPE.description = "Score, fold, and crease two sheets of cardboard scrap into a plain document folder."
RECIPE.model = "models/eternalis/items/library/folder.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["cardboardscraps"] = 2,
}
RECIPE.results = {
	["folder"] = 1,
}
RECIPE.craftingTime = 6
RECIPE.craftingActionText = "Folding folder…"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard7.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 0.85
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break1.wav",
}
