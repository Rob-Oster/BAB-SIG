ITEM.name = "Mechanical Part, Medium"
ITEM.description = "Robust mechanical components for heavy machinery."
ITEM.model = "models/mosi/fallout4/props/junk/modbox.mdl"
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 0.8
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
