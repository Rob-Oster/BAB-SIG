RECIPE.name = "Form Breach Plate"
RECIPE.description = "Form a thick medium cuirass."
RECIPE.model = "models/armor prop/arar_geir/agmaa/arar_geir_medium_assault_armor.mdl"
RECIPE.category = "Armor"
RECIPE.requirements = {
	["sheet_metal"] = 4,
	["ripstop"] = 2,
	["cloth"] = 2,
	["aramid_fiber"] = 2,
	["screw"] = 8,
}
RECIPE.tools = {
	"smithinghammer",
	"punch_and_chisel_set",
}
RECIPE.sfCraftSpecialty = "armorcrafting"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 19
RECIPE.productType = "artisan"
RECIPE.results = {
	["armor_breach_plate"] = 1,
}
RECIPE.craftingTime = 30
RECIPE.craftingActionText = "Forming breach plate..."
RECIPE.craftingStationType = "tinkers_workbench"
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

	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)
