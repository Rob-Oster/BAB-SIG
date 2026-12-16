RECIPE.name = "Smelt Raw Galena"
RECIPE.description = "Smelt raw galena ore at a forge into lead billets."
RECIPE.model = "models/mosi/fallout4/props/junk/components/steel.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["galenaore"] = 1,
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.sfSmelting = true
RECIPE.results = {
	["billetlead"] = 7,
}
RECIPE.tools = {
	"crucible",
	"smithing_tongs",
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
