RECIPE.name = "Fabricate Sheet Metal"
RECIPE.description = "Clamp together scrap metal, stitch the seams with a MIG pass, then dress the panel flat or corrugated with the aid of the anvil and metalworking table."
RECIPE.model = "models/props_debris/metal_panel02a.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["scrapmetal"] = 4,
}
RECIPE.tools = {
	"smithinghammer",
	"welder",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 18
RECIPE.results = {
	["sheet_metal"] = 1,
}
RECIPE.craftingTime = 16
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