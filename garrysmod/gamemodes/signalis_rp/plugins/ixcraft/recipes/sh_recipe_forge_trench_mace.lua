RECIPE.name = "Forge Trench Mace"
RECIPE.description = "Forge a spiked trench mace."
RECIPE.model = "models/bsigweapons/bsig_mace.mdl"
RECIPE.category = "Weapons"
RECIPE.requirements = {
	["billetiron"] = 5,
	["scrapmetal"] = 2,
	["cloth"] = 2,
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.sfCraftSpecialty = "weaponsmithing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.productType = "artisan"
RECIPE.results = {
	["trench_mace"] = 1,
}
RECIPE.craftingTime = 28
RECIPE.craftingActionText = "Forging trench mace..."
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
