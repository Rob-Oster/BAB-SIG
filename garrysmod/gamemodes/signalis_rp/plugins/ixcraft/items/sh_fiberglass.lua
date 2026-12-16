ITEM.name = "Fiberglass"
ITEM.description = "Reinforced glass filaments for structural fabrication."
ITEM.model = "models/mosi/fallout4/props/junk/components/fiberglass.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.15
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 6

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
