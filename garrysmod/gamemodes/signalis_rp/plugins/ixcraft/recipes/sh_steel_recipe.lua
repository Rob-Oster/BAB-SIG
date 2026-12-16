RECIPE.name = "Alloy Steel"
RECIPE.description = "Carburize iron billets with carbon at a forge. You need at least 10 L of carbon on hand in your containers; the batch only consumes 1 L."
RECIPE.model = "models/mosi/fallout4/props/junk/components/steel.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["billetiron"] = 5,
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.sfSmelting = true
RECIPE.results = {
	["billetsteel"] = 5,
}
RECIPE.tools = {
	"crucible",
	"smithinghammer",
	"smithing_tongs",
}

RECIPE.fluidSourceOnly = true
RECIPE.fluidRequirementText = "Select container(s) holding carbon (min 10 L; 1 L consumed per batch):"
RECIPE.thermoRequirements = {
	{ substance = "carbon", volume = 1, minVolume = 10 },
}

RECIPE.craftingTime = 60
RECIPE.craftingStationType = "forge"
RECIPE.craftingSoundStart = "ambient/fire/ignite.wav"
RECIPE.craftingSoundLoop = "ambient/fire/fire_big_loop1.wav"
RECIPE.craftingSoundLoopNative = true
RECIPE.craftingSoundFinish = "ambient/fire/mtov_flame2.wav"

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "forge") then
		return false, "You need to be near a forge."
	end
end)
