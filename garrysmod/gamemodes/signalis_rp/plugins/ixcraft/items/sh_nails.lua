ITEM.name = "Pack of Nails"
ITEM.description = "Pack of standard, ardox zinc galvanized nails."
ITEM.model = Model("models/misc/signalis_misc_ei_pack/signalis_misc_ei_pack.mdl")

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 20

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end