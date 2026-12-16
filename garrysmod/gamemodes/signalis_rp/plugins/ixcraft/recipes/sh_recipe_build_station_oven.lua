RECIPE.name = "Fabricate Oven"
RECIPE.description = "Weld an insulated sheet-metal oven cabinet and wire the heating elements, thermostat, and power feed."
RECIPE.model = "models/sig_furnace/sig_furnace.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 4,
	["eleccomp"] = 2,
	["electrical_cable"] = 2,
	["relay"] = 1,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["electronics"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.results = {}
RECIPE.craftingTime = 22
RECIPE.craftingActionText = "Assembling oven..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"ambient/energy/spark1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"buttons/button5.wav",
}
RECIPE.build = {
	model = "models/sig_furnace/sig_furnace.mdl",
	class = "ix_station_oven",
	deconstructTool = "blowtorch",
}
