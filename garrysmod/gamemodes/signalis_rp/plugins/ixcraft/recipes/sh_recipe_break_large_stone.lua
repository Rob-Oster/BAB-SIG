RECIPE.name = "Break Large Stones"
RECIPE.description = "Chip two large stones down into workable stone hunks."
RECIPE.model = "models/props_junk/rock001a.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["large_stone"] = 2,
}
RECIPE.tools = {
	"sledgehammer",
	"masonry_toolkit",
}
RECIPE.sfCraftSpecialty = "stoneworking"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 18
RECIPE.results = {
	["stone"] = 5,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Breaking large stones down…"
RECIPE.craftingSoundStart = {
	"physics/concrete/concrete_impact_hard1.wav",
	"physics/concrete/concrete_impact_hard2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/concrete/concrete_break2.wav",
	"physics/concrete/concrete_scrape_rough_loop.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/concrete/concrete_break2.wav",
}
