RECIPE.name = "Bulk Fabricate Lightbulbs (10x)"
RECIPE.description = "Pull a batch of small filament lamps with wired bases from glass stock."
RECIPE.model = "models/mosi/fallout4/props/junk/lightbulb.mdl"
RECIPE.category = "Electrical"
RECIPE.isBulk = true
RECIPE.requirements = {
	["glass"] = 18,
	["row"] = 9,
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["electronics"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["lightbulb"] = 10,
}
RECIPE.craftingTime = 45
RECIPE.craftingActionText = "Fabricating lightbulbs..."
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
