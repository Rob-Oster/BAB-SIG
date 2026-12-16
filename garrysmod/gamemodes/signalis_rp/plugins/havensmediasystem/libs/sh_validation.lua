ix.havenMedia = ix.havenMedia or {}

local function trim(s)
	return string.Trim(tostring(s or ""))
end

function ix.havenMedia.NormalizeURL(raw)
	local url = trim(raw)
	url = string.gsub(url, "[\r\n\t]", "")
	return url
end

function ix.havenMedia.IsLocalSoundPath(path)
	path = trim(path)
	if path == "" then return false end

	local lower = string.lower(path)

	if string.StartWith(lower, "http://") or string.StartWith(lower, "https://") then
		return false
	end

	if string.find(lower, "%.%.") then
		return false
	end

	-- Accept sound/... or bare relative under sound/
	if string.StartWith(lower, "sound/") then
		return true
	end

	if string.find(lower, "%.mp3$") or string.find(lower, "%.ogg$") or string.find(lower, "%.wav$") then
		return true
	end

	return false
end

function ix.havenMedia.NormalizeLocalSoundPath(path)
	path = trim(path)
	path = string.gsub(path, "\\", "/")

	local lower = string.lower(path)
	if not string.StartWith(lower, "sound/") then
		path = "sound/" .. path
	end

	return path
end

function ix.havenMedia.IsLikelyMediaURL(url)
	url = ix.havenMedia.NormalizeURL(url)
	if url == "" or #url > 2048 then
		return false
	end

	local lower = string.lower(url)
	return string.StartWith(lower, "http://") or string.StartWith(lower, "https://")
end

function ix.havenMedia.IsValidMediaSource(raw)
	raw = trim(raw)
	if raw == "" then
		return false
	end

	if ix.havenMedia.IsLocalSoundPath(raw) then
		return true
	end

	return ix.havenMedia.IsLikelyMediaURL(raw)
end

function ix.havenMedia.ExtractYouTubeID(url)
	url = ix.havenMedia.NormalizeURL(url)
	if url == "" then return nil end

	local patterns = {
		"youtu%.be/([%w%-_]+)",
		"youtube%.com/watch%?.*v=([%w%-_]+)",
		"youtube%.com/embed/([%w%-_]+)",
		"youtube%.com/shorts/([%w%-_]+)",
		"youtube%.com/live/([%w%-_]+)",
		"youtube%.com/v/([%w%-_]+)"
	}

	for _, pattern in ipairs(patterns) do
		local id = string.match(url, pattern)
		if id and #id >= 6 then
			return id
		end
	end

	return nil
end

function ix.havenMedia.SanitizeTitle(value)
	local text = trim(value)
	if text == "" then
		text = "Untitled"
	end

	if #text > 96 then
		text = string.sub(text, 1, 96)
	end

	return text
end
