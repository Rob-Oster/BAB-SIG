ix.farm = ix.farm or {}

local function pickWaterContainer(client)
	local choices = ix.farm.CollectWaterContainers(client)

	if #choices == 0 then
		return nil, "You need a container with water."
	end

	return choices[1].id
end

function ix.farm.WaterRegion(client, zone, gx, gy, itemId)
	if not IsValid(client) or not zone or not gx then
		return false, "Invalid watering target."
	end

	local char = client:GetCharacter()
	local inv = char and char:GetInventory()
	itemId = itemId or pickWaterContainer(client)
	local item = itemId and inv and inv:GetItemByID(itemId)

	if not item or not ix.farm.ItemHasWater(item) then
		return false, "You need a container with water."
	end

	local liters = 0.15

	if not ix.farm.ConsumeWaterFromItem(item, liters) then
		return false, "Container is empty."
	end

	local target = ix.config.Get("farmDefaultWaterTarget", 50)
	local ok, avg = ix.farm.DepositWaterRegion(zone, gx, gy, liters, target, false)

	if ok then
		ix.farm.MarkZoneDirty(zone.id)
		ix.farm.SyncDirtyZones(client)
		ix.farm.QueueSave(0.5)
		client:Notify(string.format("Watered region (avg %.0f%%).", avg or 0))

		return true
	end

	client:Notify(string.format("Region already at or above target (%.0f%%).", avg or target))

	return false
end

function ix.farm.HandlePlantInteract(client, action, zoneId, gx, gy, plantId, itemId)
	if not IsValid(client) or not client:GetCharacter() then
		return
	end

	local zone = ix.farm.GetZone(zoneId)

	if not zone then
		client:Notify("Growing zone not found.")

		return
	end

	local plant = plantId and plantId ~= "" and zone.plants and zone.plants[plantId]

	if not plant and gx and gy then
		plant = ix.farm.FindPlantInCell(zone, gx, gy)
	end

	if action == "water" then
		if not gx or not gy then
			client:Notify("No soil region targeted.")

			return
		end

		if #ix.farm.CollectWaterContainers(client) > 1 and not itemId then
			ix.farm.OpenWaterContainerMenu(client, zone.id, gx, gy, plant and plant.id)

			return
		end

		ix.farm.WaterRegion(client, zone, gx, gy, itemId)

		return
	end

	if not plant then
		client:Notify("Plant not found.")

		return
	end

	if action == "harvest" then
		local ok, err = ix.farm.HarvestPlant(client, zone, plant)

		if not ok and err then
			client:Notify(err)
		end

		return
	end

	if action == "remove_rotten" then
		if plant.stage ~= ix.farm.STAGE.ROTTEN then
			client:Notify("That plant is not rotten.")

			return
		end

		ix.farm.RemoveRottenPlant(zone, plant)
		client:Notify("Removed rotten plant.")

		return
	end

	if action == "status" then
		local crop = ix.farm.GetCrop(plant.crop)

		client:Notify((crop and crop.name or "Crop") .. " — " .. ix.farm.StageDisplayName(plant.stage) .. (plant.disease and (" (" .. plant.disease .. ")") or ""))
	end
end

net.Receive(ix.farm.NET.PLANT_INTERACT, function(_, client)
	local action = net.ReadString()
	local zoneId = net.ReadString()
	local gx = net.ReadInt(16)
	local gy = net.ReadInt(16)
	local plantId = net.ReadString()
	local itemId = net.ReadUInt(32)

	if itemId == 0 then
		itemId = nil
	end

	ix.farm.HandlePlantInteract(client, action, zoneId, gx, gy, plantId, itemId)
end)
