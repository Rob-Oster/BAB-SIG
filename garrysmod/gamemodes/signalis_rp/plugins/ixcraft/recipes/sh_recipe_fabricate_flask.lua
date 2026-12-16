RECIPE.name = "Fabricate Flask"
RECIPE.description = "Clamp plastic scrap on the electronics bench and form a water flask with the station’s built-in heat gun."
RECIPE.model = "models/flask/flask.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["plastic_scrap"] = 3,
}
RECIPE.results = {
	["flask"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingStationType = "electronic_workbench"
RECIPE.craftingSoundStart = {
	"ambient/energy/zap1.wav",
	"ambient/fire/ignite.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
	"ambient/energy/spark1.wav",
}
RECIPE.craftingSoundLoopInterval = 1.75
RECIPE.craftingSoundFinish = {
	"ambient/energy/zap3.wav",
	"physics/plastic/plastic_box_break1.wav",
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