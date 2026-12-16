ix.farm = ix.farm or {}

local NUTRIENT_KEYS = {
	nitrogen = "n",
	n = "n",
	phos = "p",
	phosphorus = "p",
	p = "p",
	potassium = "k",
	k = "k",
	water = "water",
	w = "water",
}

local function resolveNutrientKey(name)
	return NUTRIENT_KEYS[string.lower(tostring(name or ""))]
end

function ix.farm.AdminTraceFarm(client, maxDist)
	if not IsValid(client) then
		return
	end

	maxDist = maxDist or 8192

	local tr = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * maxDist,
		filter = client,
	})

	if not tr.Hit then
		return tr
	end

	local zone, gx, gy, cell = ix.farm.FindZoneAndCell(tr.HitPos)

	return tr, zone, gx, gy, cell
end

function ix.farm.AdminSetZoneDefault(client, nutrientName, value)
	local _, zone = ix.farm.AdminTraceFarm(client)

	if not zone then
		return false, "No growing zone under crosshair."
	end

	local key = resolveNutrientKey(nutrientName)

	if not key then
		return false, "Unknown nutrient. Use nitrogen, phos, potassium, or water."
	end

	local defs = ix.farm.EnsureZoneFertilityDefaults(zone)

	defs[key] = ix.farm.ClampPercent(value)
	ix.farm.MarkZoneDirty(zone.id)
	ix.farm.SyncDirtyZones(client)
	ix.farm.QueueSave(0.5)

	return true, string.format("Set %s default for %s to %d%%.", nutrientName, zone.id, defs[key])
end

function ix.farm.AdminSetCellNutrient(client, nutrientName, value)
	local _, zone, gx, gy, cell = ix.farm.AdminTraceFarm(client)

	if not zone or not cell then
		return false, "No fertility region under crosshair."
	end

	local key = resolveNutrientKey(nutrientName)

	if not key then
		return false, "Unknown nutrient. Use nitrogen, phos, potassium, or water."
	end

	cell[key] = ix.farm.ClampPercent(value)
	ix.farm.MarkZoneDirty(zone.id)
	ix.farm.SyncDirtyZones(client)
	ix.farm.QueueSave(0.5)

	return true, string.format("Set %s to %d%% for region %s:%s in %s.", nutrientName, cell[key], gx, gy, zone.id)
end

function ix.farm.AdminSetZoneNutrient(client, nutrientName, value)
	local _, zone = ix.farm.AdminTraceFarm(client)

	if not zone then
		return false, "No growing zone under crosshair."
	end

	local key = resolveNutrientKey(nutrientName)

	if not key then
		return false, "Unknown nutrient. Use nitrogen, phos, potassium, or water."
	end

	local amount = ix.farm.ClampPercent(value)
	local count = 0

	for _, cell in pairs(zone.cells or {}) do
		cell[key] = amount
		count = count + 1
	end

	ix.farm.MarkZoneDirty(zone.id)
	ix.farm.SyncDirtyZones(client)
	ix.farm.QueueSave(0.5)

	return true, string.format("Set %s to %d%% across %d regions in %s.", nutrientName, amount, count, zone.id)
end

local function resolveDiseaseId(diseaseId)
	diseaseId = tostring(diseaseId or ""):lower()

	if diseaseId == "" then
		return "blight"
	end

	if not ix.farm.GetDisease(diseaseId) then
		return nil
	end

	return diseaseId
end

function ix.farm.AdminInfectRegion(client, diseaseId)
	local _, zone, gx, gy = ix.farm.AdminTraceFarm(client)

	if not zone then
		return false, "No growing zone under crosshair."
	end

	diseaseId = resolveDiseaseId(diseaseId)

	if not diseaseId then
		return false, "Unknown disease. Valid: blight, rust, mildew."
	end

	local plant = ix.farm.FindPlantInCell(zone, gx, gy)

	if not plant then
		return false, "No plant in this fertility region."
	end

	plant.disease = diseaseId
	ix.farm.QueueSave(0.5)

	return true, string.format("Applied %s to plant in region %s:%s.", diseaseId, gx, gy)
end

function ix.farm.AdminInfectZone(client, diseaseId)
	local _, zone = ix.farm.AdminTraceFarm(client)

	if not zone then
		return false, "No growing zone under crosshair."
	end

	diseaseId = resolveDiseaseId(diseaseId)

	if not diseaseId then
		return false, "Unknown disease. Valid: blight, rust, mildew."
	end

	local count = 0

	for _, plant in pairs(zone.plants or {}) do
		plant.disease = diseaseId
		count = count + 1
	end

	ix.farm.QueueSave(0.5)

	return true, string.format("Applied %s to %d plant(s) in %s.", diseaseId, count, zone.id)
end

function ix.farm.AdminCureRegion(client, diseaseId)
	local _, zone, gx, gy = ix.farm.AdminTraceFarm(client)

	if not zone then
		return false, "No growing zone under crosshair."
	end

	local plant = ix.farm.FindPlantInCell(zone, gx, gy)

	if not plant or not plant.disease then
		return false, "No diseased plant in this fertility region."
	end

	if diseaseId and diseaseId ~= "" then
		diseaseId = resolveDiseaseId(diseaseId)

		if not diseaseId then
			return false, "Unknown disease."
		end

		if plant.disease ~= diseaseId then
			return false, "Plant does not have that disease."
		end
	end

	plant.disease = nil
	ix.farm.QueueSave(0.5)

	return true, string.format("Removed disease from plant in region %s:%s.", gx, gy)
end

function ix.farm.AdminCureZone(client, diseaseId)
	local _, zone = ix.farm.AdminTraceFarm(client)

	if not zone then
		return false, "No growing zone under crosshair."
	end

	local count = 0

	for _, plant in pairs(zone.plants or {}) do
		if plant.disease then
			if diseaseId and diseaseId ~= "" then
				local resolved = resolveDiseaseId(diseaseId)

				if resolved and plant.disease == resolved then
					plant.disease = nil
					count = count + 1
				end
			else
				plant.disease = nil
				count = count + 1
			end
		end
	end

	if count == 0 then
		return false, "No matching diseased plants in this zone."
	end

	ix.farm.QueueSave(0.5)

	return true, string.format("Cured %d plant(s) in %s.", count, zone.id)
end
