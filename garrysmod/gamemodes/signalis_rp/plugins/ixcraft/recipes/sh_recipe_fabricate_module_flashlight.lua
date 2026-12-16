RECIPE.name = "Fabricate Flashlight Module"
RECIPE.description = "Wire a lens and bulb into a shoulder-mountable flashlight module housing."
RECIPE.model = "models/eternalis/items/equipment/flashlight.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["eleccomp"] = 1,
	["lightbulb"] = 1,
	["plastic_scrap"] = 1,
	["screw"] = 2,
}
RECIPE.results = {
	["module_flashlight"] = 1,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Assembling flashlight module..."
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
