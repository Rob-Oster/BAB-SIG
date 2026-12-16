RECIPE.name = "Filing Cabinet: Small"
RECIPE.description = "Stamp and assemble a metal filing cabinet with sliding drawer runners."
RECIPE.model = "models/sig_filecab/sig_filecab.mdl"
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
RECIPE.craftingActionText = "Assembling filing cabinet..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sig_filecab/sig_filecab.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
