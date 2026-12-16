if not SERVER then return end

ix.contplus = ix.contplus or {}

util.AddNetworkString("ixContplusLockerOpenMenu")
util.AddNetworkString("ixContplusLockerAction")
util.AddNetworkString("ixContplusLockerAssign")
util.AddNetworkString("ixContplusLockerSetPassword")
util.AddNetworkString("ixContplusLockerUnlockPassword")

local function getLockPlugin()
    return ix.plugin.Get("doorlocks") or ix.plugin.Get("locksystem")
        or ix.plugin.list["doorlocks"] or ix.plugin.list["locksystem"]
end

function ix.contplus.IsLockerAccessLocked(ent, activator)
    if not IsValid(ent) then return true end

    local plugin = getLockPlugin()
    if plugin and plugin.GetDoorLock then
        local lock = plugin:GetDoorLock(ent, plugin.lockTypes.DIGILOCK) or plugin:GetDoorLock(ent, plugin.lockTypes.DEADLOCK)
        if lock and lock.isLocked then
            local charID = activator and activator:GetCharacter() and activator:GetCharacter():GetID()
            ent.Sessions = ent.Sessions or {}
            if charID and ent.Sessions[charID] then
                return false
            end
            return true
        end
    end

    -- Equipment lockers: latched until password unlock or menu re-lock (not Helix per-character Sessions).
    if ent.GetLocked and ent:GetLocked() and ent.password and ent.password ~= "" then
        return true
    end

    return false
end

function ix.contplus.SetLockerPasswordLatched(ent, latched)
    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end

    ent.Sessions = {}
    ent:SetLocked(latched == true)

    local def = ix.contplus.GetLockerDefForEntity(ent)
    if def then
        ix.contplus.ApplyLidBodygroup(ent, def)
    end

    ix.contplus.RefreshLockerPasswordNW(ent)

    if ix.contplus.SaveLockers then
        ix.contplus.SaveLockers()
    end
end

function ix.contplus.ServerApplyContainerPlusPassword(ent, password, client)
    if not IsValid(ent) then return end

    local cls = ent:GetClass()
    if cls ~= "ix_contplus_container" and cls ~= "ix_contplus_locker" then return end

    password = isstring(password) and password or ""
    ent.Sessions = {}
    ent.PasswordAttempts = ent.PasswordAttempts or {}

    if cls == "ix_contplus_locker" then
        if password ~= "" then
            ent.password = password
            ix.contplus.SetLockerPasswordLatched(ent, true)
            if IsValid(client) and client.NotifyLocalized then
                client:NotifyLocalized("containerPassword", password)
            end
        else
            ent.password = nil
            ix.contplus.SetLockerPasswordLatched(ent, false)
            if IsValid(client) and client.NotifyLocalized then
                client:NotifyLocalized("containerPasswordRemove")
            end
        end

        local cp = ix.plugin.list and ix.plugin.list.containersplus
        if cp and cp.SaveContplusContainers then
            cp:SaveContplusContainers()
        end
        return
    end

    if password ~= "" then
        ent:SetLocked(true)
        ent.password = password
        if IsValid(client) and client.NotifyLocalized then
            client:NotifyLocalized("containerPassword", password)
        end
    else
        ent:SetLocked(false)
        ent.password = nil
        if IsValid(client) and client.NotifyLocalized then
            client:NotifyLocalized("containerPasswordRemove")
        end
    end

    local cp = ix.plugin.list and ix.plugin.list.containersplus
    if cp and cp.SaveContplusContainers then
        cp:SaveContplusContainers()
    end
end

function ix.contplus.TryLockerPasswordUnlock(ent, client, password)
    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return false end
    if not IsValid(client) or not client:GetCharacter() then return false end

    ent.PasswordAttempts = ent.PasswordAttempts or {}
    local steamID = client:SteamID()
    local attempts = ent.PasswordAttempts[steamID]

    if attempts and attempts >= 10 then
        client:NotifyLocalized("passwordAttemptLimit")
        return false
    end

    if ent:GetPos():DistToSqr(client:GetPos()) >= 16384 then
        return false
    end

    if not password or ent.password ~= password then
        ent.PasswordAttempts[steamID] = (attempts or 0) + 1
        client:NotifyLocalized("wrongPassword")
        return false
    end

    ent.PasswordAttempts[steamID] = nil
    ix.contplus.SetLockerPasswordLatched(ent, false)
    client:Notify("Unlocked")
    ix.contplus.SendLockerUIMenu(ent, client)
    return true
end

function ix.contplus.EnsureLockerInventories(ent, def, onReady)
    if not IsValid(ent) or not def then
        if onReady then onReady() end
        return
    end

    ent.ixDrawerInvIDs = ent.ixDrawerInvIDs or {}
    ent.ixCanisters = ent.ixCanisters or {}

    local pending = 0

    local function tryReady()
        if pending <= 0 and onReady then
            onReady()
        end
    end

    for drawerKey, drawerDef in pairs(def.drawers or {}) do
        if not ent.ixDrawerInvIDs[drawerKey] then
            pending = pending + 1
            local w, h = drawerDef.width or 4, drawerDef.height or 2
            local invType = string.format("contplus:locker:%s:%s:%dx%d", def.id, drawerKey, w, h)
            if not ix.item.inventoryTypes[invType] then
                ix.inventory.Register(invType, w, h)
            end

            ix.inventory.New(0, invType, function(inventory)
                if inventory then
                    inventory.vars.isBag = true
                    inventory.vars.isContainer = true
                    ent.ixDrawerInvIDs[drawerKey] = inventory:GetID()
                    if IsValid(ent) then
                        ix.contplus.ApplyDrawerBodygroup(ent, drawerKey, drawerDef)
                    end
                end
                pending = pending - 1
                tryReady()
            end)
        end
    end

    local anchorID = ent:GetID()
    if not anchorID or anchorID <= 0 then
        if not ent.ixLockInvID then
            local invType = "contplus:locker:anchor:1x1"
            if not ix.item.inventoryTypes[invType] then
                ix.inventory.Register(invType, 1, 1)
            end
            ix.inventory.New(0, invType, function(anchorInv)
                if anchorInv then
                    ent.ixLockInvID = anchorInv:GetID()
                    ent:SetID(ent.ixLockInvID)
                end
            end)
        end
    end

    tryReady()
end

function ix.contplus.SetupNewLockerEntity(ent, defId)
    if not IsValid(ent) or ent.ixLockerSettingUp then return end

    defId = defId or ent.ixLockerDefId or "hard_case_b"
    local def = ix.contplus.GetLockerDef(defId)
    if not def then return end

    ent.ixLockerSettingUp = true
    ent.ixLockerDefId = def.id

    if def.model and def.model ~= "" then
        ent:SetModel(def.model)
    end

    local invType = "contplus:locker:anchor:1x1"
    if not ix.item.inventoryTypes[invType] then
        ix.inventory.Register(invType, 1, 1)
    end

    ix.inventory.New(0, invType, function(inventory)
        if not IsValid(ent) then return end

        if inventory then
            ent:SetInventory(inventory)
        end

        ix.contplus.InitializeLockerEntity(ent, def.id, function()
            if not IsValid(ent) then return end
            if ix.contplus.SaveLockers then
                ix.contplus.SaveLockers()
            end
        end)
        ent.ixLockerSetupDone = true
        ent.ixLockerSettingUp = false
    end)
end

function ix.contplus.InitializeLockerEntity(ent, defId, onReady)
    local def = ix.contplus.GetLockerDef(defId)
    if not def then return end

    ent.ixLockerDefId = def.id
    ent:SetNWString("ixLockerDefId", def.id)
    ent.ixLockerAssignee = ent.ixLockerAssignee or def.defaultSuffix or "Unassigned"
    ent.ixPickupToggles = ent.ixPickupToggles or {}

    if def.pickupToggles then
        for toggleId, toggleDef in pairs(def.pickupToggles) do
            if ent.ixPickupToggles[toggleId] == nil then
                ent.ixPickupToggles[toggleId] = toggleDef.defaultDeployed == true
            end
        end
    end

    ix.contplus.EnsureLockerInventories(ent, def, onReady)
    ix.contplus.RefreshLockerDisplayName(ent)
    ent:SetNWString("ixContplusDesc", def.description or "")

    if ent.GetLockerState and ent:GetLockerState() == ix.contplus.LOCKER_STATE_ACCESS then
        ix.contplus.ApplyLidBodygroup(ent, def)
    end

    ix.contplus.ApplyAllLockerBodygroups(ent)
    ix.contplus.RefreshLockerLockNW(ent)
    ix.contplus.RefreshLockerPasswordNW(ent)
end

function ix.contplus.OnLockerUnlocked(ent, activator)
    if not IsValid(ent) then return end
    if ent:GetLockerState() == ix.contplus.LOCKER_STATE_ACCESS then
        ent:SetLockerState(ix.contplus.LOCKER_STATE_UNLATCHED)
        local def = ix.contplus.GetLockerDefForEntity(ent)
        ix.contplus.ApplyLidBodygroup(ent, def)
    end
end

function ix.contplus.SendLockerUIMenu(ent, ply)
    if not IsValid(ent) or not IsValid(ply) then return end

    ix.contplus.OnLockerUnlocked(ent, ply)
    ix.contplus.RefreshLockerLockNW(ent)

    net.Start("ixContplusLockerOpenMenu")
        net.WriteEntity(ent)
        net.WriteUInt(math.Clamp(ent:GetLockerState(), 0, 31), 8)
    net.Send(ply)
end

function ix.contplus.OpenLockerDrawer(ent, activator, drawerKey)
    local def = ix.contplus.GetLockerDefForEntity(ent)
    if not def or not def.drawers or not def.drawers[drawerKey] then return end

    local invID = ent.ixDrawerInvIDs and ent.ixDrawerInvIDs[drawerKey]
    local inventory = invID and ix.item.inventories[invID]
    if not inventory then return end

    local drawerDef = def.drawers[drawerKey]
    local label = drawerDef.label or drawerKey

    ix.storage.Open(activator, inventory, {
        name = ix.contplus.BuildLockerDisplayName(ent, def) .. " - " .. label,
        entity = ent,
        searchTime = ix.config.Get("containerOpenTime", 0.7),
        OnPlayerOpen = function()
            ent.ixDrawerSessions = ent.ixDrawerSessions or {}
            ent.ixDrawerSessions[drawerKey] = ent.ixDrawerSessions[drawerKey] or {}
            local charID = activator:GetCharacter() and activator:GetCharacter():GetID()
            if charID then
                ent.ixDrawerSessions[drawerKey][charID] = true
            end
            ix.contplus.ApplyDrawerBodygroup(ent, drawerKey, drawerDef)
        end,
        OnPlayerClose = function()
            ent.ixDrawerSessions = ent.ixDrawerSessions or {}
            if ent.ixDrawerSessions[drawerKey] then
                local charID = activator:GetCharacter() and activator:GetCharacter():GetID()
                if charID then
                    ent.ixDrawerSessions[drawerKey][charID] = nil
                end
            end
            ix.contplus.ApplyDrawerBodygroup(ent, drawerKey, drawerDef)
        end,
    })
end

function ix.contplus.HandleLockerAction(ent, activator, action, data)
    local def = ix.contplus.GetLockerDefForEntity(ent)
    if not def then return end

    data = data or {}

    if action == "remove_lid" then
        if ent:GetLockerState() ~= ix.contplus.LOCKER_STATE_UNLATCHED then return end
        ent:SetLockerState(ix.contplus.LOCKER_STATE_LID_REMOVED)
        ix.contplus.ApplyLidBodygroup(ent, def)

        local lk = getLockPlugin()
        if lk and lk.GetDoorLock and lk.SetLockState and lk.lockTypes then
            local types = {lk.lockTypes.DIGILOCK, lk.lockTypes.DEADLOCK}
            for _, lt in ipairs(types) do
                if lt then
                    local lock = lk:GetDoorLock(ent, lt)
                    if lock then
                        lk:SetLockState(lock.lockID, false)
                    end
                end
            end
        end

        activator:Notify("You removed the lid.")
    elseif action == "replace_lid" then
        ent:SetLockerState(ix.contplus.LOCKER_STATE_UNLATCHED)
        ix.contplus.ApplyLidBodygroup(ent, def)
        activator:Notify("You replaced the lid.")
    elseif action == "toggle_handles" then
        local toggleDef = def.pickupToggles and def.pickupToggles.handles
        if not toggleDef then return end
        local deployed = not ix.contplus.IsPickupToggleDeployed(ent, "handles", toggleDef)
        ix.contplus.SetPickupToggle(ent, "handles", deployed, toggleDef)
        activator:Notify(deployed and "Handles deployed." or "Handles stowed.")
    elseif action == "lock_locker" then
        if ent:GetLockerState() ~= ix.contplus.LOCKER_STATE_UNLATCHED then return end
        if not ent.password or ent.password == "" then return end
        if ent:GetLocked() then return end
        ix.contplus.SetLockerPasswordLatched(ent, true)
        activator:Notify("Locker locked.")
    elseif string.sub(action, 1, 5) == "open_" then
        local drawerKey = string.sub(action, 6)
        if def.drawers[drawerKey] then
            ix.contplus.OpenLockerDrawer(ent, activator, drawerKey)
        end
    elseif string.sub(action, 1, 9) == "canister_" then
        local parts = string.Explode("_", action)
        local slotId = parts[2]
        local op = parts[3]
        ix.contplus.HandleCanisterAction(ent, activator, def, slotId, op, tonumber(data.amount))
    end

    if ix.contplus.SaveLockers then
        ix.contplus.SaveLockers()
    end
end

function ix.contplus.HandleCanisterAction(ent, activator, def, slotId, op, amount)
    if not def.canisters or not def.canisters[slotId] then return end

    local slotDef = def.canisters[slotId]
    ent.ixCanisters = ent.ixCanisters or {}
    ent.ixCanisters[slotId] = ent.ixCanisters[slotId] or {rounds = 0, storedAmmoType = nil}

    local slotData = ent.ixCanisters[slotId]
    local char = activator:GetCharacter()
    if not char then return end
    local inv = char:GetInventory()
    if not inv then return end

    amount = math.max(math.floor(tonumber(amount) or 0), 0)

    if op == "load" and amount > 0 then
        local loaded = 0
        local targetType = slotData.storedAmmoType

        for _, item in pairs(inv:GetItems()) do
            if loaded >= amount then break end
            local itemDef = item.uniqueID and ix.item.list[item.uniqueID]
            if itemDef and ix.itemforge and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(itemDef) then
                local ammoType = ix.itemforge.GetAmmoType(item, itemDef)
                if ammoType and ammoType ~= "" then
                    if targetType and ix.contplus.NormalizeAmmoType(targetType) ~= ix.contplus.NormalizeAmmoType(ammoType) then
                        continue
                    end
                    if not ix.contplus.CanCanisterAcceptType(slotDef, ammoType) then
                        continue
                    end

                    local rounds = ix.itemforge.GetItemRoundCount(item, itemDef) or 0
                    if rounds <= 0 then continue end

                    local cap = ix.contplus.GetCanisterSlotCapacity(ent, def, slotId, slotDef)
                    local totalCap = ix.contplus.GetCanisterMaxTotal(def)
                    local roomSlot = cap - (slotData.rounds or 0)
                    local roomTotal = totalCap - ix.contplus.GetCanisterTotalRounds(ent) + (slotData.rounds or 0)
                    local room = math.min(roomSlot, roomTotal, amount - loaded, rounds)
                    if room <= 0 then continue end

                    slotData.storedAmmoType = slotData.storedAmmoType or ammoType
                    slotData.rounds = (slotData.rounds or 0) + room

                    if room >= rounds then
                        item:Remove()
                    elseif item.SetData then
                        item:SetData("rounds", rounds - room)
                    end

                    loaded = loaded + room
                end
            end
        end

        if loaded > 0 then
            activator:Notify(string.format("Loaded %d rounds into %s.", loaded, slotDef.label or slotId))
        else
            activator:Notify("No compatible ammo to load.")
        end
    elseif op == "unload" and amount > 0 then
        local avail = slotData.rounds or 0
        local take = math.min(avail, amount)
        if take <= 0 or not slotData.storedAmmoType then
            activator:Notify("Canister is empty.")
            return
        end

        if ix.itemforge and ix.itemforge.AddAmmoDenominationPlanToInventory then
            local defs = ix.itemforge.GetAmmoItemDefinitions(slotData.storedAmmoType)
            local plan = ix.itemforge.BuildAmmoDenominationPlan(defs, take)
            local added = ix.itemforge.AddAmmoDenominationPlanToInventory(inv, plan)
            if added then
                slotData.rounds = avail - take
                if slotData.rounds <= 0 then
                    slotData.rounds = 0
                    slotData.storedAmmoType = nil
                end
                activator:Notify(string.format("Unloaded %d rounds.", take))
            else
                activator:Notify("Not enough inventory space.")
            end
        end
    end
end

function ix.contplus.AssignLocker(ent, activator, suffix)
    local def = ix.contplus.GetLockerDefForEntity(ent)
    if not def then return end

    suffix = string.Trim(tostring(suffix or ""))
    if suffix == "" then
        suffix = def.defaultSuffix or "Unassigned"
    end

    ent.ixLockerAssignee = suffix
    ent.ixLockerFullNameOverride = nil
    ix.contplus.RefreshLockerDisplayName(ent)
    activator:Notify("Locker assigned to " .. suffix .. ".")
end

net.Receive("ixContplusLockerUnlockPassword", function(_, client)
    if (client.ixNextContainerPassword or 0) > RealTime() then return end

    local ent = net.ReadEntity()
    local password = net.ReadString()

    if IsValid(ent) and ent:GetClass() == "ix_contplus_locker" then
        ix.contplus.TryLockerPasswordUnlock(ent, client, password)
    end

    client.ixNextContainerPassword = RealTime() + 1
end)

net.Receive("ixContplusLockerSetPassword", function(_, client)
    local ent = net.ReadEntity()
    local password = net.ReadString()

    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end
    if ent:GetPos():Distance(client:GetPos()) > 128 then return end
    if ent:GetLockerState() ~= ix.contplus.LOCKER_STATE_UNLATCHED then return end
    if ix.contplus.LockerHasLocksystemLock(ent) then return end
    if ent:GetLocked() then
        client:Notify("Unlock the locker before changing its password.")
        return
    end

    ix.contplus.ServerApplyContainerPlusPassword(ent, password, client)
end)

net.Receive("ixContplusLockerAction", function(_, client)
    local ent = net.ReadEntity()
    local action = net.ReadString()
    local amount = net.ReadUInt(32)

    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end
    if ent:GetPos():Distance(client:GetPos()) > 128 then return end
    if ix.contplus.IsLockerAccessLocked(ent, client) then return end

    ix.contplus.HandleLockerAction(ent, client, action, {amount = amount})
end)

net.Receive("ixContplusLockerAssign", function(_, client)
    local ent = net.ReadEntity()
    local suffix = net.ReadString()

    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end
    if ent:GetPos():Distance(client:GetPos()) > 128 then return end
    if ix.contplus.IsLockerAccessLocked(ent, client) then return end
    if ent:GetLockerState() == ix.contplus.LOCKER_STATE_LID_REMOVED then return end

    ix.contplus.AssignLocker(ent, client, suffix)
    if ix.contplus.SaveLockers then
        ix.contplus.SaveLockers()
    end
end)

net.Receive("ixContplusLockerOpenMenu", function(_, client)
    local ent = net.ReadEntity()
    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end
    if ent:GetPos():Distance(client:GetPos()) > 128 then return end

    if ix.contplus.IsLockerAccessLocked(ent, client) then
        if ent.GetLocked and ent:GetLocked() and ent.password and ent.password ~= "" then
            net.Start("ixContainerPassword")
                net.WriteEntity(ent)
            net.Send(client)
        else
            local plugin = getLockPlugin()
            if plugin and plugin.OpenLockMenu then
                local lock = plugin:GetDoorLock(ent, plugin.lockTypes.DIGILOCK) or plugin:GetDoorLock(ent, plugin.lockTypes.DEADLOCK)
                if lock then
                    plugin:OpenLockMenu(client, ent, lock, lock.type == plugin.lockTypes.DEADLOCK)
                end
            end
        end
        return
    end

    ix.contplus.SendLockerUIMenu(ent, client)
end)

hook.Add("InitPostEntity", "ContainersPlusLockerLockNW", function()
    timer.Simple(1, function()
        if ix.shuttingDown then return end
        for _, ent in ipairs(ents.FindByClass("ix_contplus_locker")) do
            ix.contplus.RefreshLockerLockNW(ent)
            ix.contplus.RefreshLockerPasswordNW(ent)
        end
    end)
end)

-- Override Helix container password handler so lockers unlock globally (SetLocked false) instead of session-only.
timer.Simple(0, function()
    net.Receive("ixContainerPassword", function(_, client)
        if (client.ixNextContainerPassword or 0) > RealTime() then
            return
        end

        local entity = net.ReadEntity()
        local password = net.ReadString()

        if IsValid(entity) and entity:GetClass() == "ix_contplus_locker" then
            ix.contplus.TryLockerPasswordUnlock(entity, client, password)
            client.ixNextContainerPassword = RealTime() + 1
            return
        end

        if not IsValid(entity) then
            client.ixNextContainerPassword = RealTime() + 1
            return
        end

        entity.PasswordAttempts = entity.PasswordAttempts or {}
        local steamID = client:SteamID()
        local attempts = entity.PasswordAttempts[steamID]

        if attempts and attempts >= 10 then
            client:NotifyLocalized("passwordAttemptLimit")
            client.ixNextContainerPassword = RealTime() + 1
            return
        end

        if entity:GetPos():DistToSqr(client:GetPos()) < 16384 and password then
            if entity.password and entity.password == password then
                if entity.OpenInventory then
                    entity:OpenInventory(client)
                end
            else
                entity.PasswordAttempts[steamID] = attempts and attempts + 1 or 1
                client:NotifyLocalized("wrongPassword")
            end
        end

        client.ixNextContainerPassword = RealTime() + 1
    end)
end)

local function refreshLockerDrawersForInventory(inv)
    if not inv or not inv.GetID or not inv.GetItems then return end
    local invID = inv:GetID()
    for _, ent in ipairs(ents.FindByClass("ix_contplus_locker")) do
        if not IsValid(ent) or not ent.ixDrawerInvIDs then continue end
        local def = ix.contplus.GetLockerDefForEntity(ent)
        if not def then continue end
        for drawerKey, drawerInvID in pairs(ent.ixDrawerInvIDs) do
            if drawerInvID == invID then
                ix.contplus.ApplyDrawerBodygroup(ent, drawerKey, def.drawers[drawerKey])
            end
        end
    end
end

local function refreshLockerDrawersFromHookArgs(...)
    for i = 1, select("#", ...) do
        local arg = select(i, ...)
        if istable(arg) and arg.GetID and arg.GetItems then
            refreshLockerDrawersForInventory(arg)
        end
    end
end

hook.Add("InventoryItemAdded", "ContainersPlusLockerDrawerBG", refreshLockerDrawersFromHookArgs)
hook.Add("InventoryItemRemoved", "ContainersPlusLockerDrawerBG", refreshLockerDrawersFromHookArgs)

hook.Add("LocksystemLockStateChanged", "ContainersPlusLockerUnlock", function(lockID, isLocked)
    local plugin = getLockPlugin()
    if not plugin then return end

    for _, ent in ipairs(ents.FindByClass("ix_contplus_locker")) do
        if not IsValid(ent) then continue end
        local lock = plugin:GetDoorLock(ent, plugin.lockTypes.DIGILOCK) or plugin:GetDoorLock(ent, plugin.lockTypes.DEADLOCK)
        if lock and lock.lockID == lockID then
            local def = ix.contplus.GetLockerDefForEntity(ent)
            if def then
                ix.contplus.ApplyLidBodygroup(ent, def)
            end
            ix.contplus.RefreshLockerLockNW(ent)
            if isLocked ~= true then
                ix.contplus.OnLockerUnlocked(ent)
            end
        end
    end
end)
