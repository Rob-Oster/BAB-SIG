RECIPE.name = "Carve Pencil"
RECIPE.description = "Whittle a wood scrap to a point over a heat source and char the tip for writing."
RECIPE.model = "models/mosi/fallout4/props/junk/pencil.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["wood_scrap"] = 1,
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 11
RECIPE.results = {
	["pencil"] = 1,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Carving pencil…"
RECIPE.craftingStationType = "heat_source"
RECIPE.craftingSoundStart = {
	"physics/wood/wood_box_impact_hard1.wav",
	"ambient/fire/ignite.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/wood/wood_box_impact_hard2.wav",
	"physics/wood/wood_plank_break1.wav",
	"ambient/fire/fire_small_loop1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/wood/wood_box_impact_hard3.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "heat_source") then
		return false, "You need to be near a heat source."
	end
end)
