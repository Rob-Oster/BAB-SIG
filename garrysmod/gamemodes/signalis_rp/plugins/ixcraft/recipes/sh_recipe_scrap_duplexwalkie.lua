RECIPE.name = "Scrap Duplex Walkie Talkie"
RECIPE.description = "Break down a duplex walkie for relays, boards, and scrap."
RECIPE.model = "models/yukon/cod/props/military/radio_small.mdl"
RECIPE.category = "Salvage"
RECIPE.requirements = {
	["duplexwalkie"] = 1,
}
RECIPE.sfCraftSpecialty = "electronics"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 18
RECIPE.results = {
	["eleccomp"] = 2,
	["pcb"] = 1,
	["relay"] = 1,
	["electrical_cable"] = 2,
	["plastic_scrap"] = 3,
	["scrapmetal"] = 1,
	["screw"] = 3,
}
RECIPE.craftingTime = 12
RECIPE.craftingActionText = "Scrapping duplex walkie talkie..."
RECIPE.craftingStationType = "tinkers_workbench"
RECIPE.craftingSoundStart = {
	"physics/plastic/plastic_box_impact_soft1.wav",
	"ambient/energy/spark1.wav",
}
RECIPE.craftingSoundLoop = {
	"physics/plastic/plastic_box_impact_hard1.wav",
	"physics/metal/metal_canister_impact_soft1.wav",
	"ambient/energy/spark2.wav",
	"buttons/lever5.wav",
}
RECIPE.craftingSoundLoopInterval = 1.25
RECIPE.craftingSoundFinish = {
	"physics/plastic/plastic_box_break1.wav",
	"physics/metal/metal_box_impact_soft1.wav",
	"buttons/button5.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end
	if not plugin.craft.IsNearStationType(client, "tinkers_workbench") then
		return false, "You need to be near a tinker's workbench."
	end
end)
