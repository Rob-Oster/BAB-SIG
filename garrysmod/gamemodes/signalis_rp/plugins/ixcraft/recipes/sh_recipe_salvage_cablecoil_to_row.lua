RECIPE.name = "Strip Cable Coil to Reel Wire"
RECIPE.description = "Unwind and strip a cable coil down into individual reels of usable wire."
RECIPE.model = "models/mosi/fallout4/props/junk/components/fiberoptic.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["cablecoil"] = 1,
}
RECIPE.results = {
	["row"] = 15,
}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Stripping cable coil..."
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"buttons/lever2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"buttons/lever5.wav",
	"buttons/lever6.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"buttons/button5.wav",
}
