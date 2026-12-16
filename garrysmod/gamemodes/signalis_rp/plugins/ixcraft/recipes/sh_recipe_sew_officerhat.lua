RECIPE.name = "Sew Officer Hat"
RECIPE.description = "Tailor a peaked officer cap with leather band and metal insignia mount."
RECIPE.model = "models/officer_hat/officer_hat.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 2,
	["leather"] = 1,
	["scrapmetal"] = 1,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.productType = "artisan"
RECIPE.results = {
	["officerhat"] = 1,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Sewing officer hat..."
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
