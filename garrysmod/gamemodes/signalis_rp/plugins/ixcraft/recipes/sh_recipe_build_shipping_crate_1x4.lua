RECIPE.name = "Shipping Crate: 1x4 Unit"
RECIPE.description = "Assemble a full-height single-wide shipping crate column for bulk storage."
RECIPE.model = "models/shelving 1x4/shelving 1x4.mdl"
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
	model = "models/shelving 1x4/shelving 1x4.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
