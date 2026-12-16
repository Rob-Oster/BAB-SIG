RECIPE.name = "Load 7.62x51mm Large Carton"
RECIPE.description = "Assemble one carton with 500 rounds of 7.62x51mm."
RECIPE.model = "models/ammopmo/762by51/762enpa.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["bullet_casing_medium"] = 500,
	["loose_bullet_medium"] = 500,
	["bullet_primer"] = 500,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.133333 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.results = {
	["762x51mm_carton"] = 1,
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
RECIPE.craftingSoundLoopInterval = 1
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