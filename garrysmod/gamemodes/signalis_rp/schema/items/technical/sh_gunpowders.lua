ITEM.name = "Smokeless Powder Bottle"
ITEM.model = Model("models/gunpowder_gewehre.mdl")
ITEM.description = "A sealed propellant bottle sized for smokeless powder granules; holds up to 800 mL."
ITEM.category = "Intermediates and Junk"
ITEM.skin = 0

ITEM.width = 1
ITEM.height = 2
ITEM.weight = 0.05

ITEM.fluidCapacity = 0.8
ITEM.canStore = {"Granule", "Liquid"}
ITEM.currentlyStored = "gunpowder"
ITEM.canPourOut = false
ITEM.canThermoConsume = false
ITEM.allowedActions = nil
ITEM.thermoDefaultFullOnPrivilegedSpawn = true
ITEM.thermoDefaultFullOnCraft = true
ITEM.isThermoContainer = true