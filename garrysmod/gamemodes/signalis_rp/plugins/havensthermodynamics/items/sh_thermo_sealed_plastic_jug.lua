ITEM.base = "base_thermo_container"
ITEM.name = "Sealed Plastic Jug"
ITEM.description = "Standard polymer jug. 4L capacity; normally used to store purified drinking water."
ITEM.model = "models/illusion/eftcontainers/purewater.mdl"
ITEM.category = "Technical"
ITEM.width = 2
ITEM.height = 2

ITEM.weight = 0.1
ITEM.fluidCapacity = 4
ITEM.canStore = {"Liquid", "Granule", "purified_water", "water"}
ITEM.currentlyStored = "purified_water"
ITEM.currentVolume = 0

ITEM.allowedActions = {"drink"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
