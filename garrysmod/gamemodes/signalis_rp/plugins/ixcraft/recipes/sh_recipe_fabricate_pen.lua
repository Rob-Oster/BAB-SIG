RECIPE.name = "Fabricate Pen"
RECIPE.description = "Seat a small mechanical insert in a trimmed thermite flare casing and cap it into a working ballpoint pen."
RECIPE.model = "models/mosi/fallout4/props/junk/pen.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["thermiteflarecasing"] = 1,
	["mechanical_part_small"] = 1,
}
RECIPE.results = {
	["pen"] = 1,
}
RECIPE.craftingTime = 16
RECIPE.craftingActionText = "Assembling pen…"
RECIPE.craftingStationType = "workbench"
RECIPE.craftingSoundStart = {
	"physics/metal/metal_box_impact_soft1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/metal/metal_canister_impact_soft1.wav",
	"ambient/energy/weld1.wav",
	"ambient/energy/weld2.wav",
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
