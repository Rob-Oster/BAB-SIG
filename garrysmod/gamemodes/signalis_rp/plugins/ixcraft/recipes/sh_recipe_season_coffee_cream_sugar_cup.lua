local EPS = 1e-3

local function findExactDrinkContainer(inventory, substanceID, liters)
	if not inventory or not inventory.GetItems or not ix.thermo then
		return nil
	end

	local sid = string.lower(string.Trim(tostring(substanceID or "")))
	if sid == "" then
		return nil
	end

	local candidates = {}
	for _, item in pairs(inventory:GetItems()) do
		if ix.thermo.IsThermoContainer(item)
		and ix.thermo.GetStoredSubstanceID(item) == sid
		and math.abs(ix.thermo.GetCurrentVolume(item) - liters) <= EPS then
			candidates[#candidates + 1] = item
		end
	end

	table.sort(candidates, function(a, b)
		return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
	end)

	return candidates[1]
end

RECIPE.name = "Coffee with Cream and Sugar (Cup)"
RECIPE.description = "Add sugar and milk to a container holding exactly 250 mL of coffee."
RECIPE.model = "models/eternalis/items/rations/kettle.mdl"
RECIPE.category = "Cooking"
RECIPE.sfCraftSpecialty = "cooking"
RECIPE.sfCraftRank = 0
RECIPE.sfCraftDC = 12
RECIPE.requirements = {
	["sugar_cube"] = 2,
}
RECIPE.thermoRequirements = {
	{ substance = "milk", volume = 0.05 },
}
RECIPE.results = {}
RECIPE.craftingTime = 6
RECIPE.craftingActionText = "Seasoning coffee..."
RECIPE.craftingSoundLoop = {
	"ambient/water/drip1.wav",
	"ambient/water/drip2.wav",
}
RECIPE.craftingSoundLoopInterval = 2

RECIPE:PostHook("OnCanCraft", function(_, client)
	local char = client:GetCharacter()
	if not char then
		return false
	end

	local vessel = findExactDrinkContainer(char:GetInventory(), "coffee", 0.25)
	if not vessel then
		return false, "You need a container holding exactly 250 mL of coffee."
	end

	return true
end)

RECIPE:PostHook("OnCraft", function(_, client)
	if not SERVER then
		return
	end

	local plugin = ix.plugin.list["ixcraft"]
	local char = client:GetCharacter()
	if not char or not plugin or not plugin.craft then
		return false, "@CraftConsumeFail"
	end

	local vessel = findExactDrinkContainer(char:GetInventory(), "coffee", 0.25)
	if not vessel then
		return false, "@CraftConsumeFail"
	end

	if plugin.craft.ApplyFluidToItem(vessel, "coffee_cream_sugar", 0.25, 1) ~= true then
		return false, "@CraftConsumeFail"
	end

	client:Notify("The container now holds 250 mL of coffee with cream and sugar.")
	return true
end)
