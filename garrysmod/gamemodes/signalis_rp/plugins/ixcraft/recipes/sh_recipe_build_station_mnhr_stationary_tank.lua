RECIPE.name = "Special: Stationary Tank"
RECIPE.description = "A large stationary tank for storing substances in bulk."
RECIPE.model = "models/water tank/water tank.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 12,
	["mechanical_part_medium"] = 3,
	["packofnuts"] = 6,
	["screw"] = 6,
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
RECIPE.sfCraftDC = 16
RECIPE.results = {}
RECIPE.craftingTime = 28
RECIPE.craftingActionText = "Assembling stationary tank..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/water tank/water tank.mdl",
	class = "ix_mnhr_stationary_tank",
	deconstructTool = "blowtorch",
}
