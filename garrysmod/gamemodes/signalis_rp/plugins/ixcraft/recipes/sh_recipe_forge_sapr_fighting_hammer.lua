RECIPE.name = "Forge Panzerbrecher-Kriegshammer"
RECIPE.description = "Forge a massive war hammer."
RECIPE.model = "models/bsigweapons/bsig_maul.mdl"
RECIPE.category = "Weapons"
RECIPE.requirements = {
	["billetsteel"] = 20,
	["ripstop"] = 3,
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
	"welder",
}
RECIPE.sfCraftSpecialty = "weaponsmithing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 30
RECIPE.productType = "artisan"
RECIPE.results = {
	["sapr_fighting_hammer"] = 1,
}
RECIPE.craftingTime = 90
RECIPE.craftingActionText = "Forging war hammer..."
RECIPE.craftingStationType = "forge"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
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
