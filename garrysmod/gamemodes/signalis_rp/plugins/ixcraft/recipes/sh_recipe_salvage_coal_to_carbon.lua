RECIPE.name = "Crush Coal into Carbon"
RECIPE.description = "Pound coal granules with a smithing hammer until they break down into finer carbon powder."
RECIPE.model = "models/props_debris/concrete_chunk05gib01.mdl"
RECIPE.category = "Salvage"
RECIPE.tools = {
	"smithinghammer",
}

RECIPE.fluidRequirementText = "Select container(s) holding coal (3 L total):"
RECIPE.fluidResultText = "Select container(s) to store carbon (2 L total):"
RECIPE.thermoRequirements = {
	{ substance = "coal", volume = 3 },
}
RECIPE.thermoResults = {
	{ substance = "carbon", volume = 2 },
}

RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Crushing coal…"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_sheet_impact_hard2.wav",
	"physics/metal/metal_sheet_impact_hard3.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_hard1.wav",
	"physics/metal/metal_canister_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.1
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_canister_impact_hard3.wav",
}
