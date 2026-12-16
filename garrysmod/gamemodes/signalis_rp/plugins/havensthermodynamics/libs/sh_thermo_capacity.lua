-- Loaded via IncludeDir before item files (Helix loads items before sh_plugin.lua).
ix.thermo = ix.thermo or {}

function ix.thermo.LitersForMassKg(substanceID, kilograms)
    local kg = math.max(tonumber(kilograms) or 0, 0)
    if kg <= 0 then
        return 0
    end

    local substance = ix.thermo.GetSubstance and ix.thermo.GetSubstance(substanceID) or nil
    local wpl = tonumber(substance and substance.weightPerLiter) or 0
    if wpl <= 0 then
        return kg
    end

    return kg / wpl
end
