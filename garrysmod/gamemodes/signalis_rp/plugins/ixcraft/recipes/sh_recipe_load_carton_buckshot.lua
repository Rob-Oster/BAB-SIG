RECIPE.name = "Load 18.5x70mm Buckshot Carton"
RECIPE.description = "Assemble one carton with 200 buckshot shells."
RECIPE.model = "models/eternalis/items/weapons/ammo/12g/12g_box.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["hull_shotshell"] = 200,
	["loose_bearings"] = 1800,
	["bullet_primer"] = 200,
}
RECIPE.thermoRequirements = {
	{ substance = "gunpowder", volume = 0.083333 },
}
RECIPE.sfCraftSpecialty = "ammunition_manufacturing"
RECIPE.sfCraftRank = 2
RECIPE.sfCraftDC = 18
RECIPE.results = {
	["185x70mmbuckshot_carton"] = 1,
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
