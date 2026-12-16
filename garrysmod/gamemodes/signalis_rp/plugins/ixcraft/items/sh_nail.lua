ITEM.name = "Nail"
ITEM.description = "Steel fastener for structural reinforcement."
ITEM.model = "models/illusion/eftcontainers/nailpack.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.01
ITEM.category = "Intermediates and Junk"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
