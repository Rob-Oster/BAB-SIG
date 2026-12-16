ITEM.name = "Electrical Components"
ITEM.description = "A package of premade electrical parts. Contains resistors, capacitors, inductors, diodes and coated copper wires."
ITEM.model = Model("models/electronic components 1/electronic components 1.mdl")

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 4

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end