ITEM.name = "Magnet"
ITEM.description = "Industrial permanent magnet."
ITEM.model = "models/illusion/eftcontainers/magnet.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.3
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
