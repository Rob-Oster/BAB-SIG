ITEM.base = "base_thermo_container"
ITEM.name = "Phenol Reagent Bottle"
ITEM.model = Model("models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl")
ITEM.skin = 1
ITEM.category = "Chemistry"
ITEM.description = "Carbolic acid. Corrosive and toxic by contact or inhalation."
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.191
ITEM.fluidCapacity = 0.25
ITEM.canStore = {"Volatile", "phenol"}
ITEM.currentlyStored = "phenol"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
