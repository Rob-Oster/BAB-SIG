ITEM.base = "base_thermo_container"
ITEM.name = "Admin Fluid Container"
ITEM.description = "Not supposed to be seen by players. Do not use in-character or risk a ban."
ITEM.model = "models/props_lab/jar01a.mdl"
ITEM.category = "Thermodynamics"
ITEM.width = 1
ITEM.height = 1

ITEM.weight = -5000
ITEM.fluidCapacity = 99999
ITEM.canStore = {"Liquid", "Gas", "Granule", "Volatile"}
ITEM.currentlyStored = nil
ITEM.currentVolume = 0

ITEM.allowedActions = nil
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = false

function ITEM:GetWeight()
	return -5000 + (ix.thermo.GetFluidMassKg and ix.thermo.GetFluidMassKg(self) or 0)
end
