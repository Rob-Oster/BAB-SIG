RECIPE.name = "Forge Trench Club"
RECIPE.description = "Forge a heavy iron club."
RECIPE.model = "models/bsigweapons/bsig_mace.mdl"
RECIPE.category = "Weapons"
RECIPE.requirements = {
	["cloth"] = 2,
}
RECIPE.requirementAlternatives = {
	{
		{ "billetiron", 3 },
		{ "scrapmetal", 6 },
	},
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.sfCraftSpecialty = "weaponsmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 18
RECIPE.productType = "artisan"
RECIPE.results = {
	["trench_club"] = 1,
}
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Forging trench club..."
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
