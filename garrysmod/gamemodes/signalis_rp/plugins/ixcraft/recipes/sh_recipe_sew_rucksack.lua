RECIPE.name = "Sew Rucksack"
RECIPE.description = "Create a large flame resistant shock-absorbing framed rucksack."
RECIPE.model = "models/yukon/cod/props/military/backpack_inventory_large.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 6,
	["ripstop"] = 4,
	["leather"] = 2,
	["fiberglass"] = 2,
	["rubber"] = 2,
	["scrapmetal"] = 2,
	["screw"] = 2,
	["packofnuts"] = 3,
	["spring"] = 2,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 22
RECIPE.productType = "artisan"
RECIPE.results = {
	["rucksack"] = 1,
}
RECIPE.craftingTime = 40
RECIPE.craftingActionText = "Sewing rucksack..."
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
