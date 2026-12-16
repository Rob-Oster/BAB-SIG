ITEM.base = "base_thermo_container"
ITEM.name = "Acetone Reagent Bottle"
ITEM.model = Model("models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl")
ITEM.skin = 1
ITEM.category = "Chemistry"
ITEM.description = "A common ketone solvent for cleaning and organic work."
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.191
ITEM.fluidCapacity = 0.25
ITEM.canStore = {"Volatile", "acetone"}
ITEM.currentlyStored = "acetone"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
