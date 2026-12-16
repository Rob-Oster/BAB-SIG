ix.farm = ix.farm or {}

function ix.farm.OpenWaterContainerMenu(client, zoneId, gx, gy, plantId)
	local choices = ix.farm.CollectWaterContainers(client)

	if gx and gy then
		net.Start(ix.farm.NET.OPEN_WATER_PICK)
			net.WriteString(zoneId or "")
			net.WriteInt(gx, 16)
			net.WriteInt(gy, 16)
			net.WriteString(plantId or "")
			net.WriteUInt(#choices, 16)

			for _, row in ipairs(choices) do
				net.WriteUInt(row.id, 32)
				net.WriteString(row.label)
				net.WriteBool(row.isWateringCan == true)
			end
		net.Send(client)

		return
	end

	net.Start(ix.farm.NET.OPEN_WATER)
		net.WriteString(zoneId or "")
		net.WriteUInt(#choices, 16)

		for _, row in ipairs(choices) do
			net.WriteUInt(row.id, 32)
			net.WriteString(row.label)
			net.WriteBool(row.isWateringCan == true)
		end
	net.Send(client)
end

function ix.farm.SetClientWaterMode(client, active, zoneId, target)
	client.ixFarmWaterMode = active == true
	client.ixFarmWaterZone = active and zoneId or nil
	client.ixFarmWaterTarget = ix.farm.ClampPercent(target or ix.config.Get("farmDefaultWaterTarget", 50))

	net.Start(ix.farm.NET.WATER_MODE)
		net.WriteBool(active == true)
		net.WriteString(zoneId or "")
		net.WriteUInt(client.ixFarmWaterTarget, 8)
	net.Send(client)
end

net.Receive(ix.farm.NET.WATER_CONFIRM, function(_, client)
	local zoneId = net.ReadString()
	local itemId = net.ReadUInt(32)
	local zone = ix.farm.GetZone(zoneId)

	if not zone then
		return
	end

	local char = client:GetCharacter()
	local item = char and char:GetInventory() and char:GetInventory():GetItemByID(itemId)

	if not item or not ix.farm.ItemHasWater(item) then
		client:Notify("Invalid container.")

		return
	end

	ix.farm.SetClientWaterMode(client, true, zoneId, ix.config.Get("farmDefaultWaterTarget", 50))
	client.ixFarmWaterItemId = itemId
	client:Notify("Watering mode active. Aim at soil and left-click to water. Mouse wheel adjusts target %.")
end)

net.Receive(ix.farm.NET.WATER_DEPOSIT, function(_, client)
	if not client.ixFarmWaterMode then
		return
	end

	local zone = ix.farm.GetZone(client.ixFarmWaterZone)

	if not zone then
		ix.farm.SetClientWaterMode(client, false)

		return
	end

	local gx = net.ReadInt(16)
	local gy = net.ReadInt(16)
	local target = net.ReadUInt(8)
	local char = client:GetCharacter()
	local item = char and char:GetInventory() and char:GetInventory():GetItemByID(client.ixFarmWaterItemId)

	if not item or not ix.farm.ItemHasWater(item) then
		client:Notify("You need a water container.")

		return
	end

	if ix.farm.SkillEnabled() and not ix.farm.CanSetWaterTarget(client) then
		target = ix.config.Get("farmDefaultWaterTarget", 50)
	end

	local liters = 0.15

	if not ix.farm.ConsumeWaterFromItem(item, liters) then
		client:Notify("Container is empty.")

		return
	end

	local respect = ix.farm.SkillEnabled() and ix.farm.CanSetWaterTarget(client)
	local ok, avg = ix.farm.DepositWaterRegion(zone, gx, gy, liters, target, respect)

	if ok then
		client:Notify(string.format("Watered region (avg %.0f%%).", avg or 0))
		ix.farm.SyncZone(zone.id)
		ix.farm.QueueSave(1)
	else
		client:Notify(string.format("Region already at or above target (%.0f%%).", avg or target))
	end
end)
