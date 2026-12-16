ITEM.name = "Watering Can"
ITEM.description = "Default container for crop watering. Fill with water from any source."
ITEM.model = "models/props_interiors/pot02a.mdl"
ITEM.category = "Farming"
ITEM.width = 2
ITEM.height = 2

if ix.thermo then
	ITEM.base = "base_thermo_container"
	ITEM.fluidCapacity = 2
	ITEM.canStore = {"Liquid", "purified_water", "dirty_water", "water"}
	ITEM.currentlyStored = "purified_water"
	ITEM.currentVolume = 0
else
	ITEM.functions.Fill = {
		name = "Fill (placeholder)",
		OnRun = function(item)
			item.player:Notify("Thermodynamics plugin required for fluid containers.")

			return false
		end,
	}
end
