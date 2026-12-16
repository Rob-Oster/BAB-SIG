ITEM.base = "base_thermo_container"
ITEM.name = "Cooking Oil Bottle"
ITEM.description = "A bottle for storing cooking oil."
ITEM.model = "models/misc/signalis_misc_cookingoil/signalis_misc_cookingoil.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.35
ITEM.fluidCapacity = 0.5
ITEM.canStore = {"Liquid", "oliveoil", "canolaoil", "cookingoil"}
ITEM.currentlyStored = "canolaoil"
ITEM.currentVolume = 0

ITEM.allowedActions = {"drink"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
