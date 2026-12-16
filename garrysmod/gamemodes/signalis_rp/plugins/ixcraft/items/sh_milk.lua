ITEM.name = "Milk Carton"
ITEM.model = Model("models/milk/milk.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.description = "Don't ask where it's from or why it doesn't spoil. Tastes sweet and creamy."
ITEM.category = "Food and Drink"
-- Addon may replace this MDL in-place; SpawnIcon keeps the old mesh. Live ikon rebakes via ClientsideModel.
ITEM.liveIcon = true

ITEM.isThermoContainer = true
ITEM.fluidCapacity = 0.8
ITEM.canStore = {"Liquid"}
ITEM.currentlyStored = "milk"
ITEM.currentVolume = 0

ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true

ITEM.weight = 0.2
