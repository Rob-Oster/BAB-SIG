RECIPE.name = "Shipping Crate: 1x3 Unit"
RECIPE.description = "Fabricate a taller single-wide shipping crate stack from sheet metal panels."
RECIPE.model = "models/shelving 1x3/shelving 1x3.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 3,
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
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Welding shipping crate..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/shelving 1x3/shelving 1x3.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
