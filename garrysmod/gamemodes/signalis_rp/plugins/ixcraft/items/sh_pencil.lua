ITEM.name = "Pencil"
ITEM.description = "Common graphite writing utensil."
ITEM.model = "models/mosi/fallout4/props/junk/pencil.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.01
ITEM.category = "Writing"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
