RECIPE.name = "Bulk Fabricate Sensors (10x)"
RECIPE.description = "Build a batch of protected sensor modules with reinforced wiring and relay isolation."
RECIPE.model = "models/mosi/fallout4/props/junk/sensor.mdl"
RECIPE.category = "Electrical"
RECIPE.isBulk = true
RECIPE.requirements = {
	["row"] = 18,
	["pcb"] = 9,
	["safeswitch"] = 9,
	["relay"] = 9,
	["electrical_cable"] = 9,
	["scrapmetal"] = 18,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 25
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["sensor"] = 10,
}
RECIPE.craftingTime = 70
RECIPE.craftingActionText = "Fabricating sensors..."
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
