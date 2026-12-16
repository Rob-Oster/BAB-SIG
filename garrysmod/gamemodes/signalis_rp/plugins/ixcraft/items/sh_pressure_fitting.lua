ITEM.name = "Pressure Fitting"
ITEM.description = "Threaded coupling with integrated pressure gauge."
ITEM.model = "models/illusion/eftcontainers/pressuregauge.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.4
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
