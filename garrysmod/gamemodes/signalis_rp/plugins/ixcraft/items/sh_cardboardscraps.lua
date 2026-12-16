ITEM.name = "Cardboard Scraps"
ITEM.description = "Recycled cardboard used for crafting."
ITEM.model = "models/mosi/fallout4/props/junk/burntmagazine.mdl"
ITEM.width = 1
ITEM.weight = .1
ITEM.height = 1
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 6

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end