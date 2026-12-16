local PLUGIN = PLUGIN

local SPEECH_TO_RADIO = {
	ic = "radio",
	w = "radio_whisper",
	y = "radio_yell",
	scream = "radio_scream"
}

local function stationLang(client)
	if (!IsValid(client) or !client.GetCharacter) then
		return nil
	end

	local character = client:GetCharacter()

	if (!character) then
		return nil
	end

	if (character.GetDefaultSpeakLanguage) then
		local def = tostring(character:GetDefaultSpeakLanguage() or ""):Trim()

		if (def != "") then
			return def
		end
	end

	return nil
end

local function stationFluency(client, langID)
	if (!langID or !IsValid(client) or !client.GetCharacter) then
		return 0
	end

	local character = client:GetCharacter()

	if (character and character.GetEffectiveLanguageFluency) then
		return tonumber(character:GetEffectiveLanguageFluency(langID)) or 0
	end

	return 0
end

function PLUGIN:NotifyStationsOfRadio(sourceClient, chatType, text, radioData, skipEnt)
	if (!istable(radioData)) then
		return
	end

	for _, ent in ipairs(ents.FindByClass("ix_superradio")) do
		if (!IsValid(ent) or ent == skipEnt or !ent:GetEnabled()) then
			continue
		end

		if (!self:FreqMatch(radioData.freq, ent:GetFrequency())) then
			continue
		end

		if (!self:ChannelMatch(radioData.chan, ent:GetChannel(), false, radioData.broadcast == true)) then
			continue
		end

		self:StationPlay(ent, chatType, text, radioData, sourceClient)
	end
end

function PLUGIN:StationPlay(ent, radioChatType, text, radioData, sourceClient)
	local eavesdropType, range = self:GetStationPlayback(radioChatType)
	local data = {
		islStation = true,
		stationIndex = ent:EntIndex(),
		stationRange = range,
		quiet = false,
		walkie = false,
		lang = radioData.lang,
		speakerFluency = tonumber(radioData.speakerFluency) or stationFluency(sourceClient, radioData.lang),
		charName = radioData.charName or radioData.callsign or (IsValid(sourceClient) and sourceClient:Name()) or "A voice",
		callsign = nil,
		faction = radioData.faction
	}

	ix.chat.Send(IsValid(sourceClient) and sourceClient or nil, eavesdropType, text, false, nil, data)
end

function PLUGIN:StationTransmit(ent, speaker, radioChatType, text)
	if (!IsValid(ent) or !IsValid(speaker) or !ent:GetEnabled()) then
		return
	end

	local langID = stationLang(speaker)
	local factionUID = ""
	local character = speaker:GetCharacter()

	if (character and character.GetFaction) then
		local faction = ix.faction.Get(character:GetFaction())

		if (istable(faction) and isstring(faction.uniqueID)) then
			factionUID = faction.uniqueID
		end
	end

	local radioData = {
		repeater = false,
		broadcast = false,
		callsign = speaker:Name(),
		charName = speaker:Name(),
		walkie = false,
		lrange = true,
		freq = ent:GetFrequency(),
		chan = ent:GetChannel(),
		lang = langID,
		speakerFluency = stationFluency(speaker, langID),
		fromStationIndex = ent:EntIndex(),
		faction = factionUID
	}

	ix.chat.Send(speaker, radioChatType, text, nil, nil, radioData)
	hook.Run("RadioExtendedTransmitted", speaker, radioChatType, text, radioData, nil, ent)
end

function PLUGIN:DeliverRemoteRadio(payload)
	local chatType = tostring(payload.chatType or "radio")
	local allowed = {
		radio = true,
		radio_whisper = true,
		radio_yell = true,
		radio_scream = true
	}

	if (!allowed[chatType]) then
		chatType = "radio"
	end

	local text = tostring(payload.text or "")

	if (text == "") then
		return
	end

	local radioData = {
		islRemote = true,
		repeater = false,
		broadcast = payload.broadcast == true,
		callsign = tostring(payload.callsign or payload.charName or "A voice"),
		charName = tostring(payload.charName or payload.callsign or "A voice"),
		walkie = payload.walkie == true,
		lrange = true,
		freq = tostring(payload.freq or "100.0"),
		chan = tostring(payload.chan or "1"),
		lang = (isstring(payload.lang) and payload.lang != "") and payload.lang or nil,
		speakerFluency = tonumber(payload.speakerFluency) or 0,
		faction = tostring(payload.faction or "")
	}

	ix.chat.Send(nil, chatType, text, false, nil, radioData)
	self:NotifyStationsOfRadio(nil, chatType, text, radioData, nil)
end

function PLUGIN:RadioExtendedTransmitted(client, chatType, text, radioData, item, skipEnt)
	self:NotifyStationsOfRadio(client, chatType, text, radioData, skipEnt)
end

function PLUGIN:PlayerMessageSend(speaker, chatType, text, bAnonymous, receivers, rawText)
	if (rawText == nil or !IsValid(speaker)) then
		return
	end

	local radioChatType = SPEECH_TO_RADIO[chatType]

	if (!radioChatType) then
		return
	end

	local range = ix.config.Get("chatRange", 280)

	for _, ent in ipairs(ents.FindByClass("ix_superradio")) do
		if (!IsValid(ent) or !ent:GetEnabled()) then
			continue
		end

		if (speaker:GetPos():Distance(ent:GetPos()) <= range) then
			self:StationTransmit(ent, speaker, radioChatType, text)
		end
	end
end
