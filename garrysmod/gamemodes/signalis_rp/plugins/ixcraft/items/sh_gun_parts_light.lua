ITEM.name = "Gun Parts, Light"
ITEM.description = "Frame and receiver components for small firearms."
ITEM.model = "models/rifle stm(new)/rifle stm.mdl"
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 1.2
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
