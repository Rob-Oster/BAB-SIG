ITEM.name = "Printed Circuit Board"
ITEM.model = "models/electrical circuit 1/electrical circuit 1.mdl"
ITEM.category = "Technical"
ITEM.description = "A double-sided circuit board. Used to wire and connect components."

ITEM.price = 100
ITEM.flag = "V"

ITEM.width = 2
ITEM.height = 2

ITEM.weight = 0.5
ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end