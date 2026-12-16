--[[
	Inter-server teledoor travel helpers (SERVER).
	Hub commands: travel_handoff*, travel_spawn_clear_*, teledoor_network_*.
]]

if (!SERVER) then return end

local PLUGIN = PLUGIN

PLUGIN.pendingArrivals = PLUGIN.pendingArrivals or {}
PLUGIN.pendingTravelRequests = PLUGIN.pendingTravelRequests or {}
PLUGIN.pendingNetworkLookups = PLUGIN.pendingNetworkLookups or {}

local function now()
	return os.time()
end

function PLUGIN:SendHubJSON(tbl)
	if (!istable(tbl)) then return end
	if (self:GetLocalTag() == "") then return end

	-- SendJSON is local to sv_plugin.lua; use the exported bridge when present.
	if (self.QueueHubJSON) then
		self:QueueHubJSON(tbl)
	elseif (ISLBridge and ISLBridge.queue) then
		-- Fallback should not happen once QueueHubJSON is wired.
		ErrorNoHalt("[ISL] QueueHubJSON missing — travel message dropped.\n")
	end
end

-- Same public udp/ip:port the `status` console command reports (via Steam / hostip).
function PLUGIN:DetectPublicEndpoint()
	local listen = tostring(game.GetIPAddress and game.GetIPAddress() or "")
	local host, portStr = string.match(listen, "^([^:]+):(%d+)$")

	-- Steam may not have filled public IP yet; hostip matches what status eventually shows.
	if (!isstring(host) or host == "" or host == "0.0.0.0" or host == "loopback") then
		local hip = GetConVar and GetConVar("hostip")
		if (hip) then
			local n = tonumber(hip:GetInt()) or 0
			if (n > 0) then
				local function byte(b)
					return bit.band(bit.rshift(n, b * 8), 0xFF)
				end
				host = string.format("%d.%d.%d.%d", byte(3), byte(2), byte(1), byte(0))
			end
		end
	end

	local port = tonumber(portStr) or 0
	if (port <= 0) then
		local hp = GetConVar and GetConVar("hostport")
		if (hp) then
			port = tonumber(hp:GetInt()) or 0
		end
	end

	if (!isstring(host) or host == "" or host == "0.0.0.0" or host == "127.0.0.1" or host == "loopback") then
		return "", 0
	end

	if (port <= 0) then
		port = 27015
	end

	return host, port
end

-- Writes THIS node's islConnectHost/Port from DetectPublicEndpoint (boot / refresh).
function PLUGIN:AutoFillConnectEndpoint(bForce)
	if (!bForce and !ix.config.Get("islConnectAuto", true)) then
		return false
	end

	local host, port = self:DetectPublicEndpoint()
	if (host == "" or port <= 0) then
		return false
	end

	local curHost = string.Trim(tostring(ix.config.Get("islConnectHost", "") or ""))
	local curPort = tonumber(ix.config.Get("islConnectPort", 27015)) or 27015
	local changed = false

	if (curHost != host) then
		ix.config.Set("islConnectHost", host)
		changed = true
	end

	if (curPort != port) then
		ix.config.Set("islConnectPort", port)
		changed = true
	end

	if (changed) then
		MsgN(string.format("[ISL] Connect endpoint set to %s:%d (from status/game.GetIPAddress)", host, port))
	end

	return true
end

function PLUGIN:StartConnectEndpointAutoFill()
	timer.Remove("ISLConnectAutoFill")

	-- game.GetIPAddress is often 0.0.0.0 until Steamworks is ready; poll like a delayed status read.
	timer.Create("ISLConnectAutoFill", 5, 24, function()
		if (!ix.config.Get("islConnectAuto", true)) then
			timer.Remove("ISLConnectAutoFill")
			return
		end

		if (self:AutoFillConnectEndpoint(false)) then
			timer.Remove("ISLConnectAutoFill")
			if (self.AnnounceConnectEndpoint) then
				self:AnnounceConnectEndpoint()
			end
		end
	end)

	-- Try once immediately in case status is already valid.
	if (self:AutoFillConnectEndpoint(false) and self.AnnounceConnectEndpoint) then
		self:AnnounceConnectEndpoint()
	end
end

function PLUGIN:GetConnectEndpoint()
	-- Prefer this node's own Helix config (auto-filled on boot, or set manually).
	local host = string.Trim(tostring(ix.config.Get("islConnectHost", "") or ""))
	local port = tonumber(ix.config.Get("islConnectPort", 27015)) or 27015

	if (host == "") then
		local liveHost, livePort = self:DetectPublicEndpoint()
		host = liveHost
		if (livePort > 0) then
			port = livePort
		end
	end

	if (!port or port <= 0) then
		port = 27015
	end

	-- Live join password (sv_password). Empty = public server.
	local password = ""
	local cv = GetConVar and GetConVar("sv_password")
	if (cv) then
		password = tostring(cv:GetString() or "")
	end

	return host, port, password
end

function PLUGIN:AnnounceConnectEndpoint()
	if (self:GetLocalTag() == "") then return end

	-- Keep config fresh when auto is on, then announce what THIS node claims.
	if (ix.config.Get("islConnectAuto", true)) then
		self:AutoFillConnectEndpoint(false)
	end

	local host, port, password = self:GetConnectEndpoint()
	self:SendHubJSON({
		command = "endpoint_announce",
		tag = self:GetLocalTag(),
		connectHost = host,
		connectPort = port,
		connectPassword = password
	})
end

concommand.Add("isl_endpoint", function(client, _, args)
	if (IsValid(client) and !client:IsSuperAdmin()) then return end

	local plugin = ix.plugin.Get("havensinterserverlink")
	if (!plugin) then return end

	local action = string.lower(tostring(args[1] or ""))
	if (action == "refresh" or action == "auto") then
		local ok = plugin:AutoFillConnectEndpoint(true)
		if (ok) then
			plugin:AnnounceConnectEndpoint()
		end
	end

	local host, port, password = plugin:GetConnectEndpoint()
	local liveHost, livePort = plugin:DetectPublicEndpoint()
	local msg = string.format(
		"[ISL] config=%s:%d  status/live=%s:%d  password=%s  auto=%s",
		host != "" and host or "-",
		port,
		liveHost != "" and liveHost or "-",
		livePort,
		password != "" and "set" or "none",
		tostring(ix.config.Get("islConnectAuto", true))
	)

	if (IsValid(client)) then
		client:PrintMessage(HUD_PRINTCONSOLE, msg .. "\n")
	else
		MsgN(msg)
	end
end)

function PLUGIN:StorePendingArrival(payload)
	payload = istable(payload) and payload or {}
	local steamid64 = tostring(payload.steamid64 or "")
	local charID = tonumber(payload.charID) or 0

	if (steamid64 == "" or charID <= 0) then
		return false
	end

	self.pendingArrivals[steamid64] = {
		requestId = tostring(payload.requestId or ""),
		charID = charID,
		doorID = tostring(payload.doorID or ""),
		fromTag = tostring(payload.tag or ""),
		map = tostring(payload.map or ""),
		exits = istable(payload.exits) and payload.exits or {},
		expiresAt = tonumber(payload.expiresAt) or (now() + 180)
	}

	return true
end

function PLUGIN:TakePendingArrival(client)
	if (!IsValid(client)) then return nil end

	local steamid64 = client:SteamID64()
	local pending = self.pendingArrivals[steamid64]
	if (!pending) then return nil end

	if ((pending.expiresAt or 0) < now()) then
		self.pendingArrivals[steamid64] = nil
		return nil
	end

	self.pendingArrivals[steamid64] = nil
	return pending
end

function PLUGIN:GetAutoLoadCharacterID(client, charList)
	if (!IsValid(client) or !istable(charList)) then return end

	local steamid64 = client:SteamID64()
	local pending = self.pendingArrivals[steamid64]

	if (pending) then
		if ((pending.expiresAt or 0) < now()) then
			self.pendingArrivals[steamid64] = nil
			pending = nil
		end
	end

	if (pending) then
		for _, id in ipairs(charList) do
			if (id == pending.charID) then
				self.pendingArrivals[steamid64] = nil
				client.ixISLTravelArrival = pending
				return pending.charID
			end
		end
	end

	-- Fallback: only a real stamped arrival payload (not a lone skip flag) may force auto-load.
	for _, id in ipairs(charList) do
		local character = ix.char.loaded[id]
		if (!character) then continue end

		local arrival = character:GetData("islTravelArrival")
		if (!istable(arrival)) then continue end
		if (tostring(arrival.doorID or "") == "" and !(istable(arrival.exits) and #arrival.exits > 0)) then
			continue
		end

		client.ixISLTravelArrival = arrival
		return id
	end
end

local function pickClearExit(exits, client)
	exits = istable(exits) and exits or {}
	local teledoor = ix.plugin.Get("havensteledoors")

	for index, exit in ipairs(exits) do
		local pos = Vector(tonumber(exit.x) or 0, tonumber(exit.y) or 0, tonumber(exit.z) or 0)
		local blocked = false

		if (teledoor and teledoor.IsExitPosBlocked) then
			blocked = teledoor:IsExitPosBlocked(client, pos) != nil
		else
			for _, ply in player.Iterator() do
				if (IsValid(ply) and ply != client and ply:Alive() and ply:GetPos():Distance(pos) < 48) then
					blocked = true
					break
				end
			end
		end

		if (!blocked) then
			return index, exit, false
		end
	end

	return 0, nil, true
end

function PLUGIN:ApplyTravelArrivalPlacement(client, character)
	local pending = client.ixISLTravelArrival
	client.ixISLTravelArrival = nil

	if (!IsValid(client) or !character or !istable(pending)) then
		return false
	end

	local exits = pending.exits or {}
	local arrival = character:GetData("islTravelArrival")

	if (istable(arrival) and istable(arrival.exits) and #arrival.exits > 0) then
		exits = arrival.exits
	end

	local index, exit = pickClearExit(exits, client)
	if (!exit and exits[1]) then
		exit = exits[1]
		index = 1
	end

	if (!exit) then
		character:SetData("islTravelArrival", nil, true)
		character:SetData("pos", nil, true)
		character:SetData("posValid", nil, true)
		return false
	end

	local pos = Vector(tonumber(exit.x) or 0, tonumber(exit.y) or 0, tonumber(exit.z) or 0)
	local ang = Angle(tonumber(exit.pitch) or 0, tonumber(exit.yaw) or 0, tonumber(exit.roll) or 0)

	client:SetPos(pos)
	client:SetEyeAngles(ang)

	-- Prevent Helix/schema spawn-saver from yanking them back to the previous node coords.
	character:SetData("pos", {pos, ang, game.GetMap()}, true)
	character:SetData("posValid", true, true)
	character:SetData("islTravelArrival", nil, true)
	character:SetData("islSkipLastPos", true, true)

	local localTag = self:GetLocalLocationKey()
	if (localTag != "") then
		self:SetCharacterLocationKey(character, localTag, true)
	end

	client.ixISLArrivalExitIndex = index
	return true
end

-- -------------------------
-- Hub message handlers
-- -------------------------

function PLUGIN:HandleTravelHandoff(data)
	local tag = self:NormalizeTag(data.tag)
	if (!self:ShouldAcceptTravelSourceTag(tag)) then return end

	self:StorePendingArrival(data)

	local host, port, password = self:GetConnectEndpoint()
	self:SendHubJSON({
		command = "travel_handoff_ack",
		tag = self:GetLocalTag(),
		requestId = tostring(data.requestId or ""),
		replyTag = tag,
		steamid64 = tostring(data.steamid64 or ""),
		charID = tostring(data.charID or ""),
		connectHost = host,
		connectPort = port,
		connectPassword = password,
		chosenExitIndex = 0,
		exits = istable(data.exits) and data.exits or {}
	})

	-- Also refresh SERV-C's cached endpoint for this tag (includes join password).
	self:AnnounceConnectEndpoint()
end

function PLUGIN:HandleTravelHandoffReply(data)
	local requestId = tostring(data.requestId or "")
	local pending = self.pendingTravelRequests[requestId]
	if (!pending) then return end

	self.pendingTravelRequests[requestId] = nil
	data = istable(data) and data or {}
	data.ok = data.command != "travel_handoff_nack"

	if (isfunction(pending.callback)) then
		pending.callback(data)
	end
end

function PLUGIN:HandleTravelSpawnClearCheck(data)
	local tag = self:NormalizeTag(data.tag)
	if (!self:ShouldAcceptTravelSourceTag(tag)) then return end

	local doorID = tostring(data.doorID or "")
	local password = tostring(data.password or "")
	local teledoor = ix.plugin.Get("havensteledoors")
	local exits = istable(data.exits) and data.exits or {}

	if (teledoor and doorID != "") then
		local ent = teledoor.FindByTeleId and teledoor:FindByTeleId(doorID)
		if (!IsValid(ent) or ent:GetTDHidden() or !ent:GetTDAccessible()) then
			self:SendHubJSON({
				command = "travel_spawn_clear_result",
				tag = self:GetLocalTag(),
				requestId = tostring(data.requestId or ""),
				replyTag = tag,
				doorID = doorID,
				clear = false,
				reason = "unavailable",
				exits = {}
			})
			return
		end

		local needPwd = isstring(ent.TelePassword) and ent.TelePassword != ""
		if (needPwd and ent.TelePassword != password) then
			self:SendHubJSON({
				command = "travel_spawn_clear_result",
				tag = self:GetLocalTag(),
				requestId = tostring(data.requestId or ""),
				replyTag = tag,
				doorID = doorID,
				clear = false,
				reason = "bad_password",
				exits = {}
			})
			return
		end

		if (#exits == 0 and teledoor.BuildRemoteExitList) then
			exits = teledoor:BuildRemoteExitList(doorID)
		end
	elseif (#exits == 0 and teledoor and teledoor.BuildRemoteExitList) then
		exits = teledoor:BuildRemoteExitList(doorID)
	end

	local freeIndex, freeExit, allBlocked = pickClearExit(exits, NULL)
	local clear = !allBlocked and freeExit != nil

	self:SendHubJSON({
		command = "travel_spawn_clear_result",
		tag = self:GetLocalTag(),
		requestId = tostring(data.requestId or ""),
		replyTag = tag,
		doorID = doorID,
		clear = clear,
		reason = clear and "" or "blocked",
		freeExitIndex = freeIndex,
		blockedCount = clear and 0 or #exits,
		totalExits = #exits,
		exits = exits
	})
end

function PLUGIN:HandleTravelSpawnClearResult(data)
	local requestId = tostring(data.requestId or "")
	local pending = self.pendingTravelRequests[requestId]
	if (!pending or pending.kind != "clear") then return end

	self.pendingTravelRequests[requestId] = nil

	if (isfunction(pending.callback)) then
		pending.callback(data)
	end
end

function PLUGIN:HandleTeleDoorNetworkQuery(data)
	local tag = self:NormalizeTag(data.tag)
	if (!self:ShouldAcceptRemoteTag(tag)) then return end

	local teledoor = ix.plugin.Get("havensteledoors")
	local doors = {}

	if (teledoor and teledoor.BuildNetworkDirectoryForISL) then
		doors = teledoor:BuildNetworkDirectoryForISL(tostring(data.network or ""), tostring(data.excludeDoorID or ""))
	end

	local host, port, password = self:GetConnectEndpoint()
	-- Host/port are safe on directory doors; join password stays hub-private via endpoint fields only.
	self:SendHubJSON({
		command = "teledoor_network_reply",
		tag = self:GetLocalTag(),
		requestId = tostring(data.requestId or ""),
		connectHost = host,
		connectPort = port,
		connectPassword = password,
		doors = doors
	})
end

function PLUGIN:HandleTeleDoorNetworkResult(data)
	local requestId = tostring(data.requestId or "")
	local pending = self.pendingNetworkLookups[requestId]
	if (!pending) then return end

	self.pendingNetworkLookups[requestId] = nil

	if (isfunction(pending.callback)) then
		pending.callback(data)
	end
end

function PLUGIN:BeginTravelSpawnClearCheck(targetTag, doorID, exits, callback, password)
	local requestId = self:GetLocalTag() .. "_clear_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))

	self.pendingTravelRequests[requestId] = {
		kind = "clear",
		callback = callback,
		expires = now() + 5
	}

	self:SendHubJSON({
		command = "travel_spawn_clear_check",
		tag = self:GetLocalTag(),
		requestId = requestId,
		targetTag = self:NormalizeTag(targetTag),
		doorID = tostring(doorID or ""),
		password = tostring(password or ""),
		exits = istable(exits) and exits or {}
	})

	timer.Create("ISLTravelClear_" .. requestId, 3, 1, function()
		local pending = self.pendingTravelRequests[requestId]
		if (!pending) then return end
		self.pendingTravelRequests[requestId] = nil
		if (isfunction(pending.callback)) then
			pending.callback({clear = false, reason = "timeout", exits = {}})
		end
	end)

	return requestId
end

function PLUGIN:BeginTravelHandoff(payload, callback)
	payload = istable(payload) and payload or {}
	local requestId = tostring(payload.requestId or (self:GetLocalTag() .. "_hand_" .. os.time() .. "_" .. math.random(1000, 9999)))

	self.pendingTravelRequests[requestId] = {
		kind = "handoff",
		callback = callback,
		expires = now() + 8
	}

	payload.command = "travel_handoff"
	payload.tag = self:GetLocalTag()
	payload.requestId = requestId
	payload.expiresAt = now() + 180

	self:SendHubJSON(payload)

	timer.Create("ISLTravelHand_" .. requestId, 5, 1, function()
		local pending = self.pendingTravelRequests[requestId]
		if (!pending) then return end
		self.pendingTravelRequests[requestId] = nil
		if (isfunction(pending.callback)) then
			pending.callback({ok = false, reason = "timeout"})
		end
	end)

	return requestId
end

function PLUGIN:BeginTeleDoorNetworkLookup(network, excludeDoorID, callback)
	local requestId = self:GetLocalTag() .. "_net_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))

	self.pendingNetworkLookups[requestId] = {
		callback = callback,
		expires = now() + 5
	}

	self:SendHubJSON({
		command = "teledoor_network_lookup",
		tag = self:GetLocalTag(),
		requestId = requestId,
		network = tostring(network or ""),
		excludeDoorID = tostring(excludeDoorID or "")
	})

	timer.Create("ISLTeleNet_" .. requestId, 3, 1, function()
		local pending = self.pendingNetworkLookups[requestId]
		if (!pending) then return end
		self.pendingNetworkLookups[requestId] = nil
		if (isfunction(pending.callback)) then
			pending.callback({ok = true, doors = {}, reason = "timeout"})
		end
	end)

	return requestId
end

function PLUGIN:TellClientConnect(client, host, port, password)
	if (!IsValid(client) or !isstring(host) or host == "") then
		return false
	end

	port = tonumber(port) or 0
	if (port <= 0) then
		return false
	end

	local address = host .. ":" .. tostring(port)
	password = tostring(password or "")

	net.Start("ixISLTravelConnect")
		net.WriteString(address)
		net.WriteString(password)
	net.Send(client)

	return true
end

util.AddNetworkString("ixISLTravelConnect")

-- While an inter-server travel save is in flight, do not let Spawn Saver write this node's coords.
hook.Add("CharacterPreSave", "ixISLTravelPosGuard", function(character)
	if (!character) then return end

	local block = character.ixISLBlockPosSave == true
		or character:GetData("islSkipLastPos") == true
		or istable(character:GetData("islTravelArrival"))

	if (block) then
		character:SetData("pos", nil, true)
		character:SetData("posValid", nil, true)
	end
end, HOOK_LOW)
