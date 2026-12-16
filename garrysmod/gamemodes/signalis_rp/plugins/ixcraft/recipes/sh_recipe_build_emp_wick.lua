RECIPE.name = "Emplacement: Docht-33 'Wick'"
RECIPE.description = "Mount a Docht-33 'Wick' water-jacketed machine gun on an emplacement tripod."
RECIPE.model = "models/gredwitch/vickers/vickers_gun.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_mount"] = 1,
	["gun_wick"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "construction"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 14
RECIPE.results = {}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Mounting Docht-33 'Wick'..."
RECIPE.build = {
	model = "models/gredwitch/vickers/vickers_tripod.mdl",
	class = "ix_emp_wick",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit"},
	deconstructReturns = {
		["emplacement_mount"] = 1,
		["gun_wick"] = 1,
	},
}
