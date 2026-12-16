RECIPE.name = "Machine Screws from Billet"
RECIPE.description = "Draw a steel billet to gauge on the metalworking table, roll threads through a die, and shear the rod into a batch of standardized fasteners."
RECIPE.model = "models/mosi/fallout4/props/junk/components/screws.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["billetsteel"] = 1,
}
RECIPE.tools = {
	"smithinghammer",
}
RECIPE.results = {
	["screw"] = 20,
}
RECIPE.craftingTime = 24
RECIPE.craftingActionText = "Cutting and threading screws…"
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
