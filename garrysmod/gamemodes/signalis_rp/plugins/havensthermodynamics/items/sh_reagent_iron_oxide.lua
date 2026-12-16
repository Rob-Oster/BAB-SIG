ITEM.base = "base_thermo_container"
ITEM.name = "Iron Oxide Reagent Bottle"
ITEM.model = Model("models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl")
ITEM.category = "Chemistry"
ITEM.description = "Red iron oxide powder used as a pigment and oxidizer component."
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.191
ITEM.fluidCapacity = 0.25
ITEM.canStore = {"Granule", "iron_oxide"}
ITEM.currentlyStored = "iron_oxide"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
