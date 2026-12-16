-- See libs/sh_item_properties.lua for full field documentation.
ITEM.name = "Thermo Container Base"
ITEM.description = "Container that can hold fluids, gases, granules, or volatile substances."
ITEM.category = "Thermodynamics"
ITEM.width = 1
ITEM.height = 1

--- Helix's default GetDescription runs text through L() → string.format.
--- Freeform copy with a literal "%" (e.g. "0.9% saline") then crashes entity tooltips.
function ITEM:GetDescription()
	local desc = self.description

	if (!isstring(desc) or desc == "") then
		return "ERROR"
	end

	-- Keep lang-key descriptions on the L() path; return freeform text as-is.
	if (desc:match("^[%w_%.%-]+$")) then
		return L(desc)
	end

	return desc
end

ITEM.isThermoContainer = true
ITEM.weight = 0
ITEM.isPressurized = false
ITEM.depressureRate = 0.05
ITEM.maxPressure = 1
ITEM.fluidCapacity = 1
ITEM.canStore = {"Liquid", "Gas", "Granule", "Volatile"}
ITEM.currentlyStored = nil
ITEM.currentVolume = 0

ITEM.allowedActions = nil
ITEM.thermoConsumeRate = nil
ITEM.thermoConsumeRates = nil
ITEM.canThermoConsume = false
ITEM.canPourOut = true
ITEM.thermoDefaultFullOnPrivilegedSpawn = false
ITEM.thermoDefaultFullOnCraft = false

-- combine / Consume / PourOut / GetWeight / PaintOver applied via ix.thermo.ApplyContainerBehavior
