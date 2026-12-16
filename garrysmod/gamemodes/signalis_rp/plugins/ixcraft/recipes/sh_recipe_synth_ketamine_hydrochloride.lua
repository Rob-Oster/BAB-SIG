RECIPE.name = "Synthesize Ketamine Hydrochloride"
RECIPE.description = "React cyclopentyl bromide with methylamine and quench with hydrochloric acid."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select reagent bottles (cyclopentyl bromide, methylamine, hydrochloric acid):"
RECIPE.thermoRequirements = {
	{ substance = "cyclopentyl_bromide", volume = 0.04 },
	{ substance = "methylamine", volume = 0.03 },
	{ substance = "hydrochloric_acid", volume = 0.02 },
}
RECIPE.results = {
	["reagent_ketamine_hydrochloride"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftRequirements = {
	["paramedicine"] = 1,
}
RECIPE.sfCraftDC = 20
RECIPE.craftingTime = 26
RECIPE.craftingActionText = "Synthesizing ketamine hydrochloride…"
RECIPE.craftingSoundLoop = {
	"ambient/machines/machine1.wav",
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
