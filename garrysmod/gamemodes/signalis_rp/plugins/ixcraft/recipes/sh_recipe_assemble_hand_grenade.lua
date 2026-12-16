RECIPE.name = "Assemble Hand Grenade"
RECIPE.description = "Assemble a hand grenade from components."
RECIPE.model = "models/weapons/tfa_doi/w_stielhandgranate.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["grenadehandle"] = 1,
	["grenadeprimer"] = 1,
	["grenadecase"] = 1,
}
RECIPE.requirementAlternatives = {
	{
		{ substance = "gunpowder", volume = 0.035 },
		{ substance = "trinitrotoluene", volume = 0.25 },
	},
}
RECIPE.tools = {
	"multi_purpose_toolkit",
}
RECIPE.sfCraftSpecialty = "demolitions"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 15
RECIPE.results = {
	["sticknade"] = 1,
}
RECIPE.craftingTime = 10
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"buttons/lever2.wav",
	"physics/metal/metal_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"physics/metal/metal_sheet_impact_hard6.wav",
	"weapons/ar2/ar2_reload_rotate.wav",
	"weapons/ar2/ar2_reload_push.wav",
	"npc/combine_soldier/gear5.wav",
}
RECIPE.craftingSoundLoopInterval = 1.5
RECIPE.craftingSoundFinish = {
	"physics/metal/metal_barrel_impact_hard1.wav",
	"buttons/button5.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then return true end
	if not plugin.craft.IsNearStationType(client, "workbench") then
		return false, "You need to be near a workbench."
	end
end)