PLUGIN.name = "Haven Join Gate"
PLUGIN.author = "Haven"
PLUGIN.description = "Holds bulky join-time networking until the client has finished loading, paces the netvar snapshot, and logs join traffic."

-- PlayerInitialSpawn runs while the joining client is still on the loading screen. Reliable
-- net messages sent then are not drained until the client finishes loading, and if they pass
-- 256 KiB the engine kicks the player with "overflowed reliable buffer". Systems that can wait
-- use ix.joinGate.WhenReady(client, fn) instead of firing straight from PlayerInitialSpawn.

ix.joinGate = ix.joinGate or {}

if (CLIENT) then
	local function sendReady()
		net.Start("ixJoinGateReady")
		net.SendToServer()
	end

	hook.Add("InitPostEntity", "ixJoinGateReady", sendReady)

	-- Lua refresh after load: the server ignores duplicates.
	if (IsValid(LocalPlayer())) then
		sendReady()
	end

	return
end

util.AddNetworkString("ixJoinGateReady")

local joinGate = ix.joinGate
local READY_FALLBACK = 180
local SYNC_STEP = 0.1

joinGate.pending = joinGate.pending or {}

function joinGate.IsReady(client)
	return IsValid(client) and client.ixJoinGateReady == true
end

--- Runs fn now if the client has finished loading, otherwise once it does.
function joinGate.WhenReady(client, fn)
	if (!IsValid(client) or !isfunction(fn)) then
		return
	end

	if (joinGate.IsReady(client)) then
		fn()
		return
	end

	local queue = joinGate.pending[client] or {}
	queue[#queue + 1] = fn
	joinGate.pending[client] = queue
end

local function markReady(client)
	if (!IsValid(client) or client.ixJoinGateReady) then
		return
	end

	client.ixJoinGateReady = true
	hook.Run("HavenClientNetReady", client)

	local queue = joinGate.pending[client]
	joinGate.pending[client] = nil

	if (!queue) then
		return
	end

	-- Spread queued work so it does not all land in one tick.
	for i, fn in ipairs(queue) do
		timer.Simple((i - 1) * 0.25, function()
			if (IsValid(client)) then
				local ok, err = pcall(fn)

				if (!ok) then
					ErrorNoHalt("[JoinGate] queued send failed: " .. tostring(err) .. "\n")
				end
			end
		end)
	end
end

net.Receive("ixJoinGateReady", function(_, client)
	markReady(client)
end)

-- Players already connected when this file (re)loads.
for _, client in player.Iterator() do
	if (client.ixJoinGateReady == nil) then
		client.ixJoinGateReady = true
	end
end

hook.Add("PlayerInitialSpawn", "ixJoinGateFallback", function(client)
	client.ixJoinGateReady = nil

	timer.Simple(READY_FALLBACK, function()
		if (IsValid(client) and !client.ixJoinGateReady) then
			markReady(client)
		end
	end)
end)

hook.Add("PlayerDisconnected", "ixJoinGateCleanup", function(client)
	joinGate.pending[client] = nil
end)

-- Paced netvar snapshot ------------------------------------------------------

local function bytesPerStep(client)
	local rate = client:GetInfoNum("rate", 30000)
	local maxRate = GetConVar("sv_maxrate")

	maxRate = maxRate and maxRate:GetInt() or 0

	if (maxRate > 0) then
		rate = math.min(rate, maxRate)
	end

	rate = math.Clamp(rate, 20000, 1048576)

	return math.max(math.floor(rate * 0.5 * SYNC_STEP), 1024)
end

local function snapshotKeys(client)
	local globals, locals, players, others = {}, {}, {}, {}

	for key in pairs(ix.net.globals) do
		globals[#globals + 1] = {0, nil, key}
	end

	for key in pairs(ix.net.locals[client] or {}) do
		locals[#locals + 1] = {1, nil, key}
	end

	for entity, data in pairs(ix.net.list) do
		if (IsValid(entity)) then
			local bucket = entity:IsPlayer() and players or others

			for key in pairs(data) do
				bucket[#bucket + 1] = {2, entity, key}
			end
		end
	end

	local list = {}

	for _, bucket in ipairs({globals, locals, players, others}) do
		for _, entry in ipairs(bucket) do
			list[#list + 1] = entry
		end
	end

	return list
end

-- Values are read at send time, so anything changed or cleared meanwhile is sent current (or skipped).
local function sendEntry(client, entry)
	local kind, entity, key = entry[1], entry[2], entry[3]
	local value

	if (kind == 0) then
		value = ix.net.globals[key]

		if (value == nil) then return 0 end

		net.Start("ixGlobalVarSet")
			net.WriteString(key)
			net.WriteType(value)
	elseif (kind == 1) then
		local data = ix.net.locals[client]
		value = data and data[key]

		if (value == nil) then return 0 end

		net.Start("ixLocalVarSet")
			net.WriteString(key)
			net.WriteType(value)
	else
		if (!IsValid(entity)) then return 0 end

		local data = ix.net.list[entity]
		value = data and data[key]

		if (value == nil) then return 0 end

		net.Start("ixNetVarSet")
			net.WriteUInt(entity:EntIndex(), 16)
			net.WriteString(key)
			net.WriteType(value)
	end

	local bytes = net.BytesWritten()
	net.Send(client)

	return bytes
end

function joinGate.PacedSyncVars(client)
	if (!IsValid(client)) then
		return
	end

	local token = {}
	client.ixJoinGateSyncToken = token

	local list = snapshotKeys(client)
	local index = 1

	local function step()
		if (!IsValid(client) or client.ixJoinGateSyncToken != token) then
			return
		end

		local budget = bytesPerStep(client)
		local sent = 0

		while (index <= #list and (sent == 0 or sent < budget)) do
			sent = sent + sendEntry(client, list[index])
			index = index + 1
		end

		if (index <= #list) then
			timer.Simple(SYNC_STEP, step)
		else
			client.ixJoinGateSyncToken = nil
			hook.Run("HavenNetVarsSynced", client)
		end
	end

	step()
end

-- Helix calls this from GM:PlayerInitialSpawn and dumps every global, local and entity netvar
-- (world items carry their whole data table) in a single tick.
do
	local playerMeta = FindMetaTable("Player")

	function playerMeta:SyncVars()
		local client = self

		joinGate.WhenReady(client, function()
			joinGate.PacedSyncVars(client)
		end)
	end
end

-- Join traffic log -----------------------------------------------------------
-- Records reliable net bytes per message name for each joining player, from PlayerInitialSpawn
-- until 30 s after they report loaded. Printed to the server console and appended to
-- data/haven_joinnet_log.txt when they finish joining or disconnect (e.g. overflow kicks).

local LOG_FILE = "haven_joinnet_log.txt"
local TRACK_AFTER_READY = 30

joinGate.track = joinGate.track or {}

local track = joinGate.track
local currentMessage

-- First file:line seen calling net.Start for each message name (filled while tracking).
local sourceCache = {}

local function trackerFor(client)
	return IsValid(client) and track[client:UserID()]
end

local function account(client, bytes)
	local entry = trackerFor(client)

	if (!entry or !currentMessage) then
		return
	end

	local phase = client.ixJoinGateReady and entry.post or entry.pre
	local row = phase[currentMessage] or {bytes = 0, count = 0}

	row.bytes = row.bytes + bytes
	row.count = row.count + 1
	phase[currentMessage] = row

	if (client.ixJoinGateReady) then
		entry.postTotal = entry.postTotal + bytes
	else
		entry.preTotal = entry.preTotal + bytes
	end
end

local function accountTargets(target, bytes)
	if (isentity(target)) then
		account(target, bytes)
	elseif (istable(target)) then
		for _, client in pairs(target) do
			account(client, bytes)
		end
	elseif (type(target) == "CRecipientFilter") then
		for _, client in ipairs(target:GetPlayers()) do
			account(client, bytes)
		end
	end
end

local function accountAll(bytes, omit)
	for userID, entry in pairs(track) do
		local client = Player(userID)

		if (IsValid(client) and client != omit and !(istable(omit) and table.HasValue(omit, client))) then
			account(client, bytes)
		end
	end
end

if (!joinGate.netWrapped) then
	joinGate.netWrapped = true

	local origStart = net.Start
	local origSend = net.Send
	local origBroadcast = net.Broadcast
	local origSendOmit = net.SendOmit

	function net.Start(name, unreliable)
		currentMessage = (!unreliable and next(track) != nil) and name or nil

		if (currentMessage and !sourceCache[name]) then
			local info = debug.getinfo(2, "Sl")

			sourceCache[name] = info and (info.short_src .. ":" .. tostring(info.currentline)) or "?"
		end

		return origStart(name, unreliable)
	end

	function net.Send(target)
		if (currentMessage) then
			accountTargets(target, net.BytesWritten())
		end

		currentMessage = nil

		return origSend(target)
	end

	function net.Broadcast()
		if (currentMessage) then
			accountAll(net.BytesWritten())
		end

		currentMessage = nil

		return origBroadcast()
	end

	function net.SendOmit(omit)
		if (currentMessage) then
			accountAll(net.BytesWritten(), omit)
		end

		currentMessage = nil

		return origSendOmit(omit)
	end
end

local function formatRows(phase, limit)
	local rows = {}

	for name, row in pairs(phase) do
		rows[#rows + 1] = {name = name, bytes = row.bytes, count = row.count, source = sourceCache[name]}
	end

	table.sort(rows, function(a, b) return a.bytes > b.bytes end)

	local lines = {}

	for i = 1, math.min(limit, #rows) do
		local row = rows[i]
		lines[#lines + 1] = string.format("    %-40s %9.1f KB  x%d  %s", row.name, row.bytes / 1024, row.count, row.source or "")
	end

	return lines
end

local function report(userID, reason)
	local entry = track[userID]

	if (!entry) then
		return
	end

	track[userID] = nil

	local lines = {
		string.format("[JoinNet] %s %s (%s) — %s", os.date("%Y-%m-%d %H:%M:%S"), entry.name, entry.steamID, reason),
		string.format("  Before client finished loading: %.1f KB (overflow limit is 256 KB)", entry.preTotal / 1024),
	}

	table.Add(lines, formatRows(entry.pre, 15))
	lines[#lines + 1] = string.format("  First %d s after loading: %.1f KB", TRACK_AFTER_READY, entry.postTotal / 1024)
	table.Add(lines, formatRows(entry.post, 10))

	local text = table.concat(lines, "\n") .. "\n"

	MsgC(Color(255, 200, 120), text)
	file.Append(LOG_FILE, text .. "\n")
end

hook.Add("PlayerInitialSpawn", "ixJoinGateTrack", function(client)
	track[client:UserID()] = {
		name = client:Nick(),
		steamID = client:SteamID(),
		pre = {},
		post = {},
		preTotal = 0,
		postTotal = 0,
	}
end)

hook.Add("HavenClientNetReady", "ixJoinGateTrack", function(client)
	local userID = client:UserID()

	timer.Simple(TRACK_AFTER_READY, function()
		report(userID, "joined")
	end)
end)

gameevent.Listen("player_disconnect")

hook.Add("player_disconnect", "ixJoinGateTrack", function(data)
	if (data and data.userid and track[data.userid]) then
		report(data.userid, "disconnected: " .. tostring(data.reason or "?"))
	end
end)
