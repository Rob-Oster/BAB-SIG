RECIPE.name = "Bulk Fabricate Zip Ties (20x)"
RECIPE.description = "Cut and heat-form a large batch of plastic strips on the electronics bench into zip ties."
RECIPE.model = "models/screed/screed.mdl"
RECIPE.category = "Fabrication"
RECIPE.isBulk = true
RECIPE.requirements = {
	["plastic_scrap"] = 4,
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 18
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["zip_tie"] = 20,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Forming zip ties..."
RECIPE.craftingStationType = "electronic_workbench"
RECIPE.craftingSoundStart = {
	"ambient/energy/zap1.wav",
	"ambient/fire/ignite.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"physics/plastic/plastic_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/plastic/plastic_box_break1.wav",
	"ambient/energy/zap3.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "electronic_workbench") then
		return false, "You need to be near an electronics workbench."
	end
end)
