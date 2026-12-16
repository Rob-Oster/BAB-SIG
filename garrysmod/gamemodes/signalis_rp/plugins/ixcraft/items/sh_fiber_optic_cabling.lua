ITEM.name = "Fiber Optic Cabling"
ITEM.description = "Thin glass filaments for high-speed data transmission."
ITEM.model = "models/mosi/fallout4/props/junk/components/fiberoptic.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.05
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
