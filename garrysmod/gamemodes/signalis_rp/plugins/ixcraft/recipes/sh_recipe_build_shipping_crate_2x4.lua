RECIPE.name = "Shipping Crate: 2x4 Unit"
RECIPE.description = "Build the largest double-wide shipping crate stack for warehouse-scale storage."
RECIPE.model = "models/shelving 2x4/shelving 2x4.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 6,
	["packofnuts"] = 4,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.results = {}
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Welding shipping crate..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/shelving 2x4/shelving 2x4.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
