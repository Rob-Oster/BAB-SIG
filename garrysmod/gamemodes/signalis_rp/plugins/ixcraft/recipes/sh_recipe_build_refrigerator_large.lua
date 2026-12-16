RECIPE.name = "Refrigerator: Large"
RECIPE.description = "Fabricate a tall refrigerated cabinet with heavier sheetwork and a full cooling harness."
RECIPE.model = "models/det_kitchen_tall_freeze/det_kitchen_tall_freeze.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 5,
	["eleccomp"] = 3,
	["mechanical_part_medium"] = 1,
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
RECIPE.craftingTime = 24
RECIPE.craftingActionText = "Assembling large refrigerator..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/det_kitchen_tall_freeze/det_kitchen_tall_freeze.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
