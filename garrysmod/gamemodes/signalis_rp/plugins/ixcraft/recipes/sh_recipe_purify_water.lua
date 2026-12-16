RECIPE.name = "Purify Water"
RECIPE.description = "Force kettle water through a charcoal membrane stack: the filter stays in your kit while all 8 L in the pot are replaced with purified water."
RECIPE.model = "models/kastrula/kastrula.mdl"
RECIPE.category = "Cooking"
RECIPE.tools = {
	"waterfilter",
	"stovepot",
}
RECIPE.craftingTime = 30
RECIPE.craftingSoundLoop = {
	"ambient/water/water_splash1.wav",
	"ambient/water/drip1.wav",
}
RECIPE.craftingSoundLoopInterval = 3

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not plugin or not plugin.craft then
		return true
	end

	local char = client:GetCharacter()

	if not char then
		return false
	end

	local pot = plugin.craft.FindStovepotHolding(char:GetInventory(), "water", 8)

	if not pot then
		return false, "Your stove pot must hold at least 8 L of water."
	end

	return true
end)

RECIPE:PreHook("OnCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]

	if not (plugin and plugin.craft) then
		return false, "@CraftConsumeFail"
	end

	local char = client:GetCharacter()

	if not char then
		return false, "@CraftConsumeFail"
	end

	local pot = plugin.craft.FindStovepotHolding(char:GetInventory(), "water", 8)

	if not pot then
		return false, "@CraftConsumeFail"
	end

	if plugin.craft.ApplyFluidToItem(pot, "purified_water", 8, 1) ~= true then
		return false, "@CraftConsumeFail"
	end

	client:Notify("The kettle now holds purified water.")

	return true
end)
