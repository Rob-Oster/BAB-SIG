ix.farm = ix.farm or {}

local highlightCells = {}

hook.Add("Think", "ixFarmWateringHighlight", function()
	highlightCells = {}

	if not ix.farm.waterMode then
		return
	end

	local zone = ix.farm.GetClientZone(ix.farm.waterZoneId)

	if not zone then
		return
	end

	local tr = LocalPlayer():GetEyeTrace()

	if not tr.Hit then
		return
	end

	local gx, gy = ix.farm.WorldToCell(zone, tr.HitPos)

	if not gx then
		return
	end

	local region = ix.farm.FloodCells(zone, gx, gy, ix.farm.FERTILITY_JUMP_MAX)
	local avg = ix.farm.AverageWaterInRegion(zone, region)

	for _, entry in ipairs(region) do
		local cell = zone.cells and zone.cells[entry.key]

		highlightCells[#highlightCells + 1] = {
			zone = zone,
			gx = entry.gx,
			gy = entry.gy,
			water = cell and cell.water or 0,
			avg = avg,
			center = entry.jumps == 0,
		}
	end
end)

hook.Add("PostDrawTranslucentRenderables", "ixFarmWateringOutline", function()
	if not ix.farm.waterMode or #highlightCells == 0 then
		return
	end

	for _, h in ipairs(highlightCells) do
		local zone = h.zone
		local c1, c2, c3, c4 = ix.farm.GetCellWorldCorners(zone, h.gx, h.gy)
		local col = ix.farm.WaterColor(h.center and h.water or h.avg)

		col.a = h.center and 200 or 120

		render.SetColorMaterial()
		render.DrawQuad(c1, c2, c3, c4, col)
	end

	local ply = LocalPlayer()

	if IsValid(ply) then
		local text = string.format("Target water: %d%% (wheel)", ix.farm.waterTarget or 50)

		cam.Start2D()
			draw.SimpleText(text, "ixSmallFont", ScrW() * 0.5, ScrH() - 80, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		cam.End2D()
	end
end)

hook.Add("PlayerButtonDown", "ixFarmClientWaterWheel", function(ply, button)
	if ply ~= LocalPlayer() or not ix.farm.waterMode then
		return
	end

	if not ix.farm.CanSetWaterTarget(ply) then
		return
	end

	local step = ix.config.Get("farmWaterStep", 5)

	if button == MOUSE_MWHEELUP then
		ix.farm.waterTarget = math.Clamp((ix.farm.waterTarget or 50) + step, 0, 100)
	elseif button == MOUSE_MWHEELDOWN then
		ix.farm.waterTarget = math.Clamp((ix.farm.waterTarget or 50) - step, 0, 100)
	end
end)
