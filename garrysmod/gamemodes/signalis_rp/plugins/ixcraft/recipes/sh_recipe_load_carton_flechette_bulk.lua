RECIPE.name = "Bulk Load 18.5x70mm Flechette (10x)"
RECIPE.description = "Assemble 10 cartons with 200 flechette shells each."
RECIPE.model = "models/eternalis/items/weapons/ammo/12g/12g_box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["hull_shotshell"] = 1800,
	["loose_bullet_small"] = 12500,
	["bullet_primer"] = 1800,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.7 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 25
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["185x70mmflechette_carton"] = 10,
}
RECIPE.craftingTime = 60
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
