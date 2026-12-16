RECIPE.name = "Melt Large Bullet Casings"
RECIPE.description = "Melt one hundred fifty large brass cases into one brass billet."
RECIPE.model = "models/mosi/fallout4/props/junk/components/gold.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["bullet_casing_large"] = 150,
}
RECIPE.sfCraftSpecialty = "blacksmithing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.results = {
	["billetbrass"] = 1,
}
RECIPE.tools = {
	"crucible",
	"smithinghammer",
	"smithing_tongs",
}
RECIPE.craftingTime = 28
RECIPE.craftingActionText = "Melting large casings..."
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
