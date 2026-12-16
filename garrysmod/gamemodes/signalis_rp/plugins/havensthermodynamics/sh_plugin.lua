PLUGIN.name = "Haven's Thermodynamics"
PLUGIN.author = "Amara + Codex"
PLUGIN.description = "Shared fluid, pressure, and container thermodynamics framework."

ix.thermo = ix.thermo or {}

ix.lang.AddTable("english", {
    optThermoImperial = "Use imperial thermodynamics units",
    optThermoImperialHelp = "Show pressure in PSI and volume in US gallons instead of atm/L.",
    optThermoAlwaysTransferAll = "Always transfer all fluids",
    optThermoAlwaysTransferAllHelp = "When enabled, dragging fluid containers together pours everything without asking how much to transfer.",
})

ix.config.Add("thermoTickInterval", 5, "Seconds between thermodynamics simulation ticks.", nil, {
    data = {min = 0.25, max = 300},
    category = "Thermodynamics"
})

ix.config.Add("thermoTickParity", true, "Scale simulation rates by elapsed time between ticks.", nil, {
    category = "Thermodynamics"
})

ix.config.Add("thermoPressureDetonations", true, "Allow pressure rupture and detonation events.", nil, {
    category = "Thermodynamics"
})

ix.thermo.PRIVILEGED_CONTEXTS = {
    spawnmenu = true,
    contfill = true,
    contrandomfill = true,
    chargiveitem = true,
    itemforge_browser = true,
}

-- Helix uses `spawnmenuspawnitem` by default; custom item tabs may use another net name — append here.
ix.thermo.extraSpawnMenuReceivers = ix.thermo.extraSpawnMenuReceivers or {}

function ix.thermo.IsPrivilegedContext(context)
    return context ~= nil and ix.thermo.PRIVILEGED_CONTEXTS[context] == true
end

function ix.thermo.LitersToGallons(liters)
    return (tonumber(liters) or 0) * 0.2641720524
end

function ix.thermo.AtmToPSI(atm)
    return (tonumber(atm) or 0) * 14.6959
end

function ix.thermo.UseImperial(client)
    if not CLIENT then
        return false
    end

    return ix.option.Get("thermoImperial", false)
end

function ix.thermo.FormatVolume(liters, forceImperial)
    local value = tonumber(liters) or 0
    local useImperial = forceImperial or ix.thermo.UseImperial()

    if useImperial then
        return string.format("%.2f gal", ix.thermo.LitersToGallons(value))
    end

    if value > 0 and value < 0.1 then
        return string.format("%.0f ml", value * 1000)
    end

    return string.format("%.2f L", value)
end

function ix.thermo.FormatPressure(atm, forceImperial)
    local value = tonumber(atm) or 0
    local useImperial = forceImperial or ix.thermo.UseImperial()

    if useImperial then
        return string.format("%.2f PSI", ix.thermo.AtmToPSI(value))
    end

    return string.format("%.2f atm", value)
end

if CLIENT then
    ix.option.Add("thermoImperial", ix.type.bool, false, {
        category = "Thermodynamics",
        description = "optThermoImperialHelp"
    })

    ix.option.Add("thermoAlwaysTransferAll", ix.type.bool, false, {
        category = "accessibility",
        description = "optThermoAlwaysTransferAllHelp"
    })
end

function ix.thermo.GetPourTransferLimits(sourceItem, targetItem)
    if not ix.thermo.CanPourThermoIntoTarget(sourceItem, targetItem) then
        return nil
    end

    local vFrom = ix.thermo.GetCurrentVolume(sourceItem)
    local vTo = ix.thermo.GetCurrentVolume(targetItem)
    local capTo = ix.thermo.GetCapacityLiters(targetItem)
    local maxLiters = math.min(vFrom, math.max(capTo - vTo, 0))

    if maxLiters <= 1e-9 then
        return nil
    end

    return maxLiters
end

ix.util.Include("libs/sh_item_properties.lua")
ix.util.Include("libs/sh_substance_needs.lua")
ix.util.Include("libs/sh_substances.lua")
ix.util.Include("libs/sh_drink_sound.lua")
ix.util.Include("libs/sh_container_item.lua")
ix.util.Include("sh_itemmeta.lua")
ix.util.Include("cl_hooks.lua")
ix.util.Include("sv_spawncontext.lua")
ix.util.Include("sv_pourout.lua")
ix.util.Include("sv_needs.lua")
ix.util.Include("sv_plugin.lua")
ix.util.Include("sh_thermo_fill_cmd.lua", "shared")

function ix.thermo.InstallPourTransferPrompt()
    if ix.thermo._pourTransferInstalled then
        return
    end

    ix.thermo._pourTransferInstalled = true

    if SERVER and ix.thermo.PourThermoIntoTarget and not ix.thermo._pourTransferPourWrapped then
        ix.thermo._pourTransferPourWrapped = true

        local oldPour = ix.thermo.PourThermoIntoTarget

        function ix.thermo.PourThermoIntoTarget(fromItem, toItem, options)
            options = options or {}
            local maxLiters = tonumber(options.maxLiters)

            if not maxLiters or maxLiters <= 0 then
                return oldPour(fromItem, toItem, options)
            end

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
            local fullPour = math.min(vFrom, space)
            local pour = math.min(fullPour, maxLiters)

            if pour <= 1e-9 then
                return false, nil, "none"
            end

            if pour >= fullPour - 1e-9 then
                local passthrough = table.Copy(options)
                passthrough.maxLiters = nil

                return oldPour(fromItem, toItem, passthrough)
            end

            local pFrom = ix.thermo.GetCurrentPressure(fromItem)
            local pTo = ix.thermo.GetCurrentPressure(toItem)
            local newVTo = vTo + pour
            local newPTo = (vTo <= 1e-9) and pFrom or ((pTo * vTo + pFrom * pour) / newVTo)
            local newVFrom = vFrom - pour

            local recvF = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(fromItem) or nil
            local recvT = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(toItem) or nil
            local recv = (ix.itemforge and ix.itemforge.MergeInventoryReceivers and ix.itemforge.MergeInventoryReceivers(recvF, recvT)) or recvF or recvT
            local applyOpts = {receivers = recv}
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
    end

    local combine = ix.thermo.CONTAINER_FUNCTIONS and ix.thermo.CONTAINER_FUNCTIONS.combine

    if combine and not combine._ixThermoPourPromptPatched then
        combine._ixThermoPourPromptPatched = true

        combine.OnRun = function(target, data)
            if CLIENT then
                return false
            end

            local dragged = data and data[1] and ix.item.instances[data[1]]

            if not dragged then
                return false
            end

            local options
            local pourLiters = tonumber(data and data.pourLiters)

            if pourLiters and pourLiters > 0 then
                options = {maxLiters = pourLiters}
            end

            local ok, moved = ix.thermo.PourThermoIntoTarget(dragged, target, options)

            if ok and moved and moved > 0 then
                local ply = target.player

                if IsValid(ply) then
                    local sid = ix.thermo.GetStoredSubstanceID(target)
                    local sub = sid and ix.thermo.GetSubstance(sid)
                    local nm = sub and sub.name or "liquid"
                    ply:Notify(string.format("You poured %s of %s.", ix.thermo.FormatVolume(moved), nm))
                end
            end

            return false
        end
    end

    if CLIENT then
        local function performPourCombine(targetItem, sourceItem, pourLiters)
            local inventoryID = targetItem.invID

            if not inventoryID then
                return
            end

            targetItem.player = LocalPlayer()

            if targetItem.functions.combine and targetItem.functions.combine.sound then
                surface.PlaySound(targetItem.functions.combine.sound)
            end

            net.Start("ixInventoryAction")
                net.WriteString("combine")
                net.WriteUInt(targetItem.id, 32)
                net.WriteUInt(inventoryID, 32)
                net.WriteTable({
                    sourceItem.id,
                    pourLiters = pourLiters,
                })
            net.SendToServer()

            targetItem.player = nil
        end

        function ix.thermo.OpenPourTransferPrompt(targetItem, sourceItem)
            local maxLiters = ix.thermo.GetPourTransferLimits(sourceItem, targetItem)

            if not maxLiters then
                return
            end

            local substanceID = ix.thermo.GetStoredSubstanceID(sourceItem)
            local subDef = substanceID and ix.thermo.GetSubstance(substanceID)
            local label = subDef and subDef.name or "liquid"
            local defaultLiters = (maxLiters < 0.01) and string.format("%.4f", maxLiters) or string.format("%.2f", maxLiters)

            Derma_StringRequest(
                "Transfer Fluid",
                string.format("How many liters of %s to transfer?\n(Max: %s)", label, ix.thermo.FormatVolume(maxLiters)),
                defaultLiters,
                function(str)
                    local liters = tonumber(str)

                    if not liters or liters <= 0 or liters > maxLiters + 1e-6 then
                        if IsValid(LocalPlayer()) then
                            LocalPlayer():Notify(string.format("Enter an amount between 0 and %s.", ix.thermo.FormatVolume(maxLiters)))
                        end

                        return
                    end

                    performPourCombine(targetItem, sourceItem, liters)
                end,
                nil,
                "Confirm",
                "Cancel"
            )
        end

        hook.Add("InitializedPlugins", "ixThermoPourTransferOnDrop", function()
            local PANEL = vgui.GetControlTable("ixItemIcon")

            if not PANEL or PANEL._ixThermoPourOnDropPatched then
                return
            end

            PANEL._ixThermoPourOnDropPatched = true

            local oldOnDrop = PANEL.OnDrop

            function PANEL:OnDrop(bDragging, inventoryPanel, inventory, gridX, gridY)
                local item = self.itemTable

                if item and bDragging and IsValid(inventoryPanel) and inventoryPanel.combineItem then
                    local combineItem = inventoryPanel.combineItem

                    if ix.thermo.CanPourThermoIntoTarget(item, combineItem) and not ix.option.Get("thermoAlwaysTransferAll", false) then
                        ix.thermo.OpenPourTransferPrompt(combineItem, item)
                        return
                    end
                end

                return oldOnDrop(self, bDragging, inventoryPanel, inventory, gridX, gridY)
            end
        end)
    end
end

ix.thermo.InstallPourTransferPrompt()

function PLUGIN:InitializedPlugins()
    if ix.thermo.RegisterContainerItems then
        ix.thermo.RegisterContainerItems()
    end

    -- Re-apply spawn wrappers after other plugins' InitializedPlugins (e.g. item forge replacing CharGiveItem).
    if SERVER and ix.thermo.InstallSpawnContextWrappers then
        timer.Simple(0, ix.thermo.InstallSpawnContextWrappers)
    end
end

function PLUGIN:OnItemRegistered(uniqueID, ITEM)
    if ix.thermo.ApplyContainerBehavior and ITEM then
        ix.thermo.ApplyContainerBehavior(ITEM)
    end
end
