ix.contplus = ix.contplus or {}

ix.contplus.LOCKER_STATE_ACCESS = 0
ix.contplus.LOCKER_STATE_UNLATCHED = 1
ix.contplus.LOCKER_STATE_LID_REMOVED = 2

ix.contplus.lockerDefs = ix.contplus.lockerDefs or {}

function ix.contplus.RegisterLockerDef(id, def)
    if not id or not istable(def) then return end
    def.id = id
    ix.contplus.lockerDefs[string.lower(id)] = def
end

function ix.contplus.GetLockerDef(id)
    if not id then return nil end
    return ix.contplus.lockerDefs[string.lower(id)]
end

local lockPlugin

local function getLockPlugin()
    if lockPlugin then return lockPlugin end
    lockPlugin = ix.plugin.Get("doorlocks") or ix.plugin.Get("locksystem")
        or ix.plugin.list["doorlocks"] or ix.plugin.list["locksystem"]
    return lockPlugin
end

function ix.contplus.LockerHasLocksystemLock(ent)
    if not IsValid(ent) then return false end

    if CLIENT then
        return ent:GetNWBool("ixLockerHasLock", false)
    end

    local plugin = getLockPlugin()
    if not plugin or not plugin.GetDoorLock then return false end
    local digi = plugin:GetDoorLock(ent, plugin.lockTypes and plugin.lockTypes.DIGILOCK)
    local dead = plugin:GetDoorLock(ent, plugin.lockTypes and plugin.lockTypes.DEADLOCK)
    return digi ~= nil or dead ~= nil
end

function ix.contplus.RefreshLockerLockNW(ent)
    if not SERVER or not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end
    ent:SetNWBool("ixLockerHasLock", ix.contplus.LockerHasLocksystemLock(ent))
end

function ix.contplus.RefreshLockerPasswordNW(ent)
    if not SERVER or not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return end
    ent:SetNWBool("ixLockerHasPassword", ent.password ~= nil and ent.password ~= "")
end

function ix.contplus.LockerHasContainerPassword(ent)
    if not IsValid(ent) then return false end
    if CLIENT then
        return ent:GetNWBool("ixLockerHasPassword", false)
    end
    return ent.password ~= nil and ent.password ~= ""
end

-- Loaded at end of this file so RegisterLockerDef always exists first.
local function includeLockerDefinitions()
    if ix.contplus._lockerDefsIncluded then
        return
    end

    ix.contplus._lockerDefsIncluded = true

    if ix.contplus.GetLockerDef("hard_case_b") then
        return
    end

    local plugin = ix.plugin and ix.plugin.list and ix.plugin.list.containersplus
    local path = plugin and plugin.folder and (plugin.folder .. "/definitions/sh_hard_case_b.lua") or nil

    if path then
        ix.util.Include(path)
    end
end

function ix.contplus.GetLockerDefForEntity(ent)
    if not IsValid(ent) then return nil end
    local defId = ent.ixLockerDefId or ent:GetNWString("ixLockerDefId", "")
    return ix.contplus.GetLockerDef(defId)
end

function ix.contplus.LookupBodygroup(ent, groupName)
    if not IsValid(ent) or not groupName then return -1 end
    local idx = ent:FindBodygroupByName(groupName)
    if idx == nil then
        idx = ent:LookupBodygroup(groupName)
    end
    return tonumber(idx) or -1
end

function ix.contplus.SetBodygroupByName(ent, groupName, value)
    local idx = ix.contplus.LookupBodygroup(ent, groupName)
    if idx < 0 then return end

    value = tonumber(value) or 0
    local count = ent:GetBodygroupCount(idx)
    if count and count > 0 then
        value = math.Clamp(value, 0, count - 1)
    end

    ent:SetBodygroup(idx, value)
end

function ix.contplus.GetBodygroupByName(ent, groupName)
    local idx = ix.contplus.LookupBodygroup(ent, groupName)
    if idx < 0 then return 0 end
    return ent:GetBodygroup(idx)
end

function ix.contplus.GetDisplayPrefix(def)
    return (def and def.displayPrefix) or (def and def.name) or "Locker"
end

function ix.contplus.LockerSealLatchedVisual(ent)
    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then return false end

    local plugin = getLockPlugin()
    if plugin and plugin.GetDoorLock then
        local digi = plugin.lockTypes and plugin.lockTypes.DIGILOCK
        local dead = plugin.lockTypes and plugin.lockTypes.DEADLOCK
        local lock = (digi or dead) and (plugin:GetDoorLock(ent, digi) or plugin:GetDoorLock(ent, dead)) or nil
        if lock and lock.isLocked then
            return true
        end
    end

    if ent.GetLocked and ent:GetLocked() and ent.password and ent.password ~= "" then
        return true
    end

    return false
end

function ix.contplus.GetAssigneeSuffix(ent, def)
    local assignee = ent.ixLockerAssignee
    if (assignee == nil or assignee == "") and CLIENT then
        assignee = ent:GetNWString("ixLockerAssignee", "")
    end
    if assignee and assignee ~= "" then
        return assignee
    end
    -- Legacy frozen display name bypasses computed suffix logic.
    local fullOv = ent.ixLockerFullNameOverride
    if (fullOv == nil or fullOv == "") and CLIENT then
        fullOv = ent:GetNWString("ixLockerFullNameOverride", "")
    end
    if fullOv and fullOv ~= "" then
        return nil
    end
    return (def and def.defaultSuffix) or "Unassigned"
end

function ix.contplus.BuildLockerDisplayName(ent, def)
    local fullOv = ent.ixLockerFullNameOverride
    if (fullOv == nil or fullOv == "") and CLIENT then
        fullOv = ent:GetNWString("ixLockerFullNameOverride", "")
    end
    if fullOv and fullOv ~= "" then
        return fullOv
    end

    local suffix = ix.contplus.GetAssigneeSuffix(ent, def) or def.defaultSuffix or "Unassigned"
    suffix = suffix ~= "" and suffix or def.defaultSuffix or "Unassigned"

    local prefix
    local namePrefix = ent.ixLockerNamePrefix
    if (namePrefix == nil or namePrefix == "") and CLIENT then
        namePrefix = ent:GetNWString("ixLockerNamePrefix", "")
    end
    if namePrefix and namePrefix ~= "" then
        prefix = namePrefix
    else
        prefix = ix.contplus.GetDisplayPrefix(def)
    end

    return prefix .. ": " .. suffix
end

--- Admin "Set Name" line: `"Prefix"` → prefix only (assignee unchanged).
--- `"Prefix: Bob"` → prefix + assignee "Bob".
function ix.contplus.ParseLockerAdminNameInput(typedName)
    typedName = string.Trim(tostring(typedName or ""))

    local pos = string.find(typedName, ":", 1, true)
    if not pos then
        return (typedName ~= "" and typedName or nil), nil
    end

    local prefix = string.Trim(string.sub(typedName, 1, pos - 1))
    prefix = prefix ~= "" and prefix or nil
    local after = string.Trim(string.sub(typedName, pos + 1))

    local assignSuffix = nil
    if after ~= "" then
        assignSuffix = after
    end

    return prefix, assignSuffix
end

function ix.contplus.RefreshLockerDisplayName(ent)
    if not IsValid(ent) then return end
    local def = ix.contplus.GetLockerDefForEntity(ent)
    local name = ix.contplus.BuildLockerDisplayName(ent, def)
    if ent.SetDisplayName then
        ent:SetDisplayName(name)
    end
    if SERVER and ent.SetNWString then
        -- Lua fields used by BuildLockerDisplayName do not replicate; clients need this for menus/tooltips.
        ent:SetNWString("ixLockerAssignee", ent.ixLockerAssignee or "")
        ent:SetNWString("ixLockerNamePrefix", ent.ixLockerNamePrefix or "")
        ent:SetNWString("ixLockerFullNameOverride", ent.ixLockerFullNameOverride or "")
    end
end

function ix.contplus.GetPickupToggleDef(def, toggleId)
    if not def or not def.pickupToggles then return nil end
    return def.pickupToggles[toggleId]
end

function ix.contplus.IsPickupToggleDeployed(ent, toggleId, toggleDef)
    if toggleDef and toggleDef.useBodygroup and toggleDef.group and toggleDef.states then
        local val = ix.contplus.GetBodygroupByName(ent, toggleDef.group)
        if toggleDef.states.deployed ~= nil then
            return val == toggleDef.states.deployed
        end
    end

    if SERVER then
        ent.ixPickupToggles = ent.ixPickupToggles or {}
        if ent.ixPickupToggles[toggleId] ~= nil then
            return ent.ixPickupToggles[toggleId] == true
        end
    elseif ent.ixPickupToggles and ent.ixPickupToggles[toggleId] ~= nil then
        return ent.ixPickupToggles[toggleId] == true
    end

    if toggleDef and toggleDef.defaultDeployed == true then
        return true
    end
    return false
end

function ix.contplus.SetPickupToggle(ent, toggleId, deployed, toggleDef)
    ent.ixPickupToggles = ent.ixPickupToggles or {}
    ent.ixPickupToggles[toggleId] = deployed and true or false

    if toggleDef and toggleDef.useBodygroup and toggleDef.group and toggleDef.states then
        local val = deployed and toggleDef.states.deployed or toggleDef.states.stowed
        ix.contplus.SetBodygroupByName(ent, toggleDef.group, val)
    end
end

function ix.contplus.IsLockerFrozen(ent)
    if not IsValid(ent) then return true end
    local phys = ent:GetPhysicsObject()
    if not IsValid(phys) then return false end
    return not phys:IsMoveable()
end

function ix.contplus.CanLockerBeHeld(ent)
    if not IsValid(ent) or ent:GetClass() ~= "ix_contplus_locker" then
        return false
    end

    if ix.contplus.IsLockerFrozen(ent) then
        return false
    end

    local def = ix.contplus.GetLockerDefForEntity(ent)
    if not def or not def.pickupToggles then
        return false
    end

    for toggleId, toggleDef in pairs(def.pickupToggles) do
        if toggleDef.controlsPickup ~= false then
            if not ix.contplus.IsPickupToggleDeployed(ent, toggleId, toggleDef) then
                return false
            end
        end
    end

    return true
end

function ix.contplus.DrawerHasItems(inventory)
    if not inventory or not inventory.GetItems then return false end
    for _, item in pairs(inventory:GetItems()) do
        if item then return true end
    end
    return false
end

function ix.contplus.GetDrawerVisualState(ent, drawerKey, drawerDef)
    local invID = ent.ixDrawerInvIDs and ent.ixDrawerInvIDs[drawerKey]
    local inventory = invID and ix.item.inventories[invID]
    local hasItems = ix.contplus.DrawerHasItems(inventory)

    ent.ixDrawerSessions = ent.ixDrawerSessions or {}
    local sessions = ent.ixDrawerSessions[drawerKey] or {}
    local sessionOpen = false
    for _ in pairs(sessions) do
        sessionOpen = true
        break
    end

    if not hasItems then
        return "empty"
    end

    if sessionOpen then
        return "open"
    end

    return "closed"
end

function ix.contplus.ApplyDrawerBodygroup(ent, drawerKey, drawerDef)
    if not drawerDef or not drawerDef.group or not drawerDef.states then return end
    local visual = ix.contplus.GetDrawerVisualState(ent, drawerKey, drawerDef)
    local states = drawerDef.states
    ix.contplus.SetBodygroupByName(ent, drawerDef.group,
        states[visual] or states.empty or states.closed or 0)
end

function ix.contplus.ApplyLidBodygroup(ent, def)
    if not def or not def.lid then return end

    local state = (ent.GetLockerState and ent:GetLockerState()) or ix.contplus.LOCKER_STATE_ACCESS
    local lidState = "latched"

    if state == ix.contplus.LOCKER_STATE_LID_REMOVED then
        lidState = "removed"
    elseif ix.contplus.LockerSealLatchedVisual(ent) then
        lidState = "latched"
    elseif state >= ix.contplus.LOCKER_STATE_UNLATCHED then
        lidState = "unlatched"
    end

    if def.lid.states and def.lid.states[lidState] ~= nil then
        ix.contplus.SetBodygroupByName(ent, def.lid.group, def.lid.states[lidState])
    end
end

function ix.contplus.ApplyAllLockerBodygroups(ent)
    local def = ix.contplus.GetLockerDefForEntity(ent)
    if not def then return end

    ix.contplus.ApplyLidBodygroup(ent, def)

    if def.drawers then
        for drawerKey, drawerDef in pairs(def.drawers) do
            ix.contplus.ApplyDrawerBodygroup(ent, drawerKey, drawerDef)
        end
    end

    if def.pickupToggles then
        for toggleId, toggleDef in pairs(def.pickupToggles) do
            local deployed = ix.contplus.IsPickupToggleDeployed(ent, toggleId, toggleDef)
            ix.contplus.SetPickupToggle(ent, toggleId, deployed, toggleDef)
        end
    end
end

function ix.contplus.GetCanisterTotalRounds(ent)
    ent.ixCanisters = ent.ixCanisters or {}
    local sum = 0
    for _, data in pairs(ent.ixCanisters) do
        sum = sum + (tonumber(data.rounds) or 0)
    end
    return sum
end

function ix.contplus.NormalizeAmmoType(ammoType)
    if ix.itemforge and ix.itemforge.NormalizeAmmoType then
        return ix.itemforge.NormalizeAmmoType(ammoType)
    end
    return string.lower(tostring(ammoType or ""))
end

function ix.contplus.CanCanisterAcceptType(slotDef, ammoType)
    if not slotDef or not ammoType or ammoType == "" then return false end
    if not slotDef.allowedTypes or #slotDef.allowedTypes == 0 then
        return true
    end
    ammoType = ix.contplus.NormalizeAmmoType(ammoType)
    for _, allowed in ipairs(slotDef.allowedTypes) do
        if ix.contplus.NormalizeAmmoType(allowed) == ammoType then
            return true
        end
    end
    return false
end

function ix.contplus.GetCanisterSlotCapacity(ent, def, slotId, slotDef)
    if slotDef and slotDef.maxIndividual == nil then
        return math.huge
    end
    return tonumber(slotDef and slotDef.maxIndividual) or 0
end

function ix.contplus.GetCanisterMaxTotal(def)
    if not def or def.maxCanisterTotal == nil then
        return math.huge
    end
    return tonumber(def.maxCanisterTotal) or math.huge
end

includeLockerDefinitions()
