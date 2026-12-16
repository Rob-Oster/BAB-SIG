RECIPE.name = "Emplacement: Qinaide-108 'Darling'"
RECIPE.description = "Bolt a Qinaide-108 'Darling' heavy machine gun onto an emplacement mount."
RECIPE.model = "models/gredwitch/dhsk/dhsk_gun.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_mount"] = 1,
	["gun_darling"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "construction"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 14
RECIPE.results = {}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Mounting Qinaide-108 'Darling'..."
RECIPE.build = {
	model = "models/gredwitch/dhsk/dhsk_tripod.mdl",
	class = "ix_emp_darling",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit"},
	deconstructReturns = {
		["emplacement_mount"] = 1,
		["gun_darling"] = 1,
	},
}
