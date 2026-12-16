RECIPE.name = "Fabricate Deadlock"
RECIPE.description = "Machine a hasp, wind the actuator spring, and rivet the case shut around the bolt."
RECIPE.model = "models/props_wasteland/prison_padlock001a.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["mechanical_part_small"] = 1,
	["scrapmetal"] = 1,
	["row"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.productType = "artisan"
RECIPE.results = {
	["deadlock"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingStationType = "tinkers_workbench"

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)
