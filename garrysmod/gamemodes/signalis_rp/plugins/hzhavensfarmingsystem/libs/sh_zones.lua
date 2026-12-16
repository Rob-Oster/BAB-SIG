ix.farm = ix.farm or {}
ix.farm.zones = ix.farm.zones or {}

function ix.farm.GetZones()
	return ix.farm.zones
end

function ix.farm.GetZone(zoneId)
	return ix.farm.zones[tostring(zoneId or "")]
end

function ix.farm.NewZoneId()
	local data = ix.farm._saveMeta or {}
	local nextId = tonumber(data.nextZoneId) or 1
	local id = "gz_" .. nextId

	data.nextZoneId = nextId + 1
	ix.farm._saveMeta = data

	return id
end

function ix.farm.VecToTable(vec)
	return {vec.x, vec.y, vec.z}
end

function ix.farm.VecFromTable(tab)
	if not istable(tab) then
		return vector_origin
	end

	return Vector(tab[1] or 0, tab[2] or 0, tab[3] or 0)
end

function ix.farm.BasisFromNormal(normal)
	normal = normal:GetNormalized()
	local ref = math.abs(normal.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0)
	local tangent = normal:Cross(ref):GetNormalized()
	local bitangent = normal:Cross(tangent):GetNormalized()

	return normal, tangent, bitangent
end

function ix.farm.ComputePolygonBasis(points)
	local count = #points

	if count < 3 then
		return nil
	end

	local centroid = Vector(0, 0, 0)
	local normal = Vector(0, 0, 0)

	for i = 1, count do
		centroid = centroid + points[i]
	end

	centroid = centroid / count

	for i = 1, count do
		local a = points[i]
		local b = points[(i % count) + 1]
		normal.x = normal.x + (a.y - b.y) * (a.z + b.z)
		normal.y = normal.y + (a.z - b.z) * (a.x + b.x)
		normal.z = normal.z + (a.x - b.x) * (a.y + b.y)
	end

	if normal:LengthSqr() < 0.001 then
		normal = Vector(0, 0, 1)
	else
		normal:Normalize()
	end

	local _, u, v = ix.farm.BasisFromNormal(normal)

	return centroid, normal, u, v
end

function ix.farm.ProjectToLocal(origin, u, v, point)
	local rel = point - origin

	return rel:Dot(u), rel:Dot(v)
end

function ix.farm.PointInPolygon2D(x, y, polygon)
	local inside = false
	local j = #polygon

	for i = 1, #polygon do
		local xi, yi = polygon[i][1], polygon[i][2]
		local xj, yj = polygon[j][1], polygon[j][2]

		if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / ((yj - yi) + 1e-8) + xi) then
			inside = not inside
		end

		j = i
	end

	return inside
end

function ix.farm.WorldToLocal(zone, worldPos)
	local origin = ix.farm.VecFromTable(zone.origin)
	local u = ix.farm.VecFromTable(zone.axisU)
	local rel = worldPos - origin

	return rel:Dot(u), rel:Dot(ix.farm.VecFromTable(zone.axisV))
end

function ix.farm.LocalToWorldFlat(zone, lx, ly)
	local origin = ix.farm.VecFromTable(zone.origin)
	local u = ix.farm.VecFromTable(zone.axisU)
	local v = ix.farm.VecFromTable(zone.axisV)

	return origin + u * lx + v * ly
end

function ix.farm.LocalToWorld(zone, lx, ly, gx, gy)
	local flat = ix.farm.LocalToWorldFlat(zone, lx, ly)
	local key = (gx ~= nil and gy ~= nil) and ix.farm.CellKey(gx, gy) or nil
	local heights = zone.heights or {}
	local lift = key and heights[key] or 0
	local n = ix.farm.VecFromTable(zone.normal)

	return flat + n * lift
end

function ix.farm.LocalToWorldForCell(zone, gx, gy)
	local cx, cy = ix.farm.GetCellCenterLocal(zone, gx, gy)

	if not cx then
		return nil
	end

	return ix.farm.LocalToWorld(zone, cx, cy, gx, gy)
end

function ix.farm.CellKey(gx, gy)
	return gx .. ":" .. gy
end

function ix.farm.PolygonBounds(poly2d)
	local minU, minV = math.huge, math.huge
	local maxU, maxV = -math.huge, -math.huge

	for _, pt in ipairs(poly2d) do
		minU = math.min(minU, pt[1])
		minV = math.min(minV, pt[2])
		maxU = math.max(maxU, pt[1])
		maxV = math.max(maxV, pt[2])
	end

	return minU, minV, maxU, maxV
end

function ix.farm.PolygonArea(poly2d)
	local area = 0
	local j = #poly2d

	for i = 1, #poly2d do
		local xi, yi = poly2d[i][1], poly2d[i][2]
		local xj, yj = poly2d[j][1], poly2d[j][2]

		area = area + (xj + xi) * (yj - yi)
		j = i
	end

	return math.abs(area) * 0.5
end

function ix.farm.PolygonHorizontalScan(poly2d, v)
	local intersections = {}
	local count = #poly2d

	for i = 1, count do
		local p1 = poly2d[i]
		local p2 = poly2d[(i % count) + 1]
		local v1, v2 = p1[2], p2[2]

		if (v1 <= v and v2 > v) or (v2 <= v and v1 > v) then
			local t = (v - v1) / ((v2 - v1) + 1e-8)

			intersections[#intersections + 1] = p1[1] + t * (p2[1] - p1[1])
		end
	end

	table.sort(intersections)

	local intervals = {}

	for i = 1, #intersections - 1, 2 do
		local u0, u1 = intersections[i], intersections[i + 1]

		if u1 - u0 > 0.01 then
			intervals[#intervals + 1] = {u0, u1}
		end
	end

	return intervals
end

function ix.farm.RectInsidePolygon(lu, lv, w, h, poly2d)
	if w <= 0 or h <= 0 then
		return false
	end

	if not ix.farm.PointInPolygon2D(lu + w * 0.5, lv + h * 0.5, poly2d) then
		return false
	end

	local insideCorners = 0
	local corners = {
		{lu, lv},
		{lu + w, lv},
		{lu + w, lv + h},
		{lu, lv + h},
	}

	for _, corner in ipairs(corners) do
		if ix.farm.PointInPolygon2D(corner[1], corner[2], poly2d) then
			insideCorners = insideCorners + 1
		end
	end

	return insideCorners >= 2
end

local VORONOI_EPS = 0.01
local BOUNDARY_EPS = 0.75

local function distToSegmentSq(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local lenSq = dx * dx + dy * dy

	if lenSq < VORONOI_EPS then
		local ex, ey = px - ax, py - ay

		return ex * ex + ey * ey
	end

	local t = math.Clamp(((px - ax) * dx + (py - ay) * dy) / lenSq, 0, 1)
	local cx, cy = ax + t * dx, ay + t * dy
	local ex, ey = px - cx, py - cy

	return ex * ex + ey * ey
end

function ix.farm.PointOnPolygonBoundary(x, y, polygon, epsilon)
	epsilon = epsilon or BOUNDARY_EPS
	local count = #polygon

	for i = 1, count do
		local a = polygon[i]
		local b = polygon[(i % count) + 1]

		if distToSegmentSq(x, y, a[1], a[2], b[1], b[2]) <= epsilon * epsilon then
			return true
		end
	end

	return false
end

function ix.farm.PointInOrOnPolygon2D(x, y, polygon)
	return ix.farm.PointInPolygon2D(x, y, polygon)
		or ix.farm.PointOnPolygonBoundary(x, y, polygon)
end

local function copyPoly(poly)
	local out = {}

	for i, pt in ipairs(poly) do
		out[i] = {pt[1], pt[2]}
	end

	return out
end

local function distSq(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by

	return dx * dx + dy * dy
end

local function localPolyArea(poly)
	local area = 0
	local j = #poly

	for i = 1, #poly do
		local xi, yi = poly[i][1], poly[i][2]
		local xj, yj = poly[j][1], poly[j][2]

		area = area + (xj + xi) * (yj - yi)
		j = i
	end

	return math.abs(area) * 0.5
end

local function polyCentroid(poly)
	local cx, cy, signedArea = 0, 0, 0
	local j = #poly

	for i = 1, #poly do
		local x1, y1 = poly[i][1], poly[i][2]
		local x2, y2 = poly[j][1], poly[j][2]
		local cross = x1 * y2 - x2 * y1

		signedArea = signedArea + cross
		cx = cx + (x1 + x2) * cross
		cy = cy + (y1 + y2) * cross
		j = i
	end

	signedArea = signedArea * 0.5

	if math.abs(signedArea) < VORONOI_EPS then
		local sx, sy = 0, 0

		for _, pt in ipairs(poly) do
			sx = sx + pt[1]
			sy = sy + pt[2]
		end

		return sx / #poly, sy / #poly, 0
	end

	return cx / (6 * signedArea), cy / (6 * signedArea), math.abs(signedArea)
end

local function simplifyPoly(poly)
	if #poly < 3 then
		return poly
	end

	local out = {}

	for _, pt in ipairs(poly) do
		local prev = out[#out]

		if not prev or math.abs(pt[1] - prev[1]) > VORONOI_EPS or math.abs(pt[2] - prev[2]) > VORONOI_EPS then
			out[#out + 1] = {pt[1], pt[2]}
		end
	end

	if #out >= 2 then
		local first, last = out[1], out[#out]

		if math.abs(first[1] - last[1]) < VORONOI_EPS and math.abs(first[2] - last[2]) < VORONOI_EPS then
			table.remove(out)
		end
	end

	if #out >= 3 and localPolyArea(out) > VORONOI_EPS then
		return out
	end
end

local function halfPlaneInside(x, y, ax, ay, c)
	return ax * x + ay * y + c <= VORONOI_EPS
end

local function clipPolygonHalfPlane(poly, ax, ay, c, insideTest)
	insideTest = insideTest or halfPlaneInside
	local input = copyPoly(poly)
	local output = {}

	for i = 1, #input do
		local curr = input[i]
		local prev = input[(i - 2) % #input + 1]
		local insideCurr = insideTest(curr[1], curr[2], ax, ay, c)
		local insidePrev = insideTest(prev[1], prev[2], ax, ay, c)

		if insideCurr then
			if not insidePrev then
				local d1 = ax * prev[1] + ay * prev[2] + c
				local d2 = ax * curr[1] + ay * curr[2] + c
				local t = d1 / (d1 - d2 + 1e-8)

				output[#output + 1] = {
					prev[1] + (curr[1] - prev[1]) * t,
					prev[2] + (curr[2] - prev[2]) * t,
				}
			end

			output[#output + 1] = {curr[1], curr[2]}
		elseif insidePrev then
			local d1 = ax * prev[1] + ay * prev[2] + c
			local d2 = ax * curr[1] + ay * curr[2] + c
			local t = d1 / (d1 - d2 + 1e-8)

			output[#output + 1] = {
				prev[1] + (curr[1] - prev[1]) * t,
				prev[2] + (curr[2] - prev[2]) * t,
			}
		end
	end

	return simplifyPoly(output)
end

local function voronoiBisectorCoeffs(seedI, seedJ)
	local xi, yi = seedI[1], seedI[2]
	local xj, yj = seedJ[1], seedJ[2]

	return 2 * (xj - xi), 2 * (yj - yi), (xi * xi + yi * yi) - (xj * xj + yj * yj)
end

local function clipVoronoiCell(seed, seeds, seedIndex, zonePoly)
	local cell = copyPoly(zonePoly)

	if not cell or #cell < 3 then
		return nil
	end

	for j, other in ipairs(seeds) do
		if j ~= seedIndex then
			local ax, ay, c = voronoiBisectorCoeffs(seed, other)

			cell = clipPolygonHalfPlane(cell, ax, ay, c)

			if not cell or #cell < 3 then
				return nil
			end
		end
	end

	return cell
end

local function makeZoneEdgeInsideTest(a, b, zonePoly)
	local clipAx = -(b[2] - a[2])
	local clipAy = (b[1] - a[1])
	local clipC = (b[2] - a[2]) * a[1] - (b[1] - a[1]) * a[2]
	local len = math.sqrt(clipAx * clipAx + clipAy * clipAy)

	if len < VORONOI_EPS then
		return function(x, y, ax, ay, c)
			return true
		end
	end

	local nx, ny = clipAx / len, clipAy / len
	local mx, my = (a[1] + b[1]) * 0.5, (a[2] + b[2]) * 0.5

	if ix.farm.PointInPolygon2D(mx + nx * 0.25, my + ny * 0.25, zonePoly) then
		return function(x, y, ax, ay, c)
			return ax * x + ay * y + c >= -VORONOI_EPS
		end
	end

	return function(x, y, ax, ay, c)
		return ax * x + ay * y + c <= VORONOI_EPS
	end
end

local function clipPolyToZonePoly(cellPoly, zonePoly)
	local poly = copyPoly(cellPoly)
	local count = #zonePoly

	for i = 1, count do
		local a = zonePoly[i]
		local b = zonePoly[(i % count) + 1]
		local clipAx = -(b[2] - a[2])
		local clipAy = (b[1] - a[1])
		local clipC = (b[2] - a[2]) * a[1] - (b[1] - a[1]) * a[2]
		local insideTest = makeZoneEdgeInsideTest(a, b, zonePoly)

		poly = clipPolygonHalfPlane(poly, clipAx, clipAy, clipC, insideTest)

		if not poly or #poly < 3 then
			return nil
		end
	end

	return poly
end

function ix.farm.ClipPoly2DToZone(cellPoly, zonePoly)
	if not cellPoly or not zonePoly then
		return
	end

	return clipPolyToZonePoly(cellPoly, zonePoly)
end

function ix.farm.CellPolyOutsideZone(cellPoly, zonePoly)
	if not cellPoly or not zonePoly then
		return false
	end

	for _, pt in ipairs(cellPoly) do
		if not ix.farm.PointInOrOnPolygon2D(pt[1], pt[2], zonePoly) then
			return true
		end
	end

	return false
end

function ix.farm.ZoneHasCellsOutsideBoundary(zone)
	if not zone or not zone.poly2d then
		return false
	end

	for _, cell in pairs(zone.cells or {}) do
		local poly = ix.farm.GetCellPoly2D(cell)

		if poly and ix.farm.CellPolyOutsideZone(poly, zone.poly2d) then
			return true
		end
	end

	return false
end

local function sanitizeCellPoly(cellPoly, zonePoly)
	if not cellPoly or #cellPoly < 3 then
		return nil
	end

	if localPolyArea(cellPoly) <= VORONOI_EPS then
		return nil
	end

	-- Voronoi cells are already clipped to the zone; only trim numeric overflow.
	if ix.farm.CellPolyOutsideZone(cellPoly, zonePoly) then
		cellPoly = clipPolyToZonePoly(cellPoly, zonePoly)

		if not cellPoly or #cellPoly < 3 or localPolyArea(cellPoly) <= VORONOI_EPS then
			return nil
		end
	end

	for _, pt in ipairs(cellPoly) do
		if not ix.farm.PointInOrOnPolygon2D(pt[1], pt[2], zonePoly) then
			return nil
		end
	end

	local cx, cy = polyCentroid(cellPoly)

	if not ix.farm.PointInOrOnPolygon2D(cx, cy, zonePoly) then
		return nil
	end

	return simplifyPoly(cellPoly)
end

local function pointOnSegment(px, py, ax, ay, bx, by, epsilon)
	epsilon = epsilon or 0.75
	local dx, dy = bx - ax, by - ay
	local lenSq = dx * dx + dy * dy

	if lenSq < VORONOI_EPS then
		return distSq(px, py, ax, ay) <= epsilon * epsilon
	end

	local t = ((px - ax) * dx + (py - ay) * dy) / lenSq

	if t < -0.01 or t > 1.01 then
		return false
	end

	return distSq(px, py, ax + t * dx, ay + t * dy) <= epsilon * epsilon
end

local function segmentsShareLength(ax, ay, bx, by, cx, cy, dx, dy, epsilon)
	epsilon = epsilon or 0.75
	local v1x, v1y = bx - ax, by - ay
	local v2x, v2y = dx - cx, dy - cy

	if math.abs(v1x * v2y - v1y * v2x) > 2 then
		return false
	end

	if not pointOnSegment(ax, ay, cx, cy, dx, dy, epsilon)
		and not pointOnSegment(bx, by, cx, cy, dx, dy, epsilon)
		and not pointOnSegment(cx, cy, ax, ay, bx, by, epsilon)
		and not pointOnSegment(dx, dy, ax, ay, bx, by, epsilon) then
		return false
	end

	local overlap = 0

	if pointOnSegment(ax, ay, cx, cy, dx, dy, epsilon) then
		overlap = overlap + 1
	end

	if pointOnSegment(bx, by, cx, cy, dx, dy, epsilon) then
		overlap = overlap + 1
	end

	if pointOnSegment(cx, cy, ax, ay, bx, by, epsilon) then
		overlap = overlap + 1
	end

	if pointOnSegment(dx, dy, ax, ay, bx, by, epsilon) then
		overlap = overlap + 1
	end

	return overlap >= 2
end

local function polygonsShareEdge(polyA, polyB, epsilon)
	for i = 1, #polyA do
		local a1 = polyA[i]
		local a2 = polyA[(i % #polyA) + 1]

		for j = 1, #polyB do
			local b1 = polyB[j]
			local b2 = polyB[(j % #polyB) + 1]

			if segmentsShareLength(a1[1], a1[2], a2[1], a2[2], b1[1], b1[2], b2[1], b2[2], epsilon) then
				return true
			end
		end
	end

	return false
end

local function polyStableFingerprint(poly2d)
	local parts = {}

	for i, pt in ipairs(poly2d or {}) do
		parts[i] = string.format("%.3f,%.3f", pt[1] or 0, pt[2] or 0)
	end

	return util.CRC(table.concat(parts, ";"))
end

local function createStableRng(stableSeed, poly2d)
	local state = util.CRC(tostring(stableSeed or "farm") .. ":" .. tostring(polyStableFingerprint(poly2d)))

	if state == 0 then
		state = 1
	end

	return function(min, max)
		min = min or 0
		max = max or 1
		state = (1103515245 * state + 12345) % 2147483647

		return min + (state / 2147483647) * (max - min)
	end
end

local function randomPointInPolygon(poly2d, minU, minV, maxU, maxV, attempts, rng)
	attempts = attempts or 64
	rng = rng or math.Rand

	for _ = 1, attempts do
		local u = minU + rng(0, 1) * (maxU - minU)
		local v = minV + rng(0, 1) * (maxV - minV)

		if ix.farm.PointInPolygon2D(u, v, poly2d) then
			return u, v
		end
	end
end

local function dedupeSeeds(seeds, minDistSq)
	local out = {}

	for _, seed in ipairs(seeds) do
		local keep = true

		for _, other in ipairs(out) do
			if distSq(seed[1], seed[2], other[1], other[2]) < minDistSq then
				keep = false

				break
			end
		end

		if keep then
			out[#out + 1] = {seed[1], seed[2]}
		end
	end

	return out
end

local function scatterSeedsScanline(poly2d, seedCount, targetArea, stableSeed)
	local rng = createStableRng(stableSeed, poly2d)
	local minU, minV, maxU, maxV = ix.farm.PolygonBounds(poly2d)
	local seeds = {}
	local spacing = math.sqrt(targetArea) * 0.9
	local height = maxV - minV
	local width = maxU - minU

	if height < VORONOI_EPS or width < VORONOI_EPS then
		return seeds
	end

	local rowCount = math.max(1, math.ceil(height / spacing))

	for row = 1, rowCount do
		local v = minV + (height * row) / (rowCount + 1)
		local intervals = ix.farm.PolygonHorizontalScan(poly2d, v)

		for _, interval in ipairs(intervals) do
			local u0, u1 = interval[1], interval[2]
			local span = u1 - u0

			if span > VORONOI_EPS then
				local slots = math.max(1, math.floor(span / spacing + 0.5))

				for slot = 1, slots do
					if #seeds >= seedCount then
						break
					end

					local u = u0 + span * (slot - 0.5) / slots
					u = u + rng(-spacing * 0.12, spacing * 0.12)
					u = math.Clamp(u, u0, u1)

					if ix.farm.PointInPolygon2D(u, v, poly2d) then
						seeds[#seeds + 1] = {u, v}
					end
				end
			end
		end

		if #seeds >= seedCount then
			break
		end
	end

	return seeds
end

local function scatterSeeds(poly2d, seedCount, targetArea, stableSeed)
	local rng = createStableRng(stableSeed, poly2d)
	local minU, minV, maxU, maxV = ix.farm.PolygonBounds(poly2d)
	local spacing = math.sqrt(targetArea) * 0.9
	local seeds = scatterSeedsScanline(poly2d, seedCount, targetArea, stableSeed)

	if #seeds < seedCount then
		local misses = 0

		while #seeds < seedCount and misses < 256 do
			local u, v = randomPointInPolygon(poly2d, minU, minV, maxU, maxV, 96, rng)

			if u then
				seeds[#seeds + 1] = {u, v}
				misses = 0
			else
				misses = misses + 1
			end
		end
	end

	seeds = dedupeSeeds(seeds, spacing * spacing * 0.12)

	if #seeds == 0 then
		local cx, cy = polyCentroid(poly2d)

		if ix.farm.PointInPolygon2D(cx, cy, poly2d) then
			seeds[1] = {cx, cy}
		else
			local u, v = randomPointInPolygon(poly2d, minU, minV, maxU, maxV, 256, rng)

			seeds[1] = u and {u, v} or {(minU + maxU) * 0.5, (minV + maxV) * 0.5}
		end
	end

	return seeds
end

local function lloydRelaxStep(seeds, zonePoly)
	local nextSeeds = {}

	for i, seed in ipairs(seeds) do
		local cell = clipVoronoiCell(seed, seeds, i, zonePoly)

		if cell and #cell >= 3 then
			local cx, cy, area = polyCentroid(cell)

			if area > VORONOI_EPS and ix.farm.PointInPolygon2D(cx, cy, zonePoly) then
				nextSeeds[i] = {cx, cy}
			else
				nextSeeds[i] = {seed[1], seed[2]}
			end
		else
			nextSeeds[i] = {seed[1], seed[2]}
		end
	end

	return nextSeeds
end

local function lloydRelax(seeds, zonePoly, iterations)
	iterations = iterations or ix.farm.FERTILITY_VORONOI_LLOYD_ITERATIONS or 8

	for _ = 1, iterations do
		seeds = lloydRelaxStep(seeds, zonePoly)
	end

	return seeds
end

local function collectVoronoiCells(seeds, poly2d)
	local cells = {}

	for i, seed in ipairs(seeds) do
		local cellPoly = clipVoronoiCell(seed, seeds, i, poly2d)
		cellPoly = sanitizeCellPoly(cellPoly, poly2d)

		if cellPoly and localPolyArea(cellPoly) > VORONOI_EPS then
			cells[#cells + 1] = {
				seed = {seed[1], seed[2]},
				poly2d = cellPoly,
			}
		end
	end

	return cells
end

local function estimateSeedCount(poly2d)
	local targetArea = ix.farm.FERTILITY_AREA_TARGET or 4096
	local totalArea = ix.farm.PolygonArea(poly2d)

	return math.max(1, math.ceil(totalArea / targetArea))
end

local function finalizeVoronoiCells(seeds, poly2d, stableSeed)
	local expected = estimateSeedCount(poly2d)
	local cells = collectVoronoiCells(seeds, poly2d)

	if stableSeed and expected > 1 and #cells < math.max(2, math.floor(expected * 0.45)) then
		local spacing = math.sqrt(ix.farm.FERTILITY_AREA_TARGET or 4096)
		local retrySeeds = scatterSeedsScanline(poly2d, expected, ix.farm.FERTILITY_AREA_TARGET or 4096, stableSeed .. ":retry")

		if #retrySeeds > #seeds then
			retrySeeds = dedupeSeeds(retrySeeds, spacing * spacing * 0.15)
			retrySeeds = lloydRelax(retrySeeds, poly2d, 4)
			cells = collectVoronoiCells(retrySeeds, poly2d)
		end
	end

	if #cells == 0 then
		local cx, cy = polyCentroid(poly2d)

		cells[1] = {
			seed = {cx, cy},
			poly2d = copyPoly(poly2d),
		}
	end

	table.sort(cells, function(a, b)
		if math.abs(a.seed[2] - b.seed[2]) < 0.01 then
			return a.seed[1] < b.seed[1]
		end

		return a.seed[2] < b.seed[2]
	end)

	return cells
end

function ix.farm.CreateVoronoiBuildJob(poly2d, stableSeed)
	local seedCount = estimateSeedCount(poly2d)

	return {
		poly2d = poly2d,
		stableSeed = stableSeed,
		seeds = scatterSeeds(poly2d, seedCount, ix.farm.FERTILITY_AREA_TARGET or 4096, stableSeed),
		lloydDone = 0,
		lloydMax = ix.farm.FERTILITY_VORONOI_LLOYD_ITERATIONS or 8,
		clipIndex = 1,
		cells = {},
		done = false,
	}
end

function ix.farm.StepVoronoiBuildJob(job, lloydSteps, clipSteps)
	if job.done then
		return true
	end

	lloydSteps = math.max(tonumber(lloydSteps) or 1, 0)
	clipSteps = math.max(tonumber(clipSteps) or 1, 0)

	while job.lloydDone < job.lloydMax and lloydSteps > 0 do
		job.seeds = lloydRelaxStep(job.seeds, job.poly2d)
		job.lloydDone = job.lloydDone + 1
		lloydSteps = lloydSteps - 1
	end

	if job.lloydDone < job.lloydMax then
		return false
	end

	local seeds = job.seeds

	while clipSteps > 0 and job.clipIndex <= #seeds do
		local i = job.clipIndex
		local cellPoly = clipVoronoiCell(seeds[i], seeds, i, job.poly2d)
		cellPoly = sanitizeCellPoly(cellPoly, job.poly2d)

		if cellPoly and localPolyArea(cellPoly) > VORONOI_EPS then
			job.cells[#job.cells + 1] = {
				seed = {seeds[i][1], seeds[i][2]},
				poly2d = cellPoly,
			}
		end

		job.clipIndex = job.clipIndex + 1
		clipSteps = clipSteps - 1
	end

	if job.clipIndex > #seeds then
		job.cells = finalizeVoronoiCells(seeds, job.poly2d, job.stableSeed)
		job.done = true
	end

	return job.done
end

local function generateVoronoiCells(poly2d, stableSeed)
	local seedCount = estimateSeedCount(poly2d)
	local seeds = scatterSeeds(poly2d, seedCount, ix.farm.FERTILITY_AREA_TARGET or 4096, stableSeed)

	seeds = lloydRelax(seeds, poly2d)

	return finalizeVoronoiCells(seeds, poly2d, stableSeed)
end

function ix.farm.GetCellDrawPoly2D(zone, cell)
	if not cell then
		return
	end

	local poly = ix.farm.GetCellPoly2D(cell)

	if not poly or #poly < 3 then
		return
	end

	if zone and zone.poly2d and ix.farm.CellPolyOutsideZone(poly, zone.poly2d) then
		poly = clipPolyToZonePoly(poly, zone.poly2d)
	end

	if not poly or #poly < 3 then
		return
	end

	return simplifyPoly(poly)
end

function ix.farm.GetCellPoly2D(cell)
	if istable(cell.poly2d) and #cell.poly2d >= 3 then
		return cell.poly2d
	end

	local lu = tonumber(cell.lu) or 0
	local lv = tonumber(cell.lv) or 0
	local w = tonumber(cell.w) or ix.farm.CELL_SIZE
	local h = tonumber(cell.h) or ix.farm.CELL_SIZE

	return {
		{lu, lv},
		{lu + w, lv},
		{lu + w, lv + h},
		{lu, lv + h},
	}
end

function ix.farm.GetCellArea(cell)
	if not cell then
		return 0
	end

	if istable(cell.poly2d) and #cell.poly2d >= 3 then
		return localPolyArea(cell.poly2d)
	end

	local w = tonumber(cell.w) or ix.farm.CELL_SIZE
	local h = tonumber(cell.h) or ix.farm.CELL_SIZE

	return w * h
end

local function syncCellBounds(cell)
	local poly = ix.farm.GetCellPoly2D(cell)
	local minU, minV, maxU, maxV = ix.farm.PolygonBounds(poly)

	cell.lu = minU
	cell.lv = minV
	cell.w = maxU - minU
	cell.h = maxV - minV
	cell.area = localPolyArea(poly)
end

local function plantWorldPosFromCell(zone, cell)
	if not cell then
		return nil
	end

	local cx, cy

	if istable(cell.seed) then
		cx, cy = cell.seed[1], cell.seed[2]
	else
		cx = (cell.lu or 0) + (cell.w or 0) * 0.5
		cy = (cell.lv or 0) + (cell.h or 0) * 0.5
	end

	return ix.farm.LocalToWorldFlat(zone, cx, cy)
end

function ix.farm.FertilityCoverageRatio(zone, poly2d)
	poly2d = poly2d or zone and zone.poly2d

	if not poly2d then
		return 1
	end

	local polyArea = ix.farm.PolygonArea(poly2d)

	if polyArea <= 0 then
		return 1
	end

	local cellArea = 0

	for _, cell in pairs(zone.cells or {}) do
		cellArea = cellArea + ix.farm.GetCellArea(cell)
	end

	return cellArea / polyArea
end

function ix.farm.ZoneNeedsFertilityRebuild(zone)
	if not zone or not zone.cells then
		return false
	end

	for _, cell in pairs(zone.cells) do
		if not istable(cell.poly2d) or #cell.poly2d < 3 then
			return true
		end
	end

	if zone.poly2d and ix.farm.FertilityCoverageRatio(zone, zone.poly2d) < 0.92 then
		return true
	end

	if ix.farm.ZoneHasCellsOutsideBoundary(zone) then
		return true
	end

	local cellCount = table.Count(zone.cells)

	if zone.poly2d then
		local expected = estimateSeedCount(zone.poly2d)

		if expected > 1 and cellCount < math.max(2, math.floor(expected * 0.45)) then
			return true
		end
	end

	return false
end

function ix.farm.EnsureZoneFertilityDefaults(zone)
	zone.fertilityDefaults = zone.fertilityDefaults or {
		n = 25,
		p = 25,
		k = 25,
		water = 0,
	}

	return zone.fertilityDefaults
end

local function zoneFertilityDefaults(zone)
	local defs = zone and zone.fertilityDefaults

	return {
		n = tonumber(defs and defs.n) or 25,
		p = tonumber(defs and defs.p) or 25,
		k = tonumber(defs and defs.k) or 25,
		water = tonumber(defs and defs.water) or 0,
	}
end

local function newFertilityCell(entry, gx, gy, zone)
	local defs = zoneFertilityDefaults(zone)
	local cell = {
		n = defs.n,
		p = defs.p,
		k = defs.k,
		water = defs.water,
		gx = gx,
		gy = gy,
		seed = entry.seed and {entry.seed[1], entry.seed[2]} or nil,
		poly2d = {},
	}

	for i, pt in ipairs(entry.poly2d or {}) do
		cell.poly2d[i] = {pt[1], pt[2]}
	end

	syncCellBounds(cell)

	return cell
end

function ix.farm.AssignVoronoiCells(zone, voronoiCells)
	zone.cells = {}
	zone.cellIndex = {}

	local gx = 0
	local maxGx = 0

	for _, entry in ipairs(voronoiCells) do
		local key = ix.farm.CellKey(gx, 0)
		local cell = newFertilityCell(entry, gx, 0, zone)

		zone.cells[key] = cell
		zone.cellIndex[key] = {gx = gx, gy = 0}
		maxGx = math.max(maxGx, gx)
		gx = gx + 1
	end

	zone.gridW = maxGx + 1
	zone.gridH = 1
end

function ix.farm.AssignCellGridIndices(zone, voronoiCells)
	return ix.farm.AssignVoronoiCells(zone, voronoiCells)
end

function ix.farm.GetAdjacentCells(zone, gx, gy)
	local cell = zone.cells and zone.cells[ix.farm.CellKey(gx, gy)]

	if not cell then
		return {}
	end

	local polyA = ix.farm.GetCellPoly2D(cell)
	local out = {}

	for key, other in pairs(zone.cells or {}) do
		local ogx, ogy = ix.farm.ParseCellKey(key)

		if not ogx or (ogx == gx and ogy == gy) then
			continue
		end

		if polygonsShareEdge(polyA, ix.farm.GetCellPoly2D(other)) then
			out[#out + 1] = {gx = ogx, gy = ogy, key = key}
		end
	end

	return out
end

--- Legacy helper for old rectangular saves without per-cell metrics.
function ix.farm.ChunkAxis(length)
	length = math.max(tonumber(length) or 0, 1)
	local maxSize = ix.farm.CELL_SIZE
	local count = math.max(1, math.ceil(length / maxSize))
	local segments = {}
	local step = length / count

	for i = 1, count do
		segments[i] = step
	end

	return segments, count
end

function ix.farm.GetCellMetrics(cell, gx, gy)
	if not cell then
		return (gx or 0) * ix.farm.CELL_SIZE, (gy or 0) * ix.farm.CELL_SIZE, ix.farm.CELL_SIZE, ix.farm.CELL_SIZE
	end

	if cell.lu and cell.lv and cell.w and cell.h then
		return cell.lu, cell.lv, cell.w, cell.h
	end

	syncCellBounds(cell)

	return cell.lu, cell.lv, cell.w, cell.h
end

function ix.farm.GetCellCenterLocal(zone, gx, gy)
	local cell = zone and ix.farm.GetCell(zone, gx, gy)

	if not cell then
		return nil
	end

	if istable(cell.seed) then
		return cell.seed[1], cell.seed[2]
	end

	local lu, lv, w, h = ix.farm.GetCellMetrics(cell, gx, gy)

	return lu + w * 0.5, lv + h * 0.5
end

function ix.farm.NormalizeCellMetrics(zone)
	if not zone or not zone.cells then
		return
	end

	for key, cell in pairs(zone.cells) do
		local gx, gy = ix.farm.ParseCellKey(key)

		if gx and gy then
			cell.gx = gx
			cell.gy = gy
			syncCellBounds(cell)
		end
	end
end

function ix.farm.CellTouchesPolygon(lu, lv, w, h, poly2d)
	if ix.farm.PointInPolygon2D(lu + w * 0.5, lv + h * 0.5, poly2d) then
		return true
	end

	return ix.farm.PointInPolygon2D(lu, lv, poly2d)
		or ix.farm.PointInPolygon2D(lu + w, lv, poly2d)
		or ix.farm.PointInPolygon2D(lu + w, lv + h, poly2d)
		or ix.farm.PointInPolygon2D(lu, lv + h, poly2d)
end

function ix.farm.HasValidVoronoiCells(zone)
	if not zone or not zone.cells or table.IsEmpty(zone.cells) then
		return false
	end

	for _, cell in pairs(zone.cells) do
		if not istable(cell.poly2d) or #cell.poly2d < 3 then
			return false
		end
	end

	if zone.poly2d and ix.farm.FertilityCoverageRatio(zone, zone.poly2d) < 0.92 then
		return false
	end

	return true
end

function ix.farm.SnapshotZoneCellNutrients(zone)
	local snapshots = {}

	for _, cell in pairs(zone.cells or {}) do
		local u, v

		if istable(cell.seed) then
			u, v = cell.seed[1], cell.seed[2]
		else
			u = (cell.lu or 0) + (cell.w or 0) * 0.5
			v = (cell.lv or 0) + (cell.h or 0) * 0.5
		end

		snapshots[#snapshots + 1] = {
			u = u,
			v = v,
			n = cell.n,
			p = cell.p,
			k = cell.k,
			water = cell.water,
		}
	end

	return snapshots
end

function ix.farm.RestoreZoneCellNutrients(zone, snapshots)
	if not zone or not snapshots or #snapshots == 0 then
		return
	end

	for key, cell in pairs(zone.cells or {}) do
		local gx, gy = ix.farm.ParseCellKey(key)
		local u, v = ix.farm.GetCellCenterLocal(zone, gx, gy)

		if not u then
			continue
		end

		local bestSnap
		local bestDist

		for _, snap in ipairs(snapshots) do
			local dist = distSq(u, v, snap.u, snap.v)

			if not bestDist or dist < bestDist then
				bestDist = dist
				bestSnap = snap
			end
		end

		if bestSnap then
			cell.n = bestSnap.n
			cell.p = bestSnap.p
			cell.k = bestSnap.k
			cell.water = bestSnap.water
		end
	end
end

function ix.farm.ReclipSavedCellPolys(zone)
	if not zone or not zone.poly2d or not zone.cells then
		return false
	end

	local changed = false

	for _, cell in pairs(zone.cells) do
		if istable(cell.poly2d) and #cell.poly2d >= 3 then
			local clipped = clipPolyToZonePoly(cell.poly2d, zone.poly2d)

			if clipped and #clipped >= 3 then
				clipped = simplifyPoly(clipped)

				if clipped and #clipped >= 3 then
					cell.poly2d = clipped
					syncCellBounds(cell)
					changed = true
				end
			end
		end
	end

	return changed
end

function ix.farm.MigrateZoneFertilityVersion(zone)
	if not zone or not zone.poly2d then
		return false
	end

	ix.farm.ReclipSavedCellPolys(zone)
	ix.farm.NormalizeCellMetrics(zone)

	zone._fertilityVersion = ix.farm.FERTILITY_VERSION
	zone._cellsBuilt = true

	if ix.farm.ZoneHasCellsOutsideBoundary(zone) then
		return false
	end

	if SERVER and ix.farm.MarkZoneDirty then
		ix.farm.MarkZoneDirty(zone.id)
		ix.farm.SyncDirtyZones()
	end

	if SERVER and ix.farm.QueueSave then
		ix.farm.QueueSave(1)
	end

	return true
end

--- Subdivide a growing zone into Lloyd-relaxed Voronoi fertility cells clipped to the zone polygon.
function ix.farm.GenerateFertilityZones(zone, poly2d, nutrientSnapshots)
	zone.cells = zone.cells or {}
	zone.cellIndex = zone.cellIndex or {}

	local voronoiCells = generateVoronoiCells(poly2d, zone and zone.id)

	ix.farm.AssignVoronoiCells(zone, voronoiCells)

	if nutrientSnapshots then
		ix.farm.RestoreZoneCellNutrients(zone, nutrientSnapshots)
	end

	zone._cellsBuilt = true
	zone._fertilityVersion = ix.farm.FERTILITY_VERSION

	return zone.cells
end

function ix.farm.RegenerateFertilityZones(zone)
	if not zone then
		return
	end

	if zone._regeneratingFertility or zone._buildQueued then
		return
	end

	if SERVER and ix.farm.QueueZoneRegenBuild then
		zone._regeneratingFertility = true
		ix.farm.QueueZoneRegenBuild(zone)

		return
	end

	if zone._regeneratingFertility then
		return
	end

	zone._regeneratingFertility = true

	if zone.polygon then
		ix.farm.RebuildPoly2D(zone)
	end

	if not zone.poly2d then
		zone._regeneratingFertility = nil

		return
	end

	local plantPositions = {}
	local nutrientSnapshots = ix.farm.SnapshotZoneCellNutrients(zone)

	for pid, plant in pairs(zone.plants or {}) do
		local cell = zone.cells and zone.cells[ix.farm.CellKey(plant.gx, plant.gy)]
		local pos = plantWorldPosFromCell(zone, cell)

		if pos then
			plantPositions[pid] = pos
		end
	end

	ix.farm.GenerateFertilityZones(zone, zone.poly2d, nutrientSnapshots)

	for pid, pos in pairs(plantPositions) do
		local ngx, ngy = ix.farm.WorldToCell(zone, pos)

		if ngx and ngy and zone.plants[pid] then
			zone.plants[pid].gx = ngx
			zone.plants[pid].gy = ngy
		end
	end

	ix.farm.SampleHeightsForZone(zone)

	zone._regeneratingFertility = nil

	if SERVER and ix.farm.MarkZoneDirty then
		ix.farm.MarkZoneDirty(zone.id)
		ix.farm.SyncDirtyZones()
	end

	if SERVER and ix.farm.QueueSave then
		ix.farm.QueueSave()
	end
end

function ix.farm.ParseCellKey(key)
	local gx, gy = key:match("^(-?%d+):(-?%d+)$")

	return tonumber(gx), tonumber(gy)
end

function ix.farm.HasCell(zone, gx, gy)
	return zone.cells and zone.cells[ix.farm.CellKey(gx, gy)] ~= nil
end

function ix.farm.EnsureZoneCells(zone)
	zone.cells = zone.cells or {}
	zone.cellIndex = zone.cellIndex or {}

	if zone._regeneratingFertility then
		return
	end

	local savedVersion = zone._fertilityVersion or 1
	local targetVersion = ix.farm.FERTILITY_VERSION or 10
	local needsRebuild = ix.farm.ZoneNeedsFertilityRebuild(zone)
	local needsVersionMigrate = savedVersion < targetVersion

	if zone.poly2d and (needsRebuild or needsVersionMigrate) then
		if ix.farm.HasValidVoronoiCells(zone) then
			if ix.farm.MigrateZoneFertilityVersion(zone) then
				return
			end
		end

		if SERVER and ix.farm.QueueZoneRegenBuild then
			zone._regeneratingFertility = true
			ix.farm.QueueZoneRegenBuild(zone)

			return
		elseif SERVER and ix.farm.RegenerateFertilityZones then
			ix.farm.RegenerateFertilityZones(zone)
		end
	end

	if zone.polygon or zone._cellsBuilt then
		zone._cellsBuilt = true
		ix.farm.NormalizeCellMetrics(zone)

		for key in pairs(zone.cells) do
			local gx, gy = ix.farm.ParseCellKey(key)

			if gx and gy then
				zone.cellIndex[key] = {gx = gx, gy = gy}
			end
		end

		return
	end

	if not zone._cellsBuilt then
		zone._cellsBuilt = true

		local areaW = (zone.gridW or 1) * ix.farm.CELL_SIZE
		local areaH = (zone.gridH or 1) * ix.farm.CELL_SIZE
		local poly2d = {
			{0, 0},
			{areaW, 0},
			{areaW, areaH},
			{0, areaH},
		}

		ix.farm.GenerateFertilityZones(zone, poly2d)
	end
end

function ix.farm.GetCell(zone, gx, gy)
	if not zone then
		return nil
	end

	ix.farm.EnsureZoneCells(zone)

	return zone.cells[ix.farm.CellKey(gx, gy)]
end

function ix.farm.WorldToCell(zone, worldPos)
	local lx, ly = ix.farm.WorldToLocal(zone, worldPos)
	local bestKey, bestDist

	for key, cell in pairs(zone.cells or {}) do
		local poly = ix.farm.GetCellPoly2D(cell)

		if ix.farm.PointInPolygon2D(lx, ly, poly) then
			local gx, gy = ix.farm.ParseCellKey(key)
			local cx, cy = ix.farm.GetCellCenterLocal(zone, gx, gy)
			local dist = distSq(lx, ly, cx or lx, cy or ly)

			if not bestDist or dist < bestDist then
				bestDist = dist
				bestKey = key
			end
		end
	end

	if bestKey then
		local gx, gy = ix.farm.ParseCellKey(bestKey)

		return gx, gy, zone.cells[bestKey]
	end
end

function ix.farm.SampleHeightAt(zone, lx, ly, traceFilter)
	local flat = ix.farm.LocalToWorldFlat(zone, lx, ly)
	local n = ix.farm.VecFromTable(zone.normal)
	local tr = util.TraceLine({
		start = flat + n * 64,
		endpos = flat - n * 256,
		filter = traceFilter,
	})

	if tr.Hit then
		return tr.HitPos:Distance(flat)
	end

	return 0
end

function ix.farm.SampleHeightsForZone(zone, traceFilter)
	local heights = {}

	for key, cell in pairs(zone.cells or {}) do
		local gx, gy = ix.farm.ParseCellKey(key)

		if gx and gy then
			local cx, cy = ix.farm.GetCellCenterLocal(zone, gx, gy)

			if cx then
				heights[key] = ix.farm.SampleHeightAt(zone, cx, cy, traceFilter)
			end
		end
	end

	zone.heights = heights

	return heights
end

function ix.farm.CollectZoneCellKeys(zone)
	local keys = {}

	for key in pairs(zone.cells or {}) do
		keys[#keys + 1] = key
	end

	table.sort(keys, function(a, b)
		local gxA, gyA = ix.farm.ParseCellKey(a)
		local gxB, gyB = ix.farm.ParseCellKey(b)

		if gxA == gxB then
			return (gyA or 0) < (gyB or 0)
		end

		return (gxA or 0) < (gxB or 0)
	end)

	return keys
end

function ix.farm.SampleHeightsChunk(zone, traceFilter, cellKeys, startIndex, count)
	zone.heights = zone.heights or {}
	cellKeys = cellKeys or ix.farm.CollectZoneCellKeys(zone)
	startIndex = math.max(tonumber(startIndex) or 1, 1)
	count = math.max(tonumber(count) or 0, 0)

	local endIndex = math.min(#cellKeys, startIndex + count - 1)
	local processed = 0

	for i = startIndex, endIndex do
		local key = cellKeys[i]
		local gx, gy = ix.farm.ParseCellKey(key)

		if gx and gy then
			local cx, cy = ix.farm.GetCellCenterLocal(zone, gx, gy)

			if cx then
				zone.heights[key] = ix.farm.SampleHeightAt(zone, cx, cy, traceFilter)
			end
		end

		processed = processed + 1
	end

	return processed, endIndex >= #cellKeys
end

function ix.farm.PrepareZoneShellFromPolygon(worldPoints)
	if not istable(worldPoints) or #worldPoints < 3 then
		return nil, "Need at least three points."
	end

	local points = {}

	for _, pt in ipairs(worldPoints) do
		if isvector(pt) then
			points[#points + 1] = Vector(pt.x, pt.y, pt.z)
		elseif istable(pt) then
			points[#points + 1] = Vector(pt[1] or 0, pt[2] or 0, pt[3] or 0)
		end
	end

	if #points < 3 then
		return nil, "Need at least three valid points."
	end

	local centroid, normal, u, v = ix.farm.ComputePolygonBasis(points)

	if not centroid then
		return nil, "Could not build zone plane."
	end

	local projected = {}
	local minU, minV = math.huge, math.huge
	local maxU, maxV = -math.huge, -math.huge

	for i, pt in ipairs(points) do
		local lu, lv = ix.farm.ProjectToLocal(centroid, u, v, pt)

		projected[i] = {lu, lv}
		minU = math.min(minU, lu)
		minV = math.min(minV, lv)
		maxU = math.max(maxU, lu)
		maxV = math.max(maxV, lv)
	end

	local origin = centroid + u * minU + v * minV
	local poly2d = {}

	for i, pair in ipairs(projected) do
		poly2d[i] = {pair[1] - minU, pair[2] - minV}
	end

	local polygonSave = {}

	for _, pt in ipairs(points) do
		polygonSave[#polygonSave + 1] = ix.farm.VecToTable(pt)
	end

	local zone = {
		id = ix.farm.NewZoneId(),
		origin = ix.farm.VecToTable(origin),
		normal = ix.farm.VecToTable(normal),
		axisU = ix.farm.VecToTable(u),
		axisV = ix.farm.VecToTable(v),
		gridW = 0,
		gridH = 0,
		polygon = polygonSave,
		poly2d = poly2d,
		cells = {},
		cellIndex = {},
		plants = {},
		softRemoved = false,
		heights = {},
		_fertilityVersion = ix.farm.FERTILITY_VERSION,
		_building = true,
	}

	return zone, poly2d
end

function ix.farm.BuildZoneFromPolygon(worldPoints, traceFilter)
	local zone, poly2d, err = ix.farm.PrepareZoneShellFromPolygon(worldPoints)

	if not zone then
		return nil, err
	end

	ix.farm.GenerateFertilityZones(zone, poly2d)

	if table.IsEmpty(zone.cells) then
		return nil, "Growing zone is too small for fertility zones."
	end

	ix.farm.SampleHeightsForZone(zone, traceFilter)
	zone._building = nil
	ix.farm.zones[zone.id] = zone

	return zone
end

function ix.farm.FinalizeZoneShell(zone)
	if not zone then
		return nil, "Invalid zone."
	end

	if table.IsEmpty(zone.cells) then
		return nil, "Growing zone is too small for fertility zones."
	end

	if SERVER and ix.farm.EnsureZoneFertilityDefaults then
		ix.farm.EnsureZoneFertilityDefaults(zone)
	end

	zone._building = nil
	ix.farm.zones[zone.id] = zone

	return zone
end

function ix.farm.BuildZoneFromCorners(cornerA, cornerB, normal, traceFilter)
	normal = normal or Vector(0, 0, 1)
	local n, u, bitangent = ix.farm.BasisFromNormal(normal)
	local delta = cornerB - cornerA
	local minSide = ix.farm.FERTILITY_REGION_SIDE or math.sqrt(ix.farm.FERTILITY_AREA_MIN or 3025)
	local width = math.max(minSide, math.abs(delta:Dot(u)))
	local height = math.max(minSide, math.abs(delta:Dot(bitangent)))

	local zone = {
		id = ix.farm.NewZoneId(),
		origin = ix.farm.VecToTable(cornerA),
		normal = ix.farm.VecToTable(n),
		axisU = ix.farm.VecToTable(u),
		axisV = ix.farm.VecToTable(bitangent),
		gridW = 0,
		gridH = 0,
		cells = {},
		cellIndex = {},
		plants = {},
		softRemoved = false,
		heights = {},
		_fertilityVersion = ix.farm.FERTILITY_VERSION,
	}

	local poly2d = {
		{0, 0},
		{width, 0},
		{width, height},
		{0, height},
	}

	ix.farm.GenerateFertilityZones(zone, poly2d)
	ix.farm.SampleHeightsForZone(zone, traceFilter)
	ix.farm.zones[zone.id] = zone

	return zone
end

function ix.farm.RebuildPoly2D(zone)
	if not zone or not istable(zone.polygon) or #zone.polygon < 3 then
		return
	end

	local points = {}

	for _, pt in ipairs(zone.polygon) do
		points[#points + 1] = ix.farm.VecFromTable(pt)
	end

	local centroid, normal, u, v = ix.farm.ComputePolygonBasis(points)

	if not centroid then
		return
	end

	local minU, minV = math.huge, math.huge
	local poly2d = {}

	for i, pt in ipairs(points) do
		local lu, lv = ix.farm.ProjectToLocal(centroid, u, v, pt)

		minU = math.min(minU, lu)
		minV = math.min(minV, lv)
		poly2d[i] = {lu, lv}
	end

	for i = 1, #poly2d do
		poly2d[i][1] = poly2d[i][1] - minU
		poly2d[i][2] = poly2d[i][2] - minV
	end

	zone.origin = ix.farm.VecToTable(centroid + u * minU + v * minV)
	zone.normal = ix.farm.VecToTable(normal)
	zone.axisU = ix.farm.VecToTable(u)
	zone.axisV = ix.farm.VecToTable(v)
	zone.poly2d = poly2d
end

function ix.farm.PointInZone(zone, worldPos)
	return ix.farm.WorldToCell(zone, worldPos) ~= nil
end

function ix.farm.IterateZoneCells(zone)
	local out = {}

	for key in pairs(zone.cells or {}) do
		local gx, gy = ix.farm.ParseCellKey(key)

		if gx and gy then
			out[#out + 1] = {gx = gx, gy = gy, key = key}
		end
	end

	return out
end

function ix.farm.GetCellWorldCorners(zone, gx, gy)
	local cell = ix.farm.GetCell(zone, gx, gy)

	if not cell then
		return
	end

	local poly = ix.farm.GetCellPoly2D(cell)
	local lift = (zone.heights and zone.heights[ix.farm.CellKey(gx, gy)]) or 0
	local n = ix.farm.VecFromTable(zone.normal)
	local corners = {}

	for i, pt in ipairs(poly) do
		corners[i] = ix.farm.LocalToWorldFlat(zone, pt[1], pt[2]) + n * lift
	end

	return unpack(corners)
end
