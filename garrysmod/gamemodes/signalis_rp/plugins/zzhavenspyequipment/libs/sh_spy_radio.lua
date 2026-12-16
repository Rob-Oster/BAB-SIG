ix.spy = ix.spy or {}

ix.spy.RADIO_TUNED_CHAT_TYPES = {
	radio = true,
	radio_whisper = true,
	radio_yell = true,
	radio_scream = true,
}

ix.spy.RADIO_EAVESDROP_CHAT_TYPES = {
	radio_eavesdrop = true,
	radio_eavesdrop_whisper = true,
	radio_eavesdrop_yell = true,
	radio_eavesdrop_scream = true,
}

ix.spy.RADIO_CHANNEL_ORDER = {"1", "2", "3", "4", "broadcast"}

ix.spy.RADIO_CHANNEL_COLORS = {
	["1"] = Color(220, 40, 40),
	["2"] = Color(80, 200, 80),
	["3"] = Color(60, 120, 220),
	["4"] = Color(220, 200, 40),
	broadcast = Color(245, 245, 245),
}

function ix.spy.IsTunedRadioChatType(chatType)
	return ix.spy.RADIO_TUNED_CHAT_TYPES[string.lower(tostring(chatType or ""))] == true
end

function ix.spy.IsRadioEavesdropChatType(chatType)
	return ix.spy.RADIO_EAVESDROP_CHAT_TYPES[string.lower(tostring(chatType or ""))] == true
end

function ix.spy.IsSignLanguageUid(languageUid)
	languageUid = tostring(languageUid or "")

	if (languageUid == "") then
		return false
	end

	local all = ix.languages and ix.languages.GetAll and ix.languages:GetAll() or {}
	local language = all[languageUid]

	return istable(language) and language.isSignLanguage == true
end

function ix.spy.GetRadioEavesdropSpeechMode(chatType)
	chatType = string.lower(tostring(chatType or ""))

	if (chatType == "radio_eavesdrop_whisper") then
		return "w"
	end

	if (chatType == "radio_eavesdrop_yell") then
		return "y"
	end

	if (chatType == "radio_eavesdrop_scream") then
		return "scream"
	end

	if (chatType == "radio_eavesdrop") then
		return "ic"
	end
end

function ix.spy.GetRadioInterceptKey(freq)
	return "radio:" .. ix.spy.NormalizeFrequency(freq)
end

function ix.spy.GetRadioInterceptDisplayName(freq)
	return string.format("Radio Interception Log [%s MHz]", ix.spy.NormalizeFrequency(freq))
end

function ix.spy.GetRadioChannelBucketKey(data, speaker)
	data = istable(data) and data or {}

	if (data.broadcast == true) then
		return "broadcast"
	end

	local chan = data.chan

	if (chan == nil or tostring(chan) == "") then
		if (IsValid(speaker)) then
			local character = speaker:GetCharacter()

			if (character) then
				chan = character:GetData("channel", "1")
			end
		end
	end

	return tostring(chan or "1")
end

function ix.spy.NormalizeRadioInterceptChannels(channels)
	if (!istable(channels)) then
		return {}
	end

	local normalized = {}

	for key, channel in pairs(channels) do
		if (!istable(channel)) then
			continue
		end

		local bucketKey = tostring(key)

		if (bucketKey == "broadcast") then
			normalized.broadcast = channel
		else
			normalized[bucketKey] = channel
		end
	end

	return normalized
end

function ix.spy.GetRadioInterceptChannel(channels, channelKey)
	if (!istable(channels)) then
		return
	end

	channelKey = tostring(channelKey or "")

	if (channelKey == "") then
		return
	end

	return channels[channelKey] or channels[tonumber(channelKey)]
end

function ix.spy.GetRadioChannelLabel(channelKey)
	channelKey = tostring(channelKey or "1")

	if (channelKey == "broadcast") then
		return "Broadcast"
	end

	return "Channel " .. channelKey
end

function ix.spy.GetRadioChannelShortTag(channelKey)
	channelKey = tostring(channelKey or "1")

	if (channelKey == "broadcast") then
		return "Broadcast"
	end

	return "Ch " .. channelKey
end

function ix.spy.GetRadioChannelColor(channelKey)
	channelKey = tostring(channelKey or "1")

	return ix.spy.RADIO_CHANNEL_COLORS[channelKey] or Color(200, 200, 200)
end

function ix.spy.EnsureRadioInterceptBucket(bucket, freq)
	bucket = istable(bucket) and bucket or {}

	if (!bucket.isRadioIntercept) then
		bucket.isRadioIntercept = true
		bucket.frequency = ix.spy.NormalizeFrequency(freq)
		bucket.name = ix.spy.GetRadioInterceptDisplayName(freq)
	end

	bucket.channels = ix.spy.NormalizeRadioInterceptChannels(bucket.channels)

	return bucket
end

function ix.spy.CountRadioInterceptLogs(bucket)
	if (!istable(bucket) or !bucket.isRadioIntercept) then
		return 0
	end

	local total = 0

	for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		local channel = ix.spy.GetRadioInterceptChannel(bucket.channels, channelKey)

		if (istable(channel)) then
			total = total + ix.spy.LogStoreCount(channel)
		end
	end

	return total
end

function ix.spy.FlattenRadioInterceptLogs(bucket)
	local merged = {}

	if (!istable(bucket) or !bucket.isRadioIntercept) then
		return merged
	end

	for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		local channel = ix.spy.GetRadioInterceptChannel(bucket.channels, channelKey)

		if (istable(channel)) then
			for _, entry in ipairs(ix.spy.LogStoreReadAll(channel)) do
				if (istable(entry)) then
					merged[#merged + 1] = entry
				end
			end
		end
	end

	table.sort(merged, function(a, b)
		local stampA = tostring(a.timeStamp or "")
		local stampB = tostring(b.timeStamp or "")

		if (stampA != stampB) then
			return stampA < stampB
		end

		return ix.spy.GetRadioChannelSortIndex(tostring(a.radioChannel or "")) < ix.spy.GetRadioChannelSortIndex(tostring(b.radioChannel or ""))
	end)

	return merged
end

-- group flattened entries by entry.radioChannel and replace each channel's store.
-- needed so edits to cold-folded lines persist (LogStoreReadAll hands back copies).
function ix.spy.SaveRadioInterceptLogs(bucket, logs)
	if (!istable(bucket) or !bucket.isRadioIntercept) then
		return
	end

	bucket.channels = ix.spy.NormalizeRadioInterceptChannels(bucket.channels)

	local byChannel = {}

	for _, entry in ipairs(logs or {}) do
		if (istable(entry)) then
			local channelKey = tostring(entry.radioChannel or "1")

			byChannel[channelKey] = byChannel[channelKey] or {}
			byChannel[channelKey][#byChannel[channelKey] + 1] = entry
		end
	end

	for channelKey, channel in pairs(bucket.channels) do
		if (istable(channel)) then
			ix.spy.LogStoreReplaceAll(channel, byChannel[tostring(channelKey)] or {})
		end
	end
end

-- rebuild channels with cold lines unsealed and blobs stripped, for sending to a client.
function ix.spy.BuildClientRadioChannels(channels)
	local out = {}

	for channelKey, channel in pairs(istable(channels) and channels or {}) do
		if (istable(channel)) then
			out[tostring(channelKey)] = {
				logs = ix.spy.LogStoreReadAll(channel),
				speakerNames = channel.speakerNames or {},
			}
		end
	end

	return out
end

function ix.spy.GetRadioChannelSortIndex(channelKey)
	channelKey = tostring(channelKey or "")

	for index, key in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		if (key == channelKey) then
			return index
		end
	end

	return 99
end

function ix.spy.FlattenRadioInterceptLogsWithChannels(bucket)
	local merged = {}

	if (!istable(bucket) or !bucket.isRadioIntercept) then
		return merged
	end

	for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		local channel = ix.spy.GetRadioInterceptChannel(bucket.channels, channelKey)

		if (istable(channel)) then
			for _, entry in ipairs(channel.logs or {}) do
				if (istable(entry)) then
					merged[#merged + 1] = {
						entry = entry,
						channelKey = channelKey,
					}
				end
			end
		end
	end

	table.sort(merged, function(a, b)
		local stampA = tostring(a.entry.timeStamp or "")
		local stampB = tostring(b.entry.timeStamp or "")

		if (stampA != stampB) then
			return stampA < stampB
		end

		return ix.spy.GetRadioChannelSortIndex(a.channelKey) < ix.spy.GetRadioChannelSortIndex(b.channelKey)
	end)

	return merged
end

function ix.spy.MergeRadioInterceptSpeakerNames(bucket)
	if (!istable(bucket)) then
		return {}
	end

	local merged = ix.spy.NormalizeSpeakerNames(bucket.speakerNames)

	if (!bucket.isRadioIntercept) then
		return merged
	end

	for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		local channel = ix.spy.GetRadioInterceptChannel(bucket.channels, channelKey)
		local names = istable(channel) and channel.speakerNames or {}

		for charID, name in pairs(names) do
			if (isstring(name) and name != "") then
				merged[tostring(charID)] = name
			end
		end
	end

	return merged
end
