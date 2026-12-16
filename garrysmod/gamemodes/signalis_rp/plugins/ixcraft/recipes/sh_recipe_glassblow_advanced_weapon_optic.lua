RECIPE.name = "Glassblow Advanced Weapon Optic"
RECIPE.description = "Forge and anneal crystal-backed glass into a magnified weapon optic, forming the tube body on a flare casing blank with tongs at the forge."
RECIPE.model = "models/gredwitch/artemis30/artemis30_aimsight.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["crystal"] = 4,
	["glass"] = 2,
}
RECIPE.tools = {
	"smithing_tongs",
	"thermiteflarecasing",
}
RECIPE.sfCraftSpecialty = "glassworking"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 23
RECIPE.productType = "artisan"
RECIPE.results = {
	["advanced_weapon_optic"] = 1,
}
RECIPE.craftingTime = 45
RECIPE.craftingActionText = "Glassblowing weapon optic..."
RECIPE.craftingStationType = "forge"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"ambient/fire/ignite.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"physics/glass/glass_sheet_impact_hard1.wav",
	"physics/metal/metal_canister_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.75
RECIPE.craftingSoundFinish = {
	"physics/glass/glass_bottle_impact_hard1.wav",
	"items/ammocrate_close.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "forge") then
		return false, "You need to be near a forge."
	end
end)
