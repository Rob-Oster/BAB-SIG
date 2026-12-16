ITEM.name = "Gun Barrel, Medium"
ITEM.description = "Standard length barrel for shotguns or carbines."
ITEM.model = "models/shotgun barrel/shotgun barrel.mdl"
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 1.1
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
