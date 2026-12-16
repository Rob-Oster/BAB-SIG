RECIPE.name = "Form Bullet Casing, 50mm"
RECIPE.description = "Turn two 50mm brass cases from one brass billet on a lathe."
RECIPE.model = "models/gredwitch/bombs/75mm_shell.mdl"
RECIPE.category = "Munitions"
RECIPE.requirements = {
	["billetbrass"] = 1,
}
RECIPE.tools = {
	"smithinghammer",
	"metalworkkit",
}
RECIPE.sfCraftSpecialty = "metalworking"
RECIPE.sfCraftRank = 3
RECIPE.sfCraftDC = 29
RECIPE.results = {
	["bullet_casing_cannon"] = 2,
}

RECIPE.craftingTime = 12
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
