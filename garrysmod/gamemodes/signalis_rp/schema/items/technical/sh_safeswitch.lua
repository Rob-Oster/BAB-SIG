ITEM.name = "Safety Switch"
ITEM.description = "A toggleable, normally-closed safety switch."
ITEM.model = Model("models/gen safe disconnection device/gen safe disconnection device.mdl")

ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.1

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end