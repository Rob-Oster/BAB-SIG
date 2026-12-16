RECIPE.name = "Bulk Load 10x20mm (10x)"
RECIPE.description = "Assemble 10 cartons with 500 rounds each of 10x20mm."
RECIPE.model = "models/eternalis/items/weapons/ammo/10mm/10mm_box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_medium"] = 4500,
	["loose_bullet_medium"] = 4500,
	["bullet_primer"] = 4500,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.525 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 17
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["10x20mm_carton"] = 10,
}
RECIPE.craftingTime = 45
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
