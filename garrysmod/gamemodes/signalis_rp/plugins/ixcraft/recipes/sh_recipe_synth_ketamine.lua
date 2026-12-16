RECIPE.name = "Freebase Ketamine"
RECIPE.description = "Neutralize ketamine hydrochloride with bicarbonate to yield ketamine base."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select ketamine hydrochloride and sodium bicarbonate bottles:"
RECIPE.thermoRequirements = {
	{ substance = "ketamine_hydrochloride", volume = 0.05 },
	{ substance = "sodium_bicarbonate", volume = 0.02 },
}
RECIPE.results = {
	["reagent_ketamine"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftRequirements = {
	["paramedicine"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Freebasing ketamine…"
RECIPE.craftingSoundLoop = {
	"ambient/machines/machine2.wav",
}
RECIPE.craftingSoundLoopInterval = 2

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "chemistry_lab") then
		return false, "You need to be near a chemistry lab."
	end
end)
