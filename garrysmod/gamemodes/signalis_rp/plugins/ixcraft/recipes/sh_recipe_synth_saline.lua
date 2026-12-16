RECIPE.name = "Prepare Saline Solution"
RECIPE.description = "Dissolve salt into purified water to make a sterile isotonic saline."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select purified-water source bottle(s) (0.2 L total):"
RECIPE.thermoRequirements = {
	{ substance = "purified_water", volume = 0.2 },
}
RECIPE.requirements = {
	["salt"] = 1,
}
RECIPE.results = {
	["reagent_saline"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 14
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Preparing saline…"
RECIPE.craftingSoundLoop = {
	"ambient/water/water_splash1.wav",
	"ambient/water/water_splash2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "chemistry_lab") then
		return false, "You need to be near a chemistry lab."
	end
end)
