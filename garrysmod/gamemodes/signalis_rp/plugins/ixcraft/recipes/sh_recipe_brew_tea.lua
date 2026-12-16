local KETTLE_UID = "kettle"
local KETTLE_LITERS = 1

local function findKettleHolding(inventory, substanceId, minLiters)
	if not inventory or not inventory.GetItems or not substanceId or not ix.thermo then
		return nil
	end

	local sid = string.lower(string.Trim(tostring(substanceId)))
	if sid == "" then
		return nil
	end

	minLiters = math.max(tonumber(minLiters) or 0, 0)
	local candidates = {}

	for _, it in pairs(inventory:GetItems()) do
		if it.uniqueID == KETTLE_UID and ix.thermo.IsThermoContainer(it) then
			if ix.thermo.GetStoredSubstanceID(it) == sid and ix.thermo.GetCurrentVolume(it) + 1e-6 >= minLiters then
				candidates[#candidates + 1] = it
			end
		end
	end

	if #candidates == 0 then
		return nil
	end

	table.sort(candidates, function(a, b)
		return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
	end)

	return candidates[1]
end

local function findKettleWithHotWater(inventory, plugin)
	if not plugin or not plugin.craft then
		return nil
	end

	local pot = findKettleHolding(inventory, "purified_water", KETTLE_LITERS)
	if pot then
		return pot
	end

	return findKettleHolding(inventory, "water", KETTLE_LITERS)
end

RECIPE.name = "Brew Tea"
RECIPE.description = "Drop a bag into a full kettle of hot water and let it steep until the liquor turns amber. It's a good thing these kettles are designed to steep tea too; who needs a teapot?"
RECIPE.model = "models/eternalis/items/rations/kettle.mdl"
RECIPE.category = "Cooking"
RECIPE.sfCraftSpecialty = "cooking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.requirements = {
	["tea"] = 1,
}
RECIPE.tools = {
	"kettle",
}
RECIPE.results = {}
RECIPE.craftingTime = 30
RECIPE.craftingSoundLoop = {
	"ambient/water/drip1.wav",
}
RECIPE.craftingSoundLoopInterval = 3

RECIPE:PostHook("OnCanCraft", function(recipeTable, client)
	local plugin = ix.plugin.list["ixcraft"]
	local char = client:GetCharacter()

	if not char then
		return false
	end

	local kettle = findKettleWithHotWater(char:GetInventory(), plugin)

	if not kettle then
		return false, string.format("Your kettle must hold at least %d L of water or purified water.", KETTLE_LITERS)
	end

	return true
end)

RECIPE:PostHook("OnCraft", function(recipeTable, client)
	if not SERVER then
		return
	end

	local plugin = ix.plugin.list["ixcraft"]
	local char = client:GetCharacter()

	if not char then
		return false, "@CraftConsumeFail"
	end

	local kettle = findKettleWithHotWater(char:GetInventory(), plugin)

	if not kettle then
		return false, "@CraftConsumeFail"
	end

	if not plugin or not plugin.craft or plugin.craft.ApplyFluidToItem(kettle, "tea", KETTLE_LITERS, 1) ~= true then
		return false, "@CraftConsumeFail"
	end

	client:Notify("The kettle now holds a liter of hot tea.")

	return true
end)