RECIPE.name = "Special: Mechanized Cargo Attachment"
RECIPE.description = "Build a reinforced cargo box with custom mount points as a mechanized servoshell attachment."
RECIPE.model = "models/misc/signalis_misc_ei_ckitbig/signalis_misc_ei_ckitbig.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 4,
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
RECIPE.craftingActionText = "Assembling cargo attachment..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/misc/signalis_misc_ei_ckitbig/signalis_misc_ei_ckitbig.mdl",
	class = "ix_mnhr_cargo_attachment",
	deconstructTool = "blowtorch",
}
