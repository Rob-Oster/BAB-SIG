ITEM.name = "Gun Parts, Heavy"
ITEM.description = "Reinforced receiver components for high-caliber firearms."
ITEM.model = "models/pistol stm/pistol stm.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 2.5
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 1

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
