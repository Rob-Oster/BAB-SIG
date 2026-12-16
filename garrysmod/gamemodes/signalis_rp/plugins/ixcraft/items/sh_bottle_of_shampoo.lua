ITEM.name = "Bottle of Shampoo"
ITEM.description = "Liquid surfactant for hair and scalp cleansing."
ITEM.model = "models/illusion/eftcontainers/shampoo.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.4
ITEM.category = "Medical"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
