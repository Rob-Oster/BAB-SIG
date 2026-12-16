RECIPE.name = "Sew Satchel"
RECIPE.description = "Create a shoulder satchel."
RECIPE.model = "models/medical/fak_gestalt/fak_gestalt.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 4,
	["ripstop"] = 1,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.productType = "artisan"
RECIPE.results = {
	["satchel"] = 1,
}
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Sewing satchel..."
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
