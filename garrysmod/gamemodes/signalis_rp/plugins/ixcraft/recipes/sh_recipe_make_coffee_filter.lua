RECIPE.name = "Make Coffee Filters"
RECIPE.description = "Cut and split one sheet of paper into ten disposable coffee filters. Annoying to do."
RECIPE.model = "models/eternalis/items/library/paper.mdl"
RECIPE.category = "General"
RECIPE.requirements = {
	["paper"] = 1,
}
RECIPE.results = {
	["coffee_filter"] = 10,
}
RECIPE.craftingTime = 8
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 0.75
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