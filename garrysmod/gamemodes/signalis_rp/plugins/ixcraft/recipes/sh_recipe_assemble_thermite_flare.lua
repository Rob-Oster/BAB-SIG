RECIPE.name = "Assemble Thermite Flare"
RECIPE.description = "Pack a tube casing with magnesium strips and thermite mix into a handheld thermite flare."
RECIPE.model = "models/eternalis/items/technical/thermite.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["thermiteflarecasing"] = 1,
	["stripmagnesium"] = 2,
}
RECIPE.thermoRequirements = {
	{ substance = "thermite", volume = 0.08 },
}
RECIPE.sfCraftSpecialty = "demolitions"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["thermite_flare"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingActionText = "Assembling thermite flare..."
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"buttons/button5.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "workbench") then
		return false, "You need to be near a workbench."
	end
end)
