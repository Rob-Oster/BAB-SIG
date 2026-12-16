ix.farm = ix.farm or {}

local function writeVec3(tab)
	net.WriteFloat(tab[1] or 0)
	net.WriteFloat(tab[2] or 0)
	net.WriteFloat(tab[3] or 0)
end

local function readVec3()
	return {net.ReadFloat(), net.ReadFloat(), net.ReadFloat()}
end

local function writePoly2D(poly)
	poly = poly or {}

	net.WriteUInt(#poly, 16)

	for _, pt in ipairs(poly) do
		net.WriteFloat(pt[1] or 0)
		net.WriteFloat(pt[2] or 0)
	end
end

local function readPoly2D()
	local count = net.ReadUInt(16)
	local poly = {}

	for i = 1, count do
		poly[i] = {net.ReadFloat(), net.ReadFloat()}
	end

	return poly
end

function ix.farm.NetWriteZoneCell(cell, gx, gy)
	net.WriteInt(gx or 0, 16)
	net.WriteInt(gy or 0, 16)
	net.WriteUInt(math.Clamp(math.Round(tonumber(cell.n) or 0), 0, 100), 8)
	net.WriteUInt(math.Clamp(math.Round(tonumber(cell.p) or 0), 0, 100), 8)
	net.WriteUInt(math.Clamp(math.Round(tonumber(cell.k) or 0), 0, 100), 8)
	net.WriteUInt(math.Clamp(math.Round(tonumber(cell.water) or 0), 0, 100), 8)

	if istable(cell.seed) then
		net.WriteBool(true)
		net.WriteFloat(cell.seed[1] or 0)
		net.WriteFloat(cell.seed[2] or 0)
	else
		net.WriteBool(false)
	end

	writePoly2D(cell.poly2d)
	net.WriteFloat(cell.lu or 0)
	net.WriteFloat(cell.lv or 0)
	net.WriteFloat(cell.w or 0)
	net.WriteFloat(cell.h or 0)
end

function ix.farm.NetReadZoneCell()
	local gx = net.ReadInt(16)
	local gy = net.ReadInt(16)
	local cell = {
		gx = gx,
		gy = gy,
		n = net.ReadUInt(8),
		p = net.ReadUInt(8),
		k = net.ReadUInt(8),
		water = net.ReadUInt(8),
	}

	if net.ReadBool() then
		cell.seed = {net.ReadFloat(), net.ReadFloat()}
	end

	cell.poly2d = readPoly2D()
	cell.lu = net.ReadFloat()
	cell.lv = net.ReadFloat()
	cell.w = net.ReadFloat()
	cell.h = net.ReadFloat()

	return cell, gx, gy
end

function ix.farm.NetWriteZoneMeta(zone)
	zone = zone or {}

	writeVec3(zone.origin)
	writeVec3(zone.normal)
	writeVec3(zone.axisU)
	writeVec3(zone.axisV)
	net.WriteUInt(zone.gridW or 0, 16)
	net.WriteUInt(zone.gridH or 0, 16)
	net.WriteBool(zone.softRemoved == true)
	net.WriteUInt(zone._fertilityVersion or 0, 8)
	net.WriteBool(zone._building == true)

	writePoly2D(zone.poly2d)

	local polygon = zone.polygon or {}

	net.WriteUInt(#polygon, 16)

	for _, pt in ipairs(polygon) do
		writeVec3(pt)
	end

	local heightKeys = {}

	for key in pairs(zone.heights or {}) do
		heightKeys[#heightKeys + 1] = key
	end

	table.sort(heightKeys)
	net.WriteUInt(#heightKeys, 16)

	for _, key in ipairs(heightKeys) do
		local gx, gy = ix.farm.ParseCellKey(key)

		net.WriteInt(gx or 0, 16)
		net.WriteInt(gy or 0, 16)
		net.WriteFloat(zone.heights[key] or 0)
	end

	local plantIds = {}

	for plantId in pairs(zone.plants or {}) do
		plantIds[#plantIds + 1] = plantId
	end

	table.sort(plantIds)
	net.WriteUInt(#plantIds, 16)

	for _, plantId in ipairs(plantIds) do
		local plant = zone.plants[plantId]
		local footprint = ix.farm.GetPlantFootprint and ix.farm.GetPlantFootprint(zone, plant) or plant.footprint or {}

		net.WriteString(tostring(plantId))
		net.WriteString(tostring(plant.crop or ""))
		net.WriteString(tostring(plant.stage or ""))
		net.WriteUInt(tonumber(plant.ticks) or 0, 32)
		net.WriteInt(tonumber(plant.gx) or 0, 16)
		net.WriteInt(tonumber(plant.gy) or 0, 16)

		if plant.disease then
			net.WriteBool(true)
			net.WriteString(tostring(plant.disease))
		else
			net.WriteBool(false)
		end

		net.WriteBool(plant.largePlant == true)
		net.WriteUInt(#footprint, 8)

		for _, fc in ipairs(footprint) do
			net.WriteInt(tonumber(fc.gx) or 0, 16)
			net.WriteInt(tonumber(fc.gy) or 0, 16)
		end
	end

	local cellKeys = ix.farm.CollectZoneCellKeys and ix.farm.CollectZoneCellKeys(zone) or {}

	net.WriteUInt(#cellKeys, 16)
end

function ix.farm.NetReadZoneMeta(zoneId)
	local zone = {
		id = zoneId,
		origin = readVec3(),
		normal = readVec3(),
		axisU = readVec3(),
		axisV = readVec3(),
		gridW = net.ReadUInt(16),
		gridH = net.ReadUInt(16),
		softRemoved = net.ReadBool(),
		_fertilityVersion = net.ReadUInt(8),
		_building = net.ReadBool(),
		poly2d = readPoly2D(),
		polygon = {},
		cells = {},
		cellIndex = {},
		heights = {},
		plants = {},
		_cellsBuilt = false,
		_netSyncReady = false,
	}

	local polygonCount = net.ReadUInt(16)

	for i = 1, polygonCount do
		zone.polygon[i] = readVec3()
	end

	local heightCount = net.ReadUInt(16)

	for _ = 1, heightCount do
		local gx = net.ReadInt(16)
		local gy = net.ReadInt(16)

		zone.heights[ix.farm.CellKey(gx, gy)] = net.ReadFloat()
	end

	local plantCount = net.ReadUInt(16)

	for _ = 1, plantCount do
		local plantId = net.ReadString()
		local plant = {
			id = plantId,
			crop = net.ReadString(),
			stage = net.ReadString(),
			ticks = net.ReadUInt(32),
			gx = net.ReadInt(16),
			gy = net.ReadInt(16),
		}

		if net.ReadBool() then
			plant.disease = net.ReadString()
		end

		plant.largePlant = net.ReadBool()

		local footprintCount = net.ReadUInt(8)
		plant.footprint = {}

		for i = 1, footprintCount do
			plant.footprint[i] = {
				gx = net.ReadInt(16),
				gy = net.ReadInt(16),
			}
		end

		zone.plants[plantId] = plant
	end

	zone._netCellTotal = net.ReadUInt(16)

	return zone
end

function ix.farm.NetWriteZone(zone)
	ix.farm.NetWriteZoneMeta(zone)

	local cellKeys = {}

	for key in pairs(zone.cells or {}) do
		cellKeys[#cellKeys + 1] = key
	end

	table.sort(cellKeys)
	net.WriteUInt(#cellKeys, 16)

	for _, key in ipairs(cellKeys) do
		local gx, gy = ix.farm.ParseCellKey(key)

		ix.farm.NetWriteZoneCell(zone.cells[key], gx, gy)
	end
end

function ix.farm.NetReadZone(zoneId)
	local zone = ix.farm.NetReadZoneMeta(zoneId)
	local cellCount = zone._netCellTotal or 0

	for _ = 1, cellCount do
		local cell, gx, gy = ix.farm.NetReadZoneCell()
		local key = ix.farm.CellKey(gx, gy)

		zone.cells[key] = cell
		zone.cellIndex[key] = {gx = gx, gy = gy}
	end

	zone._cellsBuilt = cellCount > 0
	zone._netSyncReady = true
	zone._netCellTotal = nil

	return zone
end

function ix.farm.NetMergeZoneCell(zone, cell, gx, gy)
	local key = ix.farm.CellKey(gx, gy)

	zone.cells[key] = cell
	zone.cellIndex[key] = {gx = gx, gy = gy}
end
