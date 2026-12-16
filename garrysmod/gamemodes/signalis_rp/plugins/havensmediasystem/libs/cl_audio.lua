if not CLIENT then return end

ix.havenMedia = ix.havenMedia or {}
ix.havenMedia.audioChannels = ix.havenMedia.audioChannels or {
	serverwide = nil,
	localPlayer = nil,
	jukebox = {} -- [entIndex] = IGModAudioChannel
}

ix.havenMedia.jukeboxState = ix.havenMedia.jukeboxState or {} -- [entIndex] = session table

local function stopChannel(ch)
	if IsValid(ch) and ch.Stop then
		pcall(function() ch:Stop() end)
	end
end

local function reportFailure(url, errCode, errName)
	net.Start("ixHavenMediaAction")
	net.WriteString("reportClientFailure")
	net.WriteTable({
		url = url,
		errorCode = errCode,
		errorName = errName
	})
	net.SendToServer()
end

local function computeOffset(session, syncedAt)
	if not istable(session) then return 0 end

	if session.paused then
		return math.max(0, tonumber(session.pausePos) or tonumber(session.playbackOffset) or 0)
	end

	local base = tonumber(session.playbackOffset)
	if base == nil then
		base = ix.havenMedia.GetSessionOffset(session, syncedAt or CurTime())
	end

	local sync = tonumber(syncedAt) or CurTime()
	local drift = CurTime() - sync
	return math.max(0, base + math.max(0, drift))
end

local function seekWhenReady(channel, targetOffset, onReady)
	if not IsValid(channel) then return end

	targetOffset = math.max(0, tonumber(targetOffset) or 0)
	local tries = 0

	local function attempt()
		if not IsValid(channel) then return end
		tries = tries + 1

		if channel:IsBlockStreamed() then
			-- Seek impossible; just play from start
			if onReady then onReady(channel) end
			return
		end

		local buffered = 0
		pcall(function() buffered = channel:GetBufferedTime() or 0 end)

		-- Local files usually report full length immediately
		if buffered <= 0 then
			pcall(function() buffered = channel:GetLength() or 0 end)
		end

		if targetOffset <= 0.25 or buffered >= targetOffset or tries >= 40 then
			local seekTo = targetOffset
			if buffered > 0 then
				seekTo = math.min(targetOffset, buffered)
			end

			pcall(function()
				channel:SetTime(seekTo, true)
			end)

			if onReady then onReady(channel) end
			return
		end

		timer.Simple(0.15, attempt)
	end

	attempt()
end

local function openBass(source, provider, flags, callback)
	flags = flags or "noblock noplay"

	if ix.havenMedia.ProviderUsesPlayFile(provider) then
		sound.PlayFile(source, flags, function(channel, errCode, errName)
			callback(channel, errCode, errName)
		end)
		return
	end

	sound.PlayURL(source, flags, function(channel, errCode, errName)
		callback(channel, errCode, errName)
	end)
end

local function playBassSource(keyStore, key, track, offset, volume, pos, paused)
	if not istable(track) or not track.url then return end

	local provider = track.provider or "direct"
	local existing = keyStore[key]
	local same = IsValid(existing) and existing.ixHavenURL == track.url

	if same then
		if isvector(pos) then
			pcall(function() existing:SetPos(pos) end)
		end

		pcall(function() existing:SetVolume(volume or 0.7) end)

		local expected = tonumber(offset) or 0
		local cur = 0
		pcall(function() cur = existing:GetTime() or 0 end)

		if math.abs(cur - expected) > 1.0 then
			seekWhenReady(existing, expected)
		end

		if paused then
			pcall(function() existing:Pause() end)
		else
			pcall(function()
				if existing:GetState() ~= GMOD_CHANNEL_PLAYING then
					existing:Play()
				end
			end)
		end

		return
	end

	stopChannel(existing)
	keyStore[key] = nil

	local flags = "noblock noplay"
	if isvector(pos) then
		flags = "3d noblock noplay"
	end

	openBass(track.url, provider, flags, function(channel, errCode, errName)
		if not IsValid(channel) then
			reportFailure(track.url, errCode, errName)
			return
		end

		channel.ixHavenURL = track.url
		channel.ixHavenKey = key

		if isvector(pos) then
			pcall(function()
				channel:SetPos(pos)
				channel:Set3DFadeDistance(100, 100000)
			end)
		end

		pcall(function() channel:SetVolume(0) end) -- mute until seek lands

		seekWhenReady(channel, offset or 0, function(ch)
			if not IsValid(ch) then return end
			pcall(function() ch:SetVolume(volume or 0.7) end)

			if paused then
				pcall(function() ch:Pause() end)
			else
				pcall(function() ch:Play() end)
			end
		end)

		keyStore[key] = channel
	end)
end

function ix.havenMedia.StopAllAudio()
	stopChannel(ix.havenMedia.audioChannels.serverwide)
	ix.havenMedia.audioChannels.serverwide = nil

	stopChannel(ix.havenMedia.audioChannels.localPlayer)
	ix.havenMedia.audioChannels.localPlayer = nil

	for idx, ch in pairs(ix.havenMedia.audioChannels.jukebox) do
		stopChannel(ch)
		ix.havenMedia.audioChannels.jukebox[idx] = nil
		ix.havenMedia.youtube.Stop("jukebox_" .. idx)
	end

	ix.havenMedia.youtube.Stop("serverwide")
	ix.havenMedia.youtube.Stop("localPlayer")
end

function ix.havenMedia.ApplyAudioState(payload)
	payload = payload or {}
	local sessions = payload.sessions or {}
	local syncedAt = tonumber(payload.syncedAt) or CurTime()

	-- Global / serverwide
	local sw = sessions.serverwide or {}
	if sw.active and istable(sw.current) then
		local offset = computeOffset(sw, syncedAt)
		local vol = ix.config.Get("havenmedia_defaultVolume", 0.7)

		if ix.havenMedia.ProviderUsesYouTube(sw.current.provider) then
			stopChannel(ix.havenMedia.audioChannels.serverwide)
			ix.havenMedia.audioChannels.serverwide = nil
			ix.havenMedia.youtube.Play("serverwide", sw.current.youtubeID or ix.havenMedia.ExtractYouTubeID(sw.current.url), offset, vol, sw.paused)
		else
			ix.havenMedia.youtube.Stop("serverwide")
			playBassSource(ix.havenMedia.audioChannels, "serverwide", sw.current, offset, vol, nil, sw.paused)
		end
	else
		stopChannel(ix.havenMedia.audioChannels.serverwide)
		ix.havenMedia.audioChannels.serverwide = nil
		ix.havenMedia.youtube.Stop("serverwide")
	end

	-- Local cassette player (only for LocalPlayer)
	local sid = LocalPlayer():SteamID()
	local localSession = sessions.localPlayers and sessions.localPlayers[sid]
	if localSession and localSession.active and istable(localSession.source) then
		local offset = computeOffset(localSession, syncedAt)
		local track = localSession.source
		local vol = 0.65

		if ix.havenMedia.ProviderUsesYouTube(track.provider) then
			stopChannel(ix.havenMedia.audioChannels.localPlayer)
			ix.havenMedia.audioChannels.localPlayer = nil
			ix.havenMedia.youtube.Play("localPlayer", track.youtubeID or ix.havenMedia.ExtractYouTubeID(track.url), offset, vol, localSession.paused)
		else
			ix.havenMedia.youtube.Stop("localPlayer")
			playBassSource(ix.havenMedia.audioChannels, "localPlayer", track, offset, vol, nil, localSession.paused)
		end
	else
		stopChannel(ix.havenMedia.audioChannels.localPlayer)
		ix.havenMedia.audioChannels.localPlayer = nil
		ix.havenMedia.youtube.Stop("localPlayer")
	end
end

local function jukeboxDistanceScore(ent, session)
	if not IsValid(ent) then return nil end

	local range = tonumber(session and session.range) or ent.GetPlayRange and ent:GetPlayRange() or ix.config.Get("havenmedia_defaultRange", 700)
	local dist = LocalPlayer():GetPos():Distance(ent:GetPos())
	if dist > range then
		return nil
	end

	return dist
end

function ix.havenMedia.ThinkJukeboxAudio()
	local maxBass = ix.config.Get("havenmedia_maxClientStreams", 2)
	local maxYT = ix.config.Get("havenmedia_maxClientYoutube", 1)

	local candidates = {}

	for entIndex, session in pairs(ix.havenMedia.jukeboxState) do
		if not session or not session.active or not istable(session.current) then
			continue
		end

		local ent = Entity(tonumber(entIndex) or -1)
		local dist = jukeboxDistanceScore(ent, session)
		if dist then
			candidates[#candidates + 1] = {
				entIndex = entIndex,
				ent = ent,
				session = session,
				dist = dist,
				isYT = ix.havenMedia.ProviderUsesYouTube(session.current.provider)
			}
		end
	end

	table.sort(candidates, function(a, b)
		return a.dist < b.dist
	end)

	local keepBass = {}
	local keepYT = {}
	local bassCount, ytCount = 0, 0

	for _, cand in ipairs(candidates) do
		if cand.isYT then
			if ytCount < maxYT then
				ytCount = ytCount + 1
				keepYT[cand.entIndex] = cand
			end
		else
			if bassCount < maxBass then
				bassCount = bassCount + 1
				keepBass[cand.entIndex] = cand
			end
		end
	end

	-- Stop ones that fell out of range / budget
	for entIndex, ch in pairs(ix.havenMedia.audioChannels.jukebox) do
		if not keepBass[entIndex] then
			stopChannel(ch)
			ix.havenMedia.audioChannels.jukebox[entIndex] = nil
		end
	end

	for entIndex, _ in pairs(ix.havenMedia.jukeboxState) do
		local ytKey = "jukebox_" .. entIndex
		if not keepYT[entIndex] and ix.havenMedia.youtube.IsActive(ytKey) then
			ix.havenMedia.youtube.Stop(ytKey)
		end
	end

	-- Start / update keepers
	for entIndex, cand in pairs(keepBass) do
		local session = cand.session
		local offset = computeOffset(session, session.syncedAt or CurTime())
		local vol = math.Clamp(tonumber(session.volume) or 0.7, 0.05, 2)
		local range = tonumber(session.range) or 700
		local fade = math.Clamp(1 - (cand.dist / range), 0, 1)
		local finalVol = vol * fade

		playBassSource(
			ix.havenMedia.audioChannels.jukebox,
			entIndex,
			session.current,
			offset,
			finalVol,
			cand.ent:GetPos() + Vector(0, 0, 20),
			session.paused
		)

		local ch = ix.havenMedia.audioChannels.jukebox[entIndex]
		if IsValid(ch) then
			pcall(function()
				ch:SetPos(cand.ent:GetPos() + Vector(0, 0, 20))
				ch:SetVolume(finalVol)
			end)
		end
	end

	for entIndex, cand in pairs(keepYT) do
		local session = cand.session
		local offset = computeOffset(session, session.syncedAt or CurTime())
		local vol = math.Clamp(tonumber(session.volume) or 0.7, 0.05, 2)
		local range = tonumber(session.range) or 700
		local fade = math.Clamp(1 - (cand.dist / range), 0, 1)
		local finalVol = vol * fade
		local ytid = session.current.youtubeID or ix.havenMedia.ExtractYouTubeID(session.current.url)

		ix.havenMedia.youtube.Play("jukebox_" .. entIndex, ytid, offset, finalVol, session.paused)
	end
end

hook.Add("Think", "ixHavenMediaJukeboxThink", function()
	if not IsValid(LocalPlayer()) then return end

	ix.havenMedia._nextJBThink = ix.havenMedia._nextJBThink or 0
	if CurTime() < ix.havenMedia._nextJBThink then return end
	ix.havenMedia._nextJBThink = CurTime() + 0.2

	ix.havenMedia.ThinkJukeboxAudio()
end)

function ix.havenMedia.StoreJukeboxState(ent, session)
	if not IsValid(ent) then return end

	local idx = ent:EntIndex()
	if not istable(session) or session.active ~= true then
		ix.havenMedia.jukeboxState[idx] = nil
		stopChannel(ix.havenMedia.audioChannels.jukebox[idx])
		ix.havenMedia.audioChannels.jukebox[idx] = nil
		ix.havenMedia.youtube.Stop("jukebox_" .. idx)
		return
	end

	session.syncedAt = CurTime()
	session.entIndex = idx
	ix.havenMedia.jukeboxState[idx] = session
end
