RECIPE.name = "Shipping Crate: 2x2 Unit"
RECIPE.description = "Weld a double-wide shipping crate stack for wider palletized storage."
RECIPE.model = "models/shelving 2x2/shelving 2x2.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 4,
	["packofnuts"] = 3,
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
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Welding shipping crate..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/shelving 2x2/shelving 2x2.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
