ITEM.name = "Bullet Primer"
ITEM.description = "Sensitive chemical caps used for ammunition manufacturing."
ITEM.model = "models/capsule/capsule.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.001
ITEM.category = "Ammunition"

ITEM.stackable = true
ITEM.stacklimit = 500

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
