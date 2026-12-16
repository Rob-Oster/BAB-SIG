RECIPE.name = "Mill Sulfur Powder"
RECIPE.description = "Grind and sift elemental sulfur into fine powder."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select a bottle holding elemental sulfur (0.1 L):"
RECIPE.thermoRequirements = {
	{ substance = "sulfur", volume = 0.1 },
}
RECIPE.results = {
	["reagent_sulfur_powder"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Milling sulfur…"
RECIPE.craftingSoundLoop = {
	"physics/concrete/concrete_break2.wav",
	"physics/concrete/concrete_break3.wav",
}
RECIPE.craftingSoundLoopInterval = 1.2

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "chemistry_lab") then
		return false, "You need to be near a chemistry lab."
	end
end)
