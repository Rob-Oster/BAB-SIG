RECIPE.name = "Fabricate Electronics Workbench"
RECIPE.description = "Assemble a full electronics workbench with bench power, tooling mounts, and precision layout for circuit work."
RECIPE.model = "models/misc/signalis_misc_tinkerstation/signalis_misc_tinkerstation.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 2,
	["electrical_cable"] = 4,
	["eleccomp"] = 2,
	["adv_eleccomp"] = 1,
	["sensor"] = 1,
	["relay"] = 2,
}
RECIPE.tools = {
	"blowtorch",
	"multi_purpose_toolkit",
	"metalworkkit",
	"smithinghammer",
	"smithing_tongs",
	"multimeter",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["construction"] = 1,
}
RECIPE.sfCraftDC = 15
RECIPE.results = {}
RECIPE.craftingTime = 25
RECIPE.craftingActionText = "Assembling electronics workbench..."
RECIPE.build = {
	model = "models/misc/signalis_misc_tinkerstation/signalis_misc_tinkerstation.mdl",
	class = "ix_station_electronics_workbench",
	deconstructTool = "clawhammer",
}
