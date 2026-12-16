RECIPE.name = "Boil Pasta"
RECIPE.description = "Boil pasta in a clean pot with salt and cooking oil from your supplies."
RECIPE.model = "models/kastrula/kastrula.mdl"
RECIPE.category = "Cooking"
RECIPE.requirements = {
	["stovepot"] = 1,
	["pastabox"] = 1,
}
RECIPE.requirementsMustBeEmpty = {
	["stovepot"] = true,
}
RECIPE.thermoRequirements = {
	{ substance = "salt", weight = 0.02 },
}
RECIPE.requirementAlternatives = {
	{
		{ substance = "cookingoil", volume = 0.035 },
		{ substance = "canolaoil", volume = 0.035 },
		{ substance = "oliveoil", volume = 0.035 },
	},
}
RECIPE.results = {
	["pot_cooked_pasta"] = 1,
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "heat_source") then
		return false, "You need to be near a heat source."
	end
end)
