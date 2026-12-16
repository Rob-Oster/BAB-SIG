ITEM.name = "Loose Bullet, Large"
ITEM.description = "Unfired projectile for high-caliber ammunition."
ITEM.model = "models/mosi/fallout4/props/junk/bobbypinbox.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.02
ITEM.category = "Ammunition"

ITEM.stackable = true
ITEM.stacklimit = 25

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
