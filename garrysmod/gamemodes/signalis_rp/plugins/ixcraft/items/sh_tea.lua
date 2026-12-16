ITEM.name = "Tea Bag"
ITEM.model = "models/tea_bag/tea_bag.mdl"
ITEM.description = "The box says that it's a typical CTC black tea."
ITEM.category = "Food and Drink"

ITEM.price = 10
ITEM.flag = "V"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 1

ITEM.stackable = true
ITEM.stacklimit = 20

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
-- test