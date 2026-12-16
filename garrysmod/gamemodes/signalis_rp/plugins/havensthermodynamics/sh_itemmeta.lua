ix.thermo = ix.thermo or {}

local function normalizeString(value)
    if value == nil then
        return nil
    end

    local str = string.Trim(tostring(value))
    if str == "" then
        return nil
    end

    return str
end

local function normalizeID(value)
    local str = normalizeString(value)
    if not str then
        return nil
    end

    return string.lower(str)
end

local function getItemData(item, key, fallback)
    if item and item.GetData and type(item.GetData) == "function" then
        return item:GetData(key, fallback)
    end

    if item and item.data and item.data[key] ~= nil then
        return item.data[key]
    end

    return fallback
end

local function clamp(value, minVal, maxVal)
    value = tonumber(value) or minVal
    if value < minVal then
        return minVal
    end
    if value > maxVal then
        return maxVal
    end
    return value
end

function ix.thermo.GetCapacityLiters(item)
	if isstring(item) then
		item = ix.item and ix.item.list and ix.item.list[item] or nil
	end

	if not item then
		return 0
	end

	local capacity = tonumber(item.fluidCapacity) or 0
	if capacity <= 0 then
		local def = ix.thermo.ResolveItemDef and ix.thermo.ResolveItemDef(item) or item
		capacity = tonumber(def and def.fluidCapacity) or 0
	end

	return math.max(capacity, 0)
end

--- Spawn data for containers that default to full on privileged spawn (vendors, spawnmenu, etc.).
function ix.thermo.BuildDefaultFullSpawnData(uniqueIDOrDef)
	local def = uniqueIDOrDef

	if isstring(def) then
		def = ix.item and ix.item.list and ix.item.list[def] or nil
	elseif def and def.uniqueID and ix.item and ix.item.list then
		def = ix.item.list[def.uniqueID] or def
	end

	if not def or not ix.thermo.IsThermoContainer(def) then
		return nil
	end

	local capacity = ix.thermo.GetCapacityLiters(def)

	if capacity <= 0 then
		return nil
	end

	if def.thermoDefaultFullOnPrivilegedSpawn ~= true then
		return {
			currentlyStored = nil,
			currentVolume = 0,
		}
	end

	local substance = normalizeID(def.currentlyStored or def.defaultSubstance)

	if substance and ix.thermo.GetSubstance and ix.thermo.GetSubstance(substance) then
		if not ix.thermo.ItemCanStoreSubstance or ix.thermo.ItemCanStoreSubstance(def, substance) then
			return {
				currentlyStored = substance,
				currentVolume = capacity,
			}
		end
	end

	return {
		currentlyStored = nil,
		currentVolume = 0,
	}
end

function ix.thermo.GetStoredSubstanceID(item)
    if ix.thermo.GetCurrentVolume(item) <= 0 then
        return nil
    end

    local stored = normalizeID(getItemData(item, "currentlyStored", nil))
    if not stored then
        return nil
    end

    return stored
end

function ix.thermo.GetStoredSubstance(item)
    local id = ix.thermo.GetStoredSubstanceID(item)
    return id and ix.thermo.GetSubstance(id) or nil
end

function ix.thermo.GetCurrentVolume(item)
    local capacity = ix.thermo.GetCapacityLiters(item)
    if capacity <= 0 then
        return 0
    end

    return clamp(getItemData(item, "currentVolume", 0), 0, capacity)
end

function ix.thermo.ItemCanPourOut(item)
    if not item or not ix.thermo.IsThermoContainer(item) then
        return false
    end

    return item.canPourOut ~= false
end

function ix.thermo.GetCurrentPressure(item)
    local pressure = tonumber(getItemData(item, "pressure", item and item.pressure or 1)) or 1
    if pressure < 0 then
        pressure = 0
    end
    return pressure
end

function ix.thermo.GetMaxPressure(item)
    return math.max(tonumber(item and item.maxPressure) or 1, 0)
end

function ix.thermo.GetFluidFillFraction(item)
    local capacity = ix.thermo.GetCapacityLiters(item)
    if capacity <= 0 then
        return 0
    end

    return math.Clamp(ix.thermo.GetCurrentVolume(item) / capacity, 0, 1)
end

function ix.thermo.IsBagInventoryEmpty(item)
    if not item or item.isBag ~= true then
        return nil
    end

    local inv = item.GetInventory and item:GetInventory() or nil
    if not inv or not inv.GetItems then
        return true
    end

    for _ in pairs(inv:GetItems()) do
        return false
    end

    return true
end

function ix.thermo.IsContainerEmpty(item)
    if not item then
        return false
    end

    if ix.thermo.IsThermoContainer(item) then
        local fluidEmpty = ix.thermo.GetCurrentVolume(item) <= 1e-9

        if item.isBag == true then
            return fluidEmpty and ix.thermo.IsBagInventoryEmpty(item) == true
        end

        return fluidEmpty
    end

    if item.isBag == true then
        return ix.thermo.IsBagInventoryEmpty(item) == true
    end

    return true
end

local CONSUME_PRIORITY = {"drink", "eat", "inhale"}

function ix.thermo.TableHasAction(list, action)
    if not istable(list) or not action then
        return false
    end

    local want = string.lower(tostring(action))
    for _, entry in ipairs(list) do
        if string.lower(tostring(entry)) == want then
            return true
        end
    end

    return false
end

function ix.thermo.GetSubstanceActions(substance)
    if not substance or not istable(substance.actions) or #substance.actions == 0 then
        return {}
    end

    return substance.actions
end

function ix.thermo.ItemAllowsThermoAction(item, action)
    if not item or not action then
        return false
    end

    if item.allowedActions == nil then
        return true
    end

    if not istable(item.allowedActions) or #item.allowedActions == 0 then
        return false
    end

    return ix.thermo.TableHasAction(item.allowedActions, action)
end

function ix.thermo.ResolveThermoConsume(item)
    if not item or item.canThermoConsume ~= true then
        return nil
    end

    local substance = ix.thermo.GetStoredSubstance(item)
    if not substance or substance.canThermoConsume ~= true then
        return nil
    end

    local volume = ix.thermo.GetCurrentVolume(item)
    if volume <= 0 then
        return nil
    end

    local substanceActions = ix.thermo.GetSubstanceActions(substance)
    if #substanceActions == 0 then
        return nil
    end

    local chosenAction = nil
    for _, candidate in ipairs(CONSUME_PRIORITY) do
        if ix.thermo.TableHasAction(substanceActions, candidate) and ix.thermo.ItemAllowsThermoAction(item, candidate) then
            chosenAction = candidate
            break
        end
    end

    if not chosenAction then
        return nil
    end

    local rate = tonumber(substance.consumeRate) or 0
    local globalRate = tonumber(item.thermoConsumeRate)
    if globalRate and globalRate > 0 then
        rate = globalRate
    end

    if istable(item.thermoConsumeRates) then
        local override = item.thermoConsumeRates[string.lower(substance.id or "")]
        if override ~= nil then
            rate = tonumber(override) or rate
        end
    end

    if rate <= 0 then
        return nil
    end

    local amount = math.min(rate, volume)
    if amount <= 0 then
        return nil
    end

    return {
        substance = substance,
        action = chosenAction,
        consumeRate = rate,
        consumeAmount = amount,
        volume = volume,
    }
end

function ix.thermo.ItemCanStoreSubstance(item, substanceID)
	local substance = ix.thermo.GetSubstance and ix.thermo.GetSubstance(substanceID) or nil
	if not substance then
		return false
	end

	if isstring(item) then
		item = ix.item and ix.item.list and ix.item.list[item] or nil
	end

	local canStore = item and item.canStore
	if not istable(canStore) or #canStore == 0 then
		local def = ix.thermo.ResolveItemDef and ix.thermo.ResolveItemDef(item) or item
		canStore = def and def.canStore
	end

	if not istable(canStore) or #canStore == 0 then
		return true
	end

    local phaseLower = string.lower(substance.phase)
    local idLower = string.lower(substance.id)

    for _, entry in ipairs(canStore) do
        local token = string.lower(tostring(entry))
        if token == phaseLower or token == idLower then
            return true
        end
    end

    return false
end

function ix.thermo.GetFluidMassKg(item)
    local substance = ix.thermo.GetStoredSubstance(item)
    if not substance then
        return 0
    end

    local liters = ix.thermo.GetCurrentVolume(item)
    return liters * (tonumber(substance.weightPerLiter) or 0)
end

function ix.thermo.GetContainerBaseWeight(item)
    local base = tonumber(item and item.weight) or 0
    if item and item.GetData and type(item.GetData) == "function" then
        local overridden = item:GetData("weight", nil)
        if overridden ~= nil then
            base = tonumber(overridden) or base
        end
    end

    return math.max(base, 0)
end

function ix.thermo.GetContainerWeight(item)
    return ix.thermo.GetContainerBaseWeight(item) + ix.thermo.GetFluidMassKg(item)
end

function ix.thermo.FormatStoredVolume(item)
    return ix.thermo.FormatVolume(ix.thermo.GetCurrentVolume(item))
end

function ix.thermo.FormatCapacity(item)
    return ix.thermo.FormatVolume(ix.thermo.GetCapacityLiters(item))
end

function ix.thermo.FormatPressureForItem(item)
    return ix.thermo.FormatPressure(ix.thermo.GetCurrentPressure(item))
end

--- Total liters of a stored substance across thermo-capable items in an inventory (shared).
function ix.thermo.GetInventorySubstanceVolume(inventory, substanceID)
    if not inventory or not inventory.GetItems or not substanceID then
        return 0
    end

    local sid = normalizeID(substanceID)
    if not sid then
        return 0
    end

    local sum = 0
    for _, it in pairs(inventory:GetItems()) do
        if ix.thermo.IsThermoContainer(it) and ix.thermo.ItemCanStoreSubstance(it, sid) then
            if ix.thermo.GetStoredSubstanceID(it) == sid then
                sum = sum + ix.thermo.GetCurrentVolume(it)
            end
        end
    end

    return sum
end

--- Drag-combine: pour from `sourceItem` (dragged) into `targetItem` (drop target).
--- Target must accept the substance and be empty or already holding the same substance; target must have free capacity.
function ix.thermo.CanPourThermoIntoTarget(sourceItem, targetItem)
    if not sourceItem or not targetItem or sourceItem.id == targetItem.id then
        return false
    end

    if not ix.thermo.IsThermoContainer(sourceItem) or not ix.thermo.IsThermoContainer(targetItem) then
        return false
    end

    local srcVol = ix.thermo.GetCurrentVolume(sourceItem)
    if srcVol <= 1e-9 then
        return false
    end

    local substanceID = ix.thermo.GetStoredSubstanceID(sourceItem)
    if not substanceID then
        return false
    end

    if not ix.thermo.ItemCanStoreSubstance(targetItem, substanceID) then
        return false
    end

    local tgtCap = ix.thermo.GetCapacityLiters(targetItem)
    local tgtVol = ix.thermo.GetCurrentVolume(targetItem)
    if tgtCap <= 0 or tgtVol >= tgtCap - 1e-9 then
        return false
    end

    local tgtSub = ix.thermo.GetStoredSubstanceID(targetItem)
    if tgtSub and tgtSub ~= substanceID then
        return false
    end

    return true
end

if SERVER then
    function ix.thermo.RefreshItemWeight(item)
        if not item or not ix.weight or not ix.item or not ix.item.inventories then
            return
        end

        local inv = ix.item.inventories[item.invID] or ix.item.inventories[tostring(item.invID)]
        if not inv or not inv.owner then
            return
        end

        local character = ix.char and ix.char.loaded and ix.char.loaded[inv.owner] or nil
        if character and character.UpdateWeight then
            character:UpdateWeight()
        end
    end

    function ix.thermo.ApplyFluidState(item, state, options)
        if not item or not item.SetData then
            return false, "invalidItem"
        end

        options = options or {}
        local capacity = ix.thermo.GetCapacityLiters(item)
        if capacity <= 0 then
            local def = ix.thermo.ResolveItemDef and ix.thermo.ResolveItemDef(item) or item
            capacity = math.max(tonumber(def and def.fluidCapacity) or 0, 0)
        end

        if capacity <= 0 then
            return false, "notContainer"
        end

        local nextStored = normalizeID(state and state.currentlyStored)
        local nextVolume = tonumber(state and state.currentVolume) or 0
        local nextPressure = tonumber(state and state.pressure)

        if nextStored and not ix.thermo.GetSubstance(nextStored) then
            return false, "invalidSubstance"
        end

        if nextStored and not ix.thermo.ItemCanStoreSubstance(item, nextStored) then
            return false, "incompatibleSubstance"
        end

        nextVolume = math.Clamp(nextVolume, 0, capacity)
        if nextVolume <= 0 or not nextStored then
            nextStored = nil
            nextVolume = 0
        end

        if nextPressure == nil then
            nextPressure = ix.thermo.GetCurrentPressure(item)
        end

        if nextPressure < 0 then
            nextPressure = 0
        end

        local recv = options.receivers
        if recv ~= nil then
            item:SetData("currentlyStored", nextStored, recv)
            item:SetData("currentVolume", nextVolume, recv)
            item:SetData("pressure", nextPressure, recv)
        else
            item:SetData("currentlyStored", nextStored)
            item:SetData("currentVolume", nextVolume)
            item:SetData("pressure", nextPressure)
        end

        if options.skipWeightRefresh ~= true then
            ix.thermo.RefreshItemWeight(item)
        end

        hook.Run("ThermoPostApplyFluidState", item, nextVolume, nextStored)

        return true
    end

    --- Transfer fluid from `fromItem` into `toItem` up to target free space (Helix combine: dragged → target).
    --- @return boolean ok, number|nil litersMoved, string|nil err
    function ix.thermo.PourThermoIntoTarget(fromItem, toItem, options)
        if not fromItem or not toItem then
            return false, nil, "invalid"
        end

        if not ix.thermo.CanPourThermoIntoTarget(fromItem, toItem) then
            return false, nil, "blocked"
        end

        local substanceID = ix.thermo.GetStoredSubstanceID(fromItem)
        local vFrom = ix.thermo.GetCurrentVolume(fromItem)
        local vTo = ix.thermo.GetCurrentVolume(toItem)
        local capTo = ix.thermo.GetCapacityLiters(toItem)
        local space = math.max(capTo - vTo, 0)
        local pour = math.min(vFrom, space)

        if pour <= 1e-9 then
            return false, nil, "none"
        end

        local pFrom = ix.thermo.GetCurrentPressure(fromItem)
        local pTo = ix.thermo.GetCurrentPressure(toItem)
        local newVTo = vTo + pour
        local newPTo = (vTo <= 1e-9) and pFrom or ((pTo * vTo + pFrom * pour) / newVTo)
        local newVFrom = vFrom - pour

        local recvF = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(fromItem) or nil
        local recvT = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(toItem) or nil
        local recv = (ix.itemforge and ix.itemforge.MergeInventoryReceivers and ix.itemforge.MergeInventoryReceivers(recvF, recvT)) or recvF or recvT

        local applyOpts = { receivers = recv }

        local snapFrom = {
            currentlyStored = substanceID,
            currentVolume = vFrom,
            pressure = pFrom,
        }

        local okFrom = ix.thermo.ApplyFluidState(fromItem, {
            currentlyStored = (newVFrom > 1e-9) and substanceID or nil,
            currentVolume = math.max(newVFrom, 0),
            pressure = pFrom,
        }, applyOpts)

        if okFrom == false then
            return false, nil, "applySource"
        end

        local okTo = ix.thermo.ApplyFluidState(toItem, {
            currentlyStored = substanceID,
            currentVolume = newVTo,
            pressure = newPTo,
        }, applyOpts)

        if okTo == false then
            ix.thermo.ApplyFluidState(fromItem, snapFrom, applyOpts)
            return false, nil, "applyTarget"
        end

        if recv and ix.itemforge and ix.itemforge.SyncInventoryToReceivers then
            local invTo = toItem.invID
            local invFrom = fromItem.invID
            ix.itemforge.SyncInventoryToReceivers(invTo)
            if invFrom ~= invTo then
                ix.itemforge.SyncInventoryToReceivers(invFrom)
            end
        end

        return true, pour
    end

    --- Remove up to `liters` of `substanceID` from thermo containers in `inventory` (greedy item order).
    --- @return boolean ok true when at least `liters` was removed (within 1e-6 L).
    function ix.thermo.ConsumeSubstanceVolumeFromInventory(inventory, substanceID, liters, options)
        if not inventory or not inventory.GetItems then
            return false
        end

        liters = tonumber(liters) or 0
        if liters <= 0 then
            return true
        end

        local sid = normalizeID(substanceID)
        if not sid then
            return false
        end

        local left = liters
        for _, it in pairs(inventory:GetItems()) do
            if left <= 1e-6 then
                break
            end

            if not ix.thermo.IsThermoContainer(it) or ix.thermo.GetStoredSubstanceID(it) ~= sid then
                continue
            end

            local vol = ix.thermo.GetCurrentVolume(it)
            if vol <= 0 then
                continue
            end

            local take = math.min(vol, left)
            local newVol = vol - take
            local state = {
                currentlyStored = (newVol > 0) and sid or nil,
                currentVolume = newVol,
                pressure = ix.thermo.GetCurrentPressure(it),
            }

            if ix.thermo.ApplyFluidState(it, state, options) == false then
                return false
            end

            left = left - take
        end

        return left <= 1e-5
    end
end

if CLIENT then
    function ix.thermo.PaintFillBar(item, width, height)
        if not ix.thermo.IsThermoContainer(item) then
            return
        end

        local fraction = ix.thermo.GetFluidFillFraction(item)
        if fraction <= 0 then
            return
        end

        local substance = ix.thermo.GetStoredSubstance(item)
        local color = substance and substance.color or nil

        local barX = 2
        local barW = math.max(width - 4, 1)
        local barH = 5
        local barY = math.max(height - barH - 2, 1)
        local fillW = math.Clamp(math.floor(barW * fraction + 0.5), 0, barW)

        surface.SetDrawColor(65, 65, 65, 220)
        surface.DrawRect(barX, barY, barW, barH)

        if fillW <= 0 then
            return
        end

        if color then
            local whiteH = math.max(1, math.Round(barH * 0.2))
            local colorH = math.max(barH - whiteH, 1)

            surface.SetDrawColor(255, 255, 255, 240)
            surface.DrawRect(barX, barY, fillW, whiteH)

            surface.SetDrawColor(color.r, color.g, color.b, 255)
            surface.DrawRect(barX, barY + whiteH, fillW, colorH)
        else
            surface.SetDrawColor(245, 245, 245, 240)
            surface.DrawRect(barX, barY, fillW, barH)
        end
    end
end
