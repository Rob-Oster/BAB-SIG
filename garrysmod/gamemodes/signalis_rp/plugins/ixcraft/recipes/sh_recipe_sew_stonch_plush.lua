RECIPE.name = "Sew Storch Plushie"
RECIPE.description = "Stuff and stitch a small Stonch plush."
RECIPE.model = "models/weapons/arc9/uplp/signalis/stonch.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 2,
	["rubber"] = 1,
	["plastic_scrap"] = 1,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.productType = "artisan"
RECIPE.results = {
	["stonch_plush"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Sewing Stonch plushie..."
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
