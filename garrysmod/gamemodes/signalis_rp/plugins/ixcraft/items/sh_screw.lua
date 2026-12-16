ITEM.name = "Screw"
ITEM.description = "Standardized threaded steel fastener."
ITEM.model = "models/mosi/fallout4/props/junk/components/screws.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.01
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
