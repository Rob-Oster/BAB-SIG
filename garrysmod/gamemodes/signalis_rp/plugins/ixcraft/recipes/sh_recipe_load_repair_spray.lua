RECIPE.name = "Load Repair Spray"
RECIPE.description = "Seat a repair spray cartridge into an empty applicator."
RECIPE.model = "models/eternalis/items/medical/health_spray_small.mdl"
RECIPE.category = "Medical"
RECIPE.requirements = {
	["repairspraycartridge"] = 1,
	["emptyapplicator"] = 1,
}
RECIPE.results = {
	["repair_spray"] = 1,
}

RECIPE.craftingTime = 3

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "chemistry_lab") then
		return false, "You need to be near a chemistry lab."
	end
end)
