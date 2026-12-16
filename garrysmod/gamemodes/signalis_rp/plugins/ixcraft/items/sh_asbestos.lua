ITEM.name = "Asbestos"
ITEM.description = "Fibrous mineral used for thermal insulation."
ITEM.model = "models/mosi/fallout4/props/junk/components/asbestos.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.2
ITEM.category = "Intermediates and Junk"

ITEM.stackable = true
ITEM.stacklimit = 5

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
