ITEM.name = "Terminal Set"
ITEM.model = "models/gen terminal set/gen terminal set.mdl"
ITEM.category = "Technical"
ITEM.description = "A small box containing electrical positive and negative terminals."

ITEM.price = 20
ITEM.flag = "V"

ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.1

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end