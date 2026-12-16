ITEM.base = "base_thermo_container"
ITEM.name = "LSD Reagent Bottle"
ITEM.model = Model("models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl")
ITEM.category = "Chemistry"
ITEM.description = "A dilute lysergic acid diethylamide solution. Handle as a controlled psychoactive."
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.191
ITEM.fluidCapacity = 0.25
ITEM.canStore = {"Liquid", "lsd"}
ITEM.currentlyStored = "lsd"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
