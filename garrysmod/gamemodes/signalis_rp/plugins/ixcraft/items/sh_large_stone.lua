ITEM.name = "Large Stone"
ITEM.description = "A huge hunk of stone. Usually too big to be much use."
ITEM.model = Model("models/props_mining/rock_caves01a.mdl")
ITEM.category = "Intermediates and Junk"

ITEM.width = 2
ITEM.height = 2
ITEM.weight = 10

ITEM.stackable = true
ITEM.stacklimit = 4

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
