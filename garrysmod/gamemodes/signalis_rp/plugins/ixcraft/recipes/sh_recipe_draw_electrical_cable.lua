RECIPE.name = "Draw Electrical Cable"
RECIPE.description = "Draw copper through dies and insulate the runs into usable cable lengths."
RECIPE.model = "models/mosi/fallout4/props/junk/components/fiberoptic.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["billetcopper"] = 1,
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 14
RECIPE.results = {
	["electrical_cable"] = 5,
}
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Drawing electrical cable..."
RECIPE.craftingStationType = "metalworking_table"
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

	if not plugin.craft.IsNearStationType(client, "metalworking_table") then
		return false, "You need to be near a metalworking table."
	end
end)
