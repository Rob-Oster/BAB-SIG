ITEM.name = "Leather"
ITEM.description = "Treated hide for equipment straps and grips."
ITEM.model = "models/mosi/fallout4/props/junk/components/leather.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.25
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
