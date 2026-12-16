RECIPE.name = "Fabricate Hot Plate"
RECIPE.description = "Wire a compact electric heating plate from sheet stock, a component pack, and cable."
RECIPE.model = "models/maxofs2d/hover_plate.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 1,
	["eleccomp"] = 1,
	["electrical_cable"] = 1,
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.results = {}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Assembling hot plate..."
RECIPE.craftingSoundStart = {
	"buttons/button14.wav",
	"items/battery_pickup.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/spark1.wav",
	"ambient/energy/spark2.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
	"items/battery_pickup.wav",
}
RECIPE.build = {
	model = "models/maxofs2d/hover_plate.mdl",
	class = "ix_station_hot_plate",
	deconstructTool = "multi_purpose_toolkit",
}
