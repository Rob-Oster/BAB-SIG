RECIPE.name = "Fabricate Sensor"
RECIPE.description = "Build a protected sensor module with reinforced wiring and relay isolation."
RECIPE.model = "models/mosi/fallout4/props/junk/sensor.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["row"] = 2,
	["pcb"] = 1,
	["safeswitch"] = 1,
	["relay"] = 1,
	["electrical_cable"] = 1,
	["scrapmetal"] = 2,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 21
RECIPE.results = {
	["sensor"] = 1,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Fabricating sensor..."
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
