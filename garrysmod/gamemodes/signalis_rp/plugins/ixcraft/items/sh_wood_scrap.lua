ITEM.name = "Wood Scrap"
ITEM.description = "Rare organic material used in furniture and specialized tools."
ITEM.model = "models/mosi/fallout4/props/junk/components/wood.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.3
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
