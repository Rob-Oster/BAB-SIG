ITEM.name = "General Fertilizer"
ITEM.description = "Spreads NPK into soil, jumping across up to 10 fertility cells from where you apply it."
ITEM.model = "models/props_junk/garbage_bag001a.mdl"
ITEM.category = "Farming"
ITEM.width = 1
ITEM.height = 2
ITEM.fertN = 8
ITEM.fertP = 8
ITEM.fertK = 8

ITEM.functions.Apply = {
	name = "Apply to Soil",
	icon = "icon16/leaf.png",
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end,
	OnRun = function(item)
		local client = item.player
		local tr = client:GetEyeTrace()

		if not tr.Hit then
			return false
		end

		local zone, gx, gy = ix.farm.FindZoneAndCell(tr.HitPos)

		if not zone then
			client:Notify("Aim at soil inside a growing zone.")

			return false
		end

		ix.farm.ApplyFertilizerJump(zone, gx, gy, item.fertN or 5, item.fertP or 5, item.fertK or 5)
		ix.farm.SyncZone(zone.id)
		ix.farm.QueueSave(1)
		client:Notify("Fertilizer applied.")
		item:Remove(1)

		return false
	end,
}
