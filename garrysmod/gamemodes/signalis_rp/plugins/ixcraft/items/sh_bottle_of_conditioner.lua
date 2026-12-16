ITEM.name = "Bottle of Conditioner"
ITEM.description = "Hair treatment solution."
ITEM.model = "models/mosi/fallout4/props/junk/wonderglue_large.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.4
ITEM.category = "Medical"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
