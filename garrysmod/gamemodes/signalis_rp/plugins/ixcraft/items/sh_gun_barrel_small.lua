ITEM.name = "Gun Barrel, Small"
ITEM.description = "Short-length rifled barrel for sidearms."
ITEM.model = "models/pistol barrel/pistol barrel.mdl"
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 0.5
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 2

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
