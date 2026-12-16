RECIPE.name = "Filing Cabinet: Large"
RECIPE.description = "Fabricate a bank of metal filing cabinets with shared framing and drawer hardware."
RECIPE.model = "models/props/signalis_props_largefilecab/signalis_props_largefilecab.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 6,
	["screw"] = 8,
	["packofnuts"] = 2,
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
RECIPE.craftingActionText = "Assembling large filing cabinets..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/props/signalis_props_largefilecab/signalis_props_largefilecab.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
