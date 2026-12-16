ITEM.name = "Adhesive"
ITEM.description = "Industrial-grade bonding agent for repairs."
ITEM.model = "models/mosi/fallout4/props/junk/components/adhesive.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.2
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
