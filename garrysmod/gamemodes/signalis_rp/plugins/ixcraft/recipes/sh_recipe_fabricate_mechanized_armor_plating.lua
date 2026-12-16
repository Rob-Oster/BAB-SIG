RECIPE.name = "Fabricate Mechanized Armor Plating"
RECIPE.description = "Lay out sheet stock on the metalworking table, stitch and dress the seams, then form a heavy ballistic plate for field-gun shields and casemates."
RECIPE.model = "models/gredwitch/kwk/kwk_shield.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["sheet_metal"] = 15,
}
RECIPE.tools = {
	"smithinghammer",
	"welder",
	"blowtorch",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.productType = "artisan"
RECIPE.results = {
	["mechanized_armor_plating"] = 1,
}
RECIPE.craftingTime = 28
RECIPE.craftingActionText = "Forming armor plating..."
RECIPE.craftingStationType = "metalworking_table"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"physics/metal/metal_canister_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 2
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
