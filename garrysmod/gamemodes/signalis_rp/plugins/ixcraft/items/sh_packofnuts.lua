ITEM.name = "Pack of Lock Nuts"
ITEM.description = "Nylon thread lock nuts. Electro-galvanized fasteners."
ITEM.model = Model("models/misc/signalis_misc_ei_pack2/signalis_misc_ei_pack2.mdl")

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 20

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end