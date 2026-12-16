RECIPE.name = "Fabricate Hydraulic Press"
RECIPE.description = "Fabricate and install a heavy hydraulic press for metalwork."
RECIPE.model = "models/stanki/stampovka.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 4,
	["billetsteel"] = 9,
	["sensor"] = 1,
	["eleccomp"] = 1,
	["mechanical_part_large"] = 2,
	["mechanical_part_medium"] = 5,
	["mechanical_part_small"] = 5,
	["electrical_cable"] = 1,
	["row"] = 1,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.results = {}
RECIPE.craftingTime = 35
RECIPE.craftingActionText = "Assembling hydraulic press..."
RECIPE.build = {
	model = "models/stanki/stampovka.mdl",
	class = "ix_station_hydraulic_press",
	deconstructTool = "clawhammer",
}
