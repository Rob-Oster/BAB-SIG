RECIPE.name = "Emplacement: Keule-L60 'Mace'"
RECIPE.description = "Assemble a Keule-L60 'Mace' 50mm anti-armour gun onto a reinforced emplacement mount and carriage."
RECIPE.model = "models/gredwitch/pak38/pak38_gun.mdl"
RECIPE.category = "Emplacement"
RECIPE.isBuild = true
RECIPE.requirements = {
	["emplacement_mount"] = 1,
	["gun_mace"] = 1,
	["mechanized_armor_plating"] = 1,
	["advanced_weapon_optic"] = 1,
	["mechanical_part_large"] = 1,
	["mechanical_part_medium"] = 2,
	["rubber"] = 4,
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
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Assembling Keule-L60 'Mace'..."
RECIPE.build = {
	model = "models/gredwitch/pak38/pak38_carriage_open.mdl",
	class = "ix_emp_mace",
	skipModel = true,
	deconstructTools = {"multi_purpose_toolkit", "blowtorch"},
	deconstructSkillRequirements = {
		["metalworking"] = 7,
	},
	deconstructReturns = {
		["emplacement_mount"] = 1,
		["gun_mace"] = 1,
	},
}
