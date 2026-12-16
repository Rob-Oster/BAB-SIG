RECIPE.name = "Machine Lock Nuts from Billet"
RECIPE.description = "Turn stock from a steel billet on a lathe."
RECIPE.model = "models/misc/signalis_misc_ei_pack2/signalis_misc_ei_pack2.mdl"
RECIPE.category = "Fabrication"
RECIPE.requirements = {
	["billetsteel"] = 1,
	["plastic_scrap"] = 1,
}
RECIPE.tools = {
	"smithinghammer",
	"metalworkkit",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 1
RECIPE.sfCraftDC = 16
RECIPE.results = {
	["packofnuts"] = 20,
}
RECIPE.craftingTime = 18
RECIPE.craftingActionText = "Turning and tapping lock nuts…"
RECIPE.craftingStationType = "lathe"
RECIPE.craftingSoundStart = "buttons/lever2.wav"
RECIPE.craftingSoundLoop = {
	"buttons/lever5.wav",
	"buttons/lever6.wav",
	"buttons/lever7.wav",
	"buttons/lever8.wav",
	"buttons/lever2.wav",
}
RECIPE.craftingSoundLoopInterval = 0.42
RECIPE.craftingSoundFinish = {
	"buttons/button5.wav",
}

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft and plugin.craft.IsNearStationType) then
		return true
	end

	if not plugin.craft.IsNearStationType(client, "lathe") then
		return false, "You need to be near a lathe."
	end
end)
