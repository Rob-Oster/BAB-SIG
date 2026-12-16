ITEM.base = "base_thermo_container"
ITEM.name = "Vodka Bottle"
ITEM.description = "A liter bottle for vodka."
ITEM.model = "models/alc/vodka.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.45
ITEM.fluidCapacity = 1
ITEM.canStore = {"Liquid", "vodka"}
ITEM.currentlyStored = "vodka"
ITEM.currentVolume = 0

ITEM.bodygroup = {[1] = 1, [2] = 1}

ITEM.allowedActions = {"drink"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
