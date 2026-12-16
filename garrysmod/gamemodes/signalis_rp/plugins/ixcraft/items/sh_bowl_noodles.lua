ITEM.name = "Bowl of Noodles"
ITEM.description = "Noodles tossed in salted, oiled broth. Enough to fill you."
ITEM.model = "models/misc/signalis_misc_cooking_bowl/signalis_misc_cooking_bowl.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Food and Drink"

ITEM.bodygroup = {
	food_inside = 5,
}

local function applyHunger(client)
	if (not IsValid(client)) then
		return
	end

	if (client.AddHunger) then
		client:AddHunger(-40)
	end
end

local function giveBowlAndChopsticks(item)
	local client = item.player

	if (!IsValid(client) or !client:GetCharacter()) then
		return true
	end

	local inv = client:GetCharacter():GetInventory()

	if (inv) then
		inv:Add("smallbowl", 1)
		inv:Add("chopsticks", 1)
	end

	return true
end

ITEM.functions.Eat = {
	icon = "icon16/cake.png",
	tip = "eatTip",
	OnRun = function(item)
		local client = item.player

		if (IsValid(client)) then
			applyHunger(client)
			client:Notify("You finish the noodles.")
		end

		return giveBowlAndChopsticks(item)
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity)
	end,
}

ITEM.functions.ThrowOut = {
	icon = "icon16/delete.png",
	tip = "throwOutTip",
	OnRun = function(item)
		local client = item.player

		if (IsValid(client)) then
			client:Notify("You empty the bowl.")
		end

		return giveBowlAndChopsticks(item)
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity)
	end,
}
