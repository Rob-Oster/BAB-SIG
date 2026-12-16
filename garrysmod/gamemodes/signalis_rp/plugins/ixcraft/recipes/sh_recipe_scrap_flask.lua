RECIPE.name = "Scrap Flask"
RECIPE.description = "Cut apart an empty water flask at the tinker's bench and recover plastic scrap."
RECIPE.model = "models/flask/flask.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["flask"] = 1,
}
RECIPE.requirementsMustBeEmpty = {
	["flask"] = true,
}
RECIPE.results = {
	["plastic_scrap"] = 3,
}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Scrapping flask…"
RECIPE.craftingStationType = "tinkers_workbench"
RECIPE.craftingSoundStart = {
	"physics/plastic/plastic_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/plastic/plastic_box_impact_soft1.wav",
	"physics/plastic/plastic_box_impact_hard1.wav",
	"buttons/lever5.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/plastic/plastic_box_break1.wav",
	"physics/plastic/plastic_box_break2.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)
