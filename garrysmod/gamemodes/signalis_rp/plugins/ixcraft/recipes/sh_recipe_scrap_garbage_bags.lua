RECIPE.name = "Scrap Garbage Bags"
RECIPE.description = "Carefully heat-shrink and fuse empty garbage bags on an electronics workbench heat gun into a usable lump of plastic scrap. Thin film takes a practiced hand."
RECIPE.model = "models/sack.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["garbage"] = 3,
}
RECIPE.requirementsMustBeEmpty = {
	["garbage"] = true,
}
RECIPE.results = {
	["plastic_scrap"] = 1,
}
RECIPE.sfCraftSpecialty = "sculpting"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Heat-forming plastic scrap..."
RECIPE.craftingStationType = "electronic_workbench"
RECIPE.craftingSoundStart = {
	"ambient/energy/zap1.wav",
	"ambient/fire/ignite.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"physics/plastic/plastic_box_impact_soft1.wav",
	"ambient/energy/spark1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.75
RECIPE.craftingSoundFinish = {
	"physics/plastic/plastic_box_break1.wav",
	"ambient/energy/zap3.wav",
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
