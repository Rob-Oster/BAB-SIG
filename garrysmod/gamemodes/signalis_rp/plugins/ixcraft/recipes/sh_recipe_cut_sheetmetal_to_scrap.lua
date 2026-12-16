RECIPE.name = "Cut Sheet Metal to Scrap"
RECIPE.description = "Use a blowtorch or angle grinder to cut a sheet metal panel into four salvageable scrap pieces."
RECIPE.model = "models/props_debris/metal_panel02a.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["sheet_metal"] = 1,
}
RECIPE.tools = {
	{ "blowtorch", "anggrind" },
}
RECIPE.results = {
	["scrapmetal"] = 4,
}
RECIPE.craftingTime = 5
RECIPE.craftingActionText = "Cutting sheet metal…"
RECIPE.craftingSoundStart = {
	"ambient/energy/spark1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"ambient/energy/spark2.wav",
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"physics/metal/metal_box_impact_soft1.wav",
}