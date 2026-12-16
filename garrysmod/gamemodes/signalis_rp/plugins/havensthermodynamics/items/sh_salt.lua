ITEM.base = "base_thermo_container"
ITEM.name = "Bag of Salt"
ITEM.description = "A one-kilogram bag of salt."
ITEM.model = "models/flour/flour.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.1
ITEM.fluidCapacity = 1 -- 1 kg salt (weightPerLiter 1.2)
ITEM.canStore = {"Granule", "salt", "blackpepper"}
ITEM.currentlyStored = "salt"
ITEM.currentVolume = 1

ITEM.allowedActions = {"eat"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
