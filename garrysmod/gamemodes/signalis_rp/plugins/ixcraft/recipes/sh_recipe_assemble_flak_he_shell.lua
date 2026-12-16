RECIPE.name = "Assemble 26.5x100mm HE Shell"
RECIPE.description = "Machine a steel driving band, pack a burster core, and crimp a heavy fuze well (single round)."
RECIPE.model = "models/eternalis/items/weapons/ammo/flakshell/flakshell_bullet.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["loose_bullet_large"] = 1,
	["bullet_casing_large"] = 1,
	["bullet_primer"] = 1,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.15 },
}
RECIPE.sfCraftSpecialty = "demolitions"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20

RECIPE.results = {
	["flakshellsingle"] = 1,
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)
