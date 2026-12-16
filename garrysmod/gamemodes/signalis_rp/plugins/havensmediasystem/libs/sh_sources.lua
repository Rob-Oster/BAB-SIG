ix.havenMedia = ix.havenMedia or {}
ix.havenMedia.providers = ix.havenMedia.providers or {}

function ix.havenMedia.RegisterProvider(id, def)
	if not isstring(id) or id == "" or not istable(def) then
		return
	end

	ix.havenMedia.providers[id] = def
end

function ix.havenMedia.ResolveProvider(raw)
	raw = ix.havenMedia.NormalizeURL(raw)

	if ix.havenMedia.IsLocalSoundPath(raw) then
		return "localfile", ix.havenMedia.providers.localfile
	end

	if not ix.havenMedia.IsLikelyMediaURL(raw) then
		return nil, nil
	end

	-- Prefer explicit detectors over catch-all "direct"
	local order = {"youtube", "dropbox", "direct"}
	for _, providerID in ipairs(order) do
		local provider = ix.havenMedia.providers[providerID]
		if provider and isfunction(provider.Detect) and provider.Detect(raw) then
			return providerID, provider
		end
	end

	return "direct", ix.havenMedia.providers.direct
end

function ix.havenMedia.NormalizeSourceURL(raw)
	local providerID, provider = ix.havenMedia.ResolveProvider(raw)
	if not provider then
		return nil, nil
	end

	if isfunction(provider.Normalize) then
		local ok, normalized = pcall(provider.Normalize, raw)
		if ok and isstring(normalized) and normalized ~= "" then
			return normalized, providerID
		end
	end

	return ix.havenMedia.NormalizeURL(raw), providerID
end

function ix.havenMedia.BuildTrack(raw, title, meta)
	local normalized, providerID = ix.havenMedia.NormalizeSourceURL(raw)
	if not normalized then
		return nil, "Invalid media source."
	end

	local track = {
		title = ix.havenMedia.SanitizeTitle(title or "Untitled"),
		url = normalized,
		provider = providerID,
		duration = tonumber(meta and meta.duration) or 0
	}

	if providerID == "youtube" then
		track.youtubeID = ix.havenMedia.ExtractYouTubeID(normalized)
		if not track.youtubeID then
			return nil, "Could not parse YouTube ID."
		end
	end

	if istable(meta) then
		if meta.queuedBySteamID then
			track.queuedBySteamID = meta.queuedBySteamID
		end
		if meta.queuedBySteamName then
			track.queuedBySteamName = meta.queuedBySteamName
		end
		if meta.queuedAt then
			track.queuedAt = meta.queuedAt
		end
	end

	return track
end

ix.havenMedia.RegisterProvider("youtube", {
	Detect = function(url)
		return ix.havenMedia.ExtractYouTubeID(url) ~= nil
	end,
	Normalize = function(url)
		local id = ix.havenMedia.ExtractYouTubeID(url)
		if not id then
			return ix.havenMedia.NormalizeURL(url)
		end

		return "https://www.youtube.com/watch?v=" .. id
	end,
	UsesBass = false,
	UsesYouTube = true
})

ix.havenMedia.RegisterProvider("dropbox", {
	Detect = function(url)
		return string.find(string.lower(url), "dropbox.com", 1, true) ~= nil
			or string.find(string.lower(url), "dropboxusercontent.com", 1, true) ~= nil
	end,
	Normalize = function(url)
		local normalized = ix.havenMedia.NormalizeURL(url)
		normalized = string.gsub(normalized, "www%.dropbox%.com", "dl.dropboxusercontent.com")
		normalized = string.gsub(normalized, "%?dl=0", "?raw=1")
		normalized = string.gsub(normalized, "%?dl=1", "?raw=1")

		if not string.find(normalized, "raw=1", 1, true) then
			if string.find(normalized, "?", 1, true) then
				normalized = normalized .. "&raw=1"
			else
				normalized = normalized .. "?raw=1"
			end
		end

		return normalized
	end,
	UsesBass = true
})

ix.havenMedia.RegisterProvider("localfile", {
	Detect = function(path)
		return ix.havenMedia.IsLocalSoundPath(path)
	end,
	Normalize = function(path)
		return ix.havenMedia.NormalizeLocalSoundPath(path)
	end,
	UsesBass = true,
	UsesPlayFile = true
})

ix.havenMedia.RegisterProvider("direct", {
	Detect = function(url)
		return ix.havenMedia.IsLikelyMediaURL(url)
	end,
	Normalize = function(url)
		return ix.havenMedia.NormalizeURL(url)
	end,
	UsesBass = true
})

function ix.havenMedia.ProviderUsesBass(providerID)
	local provider = ix.havenMedia.providers[providerID]
	if not provider then
		return true
	end

	if provider.UsesYouTube then
		return false
	end

	return provider.UsesBass ~= false
end

function ix.havenMedia.ProviderUsesYouTube(providerID)
	local provider = ix.havenMedia.providers[providerID]
	return provider and provider.UsesYouTube == true
end

function ix.havenMedia.ProviderUsesPlayFile(providerID)
	local provider = ix.havenMedia.providers[providerID]
	return provider and provider.UsesPlayFile == true
end
