RECIPE.name = "Shelf: Plastic"
RECIPE.description = "Heat-form plastic scrap into a freestanding shelf frame for open storage."
RECIPE.model = "models/sigplasticrack/sigplasticrack.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["plastic_scrap"] = 6,
}
RECIPE.tools = {
	"blowtorch",
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.results = {}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Molding plastic shelf..."
RECIPE.craftingSoundStart = {
	"ambient/energy/weld1.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld2.wav",
	"physics/plastic/plastic_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/sigplasticrack/sigplasticrack.mdl",
	class = "ix_buildable",
	deconstructTool = "blowtorch",
}
