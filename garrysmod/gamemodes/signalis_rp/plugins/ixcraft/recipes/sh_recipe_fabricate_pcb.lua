RECIPE.name = "Fabricate PCB"
RECIPE.description = "Etch and pin a basic printed circuit board from scrap stock and reel wire."
RECIPE.model = "models/electrical circuit 1/electrical circuit 1.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["scrapmetal"] = 1,
	["row"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 14
RECIPE.results = {
	["pcb"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Fabricating PCB..."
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
