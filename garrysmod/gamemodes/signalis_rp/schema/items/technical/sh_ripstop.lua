ITEM.name = "Ripstop Fabric"
ITEM.model = Model("models/fabric/fabric.mdl")
ITEM.description = "Nylon woven fabric resistant to tearing and ripping."
ITEM.skin = 0

ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.2

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end