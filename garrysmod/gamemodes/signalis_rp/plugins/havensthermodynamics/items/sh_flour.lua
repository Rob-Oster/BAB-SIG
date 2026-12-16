ITEM.base = "base_thermo_container"
ITEM.name = "Bag of Flour"
ITEM.description = "A one-kilogram bag of flour."
ITEM.model = "models/flour/flour.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.1
ITEM.fluidCapacity = 2 -- 1 kg flour (weightPerLiter 0.53)
ITEM.canStore = {"Granule", "flour"}
ITEM.currentlyStored = "flour"
ITEM.currentVolume = 2

ITEM.allowedActions = {"eat"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
