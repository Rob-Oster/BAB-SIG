RECIPE.name = "Nitration: Trinitrotoluene"
RECIPE.description = "Nitrate toluene with mixed acid to produce trinitrotoluene crystals."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select reagent bottles (toluene, nitric acid, sulfuric acid):"
RECIPE.thermoRequirements = {
	{ substance = "toluene", volume = 0.08 },
	{ substance = "nitric_acid", volume = 0.04 },
	{ substance = "sulfuric_acid", volume = 0.04 },
}
RECIPE.results = {
	["reagent_trinitrotoluene"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 23
RECIPE.craftingTime = 32
RECIPE.craftingActionText = "Nitrating toluene…"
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
