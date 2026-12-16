ITEM.name = "Pen"
ITEM.description = "Standard AEON-issue writing tool. Black ink."
ITEM.model = "models/mosi/fallout4/props/junk/pen.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.02
ITEM.category = "Writing"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
