ITEM.base = "base_thermo_container"
ITEM.name = "Bag of Rice"
ITEM.description = "A one-kilogram bag of dry rice."
ITEM.model = "models/rice/rice.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.1
ITEM.fluidCapacity = 1.2 -- 1 kg rice (weightPerLiter 0.85)
ITEM.canStore = {"Granule", "rice"}
ITEM.currentlyStored = "rice"
ITEM.currentVolume = 1.2

ITEM.allowedActions = {"eat"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
