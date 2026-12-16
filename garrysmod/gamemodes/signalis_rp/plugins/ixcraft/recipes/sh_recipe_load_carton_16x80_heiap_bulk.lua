RECIPE.name = "Bulk Load 16x80mm HEIAP (10x)"
RECIPE.description = "Assemble 10 cartons with 200 HEIAP rounds each."
RECIPE.model = "models/eternalis/items/weapons/ammo/ammonitroexpress/ammonitroexpress_box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_large"] = 1800,
	["loose_bullet_large"] = 1800,
	["bullet_primer"] = 1800,
	["billetsteel"] = 225,
	["stripmagnesium"] = 450,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 13.5 },
	{ substance = "trinitrotoluene", volume = 11.25 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 28
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["16x80mmheiap_carton"] = 10,
}
RECIPE.craftingTime = 70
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
