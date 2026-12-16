ix.havenMedia = ix.havenMedia or {}

--- Compute playback offset (seconds) for a session using the server clock.
-- @tab session { startedAt, offset, paused, pausePos }
-- @number[opt] nowTime CurTime() override
function ix.havenMedia.GetSessionOffset(session, nowTime)
	if not istable(session) then
		return 0
	end

	if session.paused then
		return math.max(0, tonumber(session.pausePos) or 0)
	end

	local startedAt = tonumber(session.startedAt) or 0
	local baseOffset = tonumber(session.offset) or 0
	local now = tonumber(nowTime) or CurTime()

	if startedAt <= 0 then
		return math.max(0, baseOffset)
	end

	return math.max(0, baseOffset + (now - startedAt))
end

function ix.havenMedia.GetTrackDuration(track)
	if not istable(track) then
		return 0
	end

	return math.max(0, tonumber(track.duration) or 0)
end

function ix.havenMedia.BuildPlaybackPacket(session, track)
	local offset = ix.havenMedia.GetSessionOffset(session)

	return {
		active = session and session.active == true or false,
		paused = session and session.paused == true or false,
		startedAt = session and tonumber(session.startedAt) or 0,
		offset = tonumber(session and session.offset) or 0,
		pausePos = tonumber(session and session.pausePos) or 0,
		playbackOffset = offset,
		syncedAt = CurTime(),
		track = track
	}
end
