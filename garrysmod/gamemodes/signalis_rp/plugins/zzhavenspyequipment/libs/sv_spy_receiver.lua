ix.spy.receiverRegistry = ix.spy.receiverRegistry or {}

function ix.spy.RegisterReceiverEntity(receiver)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	local receiverID = receiver:GetReceiverID()

	if (receiverID == "") then
		return
	end

	ix.spy.receiverRegistry[receiverID] = receiver
end

function ix.spy.UnregisterReceiverEntity(receiver)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	local receiverID = receiver:GetReceiverID()

	if (receiverID != "" and ix.spy.receiverRegistry[receiverID] == receiver) then
		ix.spy.receiverRegistry[receiverID] = nil
	end
end

function ix.spy.SaveReceiverSource(receiver)
	if (!ix.spy.IsSpyReceiver(receiver) or ix.shuttingDown) then
		return
	end

	if (!ix.spy.IsSpyReceiverEntity(receiver)) then
		return
	end

	-- every save serializes ALL A3 stores (megabytes of blocking JSON); coalesce bursts.
	-- first change schedules one save; the 600s autosave/shutdown SaveData covers the rest
	if (timer.Exists("ixSpyReceiverSaveFlush")) then
		return
	end

	timer.Create("ixSpyReceiverSaveFlush", 15, 1, function()
		local plugin = ix.plugin.Get("zzhavenspyequipment")

		if (plugin and plugin.SaveSpyReceivers and !ix.shuttingDown) then
			plugin:SaveSpyReceivers()
		end
	end)
end

ix.spy.SaveReceiverEntity = ix.spy.SaveReceiverSource

function ix.spy.GetReceiverFrozenState(receiver)
	local phys = IsValid(receiver) and receiver:GetPhysicsObject() or nil

	if (!IsValid(phys)) then
		return false
	end

	return !phys:IsMotionEnabled()
end

function ix.spy.ApplyReceiverFrozenState(receiver, isFrozen)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	local phys = receiver:GetPhysicsObject()

	if (!IsValid(phys)) then
		return
	end

	phys:EnableMotion(isFrozen != true)

	if (isFrozen) then
		phys:Sleep()
	else
		receiver:PhysWake()
	end
end

function ix.spy.AppendReceiverIntercept(receiver, sourceKey, sourceName, entry)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	sourceKey = tostring(sourceKey or "")
	local devices = ix.spy.GetReceiverDevices(receiver)
	local budget = ix.spy.GetReceiverByteBudget(receiver)

	if (ix.spy.CountReceiverDeviceBytes(devices) >= budget) then
		ix.spy.RestripWorldItem(receiver) -- GetDevices restored the shadow; don't leave it heavy

		return -- receiver storage full across all intercept files
	end

	local bucket = devices[sourceKey] or {
		name = sourceName,
		logs = {},
		lastSeen = os.time(),
	}

	bucket.name = sourceName
	bucket.lastSeen = os.time()

	if (!ix.spy.LogStoreAppend(bucket, entry, nil, nil, budget)) then
		ix.spy.RestripWorldItem(receiver)

		return -- intercept file full (byte budget); stop accruing rather than corrupt the save
	end

	devices[sourceKey] = bucket
	ix.spy.SetReceiverDevices(receiver, devices)
end

function ix.spy.SetReceiverDeviceAlias(receiver, deviceKey, alias, client)
	deviceKey = tostring(deviceKey or "")
	local devices = ix.spy.NormalizeReceiverDevices(ix.spy.GetReceiverDevices(receiver))
	local bucket, devices, resolvedKey = ix.spy.GetReceiverDeviceBucket(devices, deviceKey)

	if (!istable(bucket)) then
		return false
	end

	deviceKey = resolvedKey

	local oldAlias = bucket.alias or bucket.name or deviceKey
	alias = string.Trim(tostring(alias or "")):sub(1, 48)

	if (alias == "") then
		bucket.alias = nil
	else
		bucket.alias = alias
	end

	devices[deviceKey] = bucket
	ix.spy.SetReceiverDevices(receiver, devices)
	ix.spy.SaveReceiverSource(receiver)

	if (IsValid(client)) then
		if (alias == "") then
			client:Notify("Intercept file name reset to transmitter label.")
		else
			client:Notify("Intercept file renamed to \"" .. alias .. "\".")
		end

		ix.spy.LogSpy(client, "set_intercept_alias",
			ix.spy.FormatSpyReceiverRef(receiver),
			"file", deviceKey,
			"from", oldAlias,
			"to", alias != "" and alias or (bucket.name or deviceKey))
		ix.spy.OpenReceiverBrowserForClient(client, receiver)
	end

	return true
end

function ix.spy.ClearReceiverDeviceLogs(receiver, deviceKey, client)
	deviceKey = tostring(deviceKey or "")
	local devices = ix.spy.NormalizeReceiverDevices(ix.spy.GetReceiverDevices(receiver))
	local bucket, devices, resolvedKey = ix.spy.GetReceiverDeviceBucket(devices, deviceKey)

	if (!istable(bucket)) then
		return false
	end

	deviceKey = resolvedKey
	local displayName = ix.spy.GetReceiverDeviceDisplayName(bucket, deviceKey)
	local lineCount = bucket.isRadioIntercept and ix.spy.CountRadioInterceptLogs(bucket) or ix.spy.LogStoreCount(bucket)

	if (bucket.isRadioIntercept) then
		for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
			local channel = ix.spy.GetRadioInterceptChannel(bucket.channels, channelKey)

			if (istable(channel)) then
				ix.spy.LogStoreClear(channel)
				channel.speakerNames = {}
			end
		end

		bucket.speakerNames = {}
	else
		ix.spy.LogStoreClear(bucket)
		bucket.speakerNames = {}
	end

	devices[deviceKey] = bucket
	ix.spy.SetReceiverDevices(receiver, devices)
	ix.spy.SaveReceiverSource(receiver)

	if (IsValid(client)) then
		client:Notify("Intercept file contents cleared.")
		ix.spy.LogSpy(client, "clear_intercept_file",
			ix.spy.FormatSpyReceiverRef(receiver),
			"file", deviceKey,
			"name", displayName,
			"lines", lineCount)
		ix.spy.OpenReceiverBrowserForClient(client, receiver)
	end

	return true
end

function ix.spy.ClearReceiverDevice(receiver, deviceKey, client)
	deviceKey = tostring(deviceKey or "")
	local devices = ix.spy.NormalizeReceiverDevices(ix.spy.GetReceiverDevices(receiver))

	deviceKey = select(3, ix.spy.GetReceiverDeviceBucket(devices, deviceKey))

	if (deviceKey == "" or deviceKey == "nil") then
		return false
	end

	local bucket = devices[deviceKey]
	local displayName = bucket and ix.spy.GetReceiverDeviceDisplayName(bucket, deviceKey) or deviceKey

	devices[deviceKey] = nil
	ix.spy.SetReceiverDevices(receiver, devices)
	ix.spy.SaveReceiverSource(receiver)

	if (IsValid(client)) then
		client:Notify("Intercept file deleted from index.")
		ix.spy.LogSpy(client, "delete_intercept_file",
			ix.spy.FormatSpyReceiverRef(receiver),
			"file", deviceKey,
			"name", displayName)
		ix.spy.OpenReceiverBrowserForClient(client, receiver)
	end

	return true
end

function ix.spy.ClearReceiverIntercepts(receiver, client)
	if (!ix.spy.IsSpyReceiver(receiver)) then
		return false
	end

	ix.spy.SetReceiverDevices(receiver, {})
	ix.spy.SaveReceiverSource(receiver)

	if (IsValid(client)) then
		client:Notify("All intercepted transmitter logs cleared.")
		ix.spy.LogSpy(client, "clear_intercept_index", ix.spy.FormatSpyReceiverRef(receiver))
	end

	return true
end

function ix.spy.GetReceiverLogSnapshot(receiver, sourceKey)
	if (!ix.spy.IsSpyReceiver(receiver) or !sourceKey) then
		return
	end

	local devices = ix.spy.GetReceiverDevices(receiver)
	local bucket = devices[tostring(sourceKey)]

	if (!istable(bucket)) then
		return
	end

	if (bucket.isRadioIntercept) then
		local count = ix.spy.CountRadioInterceptLogs(bucket)

		if (count <= 0) then
			return
		end

		return {
			logs = ix.spy.FlattenRadioInterceptLogs(bucket),
			speakerNames = ix.spy.MergeRadioInterceptSpeakerNames(bucket),
			label = ix.spy.GetReceiverDeviceDisplayName(bucket, sourceKey),
			sourceLabel = bucket.name or "",
		}
	end

	if (ix.spy.LogStoreCount(bucket) == 0) then
		return
	end

	return {
		logs = ix.spy.LogStoreReadAll(bucket),
		speakerNames = bucket.speakerNames or {},
		label = ix.spy.GetReceiverDeviceDisplayName(bucket, sourceKey),
		sourceLabel = bucket.name or "",
	}
end

function ix.spy.ClearReceiverLogSnapshot(receiver, sourceKey)
	if (!ix.spy.IsSpyReceiver(receiver) or !sourceKey) then
		return false
	end

	local deviceKey = tostring(sourceKey)
	local devices = ix.spy.GetReceiverDevices(receiver)
	local bucket = devices[deviceKey]

	if (!istable(bucket)) then
		return false
	end

	if (bucket.isRadioIntercept) then
		for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
			local channel = ix.spy.GetRadioInterceptChannel(bucket.channels, channelKey)

			if (istable(channel)) then
				ix.spy.LogStoreClear(channel)
				channel.speakerNames = {}
			end
		end

		bucket.speakerNames = {}
	else
		ix.spy.LogStoreClear(bucket)
		bucket.speakerNames = {}
	end

	devices[deviceKey] = bucket
	ix.spy.SetReceiverDevices(receiver, devices)
	ix.spy.SaveReceiverSource(receiver)

	return true
end

function PLUGIN:SaveSpyReceivers()
	local receivers = {}

	for _, className in ipairs({ix.spy.RECEIVER_CLASS, ix.spy.RECEIVER_LEGACY_CLASS}) do
		for _, receiver in ipairs(ents.FindByClass(className)) do
			if (ix.spy.IsSpyReceiverEntity(receiver)) then
				receivers[#receivers + 1] = {
					receiverID = receiver:GetReceiverID(),
					pos = receiver:GetPos(),
					ang = receiver:GetAngles(),
					frequency = ix.spy.GetReceiverFrequency(receiver),
					enabled = ix.spy.GetReceiverEnabled(receiver),
					devices = ix.spy.GetReceiverDevices(receiver),
					isFrozen = ix.spy.GetReceiverFrozenState(receiver),
					radioLogMerged = ix.spy.GetReceiverRadioLogMerged(receiver),
				}
			end
		end
	end

	self:SetData({
		receivers = receivers,
	})
end

function PLUGIN:LoadSpyReceivers()
	local data = self:GetData() or {}
	local receivers = data.receivers

	if (!istable(receivers) or #receivers == 0) then
		local legacy = ix.data.Get("spyKrypReceivers")

		if (istable(legacy) and #legacy > 0) then
			receivers = legacy
		else
			receivers = {}
		end
	end

	for _, row in ipairs(receivers) do
		if (!istable(row) or !isvector(row.pos) or !isangle(row.ang)) then
			continue
		end

		local receiver = ents.Create(ix.spy.RECEIVER_CLASS)

		if (!IsValid(receiver)) then
			continue
		end

		receiver:SetPos(row.pos)
		receiver:SetAngles(row.ang)
		receiver.ixSpyReceiverID = tostring(row.receiverID or "")

		local rowDevices = istable(row.devices) and row.devices or {}
		ix.spy.TrimReceiverDeviceLogs(rowDevices)
		receiver.ixSpyDevices = rowDevices

		receiver.ixSpyRadioLogMerged = row.radioLogMerged == true
		receiver:Spawn()
		receiver:Activate()
		receiver:SetFrequency(row.frequency or ix.config.Get("spyDefaultFrequency", "412.5"))
		receiver:SetEnabled(row.enabled == true)
		ix.spy.ApplyReceiverAppearance(receiver)
		ix.spy.ApplyReceiverFrozenState(receiver, row.isFrozen == true)
	end
end

function PLUGIN:SaveData()
	timer.Remove("ixSpyReceiverSaveFlush")
	self:SaveSpyReceivers()
end

function PLUGIN:LoadData()
	self:LoadSpyReceivers()
end

hook.Add("PhysgunDrop", "ixSpyKrypReceiver", function(client, ent)
	if (!ix.spy.IsSpyReceiverEntity(ent)) then
		return
	end

	timer.Simple(0, function()
		if (IsValid(ent)) then
			ix.spy.SaveReceiverSource(ent)
		end
	end)
end)
