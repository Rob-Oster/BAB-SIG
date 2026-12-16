RECIPE.name = "Footlocker"
RECIPE.description = "Fold and rivet a personal metal footlocker with a hinged lid."
RECIPE.model = "models/sig_cabinet/sig_cabinet.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 2,
	["packofnuts"] = 2,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 11
RECIPE.results = {}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Assembling footlocker..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sig_cabinet/sig_cabinet.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
