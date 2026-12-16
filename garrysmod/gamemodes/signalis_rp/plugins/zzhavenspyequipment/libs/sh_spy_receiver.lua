ix.spy = ix.spy or {}

ix.spy.RECEIVER_CLASS = "ix_spy_kryp_a3"
ix.spy.RECEIVER_LEGACY_CLASS = "ix_spy_kryp_receiver"
ix.spy.RECEIVER_ITEM_ID = "kryp_08"
ix.spy.RECEIVER_USE_RANGE = 128

function ix.spy.GenerateReceiverID()
	return string.format("rx_%d_%d", os.time(), math.random(1000, 9999))
end

function ix.spy.IsSpyReceiverEntity(ent)
	if (!IsValid(ent)) then
		return false
	end

	local class = ent:GetClass()

	return class == ix.spy.RECEIVER_CLASS or class == ix.spy.RECEIVER_LEGACY_CLASS
end

function ix.spy.IsSpyReceiverItem(item)
	return istable(item) and item.uniqueID == ix.spy.RECEIVER_ITEM_ID
end

function ix.spy.IsSpyReceiver(source)
	return ix.spy.IsSpyReceiverEntity(source) or ix.spy.IsSpyReceiverItem(source)
end

function ix.spy.IsLogSourceReceiver(source)
	return ix.spy.IsSpyReceiver(source)
end

function ix.spy.GetReceiverID(source)
	if (ix.spy.IsSpyReceiverEntity(source)) then
		return tostring(source:GetReceiverID() or "")
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		return tostring(source:GetData("receiverID", ""))
	end

	return ""
end

function ix.spy.GetReceiverFrequency(source)
	if (ix.spy.IsSpyReceiverEntity(source)) then
		return ix.spy.NormalizeFrequency(source:GetFrequency())
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		return source:GetFrequency()
	end

	return ix.spy.NormalizeFrequency(ix.config.Get("spyDefaultFrequency", "412.5"))
end

function ix.spy.GetReceiverEnabled(source)
	if (ix.spy.IsSpyReceiverEntity(source)) then
		return source:GetEnabled()
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		return source:GetEnabled()
	end

	return false
end

function ix.spy.SetReceiverEnabled(source, state)
	state = state == true

	if (ix.spy.IsSpyReceiverEntity(source)) then
		source:SetEnabled(state)
		ix.spy.ApplyReceiverAppearance(source)

		return
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		source:SetEnabled(state)
		ix.spy.ApplyReceiverItemAppearance(source)
	end
end

function ix.spy.GetReceiverDevices(source)
	if (ix.spy.IsSpyReceiverEntity(source)) then
		return source:GetDevices()
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		return source:GetDevices()
	end

	return {}
end

function ix.spy.SetReceiverDevices(source, devices)
	devices = ix.spy.NormalizeReceiverDevices(devices)

	if (ix.spy.IsSpyReceiverEntity(source)) then
		source:SetDevices(devices)

		return
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		source:SetDevices(devices)
	end
end

function ix.spy.GetReceiverRadioLogMerged(source)
	if (ix.spy.IsSpyReceiverEntity(source)) then
		return source.radioLogMerged == true
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		return source:GetData("radioLogMerged", false) == true
	end

	return false
end

function ix.spy.SetReceiverRadioLogMerged(source, merged)
	if (!ix.spy.IsSpyReceiver(source)) then
		return false
	end

	merged = merged == true

	if (ix.spy.IsSpyReceiverEntity(source)) then
		source.radioLogMerged = merged
		ix.spy.SaveReceiverSource(source)

		return true
	end

	if (ix.spy.IsSpyReceiverItem(source)) then
		source:SetData("radioLogMerged", merged)

		return true
	end

	return false
end

function ix.spy.PlayerCanAccessReceiver(client, receiver)
	if (!IsValid(client) or !ix.spy.IsSpyReceiver(receiver)) then
		return false
	end

	if (ix.spy.IsSpyReceiverItem(receiver)) then
		return ix.spy.PlayerCanAccessItem(client, receiver)
	end

	if (client:GetPos():DistToSqr(receiver:GetPos()) > ix.spy.RECEIVER_USE_RANGE * ix.spy.RECEIVER_USE_RANGE) then
		return client:IsAdmin()
	end

	return true
end

function ix.spy.PlayerCanAccessLogSource(client, source)
	if (ix.spy.IsLogSourceReceiver(source)) then
		return ix.spy.PlayerCanAccessReceiver(client, source)
	end

	return ix.spy.PlayerCanAccessItem(client, source)
end

function ix.spy.FindReceiverItemByID(receiverID)
	receiverID = tostring(receiverID or "")

	if (receiverID == "") then
		return
	end

	for _, item in pairs(ix.item.instances) do
		if (ix.spy.IsSpyReceiverItem(item) and item:GetReceiverID() == receiverID) then
			return item
		end
	end
end

function ix.spy.ResolveLogSource(itemID, receiverID)
	itemID = tonumber(itemID)

	if (!itemID or itemID <= 0) then
		itemID = nil
	end

	receiverID = tostring(receiverID or "")

	if (receiverID == "") then
		receiverID = nil
	end

	if (receiverID) then
		local receiver = ix.spy.GetReceiverByID(receiverID)

		if (ix.spy.IsSpyReceiver(receiver)) then
			return receiver, "receiver"
		end

		return
	end

	local item = ix.spy.GetItemInstance(itemID)

	if (item) then
		return item, "item"
	end
end

function ix.spy.GetReceiverByID(receiverID)
	receiverID = tostring(receiverID or "")

	if (receiverID == "") then
		return
	end

	if (ix.spy.receiverRegistry and ix.spy.receiverRegistry[receiverID] and ix.spy.IsSpyReceiverEntity(ix.spy.receiverRegistry[receiverID])) then
		return ix.spy.receiverRegistry[receiverID]
	end

	for _, className in ipairs({ix.spy.RECEIVER_CLASS, ix.spy.RECEIVER_LEGACY_CLASS}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (ix.spy.IsSpyReceiverEntity(ent) and ent:GetReceiverID() == receiverID) then
				if (SERVER and ix.spy.RegisterReceiverEntity) then
					ix.spy.RegisterReceiverEntity(ent)
				end

				return ent
			end
		end
	end

	return ix.spy.FindReceiverItemByID(receiverID)
end

function ix.spy.NormalizeReceiverDevices(devices)
	local normalized = {}

	for key, bucket in pairs(istable(devices) and devices or {}) do
		if (istable(bucket)) then
			normalized[tostring(key)] = bucket
		end
	end

	return normalized
end

function ix.spy.SanitizeReceiverBrowserDevices(devices)
	local sanitized = {}

	for index, device in ipairs(devices or {}) do
		if (istable(device)) then
			sanitized[index] = {
				key = device.key,
				displayName = device.displayName,
				transmitterLabel = device.transmitterLabel,
				alias = device.alias,
				count = device.count,
				lastSeen = device.lastSeen,
				active = device.active,
				sourceItemID = device.sourceItemID,
				deviceKind = device.deviceKind,
				isRadioIntercept = device.isRadioIntercept,
			}
		end
	end

	return sanitized
end

function ix.spy.GetReceiverDeviceBucket(devices, deviceKey)
	devices = ix.spy.NormalizeReceiverDevices(devices)
	deviceKey = tostring(deviceKey or "")

	if (deviceKey == "" or deviceKey == "nil") then
		return nil, devices, deviceKey
	end

	local bucket = devices[deviceKey]

	if (istable(bucket)) then
		return bucket, devices, deviceKey
	end

	return nil, devices, deviceKey
end

function ix.spy.ResolveReceiverItem(item)
	if (!item) then
		return
	end

	if (IsValid(item.entity) and item.entity.ixItemID) then
		return ix.item.instances[item.entity.ixItemID] or item
	end

	local itemID = item.id

	if (!itemID and item.GetID) then
		itemID = item:GetID()
	end

	if (itemID and ix.item.instances[itemID]) then
		return ix.item.instances[itemID]
	end

	return item
end

function ix.spy.ApplyReceiverItemAppearance(item)
	if (!ix.spy.IsSpyReceiverItem(item) or !SERVER) then
		return
	end

	local ent = item:GetEntity()

	if (!IsValid(ent)) then
		return
	end

	local skin = isfunction(item.GetSkin) and item:GetSkin() or (item:GetEnabled() and 1 or 0)

	ent:SetSkin(skin)
end

function ix.spy.ApplyReceiverAppearance(receiver)
	if (!ix.spy.IsSpyReceiverEntity(receiver)) then
		return
	end

	receiver:SetModel("models/props_se/propper/power_rec_set_1.mdl")
	receiver:SetSkin(receiver:GetEnabled() and 1 or 0)
end

function ix.spy.GetReceiversNearPosition(pos, range)
	range = range or ix.spy.RECEIVER_USE_RANGE
	local list = {}

	for _, className in ipairs({ix.spy.RECEIVER_CLASS, ix.spy.RECEIVER_LEGACY_CLASS}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (ix.spy.IsSpyReceiverEntity(ent) and pos:DistToSqr(ent:GetPos()) <= range * range) then
				list[#list + 1] = ent
			end
		end
	end

	return list
end

function ix.spy.GetReceiversNearClient(client, range)
	if (!IsValid(client)) then
		return {}
	end

	return ix.spy.GetReceiversNearPosition(client:GetPos(), range)
end

function ix.spy.IsFst82Transmitting(item)
	return istable(item)
		and item.uniqueID == "fst82"
		and ix.spy.IsItemRecording(item)
		and ix.spy.ItemPlacementMatches(item, item.spyPlacement or ix.spy.PLACEMENT.FLEXIBLE)
end

-- entity receivers save to file, not ix_items, so they get the bigger budget
function ix.spy.GetReceiverByteBudget(receiver)
	if (ix.spy.IsSpyReceiverEntity(receiver)) then
		return ix.spy.RECEIVER_ENTITY_BYTE_BUDGET
	end

	return ix.spy.LOG_BYTE_BUDGET
end

-- total stored bytes across every bucket and radio channel. the byte budget is per-store;
-- a receiver's devices table holds many stores, so intercept appends gate on this aggregate
-- to keep the whole item.data under the 64KB ix_items column.
function ix.spy.CountReceiverDeviceBytes(devices)
	if (!istable(devices)) then
		return 0
	end

	local total = 0

	for _, bucket in pairs(devices) do
		if (istable(bucket)) then
			if (bucket.isRadioIntercept and istable(bucket.channels)) then
				for _, channel in pairs(bucket.channels) do
					total = total + ix.spy.LogStoreBytes(channel)
				end
			else
				total = total + ix.spy.LogStoreBytes(bucket)
			end
		end
	end

	return total
end

function ix.spy.CountFst82ReceiverLogs(bucket)
	if (!istable(bucket) or bucket.isRadioIntercept) then
		return 0
	end

	return ix.spy.LogStoreCount(bucket)
end

function ix.spy.Fst82ReceiverBucketHasContent(bucket)
	return ix.spy.CountFst82ReceiverLogs(bucket) > 0
end

function ix.spy.IsFst82RecordingOnFrequency(item, receiverFreq)
	if (!istable(item) or item.uniqueID != "fst82" or !ix.spy.IsItemRecording(item)) then
		return false
	end

	receiverFreq = ix.spy.NormalizeFrequency(receiverFreq or "")
	local transmitterFreq = ix.spy.NormalizeFrequency(item:GetData("frequency", ""))

	return receiverFreq != "" and ix.spy.FrequenciesMatch(transmitterFreq, receiverFreq)
end

-- radio intercept: keep while live on freq, or while stored logs exist.
function ix.spy.ShouldRetainFst82ReceiverEntry(bucket, transmitter, receiverFreq)
	if (ix.spy.Fst82ReceiverBucketHasContent(bucket)) then
		return true
	end

	return ix.spy.IsFst82RecordingOnFrequency(transmitter, receiverFreq)
end

function ix.spy.GetFst82ItemKey(item)
	if (!item or item.uniqueID != "fst82") then
		return
	end

	return tostring(item:GetID())
end

function ix.spy.PlayerCanRemoteControlTransmitter(client, receiver, transmitter)
	if (!IsValid(client) or !ix.spy.IsSpyReceiver(receiver) or !transmitter or transmitter.uniqueID != "fst82") then
		return false
	end

	if (!ix.spy.PlayerCanAccessReceiver(client, receiver)) then
		return false
	end

	if (!ix.spy.GetReceiverEnabled(receiver)) then
		return false
	end

	local receiverFreq = ix.spy.GetReceiverFrequency(receiver)
	local transmitterFreq = ix.spy.NormalizeFrequency(transmitter:GetData("frequency", receiverFreq))

	if (!ix.spy.FrequenciesMatch(receiverFreq, transmitterFreq)) then
		return false
	end

	return ix.spy.ItemPlacementMatches(transmitter, transmitter.spyPlacement or ix.spy.PLACEMENT.FLEXIBLE)
end
