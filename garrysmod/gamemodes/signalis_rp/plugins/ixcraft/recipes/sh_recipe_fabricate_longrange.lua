RECIPE.name = "Fabricate Long Range Radio"
RECIPE.description = "Build a high-gain transceiver with relay logic and fiber-linked front-end filtering."
RECIPE.model = "models/yukon/cod/props/military/radio_small.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["eleccomp"] = 2,
	["readypcb"] = 1,
	["relay"] = 1,
	["sensor"] = 1,
	["electrical_cable"] = 2,
	["fiber_optic_cabling"] = 1,
	["plastic_scrap"] = 2,
	["scrapmetal"] = 2,
	["screw"] = 4,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.productType = "artisan"
RECIPE.results = {
	["longrange"] = 1,
}
RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Assembling long range radio..."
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
