RECIPE.name = "Crush Raw Silica"
RECIPE.description = "Pulverize a chunk of raw silica into fine powder and pack it into your containers."
RECIPE.model = "models/props_debris/concrete_chunk05gib01.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["rawsilica"] = 1,
}
RECIPE.tools = {
	"smithinghammer",
}
RECIPE.sfCraftSpecialty = "stoneworking"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 14

RECIPE.fluidFillOnly = true
RECIPE.fluidRequirementText = "One unit of raw silica will be consumed from your inventory."
RECIPE.fluidResultText = "Select container(s) to store silica powder (16 L total):"
RECIPE.thermoResults = {
	{ substance = "silica_powder", volume = 16 },
}

RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Crushing raw silica…"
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
	"physics/concrete/concrete_break2.wav",
}
