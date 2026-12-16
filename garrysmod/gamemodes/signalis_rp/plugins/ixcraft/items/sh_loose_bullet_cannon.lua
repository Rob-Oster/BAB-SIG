ITEM.name = "Loose Bullet, Cannon"
ITEM.description = "Unfired projectile blank for light cannon and heavy shell assembly."
ITEM.model = "models/mosi/fallout4/props/junk/bobbypinbox.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.08
ITEM.category = "Ammunition"

ITEM.stackable = true
ITEM.stacklimit = 10

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
