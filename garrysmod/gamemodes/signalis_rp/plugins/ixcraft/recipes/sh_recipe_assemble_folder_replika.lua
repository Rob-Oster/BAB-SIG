RECIPE.name = "Assemble Replica Folder"
RECIPE.description = "Fold a folder from cardboard scrap, then pencil in replica markings along the spine and tab."
RECIPE.model = "models/eternalis/items/library/folder.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["cardboardscraps"] = 2,
}
RECIPE.tools = {
	"pencil",
}
RECIPE.results = {
	["folder_replika"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Marking replica folder…"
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
