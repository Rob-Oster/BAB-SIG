ITEM.name = "Mechanical Part, Large"
ITEM.description = "Heavy drivetrain components for industrial equipment."
ITEM.model = "models/shotgun pump/shotgun pump.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 2.2
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
