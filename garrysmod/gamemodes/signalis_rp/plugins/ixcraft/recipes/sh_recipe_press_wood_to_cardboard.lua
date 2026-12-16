RECIPE.name = "Press Wood Scrap to Cardboard"
RECIPE.description = "Steam and compress splintered stock under the press until the fibers mat into usable cardboard scrap."
RECIPE.model = "models/mosi/fallout4/props/junk/burntmagazine.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["wood_scrap"] = 1,
}
RECIPE.requirementAlternatives = {
	{
		{ substance = "purified_water", volume = 0.25 }, -- 250 mL
		{ substance = "water", volume = 0.5 },           -- 500 mL
	},
}
RECIPE.results = {
	["cardboardscraps"] = 2,
}
RECIPE.craftingTime = 14
RECIPE.craftingStationType = "hydraulic_press"
RECIPE.craftingSoundStart = "buttons/lever2.wav"
RECIPE.craftingSoundLoop = {
	"buttons/lever5.wav",
	"buttons/lever6.wav",
	"buttons/lever7.wav",
	"ambient/water/water_splash1.wav",
}
RECIPE.craftingSoundLoopInterval = 0.5
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
	"physics/wood/wood_box_impact_hard2.wav",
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