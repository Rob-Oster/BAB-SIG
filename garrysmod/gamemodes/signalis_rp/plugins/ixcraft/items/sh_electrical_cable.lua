ITEM.name = "Electrical Cable"
ITEM.description = "Insulated heavy-duty wiring for power distribution."
ITEM.model = "models/illusion/eftcontainers/militarycable.mdl"
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 1.1
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 4

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
