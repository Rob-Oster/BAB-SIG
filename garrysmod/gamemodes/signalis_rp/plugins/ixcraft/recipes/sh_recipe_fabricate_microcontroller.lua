RECIPE.name = "Fabricate Microcontroller"
RECIPE.description = "Seat control silicon and relay logic onto a prepared board to build a microcontroller."
RECIPE.model = "models/electrical circuit 3/electrical circuit 3.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["readypcb"] = 1,
	["breadboard"] = 1,
	["relay"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 23
RECIPE.results = {
	["rasppi"] = 1,
}
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Fabricating microcontroller..."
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
