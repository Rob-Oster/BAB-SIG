RECIPE.name = "Grind Coffee"
RECIPE.description = "Pound a few coffee beans with a hammer and collect the grounds in a baggie. Yields four portions of ground coffee."
RECIPE.model = "models/eternalis/items/goods/baggie.mdl"
RECIPE.category = "Cooking"
RECIPE.requirements = {
	["coffeebag"] = 1,
}
RECIPE.tools = {
	{ "clawhammer", "smithinghammer" },
	"baggie",
}
RECIPE.results = {
	["coffeepot"] = 4,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Grinding coffee…"
RECIPE.craftingSoundStart = {
	"player/items/pain_pills/pills_deploy_3.wav",
}
RECIPE.craftingSoundLoop = {
	"uh/pickup/bandage.wav",
}
RECIPE.craftingSoundLoopInterval = 0.7
RECIPE.craftingSoundFinish = {
	"uh/pickup/medkit.wav",
}