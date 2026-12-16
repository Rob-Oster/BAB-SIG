ITEM.name = "Electrical Breadboard"
ITEM.description = "A electrical prototyping breadboard encasing in a blue bag."
ITEM.model = Model("models/electronic components 2/electronic components 2.mdl")

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.1

ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end