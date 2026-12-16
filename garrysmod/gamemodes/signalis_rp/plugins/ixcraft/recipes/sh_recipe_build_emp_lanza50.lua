RECIPE.name = "Emplacement: Lanza-50 Cannon"
RECIPE.description = "Install a Lanza-50 Cannon onto an armored pedestal mount."
RECIPE.model = "models/gredwitch/kwk/kwk_gun.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_mount"] = 1,
	["gun_lanza50"] = 1,
	["mechanized_armor_plating"] = 1,
	["advanced_weapon_optic"] = 1,
	["mechanical_part_large"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
	"welder",
	"blowtorch",
	"smithinghammer",
}
RECIPE.sfCraftSpecialty = "mechanics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.results = {}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Installing Lanza-50..."
RECIPE.build = {
	model = "models/gredwitch/kwk/kwk_base.mdl",
	class = "ix_emp_lanza50",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit", "blowtorch"},
	deconstructSkillRequirements = {
		["metalworking"] = 7,
	},
	deconstructReturns = {
		["emplacement_mount"] = 1,
		["gun_lanza50"] = 1,
	},
}
