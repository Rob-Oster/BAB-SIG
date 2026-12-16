ITEM.name = "Small Stone"
ITEM.description = "A small stone. Useful for all sorts of things."
ITEM.model = Model("models/props_mining/rock_caves01c.mdl")
ITEM.category = "Intermediates and Junk"

ITEM.width = 2
ITEM.height = 2
ITEM.weight = 1

ITEM.stackable = true
ITEM.stacklimit = 40

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
