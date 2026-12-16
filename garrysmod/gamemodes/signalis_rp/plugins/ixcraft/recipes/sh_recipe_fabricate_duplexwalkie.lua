RECIPE.name = "Fabricate Duplex Walkie Talkie"
RECIPE.description = "Add a duplex controller and relay stage to a walkie chassis for simultaneous listen and transmit."
RECIPE.model = "models/yukon/cod/props/military/radio_small.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["eleccomp"] = 2,
	["pcb"] = 1,
	["relay"] = 1,
	["electrical_cable"] = 2,
	["plastic_scrap"] = 3,
	["scrapmetal"] = 1,
	["screw"] = 3,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 18
RECIPE.productType = "artisan"
RECIPE.results = {
	["duplexwalkie"] = 1,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Assembling duplex walkie talkie..."
RECIPE.craftingStationType = "electronic_workbench"
RECIPE.craftingSoundStart = {
	"ambient/energy/zap1.wav",
	"buttons/button14.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"ambient/energy/spark1.wav",
	"ambient/energy/spark2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"ambient/energy/zap3.wav",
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
