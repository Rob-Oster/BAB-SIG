if not SERVER then return end

ix.havenMedia = ix.havenMedia or {}
-- Captured here because Helix IncludeDir's libs/ before sh_plugin.lua runs.
if (PLUGIN and PLUGIN.uniqueID == "havensmediasystem") then
	ix.havenMedia.plugin = PLUGIN
end

local DATA_KEY = "havenmedia_state_v2"

ix.havenMedia.sessions = ix.havenMedia.sessions or {
	serverwide = {
		active = false,
		paused = false,
		startedAt = 0,
		offset = 0,
		pausePos = 0,
		current = nil,
		queue = {},
		lastError = nil,
		failureReports = {}
	},
	localPlayers = {}
}

ix.havenMedia.auditLog = ix.havenMedia.auditLog or {}

local function now()
	return CurTime()
end

local function appendAudit(client, eventName, extra)
	ix.havenMedia.auditLog[#ix.havenMedia.auditLog + 1] = {
		steamID = IsValid(client) and client:SteamID() or "system",
		steamName = IsValid(client) and client:Name() or "system",
		event = eventName,
		extra = extra or {},
		at = os.time()
	}

	while #ix.havenMedia.auditLog > 200 do
		table.remove(ix.havenMedia.auditLog, 1)
	end
end

local function incrementVersion()
	ix.havenMedia.stateVersion = (ix.havenMedia.stateVersion or 0) + 1
end

function ix.havenMedia.Toast(client, text)
	if not IsValid(client) then return end

	net.Start("ixHavenMediaToast")
	net.WriteString(tostring(text or ""))
	net.Send(client)
end

function ix.havenMedia.BuildStatePayload()
	local sw = ix.havenMedia.sessions.serverwide
	local playbackOffset = ix.havenMedia.GetSessionOffset(sw)

	return {
		sessions = {
			serverwide = {
				active = sw.active == true,
				paused = sw.paused == true,
				startedAt = tonumber(sw.startedAt) or 0,
				offset = tonumber(sw.offset) or 0,
				pausePos = tonumber(sw.pausePos) or 0,
				playbackOffset = playbackOffset,
				current = sw.current,
				queue = sw.queue or {},
				lastError = sw.lastError
			},
			localPlayers = ix.havenMedia.sessions.localPlayers or {}
		},
		version = ix.havenMedia.stateVersion or 0,
		syncedAt = now(),
		auditTail = table.Copy(ix.havenMedia.auditLog)
	}
end

function ix.havenMedia.SendFullState(client)
	net.Start("ixHavenMediaState")
	net.WriteTable(ix.havenMedia.BuildStatePayload())

	if IsValid(client) then
		net.Send(client)
	else
		net.Broadcast()
	end
end

function ix.havenMedia.BroadcastState()
	incrementVersion()
	ix.havenMedia.SendFullState()
end

local function ensureServerwide()
	local sw = ix.havenMedia.sessions.serverwide
	if not istable(sw) then
		ix.havenMedia.sessions.serverwide = {
			active = false,
			paused = false,
			startedAt = 0,
			offset = 0,
			pausePos = 0,
			current = nil,
			queue = {},
			lastError = nil,
			failureReports = {}
		}
		sw = ix.havenMedia.sessions.serverwide
	end

	sw.queue = sw.queue or {}
	sw.failureReports = sw.failureReports or {}
	return sw
end

function ix.havenMedia.QueueAdd(client, url, title)
	if not ix.havenMedia.CanUseAction(client, "queue_add") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "You cannot queue media."
	end

	local sw = ensureServerwide()
	local maxQueue = ix.config.Get("havenmedia_maxQueue", 100)
	if #sw.queue >= maxQueue then
		return false, "Queue is full."
	end

	local track, err = ix.havenMedia.BuildTrack(url, title, {
		queuedBySteamID = client:SteamID(),
		queuedBySteamName = client:Name(),
		queuedAt = os.time()
	})

	if not track then
		return false, err or "Invalid URL."
	end

	sw.queue[#sw.queue + 1] = track
	appendAudit(client, "queue_add", {url = track.url, provider = track.provider})

	if not sw.active or not sw.current then
		ix.havenMedia.PlayNextFromQueue(client)
	else
		ix.havenMedia.BroadcastState()
	end

	return true, "Queued: " .. track.title
end

function ix.havenMedia.PlayNextFromQueue(client)
	local sw = ensureServerwide()
	local nextTrack = table.remove(sw.queue, 1)

	if not nextTrack then
		sw.active = false
		sw.paused = false
		sw.current = nil
		sw.startedAt = 0
		sw.offset = 0
		sw.pausePos = 0
		ix.havenMedia.BroadcastState()
		return false, "Queue empty."
	end

	sw.active = true
	sw.paused = false
	sw.current = nextTrack
	sw.startedAt = now()
	sw.offset = 0
	sw.pausePos = 0
	sw.lastError = nil
	appendAudit(client, "serverwide_autoplay", {url = nextTrack.url})
	ix.havenMedia.BroadcastState()
	return true, "Now playing: " .. (nextTrack.title or "Untitled")
end

function ix.havenMedia.StartServerwide(client, url, title, startOffset)
	if not ix.havenMedia.CanUseAction(client, "serverwide_play") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "No permission for global playback."
	end

	local track, err = ix.havenMedia.BuildTrack(url, title, {
		queuedBySteamID = IsValid(client) and client:SteamID() or "system",
		queuedBySteamName = IsValid(client) and client:Name() or "system",
		queuedAt = os.time()
	})

	if not track then
		return false, err or "Invalid URL."
	end

	local sw = ensureServerwide()
	sw.active = true
	sw.paused = false
	sw.current = track
	sw.startedAt = now()
	sw.offset = math.max(0, tonumber(startOffset) or 0)
	sw.pausePos = 0
	sw.lastError = nil
	appendAudit(client, "serverwide_start", {url = track.url, provider = track.provider})
	ix.havenMedia.BroadcastState()
	return true, "Global playback started."
end

function ix.havenMedia.StopServerwide(client)
	if not ix.havenMedia.CanUseAction(client, "serverwide_play") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "No permission."
	end

	local sw = ensureServerwide()
	sw.active = false
	sw.paused = false
	sw.current = nil
	sw.startedAt = 0
	sw.offset = 0
	sw.pausePos = 0
	appendAudit(client, "serverwide_stop")
	ix.havenMedia.BroadcastState()
	return true, "Global playback stopped."
end

function ix.havenMedia.PauseServerwide(client, pause)
	if not ix.havenMedia.CanUseAction(client, "serverwide_play") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "No permission."
	end

	local sw = ensureServerwide()
	if not sw.active or not sw.current then
		return false, "Nothing is playing."
	end

	if pause then
		if sw.paused then
			return true, "Already paused."
		end

		sw.pausePos = ix.havenMedia.GetSessionOffset(sw)
		sw.paused = true
		appendAudit(client, "serverwide_pause", {pos = sw.pausePos})
	else
		if not sw.paused then
			return true, "Already playing."
		end

		sw.offset = tonumber(sw.pausePos) or 0
		sw.startedAt = now()
		sw.paused = false
		sw.pausePos = 0
		appendAudit(client, "serverwide_resume", {pos = sw.offset})
	end

	ix.havenMedia.BroadcastState()
	return true, pause and "Paused." or "Resumed."
end

function ix.havenMedia.SkipServerwide(client)
	if not ix.havenMedia.CanUseAction(client, "skip") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "No permission to skip."
	end

	appendAudit(client, "serverwide_skip")
	return ix.havenMedia.PlayNextFromQueue(client)
end

function ix.havenMedia.ClearQueue(client)
	if not ix.havenMedia.CanUseAction(client, "serverwide_play") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "No permission."
	end

	local sw = ensureServerwide()
	sw.queue = {}
	appendAudit(client, "queue_clear")
	ix.havenMedia.BroadcastState()
	return true, "Queue cleared."
end

function ix.havenMedia.RemoveQueueIndex(client, index)
	if not ix.havenMedia.CanUseAction(client, "queue_add") and not ix.havenMedia.IsMusicStaff(client) then
		return false, "No permission."
	end

	local sw = ensureServerwide()
	index = math.floor(tonumber(index) or 0)
	if index < 1 or index > #sw.queue then
		return false, "Invalid queue index."
	end

	local removed = table.remove(sw.queue, index)
	appendAudit(client, "queue_remove", {url = removed and removed.url})
	ix.havenMedia.BroadcastState()
	return true, "Removed from queue."
end

function ix.havenMedia.SetLocalPlayerSession(client, track)
	if not IsValid(client) then return end

	local sid = client:SteamID()
	if not track then
		ix.havenMedia.sessions.localPlayers[sid] = nil
	else
		ix.havenMedia.sessions.localPlayers[sid] = {
			active = true,
			paused = false,
			startedAt = now(),
			offset = 0,
			pausePos = 0,
			source = track
		}
	end

	ix.havenMedia.BroadcastState()
end

function ix.havenMedia.StopLocalPlayerSession(client)
	if not IsValid(client) then return end
	ix.havenMedia.sessions.localPlayers[client:SteamID()] = nil
	ix.havenMedia.BroadcastState()
end

local function reportClientFailure(client, payload)
	local sw = ensureServerwide()
	local key = tostring(payload.url or "unknown")
	sw.failureReports[key] = (sw.failureReports[key] or 0) + 1
	sw.lastError = tostring(payload.errorName or payload.errorCode or "unknown")

	appendAudit(client, "client_failure", {
		url = payload.url,
		err = payload.errorName or payload.errorCode
	})

	if sw.active and sw.current and sw.current.url == key and sw.failureReports[key] >= 4 then
		sw.failureReports[key] = 0
		ix.havenMedia.PlayNextFromQueue(nil)
		return true, "Auto-skipped failing track."
	end

	return true, "Failure reported."
end

local function setPermission(client, payload)
	if not ix.havenMedia.IsMusicStaff(client) then
		return false, "Only staff can set permissions."
	end

	local targetSID = tostring(payload.targetSteamID or "")
	local action = tostring(payload.action or "")
	local value = payload.value == true

	if targetSID == "" or action == "" then
		return false, "Missing fields."
	end

	ix.havenMedia.permissions[targetSID] = ix.havenMedia.permissions[targetSID] or {}
	ix.havenMedia.permissions[targetSID][action] = value
	appendAudit(client, "set_permission", {
		target = targetSID,
		action = action,
		value = value
	})

	ix.havenMedia.BroadcastState()
	return true, "Permission updated."
end

local actionHandlers = {
	queueAdd = function(client, payload)
		return ix.havenMedia.QueueAdd(client, payload.url, payload.title)
	end,
	startServerwide = function(client, payload)
		return ix.havenMedia.StartServerwide(client, payload.url, payload.title, payload.offset)
	end,
	stopServerwide = function(client, _)
		return ix.havenMedia.StopServerwide(client)
	end,
	pauseServerwide = function(client, payload)
		return ix.havenMedia.PauseServerwide(client, payload.pause ~= false)
	end,
	resumeServerwide = function(client, _)
		return ix.havenMedia.PauseServerwide(client, false)
	end,
	skipServerwide = function(client, _)
		return ix.havenMedia.SkipServerwide(client)
	end,
	clearQueue = function(client, _)
		return ix.havenMedia.ClearQueue(client)
	end,
	removeQueueIndex = function(client, payload)
		return ix.havenMedia.RemoveQueueIndex(client, payload.index)
	end,
	reportClientFailure = reportClientFailure,
	setPermission = setPermission,
	stopLocal = function(client, _)
		ix.havenMedia.StopLocalPlayerSession(client)
		return true, "Local playback stopped."
	end
}

net.Receive("ixHavenMediaAction", function(_, client)
	if not IsValid(client) then return end

	local action = net.ReadString()
	local payload = net.ReadTable() or {}

	if action == "requestOpen" then
		net.Start("ixHavenMediaOpen")
		net.Send(client)
		return
	end

	-- Jukebox actions are handled in sv_jukebox.lua
	if string.StartWith(action, "jukebox") then
		if ix.havenMedia.HandleJukeboxAction then
			local ok, msg = ix.havenMedia.HandleJukeboxAction(client, action, payload)
			ix.havenMedia.Toast(client, msg or (ok and "Done." or "Failed."))
		end
		return
	end

	-- Cassette editor
	if action == "cassetteSetEntries" then
		if ix.havenMedia.HandleCassetteEdit then
			local ok, msg = ix.havenMedia.HandleCassetteEdit(client, payload)
			ix.havenMedia.Toast(client, msg or (ok and "Saved." or "Failed."))
		end
		return
	end

	if action == "cassettePlayerLoad" or action == "cassettePlayerEject" or action == "cassettePlayerPlay" or action == "cassettePlayerStop" then
		if ix.havenMedia.HandleCassettePlayerAction then
			local ok, msg = ix.havenMedia.HandleCassettePlayerAction(client, action, payload)
			ix.havenMedia.Toast(client, msg or (ok and "Done." or "Failed."))
		end
		return
	end

	local handler = actionHandlers[action]
	if not handler then return end

	local ok, msg = handler(client, payload)
	ix.havenMedia.Toast(client, msg or (ok and "Done." or "Failed."))
end)

local function mediaPlugin()
	local plugin = ix.havenMedia.plugin
	if (istable(plugin)) then
		return plugin
	end

	plugin = ix.plugin and ix.plugin.Get("havensmediasystem") or nil
	if (istable(plugin)) then
		ix.havenMedia.plugin = plugin
		return plugin
	end
end

function ix.havenMedia.SavePersistentState()
	local plugin = mediaPlugin()
	if not plugin then return end

	local sw = ensureServerwide()

	plugin:SetData(DATA_KEY, {
		queue = sw.queue or {},
		permissions = ix.havenMedia.permissions or {},
		-- Do not persist live startedAt CurTime; restart means stop global
		lastGlobal = sw.current and {
			title = sw.current.title,
			url = sw.current.url,
			provider = sw.current.provider,
			youtubeID = sw.current.youtubeID,
			duration = sw.current.duration
		} or nil
	})
end

function ix.havenMedia.LoadPersistentState()
	local plugin = mediaPlugin()
	if not plugin then return end

	local data = plugin:GetData(DATA_KEY, {})
	local sw = ensureServerwide()
	sw.queue = istable(data.queue) and data.queue or {}
	sw.active = false
	sw.current = nil
	sw.startedAt = 0
	sw.offset = 0
	sw.paused = false
	ix.havenMedia.permissions = istable(data.permissions) and data.permissions or {}
end

-- Soft heartbeat: advance finished tracks, do not spam if idle
timer.Create("ixHavenMediaSyncHeartbeat", 1, 0, function()
	if not ix.havenMedia or not ix.havenMedia.sessions then return end

	local sw = ensureServerwide()
	if not sw.active or not sw.current or sw.paused then
		return
	end

	local duration = ix.havenMedia.GetTrackDuration(sw.current)
	if duration > 0 then
		local offset = ix.havenMedia.GetSessionOffset(sw)
		if offset >= duration + 0.5 then
			ix.havenMedia.PlayNextFromQueue(nil)
			return
		end
	end

	-- Occasional state refresh for late sync drift correction
	local interval = ix.config.Get("havenmedia_syncInterval", 3)
	ix.havenMedia._nextSoftSync = ix.havenMedia._nextSoftSync or 0
	if CurTime() >= ix.havenMedia._nextSoftSync then
		ix.havenMedia._nextSoftSync = CurTime() + interval
		ix.havenMedia.SendFullState()
	end
end)
