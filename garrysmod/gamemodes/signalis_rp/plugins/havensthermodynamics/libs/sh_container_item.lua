ix.thermo = ix.thermo or {}

local CONSUME_ACTION_ORDER = {"drink", "eat", "inhale"}

local CONSUME_ACTION_UI = {
    drink = {name = "Drink", icon = "icon16/cup.png"},
    eat = {name = "Eat", icon = "icon16/cake.png"},
    inhale = {name = "Inhale", icon = "icon16/weather_clouds.png"},
}

local LEGACY_CONSUME_FUNCTIONS = {
    Drink = true,
    drink = true,
    Eat = true,
    eat = true,
    Consume = true,
}

local function verbForAction(action)
    if action == "drink" then
        return "drink"
    end
    if action == "eat" then
        return "eat"
    end
    if action == "inhale" then
        return "inhale"
    end
    return "use"
end

local function runThermoConsume(item)
    local data = item.GetThermoConsumeData and item:GetThermoConsumeData()
        or ix.thermo.ResolveThermoConsume(item)

    if not data then
        return false
    end

    local state = {
        currentlyStored = data.substance.id,
        currentVolume = data.volume - data.consumeAmount,
        pressure = ix.thermo.GetCurrentPressure(item),
    }

    local ok
    if item.SetFluidState then
        ok = item:SetFluidState(state)
    else
        ok = ix.thermo.ApplyFluidState(item, state)
    end

    if ok == false then
        return false
    end

    local actor = item.player
    if IsValid(actor) then
        if data.action == "drink" and ix.thermo.EmitDrinkSound then
            ix.thermo.EmitDrinkSound(actor, {
                item = item,
                substance = data.substance,
            })
        end

        local verb = verbForAction(data.action)
        actor:Notify(string.format("You %s %.4f L of %s.", verb, data.consumeAmount, data.substance.name))
    end

    hook.Run("OnThermoConsumed", actor, item, data.substance, data.consumeAmount, data.action)
    return false
end

local function makeThermoConsumeFunction(action)
    local ui = CONSUME_ACTION_UI[action] or {name = "Consume", icon = "icon16/cup.png"}

    return {
        name = ui.name,
        icon = ui.icon,
        OnRun = runThermoConsume,
        OnCanRun = function(item)
            local data = item.GetThermoConsumeData and item:GetThermoConsumeData()
                or ix.thermo.ResolveThermoConsume(item)

            return data ~= nil and data.action == action
        end,
    }
end

function ix.thermo.SuppressLegacyConsumeFunctions(def)
    if not def then
        return
    end

    def.functions = def.functions or {}

    for key in pairs(LEGACY_CONSUME_FUNCTIONS) do
        def.functions[key] = {
            OnCanRun = function()
                return false
            end,
            OnRun = function()
                return false
            end,
        }
    end
end

function ix.thermo.ApplyThermoConsumeFunctions(def)
    if not def then
        return
    end

    def.functions = def.functions or {}
    ix.thermo.SuppressLegacyConsumeFunctions(def)

    for _, action in ipairs(CONSUME_ACTION_ORDER) do
        def.functions["thermo_" .. action] = makeThermoConsumeFunction(action)
    end
end

function ix.thermo.ResolveItemDef(item)
    if not item then
        return nil
    end

    if item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID] then
        return ix.item.list[item.uniqueID]
    end

    return item
end

function ix.thermo.IsThermoContainer(item)
    if not item then
        return false
    end

    local def = ix.thermo.ResolveItemDef(item)
    local capacity = tonumber(def.fluidCapacity)

    if not capacity or capacity <= 0 then
        return false
    end

    if def.isThermoContainer == true then
        return true
    end

    if def.base == "base_thermo_container" then
        return true
    end

    return false
end

function ix.thermo.ApplyContainerDefaults(def)
    if def.canStore == nil then
        def.canStore = {"Liquid", "Gas", "Granule", "Volatile"}
    end

    if def.currentlyStored == nil and def.currentVolume == nil then
        def.currentVolume = 0
    end

    if def.isPressurized == nil then
        def.isPressurized = false
    end

    if def.maxPressure == nil then
        def.maxPressure = 1
    end

    if def.depressureRate == nil then
        def.depressureRate = 0.05
    end

    if def.canThermoConsume == nil then
        def.canThermoConsume = false
    end

    if def.canPourOut == nil then
        def.canPourOut = true
    end

    if def.thermoDefaultFullOnPrivilegedSpawn == nil then
        def.thermoDefaultFullOnPrivilegedSpawn = false
    end

    if def.thermoDefaultFullOnCraft == nil then
        def.thermoDefaultFullOnCraft = false
    end
end

ix.thermo.CONTAINER_FUNCTIONS = {
    combine = {
        OnCanRun = function(target, data)
            local dragged = data and data[1] and ix.item.instances[data[1]]
            return ix.thermo.CanPourThermoIntoTarget(dragged, target)
        end,
        OnRun = function(target, data)
            if CLIENT then
                return false
            end

            local dragged = data and data[1] and ix.item.instances[data[1]]
            if not dragged then
                return false
            end

            local ok, moved = ix.thermo.PourThermoIntoTarget(dragged, target)
            if ok and moved and moved > 0 then
                local ply = target.player
                if IsValid(ply) then
                    local sid = ix.thermo.GetStoredSubstanceID(target)
                    local sub = sid and ix.thermo.GetSubstance(sid)
                    local nm = sub and sub.name or "liquid"
                    ply:Notify(string.format("You poured %.2f L of %s.", moved, nm))
                end
            end

            return false
        end,
    },
    PourOut = {
        name = "Pour Out",
        icon = "icon16/arrow_down.png",
        tip = "Empty all fluid from this container.",
        OnCanRun = function(item)
            return ix.thermo.ItemCanPourOut(item) and ix.thermo.GetCurrentVolume(item) > 0
        end,
        OnClick = function(item)
            if CLIENT then
                local inst = item
                if not inst or not inst.id then
                    return true
                end

                Derma_Query(
                    "Are you sure you want to empty this container?",
                    "Pour Out",
                    "Yes", function()
                        net.Start("ixThermoPourOut")
                            net.WriteUInt(inst.id, 32)
                        net.SendToServer()
                    end,
                    "No"
                )

                return false
            end
        end,
        OnRun = function(item)
            if CLIENT then
                return false
            end

            return ix.thermo.PourOutContainer(item)
        end,
    },
}

function ix.thermo.ApplyContainerBehavior(def)
    if not def then
        return false
    end

    if def.isThermoContainer ~= true and def.base ~= "base_thermo_container" then
        return false
    end

    local capacity = tonumber(def.fluidCapacity)
    if not capacity or capacity <= 0 then
        if not def._thermoBehaviorApplied then
            ErrorNoHalt(string.format(
                "[Thermodynamics] Item '%s' has isThermoContainer but no fluidCapacity; thermo behavior skipped.\n",
                tostring(def.uniqueID or def.name or "?")
            ))
        end
        return false
    end

    ix.thermo.ApplyThermoConsumeFunctions(def)

    if def._thermoBehaviorApplied then
        return true
    end

    def._thermoBehaviorApplied = true
    def.isThermoContainer = true

    ix.thermo.ApplyContainerDefaults(def)

    def.functions = def.functions or {}
    for name, entry in pairs(ix.thermo.CONTAINER_FUNCTIONS) do
        if not def.functions[name] then
            def.functions[name] = entry
        end
    end

    def.GetFluidCapacity = function(item)
        return ix.thermo.GetCapacityLiters(item)
    end

    def.GetCurrentFluidVolume = function(item)
        return ix.thermo.GetCurrentVolume(item)
    end

    def.GetCurrentFluidSubstance = function(item)
        return ix.thermo.GetStoredSubstance(item)
    end

    def.GetThermoConsumeData = function(item)
        return ix.thermo.ResolveThermoConsume(item)
    end

    def.GetWeight = function(item)
        return ix.thermo.GetContainerWeight(item)
    end

    if SERVER then
        def.SetFluidState = function(item, state, options)
            return ix.thermo.ApplyFluidState(item, state, options)
        end
    end

    if CLIENT then
        local previousPaintOver = def.PaintOver
        def.PaintOver = function(panel, item, width, height)
            if previousPaintOver then
                previousPaintOver(panel, item, width, height)
            end

            ix.thermo.PaintFillBar(item, width, height)
        end
    end

    return true
end

function ix.thermo.RegisterContainerItems()
    if not ix.item or not ix.item.list then
        return
    end

    for _, def in pairs(ix.item.list) do
        if def.isThermoContainer == true or def.base == "base_thermo_container" then
            ix.thermo.ApplyContainerBehavior(def)
        end
    end
end

timer.Simple(0, function()
    if ix.thermo.RegisterContainerItems then
        ix.thermo.RegisterContainerItems()
    end
end)
