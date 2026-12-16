RECIPE.name = "Shipping Crate: 2x3 Unit"
RECIPE.description = "Fabricate a double-wide, mid-height shipping crate assembly."
RECIPE.model = "models/shelving 2x3/shelving 2x3.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 5,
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
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Welding shipping crate..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/shelving 2x3/shelving 2x3.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
