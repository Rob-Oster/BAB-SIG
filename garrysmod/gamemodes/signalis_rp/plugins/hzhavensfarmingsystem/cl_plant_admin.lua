if not CLIENT then
	return
end

ix.farm = ix.farm or {}

local function formatDuration(seconds)
	seconds = math.max(0, tonumber(seconds) or 0)

	if seconds < 60 then
		return string.format("%.0fs", seconds)
	end

	if seconds < 3600 then
		return string.format("%.1fm", seconds / 60)
	end

	return string.format("%.1fh", seconds / 3600)
end

function ix.farm.OpenPlantDebugPanel(info)
	info = info or {}

	if IsValid(ix.farm._plantDebugPanel) then
		ix.farm._plantDebugPanel:Remove()
	end

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Farm Plant Debug")
	frame:SetSize(420, 520)
	frame:Center()
	frame:MakePopup()
	ix.farm._plantDebugPanel = frame

	local scroll = frame:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(8, 8, 8, 8)

	local function addLine(text)
		local label = scroll:Add("DLabel")
		label:Dock(TOP)
		label:DockMargin(0, 0, 0, 6)
		label:SetWrap(true)
		label:SetAutoStretchVertical(true)
		label:SetText(text)
	end

	addLine("Plant: " .. tostring(info.plantId or "?"))
	addLine("Zone: " .. tostring(info.zoneId or "?"))
	addLine("Crop: " .. tostring(info.cropName or info.crop or "?"))
	addLine("Stage: " .. tostring(info.stageName or info.stage or "?"))
	addLine(string.format("Progress: %d / %d ticks (rate %.2fx)", info.ticks or 0, info.ticksPerStage or 0, info.growthRate or 0))
	addLine("Harvestable: " .. tostring(info.harvestable == true))
	addLine("Disease: " .. tostring(info.disease or "none"))

	if info.largePlant then
		addLine("")
		addLine("Large plant: yes")
		addLine(string.format("Occupied regions: %d", info.footprintCount or 0))

		local diseaseMult = 1

		if ix.farm.GetLargePlantDiseaseMultiplier and info.footprint then
			diseaseMult = ix.farm.GetLargePlantDiseaseMultiplier({
				largePlant = true,
				footprint = info.footprint,
			})
		end

		addLine(string.format("Disease spread multiplier: %.2fx", diseaseMult))

		if istable(info.footprint) and #info.footprint > 0 then
			local parts = {}

			for _, fc in ipairs(info.footprint) do
				parts[#parts + 1] = string.format("%s:%s", fc.gx or "?", fc.gy or "?")
			end

			addLine("Footprint: " .. table.concat(parts, ", "))
		end
	end

	addLine("")
	addLine(string.format("Global growth ticks: %d", info.globalGrowthTicks or 0))
	addLine(string.format("Growth interval: %ds", info.growthTickInterval or 0))
	addLine(string.format("Next growth tick in: %s", formatDuration(info.secondsUntilNextGrowthTick)))
	addLine(string.format("Estimated time to harvest: %s", formatDuration(info.estimatedSecondsToHarvest)))

	if info.cell then
		addLine("")
		addLine(string.format("Anchor cell: %s:%s", info.cell.gx or "?", info.cell.gy or "?"))

		if info.largePlant then
			addLine(string.format("Combined soil N/P/K/W: %d / %d / %d / %d", info.cell.n or 0, info.cell.p or 0, info.cell.k or 0, info.cell.water or 0))
		else
			addLine(string.format("Soil N/P/K/W: %d / %d / %d / %d", info.cell.n or 0, info.cell.p or 0, info.cell.k or 0, info.cell.water or 0))
		end
	end

	if info.cropNeeds then
		addLine(string.format("Crop needs N/P/K: %d / %d / %d", info.cropNeeds.n or 0, info.cropNeeds.p or 0, info.cropNeeds.k or 0))
	end

	addLine("")
	addLine("Fertility version: " .. tostring(info.fertilityVersion or "?"))
end

net.Receive(ix.farm.NET.PLANT_DEBUG, function()
	ix.farm.OpenPlantDebugPanel(net.ReadTable() or {})
end)
