RECIPE.name = "Bulk Fabricate Safe Switches (10x)"
RECIPE.description = "Cut and spring-load a batch of fail-safe switch bodies from scrap metal."
RECIPE.model = "models/gen safe disconnection device/gen safe disconnection device.mdl"
RECIPE.category = "Electrical"
RECIPE.isBulk = true
RECIPE.requirements = {
	["scrapmetal"] = 9,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["safeswitch"] = 10,
}
RECIPE.craftingTime = 35
RECIPE.craftingActionText = "Fabricating safe switches..."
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
