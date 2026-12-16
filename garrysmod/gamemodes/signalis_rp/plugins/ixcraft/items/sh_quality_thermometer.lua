ITEM.name = "Quality Thermometer"
ITEM.description = "Precision instrument for measuring thermal variance."
ITEM.model = "models/illusion/eftcontainers/thermometer.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.15
ITEM.category = "Technical"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
