RECIPE.name = "Fabricate Digilock"
RECIPE.description = "Wire a keypad reader, mount the strike logic, and pot the board against vibration."
RECIPE.model = "models/card_reader/card_reader.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["eleccomp"] = 1,
	["screw"] = 4,
	["mechanical_part_small"] = 1,
	["plastic_scrap"] = 2,
	["scrapmetal"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 23
RECIPE.productType = "artisan"
RECIPE.results = {
	["digilock"] = 1,
}
RECIPE.craftingTime = 12
RECIPE.craftingStationType = "electronic_workbench"

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "electronic_workbench") then
		return false, "You need to be near an electronics workbench."
	end
end)
