ix.thermo = ix.thermo or {}

-- Needs values are defined per 200 ml (0.2 L) consumed when hunger/thirst is enabled.
ix.thermo.NEEDS_REF_LITERS = 0.2

ix.thermo.SUBSTANCE_NEEDS_PRESETS = {
    purified = {
        addHunger = 0,
        addThirst = -30,
        addHealth = 3,
        addStamina = 25,
    },
    plain_water = {
        addHunger = 0,
        addThirst = -25,
        addHealth = 0,
        addStamina = -20,
    },
    dirty = {
        addHunger = 0,
        addThirst = -20,
        addHealth = -1,
        addStamina = 5,
    },
    distilled = {
        addHunger = 3,
        addThirst = -30,
        addHealth = 0,
        addStamina = 0,
    },
    sewage = {
        addHunger = 15,
        addThirst = -20,
        addHealth = -5,
        addStamina = -100,
    },
    toxic_sludge = {
        addHunger = 15,
        addThirst = -20,
        addHealth = -20,
        addStamina = -300,
    },
    milk = {
        addHunger = -15,
        addThirst = -30,
        addHealth = 6,
        addStamina = 25,
    },
}

function ix.thermo.NormalizeThermoNeeds(raw)
    if not istable(raw) then
        return nil
    end

    return {
        referenceLiters = math.max(tonumber(raw.referenceLiters) or ix.thermo.NEEDS_REF_LITERS, 0.001),
        addHunger = tonumber(raw.addHunger) or 0,
        addThirst = tonumber(raw.addThirst) or 0,
        addHealth = tonumber(raw.addHealth) or 0,
        addStamina = tonumber(raw.addStamina) or 0,
    }
end

function ix.thermo.IsNeedsSystemEnabled()
    return ix.config.Get("hungerThirstSystemEnabled", true) == true
end

function ix.thermo.ApplySubstanceConsumeNeeds(client, substance, litersConsumed)
    if not SERVER or not IsValid(client) or not substance then
        return
    end

    if not ix.thermo.IsNeedsSystemEnabled() then
        return
    end

    local needs = substance.thermoNeeds
    if not needs then
        return
    end

    local liters = math.max(tonumber(litersConsumed) or 0, 0)
    if liters <= 0 then
        return
    end

    local scale = liters / needs.referenceLiters
    if scale <= 0 then
        return
    end

    local hunger = (needs.addHunger or 0) * scale
    local thirst = (needs.addThirst or 0) * scale
    local stamina = (needs.addStamina or 0) * scale
    local health = (needs.addHealth or 0) * scale

    if client.AddHunger then
        client:AddHunger(hunger)
    end

    if client.AddThirst then
        client:AddThirst(thirst)
    end

    if client.RestoreStamina and stamina ~= 0 then
        client:RestoreStamina(stamina)
    end

    if health ~= 0 and client.Health and client.SetHealth and client.GetMaxHealth then
        client:SetHealth(math.Clamp(client:Health() + health, 0, client:GetMaxHealth()))
    end
end
