RECIPE.name = "Forge Ceremonial Claymore"
RECIPE.description = "Forge a brass-fitted claymore."
RECIPE.model = "models/bsigweapons/bsig_claymore.mdl"
RECIPE.category = "Weapons"
RECIPE.requirements = {
	["billetsteel"] = 6,
	["billetbrass"] = 2,
	["aramid_fiber"] = 2,
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.sfCraftSpecialty = "weaponsmithing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 27
RECIPE.productType = "artisan"
RECIPE.results = {
	["ceremonial_claymore"] = 1,
}
RECIPE.craftingTime = 60
RECIPE.craftingActionText = "Forging claymore..."
RECIPE.craftingStationType = "forge"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.75
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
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
