RECIPE.name = "Assemble 50mm APC Shell"
RECIPE.description = "Assemble a 50mm APC shell with a copper ballistic cap over steel."
RECIPE.model = "models/gredwitch/bombs/75mm_shell.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["loose_bullet_cannon"] = 1,
	["bullet_casing_cannon"] = 1,
	["bullet_primer"] = 1,
	["billetsteel"] = 1,
	["billetcopper"] = 1,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.32 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 28
RECIPE.results = {
	["shell_50mm_apc"] = 1,
}
RECIPE.craftingTime = 20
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
RECIPE.craftingSoundLoopInterval = 1.5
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
