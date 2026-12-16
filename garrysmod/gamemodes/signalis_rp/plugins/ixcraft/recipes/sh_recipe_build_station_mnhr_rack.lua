RECIPE.name = "Station: Mechanized Servoshell Support Rack"
RECIPE.description = "Fabricate the heavy support frame and cradle used to store and service mechanized servoshells."
RECIPE.model = "models/mnhr_support/mnhr_support.mdl"
RECIPE.category = "Stations"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 6,
	["metal_beam"] = 2,
	["mechanical_part_large"] = 2,
	["mechanical_part_medium"] = 2,
	["packofnuts"] = 4,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.results = {}
RECIPE.craftingTime = 30
RECIPE.craftingActionText = "Assembling servoshell support rack..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/mnhr_support/mnhr_support.mdl",
	class = "ix_mnhr_rack",
	deconstructTool = "blowtorch",
}
