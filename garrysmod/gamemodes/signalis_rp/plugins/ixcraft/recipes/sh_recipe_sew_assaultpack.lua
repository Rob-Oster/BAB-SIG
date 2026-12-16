RECIPE.name = "Sew Assault Pack"
RECIPE.description = "Create a flame resistant framed medium assault pack."
RECIPE.model = "models/yukon/cod/props/military/backpack_inventory_medium.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 5,
	["ripstop"] = 3,
	["leather"] = 2,
	["fiberglass"] = 1,
	["rubber"] = 2,
	["scrapmetal"] = 1,
	["screw"] = 4,
	["packofnuts"] = 2,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.productType = "artisan"
RECIPE.results = {
	["assaultpack"] = 1,
}
RECIPE.craftingTime = 32
RECIPE.craftingActionText = "Sewing assault pack..."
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
