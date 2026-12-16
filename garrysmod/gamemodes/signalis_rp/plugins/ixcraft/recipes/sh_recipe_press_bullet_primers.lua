RECIPE.name = "Press Bullet Primers"
RECIPE.description = "Press primers from a copper billet and gunpowder on a hydraulic press."
RECIPE.model = "models/mosi/fallout4/props/junk/bobbypinbox.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["billetcopper"] = 1,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.012 },
}
RECIPE.results = {
	["bullet_primer"] = 2000,
}
RECIPE.sfCraftSpecialty = "demolitions"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15

RECIPE.craftingTime = 10
RECIPE.craftingStationType = "hydraulic_press"
RECIPE.craftingSoundStart = "buttons/lever2.wav"
RECIPE.craftingSoundLoop = {
	"buttons/lever5.wav",
	"buttons/lever6.wav",
	"buttons/lever7.wav",
	"buttons/lever8.wav",
	"buttons/lever2.wav",
}
RECIPE.craftingSoundLoopInterval = 0.42
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "hydraulic_press") then
		return false, "You need to be near a hydraulic press."
	end
end)
