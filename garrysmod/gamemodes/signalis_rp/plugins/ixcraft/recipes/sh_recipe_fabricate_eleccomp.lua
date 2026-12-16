RECIPE.name = "Fabricate Electrical Components"
RECIPE.description = "Assemble resistive and switching parts into a packaged electrical component set."
RECIPE.model = "models/electronic components 1/electronic components 1.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["terminalset"] = 1,
	["screw"] = 2,
	["row"] = 1,
	["safeswitch"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.results = {
	["eleccomp"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Fabricating electrical components..."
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
