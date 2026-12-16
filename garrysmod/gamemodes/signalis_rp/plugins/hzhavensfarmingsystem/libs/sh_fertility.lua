ix.farm = ix.farm or {}

function ix.farm.ClampPercent(v)
	return math.Clamp(math.Round(tonumber(v) or 0, 2), 0, 100)
end

function ix.farm.FloodCells(zone, startGx, startGy, maxJumps)
	maxJumps = math.min(ix.farm.FERTILITY_JUMP_MAX, tonumber(maxJumps) or ix.farm.FERTILITY_JUMP_MAX)
	local visited = {}
	local queue = {{gx = startGx, gy = startGy, jumps = 0}}
	local out = {}

	while #queue > 0 do
		local node = table.remove(queue, 1)
		local key = ix.farm.CellKey(node.gx, node.gy)

		if visited[key] then
			continue
		end

		if not ix.farm.HasCell(zone, node.gx, node.gy) then
			continue
		end

		visited[key] = true
		out[#out + 1] = {gx = node.gx, gy = node.gy, key = key, jumps = node.jumps}

		if node.jumps >= maxJumps then
			continue
		end

		for _, neighbor in ipairs(ix.farm.GetAdjacentCells(zone, node.gx, node.gy)) do
			queue[#queue + 1] = {gx = neighbor.gx, gy = neighbor.gy, jumps = node.jumps + 1}
		end
	end

	return out
end

function ix.farm.AverageWaterInRegion(zone, cells)
	if #cells == 0 then
		return 0
	end

	local sum = 0

	for _, entry in ipairs(cells) do
		local cell = ix.farm.GetCell(zone, entry.gx, entry.gy)

		if cell then
			sum = sum + (tonumber(cell.water) or 0)
		end
	end

	return sum / #cells
end

function ix.farm.ApplyFertilizerJump(zone, startGx, startGy, nAdd, pAdd, kAdd)
	local touched = ix.farm.FloodCells(zone, startGx, startGy, ix.farm.FERTILITY_JUMP_MAX)

	for _, entry in ipairs(touched) do
		local cell = ix.farm.GetCell(zone, entry.gx, entry.gy)

		if cell then
			cell.n = ix.farm.ClampPercent((cell.n or 0) + (nAdd or 0))
			cell.p = ix.farm.ClampPercent((cell.p or 0) + (pAdd or 0))
			cell.k = ix.farm.ClampPercent((cell.k or 0) + (kAdd or 0))
		end
	end

	return touched
end

function ix.farm.DepositWaterRegion(zone, startGx, startGy, liters, targetPercent, respectTarget)
	local region = ix.farm.FloodCells(zone, startGx, startGy, ix.farm.FERTILITY_JUMP_MAX)
	local avg = ix.farm.AverageWaterInRegion(zone, region)
	targetPercent = ix.farm.ClampPercent(targetPercent)

	if respectTarget and avg >= targetPercent then
		return false, avg, region
	end

	local perCell = liters / math.max(1, #region)
	local waterPerLiter = 4

	for _, entry in ipairs(region) do
		local cell = ix.farm.GetCell(zone, entry.gx, entry.gy)

		if cell then
			local add = perCell * waterPerLiter
			local nextWater = (cell.water or 0) + add

			if respectTarget then
				nextWater = math.min(nextWater, targetPercent)
			end

			cell.water = ix.farm.ClampPercent(nextWater)
		end
	end

	return true, ix.farm.AverageWaterInRegion(zone, region), region
end

function ix.farm.RegenerateFertilityCell(cell)
	if not cell then
		return
	end

	cell.n = ix.farm.ClampPercent((cell.n or 0) + 1)
	cell.p = ix.farm.ClampPercent((cell.p or 0) + 1)
	cell.k = ix.farm.ClampPercent((cell.k or 0) + 1)
end

function ix.farm.WaterColor(percent)
	percent = ix.farm.ClampPercent(percent)

	if percent < 20 then
		return Color(180, 90, 40)
	elseif percent < 45 then
		return Color(200, 160, 50)
	elseif percent < 70 then
		return Color(80, 160, 220)
	end

	return Color(40, 110, 200)
end
