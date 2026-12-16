ITEM.name = "Coffee Filter"
ITEM.description = "A disposable paper filter for brewing coffee."
ITEM.model = "models/eternalis/items/library/paper.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.02
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 50

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end