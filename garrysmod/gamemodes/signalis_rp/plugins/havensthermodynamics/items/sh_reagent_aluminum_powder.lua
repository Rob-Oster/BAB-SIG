ITEM.base = "base_thermo_container"
ITEM.name = "Aluminum Powder Reagent Bottle"
ITEM.model = Model("models/medical/signalis_med_sqbottle/signalis_med_sqbottle.mdl")
ITEM.category = "Chemistry"
ITEM.description = "Fine aluminum powder for pyrotechnic and metallurgical mixes."
ITEM.width = 1
ITEM.height = 1

ITEM.weight = 0.191
ITEM.fluidCapacity = 0.25
ITEM.canStore = {"Granule", "aluminum_powder"}
ITEM.currentlyStored = "aluminum_powder"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
