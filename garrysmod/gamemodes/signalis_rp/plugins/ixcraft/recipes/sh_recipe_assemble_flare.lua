RECIPE.name = "Assemble Flare"
RECIPE.description = "Pack a tube casing with magnesium strips into a self-igniting handheld flare."
RECIPE.model = "models/eternalis/items/technical/flare.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["thermiteflarecasing"] = 1,
	["stripmagnesium"] = 1,
}
RECIPE.sfCraftSpecialty = "demolitions"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["flare"] = 1,
}
RECIPE.craftingTime = 8
RECIPE.craftingActionText = "Assembling flare..."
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
