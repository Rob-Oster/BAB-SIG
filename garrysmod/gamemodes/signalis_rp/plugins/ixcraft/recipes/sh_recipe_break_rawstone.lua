RECIPE.name = "Break Raw Stone"
RECIPE.description = "Split a boulder into workable large stones with a sledgehammer and chisel. Takes some skill to get it even."
RECIPE.model = "models/props_mining/rock_caves01a.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["rawstone"] = 1,
}
RECIPE.tools = {
	"sledgehammer",
	"masonry_toolkit",
}
RECIPE.sfCraftSpecialty = "stoneworking"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 23
RECIPE.results = {
	["large_stone"] = 4,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Breaking raw stone apart…"
RECIPE.craftingSoundStart = {
	"physics/concrete/concrete_impact_hard1.wav",
	"physics/concrete/concrete_impact_hard2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/concrete/concrete_break2.wav",
	"physics/concrete/concrete_break3.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/concrete/concrete_break3.wav",
}
