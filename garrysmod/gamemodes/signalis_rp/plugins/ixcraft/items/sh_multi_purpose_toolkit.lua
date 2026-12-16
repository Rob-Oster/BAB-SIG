ITEM.name = "Multi-Purpose Toolkit"
ITEM.description = "A comprehensive set of tools for mechanical and electronic repair."
ITEM.model = "models/illusion/eftcontainers/toolset.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 4.2
ITEM.category = "Tools"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
