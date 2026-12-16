ITEM.name = "NPK Fertilizer"
ITEM.description = "Chemical compound for hydroponics or explosive synthesis."
ITEM.model = "models/mosi/fallout4/props/junk/components/fertilizer.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.5
ITEM.category = "Agriculture"

ITEM.stackable = true
ITEM.stacklimit = 2

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
