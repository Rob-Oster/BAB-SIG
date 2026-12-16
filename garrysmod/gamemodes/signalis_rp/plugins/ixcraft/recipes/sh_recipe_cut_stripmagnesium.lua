RECIPE.name = "Cut Magnesium Strips"
RECIPE.description = "Shear a magnesium billet into thin ignition strips at a workbench."
RECIPE.model = "models/mosi/fallout4/props/junk/components/aluminum.mdl"
RECIPE.category = "Forge"
RECIPE.requirements = {
	["billetmagnesium"] = 1,
}
RECIPE.tools = {
	"metalworkkit",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 11
RECIPE.results = {
	["stripmagnesium"] = 9,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Cutting magnesium strips..."
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_box_impact_hard2.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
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
