RECIPE.name = "Fabricate Tailoring Kit"
RECIPE.description = "Make a compact field tailoring kit. Handy."
RECIPE.model = "models/props_se/junk_desk_deco_casket2.mdl"
RECIPE.category = "Tailoring"
RECIPE.requirements = {
	["cloth"] = 1,
	["leather"] = 1,
	["plastic_scrap"] = 1,
	["scrapmetal"] = 1,
	["screw"] = 2,
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 13
RECIPE.results = {
	["tailoring_kit"] = 1,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Assembling tailoring kit..."
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/cardboard/cardboard_box_impact_soft1.wav",
	"physics/cardboard/cardboard_box_impact_hard2.wav",
}
RECIPE.craftingSoundLoopInterval = 1.1
RECIPE.craftingSoundFinish = {
	"physics/cardboard/cardboard_box_break1.wav",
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
