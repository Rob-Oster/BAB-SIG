ITEM.name = "Plastic Scrap"
ITEM.description = "Recycled polymer fragments. Useful for basic fabrication."
ITEM.model = "models/mosi/fallout4/props/junk/components/plastic.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.1
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
