ITEM.name = "Seed Packet"
ITEM.description = "Seeds for planting in a growing zone."
ITEM.model = "models/seed packet/seed packet.mdl"
ITEM.category = "Farming"
ITEM.width = 1
ITEM.height = 1
ITEM.seedCrop = nil
ITEM.stackable = true
ITEM.stacklimit = 20
ITEM.stackconsumedonuse = 1

if ix.itemforge and ix.itemforge.SetupStackBehavior then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end

ITEM.functions.Plant = {
	name = "Plant",
	icon = "icon16/tag_green.png",
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end,
	OnRun = function(item)
		local client = item.player
		local cropId = item.seedCrop

		if not cropId then
			local def = ix.farm.GetCropBySeedItem(item.uniqueID)

			cropId = def and def.id
		end

		if not cropId then
			client:Notify("Unknown seed type.")

			return false
		end

		local tr = client:GetEyeTrace()

		if not tr.Hit then
			client:Notify("Aim at soil inside a growing zone.")

			return false
		end

		local zone, gx, gy = ix.farm.FindZoneAndCell(tr.HitPos)

		if not zone then
			client:Notify("You must plant inside a growing zone.")

			return false
		end

		local ok, err = ix.farm.PlantSeed(zone, gx, gy, cropId)

		if not ok then
			client:Notify(err or "Could not plant.")

			return false
		end

		ix.farm.SyncZone(zone.id)

		local crop = ix.farm.GetCrop(cropId)
		local stackMsg = crop and crop.largePlant and " (large crop)" or ""

		client:Notify("Planted " .. (crop and crop.name or cropId) .. stackMsg .. ".")

		return ix.farm.ConsumeSeedFromItem(item, 1)
	end,
}
