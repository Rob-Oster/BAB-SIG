ITEM.name = "Reel of Wire"
ITEM.description = "Handy-Dandy conductive silver wire."
ITEM.model = Model("models/wire reel/wire reel.mdl")

ITEM.width = 1
ITEM.height = 1


ITEM.weight = 0.1
ITEM.stackable = true
ITEM.stacklimit = 10

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end