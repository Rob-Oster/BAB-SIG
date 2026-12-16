RECIPE.name = "Glassblow Lens"
RECIPE.description = "Glassblow and trim an optical lens from glass stock and polymer backing."
RECIPE.model = "models/illusion/eftcontainers/nixxorlens.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["glass"] = 2,
	["plastic_scrap"] = 1,
}
RECIPE.sfCraftSpecialty = "glassworking"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.productType = "artisan"
RECIPE.results = {
	["lens"] = 1,
}
RECIPE.craftingTime = 60
RECIPE.craftingActionText = "Glassblowing lens..."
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
