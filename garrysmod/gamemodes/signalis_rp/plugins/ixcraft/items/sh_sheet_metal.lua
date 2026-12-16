ITEM.name = "Sheet Metal"
ITEM.description = "A cut panel of salvaged ferrous scrap, stiff enough for small rigid assemblies."
ITEM.model = "models/props_debris/metal_panel02a.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 1.25
ITEM.category = "Fabrication"

ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
