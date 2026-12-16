ix.thermo = ix.thermo or {}

local ITEM_FILL_DIST = 128
local TANK_FILL_DIST = 256

local function normalizeSubstanceId(s)
    if s == nil then
        return nil
    end

    local out = string.lower(string.Trim(tostring(s)))
    if out == "" then
        return nil
    end

    return out
end

local function resolveWorldItemFromEntity(ent)
    local item = (ent.ixItemID and ix.item.instances and ix.item.instances[ent.ixItemID]) or nil

    if not item and ent.GetItem and type(ent.GetItem) == "function" then
        item = ent:GetItem()
    end

    if not item and ix.item.instances then
        for _, inst in pairs(ix.item.instances) do
            if inst and IsValid(inst.entity) and inst.entity == ent then
                item = inst
                break
            end
        end
    end

    return item
end

--- Resolve a thermo item or MNHR tank entity the player is aiming at.
local function getLookedAtFillTarget(client)
    if not IsValid(client) or not client:GetCharacter() then
        return nil, "no_character"
    end

    local tr = util.TraceLine({
        start = client:GetShootPos(),
        endpos = client:GetShootPos() + client:GetAimVector() * TANK_FILL_DIST,
        filter = client,
    })

    local ent = tr.Entity
    if not IsValid(ent) then
        return nil, "no_target"
    end

    local mnhr = ix.plugin.Get("mnhrsuitrack")
    if mnhr and mnhr.IsMNHRTankEntity and mnhr:IsMNHRTankEntity(ent) then
        local origin = client:GetPos()
        local nearest = (ent.NearestPoint and ent:NearestPoint(origin)) or ent:GetPos()

        if origin:DistToSqr(nearest) > (TANK_FILL_DIST * TANK_FILL_DIST) then
            return nil, "too_far"
        end

        return {
            kind = "tank",
            entity = ent,
            plugin = mnhr,
        }
    end

    if ent:GetClass() ~= "ix_item" then
        return nil, "no_target"
    end

    if client:GetPos():DistToSqr(ent:GetPos()) > (ITEM_FILL_DIST * ITEM_FILL_DIST) then
        return nil, "too_far"
    end

    local item = resolveWorldItemFromEntity(ent)
    if not item then
        return nil, "no_item_instance"
    end

    return {
        kind = "item",
        item = item,
    }
end

local function formatFillNotify(name, liters, substanceId)
    local sub = ix.thermo.GetSubstance(substanceId)
    local display = sub and sub.name or substanceId
    local volFmt = ix.thermo.FormatVolume and ix.thermo.FormatVolume(liters) or string.format("%.4f L", liters)

    return string.format("Filled \"%s\" with %s (%s).", name, volFmt, display)
end

ix.command.Add("ThermoFill", {
    description = "Sets fluid/granule on the thermo-compatible world item or tank entity you are looking at. Pass substance id (e.g. water, dirty_water). Optional second arg: volume in liters (omit to fill to capacity).",
    adminOnly = true,
    arguments = {
        ix.type.string,
        bit.bor(ix.type.number, ix.type.optional),
    },
    OnRun = function(self, client, substanceArg, volumeArg)
        if not SERVER then
            return
        end

        local target, errCode = getLookedAtFillTarget(client)

        if not target then
            if errCode == "too_far" then
                return "That container is too far away."
            end
            if errCode == "no_item_instance" then
                return "Could not resolve that item instance."
            end

            return "You must look at a dropped thermo item or a fluid tank."
        end

        local substanceId = normalizeSubstanceId(substanceArg)

        if not substanceId then
            return "Invalid substance id."
        end

        if not ix.thermo.GetSubstance(substanceId) then
            return "Unknown substance \"" .. substanceId .. "\"."
        end

        if target.kind == "tank" then
            local plugin = target.plugin
            local entity = target.entity

            if not (plugin and plugin.GetTankEntityStore and plugin.SetTankEntityFluid) then
                return "Tank fluid storage is unavailable."
            end

            local store = plugin:GetTankEntityStore(entity, false)

            if not store or not ix.thermo.IsThermoContainer(store) then
                return "That tank is not a fluid container."
            end

            if not ix.thermo.ItemCanStoreSubstance(store, substanceId) then
                return "That container cannot hold \"" .. substanceId .. "\"."
            end

            local cap = ix.thermo.GetCapacityLiters(store)
            if cap <= 0 then
                return "That container has zero capacity."
            end

            local liters
            if volumeArg == nil then
                liters = cap
            else
                liters = math.Clamp(tonumber(volumeArg) or 0, 0, cap)
                if liters <= 0 then
                    return "Volume must be positive (liters)."
                end
            end

            plugin:SetTankEntityFluid(entity, substanceId, liters, 1)

            if plugin.SaveData then
                plugin:SaveData()
            end

            local name = (isstring(entity.PrintName) and entity.PrintName ~= "" and entity.PrintName) or "Tank"
            client:Notify(formatFillNotify(name, liters, substanceId))
            return
        end

        local item = target.item

        if not ix.thermo.IsThermoContainer(item) then
            return "That item is not a fluid or granule container."
        end

        if not ix.thermo.ItemCanStoreSubstance(item, substanceId) then
            return "That container cannot hold \"" .. substanceId .. "\"."
        end

        local cap = ix.thermo.GetCapacityLiters(item)
        if cap <= 0 then
            return "That container has zero capacity."
        end

        local liters
        if volumeArg == nil then
            liters = cap
        else
            liters = math.Clamp(tonumber(volumeArg) or 0, 0, cap)
            if liters <= 0 then
                return "Volume must be positive (liters)."
            end
        end

        local recv = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
        local applyOpts = recv and { receivers = recv } or nil

        local applyOk, failReason

        ix.thermo.WithSpawnContext("contfill", function()
            applyOk, failReason = ix.thermo.ApplyFluidState(item, {
                currentlyStored = substanceId,
                currentVolume = liters,
                pressure = 1,
            }, applyOpts)
        end)

        if applyOk ~= true then
            local extra = (type(failReason) == "string" and failReason ~= "") and (": " .. failReason) or "."
            return "Could not apply fluid state" .. extra
        end

        client:Notify(formatFillNotify(item.GetName and item:GetName() or item.name or substanceId, liters, substanceId))
    end,
})
