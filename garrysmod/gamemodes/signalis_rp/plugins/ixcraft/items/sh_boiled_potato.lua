
ITEM.name = "Boiled Potato"
ITEM.description = "A simple boiled potato. Edible and filling."
ITEM.model = "models/potato/potato.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Food and Drink"

ITEM.functions.Eat = {
	icon = "icon16/cake.png",
	tip = "eatTip",
	OnRun = function(item)
		local client = item.player
		if (IsValid(client)) then
			client:Notify("You eat the boiled potato.")
		end
		return true
	end,
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end
}
