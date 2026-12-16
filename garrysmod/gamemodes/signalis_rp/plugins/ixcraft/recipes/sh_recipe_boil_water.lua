RECIPE.name = "Boil Water"
RECIPE.description = "Boil dirty water in a stovepot until contaminants are cooked off. Yield scales with what you started with."
RECIPE.model = "models/kastrula/kastrula.mdl"
RECIPE.category = "Cooking"
RECIPE.tools = {
	"stovepot",
}

-- Fluid protocol (opt-in):
-- - consume all dirty water in selected source container(s)
-- - return 75% as potable water
-- - source is also destination (no separate fill picker)
RECIPE.fluidRequirementText = "Select dirty-water source container(s):"
RECIPE.fluidResultText = "Output is routed to selected source container(s)."
RECIPE.fillSourceWithProduct = true
RECIPE.validContainers = {"stovepot"}
RECIPE.maxSourceContainers = 1
RECIPE.maxFillContainers = 1

RECIPE.thermoRequirements = {
	{ substance = "dirty_water", volume = "*" },
}

RECIPE.thermoResults = {
	{ substance = "water", volume = "0.75 *" },
}

RECIPE.craftingTime = 60
RECIPE.craftingStationType = "heat_source"
RECIPE.craftingSoundLoop = {
	"ambient/energy/spark1.wav",
	"ambient/energy/spark2.wav",
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
}
RECIPE.craftingSoundLoopInterval = 4

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft) then
		return true
	end

	if not (plugin.craft.IsNearStationType and plugin.craft.IsNearStationType(client, "heat_source")) then
		return false, "You need to be near a heat source."
	end

	local char = client:GetCharacter()

	if not char then
		return false
	end

	local pot = plugin.craft.FindStovepotHolding(char:GetInventory(), "dirty_water", 0.001)

	if not pot then
		return false, "You need a stovepot that contains dirty water."
	end

	return true
end)
