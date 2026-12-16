RECIPE.name = "Load 12x41mmSR Large Carton"
RECIPE.description = "Assemble one carton with 200 rounds of 12x41mm semi-rimmed."
RECIPE.model = "models/eternalis/items/weapons/ammo/ammo357magnum/ammo357magnum_box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_large"] = 200,
	["loose_bullet_large"] = 200,
	["bullet_primer"] = 200,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.05 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 17
RECIPE.results = {
	["12x41mmsr_carton"] = 1,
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