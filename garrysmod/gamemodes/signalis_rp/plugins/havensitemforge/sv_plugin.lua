-- server: net strings, persistence, template/backup/qualities/functions load-save
ix.util.Include("libs/sv_itemforge_storage.lua")

util.AddNetworkString("ixItemForgeOpen")
util.AddNetworkString("ixItemForgeRequestData")
util.AddNetworkString("ixItemForgeSendData")
util.AddNetworkString("ixItemForgeSaveTemplate")
util.AddNetworkString("ixItemForgeDeleteTemplate")
util.AddNetworkString("ixItemForgeRestoreTemplate")
util.AddNetworkString("ixItemForgePermanentDeleteBackup")
util.AddNetworkString("ixItemForgeSaveQuality")
util.AddNetworkString("ixItemForgeDeleteQuality")
util.AddNetworkString("ixItemForgeSaveFunction")
util.AddNetworkString("ixItemForgeDeleteFunction")
util.AddNetworkString("ixItemForgeOpenURL")
util.AddNetworkString("ixItemForgeSpawnItem")
util.AddNetworkString("ixItemForgeSplitStack")
util.AddNetworkString("ixItemForgeUnpackAmmoContainer")
util.AddNetworkString("ixItemForgePromptUnpackAmmoContainer")
util.AddNetworkString("ixItemForgeImageViewerOpen")
util.AddNetworkString("ixItemForgeDocumentViewerOpen")
util.AddNetworkString("ixItemForgeImageViewerSound")
util.AddNetworkString("ixItemForgeImageViewerExit")
util.AddNetworkString("ixItemForgeLibraryPart")
util.AddNetworkString("ixItemForgeRequestInventoryResync")
util.AddNetworkString("ixItemForgeCacheManifest")
util.AddNetworkString("ixItemForgeCacheReport")

local BASE = "itemforge/"
local function dataPath(...) return BASE .. (table.concat({...}, "/") or "") end
local CREATOR_NAMES_FILE = "itemforge/creator_names.json"

ix.itemforge = ix.itemforge or {}
ix.itemforge.creatorNames = ix.itemforge.creatorNames or {}

local function loadCreatorNames()
    ix.itemforge.creatorNames = ix.itemforge.creatorNames or {}
    if file.Exists(CREATOR_NAMES_FILE, "DATA") then
        local js = file.Read(CREATOR_NAMES_FILE, "DATA")
        if js then
            local ok, data = pcall(util.JSONToTable, js)
            if ok and istable(data) then
                ix.itemforge.creatorNames = data
            end
        end
    end
end

local function saveCreatorNames()
    file.Write(CREATOR_NAMES_FILE, util.TableToJSON(ix.itemforge.creatorNames or {}))
end

local function rememberCreatorName(steamID, name)
    steamID = steamID and tostring(steamID):Trim() or ""
    name = name and tostring(name):Trim() or ""
    if steamID == "" or name == "" then return end
    ix.itemforge.creatorNames = ix.itemforge.creatorNames or {}
    if ix.itemforge.creatorNames[steamID] ~= name then
        ix.itemforge.creatorNames[steamID] = name
        if ix.itemforge.InvalidateForgeCacheTree then
            ix.itemforge.InvalidateForgeCacheTree()
        end
        saveCreatorNames()
    end
end

-- ensure data dir exists
local function ensureDir()
    if not file.IsDir(BASE, "DATA") then
        file.CreateDir(BASE, "DATA")
    end
    for _, sub in ipairs({"templates", "backup", "qualities", "functions"}) do
        local p = BASE .. sub
        if not file.IsDir(p, "DATA") then
            file.CreateDir(p, "DATA")
        end
    end
end

-- Forge library is loaded once at the start of ix.plugin.RunLoadData (see wrap below) so templates exist in
-- ix.item.list before any plugin LoadData runs. World drops use the same ix_items rows as core Helix items.
local function registerAllForgeTemplates()
    local active = ix.itemforge.templates or {}
    local backup = ix.itemforge.backup or {}
    for _, t in pairs(active) do
        if t and t.uniqueID then
            ix.itemforge.RegisterTemplate(t)
        end
    end
    for uid, t in pairs(backup) do
        if t and t.uniqueID and not active[t.uniqueID] and not active[uid] then
            ix.itemforge.RegisterTemplate(t)
        end
    end
end

-- Helix LoadData order is undefined (pairs over plugins). Persistence may restore ix_items before this plugin's
-- LoadData would run; hydrating ix_itemforge_kv first guarantees unique_id resolves when world items spawn.
do
    if SERVER and ix.plugin and ix.plugin.RunLoadData then
        local origRunLoadData = ix.plugin.RunLoadData
        function ix.plugin.RunLoadData()
            if ix.itemforge and ix.itemforge.ServerLoadForgeDataFromDatabase and not ix.itemforge._forgeKvHydratedThisProcess then
                ensureDir()
                -- Hold world SaveData during the async forge KV wait (same kill-during-boot risk).
                if ix.data and ix.data.MarkWorldLoadPending then
                    ix.data.MarkWorldLoadPending()
                end
                -- MySQL (mysqloo): load forge KV asynchronously, then run Helix LoadData so templates exist before ix_items restore.
                return ix.itemforge.ServerLoadForgeDataFromDatabase(registerAllForgeTemplates, function()
                    return origRunLoadData()
                end)
            end
            return origRunLoadData()
        end
    end
end

function PLUGIN:LoadData()
    ensureDir()
    loadCreatorNames()
    registerAllForgeTemplates()
    timer.Simple(0, registerAllForgeTemplates)
end

-- Run again after all plugins finish LoadData so templates always exist before
-- any late inventory/world restore that might index ix.item.list by unique_id.
function PLUGIN:PostLoadData()
    registerAllForgeTemplates()
    timer.Simple(0, registerAllForgeTemplates)
end

-- net.WriteTable cannot send functions; templates get .functions (OnRun, OnCanRun) from RegisterTemplate. Strip them.
local function tableWithoutFunctions(t)
    if t == nil then return nil end
    if type(t) ~= "table" then return (type(t) ~= "function") and t or nil end
    local out = {}
    for k, v in pairs(t) do
        if type(v) ~= "function" then
            local sv = (type(v) == "table") and tableWithoutFunctions(v) or v
            if sv ~= nil then out[k] = sv end
        end
    end
    return out
end

local function buildForgePayload()
    return {
        templates = tableWithoutFunctions(ix.itemforge.templates or {}),
        backup = tableWithoutFunctions(ix.itemforge.backup or {}),
        qualities = tableWithoutFunctions(ix.itemforge.qualities or {}),
        functions = tableWithoutFunctions(ix.itemforge.functions or {}),
        creatorNames = tableWithoutFunctions(ix.itemforge.creatorNames or {})
    }
end

local function ixforgeJsonSize(t)
    return ix.itemforge.EstimateTableNetBytes(t)
end

local function forgeNetBudget()
    return ix.itemforge.GetForgeNetPayloadBudget()
end

-- One reliable message at a time per player — prevents ~256 KiB channel overflow (forge + inventory sync).
local forgeNetSendQueue = {}
local forgeNetSendBusy = {}
-- While true, library batches are deferred so character-load priority net messages go out first.
local forgeLibraryStreamHold = {}

local function forgeStreamIdx(ply)
    return IsValid(ply) and ply:EntIndex() or 0
end

function ix.itemforge.SetForgeStreamHold(client, held)
    if not IsValid(client) then return end
    forgeLibraryStreamHold[forgeStreamIdx(client)] = held == true
end

local function pumpForgeNetQueue(client)
    if not IsValid(client) then return end
    local idx = forgeStreamIdx(client)
    if forgeNetSendBusy[idx] then return end
    local q = forgeNetSendQueue[idx]
    if not q or #q == 0 then return end

    forgeNetSendBusy[idx] = true
    local entry = table.remove(q, 1)
    local delayKind = "aux"
    if entry then
        if istable(entry) then
            delayKind = entry.delayKind or "aux"
            if entry.fn then entry.fn() end
        elseif isfunction(entry) then
            entry()
        end
    end

    local gap = ix.itemforge.GetForgeStreamDelay(delayKind)
    timer.Simple(gap, function()
        forgeNetSendBusy[idx] = nil
        if IsValid(client) then pumpForgeNetQueue(client) end
    end)
end

local function queueForgeNetSend(client, fn, delayKind)
    if not IsValid(client) or not isfunction(fn) then return end
    local idx = forgeStreamIdx(client)
    forgeNetSendQueue[idx] = forgeNetSendQueue[idx] or {}
    forgeNetSendQueue[idx][#forgeNetSendQueue[idx] + 1] = {
        fn = fn,
        delayKind = delayKind or "aux",
    }
    pumpForgeNetQueue(client)
end

local function wrapForgeSend(client, delayKind, sendFn)
    if not IsValid(client) then return end
    local idx = forgeStreamIdx(client)
    if forgeLibraryStreamHold[idx] and delayKind ~= "priority" then
        timer.Simple(0.2, function()
            if IsValid(client) then wrapForgeSend(client, delayKind, sendFn) end
        end)
        return
    end
    queueForgeNetSend(client, sendFn, delayKind)
end

-- Set when a player's full library stream has finished (per EntIndex).
local forgeClientLibraryReady = {}

-- send one part (partName string) or "" for "complete". avoids overflowing reliable buffer on first connect.
-- Format is unchanged from legacy Item Forge: string + optional WriteTable only (no extra bools), so mixed
-- server/client versions and other tooling do not mis-parse the stream.
local function sendForgePartImmediate(client, partName, data)
    if not SERVER or not IsValid(client) then return end
    net.Start("ixItemForgeSendData")
    net.WriteString(partName or "")
    if partName and partName ~= "" and data ~= nil then
        net.WriteTable(data)
    end
    net.Send(client)
end

local function sendForgePart(client, partName, data, delayKind)
    wrapForgeSend(client, delayKind or "aux", function()
        sendForgePartImmediate(client, partName, data)
    end)
end

--- Multi-chunk library payloads only: merge flag + table (separate net string so ixItemForgeSendData stays stable).
local function sendForgeLibraryPartImmediate(client, partName, data, mergeContinue)
    if not SERVER or not IsValid(client) or not partName or partName == "" or data == nil then return end
    net.Start("ixItemForgeLibraryPart")
    net.WriteString(partName)
    net.WriteBool(mergeContinue == true)
    net.WriteTable(data)
    net.Send(client)
end

local function sendForgeLibraryPart(client, partName, data, mergeContinue, delayKind)
    wrapForgeSend(client, delayKind or "aux", function()
        sendForgeLibraryPartImmediate(client, partName, data, mergeContinue)
    end)
end

-- Split one logical part across several net messages so none exceed the reliable-channel budget.
local function sendForgePartBatched(client, partName, data, delayBetween, onDone)
    if not SERVER or not IsValid(client) or not partName or partName == "" then
        if onDone then onDone() end
        return
    end
    data = data or {}
    local budget = forgeNetBudget()
    local delayKind = "aux"
    if ixforgeJsonSize(data) <= budget then
        sendForgePart(client, partName, data, delayKind)
        if onDone then
            queueForgeNetSend(client, onDone, delayKind)
        end
        return
    end
    local chunks = ix.itemforge.SplitMapForNet(data, budget, ixforgeJsonSize)
    for i, ch in ipairs(chunks) do
        if ixforgeJsonSize(ch) > budget then
            ErrorNoHalt("[ItemForge] Single " .. tostring(partName) .. " key is very large; sending alone (may still overflow).\n")
        end
        sendForgeLibraryPart(client, partName, ch, i > 1, delayKind)
    end
    if onDone then
        queueForgeNetSend(client, onDone, delayKind)
    end
end

-- Per-player: only one forge library stream at a time. Overlapping streams corrupt client _pendingForgeData
-- and can fire part=="" complete on partial data (items fail / wrong defs). Queued re-sends run after completion.
local forgeLibraryStreamBusy = {}
local forgeLibraryStreamQueued = {}
local forgeCacheHandshake = {}
local forgeCacheEarly = {}
local forgeCachePendingReport = {}
-- Per-player Merkle handshake: "probe" → "ranges" → "final"
local forgeCachePhase = {}
local forgeCacheNeed = {}
local forgeCacheParts = {}

local function clearForgeStreamState(ply)
    if not IsValid(ply) then return end
    local idx = forgeStreamIdx(ply)
    forgeLibraryStreamBusy[idx] = nil
    forgeLibraryStreamQueued[idx] = nil
    forgeClientLibraryReady[idx] = nil
    forgeNetSendQueue[idx] = nil
    forgeNetSendBusy[idx] = nil
    forgeLibraryStreamHold[idx] = nil
    forgeCacheHandshake[idx] = nil
    forgeCacheEarly[idx] = nil
    forgeCachePendingReport[idx] = nil
    forgeCachePhase[idx] = nil
    forgeCacheNeed[idx] = nil
    forgeCacheParts[idx] = nil
end

local function normalizeForgeUid(uid)
    if uid == nil then return "" end
    return string.gsub(tostring(uid), "%s+", "_")
end

--- Equipment pane slots for a character (when panel is already restored on server).
local function collectCharPanelItemUniqueIDs(character)
    local seen = {}
    if not character or not character.GetID then return seen end

    local charId = character:GetID()

    local function mark(uid)
        uid = normalizeForgeUid(uid)
        if uid ~= "" then seen[uid] = true end
    end

    local function markItem(item)
        if item and item.uniqueID then
            mark(item.uniqueID)
        end
    end

    local function scanPanel(charPanel)
        if not istable(charPanel) then return end

        if charPanel.GetItems then
            for _, item in pairs(charPanel:GetItems()) do
                markItem(item)
            end
        end

        if charPanel.slots then
            for _, entry in pairs(charPanel.slots) do
                if istable(entry) and entry.uniqueID then
                    markItem(entry)
                elseif ix.charPanel and ix.charPanel.ResolveSlotItem then
                    markItem(ix.charPanel.ResolveSlotItem(entry))
                end
            end
        end
    end

    if character.GetCharPanel then
        scanPanel(character:GetCharPanel())
    end

    if ix.charPanels then
        for _, charPanel in pairs(ix.charPanels) do
            if istable(charPanel) and tonumber(charPanel.owner) == charId then
                scanPanel(charPanel)
            end
        end
    end

    -- Panel rows load async; instances may exist before character:SetCharPanel().
    if ix.item and ix.item.instances then
        for _, item in pairs(ix.item.instances) do
            if not item or not item.uniqueID then continue end
            if (tonumber(item.panelID) or 0) < 1 then continue end

            if tonumber(item.characterID) == charId then
                markItem(item)
            end
        end
    end

    return seen
end

--- Unique IDs for every item instance on a character (main inv + bags + equipment pane when known).
local function collectCharacterItemUniqueIDs(character)
    local seen = {}
    if not character or not character.GetInventory then return seen end

    local function mark(uid)
        uid = normalizeForgeUid(uid)
        if uid ~= "" then seen[uid] = true end
    end

    local function scanInventory(inv)
        if not inv or not inv.GetItems then return end
        for _, item in pairs(inv:GetItems()) do
            if not item then continue end
            mark(item.uniqueID)
            if item.isBag then
                local bagInv = item.GetInventory and item:GetInventory() or nil
                if not bagInv and item.GetData then
                    local bagId = item:GetData("id")
                    if bagId and ix.item.inventories then
                        bagInv = ix.item.inventories[bagId]
                    end
                end
                scanInventory(bagInv)
            end
        end
    end

    local invs = character.vars and character.vars.inv
    if not invs or #invs == 0 then
        invs = character:GetInventory(true)
    end
    if invs then
        for _, inv in ipairs(invs) do
            scanInventory(inv)
        end
    end

    -- Fallback: instances already restored but inventory tables not linked yet.
    if next(seen) == nil and character.GetID and ix.item and ix.item.instances then
        local charId = character:GetID()
        for _, item in pairs(ix.item.instances) do
            if item and item.uniqueID and item.invID and ix.inventory and ix.inventory.instances then
                local inv = ix.inventory.instances[item.invID]
                if inv and inv.GetOwner and inv:GetOwner() == charId then
                    mark(item.uniqueID)
                end
            end
        end
    end

    for uid, _ in pairs(collectCharPanelItemUniqueIDs(character)) do
        seen[uid] = true
    end

    return seen
end

local function resolveServerTemplate(uid)
    uid = normalizeForgeUid(uid)
    if uid == "" then return nil, uid end
    local templates = ix.itemforge.templates or {}
    local backup = ix.itemforge.backup or {}
    local t = templates[uid] or backup[uid]
    if not t then
        for k, v in pairs(templates) do
            if normalizeForgeUid(k) == uid or (istable(v) and v.uniqueID and normalizeForgeUid(v.uniqueID) == uid) then
                return v, normalizeForgeUid(v.uniqueID or k)
            end
        end
        for k, v in pairs(backup) do
            if normalizeForgeUid(k) == uid or (istable(v) and v.uniqueID and normalizeForgeUid(v.uniqueID) == uid) then
                return v, normalizeForgeUid(v.uniqueID or k)
            end
        end
    end
    return t, uid
end

local function sendForgeTemplateNetBatchImmediate(client, partName, batch)
    if not SERVER or not IsValid(client) or not batch or next(batch) == nil then return end
    net.Start("ixItemForgeSendData")
    net.WriteString(partName)
    net.WriteTable(batch)
    net.Send(client)
end

local function sendForgeTemplateNetBatch(client, partName, batch, delayKind)
    wrapForgeSend(client, delayKind or "priority", function()
        sendForgeTemplateNetBatchImmediate(client, partName, batch)
    end)
end

local function buildPriorityTemplatePayload(uidSet)
    local payload = {}

    for uid, _ in pairs(uidSet or {}) do
        local t, normUid = resolveServerTemplate(uid)

        if t and normUid ~= "" then
            payload[normUid] = tableWithoutFunctions(t)
        end
    end

    return payload
end

local function sendPriorityTemplatePayload(client, payload, immediate)
    if not SERVER or not IsValid(client) or not payload or next(payload) == nil then
        return false
    end

    local batches = ix.itemforge.SplitMapForNet(payload, forgeNetBudget(), ixforgeJsonSize, 4)

    if immediate then
        for batchIndex, batch in ipairs(batches) do
            if batchIndex == 1 then
                sendForgeTemplateNetBatchImmediate(client, "priority_batch", batch)
            else
                timer.Simple((batchIndex - 1) * 0.1, function()
                    if IsValid(client) then
                        sendForgeTemplateNetBatchImmediate(client, "priority_batch", batch)
                    end
                end)
            end
        end

        return true
    end

    for _, batch in ipairs(batches) do
        sendForgeTemplateNetBatch(client, "priority_batch", batch, "priority")
    end

    return true
end

function ix.itemforge.SendCharacterPriorityTemplates(client, character, onDone, immediate)
    if not SERVER or not IsValid(client) or not character then
        if onDone then onDone() end
        return
    end

    local needed = collectCharacterItemUniqueIDs(character)
    local payload = buildPriorityTemplatePayload(needed)

    if next(payload) == nil then
        if onDone then onDone() end
        return
    end

    if immediate then
        sendPriorityTemplatePayload(client, payload, true)
        if onDone then onDone() end
        return
    end

    if sendPriorityTemplatePayload(client, payload, false) and onDone then
        queueForgeNetSend(client, onDone, "priority")
    elseif onDone then
        onDone()
    end
end

--- Pane items often restore from MySQL after PrePlayerLoadedCharacter; push defs before ixCharPanelSync.
function ix.itemforge.SendCharPanelPriorityTemplates(client, character)
    if not SERVER or not IsValid(client) or not character then
        return
    end

    ix.itemforge._prioritySentUIDs = ix.itemforge._prioritySentUIDs or {}
    local idx = forgeStreamIdx(client)
    ix.itemforge._prioritySentUIDs[idx] = ix.itemforge._prioritySentUIDs[idx] or {}

    local payload = buildPriorityTemplatePayload(collectCharPanelItemUniqueIDs(character))
    local filtered = {}

    for uid, row in pairs(payload) do
        if not ix.itemforge._prioritySentUIDs[idx][uid] then
            filtered[uid] = row
            ix.itemforge._prioritySentUIDs[idx][uid] = true
        end
    end

    if next(filtered) == nil then
        return
    end

    sendPriorityTemplatePayload(client, filtered, true)
end

local function scheduleCharacterInventoryResyncs(client, character)
    if not SERVER or not IsValid(client) then return end

    -- One deferred pass only. Double resync (0.35s + 2s) was rebuilding every inventory
    -- icon panel twice on character load — a major hitch even with warm icon files.
    timer.Simple(1.0, function()
        if not IsValid(client) then return end
        if not client.GetCharacter or client:GetCharacter() ~= character then return end

        local idx = forgeStreamIdx(client)

        if forgeNetSendBusy[idx] or (forgeNetSendQueue[idx] and #forgeNetSendQueue[idx] > 0) then
            timer.Simple(0.75, function()
                if IsValid(client) and client:GetCharacter() == character then
                    ix.itemforge.SyncPlayerInventoriesToClient(client)
                end
            end)
            return
        end

        ix.itemforge.SyncPlayerInventoriesToClient(client)
    end)
end

local sendForgeDataToClient

-- Re-send inventory contents after the client has forge templates (fixes empty slots / unknown-item errors).
function ix.itemforge.SyncPlayerInventoriesToClient(client)
    if not SERVER or not IsValid(client) then return end
    local char = client.GetCharacter and client:GetCharacter()
    if not char or not char.GetInventory then return end
    local invs = char:GetInventory(true)
    if not invs then return end
    for _, inv in ipairs(invs) do
        if istable(inv) and inv.Sync then
            inv:Sync(client)
        end
    end
end

-- Full forge stream finished: client now has every template in ix.item.list. Re-sync character bags so slots
-- that were skipped during an early ixInventorySync (no definition yet) are filled in without rejoin.
local function sendForgeStreamComplete(client)
    if not SERVER or not IsValid(client) then return end
    local idxCaptured = forgeStreamIdx(client)
    sendForgePart(client, "", nil, "aux")
    queueForgeNetSend(client, function()
        if not IsValid(client) then
            forgeLibraryStreamBusy[idxCaptured] = nil
            forgeLibraryStreamQueued[idxCaptured] = nil
            return
        end
        forgeClientLibraryReady[idxCaptured] = true
        forgeLibraryStreamBusy[idxCaptured] = nil
        timer.Simple(0.4, function()
            if IsValid(client) and client.GetCharacter and client:GetCharacter() then
                ix.itemforge.SyncPlayerInventoriesToClient(client)
            end
        end)
        if forgeLibraryStreamQueued[idxCaptured] then
            forgeLibraryStreamQueued[idxCaptured] = nil
            forgeLibraryStreamBusy[idxCaptured] = true
            timer.Simple(0.5, function()
                if IsValid(client) then sendForgeDataToClient(client) end
            end)
        end
    end, "aux")
end

-- Legacy single-template send (editor hot-sync); full library uses templates_batch.
local function sendForgeTemplateImmediate(client, uid, data)
    if not SERVER or not IsValid(client) or not uid or not data then return end
    net.Start("ixItemForgeSendData")
    net.WriteString("template")
    net.WriteString(tostring(uid))
    net.WriteTable(tableWithoutFunctions(data))
    net.Send(client)
end

local function sendForgeTemplate(client, uid, data)
    wrapForgeSend(client, "templates", function()
        sendForgeTemplateImmediate(client, uid, data)
    end)
end

local function sendForgeTemplatesBatched(client, templates, onDone)
    if not IsValid(client) then
        if onDone then onDone() end
        return
    end

    templates = templates or {}
    if next(templates) == nil then
        if onDone then onDone() end
        return
    end

    local stripped = {}
    for uid, t in pairs(templates) do
        if t then stripped[uid] = tableWithoutFunctions(t) end
    end

    local batches = ix.itemforge.SplitMapForNet(stripped, forgeNetBudget(), ixforgeJsonSize)
    for _, batch in ipairs(batches) do
        sendForgeTemplateNetBatch(client, "templates_batch", batch, "templates")
    end
    if onDone then
        queueForgeNetSend(client, onDone, "templates")
    end
end

-- send full forge data in batched chunks (April 2026+ channel can sustain much higher throughput than 1 template / 0.2s).
local function sendForgeAuxPartsChained(client, payload)
    if not IsValid(client) then return end
    local auxDelay = ix.itemforge.GetForgeStreamDelay("aux")
    sendForgePartBatched(client, "functions", payload.functions, auxDelay, function()
        if not IsValid(client) then return end
        sendForgePartBatched(client, "backup", payload.backup, auxDelay, function()
            if not IsValid(client) then return end
            sendForgePartBatched(client, "qualities", payload.qualities, auxDelay, function()
                if not IsValid(client) then return end
                sendForgePartBatched(client, "creatorNames", payload.creatorNames, auxDelay, function()
                    if not IsValid(client) then return end
                    sendForgeStreamComplete(client)
                end)
            end)
        end)
    end)
end

sendForgeDataToClient = function(client)
    if not SERVER or not IsValid(client) then return end
    local payload = buildForgePayload()
    sendForgeTemplatesBatched(client, payload.templates, function()
        if not IsValid(client) then return end
        sendForgeAuxPartsChained(client, payload)
    end)
end

local function sendForgeCacheBlob(client, tbl, opts)
    if not SERVER or not IsValid(client) or not istable(tbl) then return end
    opts = opts or {}

    local json = util.TableToJSON(tbl) or "{}"
    local compressed = util.Compress(json)

    if not isstring(compressed) or compressed == "" then
        if opts.allowFullFallback then
            sendForgeDataToClient(client)
        end
        return
    end

    local chunkSize = 24000
    local total = math.max(1, math.ceil(#compressed / chunkSize))

    local function writePiece(partIndex, piece)
        if not IsValid(client) then return end
        net.Start("ixItemForgeCacheManifest")
        net.WriteUInt(partIndex, 8)
        net.WriteUInt(total, 8)
        net.WriteUInt(#piece, 16)
        net.WriteData(piece, #piece)
        net.Send(client)
    end

    for i = 1, total do
        local startAt = (i - 1) * chunkSize + 1
        local piece = string.sub(compressed, startAt, math.min(#compressed, startAt + chunkSize - 1))
        local partIndex = i

        if opts.immediate then
            timer.Simple((partIndex - 1) * 0.05, function()
                writePiece(partIndex, piece)
            end)
        else
            wrapForgeSend(client, "priority", function()
                writePiece(partIndex, piece)
            end)
        end
    end
end

local function sendForgeCacheProbe(client, opts)
    if not SERVER or not IsValid(client) then return end
    opts = opts or {}

    if not ix.itemforge.BuildCacheProbe then
        if opts.allowFullFallback then
            sendForgeDataToClient(client)
        end
        return
    end

    local idx = forgeStreamIdx(client)
    forgeCacheHandshake[idx] = true
    forgeCacheEarly[idx] = opts.early == true
    forgeCachePhase[idx] = "probe"
    forgeCacheNeed[idx] = nil
    forgeCacheParts[idx] = nil

    sendForgeCacheBlob(client, ix.itemforge.BuildCacheProbe(), opts)

    if opts.allowFullFallback then
        timer.Simple(18, function()
            if not IsValid(client) then return end
            if forgeCacheHandshake[forgeStreamIdx(client)] and not forgeClientLibraryReady[forgeStreamIdx(client)] then
                forgeCacheHandshake[forgeStreamIdx(client)] = nil
                forgeCachePhase[forgeStreamIdx(client)] = nil
                sendForgeDataToClient(client)
            end
        end)
    end
end

-- Back-compat alias used by older call sites / comments.
local function sendForgeCacheManifest(client, opts)
    sendForgeCacheProbe(client, opts)
end

-- Forward declare: finishForgeCacheReport / enqueue run later and must close over this local.
local sendForgeDelta

local function finishForgeCacheReport(client, report)
    if not IsValid(client) then return end
    local idx = forgeStreamIdx(client)
    forgeCacheHandshake[idx] = nil
    forgeCachePhase[idx] = nil
    forgeCacheNeed[idx] = nil

    if forgeCacheEarly[idx] then
        forgeCachePendingReport[idx] = report
        forgeCacheEarly[idx] = nil
        forgeLibraryStreamBusy[idx] = nil
        return
    end

    if sendForgeDelta then
        sendForgeDelta(client, report)
    else
        ErrorNoHalt("[ItemForge] finishForgeCacheReport: sendForgeDelta missing; falling back to full library send.\n")
        sendForgeDataToClient(client)
    end
end

local function sendForgeCacheRanges(client, need)
    if not IsValid(client) or not istable(need) then return end
    local idx = forgeStreamIdx(client)
    forgeCachePhase[idx] = "ranges"
    forgeCacheHandshake[idx] = true
    sendForgeCacheBlob(client, ix.itemforge.BuildCacheRangesMessage(need), {
        immediate = forgeCacheEarly[idx] == true,
    })
end

local function sendForgeCacheLeaves(client, need)
    if not IsValid(client) or not istable(need) then return end
    local idx = forgeStreamIdx(client)
    forgeCachePhase[idx] = "leaves"
    forgeCacheHandshake[idx] = true
    sendForgeCacheBlob(client, ix.itemforge.BuildCacheLeavesMessage(need), {
        immediate = forgeCacheEarly[idx] == true,
    })
end

sendForgeDelta = function(client, report)
    if not SERVER or not IsValid(client) then return end
    report = istable(report) and report or {}

    local payload = buildForgePayload()
    local templates = payload.templates or {}
    local backup = payload.backup or {}

    local function subset(source, ids)
        local out = {}
        for _, uid in ipairs(ids or {}) do
            uid = tostring(uid or "")
            if uid ~= "" and source[uid] then
                out[uid] = source[uid]
            end
        end
        return out
    end

    local templatePayload = report.fullTemplates and templates or subset(templates, report.templates)
    local backupPayload = report.fullBackup and backup or subset(backup, report.backup)
    local wantPart = {}

    for _, part in ipairs(report.parts or {}) do
        wantPart[tostring(part)] = true
    end

    local idx = forgeStreamIdx(client)
    forgeLibraryStreamBusy[idx] = true

    sendForgeTemplatesBatched(client, templatePayload, function()
        if not IsValid(client) then return end

        local function sendBackupThenParts()
            if not IsValid(client) then return end

            local function sendParts()
                if not IsValid(client) then return end
                local auxDelay = ix.itemforge.GetForgeStreamDelay("aux")
                local queue = {}

                if wantPart.functions then queue[#queue + 1] = "functions" end
                if wantPart.qualities then queue[#queue + 1] = "qualities" end
                if wantPart.creatorNames then queue[#queue + 1] = "creatorNames" end

                local function nextPart(i)
                    if not IsValid(client) then return end
                    local part = queue[i]
                    if not part then
                        sendForgeStreamComplete(client)
                        return
                    end
                    sendForgePartBatched(client, part, payload[part], auxDelay, function()
                        nextPart(i + 1)
                    end)
                end

                nextPart(1)
            end

            if next(backupPayload) then
                local batches = ix.itemforge.SplitMapForNet(backupPayload, forgeNetBudget(), ixforgeJsonSize)
                for batchIndex, batch in ipairs(batches) do
                    sendForgeLibraryPart(client, "backup", batch, batchIndex > 1, "aux")
                end
                queueForgeNetSend(client, sendParts, "aux")
            else
                sendParts()
            end
        end

        sendBackupThenParts()
    end)
end

-- mode 0 = final missing-id report, 1 = probe need/ok, 2 = bad coarse ranges
net.Receive("ixItemForgeCacheReport", function(_, ply)
    if not IsValid(ply) then return end
    local idx = forgeStreamIdx(ply)
    local mode = net.ReadUInt(3)

    if mode == 1 then
        local needTemplates = net.ReadBool()
        local needBackup = net.ReadBool()
        local parts = net.ReadTable() or {}
        forgeCacheParts[idx] = parts

        if not needTemplates and not needBackup then
            finishForgeCacheReport(ply, {
                fullTemplates = false,
                templates = {},
                fullBackup = false,
                backup = {},
                parts = parts,
            })
            return
        end

        forgeCacheNeed[idx] = {
            templates = needTemplates,
            backup = needBackup,
        }
        sendForgeCacheRanges(ply, forgeCacheNeed[idx])
        return
    end

    if mode == 2 then
        local templateBad = net.ReadTable() or {}
        local backupBad = net.ReadTable() or {}
        local need = forgeCacheNeed[idx] or {}

        if not need.templates and not need.backup then
            finishForgeCacheReport(ply, {
                fullTemplates = false,
                templates = {},
                fullBackup = false,
                backup = {},
                parts = forgeCacheParts[idx] or {},
            })
            return
        end

        sendForgeCacheLeaves(ply, {
            templates = need.templates == true,
            backup = need.backup == true,
            templateBad = templateBad,
            backupBad = backupBad,
        })
        return
    end

    -- Final report after leaf maps (or cold-cache short circuit).
    local fullTemplates = net.ReadBool()
    local templates = fullTemplates and {} or (net.ReadTable() or {})
    local fullBackup = net.ReadBool()
    local backup = fullBackup and {} or (net.ReadTable() or {})
    local parts = net.ReadTable() or {}

    finishForgeCacheReport(ply, {
        fullTemplates = fullTemplates,
        templates = templates,
        fullBackup = fullBackup,
        backup = backup,
        parts = parts,
    })
end)

local function enqueueForgeLibraryStream(client)
    if not SERVER or not IsValid(client) then return end
    local idx = forgeStreamIdx(client)
    if forgeLibraryStreamBusy[idx] then
        forgeLibraryStreamQueued[idx] = true
        return
    end

    local pending = forgeCachePendingReport[idx]
    if pending then
        forgeCachePendingReport[idx] = nil
        forgeLibraryStreamBusy[idx] = true
        sendForgeDelta(client, pending)
        return
    end

    forgeLibraryStreamBusy[idx] = true
    sendForgeCacheProbe(client, {allowFullFallback = true})
end

-- Stagger start slightly so forge traffic does not stack in the same tick as map / character bootstrap.
local function scheduleForgeLibrarySync(client, delay)
    if not SERVER or not IsValid(client) then return end
    timer.Simple(delay or 0, function()
        if not IsValid(client) then return end
        enqueueForgeLibraryStream(client)
    end)
end

hook.Add("PlayerDisconnected", "ixItemForgeForgeStreamState", function(ply)
    clearForgeStreamState(ply)
    if (ix.itemforge.SetClientNetReady) then
        ix.itemforge.SetClientNetReady(ply, false)
    end
end)

-- Manifest as early as possible on connect so the client can hydrate from disk before character select.
hook.Add("PlayerInitialSpawn", "ixItemForgeSendOnSpawn", function(ply)
    if not SERVER or not IsValid(ply) then return end
    rememberCreatorName(ply:SteamID(), ply:Nick())
    if (ix.itemforge.SetClientNetReady) then
        ix.itemforge.SetClientNetReady(ply, false)
    end

    local function probe()
        timer.Simple(0.25, function()
            if not IsValid(ply) then return end
            sendForgeCacheProbe(ply, {immediate = true, early = true})
        end)
    end

    -- Wait for the client to finish loading so the probe does not sit in the reliable buffer.
    if ix.joinGate and ix.joinGate.WhenReady then
        ix.joinGate.WhenReady(ply, probe)
    else
        probe()
    end
end)

hook.Add("CharacterLoaded", "ixItemForgeNetReady", function(character)
    local client = character and character:GetPlayer()
    if not SERVER or not IsValid(client) then return end

    local delay = (ix.itemforge.GetForgePostCharacterLibraryDelay and ix.itemforge.GetForgePostCharacterLibraryDelay()) or 1.5
    timer.Simple(delay, function()
        if (IsValid(client) and ix.itemforge.SetClientNetReady) then
            ix.itemforge.SetClientNetReady(client, true)
        end
    end)
end)

-- Helix runs inventory:Sync inside character:Setup() BEFORE CharacterLoaded. Priority templates must
-- be on the wire first, or the client spams "unknown item" and character load can hang (black screen).
hook.Add("PrePlayerLoadedCharacter", "ixItemForgePriorityBeforeSetup", function(client, character)
    if not SERVER or not IsValid(client) or not character then return end

    local idx = forgeStreamIdx(client)
    ix.itemforge.SetForgeStreamHold(client, true)
    forgeNetSendQueue[idx] = {}
    forgeNetSendBusy[idx] = nil
    ix.itemforge._prioritySentUIDs = ix.itemforge._prioritySentUIDs or {}
    ix.itemforge._prioritySentUIDs[idx] = {}

    local needed = collectCharacterItemUniqueIDs(character)

    for uid, _ in pairs(needed) do
        ix.itemforge._prioritySentUIDs[idx][uid] = true
    end

    ix.itemforge.SendCharacterPriorityTemplates(client, character, nil, true)
end)

-- Equipment pane restores after inventory setup; defs must arrive before ixCharPanelSync.
hook.Add("PreCharPanelClientSync", "ixItemForgePriorityCharPanel", function(client, character)
    if not SERVER or not IsValid(client) or not character then return end

    ix.itemforge.SendCharPanelPriorityTemplates(client, character)
end)

hook.Add("CharacterLoaded", "ixItemForgeSendToClient", function(character)
    local client = character and character:GetPlayer()
    if not SERVER or not IsValid(client) then return end

    timer.Simple(0.5, function()
        if IsValid(client) then
            ix.itemforge.SetForgeStreamHold(client, false)
        end
    end)

    scheduleCharacterInventoryResyncs(client, character)

    local idx = forgeStreamIdx(client)
    if not forgeLibraryStreamBusy[idx] and not forgeClientLibraryReady[idx] then
        scheduleForgeLibrarySync(client, 4)
    elseif forgeLibraryStreamQueued[idx] then
        timer.Simple(4, function()
            if IsValid(client) then enqueueForgeLibraryStream(client) end
        end)
    end
end)

net.Receive("ixItemForgeRequestInventoryResync", function(_, ply)
    if not IsValid(ply) then return end
    ix.itemforge.SyncPlayerInventoriesToClient(ply)
end)

-- CharacterLoaded handles priority + resync; avoid doubling traffic on the same load.

-- Apply ITEM.bodygroup, material, submaterial, color to dropped item entities
-- (instance personalization data wins over definition when present).
hook.Add("OnItemSpawned", "ixItemForgeBodygroups", function(entity)
    if not IsValid(entity) or not entity.ixItemID then return end
    local item = ix.item.instances[entity.ixItemID]
    if not item then return end

    if ix.itemforge.ApplyPersonalizeWorldEntity then
        ix.itemforge.ApplyPersonalizeWorldEntity(item)
        return
    end

    local def = item.uniqueID and ix.item.list[item.uniqueID]
    local bg = (item.GetData and item:GetData("bodygroup", nil))
        or (def and istable(def.bodygroup) and def.bodygroup)
        or (item.GetBodygroups and item:GetBodygroups() or {})
    if istable(bg) and not table.IsEmpty(bg) then
        for k, v in pairs(bg) do
            local idx = isnumber(k) and k or (entity.FindBodygroupByName and entity:FindBodygroupByName(tostring(k)))
            if idx ~= nil and idx >= 0 then
                entity:SetBodygroup(idx, tonumber(v) or 0)
            end
        end
    end
    local mat = (item.GetData and item:GetData("material", nil)) or (def and def.material) or (item.material)
    local submat = (item.GetData and item:GetData("submaterial", nil))
        or (def and istable(def.submaterial) and def.submaterial)
        or (istable(item.submaterial) and item.submaterial)
        or nil
    local col = (item.GetData and item:GetData("color", nil))
        or (def and istable(def.color) and def.color)
        or (istable(item.color) and item.color)
        or nil
    if mat or (submat and not table.IsEmpty(submat)) or col then
        ix.itemforge.ApplyMaterialSubmaterialColor(entity, mat, submat, col)
    end
end)

function PLUGIN:SaveData()
    ensureDir()
    if ix.itemforge._forgeKvLoadOk == false then
        -- Avoid writing empty in-memory tables over a database we failed to read at boot.
        return
    end
    ix.itemforge.SaveQualities()
    ix.itemforge.SaveFunctions()
    ix.itemforge.SaveTemplates()
    ix.itemforge.SaveBackup()
end

-- open forge: just tell client to open, they'll request data
net.Receive("ixItemForgeOpen", function(_, ply)
    -- permission: use hook or flag. default admin or flag "f" for forge
    local allowed = hook.Run("CanOpenItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and IsValid(ply) and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    net.Start("ixItemForgeOpen")
    net.Send(ply)
end)

-- client wants full data (templates, backup, qualities, functions) - send in chunks to avoid buffer overflow
net.Receive("ixItemForgeRequestData", function(_, ply)
    enqueueForgeLibraryStream(ply)
end)

-- save item (create or update); always persist to library
net.Receive("ixItemForgeSaveTemplate", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local payload = net.ReadTable()
    if not payload or not payload.uniqueID or payload.uniqueID == "" then return end
    local uid = string.gsub(tostring(payload.uniqueID), "%s+", "_")
    payload.uniqueID = uid
    -- Copy-to-library: UID must not collide with a *different* schema item.
    -- Re-saving the same forge copy (second edit) already has ix.item.list[uid] + templates[uid] — allow that.
    if payload.copiedFrom and tostring(payload.copiedFrom) ~= "" then
        local existing = ix.item.list and ix.item.list[uid]
        if existing then
            local updatingForge = existing.isForgeItem == true
                and ix.itemforge.templates
                and ix.itemforge.templates[uid] ~= nil
            if not updatingForge then
                ply:Notify("That Unique ID is already in use.")
                return
            end
        end
    end
    payload.weight = tonumber(payload.weight) or nil
    if net.ReadBool then net.ReadBool() end -- discard legacy "saveToLibrary" bool
    payload.createdBy = payload.createdBy or (ply and ply.SteamID and ply:SteamID()) or "unknown"
    payload.createdByName = payload.createdByName or (IsValid(ply) and ply:Nick()) or nil
    if IsValid(ply) then
        rememberCreatorName(payload.createdBy, ply:Nick())
    end
    payload.updatedAt = os.time()
    ix.itemforge.SaveTemplate(payload)
    ix.itemforge.SyncTemplateToClients(payload)
    hook.Run("OnItemForgeTemplateSaved", payload, ply)
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "save",
            uniqueID = uid,
            keys = {"templates"},
        })
    end
end)

-- delete template -> move to backup
net.Receive("ixItemForgeDeleteTemplate", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local uid = net.ReadString()
    if not uid or uid == "" then return end
    ix.itemforge.DeleteTemplate(uid)
    ix.itemforge.SyncDeleteToClients(uid)
    ix.itemforge.SyncBackupListToClients()
    hook.Run("OnItemForgeTemplateDeleted", uid, ply)
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "delete",
            uniqueID = uid,
            keys = {"templates", "backup"},
        })
    end
end)

-- restore from backup
net.Receive("ixItemForgeRestoreTemplate", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local uid = net.ReadString()
    if not uid or uid == "" then return end
    ix.itemforge.RestoreFromBackup(uid)
    ix.itemforge.SyncRestoreToClients(uid)
    hook.Run("OnItemForgeTemplateRestored", uid, ply)
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "restore",
            uniqueID = uid,
            keys = {"templates", "backup"},
        })
    end
end)

-- permanent delete from backup
net.Receive("ixItemForgePermanentDeleteBackup", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local uid = net.ReadString()
    if not uid or uid == "" then return end
    ix.itemforge.PermanentDeleteFromBackup(uid)
    ix.itemforge.SyncBackupListToClients()
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "backup",
            uniqueID = uid,
            keys = {"backup"},
        })
    end
end)

-- save quality
net.Receive("ixItemForgeSaveQuality", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local payload = net.ReadTable()
    payload.createdBy = payload.createdBy or (ply and ply.SteamID and ply:SteamID()) or "unknown"
    payload.createdByName = payload.createdByName or (IsValid(ply) and ply:Nick()) or nil
    if IsValid(ply) then
        rememberCreatorName(payload.createdBy, ply:Nick())
    end
    ix.itemforge.SaveQuality(payload)
    ix.itemforge.SyncQualitiesToClients()
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "qualities",
            keys = {"qualities"},
        })
    end
end)

-- delete quality
net.Receive("ixItemForgeDeleteQuality", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local id = net.ReadString()
    ix.itemforge.DeleteQuality(id)
    ix.itemforge.SyncQualitiesToClients()
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "qualities",
            keys = {"qualities"},
        })
    end
end)

-- save function
net.Receive("ixItemForgeSaveFunction", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local payload = net.ReadTable()
    payload.createdBy = payload.createdBy or (ply and ply.SteamID and ply:SteamID()) or "unknown"
    payload.createdByName = payload.createdByName or (IsValid(ply) and ply:Nick()) or nil
    if IsValid(ply) then
        rememberCreatorName(payload.createdBy, ply:Nick())
    end
    local ok, err = ix.itemforge.SaveFunction(payload)
    if ok then
        ix.itemforge.SyncFunctionsToClients()
        if ix.itemforge.SchedulePeerLibraryNotify then
            ix.itemforge.SchedulePeerLibraryNotify({
                reason = "functions",
                keys = {"functions"},
            })
        end
    elseif IsValid(ply) then
        if err == "duplicate" then ply:Notify("That function ID is already in use.") end
        if err == "noid" then ply:Notify("Function ID is required.") end
        if err == "missing" then ply:Notify("Function not found (cannot update).") end
    end
end)

-- spawn items from the item browser tab (attempt to fill inventory slots)
net.Receive("ixItemForgeSpawnItem", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end

    local uniqueID = net.ReadString()
    local count = net.ReadUInt(16) or 1
    local qualityID = net.ReadString() -- empty string means default
    local notes = net.ReadString() -- empty string means none
    if not uniqueID or uniqueID == "" then return end
    if count < 1 then count = 1 end
    if count > 100 then count = 100 end

    local char = ply.GetCharacter and ply:GetCharacter()
    if not char then return end
    local inv = char:GetInventory()
    if not inv then return end

    local def = ix.item and ix.item.list and ix.item.list[uniqueID]
    if not def then return end

    local data = {}
    if qualityID and qualityID ~= "" then
        -- For forge items, qualityID is resolved by the forge quality table.
        -- For other items, this will just be stored in data and ignored unless the item uses it.
        data.quality = tostring(qualityID)
    end
    if notes and notes ~= "" then
        notes = tostring(notes)
        if #notes > 2048 then
            notes = string.sub(notes, 1, 2048)
        end
        data.notes = notes
    end

    local spawnAmount = count
    local fullCount = ix.itemforge and ix.itemforge.GetDefaultCountForItem and ix.itemforge.GetDefaultCountForItem(def) or 1
    local useFullStacks = ix.itemforge and ix.itemforge.GetDefaultSpawnToFullStack and ix.itemforge.GetDefaultSpawnToFullStack(def)
    -- Ammo containers should never auto-fill from browser spawn; they are meant to be loaded at runtime.
    if ix.itemforge and ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(def) then
        useFullStacks = false
    end
    if useFullStacks then
        spawnAmount = count * math.max(fullCount, 1)
    end

    local added = 0
    if ix.itemforge and ix.itemforge.AddStackableToInventory then
        added = ix.itemforge.AddStackableToInventory(inv, uniqueID, spawnAmount, data)
    else
        -- Fallback: old behavior (no pre-combine).
        for _ = 1, count do
            local x, y = inv:Add(uniqueID, 1, ix.itemforge.PrepareStackSpawnData(uniqueID, data, {
                allowFullStack = true
            }))
            if x == false then break end
            added = added + 1
        end
    end

    if useFullStacks then
        local createdStacks = math.floor(added / math.max(fullCount, 1))
        ply:Notify("Spawned " .. tostring(createdStacks) .. "/" .. tostring(count) .. " full stack(s) of " .. (def.name or uniqueID))
    else
        ply:Notify("Spawned " .. tostring(added) .. "/" .. tostring(count) .. " " .. (def.name or uniqueID))
    end
end)

-- delete function
net.Receive("ixItemForgeDeleteFunction", function(_, ply)
    local allowed = hook.Run("CanEditItemForge", ply)
    if allowed == false then return end
    if not (ply:IsAdmin() or (ply.GetCharacter and ply:GetCharacter() and ply:GetCharacter():HasFlags("f"))) then
        if allowed ~= true then return end
    end
    local id = net.ReadString()
    ix.itemforge.DeleteFunction(id)
    ix.itemforge.SyncFunctionsToClients()
    if ix.itemforge.SchedulePeerLibraryNotify then
        ix.itemforge.SchedulePeerLibraryNotify({
            reason = "functions",
            keys = {"functions"},
        })
    end
end)

-- split stackable forge item (client: Split stack menu)
net.Receive("ixItemForgeSplitStack", function(_, ply)
    if not IsValid(ply) then return end
    local id = net.ReadUInt(32)
    local amtRaw = net.ReadUInt(32)
    local item = ix.item.instances[id]
    local char = ply.GetCharacter and ply:GetCharacter()
    if not char or not item then return end
    -- Item may live in a container/bag inventory, not the character's main grid.
    local invID = item.invID
    local inv = ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)])
    if not inv or not inv.GetItemByID or not inv:GetItemByID(id) then return end
    local itemDef = ix.item.list[item.uniqueID]
    if not ix.itemforge or not ix.itemforge.ItemDefIsStackable(itemDef) then return end
    local n = ix.itemforge.GetItemStackCount(item)
    local amt = tonumber(amtRaw) 
    local isAmmo = itemDef and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(itemDef)
    local allowFullAmmoRedenom = isAmmo and amt == n and ix.itemforge.CanAmmoSplitToDifferentDenomination
        and ix.itemforge.CanAmmoSplitToDifferentDenomination(item, itemDef, amt)

    if not amt or amt < 1 or amt > n or (amt == n and not allowFullAmmoRedenom) then
        ply:Notify("Invalid split amount.")
        return
    end
    local key = ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(itemDef) or (ix.itemforge.STACK_DATA_KEY or "stack")

    -- Preserve per-instance quality when creating the new stack instance.
    local instQuality = nil
    if item and item.GetData and type(item.GetData) == "function" then
        instQuality = item:GetData("quality", nil)
    end
    if (instQuality == nil or instQuality == "") and item and item.data and item.data.quality ~= nil then
        instQuality = item.data.quality
    end
    if (instQuality == nil or instQuality == "") then
        local rq = rawget(item, "quality")
        if rq ~= nil and rq ~= "" then
            instQuality = rq
        end
    end
    local instNotes = nil
    if item and item.GetData and type(item.GetData) == "function" then
        instNotes = item:GetData("notes", nil)
    end
    if (instNotes == nil or instNotes == "") and item and item.data and item.data.notes ~= nil then
        instNotes = item.data.notes
    end

    local ammoType = isAmmo and ix.itemforge.GetAmmoType(itemDef) or nil
    local splitPlan = nil

    if ammoType and ix.itemforge.BuildAmmoDenominationPlan and ix.itemforge.GetAmmoItemDefinitions then
        splitPlan = ix.itemforge.BuildAmmoDenominationPlan(ix.itemforge.GetAmmoItemDefinitions(ammoType), amt)
    end

    if not istable(splitPlan) or #splitPlan == 0 then
        splitPlan = {{
            uniqueID = item.uniqueID,
            rounds = amt,
        }}
    end

    local addedRounds = 0
    for _, entry in ipairs(splitPlan) do
        local giveRounds = math.floor(tonumber(entry.rounds) or 0)
        local giveID = entry.uniqueID or item.uniqueID

        if giveRounds > 0 then
            local newData = { _ixforgePreserveCount = true }
            newData[key] = giveRounds

            if ammoType then
                newData.rounds = giveRounds
            end

            if instQuality ~= nil and instQuality ~= "" then
                newData.quality = tostring(instQuality)
            end
            if instNotes ~= nil and instNotes ~= "" then
                newData.notes = tostring(instNotes)
            end

            local x, y = inv:Add(giveID, 1, newData)
            if x == false then
                break
            end

            addedRounds = addedRounds + giveRounds
        end
    end

    if addedRounds <= 0 then
        ply:Notify("Not enough room to split that stack.")
        return
    end

    local recv = inv.GetReceivers and inv:GetReceivers()
    local remaining = math.max(n - addedRounds, 0)

    if remaining <= 0 and isAmmo and not ix.itemforge.ShouldKeepEmptyAmmoItem(itemDef) then
        item:Remove()
    else
        item:SetData(key, remaining, recv)
        if isAmmo then
            item:SetData("rounds", remaining, recv)
        end
    end

    if addedRounds < amt then
        ply:Notify("Only split " .. tostring(addedRounds) .. " due to inventory space.")
    end
end)

--- True if player may unpack this ammo can (main inv, bag/container they own, open storage, or nearby dropped entity).
local function ixItemForgePlayerCanUnpackAmmoFromItem(ply, char, item)
    if not IsValid(ply) or not char or not item then return false end
    local entity = item.GetEntity and item:GetEntity() or nil
    if IsValid(entity) and entity:GetPos():Distance(ply:GetPos()) <= 150 then
        return true
    end

    local nid = item.id
    local invID = item.invID
    local inv = ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)])
    local inInv = false
    if inv and inv.GetItemByID then
        inInv = (inv:GetItemByID(nid) == item) or (inv:GetItemByID(tostring(nid)) == item)
    end
    if not inInv then
        return false
    end

    local charInv = char.GetInventory and char:GetInventory()
    if charInv and inv.GetID and charInv.GetID and inv:GetID() == charInv:GetID() then
        return true
    end

    local invOwner = inv.owner
    if invOwner and char.GetID and invOwner == char:GetID() then
        return true
    end

    if inv.GetReceivers then
        local receivers = inv:GetReceivers()
        if istable(receivers) and receivers[ply] then
            return true
        end
    end

    if inv.OnCheckAccess and inv:OnCheckAccess(ply) then
        return true
    end

    return false
end

net.Receive("ixItemForgeUnpackAmmoContainer", function(_, ply)
    if not IsValid(ply) then return end

    local id = net.ReadUInt(32)
    local amt = net.ReadUInt(32)
    local item = ix.item.instances[id]
    local char = ply.GetCharacter and ply:GetCharacter()
    if not char or not item then return end

    if not ixItemForgePlayerCanUnpackAmmoFromItem(ply, char, item) then
        ply:Notify("You can't unpack that from here.")
        return
    end

    local itemDef = ix.item.list[item.uniqueID]
    if not itemDef or not ix.itemforge or not ix.itemforge.IsAmmoContainerDef or not ix.itemforge.IsAmmoContainerDef(itemDef) then
        return
    end

    local beforeRounds = ix.itemforge.GetItemRoundCount and ix.itemforge.GetItemRoundCount(item, itemDef) or 0
    local ok, result = ix.itemforge.UnpackAmmoContainerAmount and ix.itemforge.UnpackAmmoContainerAmount(item, itemDef, ply, amt)
    if not ok then
        if result == "range" then
            ply:Notify("Invalid unpack amount.")
        elseif result == "empty" then
            ply:Notify("That ammo container is empty.")
        elseif result == "failed" then
            ply:Notify("No room to unpack ammo.")
        else
            return
        end
        return
    end

    result = result or {}
    result.added = tonumber(result.added) or 0
    result.dropped = tonumber(result.dropped) or 0
    result.unpacked = tonumber(result.unpacked) or 0

    local currentItem = ix.item.instances[id]
    local afterRounds = 0
    if currentItem then
        afterRounds = ix.itemforge.GetItemRoundCount and ix.itemforge.GetItemRoundCount(currentItem, itemDef) or 0
    end

    local moved = math.max((tonumber(beforeRounds) or 0) - (tonumber(afterRounds) or 0), 0)
    if moved <= 0 then
        moved = math.max(result.unpacked, result.added, 0)
    end

    if moved <= 0 then
        return
    end

    if moved >= amt then
        ply:Notify("Unpacked " .. tostring(moved) .. " rounds into your inventory.")
    else
        ply:Notify("Only unpacked " .. tostring(moved) .. " rounds due to inventory space.")
    end
end)

-- open url when a function says so (client requested it)
net.Receive("ixItemForgeOpenURL", function(_, ply)
    local url = net.ReadString()
    if not url or url == "" then return end
    -- could validate url format here
    net.Start("ixItemForgeOpenURL")
    net.WriteString(url)
    net.Send(ply)
end)

-- Image/Document Viewer support for hardcoded forge modules.
local IV_MAX_URLS = 32
local IV_MAX_STRLEN = 2048

local function ivClampStr(s)
    s = tostring(s or "")
    if #s > IV_MAX_STRLEN then
        return string.sub(s, 1, IV_MAX_STRLEN)
    end
    return s
end

local function ivResolveSoundOrigin(item, ply)
    if item and IsValid(item.entity) then
        local e = item.entity
        if e.WorldSpaceCenter then
            return e:WorldSpaceCenter()
        end
        return e:GetPos()
    end
    if IsValid(ply) then
        if ply.WorldSpaceCenter then
            return ply:WorldSpaceCenter()
        end
        return ply:GetPos()
    end
    return vector_origin
end

function ix.itemforge.ImageViewerPlaySoundInSphere(center, soundPath, range)
    soundPath = ivClampStr(soundPath)
    if soundPath == "" then return end
    range = tonumber(range) or 300
    range = math.Clamp(range, 1, 8192)
    local rsq = range * range
    for _, p in ipairs(player.GetAll()) do
        if IsValid(p) and p:GetPos():DistToSqr(center) <= rsq then
            net.Start("ixItemForgeImageViewerSound")
            net.WriteString(soundPath)
            net.Send(p)
        end
    end
end

function ix.itemforge.SendImageViewerOpen(ply, urls, opts, item)
    if not IsValid(ply) or not istable(urls) or not istable(opts) then return end

    local n = math.min(#urls, IV_MAX_URLS)
    if n <= 0 then return end

    local viewPath = ivClampStr(opts.viewSound)
    local exitPath = ivClampStr(opts.exitSound)
    local viewLocal = opts.viewSoundLocal == true
    local exitLocal = opts.exitSoundLocal == true
    local viewRange = tonumber(opts.viewSoundRange) or 300
    local exitRange = tonumber(opts.exitSoundRange) or 300
    viewRange = math.Clamp(viewRange, 1, 8192)
    exitRange = math.Clamp(exitRange, 1, 8192)

    local origin = ivResolveSoundOrigin(item, ply)

    ply._ixForgeViewerPending = {
        soundOrigin = origin,
        exitSound = exitPath,
        exitSoundLocal = exitLocal,
        exitSoundRange = exitRange,
    }

    if not viewLocal and viewPath ~= "" then
        ix.itemforge.ImageViewerPlaySoundInSphere(origin, viewPath, viewRange)
    end

    net.Start("ixItemForgeImageViewerOpen")
    net.WriteUInt(n, 8)
    for i = 1, n do
        net.WriteString(ivClampStr(urls[i]))
    end
    net.WriteString(viewPath)
    net.WriteBool(viewLocal)
    net.WriteString(exitPath)
    net.WriteBool(exitLocal)
    net.WriteBool(opts.stretchToFill == true)
    net.Send(ply)
end

function ix.itemforge.SendDocumentViewerOpen(ply, webUrl, opts, item)
    if not IsValid(ply) or not istable(opts) then return end
    webUrl = ivClampStr(webUrl)
    if webUrl == "" then return end

    local viewPath = ivClampStr(opts.viewSound)
    local exitPath = ivClampStr(opts.exitSound)
    local viewLocal = opts.viewSoundLocal == true
    local exitLocal = opts.exitSoundLocal == true
    local viewRange = tonumber(opts.viewSoundRange) or 300
    local exitRange = tonumber(opts.exitSoundRange) or 300
    viewRange = math.Clamp(viewRange, 1, 8192)
    exitRange = math.Clamp(exitRange, 1, 8192)

    local origin = ivResolveSoundOrigin(item, ply)

    ply._ixForgeViewerPending = {
        soundOrigin = origin,
        exitSound = exitPath,
        exitSoundLocal = exitLocal,
        exitSoundRange = exitRange,
    }

    if not viewLocal and viewPath ~= "" then
        ix.itemforge.ImageViewerPlaySoundInSphere(origin, viewPath, viewRange)
    end

    net.Start("ixItemForgeDocumentViewerOpen")
    net.WriteString(webUrl)
    net.WriteString(viewPath)
    net.WriteBool(viewLocal)
    net.WriteString(exitPath)
    net.WriteBool(exitLocal)
    net.WriteBool(opts.stretchToFill == true)
    net.Send(ply)
end

net.Receive("ixItemForgeImageViewerExit", function(_, ply)
    if not IsValid(ply) then return end
    local pend = ply._ixForgeViewerPending
    ply._ixForgeViewerPending = nil
    if not pend or pend.exitSoundLocal then return end
    local path = ivClampStr(pend.exitSound or "")
    if path == "" then return end
    local origin = pend.soundOrigin or ply:GetPos()
    local range = tonumber(pend.exitSoundRange) or 300
    ix.itemforge.ImageViewerPlaySoundInSphere(origin, path, range)
end)

hook.Add("PlayerDisconnect", "ixItemForgeImageViewerPending", function(ply)
    if not ply then return end
    ply._ixForgeViewerPending = nil
end)
