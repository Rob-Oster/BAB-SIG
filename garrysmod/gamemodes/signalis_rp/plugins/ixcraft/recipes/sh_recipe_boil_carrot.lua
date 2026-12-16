RECIPE.name = "Boil Carrot"
RECIPE.description = "Boil a carrot."
RECIPE.model = "models/carrot/carrot.mdl"
RECIPE.category = "Cooking"
RECIPE.requirements = {
	["lettuce"] = 1,
}
RECIPE.results = {
	["boiled_carrot"] = 1,
}
RECIPE.tools = {
	"stovepot"
}
RECIPE.requirementAlternatives = {
    {
        { substance = "purified_water", volume = 0.1 },
        { substance = "water", volume = 0.2 },
    },
}
RECIPE.craftingTime = 3

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then return true end
	if not plugin.craft.IsNearStationType(client, "heat_source") then
		return false, "You need to be near a heat source."
	end
end)
