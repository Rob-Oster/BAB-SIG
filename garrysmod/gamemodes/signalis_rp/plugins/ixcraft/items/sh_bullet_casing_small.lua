ITEM.name = "Bullet Casing, Small"
ITEM.description = "Spent brass for low-caliber rounds."
ITEM.model = "models/mosi/fallout4/props/junk/bobbypinbox.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.005
ITEM.category = "Ammunition"

ITEM.stackable = true
ITEM.stacklimit = 100

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
