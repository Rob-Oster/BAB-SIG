if not CLIENT then
	return
end

ix.farm = ix.farm or {}

local GROWTH_LINE_THICKNESS = 8
local FERTILITY_LINE_THICKNESS = 2
local DETAIL_MAX_DIST = 2000
local REGION_MAX_DIST = 1000

local COLOR_GROWTH = Color(80, 220, 120)
local COLOR_GROWTH_SOFT = Color(200, 120, 80)
local COLOR_FERTILITY = Color(90, 150, 255)

local function registerFarmESPOption(index, displayName, description, default)
	local optionKey = "AdminESP_" .. index
	local langName = "optAdminESP_" .. index
	local langDesc = "optdAdminESP_" .. index

	if ix.lang and ix.lang.stored then
		for _, lang in pairs(ix.lang.stored) do
			lang[langName] = displayName
			lang[langDesc] = description
		end
	end

	ix.option.Add(optionKey, ix.type.bool, default, {
		category = "AdminESP World",
		hidden = function()
			return not LocalPlayer():IsAdmin()
		end,
	})
end

local function shouldDrawFarmESP()
	local client = LocalPlayer()

	if not IsValid(client) or not client:GetCharacter() or not client:Alive() then
		return false
	end

	if not client:IsAdmin() then
		return false
	end

	if client:GetMoveType() ~= MOVETYPE_NOCLIP then
		return false
	end

	if client:InVehicle() then
		return false
	end

	if ix.option and ix.option.Get("AdminESP_farmZones", true) == false then
		return false
	end

	return true
end

local function shouldDrawFarmDetails()
	return shouldDrawFarmESP() and ix.option and ix.option.Get("AdminESP_farmZoneDetails", false) == true
end

local function shouldDrawFarmRegionCells()
	if not shouldDrawFarmESP() then
		return false
	end

	if ix.option and ix.option.Get("AdminESP_farmZoneBordersOnly", false) == true then
		return false
	end

	return true
end

local function zoneCentroid(zone)
	if istable(zone.polygon) and #zone.polygon >= 1 then
		local sum = Vector(0, 0, 0)

		for _, pt in ipairs(zone.polygon) do
			sum = sum + Vector(pt[1], pt[2], pt[3])
		end

		return sum / #zone.polygon
	end

	if zone.origin then
		return ix.farm.VecFromTable(zone.origin)
	end
end

local function lineSideDir(a, b, fallbackNormal)
	local dir = (b - a)

	if dir:LengthSqr() < 0.001 then
		return Vector(0, 0, 0)
	end

	dir:Normalize()

	local side = dir:Cross(fallbackNormal)

	if side:LengthSqr() < 0.001 then
		side = dir:Cross(Vector(0, 1, 0))
	end

	side:Normalize()

	return side
end

local function drawThickLine3D(a, b, color, thickness, planeNormal)
	render.DrawLine(a, b, color, true)

	if thickness <= 1 then
		return
	end

	local side = lineSideDir(a, b, planeNormal)
	local half = thickness * 0.5

	render.DrawLine(a + side * half, b + side * half, color, true)
	render.DrawLine(a - side * half, b - side * half, color, true)
	render.DrawLine(a + planeNormal * 0.75, b + planeNormal * 0.75, color, true)
end

local function drawZoneOutlineFromPoly2d(zone, lineColor, thickness)
	if not istable(zone.poly2d) or #zone.poly2d < 3 then
		return false
	end

	local planeNormal = ix.farm.VecFromTable(zone.normal or {0, 0, 1})
	local lift = planeNormal * 1.5

	render.SetColorMaterial()

	for i, pt in ipairs(zone.poly2d) do
		local nextPt = zone.poly2d[(i % #zone.poly2d) + 1]
		local a = ix.farm.LocalToWorldFlat(zone, pt[1], pt[2]) + lift
		local b = ix.farm.LocalToWorldFlat(zone, nextPt[1], nextPt[2]) + lift

		drawThickLine3D(a, b, lineColor, thickness, planeNormal)
	end

	return true
end

local function drawZoneOutline(zone, lineColor, thickness)
	if drawZoneOutlineFromPoly2d(zone, lineColor, thickness) then
		return
	end

	if not istable(zone.polygon) or #zone.polygon < 3 then
		return
	end

	local planeNormal = ix.farm.VecFromTable(zone.normal or {0, 0, 1})
	local lift = planeNormal * 1.5

	render.SetColorMaterial()

	for i, pt in ipairs(zone.polygon) do
		local a = Vector(pt[1], pt[2], pt[3]) + lift
		local nextPt = zone.polygon[(i % #zone.polygon) + 1]
		local b = Vector(nextPt[1], nextPt[2], nextPt[3]) + lift

		drawThickLine3D(a, b, lineColor, thickness, planeNormal)
	end
end

local function getCellWorldPolyOnPlane(zone, gx, gy)
	local cell = zone.cells and zone.cells[ix.farm.CellKey(gx, gy)]

	if not cell then
		return
	end

	local poly2d = ix.farm.GetCellDrawPoly2D and ix.farm.GetCellDrawPoly2D(zone, cell) or ix.farm.GetCellPoly2D(cell)

	if not poly2d or #poly2d < 3 then
		return
	end

	local lift = ix.farm.VecFromTable(zone.normal or {0, 0, 1}) * 0.75
	local worldPoly = {}

	for i, pt in ipairs(poly2d) do
		worldPoly[i] = ix.farm.LocalToWorldFlat(zone, pt[1], pt[2]) + lift
	end

	return worldPoly, cell
end

local function cross2d(ax, ay, bx, by)
	return ax * by - ay * bx
end

local function pointInTriangle2d(px, py, ax, ay, bx, by, cx, cy)
	local d1 = cross2d(bx - ax, by - ay, px - ax, py - ay)
	local d2 = cross2d(cx - bx, cy - by, px - bx, py - by)
	local d3 = cross2d(ax - cx, ay - cy, px - cx, py - cy)
	local hasNeg = d1 < -1e-6 or d2 < -1e-6 or d3 < -1e-6
	local hasPos = d1 > 1e-6 or d2 > 1e-6 or d3 > 1e-6

	return not (hasNeg and hasPos)
end

local function projectWorldPolyTo2D(corners)
	local origin = corners[1]
	local edge = corners[2] - origin

	if edge:LengthSqr() < 0.001 then
		return
	end

	local u = edge:GetNormalized()
	local normal = (corners[2] - corners[1]):Cross(corners[3] - corners[1])

	if normal:LengthSqr() < 0.001 then
		return
	end

	normal:Normalize()

	local v = normal:Cross(u)
	local poly2d = {}

	for i, corner in ipairs(corners) do
		local rel = corner - origin

		poly2d[i] = {rel:Dot(u), rel:Dot(v)}
	end

	return poly2d
end

local function triangulatePolygon2D(poly2d)
	local n = #poly2d

	if n < 3 then
		return {}
	end

	local indices = {}

	for i = 1, n do
		indices[i] = i
	end

	local signedArea = 0

	for i = 1, n do
		local j = (i % n) + 1

		signedArea = signedArea + poly2d[i][1] * poly2d[j][2] - poly2d[j][1] * poly2d[i][2]
	end

	local ccw = signedArea > 0
	local triangles = {}
	local guard = 0

	while #indices > 3 and guard < 512 do
		guard = guard + 1
		local clipped = false
		local count = #indices

		for i = 1, count do
			local iPrev = indices[(i - 2) % count + 1]
			local iCurr = indices[i]
			local iNext = indices[(i % count) + 1]
			local ax, ay = poly2d[iPrev][1], poly2d[iPrev][2]
			local bx, by = poly2d[iCurr][1], poly2d[iCurr][2]
			local cx, cy = poly2d[iNext][1], poly2d[iNext][2]
			local cross = cross2d(bx - ax, by - ay, cx - bx, cy - by)
			local convex = ccw and cross > 1e-6 or (not ccw and cross < -1e-6)

			if convex then
				local isEar = true

				for _, idx in ipairs(indices) do
					if idx ~= iPrev and idx ~= iCurr and idx ~= iNext then
						if pointInTriangle2d(poly2d[idx][1], poly2d[idx][2], ax, ay, bx, by, cx, cy) then
							isEar = false

							break
						end
					end
				end

				if isEar then
					triangles[#triangles + 1] = {iPrev, iCurr, iNext}
					table.remove(indices, i)
					clipped = true

					break
				end
			end
		end

		if not clipped then
			break
		end
	end

	if #indices == 3 then
		triangles[#triangles + 1] = {indices[1], indices[2], indices[3]}
	end

	return triangles
end

local function drawPolyFill3D(corners, color, seedPoint)
	if not corners or #corners < 3 then
		return
	end

	if isvector(seedPoint) then
		local anchor = seedPoint

		for i = 1, #corners do
			local a = corners[i]
			local b = corners[(i % #corners) + 1]

			render.DrawQuad(anchor, a, b, b, color)
		end

		return
	end

	local poly2d = projectWorldPolyTo2D(corners)

	if not poly2d then
		return
	end

	local triangles = triangulatePolygon2D(poly2d)

	for _, tri in ipairs(triangles) do
		local a, b, c = corners[tri[1]], corners[tri[2]], corners[tri[3]]

		render.DrawQuad(a, b, c, c, color)
	end

	if #triangles == 0 then
		local anchor = corners[1]

		for i = 2, #corners - 1 do
			render.DrawQuad(anchor, corners[i], corners[i + 1], corners[i + 1], color)
		end
	end
end

local function getCellSeedWorldPoint(zone, cell)
	if not zone or not cell or not istable(cell.seed) then
		return
	end

	local lift = ix.farm.VecFromTable(zone.normal or {0, 0, 1}) * 0.75

	return ix.farm.LocalToWorldFlat(zone, cell.seed[1], cell.seed[2]) + lift
end

local function drawZoneCells(zone, fillColor, wireColor, thickness, eyePos, maxDist)
	local planeNormal = ix.farm.VecFromTable(zone.normal or {0, 0, 1})
	local maxDistSqr = maxDist * maxDist

	render.SetColorMaterial()

	for key in pairs(zone.cells or {}) do
		local gx, gy = ix.farm.ParseCellKey(key)

		if gx and gy then
			local cx, cy = ix.farm.GetCellCenterLocal(zone, gx, gy)
			local center = cx and ix.farm.LocalToWorldFlat(zone, cx, cy)

			if center and (not eyePos or eyePos:DistToSqr(center) <= maxDistSqr) then
				local worldPoly, cell = getCellWorldPolyOnPlane(zone, gx, gy)

				if worldPoly and #worldPoly >= 3 then
					drawPolyFill3D(worldPoly, fillColor, getCellSeedWorldPoint(zone, cell))

					for i, a in ipairs(worldPoly) do
						local b = worldPoly[(i % #worldPoly) + 1]

						drawThickLine3D(a, b, wireColor, thickness, planeNormal)
					end
				end
			end
		end
	end
end

local function cellDetailLabel(cell)
	if not cell then
		return
	end

	return string.format("N:%d P:%d K:%d W:%d",
		math.Round(tonumber(cell.n) or 0),
		math.Round(tonumber(cell.p) or 0),
		math.Round(tonumber(cell.k) or 0),
		math.Round(tonumber(cell.water) or 0))
end

hook.Add("PostDrawTranslucentRenderables", "ixFarmAdminESP", function()
	if not shouldDrawFarmESP() then
		return
	end

	if not ix.farm.GetClientZones then
		return
	end

	local eyePos = EyePos()
	local maxDist = 8000

	for _, zone in pairs(ix.farm.GetClientZones()) do
		if zone then
			local centroid = zoneCentroid(zone)

			if not centroid or eyePos:DistToSqr(centroid) <= maxDist * maxDist then
				local growthColor = zone.softRemoved and COLOR_GROWTH_SOFT or COLOR_GROWTH
				local fertilityColor = zone.softRemoved and Color(180, 130, 90) or COLOR_FERTILITY
				local fillColor = Color(fertilityColor.r, fertilityColor.g, fertilityColor.b, 18)
				local wireColor = Color(fertilityColor.r, fertilityColor.g, fertilityColor.b, 140)

				cam.IgnoreZ(true)
				drawZoneOutline(zone, growthColor, GROWTH_LINE_THICKNESS)

				if shouldDrawFarmRegionCells() then
					drawZoneCells(zone, fillColor, wireColor, FERTILITY_LINE_THICKNESS, eyePos, REGION_MAX_DIST)
				end

				cam.IgnoreZ(false)
			end
		end
	end
end)

hook.Add("HUDPaint", "ixFarmAdminESPLabels", function()
	if not shouldDrawFarmESP() then
		return
	end

	if not ix.farm.GetClientZones then
		return
	end

	local font = "AdminESPFont"

	if not pcall(surface.SetFont, font) then
		font = "DermaDefault"
	end

	surface.SetFont(font)

	local eyePos = EyePos()
	local showDetails = shouldDrawFarmDetails()

	for zoneId, zone in pairs(ix.farm.GetClientZones()) do
		if not zone then
			continue
		end

		local centroid = zoneCentroid(zone)

		if centroid then
			local screen = centroid:ToScreen()

			if screen.visible then
				local cellCount = zone.cells and table.Count(zone.cells) or 0
				local label = string.format("%s (%d fertility cells)", zoneId, cellCount)

				if zone.softRemoved then
					label = label .. " [soft removed]"
				end

				local col = zone.softRemoved and COLOR_GROWTH_SOFT or COLOR_GROWTH
				local w, h = surface.GetTextSize(label)

				draw.SimpleText(label, font, screen.x - w * 0.5 + 1, screen.y - h * 0.5 + 1, color_black, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				draw.SimpleText(label, font, screen.x - w * 0.5, screen.y - h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
		end

		if showDetails then
			for key, cell in pairs(zone.cells or {}) do
				local gx, gy = ix.farm.ParseCellKey(key)

				if gx and gy then
					local cx, cy = ix.farm.GetCellCenterLocal(zone, gx, gy)
					local center = cx and ix.farm.LocalToWorldFlat(zone, cx, cy)

					if center and eyePos:DistToSqr(center) <= DETAIL_MAX_DIST * DETAIL_MAX_DIST then
						local screen = center:ToScreen()

						if screen.visible then
							local detail = cellDetailLabel(cell)
							local detailW = surface.GetTextSize(detail)

							draw.SimpleText(detail, font, screen.x - detailW * 0.5 + 1, screen.y + 1, color_black, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
							draw.SimpleText(detail, font, screen.x - detailW * 0.5, screen.y, COLOR_FERTILITY, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
						end
					end
				end
			end
		end
	end
end)

local function ensureFarmESPOptions()
	if ix.farm._espOptionsRegistered or not ix.option then
		return
	end

	ix.farm._espOptionsRegistered = true

	registerFarmESPOption("farmZones", "Farm Growing Zones [farmZones]",
		"Draw growing zone perimeters (green) and fertility cells (blue) while in admin noclip ESP.", true)

	registerFarmESPOption("farmZoneBordersOnly", "Farm Zone Borders Only [farmZoneBordersOnly]",
		"Draw only growing zone outlines (green). Skips fertility cell fill and wires for better performance.", false)

	registerFarmESPOption("farmZoneDetails", "Farm Fertility Info [farmZoneDetails]",
		"Show N/P/K and water percentage labels on each fertility cell.", false)
end

ensureFarmESPOptions()
hook.Add("InitializedPlugins", "ixFarmAdminESPOption", ensureFarmESPOptions)
