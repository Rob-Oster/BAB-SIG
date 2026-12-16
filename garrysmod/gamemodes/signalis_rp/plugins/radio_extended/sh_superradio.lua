local PLUGIN = PLUGIN

-- handheld_radio is not in this list in sh_plugin.lua; commands collect it separately.
local SUPER_RADIO_TYPES = {
	"handheld_radio",
	"walkietalkie",
	"longrange",
	"superradio",
	"duplexradio",
	"duplexwalkie",
	"hybridradio",
	"hybridwalkie"
}

ix.config.Add("islSuperRadioEntityRange", 280, "How close you must be to an ix_superradio station for it to count as an inter-server uplink for /radio. The station also mics IC speech within chatRange.", nil, {
	data = {min = 64, max = 2048},
	category = "Extended Radio"
})

function PLUGIN:IsSuperRadioItem(item)
	if (!istable(item)) then
		return false
	end

	if (item.superRadio == true) then
		return true
	end

	if (item.GetData and item:GetData("superRadio", false) == true) then
		return true
	end

	return false
end

function PLUGIN:GetCharacterRadioItems(character)
	local found = {}

	if (!character) then
		return found
	end

	local inventory = character:GetInventory()

	if (!inventory) then
		return found
	end

	for _, uniqueID in ipairs(SUPER_RADIO_TYPES) do
		local items = inventory:GetItemsByUniqueID(uniqueID, true)

		if (items) then
			for _, item in pairs(items) do
				found[#found + 1] = item
			end
		end
	end

	return found
end

function PLUGIN:GetActiveRadioItem(client)
	if (!IsValid(client) or !client.GetCharacter) then
		return nil
	end

	local character = client:GetCharacter()

	if (!character) then
		return nil
	end

	for _, item in ipairs(self:GetCharacterRadioItems(character)) do
		if (item:GetData("enabled", false) and item:GetData("active", false)) then
			return item
		end
	end

	return nil
end

function PLUGIN:FindNearbySuperRadioEntity(client)
	if (!IsValid(client)) then
		return nil
	end

	local range = ix.config.Get("islSuperRadioEntityRange", 280)

	for _, ent in ipairs(ents.FindInSphere(client:GetPos(), range)) do
		if (IsValid(ent) and ent.superRadio) then
			if (ent.GetEnabled and !ent:GetEnabled()) then
				continue
			end

			return ent
		end
	end

	return nil
end

-- Active ITEM.superRadio, or standing next to an enabled ix_superradio uplink.
function PLUGIN:GetSuperRadioTransmitSource(client)
	local item = self:GetActiveRadioItem(client)

	if (item and self:IsSuperRadioItem(item)) then
		return item, "item"
	end

	local ent = self:FindNearbySuperRadioEntity(client)

	if (ent) then
		return ent, "entity"
	end

	return nil
end

local function freqMatch(a, b)
	local na, nb = tonumber(a), tonumber(b)

	if (na and nb) then
		return na == nb
	end

	return tostring(a or "") == tostring(b or "")
end

local function channelMatch(txChan, listenChan, scanning, broadcasting)
	if (broadcasting or scanning) then
		return true
	end

	return tostring(txChan or "1") == tostring(listenChan or "1")
end

function PLUGIN:FreqMatch(a, b)
	return freqMatch(a, b)
end

function PLUGIN:ChannelMatch(txChan, listenChan, scanning, broadcasting)
	return channelMatch(txChan, listenChan, scanning, broadcasting)
end

function PLUGIN:GetStationPlayback(radioChatType)
	local chatRange = ix.config.Get("chatRange", 280)

	if (radioChatType == "radio_whisper") then
		return "radio_eavesdrop_whisper", chatRange * 0.25
	end

	if (radioChatType == "radio_yell") then
		return "radio_eavesdrop_yell", chatRange * 2
	end

	if (radioChatType == "radio_scream") then
		return "radio_eavesdrop_scream", chatRange * ix.config.Get("chatRangeMultScream", 4)
	end

	return "radio_eavesdrop", chatRange
end

function PLUGIN:ListenerCanReceiveSuperRadio(listener, data)
	if (!IsValid(listener) or !listener.GetCharacter) then
		return false
	end

	local character = listener:GetCharacter()

	if (!character) then
		return false
	end

	local txFreq = tostring(data.freq or "100.0")
	local txChan = tostring(data.chan or "1")
	local broadcasting = data.broadcast == true

	for _, item in ipairs(self:GetCharacterRadioItems(character)) do
		if (!item:GetData("enabled", false) or !self:IsSuperRadioItem(item)) then
			continue
		end

		local listenFreq = item:GetData("duplex", item.duplex) and item:GetData("listenfrequency", item:GetData("frequency", "100.0")) or item:GetData("frequency", "100.0")
		local listenChan = item:GetData("channel", "1")
		local scanning = item:GetData("scanning", false) or character:GetData("scanning", false)

		if (freqMatch(txFreq, listenFreq) and channelMatch(txChan, listenChan, scanning, broadcasting)) then
			return true
		end
	end

	-- Nearby stations play received traffic themselves (whisper/talk/yell/scream range).
	return false
end

if (SERVER) then
	function PLUGIN:SaveSuperRadios()
		local data = {}

		for _, v in ipairs(ents.FindByClass("ix_superradio")) do
			if (IsValid(v)) then
				data[#data + 1] = {
					v:GetPos(),
					v:GetAngles(),
					v:GetEnabled(),
					v:GetFrequency(),
					v:GetChannel()
				}
			end
		end

		ix.data.Set("superRadios", data)
	end

	function PLUGIN:LoadSuperRadios()
		for _, v in ipairs(ix.data.Get("superRadios") or {}) do
			local ent = ents.Create("ix_superradio")

			if (!IsValid(ent)) then
				continue
			end

			ent:SetPos(v[1])
			ent:SetAngles(v[2])
			ent:Spawn()
			ent:SetEnabled(v[3] != false)
			ent:SetFrequency(tostring(v[4] or "100.0"))
			ent:SetChannel(tostring(v[5] or "1"))
		end
	end
end

ix.command.Add("SuperRadioConfigure", {
	description = "Set frequency and channel on the super-radio uplink you are looking at.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		bit.bor(ix.type.string, ix.type.optional)
	},
	OnRun = function(self, client, freq, chan)
		local ent = client:GetEyeTrace().Entity

		if (!IsValid(ent) or !ent.superRadio) then
			return "Look at a super radio station (ix_superradio)."
		end

		freq = string.Trim(tostring(freq or ""))
		chan = string.Trim(tostring(chan or "1"))

		if (freq == "" or !tonumber(freq)) then
			return "Frequency must be a number such as 100.0"
		end

		if (chan == "") then
			chan = "1"
		end

		ent:SetFrequency(freq)
		ent:SetChannel(chan)
		client:Notify("Super radio station set to " .. freq .. " MHz channel " .. chan .. ".")
	end
})

ix.command.Add("SuperRadioToggle", {
	description = "Enable or disable the super radio station you are looking at.",
	adminOnly = true,
	OnRun = function(self, client)
		local ent = client:GetEyeTrace().Entity

		if (!IsValid(ent) or !ent.superRadio) then
			return "Look at a super radio station (ix_superradio)."
		end

		ent:SetEnabled(!ent:GetEnabled())
		client:Notify("Super radio station is now " .. (ent:GetEnabled() and "on" or "off") .. ".")
	end
})
