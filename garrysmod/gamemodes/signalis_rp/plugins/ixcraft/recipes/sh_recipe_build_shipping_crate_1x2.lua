RECIPE.name = "Shipping Crate: 1x2 Unit"
RECIPE.description = "Cut and weld sheet panels into a compact stacked shipping crate unit for general storage."
RECIPE.model = "models/shelving 1x2/shelving 1x2.mdl"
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
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Welding shipping crate..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/shelving 1x2/shelving 1x2.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
