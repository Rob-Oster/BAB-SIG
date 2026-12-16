RECIPE.name = "Creamy Pumpkin Soup"
RECIPE.description = "Make 4 bowls of creamy pumpkin soup."
RECIPE.model = "models/pumpkin_soup/pumpkin_soup.mdl"
RECIPE.category = "Cooking"
RECIPE.requirements = {
	["tomato"] = 1,
	["bowl"] = 4,
	["water"] = 2,
	["chopsticks"] = 4,
}
RECIPE.results = {
	["bowl_creamy_pumpkin_soup"] = 4,
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then return true end
	if not plugin.craft.IsNearStationType(client, "heat_source") then
		return false, "You need to be near a heat source."
	end
end)
