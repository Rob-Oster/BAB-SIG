local PLUGIN = PLUGIN

PLUGIN.name = "Haven's Recording Equipment"
PLUGIN.author = "Haven"
PLUGIN.description = "Text based recording equipment."

ix.spy = ix.spy or {}

ix.util.Include("sv_plugin.lua")

ix.config.Add("spyMaxLogEntries", 250, "Reference line count for the storage-fill % shown on local recorders, radio intercept channels, and cassettes. Lines are never silently dropped, but each store has a byte cap — recording stops with a notice when a device is full.", nil, {
	data = {min = 25, max = 2000},
	category = "Tools"
})

ix.config.Add("spyReceiverMaxLogEntries", 5000, "Near-full warning threshold for KRYP receiver (FST-82) intercept files. Lines no longer roll off, but each intercept file has a byte cap and stops accruing when full.", nil, {
	data = {min = 500, max = 50000},
	category = "Tools"
})

ix.config.Add("spyNvsMaxLogEntries", 5000, "Reference line count for the NVS-Modul archive storage-fill %. Archives are never trimmed, but the module has a byte cap and refuses new imports when full.", nil, {
	data = {min = 100, max = 50000},
	category = "Tools"
})

ix.config.Add("spyNvsMaxArchives", 64, "Maximum separate archives per NVS-Modul.", nil, {
	data = {min = 1, max = 256},
	category = "Tools"
})

ix.config.Add("spyDefaultFrequency", "412.5", "Default frequency for new FST-82 transmitters and KRYP intercept receivers.", nil, {
	category = "Tools"
})

ix.config.Add("spyAdhereMaxDistance", 300, "Maximum distance to adhere FUNK-Gerät and DKR-Gerät devices from the player's view.", nil, {
	data = {min = 64, max = 1024},
	category = "Tools"
})

if (SERVER) then
	if (!ix.spy._logReady) then
		ix.log.AddType("spyEquipment", function(client, msg)
			local who = "SYS"

			if (IsValid(client)) then
				local char = client:GetCharacter()
				who = (char and char:GetName() or client:Name())
			end

			return string.format("[Spy Equipment] %s | %s", who, msg)
		end)

		ix.spy._logReady = true
	end

	function ix.spy.EscLog(value)
		return string.gsub(tostring(value or ""), '"', "'")
	end

	function ix.spy.BuildSpyLog(tag, ...)
		local parts = {tag}
		local argc = select("#", ...)

		for i = 1, argc, 2 do
			local key = select(i, ...)
			local value = select(i + 1, ...)

			if (value != nil and value != false and key != nil) then
				if (value == true) then
					parts[#parts + 1] = key .. "=1"
				elseif (isnumber(value)) then
					parts[#parts + 1] = key .. "=" .. tostring(value)
				else
					parts[#parts + 1] = key .. '="' .. ix.spy.EscLog(value) .. '"'
				end
			end
		end

		return table.concat(parts, " ")
	end

	function ix.spy.LogSpy(client, tag, ...)
		if (!IsValid(client) or !client:IsPlayer()) then
			return
		end

		ix.log.Add(client, "spyEquipment", ix.spy.BuildSpyLog(tag, ...))
	end

	function ix.spy.FormatSpyItemRef(item)
		if (!item or !item.GetID) then
			return "item", "?"
		end

		local ref = {
			"item", item.uniqueID or "?",
			"id", item:GetID(),
		}

		if (item.uniqueID == "fst82") then
			ref[#ref + 1] = "label"
			ref[#ref + 1] = item:GetData("deviceName", "")
			ref[#ref + 1] = "freq"
			ref[#ref + 1] = ix.spy.NormalizeFrequency(item:GetData("frequency", ""))
		elseif (item.uniqueID == "kas_band") then
			ref[#ref + 1] = "label"
			ref[#ref + 1] = item:GetData("label", "")
		end

		return unpack(ref)
	end

	function ix.spy.FormatSpyReceiverRef(receiver)
		if (!ix.spy.IsSpyReceiver(receiver)) then
			return "receiver", "?"
		end

		local freq = ix.spy.NormalizeFrequency(
			ix.spy.IsSpyReceiverEntity(receiver) and receiver:GetFrequency() or receiver:GetData("frequency", "")
		)

		return "receiver", ix.spy.GetReceiverID(receiver),
			"kind", ix.spy.IsSpyReceiverEntity(receiver) and "a3" or "kryp08",
			"freq", freq,
			"armed", ix.spy.GetReceiverEnabled(receiver) and 1 or 0
	end

	function ix.spy.FormatSpyLogSourceRef(source, deviceKey)
		if (!source) then
			return "source", "?"
		end

		if (ix.spy.IsLogSourceReceiver(source)) then
			return "receiver", ix.spy.GetReceiverID(source),
				"file", tostring(deviceKey or ""),
				"kind", ix.spy.IsSpyReceiverEntity(source) and "a3" or "kryp08"
		end

		if (source.uniqueID == "nvs_modul") then
			local archives = source:GetData("archives", {})
			local archive = archives[tostring(deviceKey or "")]

			return "nvs", source:GetID(),
				"archive", tostring(deviceKey or ""),
				"name", archive and ix.spy.GetNvsArchiveDisplayName(archive, deviceKey) or ""
		end

		if (source.uniqueID == "kas_band") then
			return "tape", source:GetID(), "label", source:GetData("label", "")
		end

		return "item", source.uniqueID, "id", source:GetID()
	end
end
