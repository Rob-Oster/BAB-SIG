RECIPE.name = "Form Heavy Infantry Armor"
RECIPE.description = "Weld a cheap heavy armor kit."
RECIPE.model = "models/armor prop/habr/hmaa/habr_medium_assault_armor.mdl"
RECIPE.category = "Armor"
RECIPE.requirements = {
	["sheet_metal"] = 10,
	["ripstop"] = 2,
	["cloth"] = 3,
	["aramid_fiber"] = 3,
	["screw"] = 16,
}
RECIPE.tools = {
	"smithinghammer",
	"welder",
	"blowtorch",
}
RECIPE.sfCraftSpecialty = "armorcrafting"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 23
RECIPE.productType = "artisan"
RECIPE.results = {
	["armor_heavy_infantry"] = 1,
}
RECIPE.craftingTime = 45
RECIPE.craftingActionText = "Welding heavy armor..."
RECIPE.craftingStationType = "tinkers_workbench"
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

	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)
