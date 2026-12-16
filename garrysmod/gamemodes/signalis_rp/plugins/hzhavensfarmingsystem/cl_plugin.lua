ix.farm = ix.farm or {}
ix.farm.clientZones = ix.farm.clientZones or {}

local PLUGIN = PLUGIN

local PLUGIN = PLUGIN

net.Receive(ix.farm.NET.SYNC_ZONES, function()
	if net.ReadBool() then
		ix.farm.clientZones = {}
	end
end)

net.Receive(ix.farm.NET.SYNC_ZONE, function()
	local zoneId = net.ReadString()

	ix.farm.clientZones[zoneId] = ix.farm.NetReadZoneMeta(zoneId)
end)

net.Receive(ix.farm.NET.SYNC_ZONE_CELLS, function()
	local zoneId = net.ReadString()
	local zone = ix.farm.clientZones[zoneId]

	if not zone then
		zone = {id = zoneId, cells = {}, cellIndex = {}, heights = {}, plants = {}}
		ix.farm.clientZones[zoneId] = zone
	end

	local count = net.ReadUInt(16)

	for _ = 1, count do
		local cell, gx, gy = ix.farm.NetReadZoneCell()

		ix.farm.NetMergeZoneCell(zone, cell, gx, gy)
	end
end)

net.Receive(ix.farm.NET.SYNC_ZONE_END, function()
	local zoneId = net.ReadString()
	local zone = ix.farm.clientZones[zoneId]

	if zone then
		for _, plant in pairs(zone.plants or {}) do
			if ix.farm.NormalizePlantFootprint then
				ix.farm.NormalizePlantFootprint(zone, plant)
			end
		end

		zone._cellsBuilt = true
		zone._netSyncReady = true
		zone._building = nil
		zone._netCellTotal = nil
	end
end)

net.Receive(ix.farm.NET.REMOVE_ZONE, function()
	local zoneId = net.ReadString()

	ix.farm.clientZones[zoneId] = nil
end)

hook.Add("InitPostEntity", "ixFarmRequestZones", function()
	timer.Simple(2, function()
		-- Zones are pushed on PlayerLoadedCharacter from server.
	end)
end)

function PLUGIN:PopulateItemTooltip(tooltip, item)
	if not item or item.uniqueID ~= "farm_poison_potato" then
		return
	end

	local revealLevel = ix.farm.POISON_POTATO_SKILL_REVEAL or 5
	local skillKey = ix.farm.SKILL_KEY or "plants"
	local char = LocalPlayer():GetCharacter()
	local revealed = char and char.GetSkill and char:GetSkill(skillKey, 0) >= revealLevel
	local nameRow = tooltip:GetRow("name")

	if IsValid(nameRow) then
		nameRow:SetText(revealed and (item.name or "Poison Potato") or "Potato")
		nameRow:SizeToContents()
	end
end
