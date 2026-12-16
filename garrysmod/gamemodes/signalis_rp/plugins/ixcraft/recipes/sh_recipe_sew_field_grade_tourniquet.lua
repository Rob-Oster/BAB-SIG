RECIPE.name = "Sew Field-Grade Tourniquet"
RECIPE.description = "Sew a strap tourniquet."
RECIPE.model = "models/suetafrontieres/medkit/turniket.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 2,
	["ripstop"] = 1,
	["rubber"] = 1,
	["scrapmetal"] = 1,
}
RECIPE.tools = {
	"tailoring_kit",
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["paramedicine"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.productType = "artisan"
RECIPE.results = {
	["tq7hemostatictourniquet"] = 1,
}
RECIPE.craftingTime = 22
RECIPE.craftingActionText = "Sewing tourniquet..."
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
