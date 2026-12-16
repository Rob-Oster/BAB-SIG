ix.spy = ix.spy or {}

ix.spy.RADIO_ITEM_UNIQUE_IDS = {
	handheld_radio = true,
	walkietalkie = true,
	longrange = true,
	duplexradio = true,
	duplexwalkie = true,
	hybridradio = true,
	hybridwalkie = true,
}

function ix.spy.FrequencyHasActiveRadios(freq)
	freq = ix.spy.NormalizeFrequency(freq)

	for _, item in pairs(ix.item.instances) do
		if (!istable(item) or !item.GetData or !item.uniqueID) then
			continue
		end

		if (!ix.spy.RADIO_ITEM_UNIQUE_IDS[item.uniqueID]) then
			continue
		end

		if (item:GetData("enabled", false) != true) then
			continue
		end

		local itemFreq = ix.spy.NormalizeFrequency(item:GetData("frequency", ""))

		if (ix.spy.FrequenciesMatch(freq, itemFreq)) then
			return true
		end
	end

	return false
end

function ix.spy.AppendRadioIntercept(receiver, freq, channelKey, entry)
	if (!ix.spy.IsSpyReceiver(receiver) or !istable(entry)) then
		return
	end

	freq = ix.spy.NormalizeFrequency(freq)
	channelKey = tostring(channelKey or "1")
	local sourceKey = ix.spy.GetRadioInterceptKey(freq)
	local devices = ix.spy.GetReceiverDevices(receiver)
	local budget = ix.spy.GetReceiverByteBudget(receiver)

	if (ix.spy.CountReceiverDeviceBytes(devices) >= budget) then
		ix.spy.RestripWorldItem(receiver) -- GetDevices restored the shadow; don't leave it heavy

		return -- receiver storage full across all intercept files
	end

	local bucket = ix.spy.EnsureRadioInterceptBucket(devices[sourceKey], freq)
	local channel = bucket.channels[channelKey] or {
		logs = {},
		speakerNames = {},
	}

	if (!ix.spy.LogStoreAppend(channel, entry, nil, nil, budget)) then
		ix.spy.RestripWorldItem(receiver)

		return -- channel full (byte budget); stop accruing rather than corrupt the save
	end

	bucket.channels[channelKey] = channel
	bucket.lastSeen = os.time()

	devices[sourceKey] = bucket
	ix.spy.SetReceiverDevices(receiver, devices)
end

function ix.spy.ProcessRadioInterceptCapture(speaker, chatType, text, anonymous, data)
	if (!IsValid(speaker) or !ix.spy.IsTunedRadioChatType(chatType)) then
		return
	end

	data = istable(data) and data or {}

	if (ix.spy.IsSignLanguageUid(data.lang)) then
		return
	end

	local freq = data.freq

	if (!freq and speaker:GetCharacter()) then
		freq = speaker:GetCharacter():GetData("frequency")
	end

	if (!freq or freq == "") then
		return
	end

	freq = ix.spy.NormalizeFrequency(freq)
	local entry = ix.spy.BuildLogEntry(speaker, chatType, text, anonymous, data)

	if (!entry) then
		return
	end

	entry.radioFreq = freq
	entry.radioChannel = ix.spy.GetRadioChannelBucketKey(data, speaker)

	ix.spy.ForEachActiveReceiver(function(receiver)
		if (!ix.spy.GetReceiverEnabled(receiver)) then
			return
		end

		if (ix.spy.FrequenciesMatch(ix.spy.GetReceiverFrequency(receiver), freq)) then
			ix.spy.AppendRadioIntercept(receiver, freq, entry.radioChannel, entry)
		end
	end)
end

function ix.spy.StagePendingChatData(speaker, data)
	if (!IsValid(speaker)) then
		return
	end

	ix.spy._pendingChatData = ix.spy._pendingChatData or {}
	ix.spy._pendingChatData[speaker] = istable(data) and data or {}
end

function ix.spy.ConsumePendingChatData(speaker)
	if (!IsValid(speaker) or !ix.spy._pendingChatData) then
		return
	end

	local data = ix.spy._pendingChatData[speaker]
	ix.spy._pendingChatData[speaker] = nil

	return data
end

function ix.spy.ChatSendCapture(speaker, chatType, text, bAnonymous, receivers, data)
	data = istable(data) and data or {}
	chatType = string.lower(tostring(chatType or ""))

	if (IsValid(speaker)) then
		ix.spy.StagePendingChatData(speaker, data)

		if (ix.spy.IsTunedRadioChatType(chatType)) then
			ix.spy.ProcessRadioInterceptCapture(speaker, chatType, text, bAnonymous, data)
		elseif (ix.spy.IsRadioEavesdropChatType(chatType)) then
			ix.spy.ProcessChatCapture(speaker, chatType, text, bAnonymous, data)
			ix.spy._listenerCaptureFromSend = ix.spy._listenerCaptureFromSend or {}
			ix.spy._listenerCaptureFromSend[speaker] = true
		end
	end

	return ix.spy._chatSendBase(speaker, chatType, text, bAnonymous, receivers, data)
end

function ix.spy.InstallChatSendDataCapture()
	if (!SERVER) then
		return
	end

	if (ix.chat.Send == ix.spy.ChatSendCapture) then
		return
	end

	-- install once. re-assigning on the later boot hooks orphans anything that
	-- wrapped ix.chat.Send after us (languages), killing it until a command re-routes.
	if (isfunction(ix.spy._chatSendBase)) then
		return
	end

	ix.spy._chatSendBase = ix.chat.Send
	ix.chat.Send = ix.spy.ChatSendCapture
end

hook.Add("InitializedPlugins", "ixSpyCaptureRadioChatData", function()
	ix.spy.InstallChatSendDataCapture()
end, -100)

hook.Add("InitPostEntity", "ixSpyCaptureRadioChatData", function()
	ix.spy.InstallChatSendDataCapture()
end, -100)

timer.Simple(0, function()
	ix.spy.InstallChatSendDataCapture()
end)
