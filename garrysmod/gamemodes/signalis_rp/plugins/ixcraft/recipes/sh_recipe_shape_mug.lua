RECIPE.name = "Shape Ceramic Mug"
RECIPE.description = "Use your hands to shape ceramic into a simple mug."
RECIPE.model = "models/eternalis/items/rations/mug.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["ceramic"] = 1,
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.results = {
	["mug"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/concrete/concrete_impact_soft1.wav",
	"physics/concrete/concrete_impact_soft2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/concrete/concrete_scrape_rough_loop.wav",
}
RECIPE.craftingSoundLoopInterval = 2.5
RECIPE.craftingSoundFinish = {
	"physics/concrete/concrete_break2.wav",
	"physics/concrete/concrete_break3.wav",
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