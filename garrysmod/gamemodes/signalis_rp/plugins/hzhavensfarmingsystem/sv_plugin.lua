local PLUGIN = PLUGIN

function PLUGIN:PlayerLoadedCharacter(client)
	timer.Simple(1, function()
		if IsValid(client) then
			ix.farm.SyncAllZones(client)
			ix.farm.SyncGmodToolgun(client)
		end
	end)
end

net.Receive(ix.farm.NET.ANALYZE, function(_, client)
	local zoneId = net.ReadString()
	local gx = net.ReadInt(16)
	local gy = net.ReadInt(16)

	ix.farm.AnalyzeSoilCell(client, zoneId, gx, gy)
end)

function ix.farm.AnalyzeSoilCell(client, zoneId, gx, gy)
	if not IsValid(client) then
		return false
	end

	local zone = ix.farm.GetZone(zoneId)

	if not zone then
		client:Notify("Growing zone not found.")

		return false
	end

	local cell = ix.farm.GetCell(zone, gx, gy)

	if not cell then
		client:Notify("No fertility data for this spot.")

		return false
	end

	local detailed = ix.farm.CanReadDetailedSoil(client)
	local msg

	if detailed then
		msg = string.format("N %.0f%% | P %.0f%% | K %.0f%% | Water %.0f%%", cell.n or 0, cell.p or 0, cell.k or 0, cell.water or 0)
	else
		local avg = ((cell.n or 0) + (cell.p or 0) + (cell.k or 0)) / 3

		if avg < 25 then
			msg = "Soil quality: poor. Water: " .. math.Round(cell.water or 0) .. "%"
		elseif avg < 50 then
			msg = "Soil quality: fair. Water: " .. math.Round(cell.water or 0) .. "%"
		else
			msg = "Soil quality: good. Water: " .. math.Round(cell.water or 0) .. "%"
		end
	end

	client:Notify(msg)

	return true
end

function ix.farm.AnalyzeSoilAt(client, worldPos)
	local zone, gx, gy = ix.farm.FindZoneAndCell(worldPos)

	if not zone then
		client:Notify("No growing zone here.")

		return false
	end

	return ix.farm.AnalyzeSoilCell(client, zone.id, gx, gy)
end
