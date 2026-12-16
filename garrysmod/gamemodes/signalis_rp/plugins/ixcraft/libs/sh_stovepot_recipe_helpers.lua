local PLUGIN = PLUGIN

--- First stovepot (by stable item id order) in `inventory` holding at least `minLiters` of `substanceId`.
function PLUGIN.craft.FindStovepotHolding(inventory, substanceId, minLiters)
	if not inventory or not inventory.GetItems or not substanceId or not ix.thermo then
		return nil
	end

	local sid = string.lower(string.Trim(tostring(substanceId)))

	if (sid == "") then
		return nil
	end

	minLiters = math.max(tonumber(minLiters) or 0, 0)

	local candidates = {}

	for _, it in pairs(inventory:GetItems()) do
		if (it.uniqueID == "stovepot" and ix.thermo.IsThermoContainer(it)) then
			if (ix.thermo.GetStoredSubstanceID(it) == sid and ix.thermo.GetCurrentVolume(it) + 1e-6 >= minLiters) then
				candidates[#candidates + 1] = it
			end
		end
	end

	if (#candidates == 0) then
		return nil
	end

	table.sort(candidates, function(a, b)
		return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
	end)

	return candidates[1]
end

function PLUGIN.craft.ApplyFluidToItem(item, substanceId, liters, pressure)
	if not item or not ix.thermo or not ix.thermo.ApplyFluidState then
		return false
	end

	local sid = string.lower(string.Trim(tostring(substanceId)))

	if (sid == "") then
		return false
	end

	liters = tonumber(liters) or 0

	local recv = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
	local opts = recv and { receivers = recv } or nil

	return ix.thermo.ApplyFluidState(item, {
		currentlyStored = sid,
		currentVolume = liters,
		pressure = pressure ~= nil and tonumber(pressure) or 1,
	}, opts)
end
