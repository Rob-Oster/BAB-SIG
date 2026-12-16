ITEM.name = "Lens"
ITEM.description = "Quality optical lens for focusing light."
ITEM.model = "models/illusion/eftcontainers/nixxorlens.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.05
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 8

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
