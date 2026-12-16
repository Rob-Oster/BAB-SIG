RECIPE.name = "Sew Waistbag"
RECIPE.description = "Stitch a small belt pouch from cloth."
RECIPE.model = "models/mosi/fallout4/props/junk/ammobag.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 4,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 14
RECIPE.productType = "artisan"
RECIPE.results = {
	["waistbag"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Sewing waistbag..."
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
