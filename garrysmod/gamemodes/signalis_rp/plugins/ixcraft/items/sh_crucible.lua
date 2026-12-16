ITEM.name = "Crucible"
ITEM.description = "High-temperature ceramic vessel for melting metals."
ITEM.model = "models/props_c17/pottery01a.mdl"
ITEM.material = "models/gibs/metalgibs/metal_gibs"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 3.5
ITEM.category = "Technical"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
