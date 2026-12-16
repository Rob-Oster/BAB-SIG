RECIPE.name = "Fabricate Microwave"
RECIPE.description = "Assemble a sheet-metal microwave."
RECIPE.model = "models/microwave/microwave.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 2,
	["eleccomp"] = 2,
	["electrical_cable"] = 1,
	["safeswitch"] = 1,
}
RECIPE.tools = {
	"welder",
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["metalworking"] = 1,
}
RECIPE.sfCraftDC = 16
RECIPE.results = {}
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Assembling microwave..."
RECIPE.craftingSoundStart = {
	"buttons/button14.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/spark1.wav",
	"ambient/energy/spark2.wav",
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.75
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
	"items/battery_pickup.wav",
}
RECIPE.build = {
	model = "models/microwave/microwave.mdl",
	class = "ix_station_microwave",
	deconstructTool = "blowtorch",
}
