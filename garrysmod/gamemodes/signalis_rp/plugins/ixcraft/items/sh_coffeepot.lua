ITEM.name = "Coffee Jar"
ITEM.model = "models/coffe/coffe.mdl"
ITEM.category = "Misc"
ITEM.description = "A small jar of ground coffee. Steep through a paper filter for a delicious drink."
ITEM.category = "Food and Drink"

ITEM.price = 10
ITEM.flag = "V"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = .01

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
