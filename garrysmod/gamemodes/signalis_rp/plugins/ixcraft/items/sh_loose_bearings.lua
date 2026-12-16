ITEM.name = "Loose Bearings"
ITEM.description = "Lead shot pellets suitable for reloading buckshot hulls (~00 buck)."
ITEM.model = "models/mosi/fallout4/props/junk/bobbypinbox.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Ammunition"

ITEM.stackable = true
ITEM.stacklimit = 250

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
