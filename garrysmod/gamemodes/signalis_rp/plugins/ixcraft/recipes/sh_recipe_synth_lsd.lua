RECIPE.name = "Synthesize LSD"
RECIPE.description = "Couple lysergic acid with diethylamine under phosphorus oxychloride activation."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select reagent bottles (lysergic acid, diethylamine, phosphorus oxychloride):"
RECIPE.thermoRequirements = {
	{ substance = "lysergic_acid", volume = 0.02 },
	{ substance = "diethylamine", volume = 0.03 },
	{ substance = "phosphorus_oxychloride", volume = 0.01 },
}
RECIPE.results = {
	["reagent_lsd"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 24
RECIPE.craftingTime = 35
RECIPE.craftingActionText = "Synthesizing LSD…"
RECIPE.craftingSoundLoop = {
	"ambient/machines/machine3.wav",
	"ambient/machines/machine4.wav",
}
RECIPE.craftingSoundLoopInterval = 2.5

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "chemistry_lab") then
		return false, "You need to be near a chemistry lab."
	end
end)
