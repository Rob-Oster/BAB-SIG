ix.farm = ix.farm or {}
ix.farm.clientZones = ix.farm.clientZones or {}

function ix.farm.GetClientZones()
	return ix.farm.clientZones
end

function ix.farm.GetClientZone(zoneId)
	return ix.farm.clientZones[zoneId]
end

function ix.farm.SetToolPreview(active)
	ix.farm._toolPreviewActive = active == true
end

local function drawZoneCells(zone, col, alpha)
	for key in pairs(zone.cells or {}) do
		local gx, gy = ix.farm.ParseCellKey(key)

		if not gx or not gy then
			continue
		end

		local c1, c2, c3, c4 = ix.farm.GetCellWorldCorners(zone, gx, gy)
		local drawCol = Color(col.r, col.g, col.b, alpha or col.a or 30)

		render.DrawQuad(c1, c2, c3, c4, drawCol)
	end
end

hook.Add("PostDrawTranslucentRenderables", "ixFarmZonePreview", function()
	local ply = LocalPlayer()

	if not IsValid(ply) then
		return
	end

	local drawAll = ix.farm._toolPreviewActive == true

	for zoneId, zone in pairs(ix.farm.GetClientZones()) do
		if not zone then
			continue
		end

		if not drawAll and ix.farm.waterMode and ix.farm.waterZoneId ~= zoneId then
			continue
		end

		if not drawAll and not ix.farm.waterMode and not ix.farm._toolPreviewActive then
			continue
		end

		if istable(zone.polygon) and #zone.polygon >= 3 then
			render.SetColorMaterial()

			for i, pt in ipairs(zone.polygon) do
				local a = Vector(pt[1], pt[2], pt[3])
				local b = zone.polygon[(i % #zone.polygon) + 1]
				b = Vector(b[1], b[2], b[3])

				render.DrawLine(a, b, Color(80, 200, 120), true)
			end
		end

		drawZoneCells(zone, Color(100, 180, 100), 30)
	end
end)
