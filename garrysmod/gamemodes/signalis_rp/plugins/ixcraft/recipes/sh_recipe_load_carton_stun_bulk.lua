RECIPE.name = "Bulk Fabricate Stun Baton Battery Packs (10x)"
RECIPE.description = "Assemble 10 cartons with 50 stun baton battery packs each."
RECIPE.model = "models/misc/signalis_misc_batterypack/signalis_misc_batterypack.mdl"
RECIPE.category = "Electrical"
RECIPE.isBulk = true
RECIPE.requirements = {
	["eleccomp"] = 19,
	["scrapmetal"] = 75,
	["relay"] = 19,
	["electrical_cable"] = 19,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftRequirements = {
	["chemistry"] = 1,
}
RECIPE.sfCraftDC = 21
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["ammostun_carton"] = 10,
}
RECIPE.craftingTime = 80
RECIPE.craftingActionText = "Fabricating stun baton battery packs..."
RECIPE.craftingStationType = "electronic_workbench"
RECIPE.craftingSoundStart = {
	"buttons/button14.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/spark1.wav",
	"ambient/energy/spark2.wav",
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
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
