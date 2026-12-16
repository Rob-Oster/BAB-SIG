RECIPE.name = "Sew Document Folder"
RECIPE.description = "Cut leather panels, line them with cloth, stitch in dividers, and rivet a clasp into a rigid document folder with room for a full file set."
RECIPE.model = "models/illusion/eftcontainers/intel.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["leather"] = 3,
	["cloth"] = 2,
	["screw"] = 1,
	["scrapmetal"] = 1,
}
RECIPE.sfCraftSpecialty = "tailoring"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.productType = "artisan"
RECIPE.results = {
	["documentcase"] = 1,
}
RECIPE.craftingTime = 26
RECIPE.craftingActionText = "Sewing document folder…"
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