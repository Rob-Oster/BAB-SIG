RECIPE.name = "Mix Thermite"
RECIPE.description = "Blend iron oxide and aluminum powder into thermite incendiary."
RECIPE.model = "models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select iron oxide and aluminum powder bottles:"
RECIPE.thermoRequirements = {
	{ substance = "iron_oxide", volume = 0.12 },
	{ substance = "aluminum_powder", volume = 0.08 },
}
RECIPE.results = {
	["reagent_thermite"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.craftingTime = 15
RECIPE.craftingActionText = "Mixing thermite…"
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_canister_impact_soft2.wav",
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
