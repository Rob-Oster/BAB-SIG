ITEM.name = "Silicon Tubing"
ITEM.description = "Flexible, heat-resistant tubing for fluid transfer."
ITEM.model = "models/illusion/eftcontainers/silicontube.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.2
ITEM.category = "Technical"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
