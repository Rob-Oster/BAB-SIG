RECIPE.name = "Beat Billet to Scrap"
RECIPE.description = "Draw a heated billet thin on the anvil and shear it into a small sheet of metal for later fabrication."
RECIPE.model = "models/props_debris/metal_panelshard01d.mdl"
RECIPE.category = "Forge"
RECIPE.requirementAlternatives = {
	{
		{ "billetsteel", 1 },
		{ "billetaluminum", 2 },
		{ "billetiron", 2 },
	},
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.sfSmelting = true
RECIPE.results = {
	["scrapmetal"] = 4,
}
RECIPE.craftingTime = 18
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