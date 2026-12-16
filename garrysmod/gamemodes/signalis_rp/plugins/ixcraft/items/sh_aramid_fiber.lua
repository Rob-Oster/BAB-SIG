ITEM.name = "Aramid Fiber"
ITEM.description = "High-strength synthetic fibers used in ballistic armor."
ITEM.model = "models/mosi/fallout4/props/junk/components/ballisticfiber.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.05
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
