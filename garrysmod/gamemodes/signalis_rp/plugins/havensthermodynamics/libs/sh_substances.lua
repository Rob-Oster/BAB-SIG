ix.thermo = ix.thermo or {}
ix.thermo.substances = ix.thermo.substances or {}
ix.thermo.substancesByPhase = ix.thermo.substancesByPhase or {
    Liquid = {},
    Gas = {},
    Granule = {},
    Volatile = {},
}

local VALID_PHASES = {
    Liquid = true,
    Gas = true,
    Granule = true,
    Volatile = true,
}

local function normalizeID(id)
    return string.lower(string.Trim(tostring(id or "")))
end

local function ensurePhaseBucket(phase)
    ix.thermo.substancesByPhase[phase] = ix.thermo.substancesByPhase[phase] or {}
    return ix.thermo.substancesByPhase[phase]
end

function ix.thermo.RegisterSubstance(id, data)
    local substanceID = normalizeID(id)
    if substanceID == "" or not istable(data) then
        return false, "invalid"
    end

    local phase = data.phase
    if not VALID_PHASES[phase] then
        return false, "invalidPhase"
    end

    local entry = table.Copy(data)
    entry.id = substanceID
    entry.name = entry.name or id
    entry.phase = phase
    entry.weightPerLiter = tonumber(entry.weightPerLiter) or 0

    -- Reserved future fields (temperature/expansion simulation is not active yet).
    entry.boilingPointK = tonumber(entry.boilingPointK) or nil
    entry.vaporPressureAt298K = tonumber(entry.vaporPressureAt298K) or nil
    entry.thermalExpansion = tonumber(entry.thermalExpansion) or nil

    -- Player-facing actions this substance supports (e.g. drink, eat, inhale). Containers gate via ITEM.allowedActions.
    if istable(entry.actions) then
        local normalized = {}
        for _, act in ipairs(entry.actions) do
            local a = string.lower(string.Trim(tostring(act)))
            if a ~= "" then
                normalized[#normalized + 1] = a
            end
        end
        entry.actions = normalized
    else
        entry.actions = nil
    end

    entry.consumeRate = tonumber(entry.consumeRate) or nil
    entry.consumeType = entry.consumeType and string.lower(string.Trim(tostring(entry.consumeType))) or nil
    entry.canThermoConsume = (entry.canThermoConsume == true)
    entry.drinkSound = entry.drinkSound and string.Trim(tostring(entry.drinkSound)) or nil
    if entry.drinkSoundVolume ~= nil then
        entry.drinkSoundVolume = tonumber(entry.drinkSoundVolume)
        if entry.drinkSoundVolume and entry.drinkSoundVolume > 0 and entry.drinkSoundVolume <= 1 then
            entry.drinkSoundVolume = entry.drinkSoundVolume * 100
        end
    else
        entry.drinkSoundVolume = nil
    end
    if entry.drinkSoundRadius ~= nil then
        entry.drinkSoundRadius = tonumber(entry.drinkSoundRadius)
        if entry.drinkSoundRadius and entry.drinkSoundRadius <= 0 then
            entry.drinkSoundRadius = nil
        end
    else
        entry.drinkSoundRadius = nil
    end
    entry.thermoNeeds = ix.thermo.NormalizeThermoNeeds and ix.thermo.NormalizeThermoNeeds(entry.thermoNeeds) or nil

    if istable(entry.tags) then
        local normalizedTags = {}

        for _, tag in ipairs(entry.tags) do
            local token = string.lower(string.Trim(tostring(tag)))

            if token != "" then
                normalizedTags[#normalizedTags + 1] = token
            end
        end

        entry.tags = (#normalizedTags > 0) and normalizedTags or nil
    else
        entry.tags = nil
    end

    local existing = ix.thermo.substances[substanceID]
    if existing and ix.thermo.substancesByPhase[existing.phase] then
        ix.thermo.substancesByPhase[existing.phase][substanceID] = nil
    end

    ix.thermo.substances[substanceID] = entry
    ensurePhaseBucket(phase)[substanceID] = true

    return true
end

function ix.thermo.GetSubstance(id)
    local substanceID = normalizeID(id)
    if substanceID == "" then
        return nil
    end

    return ix.thermo.substances[substanceID]
end

function ix.thermo.HasSubstanceTag(substanceID, tag)
    local substance = ix.thermo.GetSubstance(substanceID)
    local want = string.lower(string.Trim(tostring(tag or "")))

    if want == "" or not substance or not istable(substance.tags) then
        return false
    end

    for _, entry in ipairs(substance.tags) do
        if entry == want then
            return true
        end
    end

    return false
end

function ix.thermo.GetSubstancesByPhase(phase)
    local bucket = ix.thermo.substancesByPhase[phase]
    if not bucket then
        return {}
    end

    local out = {}
    for id in pairs(bucket) do
        out[#out + 1] = ix.thermo.substances[id]
    end
    table.sort(out, function(a, b)
        return a.id < b.id
    end)

    return out
end

local defaults = {
    steam = {
        name = "Steam",
        phase = "Gas",
        weightPerLiter = 0.0006,
        color = Color(220, 220, 220),
        boilingPointK = 373.15,
        vaporPressureAt298K = nil,
        thermalExpansion = 0.003,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    blood = {
        name = "Blood",
        phase = "Liquid",
        weightPerLiter = 1.06,
        color = Color(160, 20, 20),
        canThermoConsume = false,
    },
    oxidant = {
        name = "Oxidant",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(70, 120, 220),
        canThermoConsume = false,
    },
    misc_fluid = {
        name = "Miscellaneous Fluid",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(180, 180, 120),
        canThermoConsume = false,
    },
    medicine = {
        name = "Medicine",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(120, 220, 160),
        canThermoConsume = false,
    },
    rice = {
        name = "Rice",
        phase = "Granule",
        weightPerLiter = 0.85,
        color = Color(240, 235, 210),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        actions = {"eat"},
        canThermoConsume = true,
        consumeType = "eat",
        consumeRate = 0.08,
        thermoNeeds = {
            addHunger = -35,
            addThirst = 35,
            addHealth = 0,
            addStamina = 0,
        },
    },
    corn = {
        name = "Corn",
        phase = "Granule",
        weightPerLiter = 0.72,
        color = Color(255, 220, 80),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        actions = {"eat"},
        canThermoConsume = true,
        consumeType = "eat",
        consumeRate = 0.10,
        thermoNeeds = {
            addHunger = -30,
            addThirst = 1,
            addHealth = 1,
            addStamina = 1,
        },
    },
    water = {
        name = "Potable Water",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(70, 130, 220),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.25,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.plain_water,
    },
    purified_water = {
        name = "Purified Water",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(120, 190, 255),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.25,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.purified,
    },
    distilled_water = {
        name = "Distilled Water",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(175, 215, 255),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.25,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.distilled,
    },
    dirty_water = {
        name = "Dirty Water",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(95, 82, 58),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.25,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.dirty,
    },
    sewage = {
        name = "Sewage",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(72, 62, 42),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.sewage,
    },
    toxic_sludge = {
        name = "Toxic Sludge",
        phase = "Liquid",
        weightPerLiter = 1.08,
        color = Color(85, 125, 38),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.15,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.toxic_sludge,
    },
    beer = {
        name = "Beer",
        phase = "Liquid",
        weightPerLiter = 1.01,
        color = Color(205, 155, 55),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.03,
        thermalExpansion = 0.00075,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = -8,
            addThirst = -12,
            addHealth = 0,
            addStamina = -1,
        },
    },
    vodka = {
        name = "Vodka",
        phase = "Liquid",
        weightPerLiter = 0.95,
        color = Color(235, 245, 255),
        boilingPointK = 351.0,
        vaporPressureAt298K = 0.02,
        thermalExpansion = 0.0011,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.04,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = -5,
            addThirst = -1,
            addHealth = 3,
            addStamina = -5,
        },
    },
    moonshine = {
        name = "Moonshine",
        phase = "Liquid",
        weightPerLiter = 0.94,
        color = Color(245, 235, 200),
        boilingPointK = 351.0,
        vaporPressureAt298K = 0.02,
        thermalExpansion = 0.0011,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.04,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = -10,
            addThirst = -3,
            addHealth = 5,
            addStamina = 0,
        },
    },
    ethanol = {
        name = "Ethanol",
        phase = "Liquid",
        weightPerLiter = 0.789,
        color = Color(240, 248, 255),
        boilingPointK = 351.5,
        vaporPressureAt298K = 0.058,
        thermalExpansion = 0.0011,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = -4,
            addThirst = -2,
            addHealth = -2,
            addStamina = -8,
        },
    },
    methanol = {
        name = "Methanol",
        phase = "Liquid",
        weightPerLiter = 0.792,
        color = Color(235, 245, 255),
        boilingPointK = 337.8,
        vaporPressureAt298K = 0.13,
        thermalExpansion = 0.0012,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = 5,
            addThirst = 8,
            addHealth = -25,
            addStamina = -30,
        },
    },
    hardcider = {
        name = "Hard Cider",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(200, 110, 35),
        boilingPointK = 351.0,
        vaporPressureAt298K = 0.04,
        thermalExpansion = 0.00085,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.18,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = -25,
            addThirst = -25,
            addHealth = 1,
            addStamina = -6,
        },
    },
    cider = {
        name = "Cider",
        phase = "Liquid",
        weightPerLiter = 1.03,
        color = Color(215, 140, 50),
        boilingPointK = 351.0,
        vaporPressureAt298K = 0.04,
        thermalExpansion = 0.00085,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.18,
        drinkSound = "food_gin_1.wav",
        thermoNeeds = {
            addHunger = -12,
            addThirst = -15,
            addHealth = 1,
            addStamina = 5,
        },
    },
    tea = {
        name = "Tea",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(140, 95, 45),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        thermoNeeds = {
            addHunger = 0,
            addThirst = -28,
            addHealth = 2,
            addStamina = 15,
        },
    },
    coffee = {
        name = "Coffee",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(56, 31, 0),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        thermoNeeds = {
            addHunger = 0,
            addThirst = -22,
            addHealth = 2,
            addStamina = 45,
        },
    },
    milk = {
        name = "Milk",
        phase = "Liquid",
        weightPerLiter = 1.0,
        color = Color(245, 245, 235),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.22,
        thermoNeeds = ix.thermo.SUBSTANCE_NEEDS_PRESETS.milk,
    },
    propane = {
        name = "Propane",
        phase = "Gas",
        weightPerLiter = 0.493,
        color = Color(185, 200, 220),
        boilingPointK = 231.1,
        vaporPressureAt298K = 8.4,
        thermalExpansion = 0.0016,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    gunpowder = {
        name = "Smokeless Powder",
        phase = "Granule",
        weightPerLiter = 0.95,
        color = Color(35, 32, 30),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        canThermoConsume = false,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    gasoline = {
        name = "Gasoline",
        phase = "Liquid",
        weightPerLiter = 0.745,
        color = Color(255, 180, 50),
        boilingPointK = 371.0,
        vaporPressureAt298K = 0.6,
        thermalExpansion = 0.00095,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    diesel = {
        name = "Diesel",
        phase = "Liquid",
        weightPerLiter = 0.84,
        color = Color(165, 150, 80),
        boilingPointK = 453.0,
        vaporPressureAt298K = 0.01,
        thermalExpansion = 0.00083,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    kerosene = {
        name = "Kerosene",
        phase = "Liquid",
        weightPerLiter = 0.81,
        color = Color(230, 210, 140),
        boilingPointK = 490.0,
        vaporPressureAt298K = 0.01,
        thermalExpansion = 0.00095,
        canThermoConsume = false,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    napalm = {
        name = "Napalm",
        phase = "Liquid",
        weightPerLiter = 0.92,
        color = Color(255, 120, 40),
        boilingPointK = 390.0,
        vaporPressureAt298K = 0.08,
        thermalExpansion = 0.0009,
        canThermoConsume = false,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    motoroil = {
        name = "Motor Oil",
        phase = "Liquid",
        weightPerLiter = 0.88,
        color = Color(80, 60, 35),
        boilingPointK = 620.0,
        vaporPressureAt298K = 0.0001,
        thermalExpansion = 0.0007,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    cookingoil = {
        name = "Cooking Oil",
        phase = "Liquid",
        weightPerLiter = 0.92,
        color = Color(235, 190, 85),
        boilingPointK = 573.0,
        vaporPressureAt298K = 0.0001,
        thermalExpansion = 0.00072,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        thermoNeeds = {
            addHunger = -5,
            addThirst = 8,
            addHealth = 0,
            addStamina = -10,
        },
    },
    silica_powder = {
        name = "Silica Powder",
        phase = "Granule",
        weightPerLiter = 1.1,
        color = Color(235, 238, 242),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        canThermoConsume = false,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 0,
            addStamina = 0,
        },
    },
    salt = {
        name = "Salt",
        phase = "Granule",
        weightPerLiter = 1.2,
        color = Color(235, 235, 235),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        actions = {"eat"},
        canThermoConsume = true,
        consumeType = "eat",
        consumeRate = 0.01,
        thermoNeeds = {
            addHunger = -1,
            addThirst = 15,
            addHealth = -1,
            addStamina = 0,
        },
    },
    blackpepper = {
        name = "Black Pepper",
        phase = "Granule",
        weightPerLiter = 0.54,
        color = Color(45, 45, 45),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        actions = {"eat"},
        canThermoConsume = true,
        consumeType = "eat",
        consumeRate = 0.005,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 3,
            addHealth = 0,
            addStamina = 5,
        },
    },
    flour = {
        name = "Flour",
        phase = "Granule",
        weightPerLiter = 0.53,
        color = Color(250, 245, 235),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        actions = {"eat"},
        canThermoConsume = true,
        consumeType = "eat",
        consumeRate = 0.06,
        thermoNeeds = {
            addHunger = -5,
            addThirst = 5,
            addHealth = -3,
            addStamina = 0,
        },
    },
    canolaoil = {
        name = "Canola Oil",
        phase = "Liquid",
        weightPerLiter = 0.92,
        color = Color(230, 200, 70),
        boilingPointK = 573.0,
        vaporPressureAt298K = 0.0001,
        thermalExpansion = 0.00072,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        thermoNeeds = {
            addHunger = -5,
            addThirst = 8,
            addHealth = 0,
            addStamina = -10,
        },
    },
    oliveoil = {
        name = "Olive Oil",
        phase = "Liquid",
        weightPerLiter = 0.92,
        color = Color(210, 175, 55),
        boilingPointK = 573.0,
        vaporPressureAt298K = 0.0001,
        thermalExpansion = 0.00072,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        thermoNeeds = {
            addHunger = -5,
            addThirst = 8,
            addHealth = 0,
            addStamina = -8,
        },
    },
    ammonia = {
        name = "Ammonia",
        phase = "Gas",
        tags = {"base", "precursor"},
        weightPerLiter = 0.0007,
        color = Color(200, 230, 210),
        boilingPointK = 239.8,
        vaporPressureAt298K = 10.0,
        thermalExpansion = 0.004,
        actions = {"inhale"},
        canThermoConsume = true,
        consumeType = "inhale",
        consumeRate = 0.05,
        thermoNeeds = {
            addHunger = 5,
            addThirst = 5,
            addHealth = -25,
            addStamina = -20,
        },
    },
    acetone = {
        name = "Acetone",
        phase = "Volatile",
        tags = {"precursor", "solvent"},
        weightPerLiter = 0.79,
        color = Color(220, 235, 245),
        boilingPointK = 329.2,
        vaporPressureAt298K = 0.24,
        thermalExpansion = 0.0014,
        actions = {"drink", "inhale"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        thermoNeeds = {
            addHunger = 8,
            addThirst = 12,
            addHealth = -20,
            addStamina = -25,
        },
    },
    sodium_carbonate = {
        name = "Sodium Carbonate Solution",
        phase = "Liquid",
        tags = {"base"},
        weightPerLiter = 1.53,
        color = Color(245, 245, 240),
        boilingPointK = nil,
        vaporPressureAt298K = nil,
        thermalExpansion = nil,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "eat",
        consumeRate = 0.02,
        thermoNeeds = {
            addHunger = 3,
            addThirst = 10,
            addHealth = -8,
            addStamina = -5,
        },
    },
	coal = {
		name = "Coal",
		phase = "Granule",
		weightPerLiter = 0.75,
		color = Color(28, 28, 32),
		boilingPointK = nil,
		vaporPressureAt298K = nil,
		thermalExpansion = nil,
	},
	charcoal = {
		name = "Charcoal",
		phase = "Granule",
		weightPerLiter = 0.42,
		color = Color(190, 190, 195),
		boilingPointK = nil,
		vaporPressureAt298K = nil,
		thermalExpansion = nil,
	},
	carbon = {
		name = "Carbon",
		phase = "Granule",
		weightPerLiter = 0.48,
		color = Color(18, 18, 20),
		boilingPointK = nil,
		vaporPressureAt298K = nil,
		thermalExpansion = nil,
	},
	thermite = {
		name = "Thermite",
		phase = "Granule",
		weightPerLiter = 1.75,
		color = Color(125, 58, 42),
		boilingPointK = nil,
		vaporPressureAt298K = nil,
		thermalExpansion = nil,
		canThermoConsume = false,
		thermoNeeds = {
			addHunger = 0,
			addThirst = 0,
			addHealth = 0,
			addStamina = 0,
		},
	},
	phosphorus = {
		name = "Phosphorus",
		phase = "Volatile",
		weightPerLiter = 1.82,
		color = Color(248, 252, 205),
		boilingPointK = 553.0,
		vaporPressureAt298K = 0.0001,
		thermalExpansion = nil,
		canThermoConsume = false,
		thermoNeeds = {
			addHunger = 0,
			addThirst = 0,
			addHealth = 0,
			addStamina = 0,
		},
	},
	sulfur = {
		name = "Sulfur",
		phase = "Volatile",
		weightPerLiter = 2.07,
		color = Color(255, 220, 50),
		boilingPointK = 717.8,
		vaporPressureAt298K = 0.0001,
		thermalExpansion = nil,
		canThermoConsume = false,
	},
	potassium_nitrate = {
		name = "Potassium Nitrate",
		phase = "Volatile",
		weightPerLiter = 2.11,
		color = Color(245, 245, 240),
		canThermoConsume = false,
	},
	sodium = {
		name = "Sodium",
		phase = "Volatile",
		weightPerLiter = 0.97,
		color = Color(210, 215, 225),
		canThermoConsume = false,
	},
	potassium = {
		name = "Potassium",
		phase = "Volatile",
		weightPerLiter = 0.86,
		color = Color(205, 210, 220),
		canThermoConsume = false,
	},
	nitroglycerin = {
		name = "Nitroglycerin",
		phase = "Volatile",
		weightPerLiter = 1.60,
		color = Color(255, 248, 210),
		boilingPointK = 463.0,
		vaporPressureAt298K = 0.0002,
		canThermoConsume = false,
	},
	chlorine = {
		name = "Chlorine",
		phase = "Volatile",
		weightPerLiter = 0.0032,
		color = Color(170, 230, 150),
		boilingPointK = 239.1,
		vaporPressureAt298K = 4.8,
		actions = {"inhale"},
		canThermoConsume = true,
		consumeType = "inhale",
		consumeRate = 0.03,
		thermoNeeds = {
			addHunger = 10,
			addThirst = 10,
			addHealth = -45,
			addStamina = -40,
		},
	},
	adenosine = {
		name = "Adenosine",
		phase = "Volatile",
		weightPerLiter = 1.05,
		color = Color(245, 245, 250),
		canThermoConsume = false,
	},
	adrenaline = {
		name = "Adrenaline",
		phase = "Volatile",
		weightPerLiter = 1.05,
		color = Color(235, 240, 255),
		canThermoConsume = false,
	},
	morphine = {
		name = "Morphine",
		phase = "Volatile",
		weightPerLiter = 1.02,
		color = Color(240, 235, 250),
		canThermoConsume = false,
	},
	ketamine = {
		name = "Ketamine",
		phase = "Volatile",
		weightPerLiter = 1.02,
		color = Color(245, 240, 255),
		canThermoConsume = false,
	},
	fentanyl = {
		name = "Fentanyl",
		phase = "Volatile",
		weightPerLiter = 1.02,
		color = Color(250, 245, 255),
		canThermoConsume = false,
	},
	propofol = {
		name = "Propofol",
		phase = "Volatile",
		weightPerLiter = 0.96,
		color = Color(255, 255, 240),
		canThermoConsume = false,
	},
	toluene = {
		name = "Toluene",
		phase = "Volatile",
		tags = {"precursor", "solvent"},
		weightPerLiter = 0.867,
		color = Color(215, 225, 235),
		boilingPointK = 383.8,
		vaporPressureAt298K = 0.029,
		actions = {"inhale"},
		canThermoConsume = true,
		consumeType = "inhale",
		consumeRate = 0.04,
		thermoNeeds = {
			addHunger = 5,
			addThirst = 5,
			addHealth = -18,
			addStamina = -22,
		},
	},
	sulfuric_acid = {
		name = "Sulfuric Acid",
		phase = "Volatile",
		tags = {"acid"},
		weightPerLiter = 1.84,
		color = Color(240, 245, 220),
		canThermoConsume = false,
	},
	hydrochloric_acid = {
		name = "Hydrochloric Acid",
		phase = "Volatile",
		tags = {"acid"},
		weightPerLiter = 1.18,
		color = Color(230, 245, 235),
		canThermoConsume = false,
	},
	hydrofluoric_acid = {
		name = "Hydrofluoric Acid",
		phase = "Volatile",
		tags = {"acid"},
		weightPerLiter = 1.15,
		color = Color(235, 250, 245),
		canThermoConsume = false,
	},
	lye = {
		name = "Lye",
		phase = "Volatile",
		tags = {"base"},
		weightPerLiter = 1.35,
		color = Color(245, 250, 250),
		canThermoConsume = false,
	},
	ammonium_nitrate = {
		name = "Ammonium Nitrate",
		phase = "Volatile",
		tags = {"precursor", "oxidizer"},
		weightPerLiter = 1.725,
		color = Color(248, 248, 245),
		canThermoConsume = false,
	},
	hydrogen_peroxide = {
		name = "Hydrogen Peroxide",
		phase = "Volatile",
		tags = {"precursor", "oxidizer"},
		weightPerLiter = 1.11,
		color = Color(245, 252, 255),
		boilingPointK = 423.0,
		vaporPressureAt298K = 0.003,
		canThermoConsume = false,
	},
	salicylic_acid = {
		name = "Salicylic Acid",
		phase = "Volatile",
		tags = {"acid", "precursor"},
		weightPerLiter = 1.44,
		color = Color(250, 248, 240),
		canThermoConsume = false,
	},
    oxygen = {
        name = "Oxygen",
        phase = "Gas",
        weightPerLiter = 0.0013,
        color = Color(180, 210, 255),
        boilingPointK = 90.2,
        vaporPressureAt298K = nil,
        thermalExpansion = 0.003,
        actions = {"inhale"},
        canThermoConsume = true,
        consumeType = "inhale",
        consumeRate = 0.10,
        thermoNeeds = {
            addHunger = 0,
            addThirst = 0,
            addHealth = 1,
            addStamina = 35,
        },
    },
    phosgene = {
        name = "Phosgene Gas",
        phase = "Gas",
        weightPerLiter = 0.0041,
        color = Color(200, 220, 160),
        boilingPointK = 280.7,
        vaporPressureAt298K = 1.7,
        thermalExpansion = 0.003,
        actions = {"inhale"},
        canThermoConsume = true,
        consumeType = "inhale",
        consumeRate = 0.03,
        thermoNeeds = {
            addHunger = 15,
            addThirst = 15,
            addHealth = -70,
            addStamina = -50,
        },
    },
    sarin = {
        name = "Sarin Gas",
        phase = "Gas",
        weightPerLiter = 0.0069,
        color = Color(210, 210, 180),
        boilingPointK = 431.0,
        vaporPressureAt298K = 0.002,
        thermalExpansion = 0.003,
        actions = {"inhale"},
        canThermoConsume = true,
        consumeType = "inhale",
        consumeRate = 0.02,
        thermoNeeds = {
            addHunger = 20,
            addThirst = 20,
            addHealth = -120,
            addStamina = -60,
        },
    },
    antifreeze = {
        name = "Antifreeze",
        phase = "Liquid",
        weightPerLiter = 1.11,
        color = Color(80, 200, 120),
        boilingPointK = 470.0,
        vaporPressureAt298K = 0.0001,
        thermalExpansion = 0.0006,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.05,
        thermoNeeds = {
            addHunger = 10,
            addThirst = 15,
            addHealth = -35,
            addStamina = -20,
        },
    },
	coffee_sugar = {
        name = "Coffee with Sugar",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(72, 42, 8),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        drinkSound = "food_drink1.wav",
        thermoNeeds = {
            addHunger = -6,
            addThirst = -24,
            addHealth = 2,
            addStamina = 40,
        },
    },
    coffee_cream = {
        name = "Coffee with Cream",
        phase = "Liquid",
        weightPerLiter = 1.03,
        color = Color(95, 68, 38),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        drinkSound = "food_drink1.wav",
        thermoNeeds = {
            addHunger = -10,
            addThirst = -30,
            addHealth = 5,
            addStamina = 35,
        },
    },
    coffee_cream_sugar = {
        name = "Coffee with Cream and Sugar",
        phase = "Liquid",
        weightPerLiter = 1.04,
        color = Color(88, 58, 28),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        drinkSound = "food_drink1.wav",
        thermoNeeds = {
            addHunger = -14,
            addThirst = -32,
            addHealth = 5,
            addStamina = 38,
        },
    },
    tea_sugar = {
        name = "Tea with Sugar",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(155, 105, 50),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
        canThermoConsume = true,
		drinkSound = "food_drink1.wav",
        consumeType = "drink",
        consumeRate = 0.20,
        thermoNeeds = {
            addHunger = -6,
            addThirst = -30,
            addHealth = 2,
            addStamina = 18,
        },
    },
    tea_cream = {
        name = "Tea with Cream",
        phase = "Liquid",
        weightPerLiter = 1.03,
        color = Color(175, 140, 95),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
		drinkSound = "food_drink1.wav",
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        thermoNeeds = {
            addHunger = -10,
            addThirst = -32,
            addHealth = 4,
            addStamina = 20,
        },
    },
    tea_cream_sugar = {
        name = "Tea with Cream and Sugar",
        phase = "Liquid",
        weightPerLiter = 1.04,
        color = Color(165, 125, 75),
        boilingPointK = 373.15,
        vaporPressureAt298K = 0.0313,
        thermalExpansion = 0.00021,
        actions = {"drink"},
		drinkSound = "food_drink1.wav",
        canThermoConsume = true,
        consumeType = "drink",
        consumeRate = 0.20,
        thermoNeeds = {
            addHunger = -12,
            addThirst = -34,
            addHealth = 4,
            addStamina = 22,
        },
    },
    -- Reagent catalog (chemistry / medical bottles)
    epinephrine = {
        name = "Epinephrine",
        phase = "Liquid",
        weightPerLiter = 1.03,
        color = Color(245, 248, 255),
        canThermoConsume = false,
    },
    amoxicillin = {
        name = "Amoxicillin",
        phase = "Liquid",
        weightPerLiter = 1.05,
        color = Color(248, 252, 255),
        canThermoConsume = false,
    },
    saline = {
        name = "Saline",
        phase = "Liquid",
        weightPerLiter = 1.005,
        color = Color(240, 248, 255),
        canThermoConsume = false,
    },
    acetic_anhydride = {
        name = "Acetic Anhydride",
        phase = "Volatile",
        tags = {"acid", "precursor"},
        weightPerLiter = 1.08,
        color = Color(245, 245, 235),
        canThermoConsume = false,
    },
    sodium_bicarbonate = {
        name = "Sodium Bicarbonate",
        phase = "Granule",
        tags = {"base"},
        weightPerLiter = 1.20,
        color = Color(248, 248, 245),
        canThermoConsume = false,
    },
    chloroform = {
        name = "Chloroform",
        phase = "Volatile",
        tags = {"precursor", "solvent"},
        weightPerLiter = 1.49,
        color = Color(235, 245, 240),
        canThermoConsume = false,
    },
    phenylacetic_acid = {
        name = "Phenylacetic Acid",
        phase = "Granule",
        tags = {"acid", "precursor"},
        weightPerLiter = 1.09,
        color = Color(248, 245, 235),
        canThermoConsume = false,
    },
    nitric_acid = {
        name = "Nitric Acid",
        phase = "Volatile",
        tags = {"acid", "oxidizer"},
        weightPerLiter = 1.51,
        color = Color(255, 250, 230),
        canThermoConsume = false,
    },
    cellulose_pulp = {
        name = "Cellulose Pulp",
        phase = "Granule",
        weightPerLiter = 0.45,
        color = Color(245, 240, 225),
        canThermoConsume = false,
    },
    aluminum_powder = {
        name = "Aluminum Powder",
        phase = "Granule",
        weightPerLiter = 2.70,
        color = Color(210, 215, 220),
        canThermoConsume = false,
    },
    iron_oxide = {
        name = "Iron Oxide",
        phase = "Granule",
        weightPerLiter = 5.24,
        color = Color(120, 45, 30),
        canThermoConsume = false,
    },
    morphine_sulfate = {
        name = "Morphine Sulfate",
        phase = "Liquid",
        weightPerLiter = 1.04,
        color = Color(240, 235, 250),
        canThermoConsume = false,
    },
    naloxone = {
        name = "Naloxone",
        phase = "Gas",
        weightPerLiter = 0.0012,
        color = Color(245, 250, 255),
        canThermoConsume = false,
    },
    tranexamic_acid = {
        name = "Tranexamic Acid",
        phase = "Liquid",
        weightPerLiter = 1.03,
        color = Color(248, 248, 252),
        canThermoConsume = false,
    },
    atropine_sulfate = {
        name = "Atropine Sulfate",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(250, 245, 255),
        canThermoConsume = false,
    },
    trinitrotoluene = {
        name = "Trinitrotoluene",
        phase = "Granule",
        weightPerLiter = 1.65,
        color = Color(210, 185, 120),
        canThermoConsume = false,
    },
    chemical_waste = {
        name = "Chemical Waste",
        phase = "Liquid",
        weightPerLiter = 1.08,
        color = Color(70, 85, 55),
        canThermoConsume = false,
    },
    nitrocellulose = {
        name = "Nitrocellulose",
        phase = "Granule",
        weightPerLiter = 0.75,
        color = Color(248, 242, 220),
        canThermoConsume = false,
    },
    propylene = {
        name = "Propylene",
        phase = "Gas",
        weightPerLiter = 0.0019,
        color = Color(220, 235, 245),
        canThermoConsume = false,
    },
    phenol = {
        name = "Phenol",
        phase = "Volatile",
        tags = {"acid", "precursor"},
        weightPerLiter = 1.07,
        color = Color(245, 240, 230),
        canThermoConsume = false,
    },
    catechol = {
        name = "Catechol",
        phase = "Volatile",
        tags = {"precursor"},
        weightPerLiter = 1.34,
        color = Color(235, 220, 200),
        canThermoConsume = false,
    },
    chloroacetic_acid = {
        name = "Chloroacetic Acid",
        phase = "Volatile",
        tags = {"acid", "precursor"},
        weightPerLiter = 1.58,
        color = Color(245, 250, 245),
        canThermoConsume = false,
    },
    methylamine = {
        name = "Methylamine",
        phase = "Gas",
        tags = {"base", "precursor"},
        weightPerLiter = 0.0007,
        color = Color(230, 245, 240),
        canThermoConsume = false,
    },
    o_chlorobenzonitrile = {
        name = "o-Chlorobenzonitrile",
        phase = "Volatile",
        tags = {"precursor"},
        weightPerLiter = 1.19,
        color = Color(235, 240, 245),
        canThermoConsume = false,
    },
    cyclopentyl_bromide = {
        name = "Cyclopentyl Bromide",
        phase = "Volatile",
        tags = {"precursor"},
        weightPerLiter = 1.53,
        color = Color(240, 245, 250),
        canThermoConsume = false,
    },
    ketamine_hydrochloride = {
        name = "Ketamine Hydrochloride",
        phase = "Liquid",
        weightPerLiter = 1.05,
        color = Color(245, 240, 255),
        canThermoConsume = false,
    },
    phenyl_2_propanone = {
        name = "Phenyl-2-Propanone",
        phase = "Volatile",
        tags = {"precursor"},
        weightPerLiter = 1.01,
        color = Color(245, 240, 230),
        canThermoConsume = false,
    },
    lithium_aluminum_hydride = {
        name = "Lithium Aluminum Hydride",
        phase = "Granule",
        tags = {"precursor"},
        weightPerLiter = 0.92,
        color = Color(235, 235, 240),
        canThermoConsume = false,
    },
    piperonyl_methyl_ketone = {
        name = "Piperonyl Methyl Ketone",
        phase = "Volatile",
        tags = {"precursor"},
        weightPerLiter = 1.18,
        color = Color(245, 235, 220),
        canThermoConsume = false,
    },
    lysergic_acid = {
        name = "Lysergic Acid",
        phase = "Granule",
        tags = {"precursor"},
        weightPerLiter = 1.10,
        color = Color(240, 235, 250),
        canThermoConsume = false,
    },
    diethylamine = {
        name = "Diethylamine",
        phase = "Volatile",
        tags = {"base", "precursor"},
        weightPerLiter = 0.71,
        color = Color(235, 245, 250),
        canThermoConsume = false,
    },
    phosphorus_oxychloride = {
        name = "Phosphorus Oxychloride",
        phase = "Volatile",
        tags = {"acid", "precursor"},
        weightPerLiter = 1.67,
        color = Color(245, 250, 240),
        canThermoConsume = false,
    },
    ergometrine = {
        name = "Ergometrine",
        phase = "Liquid",
        weightPerLiter = 1.03,
        color = Color(245, 240, 250),
        canThermoConsume = false,
    },
    potassium_hydroxide = {
        name = "Potassium Hydroxide",
        phase = "Volatile",
        tags = {"base"},
        weightPerLiter = 1.45,
        color = Color(245, 250, 250),
        canThermoConsume = false,
    },
    lsd = {
        name = "LSD",
        phase = "Liquid",
        weightPerLiter = 1.02,
        color = Color(240, 235, 255),
        canThermoConsume = false,
    },
    sulfur_powder = {
        name = "Sulfur Powder",
        phase = "Granule",
        weightPerLiter = 1.35,
        color = Color(255, 230, 60),
        canThermoConsume = false,
    },
    black_powder = {
        name = "Black Powder",
        phase = "Granule",
        weightPerLiter = 0.85,
        color = Color(45, 42, 38),
        canThermoConsume = false,
    },
}

for id, data in pairs(defaults) do
    ix.thermo.RegisterSubstance(id, data)
end
