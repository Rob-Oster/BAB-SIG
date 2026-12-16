RECIPE.name = "Assemble Confidential Folder"
RECIPE.description = "Fold a folder from cardboard scrap and ink a confidential stamp across the cover with a pen."
RECIPE.model = "models/eternalis/items/library/folder.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["cardboardscraps"] = 2,
}
RECIPE.tools = {
	"pen",
}
RECIPE.results = {
	["folder_confidential"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Stamping confidential folder…"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break1.wav",
}
