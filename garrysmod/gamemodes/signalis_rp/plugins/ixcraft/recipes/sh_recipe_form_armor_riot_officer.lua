RECIPE.name = "Form Riot Officer Armor"
RECIPE.description = "Form a fine riot armor."
RECIPE.model = "models/armor prop/gestalt/gaa/gestalt_assault_armor.mdl"
RECIPE.category = "Armor"
RECIPE.requirements = {
	["sheet_metal"] = 6,
	["ripstop"] = 4,
	["cloth"] = 2,
	["aramid_fiber"] = 5,
	["screw"] = 12,
}
RECIPE.tools = {
	"smithinghammer",
	"punch_and_chisel_set",
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "armorcrafting"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 24
RECIPE.productType = "artisan"
RECIPE.results = {
	["armor_riot_officer"] = 1,
}
RECIPE.craftingTime = 48
RECIPE.craftingActionText = "Forming officer armor..."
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
