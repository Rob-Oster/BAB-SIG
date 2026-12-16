ix.farm = ix.farm or {}

function ix.farm.SkillEnabled()
	return ix.config.Get("farmEnableSkillSystem", false) == true
end

function ix.farm.PlayerSkillLevel(client, key)
	if not ix.farm.SkillEnabled() then
		return 99
	end

	local char = IsValid(client) and client:GetCharacter()

	if not char or not char.GetSkill then
		return 0
	end

	return char:GetSkill(key or ix.farm.SKILL_KEY, 0)
end

function ix.farm.CanSetWaterTarget(client)
	if not ix.farm.SkillEnabled() then
		return true
	end

	return ix.farm.PlayerSkillLevel(client, ix.farm.SKILL_KEY) >= ix.farm.SKILL_WATER_TARGET
end

function ix.farm.CanReadDetailedSoil(client)
	if not ix.farm.SkillEnabled() then
		return true
	end

	return ix.farm.PlayerSkillLevel(client, ix.farm.SKILL_KEY) >= ix.farm.SKILL_ANALYZER_DETAIL
end

function ix.farm.ItemHasWater(item)
	if not item or not ix.thermo or not ix.thermo.IsThermoContainer(item) then
		return false, 0
	end

	local sid = ix.thermo.GetStoredSubstanceID(item)
	local vol = ix.thermo.GetCurrentVolume(item) or 0

	if vol <= 0 then
		return false, 0
	end

	if sid and ix.farm.WATER_SUBSTANCES[sid] then
		return true, vol
	end

	return false, 0
end

function ix.farm.CollectWaterContainers(client)
	local out = {}
	local char = IsValid(client) and client:GetCharacter()

	if not char then
		return out
	end

	local inv = char:GetInventory()

	if not inv then
		return out
	end

	for _, item in pairs(inv:GetItems()) do
		local ok, vol = ix.farm.ItemHasWater(item)

		if ok then
			out[#out + 1] = {
				id = item:GetID(),
				label = string.format("%s (%.2f L)", item.GetName and item:GetName() or item.name or "Container", vol),
				volume = vol,
				isWateringCan = item.uniqueID == "farm_watering_can",
			}
		end
	end

	table.sort(out, function(a, b)
		if a.isWateringCan ~= b.isWateringCan then
			return a.isWateringCan
		end

		return a.label < b.label
	end)

	return out
end

function ix.farm.ConsumeWaterFromItem(item, liters)
	if not ix.farm.ItemHasWater(item) then
		return false
	end

	local vol = ix.thermo.GetCurrentVolume(item) or 0
	local take = math.min(vol, liters)

	if take <= 0 then
		return false
	end

	local state = {
		currentlyStored = ix.thermo.GetStoredSubstanceID(item),
		currentVolume = vol - take,
		pressure = ix.thermo.GetCurrentPressure and ix.thermo.GetCurrentPressure(item) or 1,
	}

	if item.SetFluidState then
		return item:SetFluidState(state)
	end

	return ix.thermo.ApplyFluidState(item, state)
end
