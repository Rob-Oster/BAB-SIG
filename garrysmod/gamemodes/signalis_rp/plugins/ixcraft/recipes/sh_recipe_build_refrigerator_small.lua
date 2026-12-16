RECIPE.name = "Refrigerator: Small"
RECIPE.description = "Form an insulated metal cabinet with a compressor."
RECIPE.model = "models/sig_fridgers/sig_fridgers.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 3,
	["eleccomp"] = 2,
	["mechanical_part_small"] = 1,
}
RECIPE.tools = {
	"blowtorch",
	"welder",
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 11
RECIPE.results = {}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Assembling refrigerator..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sig_fridgers/sig_fridgers.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
