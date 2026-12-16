RECIPE.name = "Fabricate Document Box"
RECIPE.description = "Form plastic scrap around a cardboard core, snap in a paper label strip, and fold a cheap but sturdy document box."
RECIPE.model = "models/wick/wrbstalker/anomaly/items/wick_box_toolkit_ammo.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["plastic_scrap"] = 2,
	["cardboardscraps"] = 2,
	["paper"] = 1,
}
RECIPE.results = {
	["documentbox"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingActionText = "Forming document box…"
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/plastic/plastic_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/plastic/plastic_box_impact_soft1.wav",
	"physics/plastic/plastic_box_impact_hard1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/plastic/plastic_box_break1.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "workbench") then
		return false, "You need to be near a workbench."
	end
end)