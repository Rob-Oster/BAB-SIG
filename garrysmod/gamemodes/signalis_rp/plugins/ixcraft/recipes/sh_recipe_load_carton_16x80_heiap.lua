RECIPE.name = "Load 16x80mm HEIAP Carton"
RECIPE.description = "Assemble one carton with 200 HEIAP rounds (steel cores, burster charge, and magnesium strips)."
RECIPE.model = "models/eternalis/items/weapons/ammo/ammonitroexpress/ammonitroexpress_box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_large"] = 200,
	["loose_bullet_large"] = 200,
	["bullet_primer"] = 200,
	["billetsteel"] = 25,
	["stripmagnesium"] = 50,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 1.5 },
	{ substance = "trinitrotoluene", volume = 1.25 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 24
RECIPE.results = {
	["16x80mmheiap_carton"] = 1,
}
RECIPE.craftingTime = 14
RECIPE.craftingStationType = "reloading_bench"
RECIPE.craftingSoundStart = {
	"items/ammocrate_open.wav",
}
RECIPE.craftingSoundLoop = {
	"uh/ammo/wpn_ammo_pickup_01.wav",
	"uh/ammo/wpn_ammo_pickup_02.wav",
	"uh/ammo/wpn_ammo_pickup_03.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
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
