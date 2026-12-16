RECIPE.name = "Sew Daypack"
RECIPE.description = "Create a daypack."
RECIPE.model = "models/yukon/cod/props/military/backpack_inventory_small.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 4,
	["ripstop"] = 2,
	["leather"] = 1,
	["rubber"] = 1,
	["packofnuts"] = 1,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 18
RECIPE.productType = "artisan"
RECIPE.results = {
	["daypack"] = 1,
}
RECIPE.craftingTime = 26
RECIPE.craftingActionText = "Sewing daypack..."
RECIPE.craftingStationType = "industrial_sewing_machine"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
	"items/ammocrate_open.wav",
}
RECIPE.craftingSoundLoopInterval = 1.2
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break1.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "industrial_sewing_machine") then
		return false, "You need to be near an industrial sewing machine."
	end
end)
