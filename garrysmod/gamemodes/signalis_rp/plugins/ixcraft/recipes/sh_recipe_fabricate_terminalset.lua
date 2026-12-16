RECIPE.name = "Fabricate Terminal Set"
RECIPE.description = "Machine and insulate terminal blocks from copper and support stock."
RECIPE.model = "models/gen terminal set/gen terminal set.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["billetcopper"] = 1,
	["scrapmetal"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["terminalset"] = 5,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Fabricating terminal sets..."
RECIPE.craftingStationType = "electronic_workbench"
RECIPE.craftingSoundStart = {
	"buttons/button14.wav",
	"items/battery_pickup.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/spark1.wav",
	"ambient/energy/spark2.wav",
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"buttons/lever6.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
	"items/battery_pickup.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "electronic_workbench") then
		return false, "You need to be near an electronics workbench."
	end
end)
