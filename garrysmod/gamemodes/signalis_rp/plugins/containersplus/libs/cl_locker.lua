if not CLIENT then return end

ix.contplus = ix.contplus or {}

local function sendAction(ent, action, amount)
    net.Start("ixContplusLockerAction")
        net.WriteEntity(ent)
        net.WriteString(action)
        net.WriteUInt(amount or 0, 32)
    net.SendToServer()
end

local function openAssignMenu(ent)
    if not ix.locks or not ix.locks.CreateMenuFrame then return end

    local def = ix.contplus.GetLockerDefForEntity(ent)
    local defaultName = LocalPlayer():GetCharacter() and LocalPlayer():GetCharacter():GetName() or ""
    local suffix = ix.contplus.GetAssigneeSuffix(ent, def) or defaultName

    local frame = ix.locks.CreateMenuFrame("Assign Locker", ent)
    frame:SetSize(600, math.ceil(180 * 1.4))
    if frame.PositionFromEntity then
        frame:PositionFromEntity()
    end

    local entry = ix.locks.CreateMenuEntry(frame.contentArea, "Assignee name")
    entry:SetText(suffix ~= "Unassigned" and suffix or defaultName)

    ix.locks.BindSubmit(frame, function()
        local text = string.Trim(entry:GetText() or "")
        net.Start("ixContplusLockerAssign")
            net.WriteEntity(ent)
            net.WriteString(text)
        net.SendToServer()
        frame:Close()
    end)

    local closeBtn = ix.locks.CreateMenuButton(frame.buttonArea, "Close", function()
        frame:Close()
    end, "primary")
    closeBtn:Dock(LEFT)
    closeBtn:DockMargin(0, 0, 0, 0)
    function closeBtn:PerformLayout()
        self:SetWide(math.floor(self:GetParent():GetWide() * 0.5))
    end

    local submit = ix.locks.CreateMenuButton(frame.buttonArea, "Submit", function()
        local text = string.Trim(entry:GetText() or "")
        net.Start("ixContplusLockerAssign")
            net.WriteEntity(ent)
            net.WriteString(text)
        net.SendToServer()
        frame:Close()
    end, "primary")
    submit:Dock(FILL)
    submit:DockMargin(0, 0, 0, 0)
end

local function lockerMenuCanSetPassword(ent)
    if not IsValid(ent) then return false end
    if ent:GetLockerState() ~= ix.contplus.LOCKER_STATE_UNLATCHED then return false end
    if ix.contplus.LockerHasLocksystemLock and ix.contplus.LockerHasLocksystemLock(ent) then return false end
    return not ent:GetLocked()
end

local function lockerMenuCanRelock(ent)
    if not IsValid(ent) then return false end
    if ent:GetLockerState() ~= ix.contplus.LOCKER_STATE_UNLATCHED then return false end
    if ix.contplus.LockerHasLocksystemLock and ix.contplus.LockerHasLocksystemLock(ent) then return false end
    if ent:GetLocked() then return false end
    return ix.contplus.LockerHasContainerPassword and ix.contplus.LockerHasContainerPassword(ent)
end

local function openLockerSetPasswordDialog(ent)
    Derma_StringRequest(L("containerPasswordWrite"), "", "", function(text)
        net.Start("ixContplusLockerSetPassword")
            net.WriteEntity(ent)
            net.WriteString(text or "")
        net.SendToServer()
    end)
end

local function openCanisterMenu(ent, slotId, slotDef, slotData)
    if not ix.locks or not ix.locks.CreateMenuFrame then return end

    slotData = slotData or {rounds = 0, storedAmmoType = nil}
    local frame = ix.locks.CreateMenuFrame(slotDef.label or slotId, ent)

    local info = vgui.Create("DLabel", frame.contentArea)
    info:Dock(TOP)
    info:DockMargin(12, 8, 12, 4)
    info:SetFont("ixSmallFont")
    info:SetTextColor(color_white)
    info:SetText(string.format("Stored: %d rounds%s", slotData.rounds or 0,
        slotData.storedAmmoType and (" (" .. slotData.storedAmmoType .. ")") or ""))
    info:SizeToContents()

    local entry = ix.locks.CreateMenuEntry(frame.contentArea, "Amount")
    entry:SetText("50")

    local loadBtn = ix.locks.CreateMenuButton(frame.contentArea, "Load From Inventory", function()
        sendAction(ent, "canister_" .. slotId .. "_load", tonumber(entry:GetText()) or 0)
        frame:Close()
    end)
    loadBtn:Dock(TOP)
    loadBtn:DockMargin(12, 4, 12, 4)

    local unloadBtn = ix.locks.CreateMenuButton(frame.contentArea, "Unload To Inventory", function()
        sendAction(ent, "canister_" .. slotId .. "_unload", tonumber(entry:GetText()) or 0)
        frame:Close()
    end)
    unloadBtn:Dock(TOP)
    unloadBtn:DockMargin(12, 4, 12, 4)

    local closeBtn = ix.locks.CreateMenuButton(frame.buttonArea, "Close", function()
        frame:Close()
    end, "primary")
    closeBtn:Dock(FILL)
end

function ix.contplus.OpenLockerMenu(ent, stateOverride)
    if not IsValid(ent) or not ix.locks or not ix.locks.CreateMenuFrame then return end

    local def = ix.contplus.GetLockerDefForEntity(ent)
    if not def then return end

    local state = stateOverride
    if state == nil then
        state = ent:GetLockerState()
    end

    -- Prefer replicated entity display name (authoritative on server); fall back to rebuilt title from NW fields.
    local menuTitle = ent.GetDisplayName and ent:GetDisplayName() or ""
    if not isstring(menuTitle) or menuTitle == "" then
        menuTitle = ix.contplus.BuildLockerDisplayName(ent, def)
    end

    local frame = ix.locks.CreateMenuFrame(menuTitle, ent)
    frame:SetSize(1200, math.ceil(180 * 1.4 * 3))
    if frame.PositionFromEntity then
        frame:PositionFromEntity()
    end

    local function addBtn(text, action, fn)
        local btn = ix.locks.CreateMenuButton(frame.contentArea, text, function()
            if fn then
                fn()
            elseif action then
                sendAction(ent, action, 0)
            end
            if action and action ~= "lock_manage" then
                frame:Close()
            end
        end)
        btn:Dock(TOP)
        btn:DockMargin(12, 4, 12, 0)
    end

    if state == ix.contplus.LOCKER_STATE_UNLATCHED then
        addBtn("Assign Locker", nil, function()
            frame:Close()
            openAssignMenu(ent)
        end)

        local toggleDef = def.pickupToggles and def.pickupToggles.handles
        if toggleDef then
            local deployed = ix.contplus.IsPickupToggleDeployed(ent, "handles", toggleDef)
            local label = deployed and (toggleDef.labels.stow or "Stow Handles") or (toggleDef.labels.deploy or "Deploy Handles")
            addBtn(label, "toggle_handles")
        end

        if ix.contplus.LockerHasLocksystemLock(ent) then
            addBtn("Lock Management", "lock_manage", function()
                frame:Close()
                net.Start("ixDoorLocks_RequestMenu")
                    net.WriteEntity(ent)
                net.SendToServer()
            end)
        end

        if lockerMenuCanRelock(ent) then
            addBtn("Lock", "lock_locker")
        end

        if lockerMenuCanSetPassword(ent) then
            addBtn("Set Password", nil, function()
                frame:Close()
                openLockerSetPasswordDialog(ent)
            end)
        end

        addBtn("Remove Lid", "remove_lid")
    elseif state == ix.contplus.LOCKER_STATE_LID_REMOVED then
        addBtn("Replace Lid", "replace_lid")

        local toggleDef = def.pickupToggles and def.pickupToggles.handles
        if toggleDef then
            local deployed = ix.contplus.IsPickupToggleDeployed(ent, "handles", toggleDef)
            local label = deployed and (toggleDef.labels.stow or "Stow Handles") or (toggleDef.labels.deploy or "Deploy Handles")
            addBtn(label, "toggle_handles")
        end

        for drawerKey, drawerDef in pairs(def.drawers or {}) do
            local label = drawerDef.label or ("Open " .. drawerKey)
            if not string.find(string.lower(label), "open") then
                label = "Open " .. label
            end
            addBtn(label, "open_" .. drawerKey)
        end

        for slotId, slotDef in pairs(def.canisters or {}) do
            addBtn("Manage " .. (slotDef.label or slotId), nil, function()
                frame:Close()
                local canisters = ent.ixCanisters or {}
                openCanisterMenu(ent, slotId, slotDef, canisters[slotId])
            end)
        end
    end

    local closeBtn = ix.locks.CreateMenuButton(frame.buttonArea, "Close", function()
        frame:Close()
    end, "primary")
    closeBtn:Dock(FILL)
end

net.Receive("ixContplusLockerOpenMenu", function()
    local ent = net.ReadEntity()
    local lockerState = net.ReadUInt(8)
    if not IsValid(ent) then return end

    ix.contplus.OpenLockerMenu(ent, lockerState)
end)

-- Helix keeps containers "locked" after a correct password (session only). Lockers truly unlock until re-locked.
timer.Simple(0, function()
    net.Receive("ixContainerPassword", function()
        local entity = net.ReadEntity()

        if IsValid(entity) and entity:GetClass() == "ix_contplus_locker" then
            Derma_StringRequest(L("containerPasswordWrite"), L("containerPasswordWrite"), "", function(val)
                net.Start("ixContplusLockerUnlockPassword")
                    net.WriteEntity(entity)
                    net.WriteString(val or "")
                net.SendToServer()
            end)
            return
        end

        Derma_StringRequest(L("containerPasswordWrite"), L("containerPasswordWrite"), "", function(val)
            net.Start("ixContainerPassword")
                net.WriteEntity(entity)
                net.WriteString(val or "")
            net.SendToServer()
        end)
    end)
end)
