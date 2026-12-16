ITEM.name = "Mechanical Part, Small"
ITEM.description = "Precision gears and cogs for fine instruments."
ITEM.model = "models/mosi/fallout4/props/junk/components/gears.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.1
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
