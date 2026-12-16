ITEM.name = "Fire Control Group"
ITEM.description = "Trigger mechanism and internal firing components."
ITEM.model = "models/shotgun stm/shotgun stm.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.4
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 2

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
