ITEM.name = "Fungicide"
ITEM.description = "Treats blight and mildew on crops."
ITEM.model = "models/props_lab/jar01b.mdl"
ITEM.category = "Farming"
ITEM.width = 1
ITEM.height = 1

ITEM.functions.Treat = {
	name = "Treat Plant",
	icon = "icon16/pill.png",
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end,
	OnRun = function(item)
		local client = item.player
		local ent = client:GetEyeTrace().Entity

		if not IsValid(ent) or ent:GetClass() ~= ix.farm.PLANT_CLASS then
			client:Notify("Aim at a crop.")

			return false
		end

		local zone = ix.farm.GetZone(ent.ixFarmZoneId)
		local plant = zone and zone.plants and zone.plants[ent.ixFarmPlantId]

		if not plant then
			return false
		end

		local ok, msg = ix.farm.CurePlant(plant, item.uniqueID)

		if not ok then
			client:Notify(msg or "Treatment failed.")

			return false
		end

		client:Notify("Plant treated.")
		item:Remove(1)

		return false
	end,
}
