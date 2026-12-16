RECIPE.name = "Pyrolyze Wood to Charcoal"
RECIPE.description = "Heat wood scrap in a controlled atmosphere to produce charcoal."
RECIPE.model = "models/coal/coal.mdl"
RECIPE.category = "Chemistry"
RECIPE.requirements = {
	["wood_scrap"] = 3,
}
RECIPE.fluidFillOnly = true
RECIPE.fluidResultText = "Select container(s) to store charcoal (0.35 L total):"
RECIPE.thermoResults = {
	{ substance = "charcoal", volume = 0.35 },
}
RECIPE.sfCraftSpecialty = "chemistry"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Pyrolyzing wood…"
RECIPE.craftingSoundLoop = {
	"ambient/fire/fire_small_loop1.wav",
	"ambient/fire/fire_small_loop2.wav",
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
