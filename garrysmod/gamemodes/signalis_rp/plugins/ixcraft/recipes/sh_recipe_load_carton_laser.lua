RECIPE.name = "Fabricate Mining Laser Batteries"
RECIPE.description = "Assemble one carton with 25 mining laser energy cells."
RECIPE.model = "models/misc/signalis_misc_wep_energycell/signalis_misc_wep_energycell.mdl"
RECIPE.category = "Electrical"
RECIPE.requirements = {
	["billetlead"] = 5,
	["acid"] = 3,
	["eleccomp"] = 3,
	["scrapmetal"] = 10,
	["relay"] = 3,
	["electrical_cable"] = 3,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftRequirements = {
	["chemistry"] = 1,
}
RECIPE.sfCraftDC = 18
RECIPE.results = {
	["ammolaser_carton"] = 1,
}
RECIPE.craftingTime = 20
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
