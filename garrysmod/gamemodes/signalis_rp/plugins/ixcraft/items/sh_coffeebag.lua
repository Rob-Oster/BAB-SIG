ITEM.name = "Bag of Coffee"
ITEM.model = "models/coffee_bag/coffee_bag.mdl"
ITEM.category = "Food and Drink"
ITEM.description = "A bag of coffee beans. Pour into a machine or painstakingly grind them up yourself with some sort of blunt instrument."

ITEM.price = 10
ITEM.flag = "V"

ITEM.width = 2
ITEM.height = 2

ITEM.weight = .04

ITEM.stackable = true
ITEM.stacklimit = 25

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
