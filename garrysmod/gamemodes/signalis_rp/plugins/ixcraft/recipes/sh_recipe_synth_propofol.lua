RECIPE.name = "Compound Propofol"
RECIPE.description = "Emulsify phenol with amine and propylene gas into propofol lipid emulsion."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select reagent bottles (phenol, diethylamine, propylene):"
RECIPE.thermoRequirements = {
	{ substance = "phenol", volume = 0.06 },
	{ substance = "diethylamine", volume = 0.03 },
	{ substance = "propylene", volume = 0.02 },
}
RECIPE.results = {
	["reagent_propofol"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftRequirements = {
	["paramedicine"] = 1,
}
RECIPE.sfCraftDC = 21
RECIPE.craftingTime = 28
RECIPE.craftingActionText = "Compounding propofol…"
RECIPE.craftingSoundLoop = {
	"ambient/machines/machine2.wav",
	"ambient/machines/machine4.wav",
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
