RECIPE.name = "Nitration: Nitrocellulose"
RECIPE.description = "Treat cellulose pulp with mixed acid to produce nitrocellulose guncotton."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select cellulose pulp, nitric acid, and sulfuric acid bottles:"
RECIPE.thermoRequirements = {
	{ substance = "cellulose_pulp", volume = 0.15 },
	{ substance = "nitric_acid", volume = 0.08 },
	{ substance = "sulfuric_acid", volume = 0.04 },
}
RECIPE.results = {
	["reagent_nitrocellulose"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 19
RECIPE.craftingTime = 22
RECIPE.craftingActionText = "Nitrating cellulose…"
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
