ITEM.name = "Tank Trap Kit: Small"
ITEM.description = "A bundled set of cut beams and fasteners ready to assemble into a small hedgehog tank trap."
ITEM.model = "models/props_junk/ibeam01b_cluster01.mdl"
ITEM.width = 2
ITEM.height = 3
ITEM.weight = 20
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 2

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
