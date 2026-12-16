ITEM.name = "Gas Piston Assembly"
ITEM.description = "Mechanism used for semi-automatic weapon cycling."
ITEM.model = "models/rifle gas cylinder/rifle gas cylinder.mdl"
ITEM.width = 2
ITEM.height = 1
ITEM.weight = 0.6
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 2

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
