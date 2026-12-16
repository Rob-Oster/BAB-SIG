RECIPE.name = "Crate: Plastic"
RECIPE.description = "Heat-fuse plastic scrap into a molded storage crate, shaping walls and ribs by hand."
RECIPE.model = "models/plasticbox/plasticbox.mdl"
RECIPE.category = "Storage"
RECIPE.isBuild = true
RECIPE.requirements = {
	["plastic_scrap"] = 4,
}
RECIPE.tools = {
	"blowtorch",
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.results = {}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Molding plastic crate..."
RECIPE.craftingSoundStart = {
	"ambient/energy/weld1.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld2.wav",
	"physics/plastic/plastic_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 2
RECIPE.build = {
	model = "models/plasticbox/plasticbox.mdl",
	class = "ix_container",
	deconstructTool = "blowtorch",
}
