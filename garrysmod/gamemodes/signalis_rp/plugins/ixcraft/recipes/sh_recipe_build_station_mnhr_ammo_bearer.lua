RECIPE.name = "Special: Servoshell Munitions Module"
RECIPE.description = "Build a reinforced back-mounted magazine for MNHR servoshells, intended to carry bulk ammunition."
RECIPE.model = "models/cod_reinforcedcrate.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 6,
	["mechanical_part_medium"] = 2,
	["packofnuts"] = 4,
	["screw"] = 4,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "mechanics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["metalworking"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.results = {}
RECIPE.craftingTime = 24
RECIPE.craftingActionText = "Assembling Servoshell Munitions Module..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/cod_reinforcedcrate.mdl",
	class = "ix_mnhr_ammo_bearer",
	deconstructTool = "blowtorch",
}
