RECIPE.name = "Bulk Fabricate Advanced Electronics Components (10x)"
RECIPE.description = "Integrate sensing, microcontroller, and relay stages into a batch of high-grade electronics packages."
RECIPE.model = "models/electronic components 1/electronic components 1.mdl"
RECIPE.category = "Electrical"
RECIPE.isBulk = true
RECIPE.requirements = {
	["sensor"] = 9,
	["row"] = 18,
	["rasppi"] = 9,
	["terminalset"] = 9,
	["eleccomp"] = 9,
	["relay"] = 9,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 29
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["adv_eleccomp"] = 10,
}
RECIPE.craftingTime = 95
RECIPE.craftingActionText = "Fabricating advanced electronics..."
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
