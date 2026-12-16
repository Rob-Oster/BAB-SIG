RECIPE.name = "Emplacement: Maschinengewehr-355 'Match' (Bipod)"
RECIPE.description = "Clamp a Maschinengewehr-355 'Match' onto a light bipod for low-profile sustained fire."
RECIPE.model = "models/gredwitch/mg15/mg15_gun_bipod.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_bipod"] = 1,
	["gun_match"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "construction"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 14
RECIPE.results = {}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Mounting Maschinengewehr-355 'Match' bipod..."
RECIPE.build = {
	model = "models/gredwitch/mg34/bipod.mdl",
	class = "ix_emp_match_bipod",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit"},
	deconstructReturns = {
		["emplacement_bipod"] = 1,
		["gun_match"] = 1,
	},
}
