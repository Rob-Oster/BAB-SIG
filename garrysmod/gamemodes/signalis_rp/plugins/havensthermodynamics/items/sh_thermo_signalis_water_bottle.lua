ITEM.base = "base_thermo_container"
ITEM.name = "Water Bottle"
ITEM.description = "A plastic water bottle."
ITEM.model = "models/misc/signalis_misc_waterbottle/signalis_misc_waterbottle.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 2

ITEM.weight = 0.12
ITEM.fluidCapacity = 0.5
ITEM.canStore = {"Liquid", "water", "beer"}
ITEM.currentlyStored = "water"
ITEM.currentVolume = 0

ITEM.allowedActions = {"drink"}
ITEM.canThermoConsume = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
