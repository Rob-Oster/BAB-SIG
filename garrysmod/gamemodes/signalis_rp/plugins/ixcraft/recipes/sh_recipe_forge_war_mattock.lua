RECIPE.name = "Forge War Mattock"
RECIPE.description = "Forge a heavy axe and pick."
RECIPE.model = "models/bsigweapons/bsig_waraxeunique.mdl"
RECIPE.category = "Weapons"
RECIPE.requirements = {
	["billetiron"] = 7,
	["cloth"] = 2,
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 22
RECIPE.productType = "artisan"
RECIPE.results = {
	["war_mattock"] = 1,
}
RECIPE.craftingTime = 32
RECIPE.craftingActionText = "Forging war mattock..."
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
