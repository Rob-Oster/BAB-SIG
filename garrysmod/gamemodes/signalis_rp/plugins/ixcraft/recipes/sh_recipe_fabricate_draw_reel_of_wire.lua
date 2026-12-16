RECIPE.name = "Draw Reel of Wire"
RECIPE.description = "Draw a copper billet through dies and wind it onto reels of wire."
RECIPE.model = "models/mosi/fallout4/props/junk/components/fiberoptic.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["billetcopper"] = 1,
}
RECIPE.results = {
	["row"] = 5,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Drawing reel of wire…"
RECIPE.craftingStationType = "metalworking_table"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1
RECIPE.craftingSoundFinish = {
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
