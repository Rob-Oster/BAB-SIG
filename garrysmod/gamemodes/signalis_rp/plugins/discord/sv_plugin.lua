--[[
    Discord Bot WebSocket Bridge
    Requires: gwsockets (https://github.com/FredyH/GWSockets)

    Features:
    - Chat bridge (IC, OOC, LOOC, /advert, /me, //, normal)
    - Player join/leave/death logging
    - Server/client Lua error logging
    - Server start/stop with crash detection
    - Remote Lua execution (exec_lua / exec_result)
    - Steam↔Discord verification via /verify chat command
    - Player count heartbeat
    - Automatic reconnect with payload queuing
    - Hot-reload safe: all connection state lives in globals
]]

require("gwsockets")

if not GWSockets then -- ye
    ErrorNoHalt("[DISCORD] GWSockets module not found! Install from https://github.com/FredyH/GWSockets\n")
    return
end

-- ─── Configuration ───────────────────────────────────────────────

local WS_URL        = "ws://162.251.164.18:27025/"
local SERVER_TAG    = "[HELIX]"
local WS_SECRET     = "8f2253af65fd60095ee66e39eb97923ba5510e066401a63d43e135da3ab41ae8"
local BOT_SECRET    = "628630af446ea72604ba236e5dcaf78d4cd0620a39736a9a9a4ffdc021f44336"
local RECONNECT_SEC = 10

-- ─── Debug Logging ───────────────────────────────────────────────

local DEBUG = false  -- Set to false to silence verbose debug output

local function Log(msg)
    -- print("[DISCORD] " .. tostring(msg))
end

local function Debug(msg)
    if DEBUG then
        print("[DISCORD DEBUG] " .. tostring(msg))
    end
end

-- ─── Global State ────────────────────────────────────────────────

local STATE = {
    IDLE         = "IDLE",
    CONNECTING   = "CONNECTING",
    AUTHING      = "AUTHING",
    READY        = "READY",
    RECONNECTING = "RECONNECTING",
    CLOSING      = "CLOSING",
}

local RECONNECT_TIMER = "DiscordBridge_Reconnect"

if not DiscordBridge then
    DiscordBridge = {
        state      = STATE.IDLE,
        socket     = nil,
        generation = 0,
        queue      = {},
        botAuthed  = false,
    }
    Debug("Global DiscordBridge table created fresh.")
else
    Debug("Hot-reload detected — existing DiscordBridge table found (gen=" .. tostring(DiscordBridge.generation) .. ", state=" .. tostring(DiscordBridge.state) .. ").")
end

local DB = DiscordBridge

-- ─── Hot-reload cleanup ──────────────────────────────────────────

if DB.socket then
    Debug("Closing stale socket from previous load (gen=" .. DB.generation .. ")...")
    pcall(function() DB.socket:close() end)
    DB.socket     = nil
    DB.generation = DB.generation + 1
    DB.botAuthed  = false
    DB.state      = STATE.IDLE
    timer.Remove(RECONNECT_TIMER)
    Debug("Stale socket closed. New generation=" .. DB.generation .. ". Queue preserved (" .. #DB.queue .. " items).")
end

-- ─── Utility ─────────────────────────────────────────────────────

local function SafeString(val, fallback)
    if val == nil then return fallback or "Unknown" end
    return tostring(val)
end

local function SafeToString(v)
    if isstring(v) or isnumber(v) then
        return tostring(v)
    elseif isfunction(v) then
        local info = debug.getinfo(v)
        return info and info.name or "anonymous function"
    elseif istable(v) then
        return util.TableToJSON(v, false) or "[table]"
    elseif v == nil then
        return "nil"
    end

    return tostring(v)
end

local function FormatStack(stack)
    if isstring(stack) then return stack end
    if not istable(stack) then return "No stack trace" end

    local lines = {}

    for i, frame in ipairs(stack) do
        local file = SafeToString(frame.File or "?")
        local line = SafeToString(frame.Line or "?")
        local func = SafeToString(frame.Function or "?")

        table.insert(lines, string.format(
            "  [%d] %s:%s — %s",
            i,
            file,
            line,
            func
        ))
    end

    return #lines > 0 and table.concat(lines, "\n") or "No stack trace"
end

local function PlayerCount() return #player.GetAll() end
local function MaxPlayers()  return game.MaxPlayers() end

local function ISOTimestamp()
    return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

local function RandomCode(len)
    len = len or 6
    local chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    local code  = ""
    for _ = 1, len do
        code = code .. chars:sub(math.random(1, #chars), math.random(1, #chars))
    end
    return code
end

-- ─── Send / Queue ────────────────────────────────────────────────

-- Per-server display name (INDEV, N1, N2, ...). Taken from the ISL node tag (BSIG-N1 -> N1).
-- SERVER_TAG stays the shared routing tag the bot uses to pick Discord channels.
local function GetNodeName()
    local ok, tag = pcall(function() return ix and ix.config and ix.config.Get("islServerTag", "") end)
    if not ok or not isstring(tag) then return "" end

    tag = string.upper(string.Trim(tag))
    tag = string.gsub(tag, "[^A-Z0-9_%-]", "")
    tag = string.gsub(tag, "^BSIG%-", "")

    return tag
end

local function GetDisplayTag()
    local node = GetNodeName()
    return node ~= "" and node or SERVER_TAG
end

local function Send(tbl)
    tbl.tag        = SERVER_TAG
    tbl.node       = GetNodeName()
    tbl.players    = PlayerCount()
    tbl.maxPlayers = MaxPlayers()
    tbl.time       = ISOTimestamp()

    local json = util.TableToJSON(tbl)

    if DB.state == STATE.READY and DB.socket then
        Debug("Sending payload (command=" .. tostring(tbl.command) .. "): " .. json)
        DB.socket:write(json)
    else
        Debug("Bridge not READY (state=" .. DB.state .. ") — queuing payload (command=" .. tostring(tbl.command) .. "). Queue size now " .. (#DB.queue + 1) .. ".")
        table.insert(DB.queue, json)
    end
end

local function FlushQueue()
    if DB.state ~= STATE.READY or not DB.socket then
        Debug("FlushQueue() called but bridge is not READY — skipping.")
        return
    end

    if #DB.queue == 0 then
        Debug("FlushQueue() — nothing to flush.")
        return
    end

    Log("Flushing " .. #DB.queue .. " queued payload(s)...")
    for _, json in ipairs(DB.queue) do
        Debug("Flushing: " .. json)
        DB.socket:write(json)
    end
    DB.queue = {}
    Debug("Queue flushed and cleared.")
end

-- ─── Transition helpers ──────────────────────────────────────────

local function OnBridgeReady()
    Log("Bridge state → READY.")
    DB.state = STATE.READY

    -- Announce "server started" once per Lua session, NOT on every reconnect.
    -- Delayed a few seconds so Helix config (islServerTag) is loaded and the node name is known.
    if not DB.startAnnounced then
        DB.startAnnounced = true
        timer.Simple(10, function()
            Send({ command = "server_started" })
        end)
    end

    FlushQueue()
end

local function TearDown()
    Debug("TearDown() called. Current state=" .. DB.state .. ", gen=" .. DB.generation)
    if DB.socket then
        Debug("Closing socket in TearDown...")
        pcall(function() DB.socket:close() end)
        DB.socket = nil
    else
        Debug("TearDown(): no socket to close.")
    end
    DB.generation = DB.generation + 1
    DB.botAuthed  = false
    DB.state      = STATE.IDLE
    Debug("TearDown() complete. New gen=" .. DB.generation)
end

local function ScheduleReconnect()
    DB.state = STATE.RECONNECTING
    Log("Scheduling reconnect in " .. RECONNECT_SEC .. "s... (gen=" .. DB.generation .. ")")
    timer.Create(RECONNECT_TIMER, RECONNECT_SEC, 1, function()
        if DB.state == STATE.RECONNECTING then
            Log("Reconnect timer fired — attempting to connect...")
            DB.state = STATE.IDLE
            Connect() -- luacheck: ignore
        else
            Debug("Reconnect timer fired but state is '" .. DB.state .. "' — not reconnecting.")
        end
    end)
end

-- ─── WebSocket Connection ────────────────────────────────────────

function Connect()
    Debug("Connect() called. Current state=" .. DB.state)

    if DB.state ~= STATE.IDLE then
        Log("Connect() called but state is " .. DB.state .. " — ignoring.")
        return
    end

    timer.Remove(RECONNECT_TIMER)
    Debug("Reconnect timer cleared.")

    DB.state      = STATE.CONNECTING
    DB.generation = DB.generation + 1
    local myGen   = DB.generation

    Log("Connecting (gen=" .. myGen .. ") to: " .. WS_URL)
    Debug("WS_SECRET set: " .. (WS_SECRET ~= "" and "YES (len=" .. #WS_SECRET .. ")" or "NO (empty — skipping auth)"))
    Debug("BOT_SECRET set: " .. (BOT_SECRET ~= "" and "YES (len=" .. #BOT_SECRET .. ")" or "NO (empty — bot auth disabled)"))

    local ws

    local ok, err = pcall(function()
        ws = GWSockets.createWebSocket(WS_URL)
    end)

    if not ok or not ws then
        Log("ERROR: GWSockets.createWebSocket() failed: " .. tostring(err))
        DB.state = STATE.IDLE
        ScheduleReconnect()
        return
    end

    Debug("WebSocket object created successfully.")
    DB.socket = ws

    function ws:onConnected()
        if DB.generation ~= myGen then
            Debug("onConnected fired for stale gen=" .. myGen .. " (current=" .. DB.generation .. ") — ignoring.")
            return
        end

        Log("TCP/WebSocket connection established (gen=" .. myGen .. ").")
        Debug("Remote URL: " .. WS_URL)

        if WS_SECRET ~= "" then
            DB.state = STATE.AUTHING
            local authPayload = util.TableToJSON({ command = "auth", secret = WS_SECRET })
            Log("Sending auth handshake...")
            Debug("Auth payload: " .. authPayload)
            local writeOk, writeErr = pcall(function() DB.socket:write(authPayload) end)
            if not writeOk then
                Log("ERROR: Failed to write auth payload: " .. tostring(writeErr))
                TearDown()
                ScheduleReconnect()
            else
                Debug("Auth payload written successfully. Waiting for auth_ack...")
            end
        else
            Debug("No WS_SECRET configured — skipping auth, going straight to READY.")
            OnBridgeReady()
        end
    end

    function ws:onDisconnected()
        if DB.generation ~= myGen then
            Debug("onDisconnected fired for stale gen=" .. myGen .. " — ignoring.")
            return
        end

        Log("WebSocket disconnected (gen=" .. myGen .. ", state was " .. DB.state .. "). Will reconnect in " .. RECONNECT_SEC .. "s.")
        Debug("Queue size at disconnect: " .. #DB.queue)
        TearDown()
        ScheduleReconnect()
    end

    function ws:onError(err)
        if DB.generation ~= myGen then
            Debug("onError fired for stale gen=" .. myGen .. " — ignoring.")
            return
        end

        Log("WebSocket ERROR (gen=" .. myGen .. "): " .. tostring(err))
        Debug("State at error: " .. DB.state)
        Debug("Possible causes:")
        Debug("  • Server at " .. WS_URL .. " is not reachable (firewall, wrong IP/port, server down)")
        Debug("  • GWSockets module not working correctly")
        Debug("  • Network issue on the game server")
        TearDown()
        ScheduleReconnect()
    end

    function ws:onMessage(msg)
        if DB.generation ~= myGen then
            Debug("onMessage fired for stale gen=" .. myGen .. " — ignoring.")
            return
        end

        Debug("Incoming message (gen=" .. myGen .. ", len=" .. #tostring(msg) .. "): " .. tostring(msg))
        OnMessage(msg) -- luacheck: ignore
    end

    Debug("Calling ws:open()...")
    local openOk, openErr = pcall(function() ws:open() end)
    if not openOk then
        Log("ERROR: ws:open() threw: " .. tostring(openErr))
        DB.state = STATE.IDLE
        ScheduleReconnect()
    else
        Debug("ws:open() called — waiting for onConnected or onError callback...")
    end
end

-- ─── Incoming Message Router ─────────────────────────────────────

function OnMessage(json)
    if not json or json == "" then
        Debug("OnMessage received empty/nil payload — ignoring.")
        return
    end

    local data = util.JSONToTable(json)

    if not data then
        Log("WARNING: Failed to parse incoming JSON: " .. tostring(json))
        return
    end

    if not data.command then
        Debug("Incoming message has no 'command' field — ignoring. Keys: " .. table.concat(table.GetKeys(data), ", "))
        return
    end

    local cmd = data.command
    Debug("Routing command: '" .. cmd .. "'")

    if cmd == "auth_ack" then
        if DB.state == STATE.AUTHING then
            Log("auth_ack received — bridge authenticated and READY.")
            OnBridgeReady()
        else
            Log("WARNING: Unexpected auth_ack in state '" .. DB.state .. "' — ignored.")
        end
        return
    end

    if cmd == "bot_auth" then
        if BOT_SECRET ~= "" then
            Debug("bot_auth received. Checking BOT_SECRET...")
            if data.secret ~= BOT_SECRET then
                Log("WARNING: Bot sent WRONG BOT_SECRET — rejecting all bot commands.")
                Debug("Expected (first 8 chars): " .. BOT_SECRET:sub(1, 8) .. "...")
                Debug("Received (first 8 chars): " .. tostring(data.secret and data.secret:sub(1, 8) or "nil") .. "...")
                DB.botAuthed = false
                return
            end
            DB.botAuthed = true
            Log("Bot authenticated successfully via bot_auth.")
        else
            Debug("bot_auth received but BOT_SECRET is empty — skipping bot auth check.")
        end
        return
    end

    if BOT_SECRET ~= "" and not DB.botAuthed then
        Log("WARNING: Rejected command '" .. cmd .. "': bot not yet authenticated (botAuthed=false).")
        return
    end

    if cmd == "exec_lua" then
        Debug("Dispatching exec_lua (exec_id=" .. tostring(data.exec_id) .. ")...")
        HandleExecLua(data) -- luacheck: ignore
    elseif cmd == "player_notify" then
        local sid = data.steamid64
        local msg = data.message
        Debug("player_notify: steamid64=" .. tostring(sid) .. ", message=" .. tostring(msg))
        if not sid or not msg then
            Debug("player_notify missing steamid64 or message — skipping.")
            return
        end
        for _, ply in ipairs(player.GetAll()) do
            if ply:SteamID64() == sid then
                ply:ChatPrint(tostring(msg))
                Debug("player_notify delivered to " .. ply:Nick())
                break
            end
        end
    else
        Debug("Unknown command '" .. cmd .. "' — no handler registered.")
    end
end

-- ─── Exec Lua Handler ────────────────────────────────────────────

function HandleExecLua(data)
    local execId = data.exec_id
    local code   = data.code

    Debug("HandleExecLua: exec_id=" .. tostring(execId) .. ", code length=" .. tostring(code and #code or 0))

    if not execId or not code then
        Debug("exec_lua missing exec_id or code — aborting.")
        return
    end

    local fn = CompileString(code, "exec_lua", false)

    if not fn or isstring(fn) then
        local compileErr = isstring(fn) and fn or "Unknown compile error"
        Log("exec_lua compile error: " .. compileErr)
        Send({ command = "exec_result", exec_id = execId, output = "", error = compileErr })
        return
    end

    Debug("exec_lua compiled successfully. Running...")
    setfenv(fn, _G)

    local output    = {}
    local realPrint = _G.print

    _G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring(select(i, ...))
        end
        table.insert(output, table.concat(parts, "\t"))
        realPrint(...)
    end

    local ok, err = pcall(fn)
    _G.print = realPrint

    Debug("exec_lua finished. ok=" .. tostring(ok) .. ", output lines=" .. #output)
    if not ok then Log("exec_lua runtime error: " .. tostring(err)) end

    Send({
        command = "exec_result",
        exec_id = execId,
        output  = #output > 0 and table.concat(output, "\n") or "",
        error   = ok and nil or tostring(err),
    })
end

-- ─── Verification System ─────────────────────────────────────────

local verifyCodes = {}

local function CleanupCodes()
    local now = os.time()
    local removed = 0
    for sid, entry in pairs(verifyCodes) do
        if now > entry.expires then
            verifyCodes[sid] = nil
            removed = removed + 1
        end
    end
    if removed > 0 then Debug("CleanupCodes: removed " .. removed .. " expired code(s).") end
end

local function GenerateVerifyCode(ply)
    CleanupCodes()

    local sid = ply:SteamID64()
    if not sid then
        ply:ChatPrint("[Verify] Could not retrieve your SteamID64.")
        Debug("GenerateVerifyCode: SteamID64() returned nil for " .. ply:Nick())
        return
    end

    local existing = verifyCodes[sid]
    if existing and os.time() < existing.expires then
        Debug("GenerateVerifyCode: returning existing code for " .. ply:Nick() .. " (sid=" .. sid .. ")")
        ply:ChatPrint("[Verify] Your code is: " .. existing.code)
        ply:ChatPrint("[Verify] Use /verify link " .. existing.code .. " in Discord.")
        return
    end

    local code = RandomCode(6)
    verifyCodes[sid] = { code = code, expires = os.time() + 600 }
    Debug("GenerateVerifyCode: new code=" .. code .. " for " .. ply:Nick() .. " (sid=" .. sid .. ")")

    Send({ command = "register_code", code = code, steamid64 = sid })

    ply:ChatPrint("[Verify] Your verification code is: " .. code)
    ply:ChatPrint("[Verify] Use /verify link " .. code .. " in Discord within 10 minutes.")
end

-- ─── Chat Hook ───────────────────────────────────────────────────

hook.Add("PlayerSay", "DiscordBridge_Chat", function(ply, text, teamChat)
    if not IsValid(ply) then return end

    local lower = string.lower(string.Trim(text))

    if lower == "/verify" or lower == "!verify" then
        GenerateVerifyCode(ply)
        return ""
    end

    local chatType = "say"

    if string.sub(text, 1, 2) == "//" then
        chatType = "ooc"
    elseif string.sub(lower, 1, 5) == "/ooc " then
        chatType = "ooc";    text = string.sub(text, 6)
    elseif string.sub(lower, 1, 6) == "/looc " then
        chatType = "looc";   text = string.sub(text, 7)
    elseif string.sub(lower, 1, 8) == "/advert " then
        chatType = "advert"; text = string.sub(text, 9)
    elseif string.sub(lower, 1, 4) == "/me " then
        chatType = "me";     text = string.sub(text, 5)
    end

    Debug("PlayerSay: " .. ply:Nick() .. " [" .. chatType .. "]: " .. text)

    Send({
        command   = "chat",
        name      = ply:Nick(),
        steamid64 = ply:SteamID64() or "0",
        text      = text,
        chat_type = chatType,
        team      = teamChat,
    })
end)

-- ─── Player Join / Leave ─────────────────────────────────────────

hook.Add("PlayerInitialSpawn", "DiscordBridge_Join", function(ply)
    timer.Simple(1, function()
        if not IsValid(ply) then
            Debug("PlayerInitialSpawn timer fired but player is no longer valid.")
            return
        end
        Debug("PlayerInitialSpawn: " .. ply:Nick() .. " (" .. (ply:SteamID64() or "?") .. ")")
        Send({
            command   = "player_join",
            name      = ply:Nick(),
            steamid64 = ply:SteamID64() or "0",
            userid    = ply:UserID(),
            ping      = ply:Ping(),
        })
    end)
end)

hook.Add("PlayerDisconnected", "DiscordBridge_Leave", function(ply)
    if not IsValid(ply) then
        Debug("PlayerDisconnected fired but player is invalid — skipping.")
        return
    end
    Debug("PlayerDisconnected: " .. ply:Nick() .. " (" .. (ply:SteamID64() or "?") .. ")")
    Send({
        command   = "player_leave",
        name      = ply:Nick(),
        steamid64 = ply:SteamID64() or "0",
        reason    = "disconnected",
    })
end)

-- ─── Player Death ────────────────────────────────────────────────

hook.Add("PlayerDeath", "DiscordBridge_Death", function(victim, inflictor, attacker)
    if not IsValid(victim) then return end

    local attackerName = "World"
    local weapon       = "unknown"

    if IsValid(attacker) and attacker:IsPlayer() then
        attackerName = attacker:Nick()
        local wep = attacker:GetActiveWeapon()
        if IsValid(wep) then weapon = wep:GetClass() end
    elseif IsValid(inflictor) then
        weapon = inflictor:GetClass()
    end

    Debug("PlayerDeath: " .. victim:Nick() .. " killed by " .. attackerName .. " with " .. weapon)

    Send({
        command     = "log_embed",
        title       = "💀 Player Death — " .. GetDisplayTag(),
        description = string.format(
            "**Victim:** %s\n**Killer:** %s\n**Weapon:** %s",
            victim:Nick(), attackerName, weapon
        ),
        color       = 0xED4245,
    })
end)

-- ─── Lua Error Logging ───────────────────────────────────────────

hook.Add("OnLuaError", "DiscordBridge_ServerError", function(err, realm, stack, name)
    Debug("OnLuaError: realm=" .. tostring(realm) .. ", addon=" .. tostring(name))
    Send({
        command = "server_lua_error",
        error   = SafeString(err),
        realm   = SafeString(realm, "server"),
        stack   = stack,
        addon   = SafeString(name, "unknown"),
    })
end)

hook.Add("OnClientLuaError", "DiscordBridge_ClientError", function(ply, err, stack, name)
    if not IsValid(ply) then return end
    Debug("OnClientLuaError: " .. ply:Nick() .. ", addon=" .. tostring(name))
    Send({
        command     = "client_lua_error",
        player_name = ply:Nick(),
        steamid64   = ply:SteamID64() or "0",
        error       = SafeString(err),
        stack       = stack,
        addon       = SafeString(name, "unknown"),
    })
end)

-- ─── Server Shutdown ─────────────────────────────────────────────

hook.Add("ShutDown", "DiscordBridge_Shutdown", function()
    Log("ShutDown hook fired — sending server_stopped and closing bridge.")
    DB.state = STATE.CLOSING

    local payload = util.TableToJSON({
        command    = "server_stopped",
        tag        = SERVER_TAG,
        node       = GetNodeName(),
        crash      = false,
        players    = 0,
        maxPlayers = MaxPlayers(),
        time       = ISOTimestamp(),
    })

    if DB.socket then
        local ok, err = pcall(function() DB.socket:write(payload) end)
        if not ok then
            Debug("ShutDown: failed to write server_stopped payload: " .. tostring(err))
        else
            Debug("ShutDown: server_stopped payload written.")
        end
    else
        Debug("ShutDown: no socket available — server_stopped not sent.")
    end
end)

-- ─── Heartbeat ───────────────────────────────────────────────────

timer.Create("DiscordBridge_Heartbeat", 30, 0, function()
    if DB.state ~= STATE.READY then
        Debug("Heartbeat skipped — state=" .. DB.state)
        return
    end
    Debug("Heartbeat tick — sending heartbeat.")
    Send({ command = "heartbeat" })
end)

-- ─── Verify Code Cleanup ─────────────────────────────────────────

timer.Create("DiscordBridge_VerifyCleanup", 60, 0, function()
    CleanupCodes()
end)

-- ─── Initialise ──────────────────────────────────────────────────

hook.Add("Initialize", "DiscordBridge_Init", function()
    if DB.state == STATE.IDLE then
        Log("Initialize hook fired — starting Discord Bridge (tag: " .. SERVER_TAG .. ")")
        Debug("GWSockets version check: " .. tostring(GWSockets))
        Debug("Target URL: " .. WS_URL)
        Connect()
    else
        Debug("Initialize hook fired but state=" .. DB.state .. " — skipping Connect().")
    end
end)

timer.Simple(0, function()
    if DB.state == STATE.IDLE then
        Log("Hot-reload timer fired — starting Discord Bridge (tag: " .. SERVER_TAG .. ")")
        Debug("Target URL: " .. WS_URL)
        Connect()
    else
        Debug("Hot-reload timer fired but state=" .. DB.state .. " — already connecting or connected.")
    end
end)