RECIPE.name = "Assemble Infantry Armor Set"
RECIPE.description = "Assemble a light armor set."
RECIPE.model = "models/armor prop/lstr/lmaa/lstr_medium_asssault_armor.mdl"
RECIPE.category = "Armor"
RECIPE.requirements = {
	["sheet_metal"] = 1,
	["scrapmetal"] = 2,
	["ripstop"] = 1,
	["cloth"] = 2,
	["aramid_fiber"] = 3,
}
RECIPE.tools = {
	"tailoring_kit",
	"punch_and_chisel_set",
}
RECIPE.sfCraftSpecialty = "armorcrafting"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.productType = "artisan"
RECIPE.results = {
	["armor_infantry_set"] = 1,
}
RECIPE.craftingTime = 30
RECIPE.craftingActionText = "Assembling armor set..."
RECIPE.craftingStationType = "tinkers_workbench"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.1
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break1.wav",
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
