ITEM.name = "Reel of Razorwire"
ITEM.description = "A spool of razorwire for stringing anti-personnel obstacles."
ITEM.model = "models/mosi/fallout4/props/junk/cablespool.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 4
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 10

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
