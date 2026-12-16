RECIPE.name = "Bulk Load 6.65x35mm (10x)"
RECIPE.description = "Assemble 10 cartons with 750 rounds each of 6.65x35mm."
RECIPE.model = "models/rifle cartridges box/rifle cartridges box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_small"] = 6750,
	["loose_bullet_small"] = 6750,
	["bullet_primer"] = 6750,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 1.2375 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 19
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["665x35mm_carton"] = 10,
}
RECIPE.craftingTime = 50
RECIPE.craftingStationType = "reloading_bench"
RECIPE.craftingSoundStart = {
	"items/ammocrate_open.wav",
}
RECIPE.craftingSoundLoop = {
	"uh/ammo/wpn_ammo_pickup_01.wav",
	"uh/ammo/wpn_ammo_pickup_02.wav",
	"uh/ammo/wpn_ammo_pickup_03.wav",
}
RECIPE.craftingSoundLoopInterval = 1.0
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
