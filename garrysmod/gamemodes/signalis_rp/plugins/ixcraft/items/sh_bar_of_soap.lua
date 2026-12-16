ITEM.name = "Bar of Soap"
ITEM.description = "Basic hygiene product for cleaning."
ITEM.model = "models/illusion/eftcontainers/soap.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.15
ITEM.category = "Medical"

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
