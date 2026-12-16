ITEM.name = "Boiled Carrot"
ITEM.description = "A simple boiled carrot. Edible and filling."
ITEM.model = "models/carrot/carrot.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Food and Drink"

ITEM.functions.Eat = {
	icon = "icon16/cake.png",
	tip = "eatTip",
	OnRun = function(item)
		local client = item.player
		if (IsValid(client)) then
			client:Notify("You eat the boiled carrot.")
		end
		return true
	end,
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end
}
