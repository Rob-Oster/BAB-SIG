ITEM.name = "Isopropyl Antiseptic"
ITEM.description = "Medical-grade cleaning agent for wound and tool sterilization."
ITEM.model = "models/mosi/fallout4/props/junk/components/antiseptic.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.4
ITEM.category = "Medical"

ITEM.stackable = true
ITEM.stacklimit = 4

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
