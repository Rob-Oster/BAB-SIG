RECIPE.name = "Medical: Rolling Cabinet"
RECIPE.description = "Assemble a wheeled medical cabinet with drawer slides and caster mounts."
RECIPE.model = "models/sig_medhting/sig_medhting.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 3,
	["mechanical_part_small"] = 2,
	["screw"] = 4,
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
RECIPE.craftingActionText = "Assembling medical rolling cabinet..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sig_medhting/sig_medhting.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
