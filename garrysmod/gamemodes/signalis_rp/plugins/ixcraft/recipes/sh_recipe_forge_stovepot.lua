RECIPE.name = "Forge Cooking Pot"
RECIPE.description = "Shape a deep steel kettle: roll the body and fit a pair of handles."
RECIPE.model = "models/kastrula/kastrula.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["rubber"] = 1,
	["adhesive"] = 1,
}
RECIPE.requirementAlternatives = {
	{
		{ "billetsteel", 2 },
		{ "billetaluminum", 4 },
		{ "billetiron", 4 },
	},
}
RECIPE.tools = {
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.productType = "artisan"
RECIPE.results = {
	["stovepot"] = 1,
}
RECIPE.craftingTime = 22
RECIPE.craftingStationType = "forge"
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

	if not plugin.craft.IsNearStationType(client, "forge") then
		return false, "You need to be near a forge."
	end
end)