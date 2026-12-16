RECIPE.name = "Blend Black Powder"
RECIPE.description = "Mix charcoal, sulfur powder, and saltpeter into traditional black powder."
RECIPE.model = "models/gunpowder_gewehre.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select charcoal, sulfur powder, and saltpeter sources:"
RECIPE.thermoRequirements = {
	{ substance = "charcoal", volume = 0.12 },
	{ substance = "sulfur_powder", volume = 0.06 },
	{ substance = "potassium_nitrate", volume = 0.12 },
}
RECIPE.results = {
	["black_powder"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Blending black powder…"
RECIPE.craftingSoundLoop = {
	"physics/plastic/plastic_barrel_impact_soft1.wav",
	"physics/sand/sand_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.4

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "chemistry_lab") then
		return false, "You need to be near a chemistry lab."
	end
end)
