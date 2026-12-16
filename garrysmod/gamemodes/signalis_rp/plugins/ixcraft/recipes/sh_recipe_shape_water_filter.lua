RECIPE.name = "Shape Water Filter"
RECIPE.description = "Shape activated charcoal in a bottle to create a water filter."
RECIPE.model = "models/misc/signalis_misc_ei_waterfilter/signalis_misc_ei_waterfilter.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["emptybottle"] = 1,
	["activatedcharcoal"] = 1,
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 17
RECIPE.results = {
	["waterfilter"] = 1,
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then return true end
	if not plugin.craft.IsNearStationType(client, "heat_source") then
		return false, "You need to be near a heat source."
	end
end)
