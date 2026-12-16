ITEM.base = "base_thermo_container"
ITEM.name = "Cider Bottle"
ITEM.description = "A glass bottle meant for cider. Often cheap and mass produced, but tasty."
ITEM.model = "models/food/cider_glass.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.35
ITEM.fluidCapacity = 0.75
ITEM.canStore = {"Liquid", "cider"}
ITEM.currentlyStored = "cider"
ITEM.currentVolume = 0.75

ITEM.allowedActions = {"drink"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
