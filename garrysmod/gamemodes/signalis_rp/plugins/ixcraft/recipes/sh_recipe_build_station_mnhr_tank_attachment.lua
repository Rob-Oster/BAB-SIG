RECIPE.name = "Special: Mechanized Tank Attachment"
RECIPE.description = "Build a back-mounted fluid tank with servoshell mount points."
RECIPE.model = "models/water tank/water tank.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 5,
	["mechanical_part_medium"] = 2,
	["packofnuts"] = 4,
	["screw"] = 4,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "mechanics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["metalworking"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.results = {}
RECIPE.craftingTime = 22
RECIPE.craftingActionText = "Assembling tank attachment..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/water tank/water tank.mdl",
	class = "ix_mnhr_tank_attachment",
	deconstructTool = "blowtorch",
}
