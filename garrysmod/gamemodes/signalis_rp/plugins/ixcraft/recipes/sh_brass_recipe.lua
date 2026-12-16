RECIPE.name = "Alloy Brass"
RECIPE.description = "Melt copper and zinc billets at a forge to produce brass billets."
RECIPE.model = "models/mosi/fallout4/props/junk/components/gold.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["billetcopper"] = 6,
	["billetzinc"] = 4,
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 20
RECIPE.sfSmelting = true
RECIPE.results = {
	["billetbrass"] = 10,
}
RECIPE.tools = {
	"crucible",
	"smithinghammer",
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
