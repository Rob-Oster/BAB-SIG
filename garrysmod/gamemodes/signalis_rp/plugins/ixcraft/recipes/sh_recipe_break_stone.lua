RECIPE.name = "Break Stone"
RECIPE.description = "Chisel a stone into smaller pieces."
RECIPE.model = "models/props_mining/rock_caves01c.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["stone"] = 1,
}
RECIPE.tools = {
	"masonry_toolkit",
}
RECIPE.sfCraftSpecialty = "stoneworking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["small_stone"] = 4,
}
RECIPE.craftingTime = 8
RECIPE.craftingActionText = "Breaking stone into small pieces…"
RECIPE.craftingSoundStart = {
	"physics/concrete/concrete_impact_soft1.wav",
	"physics/concrete/concrete_impact_soft2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/concrete/concrete_scrape_rough_loop.wav",
}
RECIPE.craftingSoundLoopInterval = 1.1
RECIPE.craftingSoundFinish = {
	"physics/concrete/concrete_break2.wav",
}
