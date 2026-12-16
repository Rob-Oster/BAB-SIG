ITEM.base = "base_thermo_container"
ITEM.name = "Bag of Water"
ITEM.description = "A flexible pouch of drinking water."
ITEM.model = "models/water_bag/water_bag.mdl"
ITEM.category = "Food and Drink"
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.05
ITEM.fluidCapacity = 0.4
ITEM.canStore = {"Liquid", "purified_water", "dirty_water", "water"}
ITEM.currentlyStored = "purified_water"
ITEM.currentVolume = 0.4

ITEM.allowedActions = {"drink"}
ITEM.canThermoConsume = true
ITEM.thermoConsumeRates = {
    purified_water = 0.2,
    dirty_water = 0.2,
    water = 0.2,
}
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = false
