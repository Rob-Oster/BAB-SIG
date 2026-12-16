if not SERVER then
    return
end

function PLUGIN:OnThermoConsumed(client, item, substance, litersConsumed, action)
    if not IsValid(client) or not substance then
        return
    end

    if action ~= "drink" and action ~= "eat" then
        return
    end

    ix.thermo.ApplySubstanceConsumeNeeds(client, substance, litersConsumed)
end
