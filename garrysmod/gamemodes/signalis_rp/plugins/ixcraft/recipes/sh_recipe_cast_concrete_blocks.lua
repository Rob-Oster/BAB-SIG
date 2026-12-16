RECIPE.name = "Cast Concrete Blocks"
RECIPE.description = "Mix a bag of dry concrete with water (4 L purified or 8 L potable) and mold it into three stacks of blocks."
RECIPE.model = "models/mosi/fallout4/props/junk/components/concrete.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["bag_of_concrete"] = 1,
}
RECIPE.requirementAlternatives = {
	{
		{ substance = "purified_water", volume = 4 }, -- 4 L purified
		{ substance = "water", volume = 8 },           -- 8 L potable
	},
}
RECIPE.tools = {
	"masonry_toolkit",
}
-- Craft results are unit counts (not whole stacks). concrete_block stacklimit is 5, so 15 = 3 full stacks.
RECIPE.results = {
	["concrete_block"] = 15,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Mixing and casting concrete blocks…"
RECIPE.craftingSoundStart = {
	"ambient/water/water_splash1.wav",
	"physics/concrete/concrete_break2.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/water/water_splash2.wav",
	"physics/concrete/concrete_impact_soft1.wav",
	"physics/concrete/concrete_impact_soft2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.craftingSoundFinish = {
	"physics/concrete/concrete_break3.wav",
}
