if not SERVER then
    return
end

ix.thermo = ix.thermo or {}

local TICK_TIMER_ID = "ix.thermo.tick"
local cachedInterval = nil

local function getTickInterval()
    return math.max(tonumber(ix.config.Get("thermoTickInterval", 5)) or 5, 0.25)
end

local function getEffectiveDelta(rawDelta)
    if ix.config.Get("thermoTickParity", true) then
        return math.max(tonumber(rawDelta) or 0, 0)
    end

    return getTickInterval()
end

function ix.thermo.SimTick(dt, rawDelta)
    -- Intentional phase-1 stub. Phase 2 can replace this with network/pipe simulation.
end

local function rebuildTickTimer()
    local interval = getTickInterval()
    cachedInterval = interval

    if timer.Exists(TICK_TIMER_ID) then
        timer.Remove(TICK_TIMER_ID)
    end

    local lastTickTime = CurTime()
    timer.Create(TICK_TIMER_ID, interval, 0, function()
        local now = CurTime()
        local rawDelta = math.max(now - lastTickTime, 0)
        lastTickTime = now

        local dt = getEffectiveDelta(rawDelta)
        ix.thermo.LastTickDelta = dt
        ix.thermo.LastRawTickDelta = rawDelta

        ix.thermo.SimTick(dt, rawDelta)
    end)
end

local function maybeVentPressurizedItems(dt)
    if not ix.item or not ix.item.instances then
        return
    end

    for _, item in pairs(ix.item.instances) do
        if not item or not item.GetData then
            continue
        end

        if not ix.thermo.IsThermoContainer(item) or not item.isPressurized then
            continue
        end

        local substance = ix.thermo.GetStoredSubstance(item)
        if not substance or substance.phase ~= "Gas" then
            continue
        end

        local pressure = ix.thermo.GetCurrentPressure(item)
        local maxPressure = ix.thermo.GetMaxPressure(item)
        local depressureRate = math.max(tonumber(item.depressureRate) or 0, 0)

        -- v1 behavior chosen in planning: pressure safety vents, no detonation logic yet.
        local targetPressure = math.max(1, maxPressure)
        if pressure > targetPressure then
            pressure = targetPressure
        end

        if depressureRate > 0 and pressure > 1 then
            pressure = math.max(1, pressure - depressureRate * dt)
        end

        if pressure ~= ix.thermo.GetCurrentPressure(item) then
            item:SetData("pressure", pressure)
        end
    end
end

local previousSimTick = ix.thermo.SimTick
function ix.thermo.SimTick(dt, rawDelta)
    previousSimTick(dt, rawDelta)
    maybeVentPressurizedItems(dt)
end

function PLUGIN:InitializedPlugins()
    rebuildTickTimer()
end

function PLUGIN:Think()
    local interval = getTickInterval()
    if cachedInterval ~= interval then
        rebuildTickTimer()
    end
end
