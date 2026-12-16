ITEM.name = "Concrete Block"
ITEM.description = "A dense concrete block used to reinforce bollards and heavy fortifications."
ITEM.model = "models/mosi/fallout4/props/junk/components/concrete.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 2.5
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
