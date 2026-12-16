ITEM.name = "Metal Beam"
ITEM.description = "A length of structural steel beam, suitable for bridges, bracing, and welding into larger assemblies."
ITEM.model = "models/expandedassets/css/nuke/beama64.mdl"
ITEM.width = 5
ITEM.height = 2
ITEM.weight = 10
ITEM.category = "Fabrication"

ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
