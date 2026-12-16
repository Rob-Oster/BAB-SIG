ITEM.name = "Acid"
ITEM.description = "Corrosive industrial chemical in a sealed container."
ITEM.model = "models/mosi/fallout4/props/junk/components/acid.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.6
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 2

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
