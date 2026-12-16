RECIPE.name = "Cast Glass from Silica"
RECIPE.description = "Melt and anneal silica powder into clear glass."
RECIPE.model = "models/mosi/fallout4/props/junk/components/glass.mdl"
RECIPE.category = "Forge"
RECIPE.tools = {
	"crucible",
	"smithingtongs",
}

RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select container(s) holding silica powder (4 L total):"
RECIPE.thermoRequirements = {
	{ substance = "silica_powder", volume = 4 },
}
RECIPE.results = {
	["glass"] = 8,
}

RECIPE.craftingTime = 20
RECIPE.craftingActionText = "Casting glass…"
RECIPE.craftingStationType = "metalworking_table"
RECIPE.craftingSoundStart = {
	"ambient/energy/spark1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.75
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"items/ammocrate_close.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "metalworking_table") then
		return false, "You need to be near a metalworking table."
	end
end)
