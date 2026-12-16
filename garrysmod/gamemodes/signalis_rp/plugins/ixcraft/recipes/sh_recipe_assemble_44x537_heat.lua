RECIPE.name = "Assemble 44x537mm HEAT Warhead"
RECIPE.description = "Mate a machined steel sabot body to a shaped copper liner with a heavyweight primer chain."
RECIPE.model = "models/weapons/arc9/uplp_unofficial/panzerfaust_warhead_proj.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["billetsteel"] = 1,
	["billetcopper"] = 1,
	["grenadeprimer"] = 1,
	["thermiteflarecasing"] = 2,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.6 },
	{ substance = "trinitrotoluene", volume = 0.25 },
}
RECIPE.tools = {
	"smithinghammer",
	"blowtorch",
	"welder",
}
RECIPE.sfCraftSpecialty = "demolitions"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftRequirements = {
	["metalworking"] = 1,
}
RECIPE.sfCraftDC = 25
RECIPE.results = {
	["44x537single"] = 1,
}
RECIPE.craftingTime = 60
RECIPE.craftingSoundStart = {
	"items/ammocrate_open.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
	"weapons/ar2/ar2_reload_rotate.wav",
	"weapons/ar2/ar2_reload_push.wav",
	"npc/combine_soldier/gear5.wav",
}
RECIPE.craftingSoundLoopInterval = 2.5
RECIPE.craftingSoundFinish = {
	"items/ammocrate_close.wav",
	"physics/metal/metal_barrel_impact_hard1.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)