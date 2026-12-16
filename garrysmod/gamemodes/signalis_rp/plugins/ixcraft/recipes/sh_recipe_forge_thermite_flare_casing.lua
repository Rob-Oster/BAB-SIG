RECIPE.name = "Forge Tube Casings"
RECIPE.description = "Draw aluminum stock into lightweight flare casings for thermite and other loads."
RECIPE.model = "models/weapons/arc9/uplp_unofficial/panzerfaust_warhead_proj.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["billetaluminum"] = 1,
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 21
RECIPE.results = {
	["thermiteflarecasing"] = 3,
}
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Forging flare casings..."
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
