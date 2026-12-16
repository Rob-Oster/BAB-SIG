RECIPE.name = "Form Riot Armor"
RECIPE.description = "Form a medium riot armor."
RECIPE.model = "models/armor prop/gestalt/gmaa/gestalt_medium_assault_armor.mdl"
RECIPE.category = "Armor"
RECIPE.requirements = {
	["sheet_metal"] = 5,
	["ripstop"] = 3,
	["cloth"] = 2,
	["aramid_fiber"] = 3,
	["screw"] = 10,
}
RECIPE.tools = {
	"smithinghammer",
	"punch_and_chisel_set",
}
RECIPE.sfCraftSpecialty = "armorcrafting"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 22
RECIPE.productType = "artisan"
RECIPE.results = {
	["armor_riot"] = 1,
}
RECIPE.craftingTime = 36
RECIPE.craftingActionText = "Forming riot armor..."
RECIPE.craftingStationType = "tinkers_workbench"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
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
