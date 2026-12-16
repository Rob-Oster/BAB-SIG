ITEM.name = "Stone"
ITEM.description = "A hunk of workable stone."
ITEM.model = Model("models/props_junk/rock001a.mdl")
ITEM.category = "Intermediates and Junk"

ITEM.width = 2
ITEM.height = 2
ITEM.weight = 4

ITEM.stackable = true
ITEM.stacklimit = 10

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
