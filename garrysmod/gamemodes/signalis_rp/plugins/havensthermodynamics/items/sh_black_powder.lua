ITEM.name = "Black Powder Bottle"
ITEM.model = Model("models/gunpowder_gewehre.mdl")
ITEM.description = "A propellant jar of traditional black powder: charcoal, sulfur, and saltpeter."
ITEM.category = "Intermediates and Junk"
ITEM.skin = 0

ITEM.width = 1
ITEM.height = 2
ITEM.weight = 0.191

ITEM.isThermoContainer = true
ITEM.fluidCapacity = 0.8
ITEM.canStore = {"Granule", "black_powder"}
ITEM.currentlyStored = "black_powder"
ITEM.currentVolume = 0
ITEM.canPourOut = true
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
