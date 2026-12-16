ITEM.name = "Gun Barrel, Large"
ITEM.description = "Long, heavy-duty rifled barrel for rifles."
ITEM.model = "models/stgw57 barrel/stgw57 barrel.mdl"
ITEM.width = 3
ITEM.height = 1
ITEM.weight = 2.1
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
