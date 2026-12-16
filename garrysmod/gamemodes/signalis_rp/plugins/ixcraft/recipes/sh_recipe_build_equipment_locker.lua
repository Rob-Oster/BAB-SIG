RECIPE.name = "Special: Equipment Locker"
RECIPE.description = "Lay out stiffened panels, weld the joints, and do a good metalworking job."
RECIPE.model = "models/kali/props/cases/hard case b.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["sheet_metal"] = 4,
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.results = {}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Welding equipment locker..."
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/kali/props/cases/hard case b.mdl",
	class = "ix_contplus_locker",
	setup = function(ent, client, recipe)
		ent.ixLockerDefId = "hard_case_b"
	end,
	deconstructTool = "blowtorch",
}
