RECIPE.name = "Press Cardboard to Paper"
RECIPE.description = "Soak shredded cardboard under the press, squeeze out pulp, and sheet two usable pages once the stock has dried enough to handle."
RECIPE.model = "models/eternalis/items/library/paper.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["cardboardscraps"] = 1,
}
RECIPE.requirementAlternatives = {
	{
		{ substance = "purified_water", volume = 0.25 }, -- 250 mL
		{ substance = "water", volume = 0.5 },           -- 500 mL
	},
}
RECIPE.results = {
	["paper"] = 2,
}
RECIPE.craftingTime = 10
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
	"physics/cardboard/cardboard_box_impact_soft1.wav",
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