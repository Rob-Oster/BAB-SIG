RECIPE.name = "Synthesize Morphine Sulfate"
RECIPE.description = "Acetylate phenol and sulfonate the product into morphine sulfate solution."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select reagent bottles (phenol, acetic anhydride, sulfuric acid):"
RECIPE.thermoRequirements = {
	{ substance = "phenol", volume = 0.04 },
	{ substance = "acetic_anhydride", volume = 0.02 },
	{ substance = "sulfuric_acid", volume = 0.02 },
}
RECIPE.results = {
	["reagent_morphine_sulfate"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftRequirements = {
	["paramedicine"] = 1,
}
RECIPE.sfCraftDC = 20
RECIPE.craftingTime = 30
RECIPE.craftingActionText = "Synthesizing morphine sulfate…"
RECIPE.craftingSoundLoop = {
	"ambient/machines/machine1.wav",
	"ambient/machines/machine3.wav",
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
