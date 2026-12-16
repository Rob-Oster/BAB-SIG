ITEM.name = "Lightbulb"
ITEM.description = "Replacement vacuum bulb for interior lighting."
ITEM.model = "models/mosi/fallout4/props/junk/lightbulb.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.05
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 4

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
