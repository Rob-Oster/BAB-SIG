RECIPE.name = "Sew Misprinted Seal Plush"
RECIPE.description = "Sew a seal plush with a botched STAR-class eyeliner print."
RECIPE.model = "models/bbls/seal/seal.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 3,
	["rubber"] = 2,
	["plastic_scrap"] = 2,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 24
RECIPE.productType = "artisan"
RECIPE.results = {
	["sealapo"] = 1,
}
RECIPE.craftingTime = 28
RECIPE.craftingActionText = "Sewing misprinted seal plush..."
RECIPE.craftingStationType = "workbench"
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

	if not plugin.craft.IsNearStationType(client, "workbench") then
		return false, "You need to be near a workbench."
	end
end)
