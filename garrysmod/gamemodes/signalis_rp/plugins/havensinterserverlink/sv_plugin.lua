--[[
	Inter-server hub client.
	Requires gwsockets (same module as the Discord plugin).
	Connects to the SAME WebSocket as Discord (systems/gmod.js on SERV-C).
	Restarting the Discord bot will also drop this link until the bot is back;
	messages queue on the game node in the meantime.
]]

local PLUGIN = PLUGIN

pcall(require, "gwsockets")

local hasSockets = istable(GWSockets) and isfunction(GWSockets.createWebSocket)

if (!hasSockets) then
	ErrorNoHalt("[ISL] GWSockets module not found. Install from https://github.com/FredyH/GWSockets\n")
end

-- Must match plugins/discord/sv_plugin.lua (same SERV-C GMod WebSocket).
local WS_URL = ""
local WS_SECRET = ""
local RECONNECT_SEC = 8
local PING_SEC = 20
local MAX_QUEUE = 64

local STATE = {
	IDLE = "IDLE",
	CONNECTING = "CONNECTING",
	AUTHING = "AUTHING",
	READY = "READY",
	RECONNECTING = "RECONNECTING"
}

local RECONNECT_TIMER = "ISLBridge_Reconnect"
local PING_TIMER = "ISLBridge_Ping"
local PRESENCE_TIMER = "ISLBridge_Presence"

if (!ISLBridge) then
	ISLBridge = {
		state = STATE.IDLE,
		socket = nil,
		generation = 0,
		queue = {},
		pendingPMs = {},
		pmSeq = 0
	}
else
	if (ISLBridge.socket) then
		pcall(function()
			ISLBridge.socket:close()
		end)
		ISLBridge.socket = nil
	end

	ISLBridge.generation = (ISLBridge.generation or 0) + 1
	ISLBridge.state = STATE.IDLE
	ISLBridge.pendingPMs = ISLBridge.pendingPMs or {}
	ISLBridge.pmSeq = ISLBridge.pmSeq or 0
end

local DB = ISLBridge

local function Log(msg)
	print("[ISL] " .. tostring(msg))
end

local function Truncate(text)
	return PLUGIN:TruncateText(text)
end

-- Helix file + live log stream. Remote ISL chat never goes through PlayerSay, so it would not be logged otherwise.
local function LogISL(message)
	if (!isstring(message) or message == "") then
		return
	end

	if (ix.log and ix.log.AddRaw) then
		ix.log.AddRaw(message)
	else
		print("[LOG] " .. message)
	end
end

local function FormatRemoteSpeaker(payload)
	local charName = tostring(payload.charName or payload.steamName or payload.text or "Unknown")
	local steamName = tostring(payload.steamName or charName)
	local steamid64 = tostring(payload.steamid64 or "")

	if (steamid64 != "" and steamName != "" and steamName != charName) then
		return charName .. " (" .. steamName .. ", " .. steamid64 .. ")"
	elseif (steamid64 != "") then
		return charName .. " (" .. steamid64 .. ")"
	elseif (steamName != "" and steamName != charName) then
		return charName .. " (" .. steamName .. ")"
	end

	return charName
end

local Connect

local function FailPendingPMs(notify)
	for requestId, pending in pairs(DB.pendingPMs or {}) do
		if (pending.timerId) then
			timer.Remove(pending.timerId)
		end

		if (notify and IsValid(pending.client)) then
			pending.client:NotifyLocalized("plyNoExist")
		end
	end

	DB.pendingPMs = {}
end

local function TearDown()
	timer.Remove(PING_TIMER)
	timer.Remove(PRESENCE_TIMER)

	if (DB.socket) then
		pcall(function()
			DB.socket:close()
		end)
		DB.socket = nil
	end

	DB.generation = DB.generation + 1
	DB.state = STATE.IDLE
	FailPendingPMs(true)
end

local function ScheduleReconnect()
	DB.state = STATE.RECONNECTING
	timer.Create(RECONNECT_TIMER, RECONNECT_SEC, 1, function()
		if (DB.state == STATE.RECONNECTING) then
			DB.state = STATE.IDLE
			Connect()
		end
	end)
end

local function SendJSONNow(tbl)
	local json = util.TableToJSON(tbl)

	if (!json or json == "" or DB.state != STATE.READY or !DB.socket) then
		return false
	end

	local ok = pcall(function()
		DB.socket:write(json)
	end)

	return ok
end

local function SendJSON(tbl)
	local json = util.TableToJSON(tbl)

	if (!json or json == "") then
		return
	end

	if (DB.state == STATE.READY and DB.socket) then
		pcall(function()
			DB.socket:write(json)
		end)
		return
	end

	if (#DB.queue >= MAX_QUEUE) then
		table.remove(DB.queue, 1)
	end

	DB.queue[#DB.queue + 1] = json
end

--- Exported for teledoor / locationKey travel helpers.
function PLUGIN:QueueHubJSON(tbl)
	SendJSON(tbl)
end

local function FlushQueue()
	if (DB.state != STATE.READY or !DB.socket) then
		return
	end

	for _, json in ipairs(DB.queue) do
		pcall(function()
			DB.socket:write(json)
		end)
	end

	DB.queue = {}
end

local function BroadcastChat(chatType, text, data)
	net.Start("ixChatMessage")
		net.WriteEntity(NULL)
		net.WriteString(chatType)
		net.WriteString(text)
		net.WriteBool(false)
		net.WriteTable(data or {})
	net.Broadcast()
end

local function SendChatTo(receivers, chatType, text, data)
	if (!istable(receivers) or #receivers == 0) then
		return
	end

	net.Start("ixChatMessage")
		net.WriteEntity(NULL)
		net.WriteString(chatType)
		net.WriteString(text)
		net.WriteBool(false)
		net.WriteTable(data or {})
	net.Send(receivers)
end

local TELEPATHY_ANON_LABELS = {
	"someone",
	"a voice",
	"someone or something unknown"
}

local function ReplyLookup(requestId, found, target)
	local payload = {
		command = found and "pm_lookup_hit" or "pm_lookup_miss",
		requestId = tostring(requestId or "")
	}

	if (found and IsValid(target)) then
		local color = team.GetColor(target:Team()) or color_white
		local voiceMail = target:GetData("vm")

		payload.targetSteamID64 = target:SteamID64()
		payload.targetCharName = target:Name()
		payload.targetSteamName = target:SteamName()
		payload.targetFaction = PLUGIN:GetPlayerFactionUniqueID(target)
		payload.targetColorR = color.r
		payload.targetColorG = color.g
		payload.targetColorB = color.b

		if (isstring(voiceMail) and voiceMail:find("%S")) then
			payload.voicemail = string.Trim(voiceMail):utf8sub(1, 240)
		end
	end

	SendJSONNow(payload)
end

local function HandlePMLookup(payload)
	local requestId = tostring(payload.requestId or "")
	local tag = PLUGIN:NormalizeTag(payload.tag)

	if (requestId == "") then
		return
	end

	if (!ix.config.Get("islInterServerPM", true) or !PLUGIN:ShouldAcceptRemoteTag(tag)) then
		ReplyLookup(requestId, false)
		return
	end

	local query = string.Trim(tostring(payload.query or ""))

	if (query == "") then
		ReplyLookup(requestId, false)
		return
	end

	local target = ix.util.FindPlayer(query)

	ReplyLookup(requestId, IsValid(target), target)
end

local function HandlePMDeliver(payload)
	local tag = PLUGIN:NormalizeTag(payload.tag)

	if (!ix.config.Get("islInterServerPM", true) or !PLUGIN:ShouldAcceptRemoteTag(tag)) then
		return
	end

	local target = player.GetBySteamID64(tostring(payload.targetSteamID64 or ""))

	if (!IsValid(target)) then
		return
	end

	local text = Truncate(payload.text)

	if (text == "") then
		return
	end

	local senderSteam = tostring(payload.steamid64 or "")

	target.ixLastPM = nil
	target.ixLastPMRemote = {
		steamid64 = senderSteam,
		charName = tostring(payload.charName or "Unknown"),
		steamName = tostring(payload.steamName or ""),
		tag = tag
	}

	ix.chat.Send(NULL, "pm", text, false, {target}, {
		target = target,
		charName = tostring(payload.charName or "Unknown"),
		steamName = tostring(payload.steamName or ""),
		faction = tostring(payload.faction or ""),
		colorR = tonumber(payload.colorR) or 255,
		colorG = tonumber(payload.colorG) or 255,
		colorB = tonumber(payload.colorB) or 255,
		tag = tag,
		islRemote = true
	})

	LogISL(string.format("[PM %s] %s -> %s: %s", tag, FormatRemoteSpeaker(payload), target:Name(), text))
end

local function FinishPendingPM(requestId)
	local pending = DB.pendingPMs[requestId]

	if (!pending) then
		return
	end

	if (pending.timerId) then
		timer.Remove(pending.timerId)
	end

	DB.pendingPMs[requestId] = nil
	return pending
end

local function HandlePMResult(payload)
	local requestId = tostring(payload.requestId or "")
	local pending = FinishPendingPM(requestId)

	if (!pending or !IsValid(pending.client)) then
		return
	end

	local client = pending.client

	if (isstring(payload.voicemail) and payload.voicemail:find("%S")) then
		local name = tostring(payload.targetCharName or "Unknown")
		client:Notify(name .. ": " .. payload.voicemail)
		return
	end

	if (payload.ok != true and payload.ok != "true" and payload.ok != 1) then
		client:NotifyLocalized("plyNoExist")
		return
	end

	local text = pending.text
	local targetName = tostring(payload.targetCharName or "Unknown")
	local targetSteam = tostring(payload.targetSteamID64 or "")

	client.ixLastPM = nil
	client.ixLastPMRemote = {
		steamid64 = targetSteam,
		charName = targetName,
		steamName = tostring(payload.targetSteamName or ""),
		tag = PLUGIN:NormalizeTag(payload.foundTag)
	}

	ix.chat.Send(client, "pm", text, false, {client}, {
		targetName = targetName,
		targetFaction = tostring(payload.targetFaction or ""),
		targetColorR = tonumber(payload.targetColorR) or 255,
		targetColorG = tonumber(payload.targetColorG) or 255,
		targetColorB = tonumber(payload.targetColorB) or 255,
		tag = PLUGIN:NormalizeTag(payload.foundTag),
		islRemote = true
	})
end

local function ReplyTPMLookup(requestId, found, target)
	local payload = {
		command = found and "tpm_lookup_hit" or "tpm_lookup_miss",
		requestId = tostring(requestId or "")
	}

	if (found and IsValid(target)) then
		payload.targetSteamID64 = target:SteamID64()
		payload.targetCharName = target:Name()
		payload.targetSteamName = target:SteamName()
	end

	SendJSONNow(payload)
end

local function HandleTPMLookup(payload)
	local requestId = tostring(payload.requestId or "")
	local tag = PLUGIN:NormalizeTag(payload.tag)

	if (requestId == "") then
		return
	end

	if (!ix.config.Get("islInterServerTelepathy", true) or !PLUGIN:ShouldAcceptRemoteTag(tag)) then
		ReplyTPMLookup(requestId, false)
		return
	end

	local query = string.Trim(tostring(payload.query or ""))

	if (query == "") then
		ReplyTPMLookup(requestId, false)
		return
	end

	local target = ix.util.FindPlayer(query)

	ReplyTPMLookup(requestId, IsValid(target), target)
end

local function HandleTPMDeliver(payload)
	local tag = PLUGIN:NormalizeTag(payload.tag)

	if (!ix.config.Get("islInterServerTelepathy", true) or !PLUGIN:ShouldAcceptRemoteTag(tag)) then
		return
	end

	local target = player.GetBySteamID64(tostring(payload.targetSteamID64 or ""))

	if (!IsValid(target) or !target:GetCharacter()) then
		return
	end

	local text = Truncate(payload.text)

	if (text == "") then
		return
	end

	local chatType = tostring(payload.chatType or "tpm")
	local data = {
		tag = tag,
		chatType = chatType,
		charName = tostring(payload.charName or "Unknown"),
		steamName = tostring(payload.steamName or ""),
		targetName = target:Name(),
		anonLabel = tostring(payload.anonLabel or ""),
		islRemote = true
	}

	SendChatTo({target}, "isl_telepathy", text, data)
	LogISL(string.format("[TPM %s] (%s) %s -> %s: %s", tag, chatType, FormatRemoteSpeaker(payload), target:Name(), text))
end

local function HandleTPMResult(payload)
	local requestId = tostring(payload.requestId or "")
	local pending = FinishPendingPM(requestId)

	if (!pending or !IsValid(pending.client)) then
		return
	end

	local client = pending.client

	if (payload.ok != true and payload.ok != "true" and payload.ok != 1) then
		client:NotifyLocalized("plyNoExist")
		return
	end

	local chatType = pending.chatType or "tpm"
	local targetName = tostring(payload.targetCharName or "Unknown")

	ix.chat.Send(client, chatType, pending.text, false, {client}, {
		targetName = targetName,
		charName = client:Name(),
		anonLabel = pending.anonLabel,
		islRemote = true
	})
end

local function HandleRemote(payload)
	local cmd = payload.command
	local tag = PLUGIN:NormalizeTag(payload.tag)

	if (!PLUGIN:ShouldAcceptRemoteTag(tag)) then
		return
	end

	if (cmd == "ooc") then
		if (!ix.config.Get("allowGlobalOOC") or !ix.config.Get("islInterServerOOC", true)) then
			return
		end

		local text = Truncate(payload.text)

		BroadcastChat("isl_ooc", text, {
			tag = tag,
			charName = tostring(payload.charName or "Unknown"),
			steamName = tostring(payload.steamName or payload.charName or "Unknown"),
			faction = tostring(payload.faction or ""),
			colorR = tonumber(payload.colorR) or 255,
			colorG = tonumber(payload.colorG) or 255,
			colorB = tonumber(payload.colorB) or 255,
			usergroup = tostring(payload.usergroup or ""),
			inheritFrom = tostring(payload.inheritFrom or ""),
			inheritChain = tostring(payload.inheritChain or ""),
			isSuperAdmin = payload.isSuperAdmin == true or payload.isSuperAdmin == "true" or payload.isSuperAdmin == 1,
			isAdmin = payload.isAdmin == true or payload.isAdmin == "true" or payload.isAdmin == 1
		})

		LogISL(string.format("[OOC %s] %s: %s", tag, FormatRemoteSpeaker(payload), text))
		return
	end

	if (cmd == "globalevent") then
		if (!ix.config.Get("islInterServerEvents", true)) then
			return
		end

		local text = Truncate(payload.text)

		BroadcastChat("isl_se", text, {
			tag = tag
		})

		LogISL(string.format("[SE %s] %s", tag, text))
		return
	end

	if (cmd == "radio") then
		if (!ix.config.Get("islInterServerRadio", true)) then
			return
		end

		local radioPlug = ix.plugin.Get("radio_extended")
		local text = Truncate(payload.text)

		if (radioPlug and radioPlug.DeliverRemoteRadio) then
			payload.text = text
			radioPlug:DeliverRemoteRadio(payload)
		end

		local freq = tostring(payload.freq or "")
		local who = FormatRemoteSpeaker(payload)

		if (freq != "") then
			LogISL(string.format("[RADIO %s] %s (%s): %s", tag, who, freq, text))
		else
			LogISL(string.format("[RADIO %s] %s: %s", tag, who, text))
		end
		return
	end

	if (cmd == "connect" or cmd == "disconnect") then
		if (!ix.config.Get("islInterServerConnect", true)) then
			return
		end

		local name = Truncate(payload.text)

		BroadcastChat(cmd == "connect" and "isl_connect" or "isl_disconnect", name, {
			tag = tag,
			steamName = tostring(payload.steamName or payload.text or "")
		})

		local who = FormatRemoteSpeaker({
			charName = name,
			steamName = payload.steamName or name,
			steamid64 = payload.steamid64
		})

		if (cmd == "connect") then
			LogISL(string.format("[%s] %s has connected.", tag, who))
		else
			LogISL(string.format("[%s] %s has disconnected.", tag, who))
		end

		return
	end

	-- Legacy area-telepathy relay. Intentionally ignored: only /tpm* may cross servers.
	if (cmd == "telepathy") then
		return
	end
end

local function OnMessage(json)
	if (!json or json == "") then
		return
	end

	local data = util.JSONToTable(json)

	if (!istable(data) or !data.command) then
		return
	end

	local cmd = data.command

	if (cmd == "auth_ack") then
		if (DB.state == STATE.AUTHING) then
			DB.state = STATE.READY
			Log("Authenticated with hub as " .. PLUGIN:GetLocalTag())
			FlushQueue()
			timer.Create(PING_TIMER, PING_SEC, 0, function()
				if (DB.state == STATE.READY) then
					SendJSON({command = "ping"})
				end
			end)
			timer.Create(PRESENCE_TIMER, 60, 0, function()
				if (DB.state == STATE.READY) then
					PLUGIN:SendPresenceSync()
				end
			end)
			PLUGIN:SendPresenceSync()
			if (PLUGIN.StartConnectEndpointAutoFill) then
				PLUGIN:StartConnectEndpointAutoFill()
			elseif (PLUGIN.AnnounceConnectEndpoint) then
				PLUGIN:AnnounceConnectEndpoint()
			end
			-- Pull other nodes' rosters for the inter-server scoreboard.
			PLUGIN:RequestHubRosterSnapshot()
		end
		return
	end

	if (cmd == "pong") then
		return
	end

	if (cmd == "roster_snapshot" or string.sub(cmd, 1, 9) == "presence_") then
		if (PLUGIN.HandlePresenceMessage) then
			PLUGIN:HandlePresenceMessage(data)
		end

		return
	end

	if (cmd == "pm_lookup") then
		HandlePMLookup(data)
		return
	end

	if (cmd == "pm_deliver") then
		HandlePMDeliver(data)
		return
	end

	if (cmd == "pm_result") then
		HandlePMResult(data)
		return
	end

	if (cmd == "tpm_lookup") then
		HandleTPMLookup(data)
		return
	end

	if (cmd == "tpm_deliver") then
		HandleTPMDeliver(data)
		return
	end

	if (cmd == "tpm_result") then
		HandleTPMResult(data)
		return
	end

	if (cmd == "itemforge_resync") then
		if (!ix.config.Get("islInterServerItemForge", true)) then
			return
		end

		-- Never let sqlite/sv.db nodes pull or overwrite from a shared MySQL catalog.
		if (!ix.itemforge or !ix.itemforge.CanUseInterServerLibrarySync or !ix.itemforge.CanUseInterServerLibrarySync()) then
			Log("Ignoring itemforge_resync — this node is not on mysqloo.")
			return
		end

		local tag = PLUGIN:NormalizeTag(data.tag)

		if (!PLUGIN:ShouldAcceptRemoteTag(tag)) then
			return
		end

		ix.itemforge.ApplyRemoteLibraryResync({
			reason = tostring(data.reason or "save"),
			uniqueID = tostring(data.uniqueID or ""),
			keys = istable(data.keys) and data.keys or {"templates"},
			fromTag = tag
		})

		return
	end

	if (cmd == "travel_handoff") then
		if (PLUGIN.HandleTravelHandoff) then
			PLUGIN:HandleTravelHandoff(data)
		end
		return
	end

	if (cmd == "travel_handoff_ack" or cmd == "travel_handoff_nack") then
		if (PLUGIN.HandleTravelHandoffReply) then
			PLUGIN:HandleTravelHandoffReply(data)
		end
		return
	end

	if (cmd == "travel_spawn_clear_check") then
		if (PLUGIN.HandleTravelSpawnClearCheck) then
			PLUGIN:HandleTravelSpawnClearCheck(data)
		end
		return
	end

	if (cmd == "travel_spawn_clear_result") then
		if (PLUGIN.HandleTravelSpawnClearResult) then
			PLUGIN:HandleTravelSpawnClearResult(data)
		end
		return
	end

	if (cmd == "teledoor_network_query") then
		if (PLUGIN.HandleTeleDoorNetworkQuery) then
			PLUGIN:HandleTeleDoorNetworkQuery(data)
		end
		return
	end

	if (cmd == "teledoor_network_result") then
		if (PLUGIN.HandleTeleDoorNetworkResult) then
			PLUGIN:HandleTeleDoorNetworkResult(data)
		end
		return
	end

	if (cmd == "ooc" or cmd == "globalevent" or cmd == "radio" or cmd == "connect" or cmd == "disconnect" or cmd == "telepathy") then
		HandleRemote(data)
	end
end

--- Origin forge node: tell peers to reload shared ix_itemforge_kv after writes settle.
function PLUGIN:NotifyItemForgeResync(info)
	if (!ix.config.Get("islInterServerItemForge", true)) then
		return
	end

	-- Absolute refuse: sqlite/sv.db must never advertise forge library changes over ISL.
	if (!ix.itemforge or !ix.itemforge.CanUseInterServerLibrarySync or !ix.itemforge.CanUseInterServerLibrarySync()) then
		return
	end

	if (PLUGIN:GetLocalTag() == "") then
		return
	end

	info = istable(info) and info or {}

	SendJSON({
		command = "itemforge_resync",
		tag = PLUGIN:GetLocalTag(),
		reason = tostring(info.reason or "save"),
		uniqueID = tostring(info.uniqueID or ""),
		keys = istable(info.keys) and info.keys or {"templates"}
	})
end

Connect = function()
	if (!hasSockets) then
		return
	end

	if (DB.state != STATE.IDLE) then
		return
	end

	local tag = PLUGIN:GetLocalTag()

	if (tag == "") then
		Log("islServerTag is empty — set it in Helix config (e.g. BSIG-N1) then the hub will connect.")
		return
	end

	timer.Remove(RECONNECT_TIMER)
	DB.state = STATE.CONNECTING
	DB.generation = DB.generation + 1

	local myGen = DB.generation
	local ws
	local ok, err = pcall(function()
		ws = GWSockets.createWebSocket(WS_URL)
	end)

	if (!ok or !ws) then
		Log("Failed to create WebSocket: " .. tostring(err))
		DB.state = STATE.IDLE
		ScheduleReconnect()
		return
	end

	DB.socket = ws

	function ws:onConnected()
		if (DB.generation != myGen) then
			return
		end

		DB.state = STATE.AUTHING
		pcall(function()
			DB.socket:write(util.TableToJSON({
				command = "auth",
				secret = WS_SECRET,
				tag = PLUGIN:GetLocalTag()
			}))
		end)
	end

	function ws:onDisconnected()
		if (DB.generation != myGen) then
			return
		end

		Log("Disconnected from hub. Reconnecting in " .. RECONNECT_SEC .. "s.")
		TearDown()
		ScheduleReconnect()
	end

	function ws:onError(sockErr)
		if (DB.generation != myGen) then
			return
		end

		Log("WebSocket error: " .. tostring(sockErr))
		TearDown()
		ScheduleReconnect()
	end

	function ws:onMessage(msg)
		if (DB.generation != myGen) then
			return
		end

		OnMessage(msg)
	end

	local openOk, openErr = pcall(function()
		ws:open()
	end)

	if (!openOk) then
		Log("ws:open failed: " .. tostring(openErr))
		DB.state = STATE.IDLE
		ScheduleReconnect()
	end
end

function PLUGIN:ReconnectHub()
	TearDown()
	timer.Remove(RECONNECT_TIMER)
	timer.Simple(0.1, function()
		Connect()
	end)
end

function PLUGIN:SendGlobalEvent(client, text)
	if (!ix.config.Get("islInterServerEvents", true)) then
		if (IsValid(client)) then
			client:Notify("Inter-server events are disabled on this server.")
		end
		return
	end

	text = Truncate(text)

	if (text == "") then
		return
	end

	BroadcastChat("isl_se", text, {
		tag = PLUGIN:GetLocalTag()
	})

	SendJSON({
		command = "globalevent",
		tag = PLUGIN:GetLocalTag(),
		text = text,
		steamid64 = IsValid(client) and client:SteamID64() or "",
		charName = IsValid(client) and client:Name() or ""
	})
end

local function RelayConnection(client, command)
	if (!IsValid(client)) then
		return
	end

	if (PLUGIN:GetLocalTag() == "") then
		return false
	end

	if (!ix.config.Get("islInterServerConnect", true)) then
		return
	end

	local name = Truncate(client:SteamName())

	if (name == "") then
		return
	end

	SendJSON({
		command = command,
		tag = PLUGIN:GetLocalTag(),
		text = name,
		steamName = name,
		steamid64 = client:SteamID64() or ""
	})

	return true
end

-- Tag/hub can still be coming up when the first player spawns.
local function RelayConnectionWhenReady(client, command, attempt)
	attempt = attempt or 0

	if (!IsValid(client)) then
		return
	end

	if (RelayConnection(client, command) != false) then
		return
	end

	if (attempt < 12) then
		timer.Simple(1, function()
			RelayConnectionWhenReady(client, command, attempt + 1)
		end)
	end
end

function PLUGIN:PlayerMessageSend(speaker, chatType, text, bAnonymous, receivers, rawText)
	-- Parse() calls this without rawText. Send() always passes rawText — relay only once, after Helix formatting.
	if (rawText == nil) then
		return
	end

	if (PLUGIN:GetLocalTag() == "") then
		return
	end

	-- Connect/disconnect are sent from spawn/disconnect hooks so they still fire
	-- if Helix chat has no charactered receivers yet.

	-- Area telepathy (/t, /tbr, /tit, …) stays local. Only directed /tpm* uses SendRemoteTPM.

	if (chatType != "ooc" or !IsValid(speaker)) then
		return
	end

	if (!ix.config.Get("allowGlobalOOC") or !ix.config.Get("islInterServerOOC", true)) then
		return
	end

	text = Truncate(text)

	if (text == "") then
		return
	end

	local teamColor = team.GetColor(speaker:Team()) or color_white
	local usergroup, inheritFrom, inheritChain = PLUGIN:GetSpeakerRankPayload(speaker)

	SendJSON({
		command = "ooc",
		tag = PLUGIN:GetLocalTag(),
		text = text,
		charName = speaker:Name(),
		steamName = speaker:SteamName(),
		steamid64 = speaker:SteamID64(),
		faction = PLUGIN:GetPlayerFactionUniqueID(speaker),
		colorR = teamColor.r,
		colorG = teamColor.g,
		colorB = teamColor.b,
		usergroup = usergroup,
		inheritFrom = inheritFrom,
		inheritChain = inheritChain,
		isSuperAdmin = speaker:IsSuperAdmin() and true or false,
		isAdmin = speaker:IsAdmin() and true or false
	})
end

function PLUGIN:RadioExtendedTransmitted(client, chatType, text, radioData, item, skipEnt)
	if (!ix.config.Get("islInterServerRadio", true)) then
		return
	end

	if (PLUGIN:GetLocalTag() == "") then
		return
	end

	local radioPlug = ix.plugin.Get("radio_extended")

	if (!radioPlug) then
		return
	end

	radioData = radioData or {}

	local isSuper = isnumber(radioData.fromStationIndex)
		or (item and radioPlug.IsSuperRadioItem and radioPlug:IsSuperRadioItem(item))
		or (IsValid(client) and radioPlug.GetSuperRadioTransmitSource and radioPlug:GetSuperRadioTransmitSource(client))

	if (!isSuper) then
		return
	end

	text = Truncate(text)

	if (text == "") then
		return
	end

	local fluency = tonumber(radioData.speakerFluency)
	local langID = radioData.lang

	if (fluency == nil and langID and IsValid(client) and client.GetCharacter) then
		local character = client:GetCharacter()

		if (character and character.GetEffectiveLanguageFluency) then
			fluency = tonumber(character:GetEffectiveLanguageFluency(langID)) or 0
		end
	end

	SendJSON({
		command = "radio",
		tag = PLUGIN:GetLocalTag(),
		text = text,
		chatType = chatType,
		freq = tostring(radioData.freq or ""),
		chan = tostring(radioData.chan or "1"),
		lang = langID or "",
		speakerFluency = fluency or 0,
		callsign = tostring(radioData.callsign or ""),
		charName = tostring(radioData.charName or (IsValid(client) and client:Name()) or ""),
		steamid64 = IsValid(client) and client:SteamID64() or "",
		broadcast = radioData.broadcast == true,
		walkie = radioData.walkie == true,
		lrange = radioData.lrange == true,
		faction = tostring(radioData.faction or PLUGIN:GetPlayerFactionUniqueID(client))
	})
end

function PLUGIN:SendRemotePM(client, identifier, message)
	if (!IsValid(client)) then
		return "@plyNoExist"
	end

	if (!ix.config.Get("islInterServerPM", true)) then
		return "@plyNoExist"
	end

	if (self:GetLocalTag() == "") then
		return "@plyNoExist"
	end

	if ((client.ixNextPM or 0) >= CurTime()) then
		return
	end

	identifier = string.Trim(tostring(identifier or ""))
	message = Truncate(message)

	if (identifier == "" or message == "") then
		return "@plyNoExist"
	end

	if (DB.state != STATE.READY) then
		return "That person is not on this server, and the inter-server link is down."
	end

	DB.pmSeq = (DB.pmSeq or 0) + 1

	local requestId = tostring(client:SteamID64() or "0") .. "-" .. tostring(DB.pmSeq)
	local timerId = "ISL_PM_" .. tostring(DB.pmSeq)
	local color = team.GetColor(client:Team()) or color_white

	DB.pendingPMs[requestId] = {
		client = client,
		text = message,
		timerId = timerId
	}

	timer.Create(timerId, 2.5, 1, function()
		local pending = FinishPendingPM(requestId)

		if (pending and IsValid(pending.client)) then
			pending.client:NotifyLocalized("plyNoExist")
		end
	end)

	if (!SendJSONNow({
		command = "pm_lookup",
		requestId = requestId,
		query = identifier,
		text = message,
		tag = self:GetLocalTag(),
		charName = client:Name(),
		steamName = client:SteamName(),
		steamid64 = client:SteamID64(),
		faction = self:GetPlayerFactionUniqueID(client),
		colorR = color.r,
		colorG = color.g,
		colorB = color.b
	})) then
		FinishPendingPM(requestId)
		return "That person is not on this server, and the inter-server link is down."
	end

	client.ixNextPM = CurTime() + 0.5
end

function PLUGIN:SendRemoteTPM(client, identifier, chatType, message, extraData)
	if (!IsValid(client)) then
		return "@plyNoExist"
	end

	local tele = ix.plugin.Get("havenstelepathy")

	if (!tele or !tele.CanInterServerTelepathy or !tele:CanInterServerTelepathy(client)) then
		return "@notTelepathicInterserver"
	end

	if (!ix.config.Get("islInterServerTelepathy", true)) then
		return "@plyNoExist"
	end

	if (self:GetLocalTag() == "") then
		return "@plyNoExist"
	end

	identifier = string.Trim(tostring(identifier or ""))
	message = Truncate(message)
	chatType = tostring(chatType or "tpm")
	extraData = extraData or {}

	if (identifier == "" or message == "") then
		return "@plyNoExist"
	end

	if (DB.state != STATE.READY) then
		return "That person is not on this server, and the inter-server link is down."
	end

	DB.pmSeq = (DB.pmSeq or 0) + 1

	local requestId = tostring(client:SteamID64() or "0") .. "-t-" .. tostring(DB.pmSeq)
	local timerId = "ISL_TPM_" .. tostring(DB.pmSeq)

	DB.pendingPMs[requestId] = {
		client = client,
		text = message,
		timerId = timerId,
		chatType = chatType,
		anonLabel = extraData.anonLabel
	}

	timer.Create(timerId, 2.5, 1, function()
		local pending = FinishPendingPM(requestId)

		if (pending and IsValid(pending.client)) then
			pending.client:NotifyLocalized("plyNoExist")
		end
	end)

	if (!SendJSONNow({
		command = "tpm_lookup",
		requestId = requestId,
		query = identifier,
		text = message,
		tag = self:GetLocalTag(),
		chatType = chatType,
		anonLabel = tostring(extraData.anonLabel or ""),
		charName = client:Name(),
		steamName = client:SteamName(),
		steamid64 = client:SteamID64()
	})) then
		FinishPendingPM(requestId)
		return "That person is not on this server, and the inter-server link is down."
	end
end

function PLUGIN:BuildRosterEntry(client, character)
	if (!IsValid(client)) then
		return nil
	end

	local usergroup, inheritFrom, inheritChain = self:GetSpeakerRankPayload(client)
	character = character or (client.GetCharacter and client:GetCharacter()) or nil
	local charName = client:SteamName()
	local description = ""
	local faction = "unsorted"

	if (character) then
		charName = character:GetName() or charName
		description = character:GetDescription() or ""
		faction = self:GetCharacterFactionUniqueID(character)

		if (!isstring(faction) or faction == "") then
			faction = "unsorted"
		end
	end

	if (#description > 512) then
		description = description:utf8sub(1, 512)
	end

	return {
		steamid64 = client:SteamID64(),
		steamName = client:SteamName(),
		charName = charName,
		faction = faction,
		description = description,
		icon = self:GetOOCIconPath({
			usergroup = usergroup,
			inheritFrom = inheritFrom,
			inheritChain = inheritChain,
			isSuperAdmin = client:IsSuperAdmin() and true or false,
			isAdmin = client:IsAdmin() and true or false
		}),
		model = client:GetModel() or "",
		skin = client:GetSkin() or 0,
		usergroup = usergroup,
		inheritFrom = inheritFrom,
		inheritChain = inheritChain,
		isSuperAdmin = client:IsSuperAdmin() and true or false,
		isAdmin = client:IsAdmin() and true or false
	}
end

function PLUGIN:RequestHubRosterSnapshot()
	SendJSONNow({command = "roster_request"})
end

function PLUGIN:SendPresenceSync()
	if (self:GetLocalTag() == "") then
		return
	end

	local players = {}

	for _, client in player.Iterator() do
		local entry = self:BuildRosterEntry(client)

		if (entry) then
			players[#players + 1] = entry
		end
	end

	local host, port = "", 0
	if (self.GetConnectEndpoint) then
		host, port = self:GetConnectEndpoint()
	end

	-- Host/port only — never fan out sv_password on presence (that hits every peer).
	SendJSONNow({
		command = "presence_sync",
		tag = self:GetLocalTag(),
		players = players,
		connectHost = host,
		connectPort = port
	})
end

function PLUGIN:SendPresenceJoin(client)
	local entry = self:BuildRosterEntry(client)

	if (!entry) then
		return
	end

	entry.command = "presence_join"
	entry.tag = self:GetLocalTag()
	SendJSONNow(entry)
end

function PLUGIN:SendPresenceUpdate(client, character)
	local entry = self:BuildRosterEntry(client, character)

	if (!entry) then
		return
	end

	entry.command = "presence_update"
	entry.tag = self:GetLocalTag()
	SendJSONNow(entry)
end

function PLUGIN:SendPresenceLeave(client)
	if (!IsValid(client) or self:GetLocalTag() == "") then
		return
	end

	SendJSONNow({
		command = "presence_leave",
		tag = self:GetLocalTag(),
		steamid64 = client:SteamID64(),
		steamName = client:SteamName()
	})
end

function PLUGIN:PlayerInitialSpawn(client)
	RelayConnectionWhenReady(client, "connect")

	timer.Simple(1, function()
		if (IsValid(client)) then
			self:SendPresenceJoin(client)
		end
	end)
end

-- Fires inside character:Setup(), before Spawn/Loadout. Name/faction are already the new character.
function PLUGIN:CharacterLoaded(character)
	if (!character) then
		return
	end

	local client = character:GetPlayer()

	if (IsValid(client)) then
		self:SendPresenceUpdate(client, character)
	end
end

function PLUGIN:PlayerLoadedCharacter(client, character)
	self:SendPresenceUpdate(client, character)

	-- Model/skin can finish in PlayerLoadout after this hook.
	timer.Simple(0, function()
		if (IsValid(client)) then
			self:SendPresenceUpdate(client)
		end
	end)
end

function PLUGIN:CharacterVarChanged(character, key)
	if (key != "name" and key != "description" and key != "model" and key != "faction") then
		return
	end

	local client = character:GetPlayer()

	if (IsValid(client)) then
		self:SendPresenceUpdate(client)
	end
end

function PLUGIN:PlayerDisconnected(client)
	RelayConnection(client, "disconnect")
	self:SendPresenceLeave(client)
end

function PLUGIN:InitializedPlugins()
	timer.Simple(2, function()
		if (DB.state == STATE.IDLE) then
			Connect()
		end
	end)

	-- Fill islConnectHost/Port from status/game.GetIPAddress even before hub auth.
	if (self.StartConnectEndpointAutoFill) then
		self:StartConnectEndpointAutoFill()
	end
end

function PLUGIN:ISLConfigChanged()
	self:ReconnectHub()
end

function PLUGIN:ShutDown()
	timer.Remove(RECONNECT_TIMER)
	timer.Remove(PING_TIMER)
	timer.Remove(PRESENCE_TIMER)
	TearDown()
end
