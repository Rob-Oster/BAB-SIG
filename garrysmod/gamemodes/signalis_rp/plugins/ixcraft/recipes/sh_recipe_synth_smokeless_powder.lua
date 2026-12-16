RECIPE.name = "Blend Smokeless Powder"
RECIPE.description = "Stabilize nitrocellulose with acetone into double-base smokeless propellant."
RECIPE.model = "models/gunpowder_gewehre.mdl"
RECIPE.category = "Chemistry"
RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select nitrocellulose and acetone bottles:"
RECIPE.thermoRequirements = {
	{ substance = "nitrocellulose", volume = 0.25 },
	{ substance = "acetone", volume = 0.05 },
}
RECIPE.results = {
	["gunpowders"] = 1,
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 18
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Blending smokeless powder…"
RECIPE.craftingSoundLoop = {
	"physics/plastic/plastic_barrel_impact_soft1.wav",
	"physics/plastic/plastic_barrel_impact_soft2.wav",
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
