RECIPE.name = "Bulk Assemble 50mm HE Shells (10x)"
RECIPE.description = "Assemble ten 50mm HE shells."
RECIPE.model = "models/gredwitch/bombs/75mm_shell.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["loose_bullet_cannon"] = 9,
	["bullet_casing_cannon"] = 9,
	["bullet_primer"] = 9,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 3.6 },
	{ substance = "trinitrotoluene", volume = 2.25 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 29
RECIPE.productType = "bulkcommodity"
RECIPE.results = {
	["shell_50mm_he"] = 10,
}
RECIPE.craftingTime = 90
RECIPE.craftingStationType = "reloading_bench"
RECIPE.craftingSoundStart = {
	"items/ammocrate_open.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoop = {
	"uh/ammo/wpn_ammo_pickup_01.wav",
	"uh/ammo/wpn_ammo_pickup_02.wav",
	"uh/ammo/wpn_ammo_pickup_03.wav",
	"weapons/ar2/ar2_reload_rotate.wav",
}
RECIPE.craftingSoundLoopInterval = 1.2
RECIPE.craftingSoundFinish = {
	"items/ammocrate_close.wav",
	"physics/metal/metal_barrel_impact_hard1.wav",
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
