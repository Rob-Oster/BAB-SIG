ITEM.name = "Ready PCB"
ITEM.model = "models/electrical circuit 2/electrical circuit 2.mdl"
ITEM.category = "Technical"
ITEM.description = "A double-sided circuit board. Used to wire and connect components. This one exhibits housing for computational equipment and chips."

ITEM.price = 150
ITEM.flag = "V"

ITEM.width = 2
ITEM.height = 2

ITEM.weight = 0.5
ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end