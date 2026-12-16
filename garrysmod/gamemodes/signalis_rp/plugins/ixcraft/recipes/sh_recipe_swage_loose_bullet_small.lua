RECIPE.name = "Swage Loose Bullet, Small"
RECIPE.description = "Swage small-caliber projectiles from lead and copper billets on a hydraulic press."
RECIPE.model = "models/mosi/fallout4/props/junk/bobbypinbox.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["billetlead"] = 1,
	["billetcopper"] = 1,
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["loose_bullet_small"] = 500,
}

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
