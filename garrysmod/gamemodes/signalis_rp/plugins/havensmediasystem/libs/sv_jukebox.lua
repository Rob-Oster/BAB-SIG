if not SERVER then return end

ix.havenMedia = ix.havenMedia or {}
if (PLUGIN and PLUGIN.uniqueID == "havensmediasystem") then
	ix.havenMedia.plugin = PLUGIN
end

local JUKEBOX_DATA_KEY = "havenmedia_jukeboxes_v1"

local function getJukebox(entIndex)
	local ent = Entity(tonumber(entIndex) or -1)
	if IsValid(ent) and ent:GetClass() == "ix_haven_jukebox" then
		return ent
	end
end

function ix.havenMedia.SerializeJukebox(ent)
	if not IsValid(ent) then return nil end

	return {
		pos = ent:GetPos(),
		ang = ent:GetAngles(),
		model = ent:GetModel(),
		range = ent:GetPlayRange(),
		volume = ent:GetPlayVolume(),
		locked = ent:GetLocked(),
		active = ent:GetIsPlaying(),
		paused = ent.mediaPaused == true,
		startedAtUnix = ent.mediaStartedUnix or 0,
		startedAtCur = ent.mediaStartedAt or 0,
		offset = ent.mediaOffset or 0,
		pausePos = ent.mediaPausePos or 0,
		queue = ent.mediaQueue or {},
		current = ent.mediaCurrent,
		mapID = ent.havenMapID
	}
end

function ix.havenMedia.ApplyJukeboxState(ent, data)
	if not IsValid(ent) or not istable(data) then return end

	ent:SetPlayRange(tonumber(data.range) or ix.config.Get("havenmedia_defaultRange", 700))
	ent:SetPlayVolume(tonumber(data.volume) or ix.config.Get("havenmedia_defaultVolume", 0.7))
	ent:SetLocked(data.locked == true)
	ent.mediaQueue = istable(data.queue) and data.queue or {}
	ent.mediaCurrent = data.current
	ent.mediaOffset = tonumber(data.offset) or 0
	ent.mediaPausePos = tonumber(data.pausePos) or 0
	ent.mediaPaused = data.paused == true
	ent.havenMapID = data.mapID

	if data.active and istable(data.current) then
		-- Rebuild startedAt against current CurTime using unix wall clock if available
		local unix = tonumber(data.startedAtUnix) or 0
		local elapsed = 0

		if unix > 0 then
			elapsed = math.max(0, os.time() - unix)
		end

		ent.mediaOffset = (tonumber(data.offset) or 0) + elapsed
		ent.mediaStartedAt = CurTime()
		ent.mediaStartedUnix = os.time()
		ent.mediaPaused = data.paused == true

		if ent.mediaPaused then
			ent.mediaPausePos = tonumber(data.pausePos) or ent.mediaOffset
		end

		ent:SetIsPlaying(true)
		ent:SetTrackTitle(tostring(data.current.title or "Untitled"))
	else
		ent:SetIsPlaying(false)
		ent:SetTrackTitle("")
		ent.mediaCurrent = nil
		ent.mediaStartedAt = 0
		ent.mediaStartedUnix = 0
	end

	ent:BroadcastMediaState()
end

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

function ix.havenMedia.SaveJukeboxes()
	local plugin = mediaPlugin()
	if not plugin then return end

	local list = {}

	for _, ent in ipairs(ents.FindByClass("ix_haven_jukebox")) do
		local data = ix.havenMedia.SerializeJukebox(ent)
		if data then
			list[#list + 1] = data
		end
	end

	plugin:SetData(JUKEBOX_DATA_KEY, list)
end

function ix.havenMedia.LoadJukeboxes()
	local plugin = mediaPlugin()
	if not plugin then return end

	local list = plugin:GetData(JUKEBOX_DATA_KEY, {})
	if not istable(list) then return end

	for _, data in ipairs(list) do
		local ent = ents.Create("ix_haven_jukebox")
		if not IsValid(ent) then continue end

		ent:SetPos(data.pos or vector_origin)
		ent:SetAngles(data.ang or angle_zero)
		ent:Spawn()
		ent:Activate()

		if isstring(data.model) and util.IsValidModel(data.model) then
			ent:SetModel(data.model)
		end

		local phys = ent:GetPhysicsObject()
		if IsValid(phys) then
			phys:EnableMotion(false)
		end

		ix.havenMedia.ApplyJukeboxState(ent, data)
	end
end

function ix.havenMedia.GetJukeboxSession(ent)
	if not IsValid(ent) then return nil end

	return {
		active = ent:GetIsPlaying(),
		paused = ent.mediaPaused == true,
		startedAt = tonumber(ent.mediaStartedAt) or 0,
		offset = tonumber(ent.mediaOffset) or 0,
		pausePos = tonumber(ent.mediaPausePos) or 0,
		current = ent.mediaCurrent,
		queue = ent.mediaQueue or {},
		range = ent:GetPlayRange(),
		volume = ent:GetPlayVolume(),
		locked = ent:GetLocked(),
		entIndex = ent:EntIndex(),
		playbackOffset = ix.havenMedia.GetSessionOffset({
			startedAt = ent.mediaStartedAt,
			offset = ent.mediaOffset,
			paused = ent.mediaPaused,
			pausePos = ent.mediaPausePos
		})
	}
end

function ix.havenMedia.HandleJukeboxAction(client, action, payload)
	local ent = getJukebox(payload.entIndex)
	if not IsValid(ent) then
		return false, "Jukebox not found."
	end

	if not ix.havenMedia.CanUseJukebox(client, ent) then
		return false, "You cannot use this jukebox."
	end

	if action == "jukeboxOpen" then
		net.Start("ixHavenMediaJukeboxOpen")
		net.WriteEntity(ent)
		net.WriteTable(ix.havenMedia.GetJukeboxSession(ent) or {})
		net.Send(client)
		return true, "Opened."
	end

	if action == "jukeboxSetVolume" then
		local vol = math.Clamp(tonumber(payload.volume) or ent:GetPlayVolume(), 0.05, 2)
		ent:SetPlayVolume(vol)
		ent:BroadcastMediaState()
		return true, "Volume set to " .. string.format("%.0f%%", vol * 100)
	end

	if action == "jukeboxSetRange" then
		if not ix.havenMedia.IsMusicStaff(client) then
			return false, "Only staff can change range."
		end

		local range = math.Clamp(tonumber(payload.range) or ent:GetPlayRange(), 128, 4000)
		ent:SetPlayRange(range)
		ent:BroadcastMediaState()
		return true, "Range set to " .. tostring(range)
	end

	if action == "jukeboxSetLocked" then
		if not ix.havenMedia.IsMusicStaff(client) then
			return false, "Only staff can lock jukeboxes."
		end

		ent:SetLocked(payload.locked == true)
		ent:BroadcastMediaState()
		return true, payload.locked and "Jukebox locked." or "Jukebox unlocked."
	end

	if action == "jukeboxQueueAdd" then
		local track, err = ix.havenMedia.BuildTrack(payload.url, payload.title, {
			queuedBySteamID = client:SteamID(),
			queuedBySteamName = client:Name(),
			queuedAt = os.time()
		})

		if not track then
			return false, err or "Invalid media."
		end

		ent.mediaQueue = ent.mediaQueue or {}
		if #ent.mediaQueue >= ix.config.Get("havenmedia_maxQueue", 100) then
			return false, "Jukebox queue is full."
		end

		ent.mediaQueue[#ent.mediaQueue + 1] = track

		if not ent:GetIsPlaying() or not ent.mediaCurrent then
			ent:PlayNext()
		else
			ent:BroadcastMediaState()
		end

		return true, "Queued on jukebox: " .. track.title
	end

	if action == "jukeboxPlay" then
		local track, err = ix.havenMedia.BuildTrack(payload.url, payload.title, {
			queuedBySteamID = client:SteamID(),
			queuedBySteamName = client:Name(),
			queuedAt = os.time()
		})

		if not track then
			return false, err or "Invalid media."
		end

		ent:StartTrack(track, tonumber(payload.offset) or 0)
		return true, "Jukebox playing: " .. track.title
	end

	if action == "jukeboxStop" then
		ent:StopMedia()
		return true, "Jukebox stopped."
	end

	if action == "jukeboxSkip" then
		ent:PlayNext()
		return true, "Skipped."
	end

	if action == "jukeboxPause" then
		ent:SetPaused(true)
		return true, "Paused."
	end

	if action == "jukeboxResume" then
		ent:SetPaused(false)
		return true, "Resumed."
	end

	if action == "jukeboxClearQueue" then
		ent.mediaQueue = {}
		ent:BroadcastMediaState()
		return true, "Queue cleared."
	end

	if action == "jukeboxRemoveQueueIndex" then
		local index = math.floor(tonumber(payload.index) or 0)
		ent.mediaQueue = ent.mediaQueue or {}
		if index < 1 or index > #ent.mediaQueue then
			return false, "Invalid queue index."
		end

		table.remove(ent.mediaQueue, index)
		ent:BroadcastMediaState()
		return true, "Removed."
	end

	return false, "Unknown jukebox action."
end
