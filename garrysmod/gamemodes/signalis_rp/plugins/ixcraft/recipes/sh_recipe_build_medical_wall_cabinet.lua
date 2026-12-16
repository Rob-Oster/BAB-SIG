RECIPE.name = "Medical: Wall Cabinet"
RECIPE.description = "Form a wall-mounted medical cabinet with latched doors and interior shelving."
RECIPE.model = "models/sig_medcabwall/sig_medcabwall.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 2,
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
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Assembling medical wall cabinet..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sig_medcabwall/sig_medcabwall.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
