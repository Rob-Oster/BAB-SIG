ITEM.name = "Sandbag"
ITEM.description = "A filled sandbag for stacking walls, gabions, and hasty cover."
ITEM.model = "models/yukon/cod/props/military/sandbag_single_flat.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 4
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
