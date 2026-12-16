RECIPE.name = "Fabricate Tank Trap Kit: Small"
RECIPE.description = "Cut and tack metal beams into a transportable small tank trap kit, fastening joints with lock nuts and finishing seams at the metalworking table."
RECIPE.model = "models/props_junk/ibeam01b_cluster01.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["metal_beam"] = 2,
	["packofnuts"] = 4,
}
RECIPE.tools = {
	"blowtorch",
	"welder",
}
RECIPE.results = {
	["tank_trap_kit_small"] = 1,
}
RECIPE.craftingTime = 20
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
