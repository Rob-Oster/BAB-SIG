ITEM.name = "Glass"
ITEM.description = "Fragments of transparent silica."
ITEM.model = "models/mosi/fallout4/props/junk/components/glass.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.2
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
