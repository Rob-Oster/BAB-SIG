RECIPE.name = "Assemble Universal Protective Cuirass"
RECIPE.description = "Assemble a cheap work cuirass."
RECIPE.model = "models/armor/eulr_armor.mdl"
RECIPE.category = "Armor"
RECIPE.requirements = {
	["sheet_metal"] = 1,
	["ripstop"] = 1,
	["cloth"] = 3,
	["aramid_fiber"] = 1,
}
RECIPE.tools = {
	"tailoring_kit",
	"punch_and_chisel_set",
}
RECIPE.sfCraftSpecialty = "armorcrafting"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 19
RECIPE.productType = "artisan"
RECIPE.results = {
	["armor_universal_protective_cuirass"] = 1,
}
RECIPE.craftingTime = 24
RECIPE.craftingActionText = "Assembling cuirass..."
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
