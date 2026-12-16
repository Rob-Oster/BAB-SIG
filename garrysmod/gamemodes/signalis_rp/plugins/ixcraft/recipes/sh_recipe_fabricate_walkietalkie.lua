RECIPE.name = "Fabricate Walkie Talkie"
RECIPE.description = "Solder a compact PCB into a rugged handheld shell with a short antenna."
RECIPE.model = "models/yukon/cod/props/military/radio_small.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["eleccomp"] = 1,
	["pcb"] = 1,
	["electrical_cable"] = 1,
	["plastic_scrap"] = 1,
	["scrapmetal"] = 1,
	["screw"] = 2,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 18
RECIPE.productType = "artisan"
RECIPE.results = {
	["walkietalkie"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Assembling walkie talkie..."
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
