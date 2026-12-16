RECIPE.name = "Emplacement: Zwei-Funfzig 'Braun'"
RECIPE.description = "Seat a Zwei-Funfzig 'Braun' heavy machine gun on a Nation emplacement mount."
RECIPE.model = "models/gredwitch/m2browning/m2_gun.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_mount"] = 1,
	["gun_braun"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "construction"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 14
RECIPE.results = {}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Mounting Zwei-Funfzig 'Braun'..."
RECIPE.build = {
	model = "models/gredwitch/m2browning/m2_tripod.mdl",
	class = "ix_emp_braun",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit"},
	deconstructReturns = {
		["emplacement_mount"] = 1,
		["gun_braun"] = 1,
	},
}
