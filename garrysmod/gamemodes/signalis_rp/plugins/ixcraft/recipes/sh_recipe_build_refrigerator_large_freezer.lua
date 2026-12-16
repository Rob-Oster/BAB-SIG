RECIPE.name = "Refrigerator: Large Freezer"
RECIPE.description = "Build a deep-freeze cabinet with reinforced seals and a high-draw refrigeration package."
RECIPE.model = "models/sig_fridgerb/sig_fridgerb.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 5,
	["eleccomp"] = 4,
	["mechanical_part_medium"] = 2,
	["mechanical_part_small"] = 2,
}
RECIPE.tools = {
	"blowtorch",
	"welder",
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.results = {}
RECIPE.craftingTime = 26
RECIPE.craftingActionText = "Assembling large freezer..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sig_fridgerb/sig_fridgerb.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
