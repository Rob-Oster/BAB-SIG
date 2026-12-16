ITEM.name = "Sugar Cube"
ITEM.description = "Refined sucrose. High caloric density. (Box total: 500g)"
ITEM.model = "models/illusion/eftcontainers/sugar.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.0035
ITEM.category = "Food and Drink"

ITEM.stackable = true
ITEM.stacklimit = 144

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
