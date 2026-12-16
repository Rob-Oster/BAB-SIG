ITEM.base = "base_thermo_container"
ITEM.name = "Epinephrine Reagent Bottle"
ITEM.model = Model("models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl")
ITEM.category = "Chemistry"
ITEM.description = "A sealed bottle of epinephrine solution for emergency cardiovascular use."
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.191
ITEM.fluidCapacity = 0.25
ITEM.canStore = {"Liquid", "epinephrine"}
ITEM.currentlyStored = "epinephrine"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
