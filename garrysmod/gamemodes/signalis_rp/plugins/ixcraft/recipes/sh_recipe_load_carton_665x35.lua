RECIPE.name = "Load 6.65x35mm Large Carton"
RECIPE.description = "Assemble one carton with 750 rounds of 6.65x35mm."
RECIPE.model = "models/rifle cartridges box/rifle cartridges box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_small"] = 750,
	["loose_bullet_small"] = 750,
	["bullet_primer"] = 750,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.1375 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["665x35mm_carton"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingStationType = "reloading_bench"
RECIPE.craftingSoundStart = {
	"items/ammocrate_open.wav",
}
RECIPE.craftingSoundLoop = {
	"uh/ammo/wpn_ammo_pickup_01.wav",
	"uh/ammo/wpn_ammo_pickup_02.wav",
	"uh/ammo/wpn_ammo_pickup_03.wav",
}
RECIPE.craftingSoundLoopInterval = 1.2
RECIPE.craftingSoundFinish = {
	"items/ammocrate_close.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "reloading_bench") then
		return false, "You need to be near a reloading bench."
	end
end)
