RECIPE.name = "Synthesize Epinephrine"
RECIPE.description = "Oxidize phenol and finish in saline to yield epinephrine solution."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select reagent bottles (phenol, nitric acid, saline):"
RECIPE.thermoRequirements = {
	{ substance = "phenol", volume = 0.03 },
	{ substance = "nitric_acid", volume = 0.01 },
	{ substance = "saline", volume = 0.05 },
}
RECIPE.results = {
	["reagent_epinephrine"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftRequirements = {
	["paramedicine"] = 1,
}
RECIPE.sfCraftDC = 19
RECIPE.craftingTime = 25
RECIPE.craftingActionText = "Synthesizing epinephrine…"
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
