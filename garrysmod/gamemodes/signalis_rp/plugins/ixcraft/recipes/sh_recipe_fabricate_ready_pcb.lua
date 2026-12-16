RECIPE.name = "Fabricate Ready PCB"
RECIPE.description = "Populate and brace a PCB with premade electrical components for immediate integration."
RECIPE.model = "models/electrical circuit 2/electrical circuit 2.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["pcb"] = 1,
	["eleccomp"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 19
RECIPE.results = {
	["readypcb"] = 1,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Fabricating ready PCB..."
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
