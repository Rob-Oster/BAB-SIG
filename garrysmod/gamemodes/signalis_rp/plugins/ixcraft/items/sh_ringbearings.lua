ITEM.name = "Ring Bearings"
ITEM.model = "models/gen bearing/gen bearing.mdl"
ITEM.category = "Technical"
ITEM.description = "A small tube of ring bearings."

ITEM.price = 10
ITEM.flag = "V"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.1

ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 4

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end