local PLUGIN = PLUGIN

--[[
    Door Locks - server logic
    Handles:
      - Lock registry and persistence
      - Core lock/unlock / removal
      - Deadlock entity management
      - Door interaction hooks and net handlers
]]

-- network strings used by this plugin (register on plugin load)
if (SERVER) then
    util.AddNetworkString("ixDoorLocks_OpenPlacement")
    util.AddNetworkString("ixDoorLocks_ConfirmPlacement")
    util.AddNetworkString("ixDoorLocks_OpenMenu")
    util.AddNetworkString("ixDoorLocks_DoAction")
    util.AddNetworkString("ixDoorLocks_SubmitCode")
    util.AddNetworkString("ixDoorLocks_RequestMenu")
    util.AddNetworkString("ixDoorLocks_QuickToggle")
    util.AddNetworkString("ixDoorLocks_BiometricUserList")
    util.AddNetworkString("ixDoorLocks_KeycardPrintMenu")
    util.AddNetworkString("ixDoorLocks_KeycardPrintConfirm")
    util.AddNetworkString("ixDoorLocks_KeycardManage")
    util.AddNetworkString("ixDoorLocks_KeycardView")
    util.AddNetworkString("ixDoorLocks_KeycardStoryMenu")
    util.AddNetworkString("ixDoorLocks_KeycardStoryConfirm")
    util.AddNetworkString("ixDoorLocks_PlaySound")
    util.AddNetworkString("ixDoorLocks_AddDoorToPlacement")
    util.AddNetworkString("ixDoorLocks_FinalizePlacement")
    util.AddNetworkString("ixDoorLocks_CancelPlacement")
    util.AddNetworkString("ixDoorLocks_UndoLastSelection")
    util.AddNetworkString("ixDoorLocks_SetGroupCode")
    util.AddNetworkString("ixDoorLocks_ClearGroupCode")
    util.AddNetworkString("ixDoorLocks_ViewGroupLocks")
    util.AddNetworkString("ixDoorLocks_GroupManagementData")
    util.AddNetworkString("ixDoorLocks_SubmitOverrideCode")
    util.AddNetworkString("ixDoorLocks_ChangePersonalOverrideCode")
    util.AddNetworkString("ixDoorLocks_ChangeGroupOverrideCode")
    util.AddNetworkString("ixDoorLocks_ToggleOverrideMode")
    util.AddNetworkString("ixDoorLocks_OpenCodeEntry")
    util.AddNetworkString("ixDoorLocks_OpenOverrideCodeEntry")
    util.AddNetworkString("ixDoorLocks_ToggleAutolock")
    util.AddNetworkString("ixDoorLocks_ToggleRetainDoorState")
    util.AddNetworkString("ixDoorLocks_SetDefaultDoorState")
    util.AddNetworkString("ixDoorLocks_ToggleAllDoorsPlaySounds")
    util.AddNetworkString("ixDoorLocks_SetHackUnlockedSkill")
    util.AddNetworkString("ixDoorLocks_WipeKeycard")
    util.AddNetworkString("ixDoorLocks_KeycardWiped")
    util.AddNetworkString("ixDoorLocks_OpenLockNotes")
    util.AddNetworkString("ixDoorLocks_SaveLockNotes")
    util.AddNetworkString("ixDoorLocks_ToggleGlobalOverride")
end

PLUGIN.lockTypes = {
    DIGILOCK = "digilock",
    DEADLOCK = "deadlock",
}

PLUGIN.lockModes = {
    CODE = "code",
    KEYCARD = "keycard",
    BIOMETRIC = "biometric",
}

-- Server-only global lock override codes (never sent to clients).
PLUGIN.GLOBAL_OVERRIDE_DEFS = {
    {
        id = "protektoriate",
        label = "Protektoriate Override",
        code = "983878",
        logID = 1,
    },
    {
        id = "command",
        label = "Command Override",
        code = "746419",
        adminOnlyDisable = true,
        logID = 2,
    },
    {
        id = "inspektoriate",
        label = "Inspektoriate Override",
        code = "^mxyVqfxe4*dW0tm",
        adminOnlyDisable = true,
        logID = 3,
    },
    {
        id = "maintenance",
        label = "Maintenance Override",
        code = "418809",
        defaultEnabled = false,
        logID = 4,
    },
}

function PLUGIN:GetGlobalOverrideDef(overrideID)
    for _, def in ipairs(self.GLOBAL_OVERRIDE_DEFS) do
        if (def.id == overrideID) then
            return def
        end
    end
end

function PLUGIN:InitGlobalOverridesForLock(lock)
    if (not lock) then return end

    lock.globalOverrides = lock.globalOverrides or {}

    for _, def in ipairs(self.GLOBAL_OVERRIDE_DEFS) do
        if (lock.globalOverrides[def.id] == nil) then
            lock.globalOverrides[def.id] = def.defaultEnabled ~= false
        end
    end
end

function PLUGIN:IsGlobalOverrideEnabled(lock, overrideID)
    if (not lock or not overrideID) then return false end

    if (not lock.globalOverrides) then
        return true
    end

    return lock.globalOverrides[overrideID] ~= false
end

function PLUGIN:HasAnyGlobalOverrideEnabled(lock)
    for _, def in ipairs(self.GLOBAL_OVERRIDE_DEFS) do
        if (self:IsGlobalOverrideEnabled(lock, def.id)) then
            return true
        end
    end

    return false
end

--- Returns matched override id, label, and numeric log id when code matches an enabled global override.
function PLUGIN:MatchGlobalOverrideCode(lock, code)
    if (not lock or not code or code == "") then return end

    for _, def in ipairs(self.GLOBAL_OVERRIDE_DEFS) do
        if (def.code == code and self:IsGlobalOverrideEnabled(lock, def.id)) then
            return def.id, def.label, def.logID or 1
        end
    end
end

function PLUGIN:BuildGlobalOverrideLogExtra(def, code, action)
    local extra = {
        override_id = def.logID or 1,
        code = code,
        global = def.id,
    }

    if (action) then
        extra.action = action
    end

    return extra
end

function PLUGIN:CanManageLockSettings(client, lock)
    if (not IsValid(client) or not lock) then return false end

    if (lock.mode == self.lockModes.KEYCARD) then
        return self:GetHighestKeycardTier(client, lock) == "master"
    elseif (lock.mode == self.lockModes.CODE) then
        return self:HasCodeLockManagerSession(client, lock)
    end

    return self:HasMasterAccess(client, lock)
end

-- Helper function to check if a client is an admin (defined early so it can be used throughout)
local function isAdmin(client)
    return IsValid(client) and (client:IsAdmin() or client:IsSuperAdmin())
end

-- ---------------------------------------------------------------------------
-- Helix audit log ([Locksystem] prefix, one line per event)
-- ---------------------------------------------------------------------------

if (not PLUGIN._lockLogReady) then
    ix.log.AddType("locksystem", function(client, msg)
        local who = "SYS"

        if (IsValid(client)) then
            local char = client:GetCharacter()
            who = (char and char:GetName() or client:Name())
        end

        return string.format("[Locksystem] %s | %s", who, msg)
    end)

    PLUGIN._lockLogReady = true
end

function PLUGIN:EscLog(value)
    return string.gsub(tostring(value or ""), '"', "'")
end

function PLUGIN:FormatLockTarget(lock)
    local data = lock

    if (isstring(lock)) then
        data = self.locks[lock]
    end

    if (not data) then
        return "?"
    end

    local ent = self:GetLockPrimaryDoorFromData(data)

    if (IsValid(ent)) then
        local mapID = ent.MapCreationID and ent:MapCreationID() or 0

        if (mapID and mapID > 0) then
            return string.format("%s#%d", ent:GetClass(), mapID)
        end

        return string.format("%s@%d", ent:GetClass(), ent:EntIndex())
    end

    return "door:" .. tostring(data.doorID or "?")
end

function PLUGIN:BuildLockLog(tag, lock, ...)
    local lockID = isstring(lock) and lock or (lock and lock.lockID)
    local parts = {tag, "id=" .. tostring(lockID or "?"), "tgt=" .. self:FormatLockTarget(lock)}
    local argc = select("#", ...)

    for i = 1, argc, 2 do
        local key = select(i, ...)
        local value = select(i + 1, ...)

        if (value ~= nil and value ~= false) then
            if (value == true) then
                parts[#parts + 1] = key .. "=1"
            else
                parts[#parts + 1] = key .. '="' .. self:EscLog(value) .. '"'
            end
        end
    end

    return table.concat(parts, " ")
end

function PLUGIN:LogLock(client, msg)
    if (IsValid(client) and client:IsPlayer()) then
        ix.log.Add(client, "locksystem", msg)
    else
        ix.log.AddRaw("[Locksystem] SYS | " .. msg)
    end
end

function PLUGIN:LogLockState(client, lock, locked, via, extra)
    local lockID = isstring(lock) and lock or (lock and lock.lockID)
    local data = isstring(lock) and self.locks[lock] or lock
    local tag = locked and "LOCK" or "UNLOCK"
    local fields = {"via", via or "?"}

    if (istable(extra)) then
        for k, v in pairs(extra) do
            fields[#fields + 1] = k
            fields[#fields + 1] = v
        end
    end

    self:LogLock(client, self:BuildLockLog(tag, data or lockID, unpack(fields)))
end

-- In‑memory lock registry, restored on LoadData.
PLUGIN.locks = PLUGIN.locks or {}

-- quick lookup from doorID -> {digilock = lockID, deadlock = lockID}
PLUGIN.doorIndex = PLUGIN.doorIndex or {}

-- Multi-door placement sessions: clientID -> {lockType, itemID, doorIDs = {}, traceData}
PLUGIN.placementSessions = PLUGIN.placementSessions or {}

-- basic configuration, can be overridden from schema configs if desired
PLUGIN.config = PLUGIN.config or {}

PLUGIN.config.deadlockMaxHealth = PLUGIN.config.deadlockMaxHealth or 100
-- maxKeycardsPerLock is now configured via ix.config.Get("maxKeycardsPerLock", 10)
PLUGIN.config.maxBiometricUsers = PLUGIN.config.maxBiometricUsers or 16
PLUGIN.config.pairingDuration = PLUGIN.config.pairingDuration or 30 -- seconds
PLUGIN.config.allowAnyoneToLock = PLUGIN.config.allowAnyoneToLock or false

-- basic helper for hashing numerical codes, do not store plain text
function PLUGIN:HashCode(raw)
    if (not raw or raw == "") then return nil end

    raw = tostring(raw)

    -- simple CRC with a salt so codes are not trivially shared between servers
    local salt = "ix_doorlocks_salt"
    return util.CRC(salt .. raw)
end

PLUGIN.LOCK_NOTES_MAX_CODES = 100
PLUGIN.LOCK_NOTES_MAX_STRLEN = 4096

--- Split comma-separated lock notes into trimmed password strings (max 100).
function PLUGIN:ParseLockNotesRaw(raw)
    local out = {}

    if (not raw or raw == "") then
        return out
    end

    raw = string.Trim(tostring(raw))

    for piece in string.gmatch(raw, "[^,]+") do
        local c = string.Trim(piece)

        if (c ~= "") then
            out[#out + 1] = c

            if (#out >= self.LOCK_NOTES_MAX_CODES) then
                break
            end
        end
    end

    return out
end

--- For digicode locks: returns "manager" or "user" and the matching lock-notes plaintext code.
function PLUGIN:FindLockNotesCodeForCodeLock(lock, char)
    if (not lock or lock.mode ~= self.lockModes.CODE or not char) then return end

    local raw = char.GetData and char:GetData("lockNotes") or nil

    if (not raw or raw == "") then return end

    local mgr = lock.managerCodeHash or lock.masterCodeHash
    local user = lock.userCodeHash
    local mgrMatch, userMatch, globalMatch

    for _, plain in ipairs(self:ParseLockNotesRaw(raw)) do
        local h = self:HashCode(plain)

        if (mgr and h == mgr) then
            mgrMatch = plain
        end

        if (user and h == user) then
            userMatch = plain
        end

        if (self:MatchGlobalOverrideCode(lock, plain)) then
            globalMatch = plain
        end
    end

    if (mgrMatch) then return "manager", mgrMatch end
    if (userMatch) then return "user", userMatch end
    if (globalMatch) then return "user", globalMatch end
end

--- For digicode locks: if any saved note matches manager hash, returns "manager"; else if any matches user hash, "user".
function PLUGIN:EvaluateLockNotesCodeLock(lock, char)
    local level = self:FindLockNotesCodeForCodeLock(lock, char)

    return level
end

--- Returns the lock-notes plaintext code that matches this keycard lock's override hashes.
function PLUGIN:FindLockNotesOverrideCode(lock, char)
    if (not lock or lock.mode ~= self.lockModes.KEYCARD or not char) then return end

    local raw = char.GetData and char:GetData("lockNotes") or nil

    if (not raw or raw == "") then return end

    for _, plain in ipairs(self:ParseLockNotesRaw(raw)) do
        local h = self:HashCode(plain)

        if (lock.overrideCodeHash and h == lock.overrideCodeHash) then
            return plain
        end

        if (lock.groupOverrideCodeHash and h == lock.groupOverrideCodeHash) then
            return plain
        end

        if (self:MatchGlobalOverrideCode(lock, plain)) then
            return plain
        end

        local groupLocks = self:GetAllGroupLocks(lock)

        for _, groupLock in ipairs(groupLocks) do
            if (groupLock.mode == self.lockModes.KEYCARD and groupLock.groupOverrideCodeHash and groupLock.groupOverrideCodeHash == h) then
                return plain
            end
        end
    end
end

function PLUGIN:LockNotesMatchesGlobalOverride(lock, char)
    if (not lock or not char) then return false end

    local raw = char.GetData and char:GetData("lockNotes") or nil
    if (not raw or raw == "") then return false end

    for _, plain in ipairs(self:ParseLockNotesRaw(raw)) do
        if (self:MatchGlobalOverrideCode(lock, plain)) then
            return true
        end
    end

    return false
end

function PLUGIN:CanUseLockNotesForKeycardOverride(lock, char)
    if (not lock or lock.mode ~= self.lockModes.KEYCARD or not char) then return false end
    if (not self:FindLockNotesOverrideCode(lock, char)) then return false end

    if (lock.overrideModeEnabled == false) then
        return self:LockNotesMatchesGlobalOverride(lock, char)
    end

    return true
end

--- True if any saved note matches this keycard lock's personal, group, or global override codes.
function PLUGIN:EvaluateLockNotesKeycardOverride(lock, char)
    return self:CanUseLockNotesForKeycardOverride(lock, char)
end

--- If lock notes list a code matching this digicode lock, unlock like a successful SubmitCode (manager opens manager menu).
function PLUGIN:TryUnlockCodeLockViaLockNotes(client, lock)
    if (not IsValid(client) or not lock) then return false end
    if (lock.mode ~= self.lockModes.CODE or not lock.isLocked) then return false end

    local char = client:GetCharacter()
    if (not char) then return false end

    local noteLevel, locknotesCode = self:FindLockNotesCodeForCodeLock(lock, char)
    if (not noteLevel) then return false end

    local lockID = lock.lockID
    self:SetLockState(lockID, false, client, "locknotes", {
        locknotes = true,
        mgr = (noteLevel == "manager") or nil,
        code = locknotesCode or "(locknotes)",
    })
    local door = self:GetLockPrimaryDoorFromData(lock)
    self:PlayLockUnlockSound(lock, "buttons/button14.wav", door)

    if (noteLevel == "manager") then
        self:StartCodeLockManagerSession(client, lock)
        self:SaveData()
        client:Notify("Unlocked.")
        local isDeadlock = (lock.type == self.lockTypes.DEADLOCK)
        self:OpenLockMenu(client, door, lock, isDeadlock, false)
        return true
    end

    self:SaveData()
    client:Notify("Unlocked.")
    return true
end

--- If lock notes match this keycard lock's override hashes, apply lock/unlock without opening the override UI.
function PLUGIN:TryKeycardOverrideViaLockNotes(client, lock, action)
    if (not IsValid(client) or not lock) then return false end
    if (lock.mode ~= self.lockModes.KEYCARD) then return false end

    local char = client:GetCharacter()
    if (not char) then return false end

    if (not self:CanUseLockNotesForKeycardOverride(lock, char)) then return false end

    local locknotesCode = self:FindLockNotesOverrideCode(lock, char)
    if (not locknotesCode) then return false end

    local globalID, globalLabel, globalLogID = self:MatchGlobalOverrideCode(lock, locknotesCode)
    local logVia, logExtra

    if (globalID) then
        local def = self:GetGlobalOverrideDef(globalID) or {id = globalID, label = globalLabel, logID = globalLogID}
        logVia = "override"
        logExtra = self:BuildGlobalOverrideLogExtra(def, locknotesCode, action)
        logExtra.locknotes = true
    else
        logVia = "locknotes_override"
        logExtra = {locknotes = true, code = locknotesCode}
    end

    if (action == "unlock") then
        self:SetLockState(lock.lockID, false, client, logVia, logExtra)
        client:Notify("Lock unlocked with override code.")
    elseif (action == "lock") then
        self:SetLockState(lock.lockID, true, client, logVia, logExtra)
        client:Notify("Lock locked with override code.")
    else
        return false
    end

    return true
end

PLUGIN.CONTAINER_LOCK_ID_OFFSET = 1000000000

PLUGIN.CONTAINER_CLASSES = {
    ["ix_container"] = true,
    ["ix_contplus_container"] = true,
    ["ix_contplus_locker"] = true,
}

function PLUGIN:IsContainerEntity(ent)
    return IsValid(ent) and self.CONTAINER_CLASSES[ent:GetClass()] == true
end

--- Hammer/Lua animated prop doors (prop_animatable, etc.) or explicit ent.ixIsDSDoor opt-in.
function PLUGIN:IsDSDoor(ent)
    return self:IsDSDoorEntity(ent)
end

function PLUGIN:MarkAsDSDoor(ent)
    if (IsValid(ent)) then
        ent.ixIsDSDoor = true
    end
end

function PLUGIN:FindDSDoorSequence(ent, names)
    if (not IsValid(ent) or not istable(names)) then return end

    if (ent.LookupSequence) then
        for _, name in ipairs(names) do
            local idx = ent:LookupSequence(name)

            if (idx and idx >= 0) then
                return idx, name
            end
        end
    end

    if (not ent.GetSequenceCount or not ent.GetSequenceName) then return end

    local count = ent:GetSequenceCount() or 0

    for i = 0, count - 1 do
        local seqName = string.lower(ent:GetSequenceName(i) or "")

        for _, want in ipairs(names) do
            local wantLower = string.lower(want)

            if (seqName == wantLower or string.find(seqName, wantLower, 1, true)) then
                return i, ent:GetSequenceName(i)
            end
        end
    end
end

function PLUGIN:SetDSDoorSequence(ent, ...)
    if (not IsValid(ent) or not ent.ResetSequence) then return end

    local names = {...}
    local idx = self:FindDSDoorSequence(ent, names)

    if (idx == nil or idx < 0) then return end

    ent:ResetSequence(idx)
    ent:SetCycle(0)

    if (ent.SetPlaybackRate) then
        ent:SetPlaybackRate(1)
    end

    return idx
end

function PLUGIN:ApplyDSDoorLockedState(door, locked)
    if (not IsValid(door)) then return end

    door:SetNWBool("Locked", locked and true or false)

    if (locked) then
        self:SetDSDoorSequence(door, "close", "closed")
    else
        self:SetDSDoorSequence(door, "idle", "close", "closed")
    end
end

-- ---------------------------------------------------------------------------
-- DS door "Inaccessible" / sparks state
-- ---------------------------------------------------------------------------
-- Your DS doors use a third networked bool called `Inaccessible` for textures/state.
-- We persist it through locksystem SaveData so it survives server restarts/map loads.

PLUGIN.DS_DOOR_NW_INACCESSIBLE = "Inaccessible"
PLUGIN.DS_DOOR_NW_INACCESSIBLE_ADMIN = "InaccessibleAdmin"
PLUGIN.DS_DOOR_NW_SPARKS = "DSDoorSparks"

PLUGIN.TOOLKIT_HACK_DEFAULT_UNLOCKED_SKILL = 20
PLUGIN.TOOLKIT_DISABLE_TIME = 10
PLUGIN.TOOLKIT_REPAIR_TIME = 10
PLUGIN.TOOLKIT_REPAIR_SUBSKILL_MIN = 20
PLUGIN.TOOLKIT_HACK_LOCKED_TIME = 5
PLUGIN.TOOLKIT_HACK_UNLOCKED_TIME = 15

PLUGIN.DS_DOOR_SPARK_RANGE = 300
PLUGIN.DS_DOOR_SPARK_SOUND_LEVEL = 62
PLUGIN.DS_DOOR_SPARK_SOUND_VOLUME = 0.5

function PLUGIN:GetOrCreateDSDoorState(doorID)
    if (not doorID) then return end
    self.dsDoorStates = self.dsDoorStates or {}
    local st = self.dsDoorStates[doorID]
    if (not st) then
        st = {
            inaccessible = false,
            admin = false,
            sparks = false,
        }
        self.dsDoorStates[doorID] = st
    end
    return st
end

--- World position at the door prop's visual/collision center (not the model origin/pivot).
function PLUGIN:GetDSDoorSparkOrigin(door)
    if (not IsValid(door)) then return end

    return door:LocalToWorld(door:OBBCenter())
end

function PLUGIN:EmitDSDoorSpark(door)
    if (not IsValid(door)) then return end

    local pos = self:GetDSDoorSparkOrigin(door) or door:GetPos()

    -- Half-Life ambient spark sounds (already used in your ixcraft recipes).
    local snd = (math.random(1, 2) == 1) and "ambient/energy/spark1.wav" or "ambient/energy/spark2.wav"
    local range = self.DS_DOOR_SPARK_RANGE or 300
    local rangeSqr = range * range
    local filter = RecipientFilter()
    local hasListeners = false

    for _, ply in ipairs(player.GetAll()) do
        if (IsValid(ply) and ply:Alive() and ply:GetPos():DistToSqr(pos) <= rangeSqr) then
            filter:AddPlayer(ply)
            hasListeners = true
        end
    end

    if (not hasListeners) then return end

    -- Emit only to players within range; level kept low so it does not carry across the map.
    door:EmitSound(
        snd,
        self.DS_DOOR_SPARK_SOUND_LEVEL or 62,
        math.random(95, 110),
        self.DS_DOOR_SPARK_SOUND_VOLUME or 0.5,
        CHAN_AUTO,
        0,
        0,
        filter
    )

    -- Spark particles at the door's bounding-box center (pivot/origin is often on an edge for DS doors).
    local data = EffectData()
    data:SetOrigin(pos)
    data:SetStart(pos)
    data:SetNormal(door:GetUp())
    data:SetMagnitude(1)
    data:SetScale(1)
    util.Effect("ManhackSparks", data, true, true)
end

function PLUGIN:StopDSDoorSparksTimer(doorID)
    if (not doorID) then return end
    local tid = "locksystem_dsdoor_sparks_" .. tostring(doorID)
    if (timer.Exists(tid)) then
        timer.Remove(tid)
    end
end

function PLUGIN:StartDSDoorSparksTimer(doorID)
    if (not doorID) then return end

    local tid = "locksystem_dsdoor_sparks_" .. tostring(doorID)
    if (timer.Exists(tid)) then return end

    timer.Create(tid, 1.8, 0, function()
        local door = PLUGIN:GetDoorFromID(doorID)
        if (not IsValid(door)) then
            PLUGIN:StopDSDoorSparksTimer(doorID)
            return
        end

        -- If sparks were toggled off, don't continue emitting.
        if (not door:GetNWBool(PLUGIN.DS_DOOR_NW_SPARKS, false)) then
            return
        end

        PLUGIN:EmitDSDoorSpark(door)
    end)
end

function PLUGIN:ApplyDSDoorInaccessibleState(door, st)
    if (not IsValid(door) or not st) then return end

    door:SetNWBool(self.DS_DOOR_NW_INACCESSIBLE, st.inaccessible and true or false)
    door:SetNWBool(self.DS_DOOR_NW_INACCESSIBLE_ADMIN, st.admin and true or false)

    local sparks = st.sparks and true or false
    door:SetNWBool(self.DS_DOOR_NW_SPARKS, sparks)

    -- Keep door animations consistent with "can't be opened" states.
    if (st.inaccessible) then
        self:SetDSDoorSequence(door, "close", "closed")
    else
        local locked = door:GetNWBool("Locked", false)
        if (locked) then
            self:SetDSDoorSequence(door, "close", "closed")
        else
            self:SetDSDoorSequence(door, "idle", "close", "closed")
        end
    end

    local doorID = self:GetDSDoorID(door)
    if (sparks) then
        self:StartDSDoorSparksTimer(doorID)
    else
        self:StopDSDoorSparksTimer(doorID)
    end
end

function PLUGIN:ApplyAllDSDoorInaccessibleStates()
    if (not self.dsDoorStates) then return end
    for doorID, st in pairs(self.dsDoorStates) do
        local door = self:GetDoorFromID(doorID)
        if (IsValid(door) and self:IsDSDoor(door)) then
            self:ApplyDSDoorInaccessibleState(door, st)
        end
    end
end

-- Toolkit (hacking/systems) actions
function PLUGIN:DSDoorToolkitDisable(door, wantDestroying)
    if (not IsValid(door) or not self:IsDSDoor(door)) then return false end
    local doorID = self:GetDSDoorID(door)
    if (not doorID) then return false end

    local st = self:GetOrCreateDSDoorState(doorID)
    st.inaccessible = true
    st.admin = false
    st.sparks = wantDestroying and true or false

    self:ApplyDSDoorInaccessibleState(door, st)
    self:SaveData()
    return true
end

function PLUGIN:DSDoorToolkitRepair(door)
    if (not IsValid(door) or not self:IsDSDoor(door)) then return false end
    local doorID = self:GetDSDoorID(door)
    if (not doorID) then return false end

    local st = self:GetOrCreateDSDoorState(doorID)

    -- If an admin disabled it, the toolkit cannot remove accessibility.
    if (st.admin) then return false end

    st.inaccessible = false
    st.admin = false
    st.sparks = false

    self:ApplyDSDoorInaccessibleState(door, st)
    self:SaveData()
    return true
end

-- Admin actions (can always force accessibility and/or sparks)
function PLUGIN:DSDoorAdminSetInaccessible(door, wantInaccessible)
    if (not IsValid(door) or not self:IsDSDoor(door)) then return false end
    local doorID = self:GetDSDoorID(door)
    if (not doorID) then return false end

    local st = self:GetOrCreateDSDoorState(doorID)
    st.inaccessible = wantInaccessible and true or false
    st.admin = wantInaccessible and true or false

    self:ApplyDSDoorInaccessibleState(door, st)
    self:SaveData()
    return true
end

function PLUGIN:DSDoorAdminSetSparks(door, wantSparks)
    if (not IsValid(door) or not self:IsDSDoor(door)) then return false end
    local doorID = self:GetDSDoorID(door)
    if (not doorID) then return false end

    local st = self:GetOrCreateDSDoorState(doorID)
    st.sparks = wantSparks and true or false

    self:ApplyDSDoorInaccessibleState(door, st)
    self:SaveData()
    return true
end

-- ---------------------------------------------------------------------------
-- Systems Toolkit / Admin Door Tool helpers
-- ---------------------------------------------------------------------------

function PLUGIN:GetHackUnlockedSkillRequired(lock)
    if (not lock) then return self.TOOLKIT_HACK_DEFAULT_UNLOCKED_SKILL end

    return math.max(tonumber(lock.hackUnlockedSkillRequired) or self.TOOLKIT_HACK_DEFAULT_UNLOCKED_SKILL, 0)
end

function PLUGIN:DoorHasValidLockInstalled(door)
    if (not IsValid(door)) then return false, nil end

    local lock = self:GetDoorLock(door, self.lockTypes.DIGILOCK) or self:GetDoorLock(door, self.lockTypes.DEADLOCK)

    if (not lock) then return false, nil end
    if (lock.wasDestroyed) then return false, nil end

    if (lock.type == self.lockTypes.DEADLOCK) then
        if (lock.deadlockHealth and lock.deadlockHealth <= 0) then return false, nil end
    end

    return true, lock
end

function PLUGIN:IsDoorPhysicallyLocked(door, lock)
    if (lock and lock.isLocked) then return true end

    if (self:IsDSDoor(door)) then
        return door:GetNWBool("Locked", false)
    end

    if (door:IsDoor() and door.GetInternalVariable) then
        local locked = door:GetInternalVariable("m_bLocked")

        if (locked == true or locked == 1) then return true end
    end

    return false
end

function PLUGIN:GetToolkitHackSkillRequired(door, lock, hasLock, isLocked)
    if (isLocked) then
        if (hasLock) then return 15 end

        return 10
    end

    if (hasLock) then
        return self:GetHackUnlockedSkillRequired(lock)
    end

    return 15
end

function PLUGIN:GetToolkitHackDuration(isLocked)
    if (isLocked) then return self.TOOLKIT_HACK_LOCKED_TIME end

    return self.TOOLKIT_HACK_UNLOCKED_TIME
end

function PLUGIN:RunToolkitTimedAction(client, targetEnt, duration, actionText, onSuccess)
    if (not SERVER or not IsValid(client) or not IsValid(targetEnt) or not isfunction(onSuccess)) then return false end

    duration = math.max(tonumber(duration) or 1, 0.1)
    actionText = actionText or "Working..."

    local function clearHackingIndicator()
        if (IsValid(client) and client:GetNetVar("ixChatActivityIndicator") == "chatHacking") then
            client:SetNetVar("ixChatActivityIndicator", nil)
        end
    end

    -- Overhead "Hacking..." for other players while the toolkit stare timer runs.
    client:SetNetVar("ixChatActivityIndicator", "chatHacking")
    client:SetAction(actionText, duration)

    client:DoStaredAction(targetEnt, function()
        clearHackingIndicator()
        client:SetAction()

        if (IsValid(client) and IsValid(targetEnt)) then
            onSuccess(client, targetEnt)
        end
    end, duration, function()
        clearHackingIndicator()
        client:SetAction()
    end)

    return true
end

function PLUGIN:ApplyToolkitHackDoorState(door, client, wantLocked)
    if (not IsValid(door)) then return end

    wantLocked = wantLocked and true or false

    local hasLock, lock = self:DoorHasValidLockInstalled(door)

    if (hasLock and lock) then
        self:SetLockState(lock.lockID, wantLocked, client, "toolkit_hack")
        return
    end

    if (self:IsDSDoor(door)) then
        self:ApplyDSDoorLockedState(door, wantLocked)
        return
    end

    if (door:IsDoor()) then
        door:Fire(wantLocked and "lock" or "unlock")

        local partner = door.GetDoorPartner and door:GetDoorPartner() or nil

        if (IsValid(partner)) then
            partner:Fire(wantLocked and "lock" or "unlock")
        end
    end
end

function PLUGIN:ForceDoorUnlocked(door, client)
    self:ApplyToolkitHackDoorState(door, client, false)
end

function PLUGIN:ToolkitHackDoor(client, door, wantLocked)
    if (not IsValid(client) or not IsValid(door)) then return false end

    wantLocked = wantLocked and true or false

    local character = client:GetCharacter()

    if (not character) then return false end

    if (self:IsDSDoor(door) and door:GetNWBool(self.DS_DOOR_NW_INACCESSIBLE, false)) then
        client:Notify("This door's control systems are disabled.")
        return false
    end

    local hasLock, lock = self:DoorHasValidLockInstalled(door)
    local isLocked = self:IsDoorPhysicallyLocked(door, lock)

    if (wantLocked == isLocked) then
        client:Notify(wantLocked and "Door is already locked." or "Door is already unlocked.")
        return false
    end

    local skillReq = self:GetToolkitHackSkillRequired(door, lock, hasLock, isLocked)
    local hacking = self:GetSubskillDisplayTotal(character, "hacking")

    if (hacking < skillReq) then
        client:Notify(string.format("Not enough hacking. (Need %d)", skillReq))
        return false
    end

    local duration = self:GetToolkitHackDuration(isLocked)
    local actionText = wantLocked and "Securing door..." or "Hacking lock..."

    self:RunToolkitTimedAction(client, door, duration, actionText, function(ply, ent)
        PLUGIN:ApplyToolkitHackDoorState(ent, ply, wantLocked)
        ply:Notify(wantLocked and "Door hacked locked." or "Door hacked open.")
        PLUGIN:LogLock(ply, PLUGIN:BuildLockLog("TOOLKIT_HACK", lock or ent, "locked", wantLocked and "1" or "0", "skill", skillReq))
    end)

    return true
end

function PLUGIN:ToolkitDisableDSDoor(client, door, wantDestroying)
    if (not IsValid(client) or not IsValid(door) or not self:IsDSDoor(door)) then return false end

    local character = client:GetCharacter()

    if (not character) then return false end

    if (door:GetNWBool(self.DS_DOOR_NW_INACCESSIBLE, false)) then return false end

    local hacking = self:GetSubskillDisplayTotal(character, "hacking")
    local skillReq = wantDestroying and 30 or 15

    if (hacking < skillReq) then
        client:Notify(string.format("Not enough hacking. (Need %d)", skillReq))
        return false
    end

    local actionText = wantDestroying and "Destroying locking system..." or "Disabling door..."

    self:RunToolkitTimedAction(client, door, self.TOOLKIT_DISABLE_TIME, actionText, function(ply, ent)
        if (PLUGIN:DSDoorToolkitDisable(ent, wantDestroying)) then
            ply:Notify(wantDestroying and "Locking system destroyed." or "Door disabled.")
        end
    end)

    return true
end

function PLUGIN:ToolkitRepairDSDoor(client, door, wantFullRepair)
    if (not IsValid(client) or not IsValid(door) or not self:IsDSDoor(door)) then return false end

    local character = client:GetCharacter()

    if (not character) then return false end

    if (not door:GetNWBool(self.DS_DOOR_NW_INACCESSIBLE, false)) then return false end

    if (door:GetNWBool(self.DS_DOOR_NW_INACCESSIBLE_ADMIN, false)) then
        client:Notify("This door is locked down by an admin action.")
        return false
    end

    local wantFullRepair = wantFullRepair and true or false
    local lockDestroyed = door:GetNWBool(self.DS_DOOR_NW_SPARKS, false)

    if (wantFullRepair and not lockDestroyed) then
        client:Notify("The locking system is not destroyed.")
        return false
    end

    if (not wantFullRepair and lockDestroyed) then
        client:Notify("The locking system is destroyed — use Repair Locking System.")
        return false
    end

    if (not self:ToolkitCanRepairDSDoor(character, wantFullRepair)) then
        if (wantFullRepair) then
            client:Notify(string.format("Not enough hacking/systems (need 30) or repair (need %d).", self.TOOLKIT_REPAIR_SUBSKILL_MIN))
        else
            client:Notify(string.format("Not enough hacking/systems (need 15) or repair (need %d).", self.TOOLKIT_REPAIR_SUBSKILL_MIN))
        end

        return false
    end

    local actionText = wantFullRepair and "Repairing locking system..." or "Enabling door..."

    self:RunToolkitTimedAction(client, door, self.TOOLKIT_REPAIR_TIME, actionText, function(ply, ent)
        if (PLUGIN:DSDoorToolkitRepair(ent)) then
            ply:Notify(wantFullRepair and "Locking system repaired." or "Door enabled.")
        end
    end)

    return true
end

--- Admin lock/unlock: physical door state only — does not change locksystem records or SaveData.
function PLUGIN:AdminToolApplyDoorLockState(door, wantLocked)
    if (not IsValid(door)) then return end

    wantLocked = wantLocked and true or false

    if (self:IsDSDoor(door)) then
        self:ApplyDSDoorLockedState(door, wantLocked)

        if (door.SetLocked) then
            door:SetLocked(wantLocked)
        end

        return
    end

    if (door:IsDoor()) then
        door:Fire(wantLocked and "lock" or "unlock")

        local partner = door.GetDoorPartner and door:GetDoorPartner() or nil

        if (IsValid(partner)) then
            partner:Fire(wantLocked and "lock" or "unlock")
        end
    end
end

function PLUGIN:AdminToolLockDoor(client, door)
    if (not IsValid(client) or not IsValid(door)) then return false end
    if (not isAdmin(client)) then return false end

    local hasLock, lock = self:DoorHasValidLockInstalled(door)

    if (self:IsDoorPhysicallyLocked(door, lock)) then
        client:Notify("Door is already locked.")
        return false
    end

    self:AdminToolApplyDoorLockState(door, true)
    client:Notify("Door locked.")
    self:LogLock(client, self:BuildLockLog("ADMIN_TOOL_LOCK", door))

    return true
end

function PLUGIN:AdminToolUnlockDoor(client, door)
    if (not IsValid(client) or not IsValid(door)) then return false end
    if (not isAdmin(client)) then return false end

    local hasLock, lock = self:DoorHasValidLockInstalled(door)

    if (not self:IsDoorPhysicallyLocked(door, lock)) then
        client:Notify("Door is already unlocked.")
        return false
    end

    self:AdminToolApplyDoorLockState(door, false)
    client:Notify("Door unlocked.")
    self:LogLock(client, self:BuildLockLog("ADMIN_TOOL_UNLOCK", door))

    return true
end

--- Equipment lockers (containersplus): cannot be secured while the lid body is physically removed (FSM state 2).
function PLUGIN:LockerHasLidRemoved(ent)
    return IsValid(ent) and ent:GetClass() == "ix_contplus_locker"
        and isfunction(ent.GetLockerState)
        and ent:GetLockerState() == 2
end

--- True if any target entity controlled by this lock is a locker with its lid removed.
function PLUGIN:LockTargetsLockerWithLidOff(lockData)
    if (not istable(lockData)) then return false end
    local doorIDs = lockData.doorIDs or (lockData.doorID and {lockData.doorID} or {})
    for _, doorID in ipairs(doorIDs) do
        local door = self:GetDoorFromID(doorID)
        if (self:LockerHasLidRemoved(door)) then
            return true
        end
    end
    return false
end

function PLUGIN:IsValidLockTarget(ent)
    if (not IsValid(ent)) then return false end
    if (ent:IsDoor()) then return true end
    if (self:IsDSDoor(ent)) then return true end
    if (not self:IsContainerEntity(ent)) then return false end
    if (self:LockerHasLidRemoved(ent)) then return false end
    return true
end

function PLUGIN:IsContainerLockID(targetID)
    return targetID and targetID <= -self.CONTAINER_LOCK_ID_OFFSET
end

function PLUGIN:GetContainerInventoryID(ent)
    if (not self:IsContainerEntity(ent)) then return end

    local id = ent.GetID and ent:GetID() or 0
    if (id and id > 0) then
        return id
    end

    return ent.ixLockInvID
end

function PLUGIN:GetLockTargetID(ent)
    if (not IsValid(ent)) then return end

    if (ent:IsDoor()) then
        return self:GetDoorID(ent)
    end

    if (self:IsDSDoor(ent)) then
        return self:GetDSDoorID(ent)
    end

    if (self:IsContainerEntity(ent)) then
        local invID = self:GetContainerInventoryID(ent)
        if (invID and invID > 0) then
            local lockID = -(self.CONTAINER_LOCK_ID_OFFSET + invID)
            ent.ixDoorLockID = lockID
            return lockID
        end
    end
end

function PLUGIN:GetContainerFromLockID(targetID)
    if (not self:IsContainerLockID(targetID)) then return end

    local invID = -(targetID + self.CONTAINER_LOCK_ID_OFFSET)
    if (invID <= 0) then return end

    for cls in pairs(self.CONTAINER_CLASSES) do
        for _, ent in ipairs(ents.FindByClass(cls)) do
            if (IsValid(ent) and self:GetContainerInventoryID(ent) == invID) then
                return ent
            end
        end
    end
end

function PLUGIN:LockContainerEntity(ent, lockID)
    if (not self:IsContainerEntity(ent)) then return end
    if (self:LockerHasLidRemoved(ent)) then return end

    ent.ixDoorLockedByLock = lockID
    if (ent.SetLocked) then
        ent:SetLocked(true)
    end
end

function PLUGIN:UnlockContainerEntity(ent, lockID)
    if (not self:IsContainerEntity(ent)) then return end

    if (ent.ixDoorLockedByLock == lockID) then
        ent.ixDoorLockedByLock = nil
    end

    if (ent.SetLocked) then
        ent:SetLocked(false)
    end
end

-- Helper: get a stable numeric ID for a door entity.
-- For map doors, uses MapCreationID. For dynamically spawned doors (Door Tool), uses a custom ID system.
-- For double doors, both leaves are mapped to the same ID.
function PLUGIN:GetDoorID(door)
    if (not IsValid(door) or not door:IsDoor()) then return end

    -- Try MapCreationID first (for map-spawned doors)
    local id = door:MapCreationID()

    -- If no MapCreationID (Door Tool doors), use custom ID system
    if (not id or id <= 0) then
        -- Check if door already has a custom ID stored
        if (not door.ixDoorLockID) then
            -- Generate a stable unique ID based on entity index
            -- Use negative numbers to distinguish from map IDs
            -- Entity index is stable for the lifetime of the entity
            door.ixDoorLockID = -door:EntIndex()
        end
        id = door.ixDoorLockID
    end

    local partner = door.GetDoorPartner and door:GetDoorPartner() or nil
    if (IsValid(partner)) then
        local pid = nil
        
        -- Try MapCreationID for partner
        if (partner.MapCreationID) then
            pid = partner:MapCreationID()
        end
        
        -- If no MapCreationID, use custom ID
        if (not pid or pid <= 0) then
            if (not partner.ixDoorLockID) then
                partner.ixDoorLockID = -partner:EntIndex()
            end
            pid = partner.ixDoorLockID
        end
        
        if (pid and (not id or pid < id)) then
            id = pid
            -- Ensure both doors share the same ID
            door.ixDoorLockID = id
            partner.ixDoorLockID = id
        end
    end

    if (id) then
        return id
    end
end

function PLUGIN:GetDSDoorID(ent)
    if (not IsValid(ent) or not self:IsDSDoor(ent)) then return end

    local id = ent:MapCreationID()

    if (not id or id <= 0) then
        if (not ent.ixDoorLockID) then
            ent.ixDoorLockID = -ent:EntIndex()
        end

        id = ent.ixDoorLockID
    end

    return id
end

-- ---------------------------------------------------------------------------
-- Entity diagnostics (/DoorLockInfo, /doorlockinfo)
-- ---------------------------------------------------------------------------

function PLUGIN:FindEntityFromTrace(client, maxDist)
    if (not IsValid(client)) then return end

    maxDist = maxDist or 8192

    local trace = util.TraceLine({
        start = client:GetShootPos(),
        endpos = client:GetShootPos() + client:GetAimVector() * maxDist,
        filter = client,
    })

    if (not trace.Hit or not IsValid(trace.Entity)) then
        return nil, trace
    end

    return trace.Entity, trace
end

function PLUGIN:DiagLine(lines, text)
    lines[#lines + 1] = text
end

function PLUGIN:DiagSection(lines, title)
    self:DiagLine(lines, "")
    self:DiagLine(lines, "=== " .. title .. " ===")
end

function PLUGIN:DiagFormatVector(vec)
    if (not vec) then return "N/A" end
    return string.format("(%.2f, %.2f, %.2f)", vec.x, vec.y, vec.z)
end

function PLUGIN:DiagFormatAngle(ang)
    if (not ang) then return "N/A" end
    return string.format("(%.2f, %.2f, %.2f)", ang.p, ang.y, ang.r)
end

function PLUGIN:DiagSafeToString(value)
    if (value == nil) then return "N/A" end
    if (isvector(value)) then return self:DiagFormatVector(value) end
    if (isangle(value)) then return self:DiagFormatAngle(value) end
    if (istable(value)) then return util.TableToJSON(value, true) or "(table)" end
    return tostring(value)
end

function PLUGIN:DiagCollectKeyValues(ent)
    local keyValues = {}
    local outputs = {}

    if (not IsValid(ent) or not ent.GetKeyValues) then
        return keyValues, outputs
    end

    local raw = ent:GetKeyValues() or {}

    for key, value in SortedPairs(raw) do
        local keyStr = tostring(key)
        local line = self:DiagSafeToString(value)

        if (line ~= "" and line ~= "N/A") then
            if (keyStr:sub(1, 2) == "On" or keyStr:sub(1, 3) == "on_") then
                outputs[#outputs + 1] = {key = keyStr, value = line}
            else
                keyValues[#keyValues + 1] = {key = keyStr, value = line}
            end
        end
    end

    return keyValues, outputs
end

function PLUGIN:DiagFindMapReferences(ent, maxResults)
    local results = {}
    local needles = {}

    local targetName = ent:GetName() or ""
    if (targetName ~= "") then
        needles[#needles + 1] = targetName:lower()
    end

    local mapID = ent.MapCreationID and ent:MapCreationID() or 0
    if (mapID and mapID > 0) then
        needles[#needles + 1] = tostring(mapID)
    end

    if (#needles == 0) then
        return results
    end

    for _, other in ipairs(ents.GetAll()) do
        if (#results >= maxResults) then break end
        if (not IsValid(other) or other == ent) then continue end

        local otherName = other:GetName() or ""
        if (otherName ~= "" and otherName:lower() == targetName:lower() and targetName ~= "") then
            results[#results + 1] = {
                kind = "name_match",
                ent = other,
                field = "targetname",
                value = otherName,
            }
        end

        local parent = other:GetParent()
        if (IsValid(parent) and parent == ent) then
            results[#results + 1] = {
                kind = "parent",
                ent = other,
                field = "parent",
                value = other:GetClass(),
            }
        end

        if (other.GetKeyValues) then
            local kv = other:GetKeyValues() or {}

            for key, value in pairs(kv) do
                if (#results >= maxResults) then break end

                local valueStr = self:DiagSafeToString(value):lower()
                local keyStr = tostring(key)

                for _, needle in ipairs(needles) do
                    if (valueStr ~= "" and string.find(valueStr, needle, 1, true)) then
                        results[#results + 1] = {
                            kind = "keyvalue",
                            ent = other,
                            field = keyStr,
                            value = self:DiagSafeToString(value),
                        }
                        break
                    end
                end
            end
        end
    end

    return results
end

function PLUGIN:DiagSearchLuaFiles(dir, pathID, needles, hits, state)
    if (not istable(state)) then return end
    if (state.filesChecked >= state.maxFiles or #hits >= state.maxHits) then return end

    local files, folders = file.Find(dir .. "/*", pathID)
    files = files or {}
    folders = folders or {}

    for _, fileName in ipairs(files) do
        if (state.filesChecked >= state.maxFiles or #hits >= state.maxHits) then break end
        if (fileName:sub(-4) ~= ".lua") then continue end

        local fullPath = dir .. "/" .. fileName
        local content = file.Read(fullPath, pathID)

        state.filesChecked = state.filesChecked + 1

        if (content) then
            local lowerContent = string.lower(content)

            for _, needle in ipairs(needles) do
                if (needle and needle ~= "" and #needle >= 2) then
                    local lowerNeedle = string.lower(needle)

                    if (string.find(lowerContent, lowerNeedle, 1, true)) then
                        hits[#hits + 1] = {
                            path = fullPath,
                            needle = needle,
                        }
                        break
                    end
                end
            end
        end
    end

    for _, folderName in ipairs(folders) do
        if (state.filesChecked >= state.maxFiles or #hits >= state.maxHits) then break end
        if (folderName == "." or folderName == "..") then continue end

        self:DiagSearchLuaFiles(dir .. "/" .. folderName, pathID, needles, hits, state)
    end
end

function PLUGIN:DiagFindLuaReferences(ent, maxHits)
    local hits = {}
    local needles = {}
    local mapName = game.GetMap() or ""

    local targetName = ent:GetName() or ""
    if (targetName ~= "") then
        needles[#needles + 1] = targetName
    end

    local mapID = ent.MapCreationID and ent:MapCreationID() or 0
    if (mapID and mapID > 0) then
        needles[#needles + 1] = tostring(mapID)
        needles[#needles + 1] = "ents.GetMapCreatedEntity(" .. mapID .. ")"
    end

    needles[#needles + 1] = ent:GetClass()

    local model = ent:GetModel() or ""
    if (model ~= "") then
        needles[#needles + 1] = model
        local shortModel = string.GetFileFromFilename(model)
        if (shortModel and shortModel ~= model) then
            needles[#needles + 1] = shortModel
        end
    end

    needles[#needles + 1] = "MarkAsDSDoor"
    needles[#needles + 1] = "ixIsDSDoor"

    local state = {
        filesChecked = 0,
        maxFiles = 250,
        maxHits = maxHits or 25,
    }

    local roots = {
        {"lua", "LUA"},
        {"data/maplua", "DATA"},
    }

    local gmFolder = (Schema and Schema.folder) or "gamemodes/signalis_rp"
    roots[#roots + 1] = {gmFolder, "LUA"}
    roots[#roots + 1] = {gmFolder .. "/schema", "LUA"}
    roots[#roots + 1] = {gmFolder .. "/plugins", "LUA"}

    if (mapName ~= "") then
        roots[#roots + 1] = {"maps/" .. mapName, "LUA"}
        roots[#roots + 1] = {gmFolder .. "/maps/" .. mapName, "LUA"}
        roots[#roots + 1] = {"data/maplua/" .. mapName, "DATA"}
    end

    for _, root in ipairs(roots) do
        if (#hits >= state.maxHits or state.filesChecked >= state.maxFiles) then break end
        self:DiagSearchLuaFiles(root[1], root[2], needles, hits, state)
    end

    return hits, state.filesChecked
end

function PLUGIN:DeliverDiagnosticInfo(client, lines)
    local header = "=== LOCK TARGET DIAGNOSTIC INFO (Requested by " .. (IsValid(client) and client:Name() or "?") .. ") ==="

    print(header)
    for _, line in ipairs(lines) do
        print(line)
    end
    print("==========================================")

    if (IsValid(client)) then
        client:PrintMessage(HUD_PRINTCONSOLE, header .. "\n")

        for _, line in ipairs(lines) do
            client:PrintMessage(HUD_PRINTCONSOLE, line .. "\n")
        end

        client:PrintMessage(HUD_PRINTCONSOLE, "==========================================\n")
    end
end

function PLUGIN:BuildEntityDiagnosticInfo(client)
    local lines = {}
    local ent, trace = self:FindEntityFromTrace(client)

    if (not IsValid(ent)) then
        self:DiagLine(lines, "No valid entity under crosshair.")

        if (trace and trace.HitWorld) then
            self:DiagLine(lines, "Trace hit world geometry at " .. self:DiagFormatVector(trace.HitPos))
        elseif (trace) then
            self:DiagLine(lines, "Trace reached " .. self:DiagFormatVector(trace.HitPos) .. " with no entity.")
        end

        return lines
    end

    self:DiagLine(lines, "=== LOCK TARGET DIAGNOSTIC INFORMATION ===")
    self:DiagLine(lines, "Map: " .. (game.GetMap() or "?"))
    self:DiagLine(lines, "Trace HitPos: " .. self:DiagFormatVector(trace and trace.HitPos))
    self:DiagLine(lines, "Trace HitNormal: " .. self:DiagFormatVector(trace and trace.HitNormal))

    self:DiagSection(lines, "ENTITY")
    self:DiagLine(lines, "Class: " .. ent:GetClass())
    self:DiagLine(lines, "Model: " .. (ent:GetModel() or "N/A"))
    self:DiagLine(lines, "Name / Targetname: " .. ((ent:GetName() ~= "") and ent:GetName() or "(none)"))
    self:DiagLine(lines, "EntIndex: " .. tostring(ent:EntIndex()))

    local mapID = ent.MapCreationID and ent:MapCreationID() or 0
    self:DiagLine(lines, "MapCreationID: " .. tostring((mapID and mapID > 0) and mapID or "N/A / dynamic"))

    if (mapID and mapID > 0) then
        local resolved = ents.GetMapCreatedEntity(mapID)
        self:DiagLine(lines, "GetMapCreatedEntity: " .. (IsValid(resolved) and (resolved == ent and "this entity" or resolved:GetClass() .. "#" .. resolved:EntIndex()) or "not found"))
    end

    self:DiagLine(lines, "Position: " .. self:DiagFormatVector(ent:GetPos()))
    self:DiagLine(lines, "Angles: " .. self:DiagFormatAngle(ent:GetAngles()))
    self:DiagLine(lines, "Mins/Maxs: " .. self:DiagFormatVector(ent:OBBMins()) .. " / " .. self:DiagFormatVector(ent:OBBMaxs()))
    self:DiagLine(lines, "Solid: " .. tostring(ent:GetSolid()))
    self:DiagLine(lines, "Collision Group: " .. tostring(ent:GetCollisionGroup()))
    self:DiagLine(lines, "MoveType: " .. tostring(ent:GetMoveType()))
    self:DiagLine(lines, "Skin: " .. tostring(ent:GetSkin() or 0))

    if (ent.GetCreator and IsValid(ent:GetCreator())) then
        self:DiagLine(lines, "Creator: " .. ent:GetCreator():Name())
    end

    self:DiagSection(lines, "LOCKSYSTEM EVALUATION")
    self:DiagLine(lines, "IsDoor(): " .. tostring(ent:IsDoor()))
    self:DiagLine(lines, "IsDSDoorEntity(): " .. tostring(self:IsDSDoorEntity(ent)))
    self:DiagLine(lines, "IsValidLockTarget(): " .. tostring(self:IsValidLockTarget(ent)))
    self:DiagLine(lines, "IsContainerEntity(): " .. tostring(self:IsContainerEntity(ent)))
    self:DiagLine(lines, "DSDoor class match: " .. tostring(self.DSDOOR_CLASSES and self.DSDOOR_CLASSES[ent:GetClass()] == true or false))
    self:DiagLine(lines, "DSDoor model match: " .. tostring(self:IsDSDoorModel(ent:GetModel())))
    self:DiagLine(lines, "DSDoor sequences (open+close): " .. tostring(self:EntityHasDoorSequences(ent)))
    self:DiagLine(lines, "ixIsDSDoor flag: " .. tostring(ent.ixIsDSDoor))
    self:DiagLine(lines, "ixDoorLockID: " .. tostring(ent.ixDoorLockID or "N/A"))
    self:DiagLine(lines, "ixDoorLockedByLock: " .. tostring(ent.ixDoorLockedByLock or "N/A"))
    self:DiagLine(lines, "GetDoorID(): " .. tostring(self:GetDoorID(ent) or "N/A"))
    self:DiagLine(lines, "GetDSDoorID(): " .. tostring(self:GetDSDoorID(ent) or "N/A"))
    self:DiagLine(lines, "GetLockTargetID(): " .. tostring(self:GetLockTargetID(ent) or "N/A"))

    if (self:LockerHasLidRemoved(ent)) then
        self:DiagLine(lines, "Locker lid: REMOVED (cannot lock)")
    elseif (ent.GetLockerState) then
        self:DiagLine(lines, "Locker state: " .. tostring(ent:GetLockerState()))
    end

    if (ent.IsDoor and ent:IsDoor()) then
        self:DiagLine(lines, "IsLocked(): " .. tostring(ent:IsLocked() or false))

        local doorState = ent.GetInternalVariable and ent:GetInternalVariable("m_eDoorState")
        if (doorState ~= nil) then
            self:DiagLine(lines, "m_eDoorState: " .. tostring(doorState))
        end

        local partner = ent.GetDoorPartner and ent:GetDoorPartner() or nil
        if (IsValid(partner)) then
            self:DiagLine(lines, "Door partner: " .. partner:GetClass() .. "#" .. partner:EntIndex())
        end
    end

    if (ent.GetSequenceCount and ent:GetSequenceCount() > 0) then
        self:DiagSection(lines, "ANIMATION")
        self:DiagLine(lines, "Sequence count: " .. tostring(ent:GetSequenceCount()))
        self:DiagLine(lines, "Current sequence: " .. tostring(ent:GetSequence()) .. " (" .. tostring(ent:GetSequenceName(ent:GetSequence()) or "?") .. ")")
        self:DiagLine(lines, "Cycle: " .. string.format("%.3f", ent:GetCycle() or 0))
        self:DiagLine(lines, "Playback rate: " .. tostring(ent:GetPlaybackRate() or 0))

        local handleBone = ent:LookupBone("handle")
        self:DiagLine(lines, "Handle bone index: " .. tostring(handleBone or "N/A"))

        local listed = 0
        for i = 0, math.min(ent:GetSequenceCount() - 1, 15) do
            local seqName = ent:GetSequenceName(i)
            if (seqName and seqName ~= "") then
                self:DiagLine(lines, "  Seq " .. i .. ": " .. seqName)
                listed = listed + 1
            end
        end

        if (ent:GetSequenceCount() > listed) then
            self:DiagLine(lines, "  ... (" .. tostring(ent:GetSequenceCount() - listed) .. " more sequences)")
        end
    end

    self:DiagSection(lines, "ATTACHED LOCK ENTITIES")
    if (IsValid(ent.ixDeadlock)) then
        self:DiagLine(lines, "ixDeadlock: " .. ent.ixDeadlock:GetClass() .. "#" .. ent.ixDeadlock:EntIndex() .. " lockID=" .. tostring(ent.ixDeadlock.GetLockID and ent.ixDeadlock:GetLockID() or "?"))
    else
        self:DiagLine(lines, "ixDeadlock: none")
    end

    if (IsValid(ent.ixLock)) then
        self:DiagLine(lines, "ixLock (padlock): " .. ent.ixLock:GetClass() .. "#" .. ent.ixLock:EntIndex())
    else
        self:DiagLine(lines, "ixLock (padlock): none")
    end

    self:DiagSection(lines, "LOCK PLUGIN DATA")
    local hasLocks = false

    for _, lockType in ipairs({self.lockTypes.DIGILOCK, self.lockTypes.DEADLOCK}) do
        local lock = self:GetDoorLock(ent, lockType)

        if (lock) then
            hasLocks = true
            self:DiagLine(lines, string.format("[%s] id=%s mode=%s locked=%s", lockType, lock.lockID, lock.mode or "?", tostring(lock.isLocked)))

            if (lock.mode == self.lockModes.KEYCARD) then
                self:DiagLine(lines, "  keycards: " .. tostring(#(lock.keycards or {})))
            elseif (lock.mode == self.lockModes.BIOMETRIC) then
                local bioCount = 0
                for _ in pairs(lock.authorizedBiometric or {}) do bioCount = bioCount + 1 end
                self:DiagLine(lines, "  biometric users: " .. tostring(bioCount))
            end
        end
    end

    if (not hasLocks) then
        self:DiagLine(lines, "No digilock/deadlock plugin entries on this target.")
    end

    self:DiagSection(lines, "PARENT / CHILDREN")
    local parent = ent:GetParent()

    if (IsValid(parent)) then
        self:DiagLine(lines, "Parent: " .. parent:GetClass() .. "#" .. parent:EntIndex() .. " name=" .. (parent:GetName() ~= "" and parent:GetName() or "(none)"))

        local ancestor = parent:GetParent()
        local depth = 0

        while (IsValid(ancestor) and depth < 8) do
            self:DiagLine(lines, "  ancestor " .. (depth + 1) .. ": " .. ancestor:GetClass() .. "#" .. ancestor:EntIndex())
            ancestor = ancestor:GetParent()
            depth = depth + 1
        end
    else
        self:DiagLine(lines, "Parent: none")
    end

    local children = ent.GetChildren and ent:GetChildren() or nil

    if (children and #children > 0) then
        for i, child in ipairs(children) do
            if (IsValid(child)) then
                self:DiagLine(lines, string.format("Child %d: %s#%d model=%s", i, child:GetClass(), child:EntIndex(), child:GetModel() or "N/A"))
            end
        end
    else
        self:DiagLine(lines, "Children: none")
    end

    local keyValues, outputs = self:DiagCollectKeyValues(ent)

    self:DiagSection(lines, "HAMMER KEYVALUES")
    if (#keyValues > 0) then
        for _, row in ipairs(keyValues) do
            self:DiagLine(lines, row.key .. " = " .. row.value)
        end
    else
        self:DiagLine(lines, "No keyvalues exposed (dynamic entity or none set).")
    end

    self:DiagSection(lines, "HAMMER OUTPUTS (On* keyvalues)")
    if (#outputs > 0) then
        for _, row in ipairs(outputs) do
            self:DiagLine(lines, row.key .. " -> " .. row.value)
        end
    else
        self:DiagLine(lines, "No On* output keyvalues found on this entity.")
    end

    self:DiagSection(lines, "MAP ENTITY REFERENCES")
    local refs = self:DiagFindMapReferences(ent, 40)

    if (#refs > 0) then
        for _, ref in ipairs(refs) do
            local other = ref.ent
            self:DiagLine(lines, string.format("%s via %s = %s (%s#%d)", ref.kind, ref.field, ref.value, other:GetClass(), other:EntIndex()))
        end
    else
        self:DiagLine(lines, "No other map entities reference this targetname/map ID in scanned keyvalues.")
    end

    self:DiagSection(lines, "PROJECT LUA REFERENCES")
    local luaHits, filesChecked = self:DiagFindLuaReferences(ent, 25)

    self:DiagLine(lines, "Scanned up to " .. tostring(filesChecked) .. " .lua files.")

    if (#luaHits > 0) then
        for _, hit in ipairs(luaHits) do
            self:DiagLine(lines, hit.path .. " (matched: " .. hit.needle .. ")")
        end
    else
        self:DiagLine(lines, "No project .lua files matched this entity's name, map ID, class, or model.")
    end

    self:DiagSection(lines, "NOTES")
    if (not self:IsValidLockTarget(ent)) then
        self:DiagLine(lines, "- Not a valid lock target. Use prop_animatable, prop_dynamic with open/close sequences, deadspace models, or MarkAsDSDoor(ent).")
    elseif (self:IsDSDoorEntity(ent) and not ent:IsDoor()) then
        self:DiagLine(lines, "- DS/custom door: lock/unlock uses LocksystemLockDSDoor hook + ixDoorLockedByLock (not Fire lock/unlock).")
    end

    return lines
end

-- Helper: generate a stable lockID string.
function PLUGIN:GenerateLockID(doorID, lockType)
    return string.format("%s:%s:%s", game.GetMap() or "map", tostring(doorID or 0), lockType or "unknown")
end

function PLUGIN:GetLock(lockID)
    return self.locks[lockID]
end

function PLUGIN:GetDoorLock(door, lockType)
    local doorID = self:GetLockTargetID(door)
    if (not doorID) then return end

    local entry = self.doorIndex[doorID]
    if (not entry) then return end

    if (lockType == self.lockTypes.DIGILOCK) then
        return self.locks[entry.digilock]
    elseif (lockType == self.lockTypes.DEADLOCK) then
        return self.locks[entry.deadlock]
    end
end

local function ensureSet(tableObj, key)
    if (not tableObj[key]) then
        tableObj[key] = {}
    end
    return tableObj[key]
end

-- Register a newly created lock in memory and index it.
function PLUGIN:RegisterLock(lockData)
    local lockID = lockData.lockID
    self.locks[lockID] = lockData

    -- Support multiple doors: register lock for all doorIDs
    local doorIDs = lockData.doorIDs or {lockData.doorID} -- Backward compatibility
    
    for _, doorID in ipairs(doorIDs) do
        if (doorID) then
            self.doorIndex[doorID] = self.doorIndex[doorID] or {}

            if (lockData.type == self.lockTypes.DIGILOCK) then
                self.doorIndex[doorID].digilock = lockID
            elseif (lockData.type == self.lockTypes.DEADLOCK) then
                self.doorIndex[doorID].deadlock = lockID
            end
        end
    end

    self:SaveData()

    if (ix.contplus and ix.contplus.RefreshLockerLockNW) then
        for _, doorID in ipairs(doorIDs) do
            local ent = self:GetDoorFromID(doorID)
            if (IsValid(ent) and ent:GetClass() == "ix_contplus_locker") then
                ix.contplus.RefreshLockerLockNW(ent)
            end
        end
    end
end

-- Remove a lock from memory and door index. Does not touch entities.
function PLUGIN:UnregisterLock(lockID)
    local data = self.locks[lockID]
    if (not data) then return end

    local refreshDoorIDs = data.doorIDs or {data.doorID}

    -- Support multiple doors: unregister from all doorIDs
    local doorIDs = data.doorIDs or {data.doorID} -- Backward compatibility
    
    for _, doorID in ipairs(doorIDs) do
        if (doorID and self.doorIndex[doorID]) then
            if (self.doorIndex[doorID].digilock == lockID) then
                self.doorIndex[doorID].digilock = nil
            end
            if (self.doorIndex[doorID].deadlock == lockID) then
                self.doorIndex[doorID].deadlock = nil
            end
            if (not next(self.doorIndex[doorID])) then
                self.doorIndex[doorID] = nil
            end
        end
    end

    self.locks[lockID] = nil
    self:SaveData()

    if (ix.contplus and ix.contplus.RefreshLockerLockNW) then
        for _, doorID in ipairs(refreshDoorIDs) do
            local ent = self:GetDoorFromID(doorID)
            if (IsValid(ent) and ent:GetClass() == "ix_contplus_locker") then
                ix.contplus.RefreshLockerLockNW(ent)
            end
        end
    end
end

-- Helper: fetch door entity from stored doorID.
function PLUGIN:GetDoorFromID(doorID)
    if (not doorID) then return end

    local container = self:GetContainerFromLockID(doorID)
    if (IsValid(container)) then
        return container
    end
    
    -- Try map entity first (for map-spawned doors with positive IDs)
    if (doorID > 0) then
        local ent = ents.GetMapCreatedEntity(doorID)
        if (IsValid(ent) and (ent:IsDoor() or self:IsDSDoor(ent))) then
            return ent
        end
    end
    
    -- For custom IDs (Door Tool doors with negative IDs), search all doors
    if (doorID < 0) then
        for _, ent in ipairs(ents.GetAll()) do
            if (IsValid(ent) and (ent:IsDoor() or self:IsDSDoor(ent)) and ent.ixDoorLockID == doorID) then
                return ent
            end
        end
    end
end

-- Lock / unlock helpers that affect the door entity.
function PLUGIN:LockDoorEntity(door, lockID)
    if (not IsValid(door)) then return end

    if (self:IsContainerEntity(door)) then
        self:LockContainerEntity(door, lockID)
        return
    end

    if (self:IsDSDoor(door)) then
        door.ixDoorLockedByLock = lockID
        self:ApplyDSDoorLockedState(door, true)
        hook.Run("LocksystemLockDSDoor", door, lockID, true)

        if (door.SetLocked) then
            door:SetLocked(true)
        end

        return
    end

    if (not door:IsDoor()) then return end

    door.ixDoorLockedByLock = lockID
    door:Fire("lock")
    -- Removed auto-close: doors will not automatically close when locked

    local partner = door.GetDoorPartner and door:GetDoorPartner() or nil
    if (IsValid(partner)) then
        partner:Fire("lock")
        -- Removed auto-close for partner door as well
    end
end

function PLUGIN:UnlockDoorEntity(door, lockID)
    if (not IsValid(door)) then return end

    if (self:IsContainerEntity(door)) then
        self:UnlockContainerEntity(door, lockID)
        return
    end

    if (self:IsDSDoor(door)) then
        if (door.ixDoorLockedByLock == lockID) then
            door.ixDoorLockedByLock = nil
        end

        self:ApplyDSDoorLockedState(door, false)
        hook.Run("LocksystemLockDSDoor", door, lockID, false)

        if (door.SetLocked) then
            door:SetLocked(false)
        end

        return
    end

    if (not door:IsDoor()) then return end

    if (door.ixDoorLockedByLock == lockID) then
        door.ixDoorLockedByLock = nil
    end

    door:Fire("unlock")

    local partner = door.GetDoorPartner and door:GetDoorPartner() or nil
    if (IsValid(partner)) then
        partner:Fire("unlock")
    end
end

-- Play lock/unlock sound: on current door only, or on all doors in placement if allDoorsPlaySounds is set.
function PLUGIN:PlayLockUnlockSound(lock, soundName, currentDoor)
    if (not lock or not soundName) then return end
    if (lock.allDoorsPlaySounds == true) then
        local doorIDs = lock.doorIDs or (lock.doorID and {lock.doorID} or {})
        for _, doorID in ipairs(doorIDs) do
            local d = self:GetDoorFromID(doorID)
            if (IsValid(d) and (d:IsDoor() or self:IsDSDoor(d))) then
                d:EmitSound(soundName)
            end
        end
    elseif (IsValid(currentDoor) and (currentDoor:IsDoor() or self:IsDSDoor(currentDoor))) then
        currentDoor:EmitSound(soundName)
    end
end

-- Apply current state for a single lock after loading.
function PLUGIN:ApplyLockState(lockID)
    local data = self.locks[lockID]
    if (not data) then return end

    -- Never persist "locked" against a locker whose lid is physically off.
    if (data.isLocked and self:LockTargetsLockerWithLidOff(data)) then
        data.isLocked = false
    end

    -- Support multiple doors: apply state to all doors
    local doorIDs = data.doorIDs or {data.doorID} -- Backward compatibility
    
    -- Default Door State: "open" | "closed" | "ignore". Default "ignore" so we don't touch door open/closed.
    -- Backward compat: if defaultDoorState is nil and retainDoorState is true, use legacy doorStates.
    local defaultDoorState = data.defaultDoorState or "ignore"
    local useLegacyRetain = (not data.defaultDoorState and data.retainDoorState == true)

    for _, doorID in ipairs(doorIDs) do
        local door = self:GetDoorFromID(doorID)
        if (IsValid(door) and self:IsContainerEntity(door)) then
            if (data.isLocked) then
                self:LockContainerEntity(door, lockID)
            else
                self:UnlockContainerEntity(door, lockID)
            end
        elseif (IsValid(door)) then
            local targetState = nil -- nil = don't set open/closed
            if (useLegacyRetain and data.doorStates and data.doorStates[doorID]) then
                targetState = (data.doorStates[doorID] == "open") and "open" or "close"
            elseif (defaultDoorState == "open") then
                targetState = "open"
            elseif (defaultDoorState == "closed") then
                targetState = "close"
            end

            if (targetState == "open") then
                if (data.isLocked) then
                    door:Fire("unlock")
                    timer.Simple(0.1, function()
                        if (IsValid(door)) then
                            door:Fire("open")
                            timer.Simple(0.2, function()
                                if (IsValid(door)) then
                                    self:LockDoorEntity(door, lockID)
                                end
                            end)
                        end
                    end)
                else
                    door:Fire("open")
                    self:UnlockDoorEntity(door, lockID)
                end
            elseif (targetState == "close") then
                door:Fire("close")
                if (data.isLocked) then
                    timer.Simple(0.1, function()
                        if (IsValid(door)) then
                            self:LockDoorEntity(door, lockID)
                        end
                    end)
                else
                    self:UnlockDoorEntity(door, lockID)
                end
            else
                if (data.isLocked) then
                    self:LockDoorEntity(door, lockID)
                else
                    self:UnlockDoorEntity(door, lockID)
                end
            end
        end
    end

    -- Deadlock entity only on first door
    if (data.type == self.lockTypes.DEADLOCK and not data.wasDestroyed) then
        self:EnsureDeadlockEntity(lockID)
    end
    
    -- Note: We do NOT save door state when lock state changes
    -- Door state should only be saved when the player actually opens/closes the door
    -- Saving after lock/unlock would overwrite the correct state with potentially wrong state
end

function PLUGIN:ApplyAllLocks()
    for lockID, _ in pairs(self.locks) do
        self:ApplyLockState(lockID)
    end
end

-- Helper: first resolved entity (door or container) for a lock's doorIDs / doorID.
function PLUGIN:GetLockPrimaryDoorFromData(data)
	if (not data) then return end

	local ids = data.doorIDs or (data.doorID and {data.doorID} or {})

	for _, did in ipairs(ids) do
		local d = self:GetDoorFromID(did)

		if (IsValid(d)) then
			return d
		end
	end
end

-- Re-bind deadlocks to equipment lockers after async locker restore (inventory IDs + positions settle).
function PLUGIN:RefreshContainerDeadlocksAfterLockerLoad()
	for lockID, data in pairs(self.locks) do
		if (data.type ~= self.lockTypes.DEADLOCK or data.wasDestroyed) then continue end

		local door = self:GetLockPrimaryDoorFromData(data)

		if (not IsValid(door) or not self:IsContainerEntity(door)) then
			continue
		end

		if (IsValid(data.entity) and data.entity:GetClass() == "ix_deadlock") then
			local lp = data.doorLocalPos
			local la = data.doorLocalAng

			if (istable(lp)) then
				lp = Vector(tonumber(lp.x or lp[1]) or 0, tonumber(lp.y or lp[2]) or 0, tonumber(lp.z or lp[3]) or 0)
			end

			if (istable(la)) then
				la = Angle(tonumber(la.p or la[1]) or 0, tonumber(la.y or la[2]) or 0, tonumber(la.r or la[3]) or 0)
			end

			if (lp and la) then
				if (IsValid(data.entity.door) and data.entity.door ~= door) then
					data.entity.door.ixDeadlock = nil
				end

				data.entity:SetTarget(door, door:LocalToWorld(lp), door:LocalToWorldAngles(la))
			end

			continue
		end

		if (IsValid(data.entity)) then
			data.entity:Remove()
			data.entity = nil
		end

		self:EnsureDeadlockEntity(lockID)
	end
end

-- Ensure that a Deadlock entity exists for the given lockID.
function PLUGIN:EnsureDeadlockEntity(lockID)
	local data = self.locks[lockID]
	if (not data) then return end
	if (data.type ~= self.lockTypes.DEADLOCK) then return end
	if (data.wasDestroyed) then return end

	if (IsValid(data.entity) and data.entity:GetClass() == "ix_deadlock") then
		return
	end

	local door = self:GetLockPrimaryDoorFromData(data)
	if (not IsValid(door)) then return end

	local pos, ang
	if (data.doorLocalPos and data.doorLocalAng) then
		local lp = data.doorLocalPos
		local la = data.doorLocalAng

		if (istable(lp)) then
			lp = Vector(tonumber(lp.x or lp[1]) or 0, tonumber(lp.y or lp[2]) or 0, tonumber(lp.z or lp[3]) or 0)
		end

		if (istable(la)) then
			la = Angle(tonumber(la.p or la[1]) or 0, tonumber(la.y or la[2]) or 0, tonumber(la.r or la[3]) or 0)
		end

		if (lp and la) then
			pos = door:LocalToWorld(lp)
			ang = door:LocalToWorldAngles(la)
		end
	end

	if (not pos) then
		pos = data.pos or door:GetPos()
		ang = data.angles or door:GetAngles()
	end

	local ent = ents.Create("ix_deadlock")
	if (not IsValid(ent)) then return end

	ent:SetPos(pos)
	ent:SetAngles(ang)
	ent:Spawn()
	ent:Activate()

	ent:SetDoor(door, pos, ang)
	ent:SetLockID(lockID)

	data.entity = ent
end

-- Create a logical lock (used by items and admin commands).
function PLUGIN:CreateLock(client, door, lockType, mode, options)
    options = options or {}

    local doorID = self:GetLockTargetID(door)
    if (not doorID) then
        return nil, "invalidDoor"
    end

    if (self:LockerHasLidRemoved(door)) then
        return nil, "lockerLidRemoved"
    end

    if (self:IsContainerEntity(door)) then
        door.password = nil
    end

    -- Enforce per-door uniqueness per type.
    local existing = self:GetDoorLock(door, lockType)
    if (existing) then
        return nil, "alreadyHasLock"
    end

    -- Support multiple doors: use first doorID for lockID generation, but store all doorIDs
    local primaryDoorID = doorID
    local doorIDs = options.doorIDs or {doorID} -- Support both single and multi-door
    
    local lockID = self:GenerateLockID(primaryDoorID, lockType)

    local lockData = {
        lockID = lockID,
        type = lockType,
        mode = mode,

        doorID = primaryDoorID, -- Primary door (for backward compatibility)
        doorIDs = doorIDs, -- All doors controlled by this lock
        isLocked = true,

        installedByCharID = IsValid(client) and client:GetCharacter() and client:GetCharacter():GetID() or nil,
        createdAt = os.time(),
        itemUniqueID = options.itemUniqueID or nil, -- Store item uniqueID for returning on removal

        authorizedChars = {},
        authorizedBiometric = {},
        biometricManagers = {}, -- Separate list for biometric managers
        failedAttempts = 0,
        pairingActive = false,
        pairingMode = nil, -- "regular" or "manager" for biometric pairing
        groupCode = nil, -- Group code for linking locks of the same mode
        hackUnlockedSkillRequired = self.TOOLKIT_HACK_DEFAULT_UNLOCKED_SKILL,
    }

    -- Initial authorization: installer is authorized for keycard/biometric only. Code locks do not remember anyone.
    if (lockData.installedByCharID and mode ~= self.lockModes.CODE) then
        lockData.authorizedChars[lockData.installedByCharID] = true
    end

    if (mode == self.lockModes.CODE) then
        lockData.userCodeHash = options.userCodeHash or nil
        lockData.managerCodeHash = options.managerCodeHash or options.masterCodeHash or nil -- Support old masterCodeHash for backwards compatibility
    elseif (mode == self.lockModes.KEYCARD) then
        lockData.keycards = options.keycards or {}
        lockData.nextSerialNumber = 1 -- Linear serial number counter
        
        -- Handle override codes
        if (options.overrideCodeHash) then
            lockData.overrideCodeHash = options.overrideCodeHash
            
            -- If setGroupOverride is true, set group override code for all locks in the group
            if (options.setGroupOverride and lockData.groupCode and lockData.groupCode ~= "") then
                local groupLocks = self:GetAllGroupLocks(lockData)
                for _, groupLock in ipairs(groupLocks) do
                    if (groupLock.mode == self.lockModes.KEYCARD) then
                        groupLock.groupOverrideCodeHash = options.overrideCodeHash
                    end
                end
            end
            
            -- If setGroupOverride is true but no group code yet, we'll set it when group code is set
            -- Store the flag for later
            if (options.setGroupOverride) then
                lockData.pendingGroupOverride = options.overrideCodeHash
            end
        end
        
        -- Set override mode enabled flag (defaults to true if override codes exist)
        lockData.overrideModeEnabled = true
    elseif (mode == self.lockModes.BIOMETRIC) then
        if (lockData.installedByCharID) then
            lockData.authorizedBiometric[lockData.installedByCharID] = true
            -- Installer is NOT added to biometricManagers - they are a master (installer) not a manager
            -- Only admins and managers can be in biometricManagers
        end
    end

    self:InitGlobalOverridesForLock(lockData)

    if (lockType == self.lockTypes.DEADLOCK) then
        lockData.deadlockHealth = self.config.deadlockMaxHealth

        -- optional initial transform information if provided
        if (options.pos and options.angles) then
            lockData.pos = options.pos
            lockData.angles = options.angles

            if (IsValid(door)) then
                lockData.doorLocalPos = door:WorldToLocal(options.pos)
                lockData.doorLocalAng = door:WorldToLocalAngles(options.angles)
            end
        end
    end

    self:RegisterLock(lockData)

    -- For keycard locks, check if there's a group override code to inherit
    if (mode == self.lockModes.KEYCARD and not lockData.overrideCodeHash) then
        -- Check if there's a group override code to inherit
        local groupLocks = self:GetAllGroupLocks(lockData)
        for _, groupLock in ipairs(groupLocks) do
            if (groupLock ~= lockData and groupLock.mode == self.lockModes.KEYCARD and groupLock.groupOverrideCodeHash) then
                lockData.groupOverrideCodeHash = groupLock.groupOverrideCodeHash
                break
            end
        end
    end

    -- Apply initial state and ensure entities.
    self:ApplyLockState(lockID)

    return lockData
end

-- Public server API for toggling and removing locks.
-- Optional: SetLockState(lockID, bLocked, client, via, extra) — extra is a key/value table for audit log fields.
function PLUGIN:SetLockState(lockID, bLocked, client, via, extra)
    local data = self.locks[lockID]
    if (not data) then return end

    local wantLocked = bLocked and true or false
    if (wantLocked and self:LockTargetsLockerWithLidOff(data)) then
        wantLocked = false
    end

    local wasLocked = data.isLocked and true or false
    data.isLocked = wantLocked

    if (via and wasLocked ~= wantLocked) then
        self:LogLockState(client, data, wantLocked, via, extra)
    end

    -- Support multiple doors: apply state to all doors
    local doorIDs = data.doorIDs or {data.doorID} -- Backward compatibility
    
    for _, doorID in ipairs(doorIDs) do
        local door = self:GetDoorFromID(doorID)
        if (IsValid(door)) then
            if (data.isLocked) then
                self:LockDoorEntity(door, lockID)
            else
                self:UnlockDoorEntity(door, lockID)
            end
        end
    end
    
    -- Auto-relock timer (only one timer per lock, not per door)
    -- Check autolock setting (defaults to true if not set)
    local autolockEnabled = data.autolockEnabled ~= false
    
    if (data.isLocked) then
        -- Cancel auto-relock timer if locking
        if (data.autoRelockTimer) then
            timer.Remove(data.autoRelockTimer)
            data.autoRelockTimer = nil
        end
    else
        -- Auto-relock after 60 seconds (only if autolock is enabled and target can be locked)
        if (autolockEnabled and not self:LockTargetsLockerWithLidOff(data)) then
            if (data.autoRelockTimer) then
                timer.Remove(data.autoRelockTimer)
            end
            data.autoRelockTimer = "ixDoorLocks_AutoRelock_" .. lockID
            timer.Create(data.autoRelockTimer, 60, 1, function()
                if (not ix.shuttingDown and data and not data.isLocked) then
                    PLUGIN:SetLockState(lockID, true, nil, "autolock")
                end
            end)
        else
            -- Autolock disabled, locker lid removed, or equivalent: clear timer
            if (data.autoRelockTimer) then
                timer.Remove(data.autoRelockTimer)
                data.autoRelockTimer = nil
            end
        end
    end

    hook.Run("LocksystemLockStateChanged", lockID, data.isLocked)
    self:SaveData()
end

function PLUGIN:RemoveLock(lockID, unlockDoor, charID, logClient, logVia)
    local data = self.locks[lockID]
    if (not data) then return end

    if (IsValid(logClient)) then
        self:LogLock(logClient, self:BuildLockLog("REMOVE", data, "via", logVia or "?"))
    end

    -- Support multiple doors: unlock all doors
    local doorIDs = data.doorIDs or {data.doorID} -- Backward compatibility
    
    if (unlockDoor) then
        for _, doorID in ipairs(doorIDs) do
            local door = self:GetDoorFromID(doorID)
            if (IsValid(door)) then
                self:UnlockDoorEntity(door, lockID)
                -- Open the door so it's clearly no longer locked after removal
                timer.Simple(0.05, function()
                    if (IsValid(door)) then
                        door:Fire("open")
                        local partner = door.GetDoorPartner and door:GetDoorPartner() or nil
                        if (IsValid(partner)) then
                            partner:Fire("open")
                        end
                    end
                end)
            end
        end
    end

    if (data.type == self.lockTypes.DEADLOCK and IsValid(data.entity)) then
        data.entity.bShouldBreak = false
        data.entity:Remove()
    end

    -- Return the lock item to the player
    if (charID) then
        local char = ix.char.loaded[charID]
        if (char) then
            local inventory = char:GetInventory()
            if (inventory) then
                local itemUniqueID = data.itemUniqueID or (data.type == self.lockTypes.DIGILOCK and "digilock" or "deadlock")
                if (inventory:Add(itemUniqueID, 1) == false) then
                    -- Inventory full, spawn on ground
                    local client = char:GetPlayer()
                    if (IsValid(client)) then
                        ix.item.Spawn(itemUniqueID, client, nil, nil)
                    end
                end
            end
        end
    end

    self:UnregisterLock(lockID)
end

-- Persistence
function PLUGIN:SaveData()
    -- Strip runtime-only fields before saving.
    local save = {
        locks = {},
        dsDoorStates = {}, -- Array of DS door inaccessible/sparks states
    }

    for lockID, data in pairs(self.locks) do
        save.locks[lockID] = {
            lockID = data.lockID,
            type = data.type,
            mode = data.mode,

            doorID = data.doorID,
            doorIDs = data.doorIDs, -- Multi-door support
            isLocked = data.isLocked,

            installedByCharID = data.installedByCharID,
            createdAt = data.createdAt,
            itemUniqueID = data.itemUniqueID,

            authorizedChars = data.authorizedChars or {},
            authorizedBiometric = data.authorizedBiometric or {},
            failedAttempts = data.failedAttempts or 0,

            userCodeHash = data.userCodeHash,
            managerCodeHash = data.managerCodeHash or data.masterCodeHash, -- Support old masterCodeHash
            masterGranted = data.masterGranted or {},
            keycards = data.keycards or {},
            nextSerialNumber = data.nextSerialNumber or 1,

            pairingActive = false,
            pairingUntil = nil,
            pairingMode = nil,
            biometricManagers = data.biometricManagers or {},
            biometricInactive = data.biometricInactive or {},

            deadlockHealth = data.deadlockHealth,
            wasDestroyed = data.wasDestroyed or false,

            pos = data.pos,
            angles = data.angles,
            doorLocalPos = data.doorLocalPos,
            doorLocalAng = data.doorLocalAng,
            groupCode = data.groupCode, -- Group code for linking locks
            
            -- Lock settings
            autolockEnabled = data.autolockEnabled,
            retainDoorState = data.retainDoorState,
            doorStates = data.doorStates, -- Saved door open/close states (legacy)
            defaultDoorState = data.defaultDoorState, -- "open" | "closed" | "ignore" (default ignore)
            allDoorsPlaySounds = data.allDoorsPlaySounds, -- if true, play lock/unlock sound on all doors in placement
            
            hackUnlockedSkillRequired = data.hackUnlockedSkillRequired,

            -- Override code settings (for keycard locks)
            overrideCodeHash = data.overrideCodeHash,
            groupOverrideCodeHash = data.groupOverrideCodeHash,
            overrideModeEnabled = data.overrideModeEnabled,
            globalOverrides = data.globalOverrides,
        }
        -- Per-door placement info for orphan repair after map change (position + model)
        local doorIDsForPlacement = data.doorIDs or (data.doorID and {data.doorID} or {})
        local placementInfo = {}
        for _, did in ipairs(doorIDsForPlacement) do
            local d = self:GetDoorFromID(did)
            if (IsValid(d) and self:IsValidLockTarget(d)) then
                local pos = d:GetPos()
                table.insert(placementInfo, {
                    position = { x = pos.x, y = pos.y, z = pos.z },
                    model = d:GetModel() or "",
                    class = d:GetClass(),
                    invID = self:GetContainerInventoryID(d),
                })
            end
        end
        if (#placementInfo > 0) then
            save.locks[lockID].doorPlacementInfo = placementInfo
        end
    end

    if (self.dsDoorStates) then
        for doorID, st in pairs(self.dsDoorStates) do
            local did = tonumber(doorID)
            if (did ~= nil and st) then
                save.dsDoorStates[#save.dsDoorStates + 1] = {
                    doorID = did,
                    inaccessible = st.inaccessible and true or false,
                    admin = st.admin and true or false,
                    sparks = st.sparks and true or false,
                }
            end
        end
    end

    self:SetData(save)
end

function PLUGIN:LoadData()
    self.locks = {}
    self.doorIndex = {}

    local data = self:GetData() or {}

    -- Backward compatibility: older saves may have stored locks at the root without a wrapper table.
    local stored = data.locks

    if (not stored and not data.dsDoorStates and data[1] == nil) then
        local looksLikeLocks = false

        for k, v in pairs(data) do
            if (istable(v) and v.lockID and v.type) then
                looksLikeLocks = true
                break
            end
        end

        if (looksLikeLocks) then
            stored = data
        end
    end

    stored = stored or {}

    self.dsDoorStates = {}
    local dsStored = data.dsDoorStates or {}

    if (istable(dsStored)) then
        for _, entry in ipairs(dsStored) do
            if (istable(entry)) then
                local did = tonumber(entry.doorID)

                if (did ~= nil) then
                    self.dsDoorStates[did] = {
                        inaccessible = entry.inaccessible and true or false,
                        admin = entry.admin and true or false,
                        sparks = entry.sparks and true or false,
                    }
                end
            end
        end
    end

    for lockID, lockData in pairs(stored) do
        self.locks[lockID] = table.Copy(lockData)
        self:InitGlobalOverridesForLock(self.locks[lockID])

        -- Register lock for every door in doorIDs (multi-door placement) so GetDoorLock works from any door
        local doorIDs = lockData.doorIDs or (lockData.doorID and {lockData.doorID} or {})
        for _, doorID in ipairs(doorIDs) do
            if (doorID) then
                self.doorIndex[doorID] = self.doorIndex[doorID] or {}
                if (lockData.type == self.lockTypes.DIGILOCK) then
                    self.doorIndex[doorID].digilock = lockID
                elseif (lockData.type == self.lockTypes.DEADLOCK) then
                    self.doorIndex[doorID].deadlock = lockID
                end
            end
        end
    end

    -- Legacy: deadlocks that hit 0 HP used to leave lock rows and doorIndex entries; drop them on load.
    local staleDeadlocks = {}
    for lockID, lockData in pairs(self.locks) do
        if (lockData.type == self.lockTypes.DEADLOCK and lockData.wasDestroyed) then
            staleDeadlocks[#staleDeadlocks + 1] = lockID
        end
    end
    for _, lockID in ipairs(staleDeadlocks) do
        local data = self.locks[lockID]
        if (data) then
            for _, doorID in ipairs(data.doorIDs or {data.doorID}) do
                local door = self:GetDoorFromID(doorID)
                if (IsValid(door)) then
                    self:UnlockDoorEntity(door, lockID)
                end
            end
        end
        self:UnregisterLock(lockID)
    end

    -- Delay application until after all entities have spawned. Run orphan repair first so re-bound locks apply correctly.
    timer.Simple(0, function()
        if (not ix.shuttingDown) then
            self:RepairOrphanedLocks()
            self:ApplyAllLocks()
            self:ApplyAllDSDoorInaccessibleStates()

            if (ix.contplus and ix.contplus.RefreshLockerLockNW) then
                for _, ent in ipairs(ents.FindByClass("ix_contplus_locker")) do
                    ix.contplus.RefreshLockerLockNW(ent)
                end
            end
        end
    end)

    timer.Simple(0.75, function()
        if (not ix.shuttingDown) then
            self:RefreshContainerDeadlocksAfterLockerLoad()
        end
    end)

    timer.Simple(2.5, function()
        if (not ix.shuttingDown) then
            self:RefreshContainerDeadlocksAfterLockerLoad()
        end
    end)
end

hook.Add("ContplusLockersPostLoad", "ixLocksystem.RefreshContainerDeadlocks", function()
    local p = ix.plugin.list["locksystem"] or ix.plugin.list["doorlocks"]

    if (p and p.RefreshContainerDeadlocksAfterLockerLoad) then
        p:RefreshContainerDeadlocksAfterLockerLoad()
    end
end)

-- Orphan repair: after map change, doorIDs/MapCreationID may no longer resolve. Re-bind locks using doorPlacementInfo (position + model).
-- For each saved door, we pick the CLOSEST door entity within MAX_ORPHAN_REPAIR_DIST that has the correct model.
function PLUGIN:RepairOrphanedLocks()
    local MAX_ORPHAN_REPAIR_DIST = 2500
    local repaired = 0
    for lockID, lock in pairs(self.locks) do
        local doorIDs = lock.doorIDs or (lock.doorID and {lock.doorID} or {})
        local anyOrphaned = false
        for _, doorID in ipairs(doorIDs) do
            if (not self:GetDoorFromID(doorID)) then
                anyOrphaned = true
                break
            end
        end
        if (not anyOrphaned or not lock.doorPlacementInfo or #lock.doorPlacementInfo == 0) then
            -- skip this lock
        else
            print("[Locksystem] Orphan repair: attempting for lock ID: " .. tostring(lockID) .. " (type: " .. tostring(lock.type) .. ")")
            for ei, entry in ipairs(lock.doorPlacementInfo) do
                local pos = entry.position
                local px = (type(pos) == "table" and (pos.x or pos[1]) or 0)
                local py = (type(pos) == "table" and (pos.y or pos[2]) or 0)
                local pz = (type(pos) == "table" and (pos.z or pos[3]) or 0)
                local targetModel = entry.model or ""
                print(string.format("[Locksystem]   door %d: model=%s position=(%.1f, %.1f, %.1f)", ei, targetModel, px, py, pz))
            end
            -- Clear this lock from doorIndex for all current doorIDs
            for _, doorID in ipairs(doorIDs) do
                if (self.doorIndex[doorID]) then
                    if (self.doorIndex[doorID].digilock == lockID) then self.doorIndex[doorID].digilock = nil end
                    if (self.doorIndex[doorID].deadlock == lockID) then self.doorIndex[doorID].deadlock = nil end
                    if (not next(self.doorIndex[doorID])) then self.doorIndex[doorID] = nil end
                end
            end

            local usedDoors = {}
            local newDoorIDs = {}
            for _, entry in ipairs(lock.doorPlacementInfo) do
                local pos = entry.position
                local px = (type(pos) == "table" and (pos.x or pos[1]) or 0)
                local py = (type(pos) == "table" and (pos.y or pos[2]) or 0)
                local pz = (type(pos) == "table" and (pos.z or pos[3]) or 0)
                local targetModel = entry.model or ""
                local bestDoor = nil
                local bestDist = MAX_ORPHAN_REPAIR_DIST + 1
                if (entry.invID and entry.invID > 0 and entry.class and self.CONTAINER_CLASSES[entry.class]) then
                    for cls in pairs(self.CONTAINER_CLASSES) do
                        for _, ent in ipairs(ents.FindByClass(cls)) do
                            if (IsValid(ent) and not usedDoors[ent] and self:GetContainerInventoryID(ent) == entry.invID) then
                                bestDoor = ent
                                break
                            end
                        end
                        if (bestDoor) then break end
                    end
                else
                    for _, ent in ipairs(ents.GetAll()) do
                        if (IsValid(ent) and not usedDoors[ent] and (ent:IsDoor() or self:IsDSDoor(ent) or self:IsContainerEntity(ent))) then
                            local em = ent:GetModel() or ""
                            if (em == targetModel) then
                                local ep = ent:GetPos()
                                local dist = math.sqrt((ep.x - px)^2 + (ep.y - py)^2 + (ep.z - pz)^2)
                                if (dist <= MAX_ORPHAN_REPAIR_DIST and dist < bestDist) then
                                    bestDist = dist
                                    bestDoor = ent
                                end
                            end
                        end
                    end
                end
                if (bestDoor) then
                    usedDoors[bestDoor] = true
                    local newID = self:GetLockTargetID(bestDoor)
                    if (newID) then
                        local has = false
                        for _, id in ipairs(newDoorIDs) do if (id == newID) then has = true break end end
                        if (not has) then table.insert(newDoorIDs, newID) end
                    end
                end
            end

            if (#newDoorIDs > 0) then
                lock.doorID = newDoorIDs[1]
                lock.doorIDs = newDoorIDs
                for _, did in ipairs(newDoorIDs) do
                    self.doorIndex[did] = self.doorIndex[did] or {}
                    if (lock.type == self.lockTypes.DIGILOCK) then
                        self.doorIndex[did].digilock = lockID
                    elseif (lock.type == self.lockTypes.DEADLOCK) then
                        self.doorIndex[did].deadlock = lockID
                    end
                end
                repaired = repaired + 1
                print("[Locksystem] Orphan repair: SUCCESS for " .. tostring(lockID) .. " -> new door ID(s): " .. table.concat(newDoorIDs, ", "))
            else
                print("[Locksystem] Orphan repair: NO MATCH for " .. tostring(lockID) .. " (no door within range with matching model)")
            end
        end
    end
    if (repaired > 0) then
        print("[Locksystem] Orphan repair complete: " .. repaired .. " lock(s) repaired, saving data.")
        self:SaveData()
    end
end

-- Deadlock damage hook helper, used from the entity.
function PLUGIN:OnDeadlockDamaged(lockID, dmgInfo)
    local data = self.locks[lockID]
    if (not data or data.type ~= self.lockTypes.DEADLOCK) then return end

    if (data.wasDestroyed) then return end

    data.deadlockHealth = (data.deadlockHealth or self.config.deadlockMaxHealth) - dmgInfo:GetDamage()

    if (data.deadlockHealth <= 0) then
        local doorIDs = data.doorIDs or {data.doorID}

        if (data.autoRelockTimer) then
            timer.Remove(data.autoRelockTimer)
            data.autoRelockTimer = nil
        end

        for _, doorID in ipairs(doorIDs) do
            local door = self:GetDoorFromID(doorID)
            if (IsValid(door)) then
                self:UnlockDoorEntity(door, lockID)
            end
        end

        if (IsValid(data.entity)) then
            data.entity.bShouldBreak = true
            data.entity:Remove()
        end

        local attacker = dmgInfo:GetAttacker()
        local who = IsValid(attacker) and attacker:IsPlayer() and attacker or nil

        self:LogLock(who, self:BuildLockLog("DEADLOCK_DESTROY", data, "hp", "0"))

        -- Fully remove lock from all doors and persistence (do not leave stale doorIndex / locks entries).
        self:UnregisterLock(lockID)
        return
    end

    self:SaveData()
end

-- Called when a Deadlock entity updates its transform; keeps data in sync.
function PLUGIN:OnDeadlockTransformChanged(lockID, door, pos, ang)
    local data = self.locks[lockID]
    if (not data) then return end

    data.pos = pos
    data.angles = ang

    if (IsValid(door)) then
        data.doorLocalPos = door:WorldToLocal(pos)
        data.doorLocalAng = door:WorldToLocalAngles(ang)
    end

    self:SaveData()
end

-- Placement flow -------------------------------------------------------------

-- Start placement from an item; adds door to selection or opens menu if first door.
function PLUGIN:BeginPlacement(client, door, lockType, itemID, traceData)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    if (not self:IsValidLockTarget(door)) then
        client:Notify("Invalid lock target.")
        return
    end

    local doorID = self:GetLockTargetID(door)
    if (not doorID) then
        client:Notify("Could not identify lock target ID.")
        return
    end

    -- Check if door already has this type of lock
    local existing = self:GetDoorLock(door, lockType)
    if (existing) then
        client:Notify("This target already has that type of lock.")
        return
    end

    local clientID = client:SteamID64() or tostring(client:EntIndex())
    local session = PLUGIN.placementSessions[clientID]

    -- If no active session, start one
    if (not session) then
        session = {
            lockType = lockType,
            itemID = itemID,
            doorIDs = {},
            traceData = traceData
        }
        PLUGIN.placementSessions[clientID] = session
    elseif (session.lockType ~= lockType) then
        client:Notify("You have an active placement session for a different lock type. Cancel it first.")
        return
    elseif (session.itemID ~= itemID) then
        client:Notify("You have an active placement session with a different item. Cancel it first.")
        return
    end

    -- Check if door is already in selection
    for _, id in ipairs(session.doorIDs) do
        if (id == doorID) then
            client:Notify("This door is already in your selection.")
            return
        end
    end

    -- Add door to selection
    table.insert(session.doorIDs, doorID)
    client:Notify(string.format("Door added to selection (%d door(s) selected). Look at another door and press 'Place' again, or use 'Finalize Placement' when ready.", #session.doorIDs))
end

-- Finalize placement: open the placement menu with all selected doors
net.Receive("ixDoorLocks_FinalizePlacement", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local clientID = client:SteamID64() or tostring(client:EntIndex())
    local session = PLUGIN.placementSessions[clientID]
    
    if (not session or #session.doorIDs == 0) then
        client:Notify("No active placement session.")
        return
    end

    -- Get the first door for the menu (we'll use it for trace data and UI)
    local firstDoorID = session.doorIDs[1]
    local firstDoor = PLUGIN:GetDoorFromID(firstDoorID)
    
    if (not IsValid(firstDoor)) then
        client:Notify("Could not find first door in selection.")
        PLUGIN.placementSessions[clientID] = nil
        return
    end

    -- Open placement menu (will use first door for UI, but we'll store all doorIDs)
    net.Start("ixDoorLocks_OpenPlacement")
        net.WriteEntity(firstDoor)
        net.WriteString(session.lockType)
        net.WriteUInt(session.itemID or 0, 32)
        -- Send trace data for deadlocks (from first door)
        if (session.lockType == PLUGIN.lockTypes.DEADLOCK and session.traceData) then
            net.WriteBool(true)
            net.WriteVector(session.traceData.hitPos or Vector(0, 0, 0))
            net.WriteVector(session.traceData.hitNormal or Vector(0, 0, 0))
        else
            net.WriteBool(false)
        end
        -- Send number of doors in selection (0 means single door mode for backward compatibility)
        net.WriteUInt(#session.doorIDs > 1 and #session.doorIDs or 0, 8)
        -- Send all doorIDs if multi-door
        if (#session.doorIDs > 1) then
            for _, doorID in ipairs(session.doorIDs) do
                net.WriteUInt(doorID, 32)
            end
        end
    net.Send(client)
end)

-- Cancel placement session
net.Receive("ixDoorLocks_CancelPlacement", function(_, client)
    if (not IsValid(client)) then return end

    local clientID = client:SteamID64() or tostring(client:EntIndex())
    local session = PLUGIN.placementSessions[clientID]
    if (session) then
        PLUGIN.placementSessions[clientID] = nil
        client:Notify("Placement session cancelled.")
        
        -- Clear placement flag from item
        if (session.itemID) then
            local item = ix.item.instances[session.itemID]
            if (item) then
                item:SetData("placementActive", false)
            end
        end
    end
end)

-- Undo last door selection
net.Receive("ixDoorLocks_UndoLastSelection", function(_, client)
    if (not IsValid(client)) then return end

    local clientID = client:SteamID64() or tostring(client:EntIndex())
    local session = PLUGIN.placementSessions[clientID]
    
    if (not session) then
        client:Notify("No active placement session.")
        return
    end

    if (#session.doorIDs == 0) then
        client:Notify("No doors in selection to undo.")
        return
    end

    local removedDoorID = table.remove(session.doorIDs)
    
    if (#session.doorIDs == 0) then
        -- No more doors, cancel the session
        PLUGIN.placementSessions[clientID] = nil
        client:Notify("Last door removed. Placement session cancelled.")
        
        -- Clear placement flag from item
        if (session.itemID) then
            local item = ix.item.instances[session.itemID]
            if (item) then
                item:SetData("placementActive", false)
            end
        end
    else
        client:Notify(string.format("Last door removed. %d door(s) remaining in selection.", #session.doorIDs))
    end
end)

-- Client confirmed a placement choice (mode and initial data).
net.Receive("ixDoorLocks_ConfirmPlacement", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local door = net.ReadEntity()
    local lockType = net.ReadString()
    local modeStr = net.ReadString()
    local itemID = net.ReadUInt(32)
    local userCode = net.ReadString() or ""
    local masterCode = net.ReadString() or ""
    local overrideCode = net.ReadString() or ""
    local hasTraceData = net.ReadBool()
    local traceHitPos = hasTraceData and net.ReadVector() or nil
    local traceHitNormal = hasTraceData and net.ReadVector() or nil
    
    -- Read multi-door selection (if present)
    local hasMultiDoor = net.ReadBool()
    local doorIDs = {}
    if (hasMultiDoor) then
        local doorCount = net.ReadUInt(8)
        for i = 1, doorCount do
            table.insert(doorIDs, net.ReadUInt(32))
        end
    else
        -- Single door mode (backward compatibility)
        if (IsValid(door) and PLUGIN:IsValidLockTarget(door)) then
            local doorID = PLUGIN:GetLockTargetID(door)
            if (doorID) then
                table.insert(doorIDs, doorID)
            end
        end
    end

    if (#doorIDs == 0) then
        client:Notify("No valid doors in selection.")
        return
    end

    local char = client:GetCharacter()
    if (not char) then return end

    local inventory = char:GetInventory()
    if (not inventory) then return end

    local item = ix.item.instances[itemID]
    if (not item or item.invID ~= inventory:GetID()) then
        return
    end

    local itemUniqueID = item.uniqueID -- Store for returning on removal

    -- map string to mode constant
    local mode
    modeStr = string.lower(modeStr or "")
    if (modeStr == "code") then
        mode = PLUGIN.lockModes.CODE
    elseif (modeStr == "keycard") then
        mode = PLUGIN.lockModes.KEYCARD
    elseif (modeStr == "biometric") then
        mode = PLUGIN.lockModes.BIOMETRIC
    else
        client:Notify("Invalid lock mode.")
        return
    end

    -- for code mode, require a non-empty user code
    local options = {
        itemUniqueID = itemUniqueID -- Store item uniqueID for returning on removal
    }
    if (mode == PLUGIN.lockModes.CODE) then
        if (userCode == "" or userCode == nil) then
            client:Notify("You must enter a user code.")
            return
        end
        options.userCodeHash = PLUGIN:HashCode(userCode)

        if (masterCode and masterCode ~= "") then
            options.managerCodeHash = PLUGIN:HashCode(masterCode)
        end
    elseif (mode == PLUGIN.lockModes.KEYCARD) then
        -- Check for blank keycard if required
        if (ix.config.Get("requireBlankKeycard", true)) then
            local hasBlankKeycard = false
            for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
                local itemLockID = item:GetData("lockID", nil)
                if (not itemLockID) then
                    hasBlankKeycard = true
                    break
                end
            end
            
            if (not hasBlankKeycard) then
                client:Notify("You must have a blank keycard in your inventory to install a keycard lock.")
                return
            end
        end
        
        -- For keycard mode, handle override code
        if (overrideCode and overrideCode ~= "") then
            options.overrideCodeHash = PLUGIN:HashCode(overrideCode)
        end
    end

    -- Get first door for trace data (deadlocks need position)
    local firstDoor = PLUGIN:GetDoorFromID(doorIDs[1])
    
    -- for deadlocks, use trace position if available, otherwise compute default
    if (lockType == PLUGIN.lockTypes.DEADLOCK and IsValid(firstDoor)) then
        if (traceHitPos and traceHitNormal) then
            -- Offset position slightly along normal to prevent clipping into door
            local offsetDistance = 2.0 -- Offset by 2 units from door surface
            local pos = traceHitPos + traceHitNormal * offsetDistance
            
            -- Calculate angles from hit normal
            local normal = traceHitNormal:Angle()
            -- Rotate to face away from door surface
            normal:RotateAroundAxis(normal:Forward(), 180)
            normal:RotateAroundAxis(normal:Right(), 180)
            
            options.pos = pos
            options.angles = normal
        else
            -- Fallback to default position calculation
            local entDef = scripted_ents.Get("ix_deadlock")
            if (entDef and entDef.GetLockPosition) then
                local pos, ang = entDef:GetLockPosition(firstDoor)
                options.pos = pos
                options.angles = ang
            end
        end
    end

    -- Pass doorIDs to CreateLock
    options.doorIDs = doorIDs
    
    -- Consume blank keycard if required for keycard mode
    if (mode == PLUGIN.lockModes.KEYCARD and ix.config.Get("requireBlankKeycard", true)) then
        local blankKeycard = nil
        for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
            local itemLockID = item:GetData("lockID", nil)
            if (not itemLockID) then
                blankKeycard = item
                break
            end
        end
        
        if (blankKeycard) then
            blankKeycard:Remove()
        end
    end
    
    local lockData, err = PLUGIN:CreateLock(client, firstDoor, lockType, mode, options)
    if (not lockData) then
        if (err == "alreadyHasLock") then
            client:Notify("This door already has that type of lock.")
        elseif (err == "lockerLidRemoved") then
            client:Notify("You cannot attach a lock while this equipment locker has no lid.")
        else
            client:Notify("Failed to place lock.")
        end
        return
    end

    -- initial keycard for keycard mode: give the installer a master card (Serial 1)
    if (mode == PLUGIN.lockModes.KEYCARD) then
        lockData.keycards = lockData.keycards or {}
        lockData.nextSerialNumber = lockData.nextSerialNumber or 1

        if (#lockData.keycards < ix.config.Get("maxKeycardsPerLock", 10)) then
            local serial = lockData.nextSerialNumber
            lockData.nextSerialNumber = serial + 1
            local keyUID = tostring(util.CRC(lockData.lockID .. os.time() .. math.random()))
            
            table.insert(lockData.keycards, {
                serialNumber = serial,
                keyUID = keyUID,
                cardType = "master",
                cardName = "Master",
                active = true
            })

            if (inventory:Add("doorlock_keycard", 1, {
                lockID = lockData.lockID,
                keyUID = keyUID,
                serialNumber = serial,
                cardType = "master",
                cardName = "Master"
            }) == false) then
                ix.item.Spawn("doorlock_keycard", client, nil, nil, {
                    lockID = lockData.lockID,
                    keyUID = keyUID,
                    serialNumber = serial,
                    cardType = "master",
                    cardName = "Master"
                })
            end
        end
    end

    PLUGIN:SaveData()

    -- finally, consume the item
    inventory:Remove(itemID)

    -- Clean up placement session
    local clientID = client:SteamID64() or tostring(client:EntIndex())
    PLUGIN.placementSessions[clientID] = nil
    
    -- Clear placement flag from item
    local item = ix.item.instances[itemID]
    if (item) then
        item:SetData("placementActive", false)
    end

    local placeFields = {
        "type", lockType,
        "mode", modeStr,
        "doors", tostring(#doorIDs),
    }

    if (mode == PLUGIN.lockModes.CODE) then
        placeFields[#placeFields + 1] = "user_code"
        placeFields[#placeFields + 1] = userCode

        if (masterCode and masterCode ~= "") then
            placeFields[#placeFields + 1] = "mgr_code"
            placeFields[#placeFields + 1] = masterCode
        end
    elseif (mode == PLUGIN.lockModes.KEYCARD and overrideCode ~= "") then
        placeFields[#placeFields + 1] = "override_code"
        placeFields[#placeFields + 1] = overrideCode
    end

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("PLACE", lockData, unpack(placeFields)))

    if (#doorIDs > 1) then
        client:Notify(string.format("Lock placed on %d door(s).", #doorIDs))
    else
        client:Notify("Lock placed.")
    end
end)

-- Basic door use enforcement stub; detailed interaction and UI are handled in mode/core files.
function PLUGIN:IsDoorLockedByPlugin(door)
    local lock = self:GetDoorLock(door, self.lockTypes.DIGILOCK) or self:GetDoorLock(door, self.lockTypes.DEADLOCK)
    if (not lock) then return false end
    return lock.isLocked, lock
end

function PLUGIN:PlayerUse(client, entity)
    if (not IsValid(entity)) then return end

    if (entity:IsDoor() or self:IsDSDoor(entity)) then
        if (self:IsDSDoor(entity) and entity:GetNWBool(self.DS_DOOR_NW_INACCESSIBLE, false)) then
            return false
        end

        local isLocked, lock = self:IsDoorLockedByPlugin(entity)
        if (not lock) then return end

        -- Block door opening if the lock is actually locked
        if (isLocked) then
            return false
        end
        
        -- Save door state when player opens/closes door (only for legacy retainDoorState; defaultDoorState uses fixed open/closed on load)
        if (lock.retainDoorState == true) then
            -- Use multiple checks with increasing delays to catch the door state
            -- This handles doors that open/close at different speeds, including slow blast doors
            timer.Simple(0.3, function()
                if (IsValid(entity) and entity:IsDoor()) then
                    PLUGIN:SaveDoorStateForLock(lock.lockID, entity)
                end
            end)
            timer.Simple(0.8, function()
                if (IsValid(entity) and entity:IsDoor()) then
                    PLUGIN:SaveDoorStateForLock(lock.lockID, entity)
                end
            end)
            timer.Simple(1.5, function()
                if (IsValid(entity) and entity:IsDoor()) then
                    PLUGIN:SaveDoorStateForLock(lock.lockID, entity)
                end
            end)
            timer.Simple(15, function()
                if (IsValid(entity) and entity:IsDoor()) then
                    PLUGIN:SaveDoorStateForLock(lock.lockID, entity)
                end
            end)
            timer.Simple(30, function()
                if (IsValid(entity) and entity:IsDoor()) then
                    PLUGIN:SaveDoorStateForLock(lock.lockID, entity)
                end
            end)
        end
    end
end

-- Alternative approach: Hook into keys weapon attack hooks
-- Note: This may not work if Helix handles keys differently
-- The PlayerUse hook above should handle this instead
--[[
hook.Add("WeaponPrimaryAttack", "ixDoorLocks_KeysWeaponLock", function(weapon)
    local client = weapon:GetOwner()
    if (not IsValid(client)) then return end
    
    -- Check if it's the keys weapon (Helix uses "ix_keys" typically)
    local weaponClass = weapon:GetClass()
    -- Debug: print weapon class to help identify the correct name
    -- print("Keys weapon class: " .. tostring(weaponClass))
    if (weaponClass ~= "ix_keys") then return end
    
    local trace = client:GetEyeTrace()
    if (not trace or not trace.Hit) then return end
    
    local door = trace.Entity
    if (not IsValid(door) or not door:IsDoor()) then return end
    
    -- Check if door has a locksystem lock
    local lock = PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DIGILOCK) or PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DEADLOCK)
    if (not lock) then return end -- No locksystem lock, let default behavior handle it
    
    -- Range check
    local doorPos = door:GetPos()
    local clientPos = client:GetPos()
    local distance = doorPos:Distance(clientPos)
    if (distance > 96) then 
        client:Notify("You are too far from the door.")
        return true -- Prevent default behavior
    end
    
    -- Check if door is already locked
    if (lock.isLocked) then
        client:Notify("Door is already locked.")
        return true -- Prevent default behavior
    end
    
    -- Check authorization for locking
    local canLock = false
    local isAdminUser = isAdmin(client)
    
    if (isAdminUser) then
        canLock = true
    elseif (lock.mode == PLUGIN.lockModes.CODE) then
        canLock = true -- Anyone can lock a code lock
    elseif (lock.mode == PLUGIN.lockModes.BIOMETRIC) then
        canLock = PLUGIN:IsBiometricAuthorized(client, lock)
    elseif (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        canLock = (highestTier ~= nil)
    end
    
    if (canLock) then
        PLUGIN:SetLockState(lock.lockID, true)
        PLUGIN:PlayLockUnlockSound(lock, "buttons/button9.wav", door)
        if (IsValid(door)) then client:Notify("Locked.") end
    else
        client:Notify("You are not authorized to lock this.")
    end
    
    return true -- Prevent default keys weapon behavior
end)

hook.Add("WeaponSecondaryAttack", "ixDoorLocks_KeysWeaponUnlock", function(weapon)
    local client = weapon:GetOwner()
    if (not IsValid(client)) then return end
    
    -- Check if it's the keys weapon (check multiple possible class names)
    local weaponClass = weapon:GetClass()
    local isKeysWeapon = (weaponClass == "ix_keys" or weaponClass == "weapon_keys" or weaponClass == "gmod_tool" or string.find(weaponClass:lower(), "key"))
    if (not isKeysWeapon) then return end
    
    local trace = client:GetEyeTrace()
    if (not trace or not trace.Hit) then return end
    
    local door = trace.Entity
    if (not IsValid(door) or not door:IsDoor()) then return end
    
    -- Check if door has a locksystem lock
    local lock = PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DIGILOCK) or PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DEADLOCK)
    if (not lock) then return end -- No locksystem lock, let default behavior handle it
    
    -- Range check
    local doorPos = door:GetPos()
    local clientPos = client:GetPos()
    local distance = doorPos:Distance(clientPos)
    if (distance > 96) then 
        client:Notify("You are too far from the door.")
        return true -- Prevent default behavior
    end
    
    -- Check if door is already unlocked
    if (not lock.isLocked) then
        client:Notify("Door is already unlocked.")
        return true -- Prevent default behavior
    end
    
    -- Check authorization for unlocking
    local canUnlock = false
    local isAdminUser = isAdmin(client)
    
    if (isAdminUser) then
        canUnlock = true
    elseif (lock.mode == PLUGIN.lockModes.CODE) then
        -- For code locks, need manager/master access to unlock via keys
        canUnlock = PLUGIN:HasManagerAccess(client, lock) or PLUGIN:HasMasterAccess(client, lock)
    elseif (lock.mode == PLUGIN.lockModes.BIOMETRIC) then
        canUnlock = PLUGIN:IsBiometricAuthorized(client, lock)
    elseif (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        canUnlock = (highestTier ~= nil)
    end
    
    if (canUnlock) then
        PLUGIN:SetLockState(lock.lockID, false)
        PLUGIN:PlayLockUnlockSound(lock, "buttons/button14.wav", door)
        if (IsValid(door)) then client:Notify("Door unlocked.") end
    else
        client:Notify("You are not authorized to unlock this.")
    end
    
    return true -- Prevent default keys weapon behavior
end)
--]]

-- Hook directly into door Use to intercept keys weapon
-- This is a more direct approach that should work regardless of how Helix handles keys
-- Handle right-click on doors to open lock menu
-- Debounce tables to prevent spam
local quickToggleDebounce = {}
local requestMenuDebounce = {}

-- Quick toggle (client-sent; must have keys weapon — not hands)
net.Receive("ixDoorLocks_QuickToggle", function(_, client)
    if (not IsValid(client)) then return end

    local wep = client:GetActiveWeapon()
    if (not IsValid(wep) or wep:GetClass() ~= "ix_keys") then
        return
    end

    -- Debounce to prevent spam
    local clientID = client:SteamID64() or tostring(client:EntIndex())
    local currentTime = CurTime()
    if (quickToggleDebounce[clientID] and (currentTime - quickToggleDebounce[clientID]) < 0.2) then
        return
    end
    quickToggleDebounce[clientID] = currentTime

    local door = net.ReadEntity()
    if (not IsValid(door) or not PLUGIN:IsValidLockTarget(door)) then 
        client:Notify("You are not looking at a valid lock target.")
        return 
    end

    local lock = PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DIGILOCK) or PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DEADLOCK)
    if (not lock) then 
        client:Notify("This target does not have a lock.")
        return 
    end

    -- Range check
    local doorPos = door:GetPos()
    local clientPos = client:GetPos()
    local distance = doorPos:Distance(clientPos)
    if (distance > 96) then 
        client:Notify("You are too far from the door.")
        return 
    end

    -- Check authorization - admins are not special here; use normal mode rules.
    local canToggle = false

    if (lock.mode == PLUGIN.lockModes.CODE) then
        -- Keys quick toggle for code locks should mirror pressing "Unlock" in the menu:
        -- if locked, always prompt for code entry instead of direct unlock.
        if (lock.isLocked) then
            if (PLUGIN:TryUnlockCodeLockViaLockNotes(client, lock)) then
                return
            end

            net.Start("ixDoorLocks_OpenCodeEntry")
                net.WriteEntity(door)
                net.WriteString(lock.lockID)
            net.Send(client)
            return
        else
            canToggle = true -- Anyone can lock an unlocked code lock
        end
    elseif (lock.mode == PLUGIN.lockModes.BIOMETRIC) then
        canToggle = PLUGIN:IsBiometricAuthorized(client, lock)
    elseif (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        if (highestTier) then
            canToggle = true
        else
            -- Same as CanPlayerKnock (keys): no card but override available → open override entry UI
            local hasOverrideCode = PLUGIN:HasAnyGlobalOverrideEnabled(lock)
            local overrideModeEnabled = lock.overrideModeEnabled ~= false
            if (not hasOverrideCode and overrideModeEnabled) then
                if (lock.overrideCodeHash ~= nil) then
                    hasOverrideCode = true
                elseif (lock.groupOverrideCodeHash ~= nil) then
                    -- Support group override stored directly on this lock.
                    hasOverrideCode = true
                end
                if (not hasOverrideCode) then
                    local groupLocks = PLUGIN:GetAllGroupLocks(lock)
                    for _, groupLock in ipairs(groupLocks) do
                        if (groupLock.mode == PLUGIN.lockModes.KEYCARD and groupLock.groupOverrideCodeHash) then
                            hasOverrideCode = true
                            break
                        end
                    end
                end
            end
            if (hasOverrideCode) then
                local isLocked = lock.isLocked and true or false
                local overrideAction = isLocked and "unlock" or "lock"

                if (PLUGIN:TryKeycardOverrideViaLockNotes(client, lock, overrideAction)) then
                    return
                end

                net.Start("ixDoorLocks_OpenOverrideCodeEntry")
                    net.WriteEntity(door)
                    net.WriteString(lock.lockID)
                    net.WriteBool(isLocked)
                net.Send(client)
                return
            end
        end
    end

    if (canToggle) then
        PLUGIN:HandleToggleLock(client, lock, "keys_quick")
    else
        client:Notify("You do not have access to this lock.")
    end
end)

net.Receive("ixDoorLocks_WipeKeycard", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local itemID = net.ReadUInt(32)
    local item = ix.item.instances[itemID]
    if (not item or item.uniqueID ~= "doorlock_keycard") then return end
    if (not item:GetData("lockID")) then return end

    local inv = client:GetCharacter():GetInventory()
    local owns = false
    if (inv) then
        if (inv.GetItemByID and inv:GetItemByID(itemID, true) == item) then
            owns = true
        else
            for _, v in pairs(inv:GetItems() or {}) do
                if (v == item) then owns = true break end
            end
        end
    end
    if (not owns) then
        client:Notify("You do not have that keycard.")
        return
    end

    local wipedLockID = item:GetData("lockID")

    item:SetData("lockID", nil)
    item:SetData("keyUID", nil)
    item:SetData("serialNumber", nil)
    item:SetData("cardType", nil)
    item:SetData("cardName", nil)
    item:SetData("storyCardType", nil)
    item:SetData("storyDescription", nil)

    item.model = item:GetModel()
    item.skin = item:GetSkin()

    -- Full inventory sync to everyone viewing this inventory (not just owner), then nudge client UI to rebuild icons/model.
    if (inv and inv.Sync) then
        local recvs = inv.GetReceivers and inv:GetReceivers() or {}
        if (#recvs > 0) then
            for _, ply in ipairs(recvs) do
                if (IsValid(ply)) then
                    inv:Sync(ply)
                end
            end
        else
            inv:Sync(client)
        end
    end

    if (IsValid(client)) then
        net.Start("ixDoorLocks_KeycardWiped")
        net.Send(client)
    end

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_WIPE", wipedLockID, "item", tostring(itemID)))

    client:Notify("Keycard wiped blank.")
end)

net.Receive("ixDoorLocks_RequestMenu", function(_, client)
    if (not IsValid(client)) then return end

    -- Debounce to prevent spam
    local clientID = client:SteamID64() or tostring(client:EntIndex())
    local currentTime = CurTime()
    if (requestMenuDebounce[clientID] and (currentTime - requestMenuDebounce[clientID]) < 0.2) then
        return
    end
    requestMenuDebounce[clientID] = currentTime

    local door = net.ReadEntity()
    if (not IsValid(door) or not PLUGIN:IsValidLockTarget(door)) then return end

    local lock = PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DIGILOCK) or PLUGIN:GetDoorLock(door, PLUGIN.lockTypes.DEADLOCK)
    if (not lock) then return end

    -- Range check for lock interaction
    local doorPos = door:GetPos()
    local clientPos = client:GetPos()
    local distance = doorPos:Distance(clientPos)
    if (distance > 96) then -- 96 units = 6 feet, reasonable interaction range
        return
    end

    -- For keycard locks, check if user has any valid keycard or is admin
    if (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        local isAdminUser = isAdmin(client)
        -- Non-admins need any valid keycard to open the menu (user, manager, or master tier)
        if (not isAdminUser) then
            if (not highestTier) then
                client:Notify("You must hold a valid keycard to access this lock.")
                return
            end
        end
    end

    -- For biometric locks, check if user is inactive
    local isAdminDeactivated = false
    if (lock.mode == PLUGIN.lockModes.BIOMETRIC) then
        local char = client:GetCharacter()
        if (char) then
            local id = char:GetID()
            if (id and lock.biometricInactive and lock.biometricInactive[id]) then
                local isAdminUser = isAdmin(client)
                
                -- Send error message and sound to client
                client:Notify("ERROR: User Deactivated.")
                -- Use net message to play sound on client
                if (IsValid(client)) then
                    net.Start("ixDoorLocks_PlaySound")
                        net.WriteString("buttons/button10.wav")
                    net.Send(client)
                end
                
                if (not isAdminUser) then
                    -- Non-admin: prevent menu from opening
                    return
                else
                    -- Admin is deactivated, but allow menu with limited options (only reactivate button)
                    isAdminDeactivated = true
                end
            end
        end
    end

    -- biometric pairing: if pairing is active and this character is not yet authorized,
    -- using the door will register them and end pairing instead of opening the menu.
    if (lock.mode == PLUGIN.lockModes.BIOMETRIC and lock.pairingActive and lock.pairingUntil and CurTime() < lock.pairingUntil) then
        local char = client:GetCharacter()
        if (char) then
            local id = char:GetID()
            -- Check if already paired
            if (lock.authorizedBiometric[id]) then
                -- Stop pairing process if already paired
                lock.pairingActive = false
                lock.pairingUntil = nil
                lock.pairingMode = nil
                PLUGIN:SaveData()
                client:Notify("You are already paired with this lock. You must be promoted or removed to pair again. Pairing mode has been stopped.")
                return
            end
            
            lock.authorizedBiometric[id] = true
            
            -- If manager pairing, add to managers
            local wasManagerPairing = (lock.pairingMode == "manager")
            if (wasManagerPairing) then
                lock.biometricManagers = lock.biometricManagers or {}
                lock.biometricManagers[id] = true
            end
            
            lock.pairingActive = false
            lock.pairingUntil = nil
            lock.pairingMode = nil

            local doorEnt = PLUGIN:GetDoorFromID(lock.doorID)
            if (IsValid(doorEnt)) then
                doorEnt:EmitSound("buttons/blip1.wav")
            end

            PLUGIN:SaveData()

            PLUGIN:LogLock(client, PLUGIN:BuildLockLog("BIO_PAIR", lock, "role", wasManagerPairing and "manager" or "user", "char", tostring(id)))

            local msg = wasManagerPairing and "You have been added as a biometric manager." or "You have been added as a biometric authorized user."
            client:Notify(msg)
            return
        end
    end

    -- Open the lock menu for both digilocks and deadlocks
    local isDeadlock = (lock.type == PLUGIN.lockTypes.DEADLOCK)
    PLUGIN:OpenLockMenu(client, door, lock, isDeadlock, isAdminDeactivated)
end)

-- Authorization helpers ------------------------------------------------------

function PLUGIN:GetCharacterID(client)
    local char = IsValid(client) and client:GetCharacter() or nil
    return char and char:GetID() or nil
end

function PLUGIN:IsInstaller(client, lock)
    if (not lock or not lock.installedByCharID) then return false end
    local id = self:GetCharacterID(client)
    return id == lock.installedByCharID
end

-- Get the highest tier keycard a player has for a lock (for keycard locks only)
-- Returns: "master", "manager", "user", or nil
-- Checks all locks in the same group
function PLUGIN:GetHighestKeycardTier(client, lock)
    if (not lock or lock.mode ~= self.lockModes.KEYCARD) then return nil end
    
    local char = IsValid(client) and client:GetCharacter() or nil
    if (not char) then return nil end
    
    local inventory = char:GetInventory()
    if (not inventory) then return nil end
    
    local highestTier = nil
    local tierPriority = {master = 3, manager = 2, user = 1}
    
    -- Get all locks in the same group (including current lock)
    local groupLocks = self:GetAllGroupLocks(lock)
    
    for _, groupLock in ipairs(groupLocks) do
        for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
            local lockIDItem = item:GetData("lockID", nil)
            local keyUID = item:GetData("keyUID", nil)
            
            if (lockIDItem == groupLock.lockID and keyUID) then
                for _, cardData in ipairs(groupLock.keycards or {}) do
                    local storedUID = (type(cardData) == "table" and cardData.keyUID) or cardData
                    if (storedUID == keyUID) then
                        if (type(cardData) == "table" and cardData.active) then
                            local cardType = cardData.cardType
                            -- Handle old "installer" type as "master"
                            if (cardType == "installer") then
                                cardType = "master"
                            end
                            
                            local priority = tierPriority[cardType] or 0
                            if (not highestTier or priority > tierPriority[highestTier]) then
                                highestTier = cardType
                            end
                        elseif (type(cardData) == "string") then
                            -- Old format, treat as manager
                            if (not highestTier or tierPriority.manager > tierPriority[highestTier]) then
                                highestTier = "manager"
                            end
                        end
                        break
                    end
                end
            end
        end
    end
    
    return highestTier
end

-- Get the keyUID of the highest tier keycard a player is holding for a lock
-- Returns: keyUID string or nil
function PLUGIN:GetPlayerKeycardUID(client, lock)
    if (not lock or lock.mode ~= self.lockModes.KEYCARD) then return nil end
    
    local char = IsValid(client) and client:GetCharacter() or nil
    if (not char) then return nil end
    
    local inventory = char:GetInventory()
    if (not inventory) then return nil end
    
    local highestTier = nil
    local highestKeyUID = nil
    local tierPriority = {master = 3, manager = 2, user = 1}
    
    for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
        local lockIDItem = item:GetData("lockID", nil)
        local keyUID = item:GetData("keyUID", nil)
        
        if (lockIDItem == lock.lockID and keyUID) then
            for _, cardData in ipairs(lock.keycards or {}) do
                local storedUID = (type(cardData) == "table" and cardData.keyUID) or cardData
                if (storedUID == keyUID) then
                    if (type(cardData) == "table" and cardData.active) then
                        local cardType = cardData.cardType
                        -- Handle old "installer" type as "master"
                        if (cardType == "installer") then
                            cardType = "master"
                        end
                        
                        local priority = tierPriority[cardType] or 0
                        if (not highestTier or priority > tierPriority[highestTier]) then
                            highestTier = cardType
                            highestKeyUID = keyUID
                        end
                    elseif (type(cardData) == "string") then
                        -- Old format, treat as manager
                        if (not highestTier or tierPriority.manager > tierPriority[highestTier]) then
                            highestTier = "manager"
                            highestKeyUID = keyUID
                        end
                    end
                    break
                end
            end
        end
    end
    
    return highestKeyUID
end

function PLUGIN:IsManager(client, lock)
    local id = self:GetCharacterID(client)
    if (not id or not lock) then return false end

    -- Check all locks in the same group
    local groupLocks = self:GetAllGroupLocks(lock)
    for _, groupLock in ipairs(groupLocks) do
        if (groupLock.authorizedChars and groupLock.authorizedChars[id]) then
            return true
        end
    end

    return false
end

function PLUGIN:IsBiometricAuthorized(client, lock)
    local id = self:GetCharacterID(client)
    if (not id or not lock) then return false end

    -- Check all locks in the same group
    local groupLocks = self:GetAllGroupLocks(lock)
    for _, groupLock in ipairs(groupLocks) do
        if (groupLock.authorizedBiometric and groupLock.authorizedBiometric[id]) then
            -- Check if user is inactive
            if (not groupLock.biometricInactive or not groupLock.biometricInactive[id]) then
                return true
            end
        end
    end

    return false
end

-- Helper function to refresh the keycard list for a client
function PLUGIN:RefreshKeycardList(client, lock)
    if (not IsValid(client) or not lock or lock.mode ~= self.lockModes.KEYCARD) then return end
    
    local char = client:GetCharacter()
    if (not char) then return end

    local inventory = char:GetInventory()
    if (not inventory) then return end

    -- Check highest tier card held
    local highestTier = self:GetHighestKeycardTier(client, lock)
    if (not highestTier or (highestTier ~= "master" and highestTier ~= "manager")) then
        return -- No permission to view
    end

    -- Build keycard list from all locks in the same group (filter story cards for non-admins)
    local cards = {}
    local isAdminViewer = isAdmin(client)
    
    -- Get all locks in the same group (including current lock)
    local groupLocks = self:GetAllGroupLocks(lock)
    
    for _, groupLock in ipairs(groupLocks) do
        for _, cardData in ipairs(groupLock.keycards or {}) do
            if (type(cardData) == "table") then
                -- Filter out story cards if viewer is not admin
                if (not (cardData.storyCardType and not isAdminViewer)) then
                    local cardType = cardData.cardType
                    -- Convert old "installer" type to "master" for display
                    if (cardType == "installer") then
                        cardType = "master"
                    end
                    table.insert(cards, {
                        serialNumber = cardData.serialNumber,
                        keyUID = cardData.keyUID,
                        cardType = cardType,
                        cardName = cardData.cardName or "",
                        active = cardData.active,
                        storyCardType = cardData.storyCardType,
                        lockID = groupLock.lockID, -- Include lockID to show which lock the card belongs to
                        isFromGroup = (groupLock.lockID ~= lock.lockID) -- Mark if from another lock in the group
                    })
                end
            end
        end
    end

    -- Get the keyUID of the card being used
    local userKeyUID = self:GetPlayerKeycardUID(client, lock)
    local door = self:GetDoorFromID(lock.doorID)
    
    net.Start("ixDoorLocks_KeycardView")
        net.WriteString(lock.lockID)
        net.WriteEntity(door) -- Send door entity for Back button
        net.WriteBool(highestTier == "master")
        net.WriteString(userKeyUID or "") -- Pass user's keyUID to prevent self-disable
        net.WriteTable(cards)
    net.Send(client)
end

-- Helper function to refresh the biometric user list for a client
-- Includes users from this lock and from other locks in the same group (with isFromGroup), like keycard view
function PLUGIN:RefreshBiometricUserList(client, lock)
    if (not IsValid(client) or not lock or lock.mode ~= self.lockModes.BIOMETRIC) then return end
    
    local isBioManager = self:IsBiometricManager(client, lock)
    local isInstaller = self:IsInstaller(client, lock)
    local isAdminUser = isAdmin(client)
    if (not isBioManager and not isInstaller and not isAdminUser) then
        return -- No permission to view
    end

    local users = {}
    local seenIDs = {} -- Dedupe: char only appears once (this lock takes precedence over group)

    local function addUser(charID, sourceLock, isFromGroup)
        if (seenIDs[charID]) then return end
        seenIDs[charID] = true
        local char = ix.char.loaded[charID]
        if (not char) then return end
        local isInactive = sourceLock.biometricInactive and sourceLock.biometricInactive[charID] or false
        local isMaster = (charID == sourceLock.installedByCharID) or (sourceLock.masterGranted and sourceLock.masterGranted[charID] or false)
        local isManager = (not isMaster) and (sourceLock.biometricManagers and sourceLock.biometricManagers[charID] or false)
        table.insert(users, {
            id = charID,
            name = char:GetName(),
            isManager = isManager,
            isMaster = isMaster,
            isInactive = isInactive,
            isFromGroup = isFromGroup
        })
    end

    -- This lock's users first (not from group)
    for id, _ in pairs(lock.authorizedBiometric or {}) do
        addUser(id, lock, false)
    end

    -- Then users from other locks in the same group (group-inherited, display-only like keycards)
    local groupLocks = self:GetAllGroupLocks(lock)
    for _, groupLock in ipairs(groupLocks) do
        if (groupLock.lockID ~= lock.lockID) then
            for id, _ in pairs(groupLock.authorizedBiometric or {}) do
                addUser(id, groupLock, true)
            end
        end
    end

    local charID = self:GetCharacterID(client)
    local door = self:GetDoorFromID(lock.doorID)
    net.Start("ixDoorLocks_BiometricUserList")
        net.WriteString(lock.lockID)
        net.WriteEntity(door) -- Send door entity for Back button
        net.WriteBool(true) -- All masters can manage other users (but not themselves, handled server-side)
        net.WriteUInt(charID or 0, 32) -- Pass current user ID to prevent self-actions
        net.WriteBool(isAdminUser) -- Pass admin status
        net.WriteTable(users)
    net.Send(client)
end

-- Get all locks in the same group (same mode only, includes current lock)
function PLUGIN:GetAllGroupLocks(lock)
    if (not lock or not lock.groupCode or lock.groupCode == "") then 
        return {lock} -- Return just this lock if no group
    end
    
    local groupLocks = {lock}
    for lockID, otherLock in pairs(self.locks) do
        if (otherLock ~= lock and 
            otherLock.groupCode and otherLock.groupCode ~= "" and
            otherLock.groupCode == lock.groupCode and 
            otherLock.mode == lock.mode) then
            table.insert(groupLocks, otherLock)
        end
    end
    return groupLocks
end

-- Get all other locks in the same group (same mode only, excludes current lock)
function PLUGIN:GetGroupLocks(lock)
    if (not lock or not lock.groupCode or lock.groupCode == "") then 
        return {} -- Return empty if no group
    end
    
    local groupLocks = {}
    for lockID, otherLock in pairs(self.locks) do
        if (otherLock ~= lock and 
            otherLock.groupCode and otherLock.groupCode ~= "" and
            otherLock.groupCode == lock.groupCode and 
            otherLock.mode == lock.mode) then
            table.insert(groupLocks, otherLock)
        end
    end
    return groupLocks
end

-- Check if client has master access (installer, admin-granted master, or keycard master tier)
-- Code locks: no one is treated as master (installer not special; access only via manager code or one-time admin)
function PLUGIN:HasMasterAccess(client, lock)
    if (not lock) then return false end
    
    if (lock.mode == self.lockModes.CODE) then
        return false -- Code locks never grant persistent master; use manager code or Admin: Manager Access Mode
    end
    
    -- Get all locks in the same group (including current lock)
    local groupLocks = self:GetAllGroupLocks(lock)
    
    for _, groupLock in ipairs(groupLocks) do
        -- Check if installer
        if (self:IsInstaller(client, groupLock)) then
            return true
        end
        
        -- For biometric locks, check if admin-granted master
        if (groupLock.mode == self.lockModes.BIOMETRIC) then
            local id = self:GetCharacterID(client)
            if (id and groupLock.masterGranted and groupLock.masterGranted[id]) then
                return true
            end
        end
        
        -- For keycard locks, check if holder has master-tier keycard
        if (groupLock.mode == self.lockModes.KEYCARD) then
            local highestTier = self:GetHighestKeycardTier(client, groupLock)
            if (highestTier == "master") then
                return true
            end
        end
    end
    
    return false
end

-- Check if client has manager code access (for code locks)
function PLUGIN:HasManagerAccess(client, lock)
    if (not lock or lock.mode ~= self.lockModes.CODE) then return false end
    return self:IsManager(client, lock)
end

-- Code locks: check if this client has an active manager session for this specific lock (per character, per lock)
function PLUGIN:HasCodeLockManagerSession(client, lock)
    if (not lock or lock.mode ~= self.lockModes.CODE) then return false end
    local lockID = lock.lockID
    local charID = self:GetCharacterID(client)
    if (not lockID or not charID) then return false end
    self.codeLockManagerSession = self.codeLockManagerSession or {}
    return not not (self.codeLockManagerSession[lockID] and self.codeLockManagerSession[lockID][charID])
end

-- Start a code lock manager session for this client on this lock; expires after 5 minutes if not used
function PLUGIN:StartCodeLockManagerSession(client, lock)
    if (not lock or lock.mode ~= self.lockModes.CODE) then return end
    local lockID = lock.lockID
    local charID = self:GetCharacterID(client)
    if (not lockID or not charID) then return end
    local timerName = "ixDoorLocks_ManagerSession_" .. lockID .. "_" .. tostring(charID)
    timer.Remove(timerName)
    self.codeLockManagerSession = self.codeLockManagerSession or {}
    self.codeLockManagerSession[lockID] = self.codeLockManagerSession[lockID] or {}
    self.codeLockManagerSession[lockID][charID] = true
    timer.Create(timerName, 5 * 60, 1, function()
        if (not PLUGIN.codeLockManagerSession or not PLUGIN.codeLockManagerSession[lockID]) then return end
        PLUGIN.codeLockManagerSession[lockID][charID] = nil
        if (next(PLUGIN.codeLockManagerSession[lockID]) == nil) then
            PLUGIN.codeLockManagerSession[lockID] = nil
        end
        timer.Remove(timerName)
    end)
end

-- Consume (clear) code lock manager session for this client on this lock; also removes the 5-minute expiry timer
function PLUGIN:ConsumeCodeLockManagerSession(client, lock)
    if (not lock or lock.mode ~= self.lockModes.CODE) then return end
    local lockID = lock.lockID
    local charID = self:GetCharacterID(client)
    if (not lockID or not charID or not self.codeLockManagerSession or not self.codeLockManagerSession[lockID]) then return end
    local timerName = "ixDoorLocks_ManagerSession_" .. lockID .. "_" .. tostring(charID)
    timer.Remove(timerName)
    self.codeLockManagerSession[lockID][charID] = nil
    if (next(self.codeLockManagerSession[lockID]) == nil) then
        self.codeLockManagerSession[lockID] = nil
    end
end

-- Check if client is a biometric manager
-- Checks all locks in the same group
function PLUGIN:IsBiometricManager(client, lock)
    if (not lock or lock.mode ~= self.lockModes.BIOMETRIC) then return false end
    local id = self:GetCharacterID(client)
    if (not id) then return false end
    
    -- Check all locks in the same group
    local groupLocks = self:GetAllGroupLocks(lock)
    for _, groupLock in ipairs(groupLocks) do
        if (groupLock.biometricManagers and groupLock.biometricManagers[id]) then
            return true
        end
    end
    
    return false
end

-- Lock toggle handling.
function PLUGIN:HandleToggleLock(client, lock, via)
    if (not lock) then return end

    via = via or "menu"
    local isLocked = lock.isLocked and true or false
    local isAdminUser = isAdmin(client)

    local door = self:GetDoorFromID(lock.doorID)
    local keycardTier = (lock.mode == self.lockModes.KEYCARD) and self:GetHighestKeycardTier(client, lock) or nil

    -- locking (from unlocked state)
    if (not isLocked) then
        -- Check authorization for locking
        local canLock = false
        
        if (isAdminUser) then
            canLock = true
        elseif (lock.mode == self.lockModes.CODE) then
            canLock = true -- Anyone can lock a code lock
        elseif (lock.mode == self.lockModes.BIOMETRIC) then
            canLock = self:IsBiometricAuthorized(client, lock)
        elseif (lock.mode == self.lockModes.KEYCARD) then
            local highestTier = self:GetHighestKeycardTier(client, lock)
            canLock = (highestTier ~= nil)
        else
            canLock = self.config.allowAnyoneToLock or self:IsManager(client, lock) or self:IsBiometricAuthorized(client, lock)
        end

        if (not canLock) then
            client:Notify("You are not authorized to lock this.")
            return
        end

        self:SetLockState(lock.lockID, true, client, via, {tier = keycardTier})
        self:PlayLockUnlockSound(lock, "buttons/button9.wav", door)
        if (IsValid(door)) then client:Notify("Locked") end
        -- Code lock: consuming manager session on lock
        self:ConsumeCodeLockManagerSession(client, lock)

        return
    end

    -- unlocking (admins can always unlock)
    if (isAdminUser) then
        self:SetLockState(lock.lockID, false, client, via .. "_admin")
        self:PlayLockUnlockSound(lock, "buttons/button14.wav", door)
        if (IsValid(door)) then client:Notify("Door unlocked.") end
        return
    end

    if (lock.mode == self.lockModes.KEYCARD) then
        local char = client:GetCharacter()
        if (not char) then
            client:Notify("You are not authorized to unlock this.")
            return
        end

        local inventory = char:GetInventory()
        if (not inventory) then
            client:Notify("You are not authorized to unlock this.")
            return
        end

        local hasCard = false
        -- Get all locks in the same group (including current lock)
        local groupLocks = self:GetAllGroupLocks(lock)
        
        for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
            local itemLockID = item:GetData("lockID", nil)
            local keyUID = item:GetData("keyUID", nil)

            -- Check if this keycard matches any lock in the group
            for _, groupLock in ipairs(groupLocks) do
                if (itemLockID == groupLock.lockID and keyUID) then
                    for _, cardData in ipairs(groupLock.keycards or {}) do
                        local storedUID = (type(cardData) == "table" and cardData.keyUID) or cardData
                        if (storedUID == keyUID) then
                            -- Check if card is active
                            if (type(cardData) == "table" and cardData.active) then
                                hasCard = true
                                break
                            end
                        end
                    end
                end
                if (hasCard) then break end
            end

            if (hasCard) then break end
        end

        if (not hasCard) then
            client:Notify("You do not have a valid active keycard for this lock.")
            return
        end

        self:SetLockState(lock.lockID, false, client, via, {tier = keycardTier})
        self:PlayLockUnlockSound(lock, "buttons/button14.wav", door)
        if (IsValid(door)) then client:Notify("Door unlocked.") end

        return
    elseif (lock.mode == self.lockModes.BIOMETRIC) then
        if (not self:IsBiometricAuthorized(client, lock)) then
            client:Notify("Access denied.")
            return
        end

        self:SetLockState(lock.lockID, false, client, via)
        self:PlayLockUnlockSound(lock, "buttons/button14.wav", door)
        if (IsValid(door)) then client:Notify("Door unlocked.") end

        return
    elseif (lock.mode == self.lockModes.CODE) then
        -- For code locks, only an active manager session can toggle (unlock) from menu; user code uses code entry UI
        if (not self:HasCodeLockManagerSession(client, lock)) then
            client:Notify("You must enter the code to unlock this.")
            return
        end

        self:SetLockState(lock.lockID, false, client, via .. "_mgr_session", {mgr = true})
        self:PlayLockUnlockSound(lock, "buttons/button14.wav", door)
        if (IsValid(door)) then client:Notify("Door unlocked.") end
        self:ConsumeCodeLockManagerSession(client, lock)

        return
    end
end

-- Lock menu handling ---------------------------------------------------------

function PLUGIN:OpenLockMenu(client, door, lock, isDeadlock, isAdminDeactivated)
    if (not IsValid(client) or not lock) then return end

    -- Check if admin is deactivated (if not passed as parameter)
    if (isAdminDeactivated == nil) then
        isAdminDeactivated = false
        if (lock.mode == self.lockModes.BIOMETRIC) then
            local char = client:GetCharacter()
            if (char) then
                local id = char:GetID()
                if (id and lock.biometricInactive and lock.biometricInactive[id] and isAdmin(client)) then
                    isAdminDeactivated = true
                end
            end
        end
    end

    local isManager = self:IsManager(client, lock)
    local isBio = self:IsBiometricAuthorized(client, lock)
    local isBioManager = self:IsBiometricManager(client, lock)
    -- Code locks: manager access for this config session (verified manager code or Admin: Manager Access Mode); session consumed on remove/change_user/change_manager
    local hasManager = false
    if (lock.mode == self.lockModes.CODE) then
        self.codeLockManagerSession = self.codeLockManagerSession or {}
        local lockID = lock.lockID
        local charID = self:GetCharacterID(client)
        if (lockID and charID and self.codeLockManagerSession[lockID] and self.codeLockManagerSession[lockID][charID]) then
            hasManager = true
            -- Do not consume session here; consume on remove / change_user / change_manager so Remove Lock is available this session
        end
    else
        hasManager = self:HasManagerAccess(client, lock)
    end
    local hasMaster = self:HasMasterAccess(client, lock)
    -- For keycard locks, check if user has a valid keycard and what tier (based ONLY on keycards held)
    local hasKeycard = false
    local isKeycardMaster = false
    local isKeycardManager = false
    if (lock.mode == self.lockModes.KEYCARD) then
        local highestTier = self:GetHighestKeycardTier(client, lock)
        hasKeycard = (highestTier ~= nil)
        -- Keycard access is based ONLY on keycards held, not installer status
        isKeycardMaster = (highestTier == "master")
        isKeycardManager = (highestTier == "manager" or highestTier == "master")
    end
    local admin = isAdmin(client)

    -- Check if lock has override code (for keycard locks)
    -- Check personal override code, or group override codes from any lock in the group
    local hasOverrideCode = false
    local overrideModeEnabled = true
    local hasPersonalOverrideCode = false
    local hasGroupOverrideCode = false
    
    if (lock.mode == self.lockModes.KEYCARD) then
        overrideModeEnabled = lock.overrideModeEnabled ~= false -- Default to true if nil
        
        -- Check personal override code
        hasPersonalOverrideCode = (lock.overrideCodeHash ~= nil)
        
        -- Check group override codes from all locks in the group
        local groupLocks = self:GetAllGroupLocks(lock)
        for _, groupLock in ipairs(groupLocks) do
            if (groupLock.mode == self.lockModes.KEYCARD and groupLock.groupOverrideCodeHash) then
                hasGroupOverrideCode = true
                break
            end
        end
        
        -- Has override code if any global override is enabled, or override mode with a personal/group code
        hasOverrideCode = self:HasAnyGlobalOverrideEnabled(lock)
            or (overrideModeEnabled and (hasPersonalOverrideCode or hasGroupOverrideCode))
    end

    net.Start("ixDoorLocks_OpenMenu")
        net.WriteEntity(door)
        net.WriteString(lock.lockID or "")
        net.WriteBool(isDeadlock and true or false)
        net.WriteString(lock.type or "")
        net.WriteString(lock.mode or "")
        net.WriteBool(lock.isLocked and true or false)
        net.WriteBool(isManager)
        net.WriteBool(isBio)
        net.WriteBool(isBioManager)
        net.WriteBool(hasManager) -- Manager access (from manager code)
        net.WriteBool(hasMaster) -- Master access (installer/admin)
        net.WriteBool(hasKeycard) -- Has valid keycard for keycard locks
        net.WriteBool(isKeycardMaster) -- Master tier keycard for keycard locks
        net.WriteBool(isKeycardManager) -- Manager or master tier keycard for keycard locks
        net.WriteBool(hasOverrideCode) -- Whether lock has override code available
        net.WriteBool(overrideModeEnabled) -- Override mode enabled state
        net.WriteBool(hasPersonalOverrideCode) -- Whether personal override code exists
        net.WriteBool(hasGroupOverrideCode) -- Whether group override code exists
        net.WriteBool(admin) -- Admin status
        net.WriteBool(isAdminDeactivated) -- Admin is deactivated (limited menu)
        -- Get lock settings (defaults)
        local autolockEnabled = lock.autolockEnabled ~= false -- Default to true
        local retainDoorState = lock.retainDoorState == true -- Legacy
        local defaultDoorState = lock.defaultDoorState or "ignore" -- "open" | "closed" | "ignore"
        net.WriteBool(autolockEnabled) -- Autolock setting
        net.WriteBool(retainDoorState) -- Legacy (for backward compat)
        net.WriteString(defaultDoorState) -- Default Door State
        net.WriteBool(lock.allDoorsPlaySounds == true) -- All Doors Play Sounds (default false)
        net.WriteUInt(self:GetHackUnlockedSkillRequired(lock), 8)
        -- Lock notes: client can skip local code/override prompts when server knows notes already match.
        local lockNotesBypassCode = false
        if (lock.mode == self.lockModes.CODE and lock.isLocked) then
            local char = client:GetCharacter()
            if (char and self:EvaluateLockNotesCodeLock(lock, char)) then
                lockNotesBypassCode = true
            end
        end

        local lockNotesBypassKeycardOverride = false
        if (lock.mode == self.lockModes.KEYCARD) then
            local char = client:GetCharacter()
            if (char and self:CanUseLockNotesForKeycardOverride(lock, char)) then
                lockNotesBypassKeycardOverride = true
            end
        end

        net.WriteBool(lockNotesBypassCode)
        net.WriteBool(lockNotesBypassKeycardOverride)
        net.WriteUInt(#self.GLOBAL_OVERRIDE_DEFS, 3)

        for _, def in ipairs(self.GLOBAL_OVERRIDE_DEFS) do
            net.WriteString(def.id)
            net.WriteString(def.label)
            net.WriteBool(self:IsGlobalOverrideEnabled(lock, def.id))
            net.WriteBool(def.adminOnlyDisable == true)
        end
    net.Send(client)
end

-- Deadlock entity use entry point.
function PLUGIN:OnDeadlockUsed(client, ent)
    if (not IsValid(client) or not IsValid(ent)) then return end

    local lockID = ent:GetLockID()
    local lock = self:GetLock(lockID)
    if (not lock) then return end

    -- Range check for lock interaction
    local entPos = ent:GetPos()
    local clientPos = client:GetPos()
    local distance = entPos:Distance(clientPos)
    if (distance > 96) then
        return
    end

    -- For biometric locks, check if user is inactive
    local isAdminDeactivated = false
    if (lock.mode == self.lockModes.BIOMETRIC) then
        local char = client:GetCharacter()
        if (char) then
            local id = char:GetID()
            if (id and lock.biometricInactive and lock.biometricInactive[id]) then
                local isAdminUser = isAdmin(client)
                
                -- Send error message and sound to client
                client:Notify("ERROR: User Deactivated.")
                -- Use net message to play sound on client
                if (IsValid(client)) then
                    net.Start("ixDoorLocks_PlaySound")
                        net.WriteString("buttons/button10.wav")
                    net.Send(client)
                end
                
                if (not isAdminUser) then
                    -- Non-admin: prevent menu from opening
                    return
                else
                    -- Admin is deactivated, but allow menu with limited options (only reactivate button)
                    isAdminDeactivated = true
                end
            end
        end
    end

    -- biometric pairing support on the entity as well.
    if (lock.mode == self.lockModes.BIOMETRIC and lock.pairingActive and lock.pairingUntil and CurTime() < lock.pairingUntil) then
        local char = client:GetCharacter()
        if (char) then
            local id = char:GetID()
            -- Check if already paired
            if (lock.authorizedBiometric[id]) then
                -- Stop pairing process if already paired
                lock.pairingActive = false
                lock.pairingUntil = nil
                lock.pairingMode = nil
                PLUGIN:SaveData()
                client:Notify("You are already paired with this lock. You must be promoted or removed to pair again. Pairing mode has been stopped.")
                return
            end
            
            lock.authorizedBiometric[id] = true
            
            -- If manager pairing, add to managers
            local wasManagerPairing = (lock.pairingMode == "manager")
            if (wasManagerPairing) then
                lock.biometricManagers = lock.biometricManagers or {}
                lock.biometricManagers[id] = true
            end
            
            lock.pairingActive = false
            lock.pairingUntil = nil
            lock.pairingMode = nil

            ent:EmitSound("buttons/blip1.wav")

            self:SaveData()

            local msg = wasManagerPairing and "You have been added as a biometric manager." or "You have been added as a biometric authorized user."
            client:Notify(msg)
            return
        end
    end

    local door = self:GetDoorFromID(lock.doorID) or ent.door or ent
    self:OpenLockMenu(client, door, lock, true, isAdminDeactivated)
end

-- Net handling for menu actions and code submission -------------------------

net.Receive("ixDoorLocks_DoAction", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local action = net.ReadString()
    local lockID = net.ReadString()

    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end

    if (action == "toggle") then
        PLUGIN:HandleToggleLock(client, lock)

    elseif (action == "remove") then
        -- For keycard locks, master tier keycard holders can remove
        -- For code locks: admins or anyone with current manager session (entered correct manager code this session)
        -- For other locks, Masters (installers/admins) can remove
        local canRemove = false
        if (lock.mode == PLUGIN.lockModes.KEYCARD) then
            local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
            canRemove = (highestTier == "master")
        elseif (lock.mode == PLUGIN.lockModes.CODE) then
            -- Only active manager session (admins use Admin: Remove Lock)
            canRemove = PLUGIN:HasCodeLockManagerSession(client, lock)
        else
            canRemove = PLUGIN:HasMasterAccess(client, lock)
        end

        if (not canRemove) then
            client:Notify("You are not authorized to remove this lock.")
            return
        end

        PLUGIN:ConsumeCodeLockManagerSession(client, lock)

        local char = client:GetCharacter()
        local cid = char and char:GetID() or nil
        PLUGIN:RemoveLock(lockID, true, cid, client, "menu")
        client:Notify("Lock removed.")

    elseif (action == "admin_remove") then
        if (not isAdmin(client)) then
            client:Notify("You must be an admin to do that.")
            return
        end

        local char = client:GetCharacter()
        local charID = char and char:GetID() or nil
        PLUGIN:RemoveLock(lockID, true, charID, client, "admin")
        client:Notify("Lock removed (admin override).")
    elseif (action == "admin_master_self") then
        if (not isAdmin(client)) then
            client:Notify("You must be an admin to do that.")
            return
        end

        local char = client:GetCharacter()
        if (not char) then return end
        local charID = char:GetID()

        if (lock.mode == PLUGIN.lockModes.CODE) then
            PLUGIN:StartCodeLockManagerSession(client, lock)
            PLUGIN:LogLock(client, PLUGIN:BuildLockLog("ADMIN_MGR_SESSION", lock))
            client:Notify("Manager access mode opened (one-time, 5 min).")
            local door = PLUGIN:GetDoorFromID(lock.doorID)
            local isDeadlock = (lock.type == PLUGIN.lockTypes.DEADLOCK)
            PLUGIN:OpenLockMenu(client, door, lock, isDeadlock, false)
        elseif (lock.mode == PLUGIN.lockModes.BIOMETRIC) then
            -- Add admin as biometric authorized and mark as master via admin grant
            lock.authorizedBiometric = lock.authorizedBiometric or {}
            lock.authorizedBiometric[charID] = true
            -- Mark as master via admin grant (not as manager)
            lock.masterGranted = lock.masterGranted or {}
            lock.masterGranted[charID] = true
            -- Don't add to biometricManagers - admins are masters, not managers
            PLUGIN:SaveData()
            client:Notify("You are now a master on this biometric lock.")
        end
    elseif (action == "admin_print_master") then
        if (lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end
        
        if (not isAdmin(client)) then
            client:Notify("You must be an admin to do that.")
            return
        end

        local char = client:GetCharacter()
        if (not char) then return end

        local inventory = char:GetInventory()
        if (not inventory) then return end

        -- Admin can print master cards even when door is locked; ignore keycard limit so admins can always administrate
        lock.keycards = lock.keycards or {}
        lock.nextSerialNumber = lock.nextSerialNumber or 1

        local serial = lock.nextSerialNumber
        lock.nextSerialNumber = serial + 1
        local keyUID = tostring(util.CRC(lock.lockID .. os.time() .. math.random() .. serial))

        table.insert(lock.keycards, {
            serialNumber = serial,
            keyUID = keyUID,
            cardType = "master",
            cardName = "Master",
            active = true
        })

        if (inventory:Add("doorlock_keycard", 1, {
            lockID = lock.lockID,
            keyUID = keyUID,
            serialNumber = serial,
            cardType = "master",
            cardName = "Master"
        }) == false) then
            ix.item.Spawn("doorlock_keycard", client, nil, nil, {
                lockID = lock.lockID,
                keyUID = keyUID,
                serialNumber = serial,
                cardType = "master",
                cardName = "Master"
            })
        end

        PLUGIN:SaveData()

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_PRINT", lock, "via", "admin", "type", "master", "serial", tostring(serial)))

        client:Notify("Master keycard printed.")
    elseif (action == "mode_action") then
        if (lock.mode == PLUGIN.lockModes.BIOMETRIC) then
            -- start regular biometric pairing (only managers/installer)
            local isInstaller = PLUGIN:IsInstaller(client, lock)
            local isBioManager = PLUGIN:IsBiometricManager(client, lock)
            
            if (not isInstaller and not isBioManager) then
                client:Notify("Only biometric managers or the installer can start pairing.")
                return
            end

            if (lock.isLocked) then
                client:Notify("Unlock the door before starting pairing.")
                return
            end

            lock.pairingActive = true
            lock.pairingUntil = CurTime() + PLUGIN.config.pairingDuration
            lock.pairingMode = "regular"

            local door = PLUGIN:GetDoorFromID(lock.doorID)
            if (IsValid(door)) then
                door:EmitSound("buttons/button1.wav")
            end

            PLUGIN:SaveData()

            PLUGIN:LogLock(client, PLUGIN:BuildLockLog("BIO_PAIR_START", lock, "role", "user"))

            client:Notify("Biometric pairing active. Have another player use the lock.")

        elseif (lock.mode == PLUGIN.lockModes.KEYCARD) then
            -- print a new keycard for keyholders (those with a valid card)
            local char = client:GetCharacter()
            if (not char) then return end

            local inventory = char:GetInventory()
            if (not inventory) then return end

            if (ix.config.Get("requireUnlockedDoorForPrinting", false) and lock.isLocked) then
                client:Notify("Unlock the door before printing new keycards.")
                return
            end

            -- Check highest tier card held (checks all locks in the same group)
            local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
            if (not highestTier or (highestTier ~= "master" and highestTier ~= "manager")) then
                client:Notify("You must hold a master or manager keycard for this lock (or a lock in the same group) to print a new one.")
                return
            end

            lock.keycards = lock.keycards or {}
            lock.nextSerialNumber = lock.nextSerialNumber or 1

            if (#lock.keycards >= ix.config.Get("maxKeycardsPerLock", 10)) then
                client:Notify("This lock already has the maximum number of keycards.")
                return
            end

            -- Open UI to select card type and name
            local door = PLUGIN:GetDoorFromID(lock.doorID)
            net.Start("ixDoorLocks_KeycardPrintMenu")
                net.WriteString(lockID)
                net.WriteBool(highestTier == "master") -- Can print master cards if holding master card
                net.WriteEntity(door or NULL) -- Send door entity for trace line
            net.Send(client)

        end
    elseif (action == "biometric_manager_pairing") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        local isBioManager = PLUGIN:IsBiometricManager(client, lock)
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        if (not isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric managers or masters can start manager pairing.")
            return
        end

        if (lock.isLocked) then
            client:Notify("Unlock the door before starting pairing.")
            return
        end

        lock.pairingActive = true
        lock.pairingUntil = CurTime() + PLUGIN.config.pairingDuration
        lock.pairingMode = "manager"

        local door = PLUGIN:GetDoorFromID(lock.doorID)
        if (IsValid(door)) then
            door:EmitSound("buttons/button1.wav")
        end

        PLUGIN:SaveData()

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("BIO_PAIR_START", lock, "role", "manager"))

        client:Notify("Manager pairing active. Have another player use the lock.")
    elseif (action == "biometric_view_users") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        local isBioManager = PLUGIN:IsBiometricManager(client, lock)
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        if (not isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric managers or masters can view the user list.")
            return
        end

        -- Use the helper function
        PLUGIN:RefreshBiometricUserList(client, lock)
    elseif (action == "biometric_clear_users") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        local isBioManager = PLUGIN:IsBiometricManager(client, lock)
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        if (not isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric managers or masters can clear the user list.")
            return
        end

        local charID = PLUGIN:GetCharacterID(client)
        lock.authorizedBiometric = {}
        lock.biometricManagers = {}
        lock.biometricInactive = {} -- Also clear inactive list
        -- Note: masterGranted is intentionally NOT cleared, as admin-granted masters should persist
        
        -- Keep current master (the one clearing) as manager
        if (charID) then
            lock.authorizedBiometric[charID] = true
            lock.biometricManagers[charID] = true
        end

        PLUGIN:SaveData()

        client:Notify("Biometric user list cleared.")
    elseif (action == "biometric_remove_user") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isManager = PLUGIN:IsBiometricManager(client, lock)
        
        if (not isInstaller and not isManager) then
            client:Notify("Only biometric managers or the installer can remove users.")
            return
        end

        local targetID = net.ReadUInt(32)
        if (not targetID) then return end

        -- Resolve which lock in the group actually has this user (for group-inherited users)
        local targetLock = lock
        if (not lock.authorizedBiometric or not lock.authorizedBiometric[targetID]) then
            local groupLocks = PLUGIN:GetAllGroupLocks(lock)
            for _, groupLock in ipairs(groupLocks) do
                if (groupLock.authorizedBiometric and groupLock.authorizedBiometric[targetID]) then
                    targetLock = groupLock
                    break
                end
            end
        end
        if (not targetLock.authorizedBiometric or not targetLock.authorizedBiometric[targetID]) then
            client:Notify("User not found on this lock or group.")
            return
        end

        -- Prevent removing yourself (unless you're a manager removing yourself)
        local charID = PLUGIN:GetCharacterID(client)
        if (targetID == charID) then
            if (isInstaller) then
                client:Notify("Cannot remove yourself from the biometric list.")
                return
            elseif (isManager) then
                -- Managers can remove themselves - allow it
            else
                client:Notify("Cannot remove yourself from the biometric list.")
                return
            end
        end
        
        -- Only masters (installers) or admins can remove managers, managers cannot remove other managers
        local targetIsManager = targetLock.biometricManagers and targetLock.biometricManagers[targetID] or false
        local isAdminUser = isAdmin(client)
        if (targetIsManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric masters or admins can remove managers.")
            return
        end

        targetLock.authorizedBiometric[targetID] = nil
        targetLock.biometricManagers[targetID] = nil
        if (targetLock.masterGranted) then
            targetLock.masterGranted[targetID] = nil
        end
        if (targetLock.biometricInactive) then
            targetLock.biometricInactive[targetID] = nil
        end

        PLUGIN:SaveData()

        client:Notify("User removed from biometric list.")
        
        PLUGIN:RefreshBiometricUserList(client, lock)
    elseif (action == "biometric_promote_user") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        local isBioManager = PLUGIN:IsBiometricManager(client, lock)
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        
        if (not isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric managers or masters can promote users.")
            return
        end

        local targetID = net.ReadUInt(32)
        if (not targetID) then return end

        local targetLock = lock
        if (not lock.authorizedBiometric or not lock.authorizedBiometric[targetID]) then
            local groupLocks = PLUGIN:GetAllGroupLocks(lock)
            for _, groupLock in ipairs(groupLocks) do
                if (groupLock.authorizedBiometric and groupLock.authorizedBiometric[targetID]) then
                    targetLock = groupLock
                    break
                end
            end
        end
        if (not targetLock.authorizedBiometric or not targetLock.authorizedBiometric[targetID]) then
            client:Notify("User is not authorized on this lock or group.")
            return
        end

        local charID = PLUGIN:GetCharacterID(client)
        if (targetID == charID) then
            client:Notify("You are already a manager or master.")
            return
        end

        if (targetLock.biometricManagers and targetLock.biometricManagers[targetID]) then
            client:Notify("User is already a manager.")
            return
        end

        targetLock.biometricManagers = targetLock.biometricManagers or {}
        targetLock.biometricManagers[targetID] = true

        PLUGIN:SaveData()

        client:Notify("User promoted to biometric manager.")
        
        PLUGIN:RefreshBiometricUserList(client, lock)
    elseif (action == "biometric_promote_to_master") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        if (not isInstaller and not isAdminUser) then
            client:Notify("Only biometric masters can promote to master.")
            return
        end

        local targetID = net.ReadUInt(32)
        if (not targetID) then return end

        local targetLock = lock
        if (not lock.authorizedBiometric or not lock.authorizedBiometric[targetID]) then
            local groupLocks = PLUGIN:GetAllGroupLocks(lock)
            for _, groupLock in ipairs(groupLocks) do
                if (groupLock.authorizedBiometric and groupLock.authorizedBiometric[targetID]) then
                    targetLock = groupLock
                    break
                end
            end
        end
        if (not targetLock.authorizedBiometric or not targetLock.authorizedBiometric[targetID]) then
            client:Notify("User is not authorized on this lock or group.")
            return
        end

        if (not targetLock.biometricManagers or not targetLock.biometricManagers[targetID]) then
            client:Notify("User must be a manager before promoting to master.")
            return
        end

        if (targetID == targetLock.installedByCharID) then
            client:Notify("User is already the installer (master).")
            return
        end

        targetLock.masterGranted = targetLock.masterGranted or {}
        targetLock.masterGranted[targetID] = true

        PLUGIN:SaveData()

        client:Notify("User promoted to biometric master.")
        
        PLUGIN:RefreshBiometricUserList(client, lock)
    elseif (action == "biometric_demote_user") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        local isBioManager = PLUGIN:IsBiometricManager(client, lock)
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        
        if (not isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric managers or masters can demote users.")
            return
        end

        local targetID = net.ReadUInt(32)
        if (not targetID) then return end

        local targetLock = lock
        if (not lock.authorizedBiometric or not lock.authorizedBiometric[targetID]) then
            local groupLocks = PLUGIN:GetAllGroupLocks(lock)
            for _, groupLock in ipairs(groupLocks) do
                if (groupLock.authorizedBiometric and groupLock.authorizedBiometric[targetID]) then
                    targetLock = groupLock
                    break
                end
            end
        end
        if (not targetLock.authorizedBiometric or not targetLock.authorizedBiometric[targetID]) then
            client:Notify("User is not authorized on this lock or group.")
            return
        end

        local charID = PLUGIN:GetCharacterID(client)
        if (targetID == charID) then
            client:Notify("Cannot demote yourself.")
            return
        end

        -- Demote master -> manager (remove masterGranted); only installer can demote masters. Installer cannot be demoted.
        if (targetLock.masterGranted and targetLock.masterGranted[targetID]) then
            if (targetID == targetLock.installedByCharID) then
                client:Notify("Cannot demote the installer.")
                return
            end
            if (not isInstaller and not isAdminUser) then
                client:Notify("Only biometric masters can demote other masters.")
                return
            end
            targetLock.masterGranted[targetID] = nil
            PLUGIN:SaveData()
            client:Notify("User demoted to biometric manager.")
            PLUGIN:RefreshBiometricUserList(client, lock)
            return
        end

        -- Demote manager -> user
        if (not targetLock.biometricManagers or not targetLock.biometricManagers[targetID]) then
            client:Notify("User is not a manager or master.")
            return
        end

        targetLock.biometricManagers[targetID] = nil

        PLUGIN:SaveData()

        client:Notify("User demoted to regular user.")
        
        PLUGIN:RefreshBiometricUserList(client, lock)
    elseif (action == "biometric_toggle_active") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        local isBioManager = PLUGIN:IsBiometricManager(client, lock)
        local isInstaller = PLUGIN:IsInstaller(client, lock)
        local isAdminUser = isAdmin(client)
        
        if (not isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only biometric managers or masters can activate/deactivate users.")
            return
        end

        local targetID = net.ReadUInt(32)
        if (not targetID) then return end

        local targetLock = lock
        if (not lock.authorizedBiometric or not lock.authorizedBiometric[targetID]) then
            local groupLocks = PLUGIN:GetAllGroupLocks(lock)
            for _, groupLock in ipairs(groupLocks) do
                if (groupLock.authorizedBiometric and groupLock.authorizedBiometric[targetID]) then
                    targetLock = groupLock
                    break
                end
            end
        end
        if (not targetLock.authorizedBiometric or not targetLock.authorizedBiometric[targetID]) then
            client:Notify("User is not authorized on this lock or group.")
            return
        end

        local charID = PLUGIN:GetCharacterID(client)
        if (targetID == charID) then
            client:Notify("Cannot activate/deactivate yourself.")
            return
        end

        targetLock.biometricInactive = targetLock.biometricInactive or {}
        local isCurrentlyInactive = targetLock.biometricInactive[targetID] or false
        
        local targetIsMaster = (targetID == targetLock.installedByCharID)
        if (targetIsMaster and not isCurrentlyInactive and isBioManager and not isInstaller and not isAdminUser) then
            client:Notify("Only masters or admins can deactivate other masters.")
            return
        end

        if (isCurrentlyInactive) then
            targetLock.biometricInactive[targetID] = nil
            PLUGIN:SaveData()
            client:Notify("User activated.")
        else
            targetLock.biometricInactive[targetID] = true
            PLUGIN:SaveData()
            client:Notify("User deactivated.")
        end
        
        PLUGIN:RefreshBiometricUserList(client, lock)
    elseif (action == "admin_reactivate_user") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        if (not isAdmin(client)) then
            client:Notify("You must be an admin to do that.")
            return
        end

        local targetID = net.ReadUInt(32)
        if (not targetID) then return end

        -- Check if user is authorized
        if (not lock.authorizedBiometric[targetID]) then
            client:Notify("User is not authorized on this lock.")
            return
        end

        -- Reactivate the user
        lock.biometricInactive = lock.biometricInactive or {}
        if (lock.biometricInactive[targetID]) then
            lock.biometricInactive[targetID] = nil
            PLUGIN:SaveData()
            client:Notify("User reactivated.")
        else
            client:Notify("User is already active.")
        end
    elseif (action == "admin_reactivate_own_user") then
        if (lock.mode ~= PLUGIN.lockModes.BIOMETRIC) then return end
        
        if (not isAdmin(client)) then
            client:Notify("You must be an admin to do that.")
            return
        end

        local char = client:GetCharacter()
        if (not char) then return end
        local charID = char:GetID()
        if (not charID) then return end

        -- Check if user is authorized
        if (not lock.authorizedBiometric[charID]) then
            client:Notify("You are not authorized on this lock.")
            return
        end

        -- Reactivate the admin's own user
        lock.biometricInactive = lock.biometricInactive or {}
        if (lock.biometricInactive[charID]) then
            lock.biometricInactive[charID] = nil
            PLUGIN:SaveData()
            client:Notify("Your user permissions have been reactivated.")
        else
            client:Notify("Your user permissions are already active.")
        end
    elseif (action == "keycard_view") then
        if (lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

        local char = client:GetCharacter()
        if (not char) then return end

        local inventory = char:GetInventory()
        if (not inventory) then return end

        -- Check highest tier card held
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        if (not highestTier or (highestTier ~= "master" and highestTier ~= "manager")) then
            client:Notify("You must hold a master or manager keycard to view keycards.")
            return
        end

        -- Build keycard list from all locks in the same group (filter story cards for non-admins)
        local cards = {}
        local isAdminViewer = isAdmin(client)
        
        -- Get all locks in the same group (including current lock)
        local groupLocks = PLUGIN:GetAllGroupLocks(lock)
        
        for _, groupLock in ipairs(groupLocks) do
            for _, cardData in ipairs(groupLock.keycards or {}) do
                if (type(cardData) == "table") then
                    -- Filter out story cards if viewer is not admin
                    if (not (cardData.storyCardType and not isAdminViewer)) then
                        local cardType = cardData.cardType
                        -- Convert old "installer" type to "master" for display
                        if (cardType == "installer") then
                            cardType = "master"
                        end
                        table.insert(cards, {
                            serialNumber = cardData.serialNumber,
                            keyUID = cardData.keyUID,
                            cardType = cardType,
                            cardName = cardData.cardName or "",
                            active = cardData.active,
                            storyCardType = cardData.storyCardType,
                            lockID = groupLock.lockID, -- Include lockID to show which lock the card belongs to
                            isFromGroup = (groupLock.lockID ~= lock.lockID) -- Mark if from another lock in the group
                        })
                    end
                end
            end
        end

        -- Get the keyUID of the card being used
        local userKeyUID = PLUGIN:GetPlayerKeycardUID(client, lock)
        local door = PLUGIN:GetDoorFromID(lock.doorID)
        
        net.Start("ixDoorLocks_KeycardView")
            net.WriteString(lockID)
            net.WriteEntity(door) -- Send door entity for Back button
            net.WriteBool(highestTier == "master")
            net.WriteString(userKeyUID or "") -- Pass user's keyUID to prevent self-disable
            net.WriteTable(cards)
        net.Send(client)
    elseif (action == "keycard_story_menu") then
        if (lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end
        
        if (not isAdmin(client)) then
            client:Notify("You must be an admin to print story cards.")
            return
        end

        if (lock.isLocked) then
            client:Notify("Unlock the door before printing story cards.")
            return
        end

        lock.keycards = lock.keycards or {}
        lock.nextSerialNumber = lock.nextSerialNumber or 1

        if (#lock.keycards >= ix.config.Get("maxKeycardsPerLock", 10)) then
            client:Notify("This lock already has the maximum number of keycards.")
            return
        end

        -- Open story card menu
        net.Start("ixDoorLocks_KeycardStoryMenu")
            net.WriteString(lockID)
        net.Send(client)
    end
end)

-- Group code management handlers --------------------------------------------

net.Receive("ixDoorLocks_SetGroupCode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local groupCode = net.ReadString()

    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end

    -- Only masters can set group codes
    -- For keycard locks, require master tier keycard; for other locks, require master access
    local canManage = false
    if (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        canManage = (highestTier == "master")
    else
        canManage = PLUGIN:HasMasterAccess(client, lock)
    end
    
    if (not canManage) then
        client:Notify("You must be a master to set group codes.")
        return
    end

    -- Validate group code (alphanumeric, max 32 chars)
    if (groupCode and groupCode ~= "") then
        if (string.len(groupCode) > 32) then
            client:Notify("Group code must be 32 characters or less.")
            return
        end
        if (not string.match(groupCode, "^[%w_%-]+$")) then
            client:Notify("Group code must be alphanumeric (letters, numbers, underscores, hyphens only).")
            return
        end
    end

    -- Store old group code to check if it changed
    local oldGroupCode = lock.groupCode
    
    -- Set group code
    lock.groupCode = (groupCode and groupCode ~= "") and groupCode or nil
    
    -- Handle group override code inheritance for keycard locks
    if (lock.mode == PLUGIN.lockModes.KEYCARD) then
        if (lock.groupCode and lock.groupCode ~= "") then
            -- Lock is being added to a group - check if group has override code
            local groupLocks = PLUGIN:GetAllGroupLocks(lock)
            local foundGroupOverride = nil
            
            -- Look for group override code in other locks in the group
            for _, groupLock in ipairs(groupLocks) do
                if (groupLock ~= lock and groupLock.mode == PLUGIN.lockModes.KEYCARD and groupLock.groupOverrideCodeHash) then
                    foundGroupOverride = groupLock.groupOverrideCodeHash
                    break
                end
            end
            
            -- Inherit group override code if found, otherwise clear it
            if (foundGroupOverride) then
                lock.groupOverrideCodeHash = foundGroupOverride
            else
                lock.groupOverrideCodeHash = nil
            end
            
            -- Handle pendingGroupOverride if it exists
            if (lock.pendingGroupOverride) then
                -- Apply pending group override to all locks in the group
                for _, groupLock in ipairs(groupLocks) do
                    if (groupLock.mode == PLUGIN.lockModes.KEYCARD) then
                        groupLock.groupOverrideCodeHash = lock.pendingGroupOverride
                    end
                end
                lock.pendingGroupOverride = nil
            end
        else
            -- Group code cleared - clear group override code
            lock.groupOverrideCodeHash = nil
            lock.pendingGroupOverride = nil
        end
    end
    
    PLUGIN:SaveData()

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("GROUP_CODE", lock, "code", lock.groupCode or ""))

    if (lock.groupCode) then
        client:Notify(string.format("Group code set to: %s", lock.groupCode))
    else
        client:Notify("Group code cleared.")
    end
end)

net.Receive("ixDoorLocks_ClearGroupCode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()

    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end

    -- Only masters can clear group codes
    -- For keycard locks, require master tier keycard; for other locks, require master access
    local canManage = false
    if (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        canManage = (highestTier == "master")
    else
        canManage = PLUGIN:HasMasterAccess(client, lock)
    end
    
    if (not canManage) then
        client:Notify("You must be a master to clear group codes.")
        return
    end

    -- Clear group code
    lock.groupCode = nil
    
    -- For keycard locks, also clear group override code when group code is cleared
    if (lock.mode == PLUGIN.lockModes.KEYCARD) then
        lock.groupOverrideCodeHash = nil
        lock.pendingGroupOverride = nil
    end
    
    PLUGIN:SaveData()

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("GROUP_CODE_CLEAR", lock))

    client:Notify("Group code cleared.")
end)

net.Receive("ixDoorLocks_ViewGroupLocks", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()

    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end

    -- Only masters can view group locks
    -- For keycard locks, require master tier keycard; for other locks, require master access
    local canManage = false
    if (lock.mode == PLUGIN.lockModes.KEYCARD) then
        local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
        canManage = (highestTier == "master")
    else
        canManage = PLUGIN:HasMasterAccess(client, lock)
    end
    
    if (not canManage) then
        client:Notify("You must be a master to view group locks.")
        return
    end

    -- Get all locks in the same group
    local groupLocks = PLUGIN:GetAllGroupLocks(lock)
    
    -- Send group management data to client (even if only one lock, so UI can show "not in a group")
    local groupCode = lock.groupCode or ""
    local door = PLUGIN:GetDoorFromID(lock.doorID)
    net.Start("ixDoorLocks_GroupManagementData")
        net.WriteEntity(door) -- Send door entity for reopening config menu
        net.WriteString(lockID)
        net.WriteString(groupCode)
        net.WriteUInt(#groupLocks, 8)
        for _, groupLock in ipairs(groupLocks) do
            local groupDoor = PLUGIN:GetDoorFromID(groupLock.doorID)
            local doorName = IsValid(groupDoor) and groupDoor:GetClass() or "Unknown"
            net.WriteString(groupLock.lockID)
            net.WriteString(groupLock.mode or "")
            net.WriteString(doorName)
        end
    net.Send(client)
end)

-- Change Personal Override Code handler
net.Receive("ixDoorLocks_ChangePersonalOverrideCode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local newCode = net.ReadString() or ""

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    -- Only master keycard holders can change override codes
    local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
    if (highestTier ~= "master") then
        client:Notify("You must be a master keycard holder to change override codes.")
        return
    end

    if (newCode == "") then
        -- Clear the override code
        lock.overrideCodeHash = nil
        PLUGIN:SaveData()
        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("OVERRIDE_CHANGE", lock, "scope", "personal", "code", ""))
        client:Notify("Personal override code cleared.")
        return
    end

    -- Set new override code
    lock.overrideCodeHash = PLUGIN:HashCode(newCode)
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("OVERRIDE_CHANGE", lock, "scope", "personal", "code", newCode))
    client:Notify("Personal override code updated.")
end)

-- Change Group Override Code handler
net.Receive("ixDoorLocks_ChangeGroupOverrideCode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local newCode = net.ReadString() or ""

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    -- Only master keycard holders can change group override codes
    local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
    if (highestTier ~= "master") then
        client:Notify("You must be a master keycard holder to change group override codes.")
        return
    end

    -- Get all locks in the group
    local groupLocks = PLUGIN:GetAllGroupLocks(lock)
    
    if (newCode == "") then
        -- Clear group override code for all locks in the group
        for _, groupLock in ipairs(groupLocks) do
            if (groupLock.mode == PLUGIN.lockModes.KEYCARD) then
                groupLock.groupOverrideCodeHash = nil
            end
        end
        PLUGIN:SaveData()
        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("OVERRIDE_CHANGE", lock, "scope", "group", "code", ""))
        client:Notify("Group override code cleared for all locks in the group.")
        return
    end

    -- Set group override code for all keycard locks in the group
    local newCodeHash = PLUGIN:HashCode(newCode)
    for _, groupLock in ipairs(groupLocks) do
        if (groupLock.mode == PLUGIN.lockModes.KEYCARD) then
            groupLock.groupOverrideCodeHash = newCodeHash
            -- Enable override mode if it was disabled
            if (groupLock.overrideModeEnabled == false) then
                groupLock.overrideModeEnabled = true
            end
        end
    end
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("OVERRIDE_CHANGE", lock, "scope", "group", "code", newCode))
    client:Notify("Group override code updated for all locks in the group.")
end)

-- Toggle Override Mode handler
net.Receive("ixDoorLocks_ToggleOverrideMode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    -- Only master keycard holders can toggle override mode
    local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
    if (highestTier ~= "master") then
        client:Notify("You must be a master keycard holder to toggle override mode.")
        return
    end

    -- Toggle override mode (default to true if nil)
    local currentState = lock.overrideModeEnabled ~= false
    lock.overrideModeEnabled = not currentState
    PLUGIN:SaveData()

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("OVERRIDE_MODE", lock, "enabled", lock.overrideModeEnabled and "1" or "0"))
    
    if (lock.overrideModeEnabled) then
        client:Notify("Override mode enabled.")
    else
        client:Notify("Override mode disabled.")
    end
end)

-- Submit Override Code handler (for unlocking/locking with override code)
net.Receive("ixDoorLocks_SubmitOverrideCode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local action = net.ReadString() -- "lock" or "unlock"
    local code = net.ReadString() or ""

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    local locknotesOverrideCode
    if (code == "") then
        locknotesOverrideCode = PLUGIN:FindLockNotesOverrideCode(lock, client:GetCharacter())

        if (locknotesOverrideCode and PLUGIN:CanUseLockNotesForKeycardOverride(lock, client:GetCharacter())) then
            code = locknotesOverrideCode
        end
    end

    local globalID, globalLabel, globalLogID = PLUGIN:MatchGlobalOverrideCode(lock, code)

    if (globalID) then
        local def = PLUGIN:GetGlobalOverrideDef(globalID) or {id = globalID, label = globalLabel, logID = globalLogID}
        local logExtra = PLUGIN:BuildGlobalOverrideLogExtra(def, code, action)

        if (action == "unlock") then
            PLUGIN:SetLockState(lockID, false, client, "override", logExtra)
            client:Notify("Lock unlocked with override code.")
        elseif (action == "lock") then
            PLUGIN:SetLockState(lockID, true, client, "override", logExtra)
            client:Notify("Lock locked with override code.")
        end

        return
    end

    -- Check if override mode is enabled (personal/group overrides only)
    if (lock.overrideModeEnabled == false) then
        client:Notify("Override mode is disabled for this lock.")
        return
    end

    -- Check override code (personal or group)
    local codeHash = PLUGIN:HashCode(code)
    local isValid = false
    local fromLocknotes = false
    
    -- Check personal override code
    if (lock.overrideCodeHash and lock.overrideCodeHash == codeHash) then
        isValid = true
    end
    
    -- Check group override code (from any lock in the group)
    if (not isValid) then
        local groupLocks = PLUGIN:GetAllGroupLocks(lock)
        for _, groupLock in ipairs(groupLocks) do
            if (groupLock.mode == PLUGIN.lockModes.KEYCARD and groupLock.groupOverrideCodeHash and groupLock.groupOverrideCodeHash == codeHash) then
                isValid = true
                break
            end
        end
    end

    if (not isValid and locknotesOverrideCode and code == locknotesOverrideCode) then
        isValid = true
        fromLocknotes = true
    end

    if (not isValid) then
        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("OVERRIDE_FAIL", lock, "action", action, "code", code))
        client:Notify("Invalid override code.")
        return
    end

    local logCode = fromLocknotes and (locknotesOverrideCode or "(locknotes)") or code
    local logVia = fromLocknotes and "locknotes_override" or "override"

    -- Perform the lock/unlock action
    if (action == "unlock") then
        PLUGIN:SetLockState(lockID, false, client, logVia, {code = logCode, locknotes = fromLocknotes or nil, action = action})
        client:Notify("Lock unlocked with override code.")
    elseif (action == "lock") then
        PLUGIN:SetLockState(lockID, true, client, logVia, {code = logCode, locknotes = fromLocknotes or nil, action = action})
        client:Notify("Lock locked with override code.")
    end
end)

net.Receive("ixDoorLocks_SubmitCode", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local op = net.ReadString() -- "unlock", "change_user", "change_manager", or "clear_users"
    local code = net.ReadString() or ""
    local currentManagerCode = net.ReadString() or "" -- For change_user/change_manager: server verifies before allowing

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.CODE) then return end

    local function verifyManagerCode(plain)
        if (plain == "" or not plain) then return false end
        local managerCodeHash = lock.managerCodeHash or lock.masterCodeHash
        return managerCodeHash and (PLUGIN:HashCode(plain) == managerCodeHash)
    end

    if (op == "unlock") then
        local char = client:GetCharacter()
        local noteLevel, locknotesCode = PLUGIN:FindLockNotesCodeForCodeLock(lock, char)

        if (code == "" and not noteLevel) then return end

        local hash = (code ~= "" and PLUGIN:HashCode(code)) or nil
        local isUserCode = hash and lock.userCodeHash and hash == lock.userCodeHash
        local managerCodeHash = lock.managerCodeHash or lock.masterCodeHash -- Support old masterCodeHash
        local isManagerCode = hash and managerCodeHash and hash == managerCodeHash
        local usedLocknotes = noteLevel ~= nil

        if (noteLevel == "manager") then
            isManagerCode = true
        end

        if (noteLevel == "user") then
            isUserCode = true
        end

        local globalID, globalLabel, globalLogID = PLUGIN:MatchGlobalOverrideCode(lock, code)

        if (globalID) then
            local def = PLUGIN:GetGlobalOverrideDef(globalID) or {id = globalID, label = globalLabel, logID = globalLogID}
            PLUGIN:SetLockState(lockID, false, client, "override", PLUGIN:BuildGlobalOverrideLogExtra(def, code))
            local door = PLUGIN:GetLockPrimaryDoorFromData(lock)
            PLUGIN:PlayLockUnlockSound(lock, "buttons/button14.wav", door)
            PLUGIN:SaveData()
            client:Notify("Unlocked.")
            return
        end

        if (isUserCode or isManagerCode) then
            local loggedCode = code

            if (usedLocknotes and locknotesCode) then
                loggedCode = locknotesCode
            end

            PLUGIN:SetLockState(lockID, false, client, usedLocknotes and "locknotes" or "code", {
                code = loggedCode,
                locknotes = usedLocknotes or nil,
                mgr = isManagerCode or nil,
            })
            local door = PLUGIN:GetLockPrimaryDoorFromData(lock)
            PLUGIN:PlayLockUnlockSound(lock, "buttons/button14.wav", door)

            -- Manager code: grant manager session (5 min) and open manager menu
            if (isManagerCode) then
                PLUGIN:StartCodeLockManagerSession(client, lock)
                PLUGIN:SaveData()
                client:Notify("Unlocked.")
                local isDeadlock = (lock.type == PLUGIN.lockTypes.DEADLOCK)
                PLUGIN:OpenLockMenu(client, door, lock, isDeadlock, false)
                return
            end

            PLUGIN:SaveData()

            client:Notify("Unlocked.")
        else
            lock.failedAttempts = (lock.failedAttempts or 0) + 1
            PLUGIN:SaveData()

            PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CODE_FAIL", lock, "code", code, "tries", tostring(lock.failedAttempts)))

            client:Notify("Incorrect code.")
        end
    elseif (op == "change_user") then
        if (not verifyManagerCode(currentManagerCode)) then
            PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CODE_VERIFY_FAIL", lock, "op", "change_user", "code", currentManagerCode))
            client:Notify("Current manager code is incorrect.")
            return
        end

        if (code == "") then
            client:Notify("Code cannot be empty.")
            return
        end

        lock.userCodeHash = PLUGIN:HashCode(code)
        lock.failedAttempts = 0

        PLUGIN:SaveData()

        PLUGIN:ConsumeCodeLockManagerSession(client, lock)

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CODE_CHANGE", lock, "op", "user", "new_code", code))

        client:Notify("User code updated.")
    elseif (op == "change_manager" or op == "change_master") then -- Support old change_master for backwards compatibility
        if (not verifyManagerCode(currentManagerCode)) then
            PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CODE_VERIFY_FAIL", lock, "op", "change_manager", "code", currentManagerCode))
            client:Notify("Current manager code is incorrect.")
            return
        end

        if (code == "") then
            client:Notify("Code cannot be empty.")
            return
        end

        lock.managerCodeHash = PLUGIN:HashCode(code)
        lock.masterCodeHash = nil
        lock.failedAttempts = 0
        -- Code locks have no user list to clear

        PLUGIN:SaveData()

        PLUGIN:ConsumeCodeLockManagerSession(client, lock)

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CODE_CHANGE", lock, "op", "manager", "new_code", code))

        client:Notify("Manager code updated.")
    elseif (op == "clear_users") then
        -- Code locks no longer have a user list; no-op (UI removed)
        client:Notify("Code locks do not use a user list.")
    end
end)

-- Lock notes: comma-separated codes stored on the character (digicode + keycard override bypass).
net.Receive("ixDoorLocks_SaveLockNotes", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local raw = net.ReadString() or ""

    if (#raw > PLUGIN.LOCK_NOTES_MAX_STRLEN) then
        client:Notify("Lock notes are too long (max " .. PLUGIN.LOCK_NOTES_MAX_STRLEN .. " characters).")

        return
    end

    local list = PLUGIN:ParseLockNotesRaw(raw)
    local joined = table.concat(list, ",")

    client:GetCharacter():SetData("lockNotes", joined)
    PLUGIN:LogLock(client, "LOCKNOTES_SAVE count=" .. #list .. ' codes="' .. PLUGIN:EscLog(joined) .. '"')
    client:Notify("Lock notes saved (" .. #list .. " code" .. (#list == 1 and "" or "s") .. ").")
end)

-- Keycard print confirmation
net.Receive("ixDoorLocks_KeycardPrintConfirm", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local cardType = net.ReadString() -- "installer", "manager", or "user"
    local cardName = net.ReadString() or ""

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    local char = client:GetCharacter()
    if (not char) then return end

    local inventory = char:GetInventory()
    if (not inventory) then return end

    -- Check for blank keycard if required
    if (ix.config.Get("requireBlankKeycard", true)) then
        local hasBlankKeycard = false
        for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
            local itemLockID = item:GetData("lockID", nil)
            if (not itemLockID) then
                hasBlankKeycard = true
                break
            end
        end
        
        if (not hasBlankKeycard) then
            client:Notify("You must have a blank keycard in your inventory to print new keycards.")
            return
        end
    end

    -- Check highest tier card held
    local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
    if (not highestTier or (highestTier ~= "master" and highestTier ~= "manager")) then
        client:Notify("You must hold a master or manager keycard.")
        return
    end

    -- Handle old "installer" type as "master"
    if (cardType == "installer") then
        cardType = "master"
    end

    -- Only master card holders can print master cards
    if (cardType == "master" and highestTier ~= "master") then
        client:Notify("Only master keycard holders can print master keycards.")
        return
    end

    -- Only master or manager card holders can print manager cards
    if (cardType == "manager" and highestTier == "user") then
        client:Notify("You cannot print manager keycards.")
        return
    end

    if (ix.config.Get("requireUnlockedDoorForPrinting", false) and lock.isLocked) then
        client:Notify("Unlock the door before printing new keycards.")
        return
    end

    lock.keycards = lock.keycards or {}
    lock.nextSerialNumber = lock.nextSerialNumber or 1

    if (#lock.keycards >= ix.config.Get("maxKeycardsPerLock", 10)) then
        client:Notify("This lock already has the maximum number of keycards.")
        return
    end

    local serial = lock.nextSerialNumber
    lock.nextSerialNumber = serial + 1
    local keyUID = tostring(util.CRC(lock.lockID .. os.time() .. math.random() .. serial))

    table.insert(lock.keycards, {
        serialNumber = serial,
        keyUID = keyUID,
        cardType = cardType,
        cardName = cardName or "", -- Store as-is, empty string if not provided
        active = true
    })

    -- Consume blank keycard if required
    if (ix.config.Get("requireBlankKeycard", true)) then
        local blankKeycard = nil
        for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
            local itemLockID = item:GetData("lockID", nil)
            if (not itemLockID) then
                blankKeycard = item
                break
            end
        end
        
        if (blankKeycard) then
            blankKeycard:Remove()
        end
    end

    if (inventory:Add("doorlock_keycard", 1, {
        lockID = lock.lockID,
        keyUID = keyUID,
        serialNumber = serial,
        cardType = cardType,
        cardName = cardName or "" -- Store as-is, empty string if not provided
    }) == false) then
        ix.item.Spawn("doorlock_keycard", client, nil, nil, {
            lockID = lock.lockID,
            keyUID = keyUID,
            serialNumber = serial,
            cardType = cardType,
            cardName = cardName or "" -- Store as-is, empty string if not provided
        })
    end

    PLUGIN:SaveData()

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_PRINT", lock, "type", cardType, "serial", tostring(serial), "name", cardName))

    client:Notify("New keycard printed.")
end)

-- Keycard management (deactivate/reactivate)
net.Receive("ixDoorLocks_KeycardManage", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local keyUID = net.ReadString()
    local action = net.ReadString() -- "deactivate" or "reactivate"

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    -- Check highest tier card held
    local highestTier = PLUGIN:GetHighestKeycardTier(client, lock)
    if (not highestTier) then
        client:Notify("You must hold a valid keycard for this lock.")
        return
    end

    local cardData = nil
    local cardIndex = nil
    local targetLock = nil

    -- Search all locks in the same group for the keycard
    local groupLocks = PLUGIN:GetAllGroupLocks(lock)
    for _, groupLock in ipairs(groupLocks) do
        for i, card in ipairs(groupLock.keycards or {}) do
            local storedUID = (type(card) == "table" and card.keyUID) or card
            if (storedUID == keyUID) then
                cardData = type(card) == "table" and card or {keyUID = card, cardType = "manager", active = true}
                cardIndex = i
                targetLock = groupLock
                break
            end
        end
        if (cardData) then break end
    end

    if (not cardData or not targetLock) then
        client:Notify("Keycard not found.")
        return
    end

    -- Handle old "installer" type as "master"
    local cardType = cardData.cardType
    if (cardType == "installer") then
        cardType = "master"
    end

    if (action == "deactivate") then
        -- Get the keyUID of the card being used to perform the action
        local userKeyUID = PLUGIN:GetPlayerKeycardUID(client, lock)
        
        -- Prevent disabling your own card
        if (userKeyUID == keyUID) then
            client:Notify("Cannot deactivate your own keycard.")
            return
        end
        
        -- Only masters can deactivate other masters or managers
        if (cardType == "master" or cardType == "manager") then
            if (highestTier ~= "master") then
                client:Notify("Only master keycard holders can deactivate master or manager keycards.")
                return
            end
        end

        cardData.active = false
        targetLock.keycards[cardIndex] = cardData
        PLUGIN:SaveData()

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_DEACT", lock, "uid", keyUID, "type", cardType))

        client:Notify("Keycard deactivated.")
        
        -- Refresh the keycard list (use the original lock for the refresh)
        PLUGIN:RefreshKeycardList(client, lock)
    elseif (action == "reactivate") then
        if (highestTier ~= "master") then
            client:Notify("Only master keycard holders can reactivate keycards.")
            return
        end

        cardData.active = true
        targetLock.keycards[cardIndex] = cardData
        PLUGIN:SaveData()

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_REACT", lock, "uid", keyUID, "type", cardType))

        client:Notify("Keycard reactivated.")
        
        -- Refresh the keycard list (use the original lock for the refresh)
        PLUGIN:RefreshKeycardList(client, lock)
    elseif (action == "delete") then
        -- Get the keyUID of the card being used to perform the action
        local userKeyUID = PLUGIN:GetPlayerKeycardUID(client, lock)
        
        -- Prevent deleting your own card
        if (userKeyUID == keyUID) then
            client:Notify("Cannot delete your own keycard.")
            return
        end
        
        -- Only masters can delete keycards
        if (highestTier ~= "master") then
            client:Notify("Only master keycard holders can delete keycards.")
            return
        end
        
        -- Cannot delete group cards (cards from other locks in the group)
        -- This is checked client-side, but verify server-side as well
        if (targetLock.lockID ~= lock.lockID) then
            client:Notify("Cannot delete keycards from other locks in the group.")
            return
        end
        
        -- Only masters can delete other masters or managers
        if (cardType == "master" or cardType == "manager") then
            if (highestTier ~= "master") then
                client:Notify("Only master keycard holders can delete master or manager keycards.")
                return
            end
        end
        
        -- Remove the keycard from the array
        table.remove(targetLock.keycards, cardIndex)
        PLUGIN:SaveData()

        PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_DELETE", lock, "uid", keyUID, "type", cardType))

        client:Notify("Keycard permanently deleted.")
        
        -- Refresh the keycard list (use the original lock for the refresh)
        PLUGIN:RefreshKeycardList(client, lock)
    end
end)

-- Story card print confirmation
net.Receive("ixDoorLocks_KeycardStoryConfirm", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local storyCardType = net.ReadString() -- "air", "earth", "fire", "water", "gold"

    local lock = PLUGIN:GetLock(lockID)
    if (not lock or lock.mode ~= PLUGIN.lockModes.KEYCARD) then return end

    if (not isAdmin(client)) then
        client:Notify("You must be an admin to print story cards.")
        return
    end

    local char = client:GetCharacter()
    if (not char) then return end

    local inventory = char:GetInventory()
    if (not inventory) then return end

    if (lock.isLocked) then
        client:Notify("Unlock the door before printing story cards.")
        return
    end

    lock.keycards = lock.keycards or {}
    lock.nextSerialNumber = lock.nextSerialNumber or 1

    if (#lock.keycards >= ix.config.Get("maxKeycardsPerLock", 10)) then
        client:Notify("This lock already has the maximum number of keycards.")
        return
    end

    -- Story card data
    local storyCards = {
        air = {
            name = "Air Key",
            description = "A special access card with an air motif. A unique circuit is etched onto the card.",
            skin = 0
        },
        earth = {
            name = "Earth Key",
            description = "A special access card with an earth motif. A unique circuit is etched onto the card.",
            skin = 1
        },
        fire = {
            name = "Fire Key",
            description = "A special access card with a fire motif. A unique circuit is etched onto the card.",
            skin = 2
        },
        water = {
            name = "Water Key",
            description = "A special access card with a water motif. A unique circuit is etched onto the card.",
            skin = 3
        },
        gold = {
            name = "Gold Key",
            description = "A special access card with a gold motif. A unique circuit is etched onto the card.",
            skin = 4
        }
    }

    local storyData = storyCards[storyCardType]
    if (not storyData) then
        client:Notify("Invalid story card type.")
        return
    end

    local serial = lock.nextSerialNumber
    lock.nextSerialNumber = serial + 1
    local keyUID = tostring(util.CRC(lock.lockID .. os.time() .. math.random() .. serial))

    table.insert(lock.keycards, {
        serialNumber = serial,
        keyUID = keyUID,
        cardType = "user", -- Story cards are user tier
        cardName = storyData.name,
        storyCardType = storyCardType,
        storyDescription = storyData.description,
        active = true
    })

    if (inventory:Add("doorlock_keycard", 1, {
        lockID = lock.lockID,
        keyUID = keyUID,
        serialNumber = serial,
        cardType = "user",
        cardName = storyData.name,
        storyCardType = storyCardType,
        storyDescription = storyData.description
    }) == false) then
        ix.item.Spawn("doorlock_keycard", client, nil, nil, {
            lockID = lock.lockID,
            keyUID = keyUID,
            serialNumber = serial,
            cardType = "user",
            cardName = storyData.name,
            storyCardType = storyCardType,
            storyDescription = storyData.description
        })
    end

    PLUGIN:SaveData()

    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("KEYCARD_STORY", lock, "story", storyCardType, "serial", tostring(serial), "name", storyData.name))

    client:Notify("Story card printed: " .. storyData.name)
end)

-- Knock-to-Toggle functionality ---------------------------------------------------------
-- When a player knocks on a door with their hands, simulate clicking the lock/unlock button

hook.Add("CanPlayerKnock", "ixDoorLocks_KnockToToggle", function(client, entity)
    if (not IsValid(client) or not IsValid(entity)) then
        return -- Allow normal knock behavior
    end

    if (not entity:IsDoor() and not PLUGIN:IsDSDoorEntity(entity) and not PLUGIN:IsValidLockTarget(entity)) then
        return
    end

    local wep = client:GetActiveWeapon()
    if (not IsValid(wep) or wep:GetClass() ~= "ix_keys") then
        return -- Hands / other weapons: normal knock only
    end
    
    if (not PLUGIN or not PLUGIN.GetDoorLock) then
        return -- Locksystem not loaded
    end
    
    -- Check for both digilock and deadlock
    local lock = PLUGIN:GetDoorLock(entity, PLUGIN.lockTypes.DIGILOCK)
    if (not lock) then
        lock = PLUGIN:GetDoorLock(entity, PLUGIN.lockTypes.DEADLOCK)
    end
    
    if (not lock) then
        return -- No locksystem lock, allow normal knock
    end
    
    local mode = lock.mode
    local isLocked = lock.isLocked and true or false
    
    -- Check if user has access to toggle this lock (admins must follow same rules)
    local hasAccess = false
    
    if (mode == PLUGIN.lockModes.CODE) then
        -- For code locks: need manager or master access to toggle directly
        local hasManager = PLUGIN:HasManagerAccess(client, lock)
        local hasMaster = PLUGIN:HasMasterAccess(client, lock)
        
        if (isLocked) then
            -- If locked, need manager/master to unlock directly, otherwise need code entry
            if (hasManager or hasMaster) then
                hasAccess = true
            else
                if (PLUGIN:TryUnlockCodeLockViaLockNotes(client, lock)) then
                    return false
                end

                -- User needs to enter code - open code entry UI
                net.Start("ixDoorLocks_OpenCodeEntry")
                    net.WriteEntity(entity)
                    net.WriteString(lock.lockID)
                net.Send(client)
                return false -- Prevent normal knock
            end
        else
            -- If unlocked, anyone can lock a code lock
            hasAccess = true
        end
    elseif (mode == PLUGIN.lockModes.KEYCARD) then
        -- For keycard locks: need a valid active keycard
        local char = client:GetCharacter()
        if (char) then
            local inventory = char:GetInventory()
            if (inventory) then
                local groupLocks = PLUGIN:GetAllGroupLocks(lock)
                for _, item in pairs(inventory:GetItemsByUniqueID("doorlock_keycard") or {}) do
                    local itemLockID = item:GetData("lockID", nil)
                    local keyUID = item:GetData("keyUID", nil)
                    
                    for _, groupLock in ipairs(groupLocks) do
                        if (itemLockID == groupLock.lockID and keyUID) then
                            for _, cardData in ipairs(groupLock.keycards or {}) do
                                local storedUID = (type(cardData) == "table" and cardData.keyUID) or cardData
                                if (storedUID == keyUID) then
                                    if (type(cardData) == "table" and cardData.active) then
                                        hasAccess = true
                                        break
                                    end
                                end
                            end
                        end
                        if (hasAccess) then break end
                    end
                    if (hasAccess) then break end
                end
            end
        end
        
        -- If no keycard, check for override code
        if (not hasAccess) then
            local hasOverrideCode = PLUGIN:HasAnyGlobalOverrideEnabled(lock)
            local overrideModeEnabled = lock.overrideModeEnabled ~= false
            if (not hasOverrideCode and overrideModeEnabled) then
                if (lock.overrideCodeHash ~= nil) then
                    hasOverrideCode = true
                elseif (lock.groupOverrideCodeHash ~= nil) then
                    -- Support group override stored directly on this lock.
                    hasOverrideCode = true
                end
                if (not hasOverrideCode) then
                    local groupLocks = PLUGIN:GetAllGroupLocks(lock)
                    for _, groupLock in ipairs(groupLocks) do
                        if (groupLock.mode == PLUGIN.lockModes.KEYCARD and groupLock.groupOverrideCodeHash) then
                            hasOverrideCode = true
                            break
                        end
                    end
                end
            end
            
            if (hasOverrideCode) then
                local overrideAction = isLocked and "unlock" or "lock"

                if (PLUGIN:TryKeycardOverrideViaLockNotes(client, lock, overrideAction)) then
                    return false
                end

                -- User needs to enter override code - open override code UI
                net.Start("ixDoorLocks_OpenOverrideCodeEntry")
                    net.WriteEntity(entity)
                    net.WriteString(lock.lockID)
                    net.WriteBool(isLocked)
                net.Send(client)
                return false -- Prevent normal knock
            end
        end
    elseif (mode == PLUGIN.lockModes.BIOMETRIC) then
        -- For biometric locks: need to be authorized
        hasAccess = PLUGIN:IsBiometricAuthorized(client, lock) or PLUGIN:HasMasterAccess(client, lock)
    end
    
    -- If user doesn't have access, allow normal knock
    if (not hasAccess) then
        return -- Allow normal knock behavior
    end
    
    -- User has access, simulate clicking the toggle button
    PLUGIN:HandleToggleLock(client, lock, "knock")
    
    -- Prevent normal knock behavior since we're toggling the lock instead
    return false
end)

-- Helper function to save door state for all doors in a lock
-- Saves the state from the door that changed, but does NOT apply it to other doors immediately
-- The saved state will be restored on server restart/map load
function PLUGIN:SaveDoorStateForLock(lockID, doorThatChanged)
    local lock = self:GetLock(lockID)
    if (not lock or lock.retainDoorState ~= true) then return end
    
    local doorIDs = lock.doorIDs or {lock.doorID}
    local doorStates = lock.doorStates or {}
    
    -- Determine the state from the door that changed (or first door if none specified)
    local referenceDoor = doorThatChanged
    if (not IsValid(referenceDoor)) then
        local firstDoorID = doorIDs[1]
        referenceDoor = self:GetDoorFromID(firstDoorID)
    end
    
    if (not IsValid(referenceDoor) or not referenceDoor:IsDoor()) then return end
    
    -- Check door state - try multiple reliable methods
    local isOpen = false
    
    -- Method 1: Check internal door state variable (most reliable)
    local doorState = referenceDoor:GetInternalVariable("m_eDoorState")
    if (doorState ~= nil) then
        -- Door states: 0 = fully open, 1 = fully closed, 2 = opening, 3 = closing
        isOpen = (doorState == 0 or doorState == 2)
    else
        -- Method 2: Try alternative internal variable names
        doorState = referenceDoor:GetInternalVariable("m_iState")
        if (doorState ~= nil) then
            isOpen = (doorState == 0 or doorState == 2)
        else
            -- Method 3: Check door speed (if moving, likely opening if positive)
            local speed = referenceDoor:GetInternalVariable("m_flSpeed")
            if (speed and speed > 0) then
                isOpen = true -- Door is moving forward, likely opening
            elseif (speed and speed < 0) then
                isOpen = false -- Door is moving backward, likely closing
            else
                -- Method 4: Try to detect by checking if door is at its closed position
                -- This is a fallback - we'll check the door's current position
                -- Most doors rotate or move when opening, so we can compare positions
                -- However, this requires knowing the closed position, which we might not have
                -- For now, if we can't determine, default to closed
                isOpen = false
            end
        end
    end
    
    local targetState = isOpen and "open" or "close"
    
    -- Save the same state for all doors in the lock (for restoration on restart/load)
    -- This ensures all doors in a lock group will restore to the same state
    for _, doorID in ipairs(doorIDs) do
        doorStates[doorID] = targetState
    end
    
    lock.doorStates = doorStates
    self:SaveData()
    -- Note: We do NOT apply the state to other doors immediately - only save it
    -- The saved state will be restored when the server restarts or map loads
end

-- Net message handlers for lock settings
net.Receive("ixDoorLocks_ToggleAutolock", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end
    
    local lockID = net.ReadString()
    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end
    
    -- Masters (or code lock manager session for this lock) can change settings
    local canChange = PLUGIN:HasMasterAccess(client, lock) or PLUGIN:HasCodeLockManagerSession(client, lock)
    if (not canChange) then
        client:Notify("You need master access to change lock settings.")
        return
    end
    
    -- Toggle autolock (defaults to true)
    lock.autolockEnabled = not (lock.autolockEnabled ~= false)
    
    -- If disabling autolock, remove any existing timer
    if (not lock.autolockEnabled and lock.autoRelockTimer) then
        timer.Remove(lock.autoRelockTimer)
        lock.autoRelockTimer = nil
    end
    
    -- If enabling autolock and lock is unlocked, start timer (never for lid-off lockers)
    if (lock.autolockEnabled and not lock.isLocked and not PLUGIN:LockTargetsLockerWithLidOff(lock)) then
        if (lock.autoRelockTimer) then
            timer.Remove(lock.autoRelockTimer)
        end
        lock.autoRelockTimer = "ixDoorLocks_AutoRelock_" .. lockID
        timer.Create(lock.autoRelockTimer, 60, 1, function()
            if (not ix.shuttingDown and lock and not lock.isLocked) then
                PLUGIN:SetLockState(lockID, true, nil, "autolock")
            end
        end)
    end
    
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CFG_AUTOLOCK", lock, "enabled", lock.autolockEnabled and "1" or "0"))
    client:Notify("Autolock " .. (lock.autolockEnabled and "enabled" or "disabled") .. ".")
end)

net.Receive("ixDoorLocks_ToggleRetainDoorState", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end
    
    local lockID = net.ReadString()
    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end
    
    local canChange = PLUGIN:HasMasterAccess(client, lock) or PLUGIN:HasCodeLockManagerSession(client, lock)
    if (not canChange) then
        client:Notify("You need master access to change lock settings.")
        return
    end
    
    -- Toggle retainDoorState (legacy)
    lock.retainDoorState = not (lock.retainDoorState == true)
    
    if (lock.retainDoorState) then
        PLUGIN:SaveDoorStateForLock(lockID)
    end
    
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CFG_RETAIN_STATE", lock, "enabled", lock.retainDoorState and "1" or "0"))
    client:Notify("Retain Door State " .. (lock.retainDoorState and "enabled" or "disabled") .. ".")
end)

net.Receive("ixDoorLocks_SetDefaultDoorState", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local newState = net.ReadString() -- "open" | "closed" | "ignore"
    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end

    local canChange = PLUGIN:HasMasterAccess(client, lock) or PLUGIN:HasCodeLockManagerSession(client, lock)
    if (not canChange) then
        client:Notify("You need master access to change lock settings.")
        return
    end

    if (newState ~= "open" and newState ~= "closed" and newState ~= "ignore") then
        newState = "ignore"
    end
    lock.defaultDoorState = newState
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CFG_DEFAULT_STATE", lock, "state", newState))
    client:Notify("Default Door State set to: " .. newState:sub(1, 1):upper() .. newState:sub(2) .. ".")
end)

net.Receive("ixDoorLocks_ToggleAllDoorsPlaySounds", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local lock = PLUGIN:GetLock(lockID)
    if (not lock) then return end

    local canChange = PLUGIN:HasMasterAccess(client, lock) or PLUGIN:HasCodeLockManagerSession(client, lock)
    if (not canChange) then
        client:Notify("You need master access to change lock settings.")
        return
    end

    lock.allDoorsPlaySounds = not (lock.allDoorsPlaySounds == true)
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CFG_ALL_SOUNDS", lock, "enabled", lock.allDoorsPlaySounds and "1" or "0"))
    client:Notify("All Doors Play Sounds " .. (lock.allDoorsPlaySounds and "enabled" or "disabled") .. ".")
end)

net.Receive("ixDoorLocks_ToggleGlobalOverride", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end

    local lockID = net.ReadString()
    local overrideID = net.ReadString()
    local lock = PLUGIN:GetLock(lockID)

    if (not lock) then return end

    if (not PLUGIN:CanManageLockSettings(client, lock)) then
        client:Notify("You need manager access to change lock settings.")
        return
    end

    local def = PLUGIN:GetGlobalOverrideDef(overrideID)

    if (not def) then return end

    PLUGIN:InitGlobalOverridesForLock(lock)

    local currentlyEnabled = PLUGIN:IsGlobalOverrideEnabled(lock, overrideID)
    local newEnabled = not currentlyEnabled

    if (def.adminOnlyDisable and not isAdmin(client)) then
        client:Notify("Only admins can change " .. def.label .. ".")
        return
    end

    lock.globalOverrides[overrideID] = newEnabled
    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CFG_GLOBAL_OVERRIDE", lock, "id", overrideID, "label", def.label, "enabled", newEnabled and "1" or "0"))
    client:Notify(def.label .. " " .. (newEnabled and "enabled" or "disabled") .. ".")
end)

net.Receive("ixDoorLocks_SetHackUnlockedSkill", function(_, client)
    if (not IsValid(client) or not client:GetCharacter()) then return end
    if (not isAdmin(client)) then return end

    local lockID = net.ReadString()
    local newSkill = net.ReadUInt(8)
    local lock = PLUGIN:GetLock(lockID)

    if (not lock) then return end

    newSkill = math.Clamp(math.floor(tonumber(newSkill) or PLUGIN.TOOLKIT_HACK_DEFAULT_UNLOCKED_SKILL), 0, 100)
    lock.hackUnlockedSkillRequired = newSkill

    PLUGIN:SaveData()
    PLUGIN:LogLock(client, PLUGIN:BuildLockLog("CFG_HACK_UNLOCKED_SKILL", lock, "value", newSkill))
    client:Notify("Hack unlocked skill requirement set to " .. newSkill .. ".")
end)


