RECIPE.name = "Boil Potato"
RECIPE.description = "Boil a raw potato."
RECIPE.model = "models/potato/potato.mdl"
RECIPE.category = "Cooking"
RECIPE.requirements = {
	["sandwich"] = 1,
}
RECIPE.results = {
	["boiled_potato"] = 1,
}
RECIPE.tools = {
	"stovepot"
}
RECIPE.requirementAlternatives = {
    {
        { substance = "purified_water", volume = 0.2 },
        { substance = "water", volume = 0.4 },
    },
}
RECIPE.craftingTime = 6

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then return true end
	if not plugin.craft.IsNearStationType(client, "heat_source") then
		return false, "You need to be near a heat source."
	end
end)