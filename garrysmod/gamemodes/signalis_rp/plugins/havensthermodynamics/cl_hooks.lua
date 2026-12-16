if not CLIENT then
    return
end

function PLUGIN:PopulateItemTooltip(tooltip, item)
    if not ix.thermo.IsThermoContainer(item) then
        return
    end

    if ix.syringe and ix.syringe.RegisterSubstances then
        ix.syringe.RegisterSubstances()
    end

    local substance = ix.thermo.GetStoredSubstance(item)
    local volume = ix.thermo.GetCurrentVolume(item)
    local capacity = ix.thermo.GetCapacityLiters(item)
    local pressure = ix.thermo.GetCurrentPressure(item)
    local rawStored = item.GetData and item:GetData("currentlyStored", nil) or nil

    local substanceLabel = "Nothing"

    if volume > 0 then
        substanceLabel = (substance and substance.name)
            or (isstring(rawStored) and rawStored ~= "" and rawStored)
            or "Unknown"
    end
    local fillText = string.format("%s / %s", ix.thermo.FormatVolume(volume), ix.thermo.FormatVolume(capacity))

    local rowSubstance = tooltip:AddRowAfter("description", "thermoSubstance")
    rowSubstance:SetText("Stored: " .. substanceLabel)
    rowSubstance:SetExpensiveShadow(1, color_black)
    rowSubstance:SizeToContents()

    local rowVolume = tooltip:AddRowAfter("thermoSubstance", "thermoVolume")
    rowVolume:SetText("Volume: " .. fillText)
    rowVolume:SetExpensiveShadow(1, color_black)
    rowVolume:SizeToContents()

    if item.isPressurized then
        local rowPressure = tooltip:AddRowAfter("thermoVolume", "thermoPressure")
        rowPressure:SetText("Pressure: " .. ix.thermo.FormatPressure(pressure))
        rowPressure:SetExpensiveShadow(1, color_black)
        rowPressure:SizeToContents()
    end

    local consume = ix.thermo.ResolveThermoConsume and ix.thermo.ResolveThermoConsume(item) or nil
    if consume then
        local anchor = item.isPressurized and "thermoPressure" or "thermoVolume"
        local pretty = string.upper(consume.action:sub(1, 1)) .. consume.action:sub(2)
        local rowConsume = tooltip:AddRowAfter(anchor, "thermoConsume")
        rowConsume:SetText(string.format("%s: %s / use", pretty, ix.thermo.FormatVolume(consume.consumeRate)))
        rowConsume:SetExpensiveShadow(1, color_black)
        rowConsume:SizeToContents()
    end
end
