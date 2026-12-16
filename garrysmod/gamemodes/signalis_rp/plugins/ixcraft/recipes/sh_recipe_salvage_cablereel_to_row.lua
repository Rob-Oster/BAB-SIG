RECIPE.name = "Strip Cable Reel to Reel Wire"
RECIPE.description = "Break down a cable reel and reclaim five reels of wire."
RECIPE.model = "models/mosi/fallout4/props/junk/components/fiberoptic.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["cablereel"] = 1,
}
RECIPE.results = {
	["row"] = 5,
}
RECIPE.craftingTime = 8
RECIPE.craftingActionText = "Stripping cable reel..."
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
