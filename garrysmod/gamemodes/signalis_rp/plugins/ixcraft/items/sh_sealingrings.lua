ITEM.name = "Sealing Rings"
ITEM.model = "models/gen sealing rings/gen sealing rings.mdl"
ITEM.category = "Technical"
ITEM.description = "An assortment of 'O'-rings."

ITEM.price = 10
ITEM.flag = "V"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 10

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end