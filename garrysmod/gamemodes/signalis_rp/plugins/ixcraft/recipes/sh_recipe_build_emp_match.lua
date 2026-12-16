RECIPE.name = "Emplacement: Maschinengewehr-355 'Match' (Tripod)"
RECIPE.description = "Bolt a Maschinengewehr-355 'Match' onto a collapsible Nation emplacement mount."
RECIPE.model = "models/gredwitch/mg15/mg15_gun.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_mount"] = 1,
	["gun_match"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "construction"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 14
RECIPE.results = {}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Mounting Maschinengewehr-355 'Match'..."
RECIPE.build = {
	model = "models/gredwitch/mg81z/mg81z_tripod.mdl",
	class = "ix_emp_match",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit"},
	deconstructReturns = {
		["emplacement_mount"] = 1,
		["gun_match"] = 1,
	},
}
