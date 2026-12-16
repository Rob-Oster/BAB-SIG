
local PLUGIN = PLUGIN

PLUGIN.name = "Locksystem"
PLUGIN.description = "Adds Digilock and Deadlock systems for controlling access to doors."
PLUGIN.author = "Haven"
PLUGIN.version = "1.1.0"

-- hint to scripts about this plugin's logical ID (folder name may differ in some setups)
PLUGIN.uniqueID = PLUGIN.uniqueID or "doorlocks"

-- Hammer/Lua animated door props. Map Lua can still opt in/out via MarkAsDSDoor(ent) / ent.ixIsDSDoor.
PLUGIN.DSDOOR_CLASSES = {
    ["prop_animatable"] = true,
}

-- Substrings matched against model path (lowercase) for prop_dynamic deadspace-style doors.
PLUGIN.DSDOOR_MODEL_PATTERNS = {
    "/deadspace/",
    "ds_door",
}

function PLUGIN:IsDSDoorModel(model)
    if (not model or model == "") then return false end

    model = string.lower(model)

    for _, pattern in ipairs(self.DSDOOR_MODEL_PATTERNS) do
        if (string.find(model, string.lower(pattern), 1, true)) then
            return true
        end
    end

    return false
end

function PLUGIN:EntityHasDoorSequences(ent)
    if (not ent.GetSequenceCount or not ent.GetSequenceName) then return false end

    local count = ent:GetSequenceCount()
    if (not count or count < 2) then return false end

    local hasOpen, hasClose = false, false

    for i = 0, count - 1 do
        local name = string.lower(ent:GetSequenceName(i) or "")

        if (name == "open" or string.find(name, "open", 1, true)) then
            hasOpen = true
        end

        if (name == "close" or string.find(name, "closed", 1, true) or string.find(name, "close", 1, true)) then
            hasClose = true
        end
    end

    return hasOpen and hasClose
end

function PLUGIN:IsDSDoorEntity(ent)
    if (not IsValid(ent)) then return false end
    if (ent.ixIsDSDoor == true) then return true end
    if (ent.ixIsDSDoor == false) then return false end

    local class = ent:GetClass()

    if (self.DSDOOR_CLASSES[class]) then
        return true
    end

    if (class == "prop_dynamic") then
        if (self:IsDSDoorModel(ent:GetModel())) then return true end
        if (self:EntityHasDoorSequences(ent)) then return true end
    end

    return false
end

ix.config.Add("requireBlankKeycard", true, "When enabled, players must have a blank keycard in their inventory to install keycard locks and print new keycards. The blank keycard will be consumed when printing.", nil, {
    category = "Locksystem"
})

ix.config.Add("allowAnyoneToLock", false, "When enabled, anyone can lock doors even if they don't have access to unlock them.", nil, {
    category = "Locksystem"
})

ix.config.Add("requireUnlockedDoorForPrinting", false, "When enabled, doors must be unlocked before keycards can be printed.", nil, {
    category = "Locksystem"
})

ix.config.Add("maxKeycardsPerLock", 10, "Maximum number of keycards that can be created for a single door. Group cards are not included in this limit.", nil, {
    category = "Locksystem",
    data = {min = 1, max = 100}
})

-- Commands (OnRun executes on server when invoked)
local function findEntityFromTrace(client, maxDist)
    if (SERVER and PLUGIN.FindEntityFromTrace) then
        return PLUGIN:FindEntityFromTrace(client, maxDist)
    end

    local data = {}
    data.start = client:GetShootPos()
    data.endpos = data.start + client:GetAimVector() * (maxDist or 96)
    data.filter = client

    local trace = util.TraceLine(data)
    local ent = trace.Entity

    if (IsValid(ent)) then
        return ent, trace
    end
end

local function findDoorFromTrace(client)
    local ent = findEntityFromTrace(client, 96)

    if (IsValid(ent) and (ent:IsDoor() or PLUGIN:IsDSDoorEntity(ent))) then
        return ent
    end
end

ix.command.Add("DoorLockList", {
    description = "List all locks on the door you are looking at. Shows lock type, ID, mode, and locked status.",
    superAdminOnly = true,
    OnRun = function(self, client)
        local door = findDoorFromTrace(client)
        if (not IsValid(door)) then
            return "You are not looking at a door."
        end

        local parts = {}

        for _, t in ipairs({PLUGIN.lockTypes.DIGILOCK, PLUGIN.lockTypes.DEADLOCK}) do
            local lock = PLUGIN:GetDoorLock(door, t)
            if (lock) then
                table.insert(parts, string.format("[%s] id=%s mode=%s locked=%s", t, lock.lockID, lock.mode, tostring(lock.isLocked)))
            end
        end

        if (#parts == 0) then
            return "No locks found on that door."
        end

        return table.concat(parts, "\n")
    end
})

ix.command.Add("DoorlockAdminClear", {
    description = "Completely clear all locksystem logic and locking mechanisms from the door you are looking at. Removes all locks, unlocks the door, and cleans up all related data.",
    superAdminOnly = true,
    OnRun = function(self, client)
        local door = findDoorFromTrace(client)
        if (not IsValid(door)) then
            return "You are not looking at a door."
        end

        local doorID = PLUGIN:GetDoorID(door)
        if (not doorID) then
            return "Could not identify door ID."
        end

        local removed = 0
        local locksToRemove = {}

        for _, t in ipairs({PLUGIN.lockTypes.DIGILOCK, PLUGIN.lockTypes.DEADLOCK}) do
            local lock = PLUGIN:GetDoorLock(door, t)
            if (lock) then
                table.insert(locksToRemove, lock.lockID)
            end
        end

        for _, lockID in ipairs(locksToRemove) do
            local lock = PLUGIN:GetLock(lockID)
            if (lock) then
                local doorIDs = lock.doorIDs or (lock.doorID and {lock.doorID} or {})
                for _, did in ipairs(doorIDs) do
                    local d = PLUGIN:GetDoorFromID(did)
                    if (IsValid(d) and d:IsDoor()) then
                        PLUGIN:UnlockDoorEntity(d, lockID)
                        d.ixDoorLockedByLock = nil
                        d:Fire("Unlock", "", 0)
                        d:Fire("Open", "", 0)
                        local partner = d.GetDoorPartner and d:GetDoorPartner() or nil
                        if (IsValid(partner)) then
                            partner.ixDoorLockedByLock = nil
                            partner:Fire("Unlock", "", 0)
                            partner:Fire("Open", "", 0)
                        end
                    end
                end
            end
            PLUGIN:RemoveLock(lockID, true)
            removed = removed + 1
        end

        PLUGIN:SaveData()

        if (removed == 0) then
            return "No locks found on that door. Door cleared of any locksystem logic."
        end

        return string.format("Cleared %d lock(s) and all locksystem logic from the door.", removed)
    end
})

ix.command.Add("DoorLock", {
    description = "Admin: lock the DS / animated prop door you are looking at (sets Locked NWBool for map door scripts).",
    alias = "doorlock",
    adminOnly = true,
    OnRun = function(self, client)
        local ent = findEntityFromTrace(client, 512)

        if (not IsValid(ent)) then
            return "You are not looking at an entity."
        end

        if (not PLUGIN:IsDSDoorEntity(ent)) then
            return "You must look at a DS / animated prop door."
        end

        if (PLUGIN.ApplyDSDoorLockedState) then
            PLUGIN:ApplyDSDoorLockedState(ent, true)
        else
            ent:SetNWBool("Locked", true)
        end

        return string.format("Locked %s (#%d).", ent:GetClass(), ent:EntIndex())
    end,
})

ix.command.Add("DoorUnlock", {
    description = "Admin: unlock the DS / animated prop door you are looking at (clears Locked NWBool for map door scripts).",
    alias = "doorunlock",
    adminOnly = true,
    OnRun = function(self, client)
        local ent = findEntityFromTrace(client, 512)

        if (not IsValid(ent)) then
            return "You are not looking at an entity."
        end

        if (not PLUGIN:IsDSDoorEntity(ent)) then
            return "You must look at a DS / animated prop door."
        end

        if (PLUGIN.ApplyDSDoorLockedState) then
            PLUGIN:ApplyDSDoorLockedState(ent, false)
        else
            ent:SetNWBool("Locked", false)
        end

        return string.format("Unlocked %s (#%d).", ent:GetClass(), ent:EntIndex())
    end,
})

ix.command.Add("DoorLockClearPlacement", {
    description = "Clear your active placement session. Use this if you get stuck in a placement session.",
    superAdminOnly = true,
    OnRun = function(self, client)
        local clientID = client:SteamID64() or tostring(client:EntIndex())
        local session = PLUGIN.placementSessions[clientID]

        if (not session) then
            return "No active placement session to clear."
        end

        local doorCount = #session.doorIDs
        PLUGIN.placementSessions[clientID] = nil

        if (doorCount > 0) then
            return string.format("Cleared placement session with %d door(s) selected.", doorCount)
        else
            return "Cleared placement session."
        end
    end
})

ix.command.Add("LockNotes", {
    description = "Open the lock notes editor (comma-separated codes, max 100). Used as bypass hints for digicodes and keycard override codes.",
    OnRun = function(self, client)
        if (not IsValid(client) or not client:GetCharacter()) then
            return "You need a character."
        end

        local text = client:GetCharacter():GetData("lockNotes") or ""

        net.Start("ixDoorLocks_OpenLockNotes")
            net.WriteString(text)
        net.Send(client)
    end,
})

ix.command.Add("locknotes", {
    description = "Same as LockNotes — edit comma-separated bypass codes for digicodes and keycard overrides.",
    OnRun = function(self, client)
        if (not IsValid(client) or not client:GetCharacter()) then
            return "You need a character."
        end

        local text = client:GetCharacter():GetData("lockNotes") or ""

        net.Start("ixDoorLocks_OpenLockNotes")
            net.WriteString(text)
        net.Send(client)
    end,
})

ix.util.Include("libs/sh_toolkit_shared.lua")
ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")

ix.command.Add("DoorLockInfo", {
    description = "Inspect whatever you are looking at: entity/map data, locksystem status, hammer keyvalues/outputs, map references, and matching project Lua.",
    alias = "doorlockinfo",
    superAdminOnly = true,
    OnRun = function(self, client)
        local plugin = ix.plugin.Get("locksystem") or ix.plugin.Get("doorlocks") or PLUGIN

        if (not plugin or not plugin.BuildEntityDiagnosticInfo) then
            return "Locksystem diagnostics are not loaded on the server."
        end

        local lines = plugin:BuildEntityDiagnosticInfo(client)
        plugin:DeliverDiagnosticInfo(client, lines)

        return table.concat(lines, "\n")
    end,
})

function PLUGIN:PatchHandsKnockForDSDoors()
    if (self._handsKnockPatched) then return end

    local stored = weapons.GetStored("ix_hands")
    if (not stored or not stored.SecondaryAttack) then return end

    self._handsKnockPatched = true

    local oldSecondary = stored.SecondaryAttack
    local plugin = self

    function stored:SecondaryAttack()
        if (not IsFirstTimePredicted()) then
            return
        end

        local owner = self:GetOwner()
        local data = {}
        data.start = owner:GetShootPos()
        data.endpos = data.start + owner:GetAimVector() * 84
        data.filter = {self, owner}
        local entity = util.TraceLine(data).Entity

        local isDSDoor = IsValid(entity) and not entity:IsDoor() and plugin:IsDSDoorEntity(entity)

        if (isDSDoor) then
            if (CLIENT) then
                local viewModel = owner:GetViewModel()

                if (IsValid(viewModel)) then
                    viewModel:SetPlaybackRate(0.5)
                    self.NextAllowedPlayRateChange = CurTime() + viewModel:SequenceDuration() * 2
                end
            end

            if (SERVER) then
                if (hook.Run("CanPlayerKnock", owner, entity) == false) then
                    return
                end

                owner:ViewPunch(self.KnockViewPunchAngle or Angle(-1.3, 1.8, 0))
                owner:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(2, 3) .. ".wav")
                owner:SetAnimation(PLAYER_ATTACK1)
                self:DoPunchAnimation()
                self:SetNextSecondaryFire(CurTime() + 0.4)
                self:SetNextPrimaryFire(CurTime() + 1)
            end

            return
        end

        return oldSecondary(self)
    end
end

hook.Add("InitPostEntity", "ixDoorLocks_PatchHandsKnock", function()
    local plugin = ix.plugin.list["locksystem"] or ix.plugin.list["doorlocks"]

    if (plugin and plugin.PatchHandsKnockForDSDoors) then
        plugin:PatchHandsKnockForDSDoors()
    end
end)

timer.Simple(0, function()
    if (PLUGIN and PLUGIN.PatchHandsKnockForDSDoors) then
        PLUGIN:PatchHandsKnockForDSDoors()
    end
end)