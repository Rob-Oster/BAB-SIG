if not SERVER then
    return
end

ix.thermo = ix.thermo or {}

local function normalizeID(value)
    if value == nil then
        return nil
    end

    local out = string.Trim(tostring(value))
    if out == "" then
        return nil
    end

    return string.lower(out)
end

function ix.thermo.GetSpawnContext()
    return ix.thermo._spawnContext
end

function ix.thermo.SetSpawnContext(context)
    ix.thermo._spawnContext = context
end

function ix.thermo.WithSpawnContext(context, callback, ...)
    local previous = ix.thermo.GetSpawnContext()
    ix.thermo.SetSpawnContext(context)

    local results = {pcall(callback, ...)}
    ix.thermo.SetSpawnContext(previous)

    local ok = table.remove(results, 1)
    if not ok then
        ErrorNoHalt("[Thermodynamics] Spawn context wrapper error: " .. tostring(results[1]) .. "\n")
        return nil
    end

    return unpack(results)
end

function ix.thermo.ShouldFillContainerOnSpawn(def, context)
    if not def or not ix.thermo.IsThermoContainer(def) then
        return false
    end

    -- Vendor purchases use schema/sh_vendor_money.lua fluid overrides; do not re-fill here.
    if context == "vendor" then
        return false
    end

    if ix.thermo.IsPrivilegedContext(context) then
        return def.thermoDefaultFullOnPrivilegedSpawn == true
    end

    if context == "ixcraft" then
        return def.thermoDefaultFullOnCraft == true
    end

    return false
end

local function hasExplicitEmptySpawnData(data)
    if not istable(data) or data.currentVolume == nil then
        return false
    end

    local volume = tonumber(data.currentVolume) or 0
    local stored = normalizeID(data.currentlyStored)

    return volume <= 1e-6 and stored == nil
end

local function hasFilledSpawnData(data)
    if not istable(data) then
        return false
    end

    local volume = tonumber(data.currentVolume) or 0
    local stored = normalizeID(data.currentlyStored)

    return stored ~= nil and volume > 1e-6
end

function ix.thermo.BuildThermoSpawnData(uniqueID, data, context)
    local def = ix.item and ix.item.list and ix.item.list[uniqueID] or nil

    if context == "vendor" then
        if hasFilledSpawnData(data) or hasExplicitEmptySpawnData(data) then
            return data
        end

        if ix.currency and ix.currency.BuildVendorPurchaseSpawnData and IsValid(ix.currency._activeVendorEntity) then
            local built = ix.currency.BuildVendorPurchaseSpawnData(ix.currency._activeVendorEntity, uniqueID)

            if built then
                return built
            end
        end

        return ix.thermo.BuildDefaultFullSpawnData(uniqueID) or data
    end

    if not def or not ix.thermo.ShouldFillContainerOnSpawn(def, context) then
        return data
    end

    local capacity = tonumber(def.fluidCapacity) or 0
    if capacity <= 0 then
        return data
    end

    local defaultSubstance = normalizeID(def.currentlyStored or def.defaultSubstance)
    if not defaultSubstance then
        return data
    end

    local substance = ix.thermo.GetSubstance and ix.thermo.GetSubstance(defaultSubstance) or nil
    if not substance then
        return data
    end

    if not ix.thermo.ItemCanStoreSubstance(def, defaultSubstance) then
        return data
    end

    local merged = istable(data) and table.Copy(data) or {}

    if merged.currentlyStored == nil or tostring(merged.currentlyStored) == "" then
        merged.currentlyStored = defaultSubstance
    end

    -- Admin spawn / item browser often pass currentVolume = 0 from template defaults; still treat as "spawn full".
    -- Only non-privileged paths (e.g. ixcraft when thermoDefaultFullOnCraft) should respect an explicit volume.
    if ix.thermo.IsPrivilegedContext(context) then
        merged.currentVolume = capacity
    elseif merged.currentVolume == nil then
        merged.currentVolume = capacity
    else
        merged.currentVolume = math.Clamp(tonumber(merged.currentVolume) or 0, 0, capacity)
    end

    if merged.currentVolume <= 0 then
        merged.currentlyStored = nil
    end

    if def.isPressurized and substance.phase == "Gas" and merged.currentlyStored ~= nil then
        merged.pressure = math.max(tonumber(merged.pressure) or 1, 1)
    end

    return merged
end

-- Call from spawn menus / give commands when context wrappers may be bypassed.
function ix.thermo.ApplyPrivilegedSpawnData(uniqueID, data, context)
    return ix.thermo.BuildThermoSpawnData(uniqueID, data, context or "spawnmenu")
end

function ix.thermo.BuildPrivilegedSpawnData(uniqueID, data, context)
    return ix.thermo.BuildThermoSpawnData(uniqueID, data, context)
end

local function wrapCommand(commandName, contextName)
    local cmd = ix.command and ix.command.list and ix.command.list[commandName]
    if not cmd or type(cmd.OnRun) ~= "function" then
        return
    end

    -- Another plugin (e.g. item forge) may replace OnRun after we wrap; re-wrap when the active
    -- function is no longer our outer shell.
    if cmd._ixThermoSpawnWrappedRun and cmd.OnRun == cmd._ixThermoSpawnWrappedRun then
        return
    end

    local previous = cmd.OnRun
    local function wrapped(self, client, ...)
        local args = {...}
        return ix.thermo.WithSpawnContext(contextName, function()
            return previous(self, client, unpack(args))
        end)
    end

    cmd._ixThermoSpawnWrappedRun = wrapped
    cmd.OnRun = wrapped
end

-- Track which wrapped net function we installed per name (cannot tag Lua functions via fields in GMod).
ix.thermo._spawnNetWrappedFns = ix.thermo._spawnNetWrappedFns or {}

local function wrapReceiver(receiverName, contextName)
    local current = net.Receivers and net.Receivers[receiverName] or nil
    if type(current) ~= "function" then
        return
    end

    if current == ix.thermo._spawnNetWrappedFns[receiverName] then
        return
    end

    local inner = current
    local function wrapped(length, client)
        return ix.thermo.WithSpawnContext(contextName, inner, length, client)
    end

    ix.thermo._spawnNetWrappedFns[receiverName] = wrapped
    net.Receivers[receiverName] = wrapped
end

ix.thermo._wrappedInventoryAdd = ix.thermo._wrappedInventoryAdd or nil

local function wrapInventoryAdd()
    local meta = ix.meta and ix.meta.inventory
    if not meta or type(meta.Add) ~= "function" then
        return
    end

    local current = meta.Add
    if current == ix.thermo._wrappedInventoryAdd then
        return
    end

    local inner = current

    function meta:Add(uniqueID, quantity, data, x, y, noReplication)
        local context = ix.thermo.GetSpawnContext()
        if context then
            data = ix.thermo.BuildThermoSpawnData(uniqueID, data, context)
        end

        return inner(self, uniqueID, quantity, data, x, y, noReplication)
    end

    ix.thermo._wrappedInventoryAdd = meta.Add
end

ix.thermo._wrappedItemSpawn = ix.thermo._wrappedItemSpawn or nil

local function wrapItemSpawn()
    if not ix.item or type(ix.item.Spawn) ~= "function" then
        return
    end

    local current = ix.item.Spawn
    if current == ix.thermo._wrappedItemSpawn then
        return
    end

    local inner = current

    function ix.item.Spawn(uniqueID, position, callback, angles, data)
        local context = ix.thermo.GetSpawnContext()
        if context then
            data = ix.thermo.BuildThermoSpawnData(uniqueID, data, context)
        end

        return inner(uniqueID, position, callback, angles, data)
    end

    ix.thermo._wrappedItemSpawn = ix.item.Spawn
end

local function installAllWrappers()
    wrapInventoryAdd()
    wrapItemSpawn()

    wrapCommand("ContFill", "contfill")
    wrapCommand("ContRandomFill", "contrandomfill")
    wrapCommand("CharGiveItem", "chargiveitem")

    wrapReceiver("spawnmenuspawnitem", "spawnmenu")
    for _, recvName in ipairs(ix.thermo.extraSpawnMenuReceivers or {}) do
        if isstring(recvName) and recvName ~= "" then
            wrapReceiver(recvName, "spawnmenu")
        end
    end
    wrapReceiver("ixItemForgeSpawnItem", "itemforge_browser")
end

-- Exposed so other plugins can re-run after mutating commands / net receivers (load order).
function ix.thermo.InstallSpawnContextWrappers()
    installAllWrappers()

    if ix.itemforge and ix.itemforge.RepatchStackSpawnHooks then
        ix.itemforge.RepatchStackSpawnHooks()
    end
end

timer.Simple(0, installAllWrappers)
timer.Simple(1, installAllWrappers)
timer.Simple(2, installAllWrappers)
timer.Simple(5, installAllWrappers)
