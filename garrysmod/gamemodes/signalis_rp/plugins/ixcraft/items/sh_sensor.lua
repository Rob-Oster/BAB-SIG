ITEM.name = "Sensor"
ITEM.description = "Delicate electronic module for environmental scanning."
ITEM.model = "models/mosi/fallout4/props/junk/sensor.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.2
ITEM.category = "Technical"

ITEM.stackable = true
ITEM.stacklimit = 3

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
