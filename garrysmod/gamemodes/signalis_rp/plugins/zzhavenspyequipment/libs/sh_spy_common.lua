ix.spy = ix.spy or {}

ix.spy.ADHERE_MODE_WORLD = "world"
ix.spy.ADHERE_MODE_PARASITE = "parasite"

ix.spy.DELETE_RECORD_DURATION = 5
ix.spy.DELETE_RECORD_CONFIRM = "Are you sure you want to delete this record?"

-- planted: only while dropped in the world
-- wearable: only while inside a player's inventory
-- flexible: dropped or inventory (KAS-Logger)
ix.spy.PLACEMENT = {
	PLANTED = "planted",
	WEARABLE = "wearable",
	FLEXIBLE = "flexible",
}

ix.spy.DEFAULT_CHAT_TYPES = {
	ic = true,
	w = true,
	y = true,
	me = true,
	it = true,
	looc = true,
	scream = true,
	mec = true,
	mefar = true,
	mefarfar = true,
	itfar = true,
	itfarfar = true,
	itclose = true,
	roll = true,
	havenrpgroll = true,
}

ix.spy.LANGUAGELESS_CHAT_TYPES = {
	me = true,
	it = true,
	mec = true,
	mefar = true,
	mefarfar = true,
	itclose = true,
	itfar = true,
	itfarfar = true,
	roll = true,
	havenrpgroll = true,
	looc = true,
}

function ix.spy.IsLanguagelessChatType(chatType)
	return ix.spy.LANGUAGELESS_CHAT_TYPES[string.lower(tostring(chatType or ""))] == true
end

function ix.spy.LogEntryHasLanguage(entry)
	return istable(entry) and !ix.spy.IsLanguagelessChatType(entry.chatType)
end

function ix.spy.GetMaxLogEntries()
	return math.max(10, ix.config.Get("spyMaxLogEntries", 250))
end

function ix.spy.GetReceiverMaxLogEntries()
	return math.max(50, ix.config.Get("spyReceiverMaxLogEntries", 5000))
end

function ix.spy.TrimReceiverLogList(logs)
	local maxEntries = ix.spy.GetReceiverMaxLogEntries()

	while (#logs > maxEntries) do
		table.remove(logs, 1)
	end
end

-- JSON load turns digit string keys into numbers; re-key stored names so lookups match
local function rekeySpeakerNames(holder)
	if (!istable(holder) or !istable(holder.speakerNames)) then
		return false
	end

	for key in pairs(holder.speakerNames) do
		if (!isstring(key)) then
			holder.speakerNames = ix.spy.NormalizeSpeakerNames(holder.speakerNames)

			return true
		end
	end

	return false
end

-- fold oversized live buffer into cold chunks (nothing dropped). returns true if changed.
function ix.spy.TrimReceiverDeviceLogs(devices)
	if (!istable(devices)) then
		return false
	end

	local changed = false

	for _, bucket in pairs(devices) do
		if (istable(bucket)) then
			if (rekeySpeakerNames(bucket)) then
				changed = true
			end

			if (bucket.isRadioIntercept and istable(bucket.channels)) then
				for _, channel in pairs(bucket.channels) do
					if (!istable(channel)) then continue end

					changed = ix.spy.LogStoreCompact(channel) or changed
					changed = rekeySpeakerNames(channel) or changed
				end
			elseif (ix.spy.LogStoreCompact(bucket)) then
				changed = true
			end
		end
	end

	return changed
end

function ix.spy.GetAllowedChatTypes()
	return ix.spy.DEFAULT_CHAT_TYPES
end

function ix.spy.IsAllowedChatType(chatType)
	chatType = string.lower(chatType or "")

	if (chatType == "") then
		return false
	end

	if (string.sub(chatType, -8) == "_unknown") then
		return false
	end

	if (ix.spy.DEFAULT_CHAT_TYPES[chatType]) then
		return true
	end

	if (ix.chat.classes[chatType]) then
		return true
	end

	return false
end

function ix.spy.NormalizeFrequency(freq)
	freq = tostring(freq or ""):Trim()

	if (freq == "") then
		return "100.0"
	end

	local num = tonumber(freq)

	if (num) then
		return string.format("%.1f", num)
	end

	return freq
end

function ix.spy.FrequenciesMatch(a, b)
	a = tonumber(ix.spy.NormalizeFrequency(a)) or 0
	b = tonumber(ix.spy.NormalizeFrequency(b)) or 0

	return math.abs(a - b) < 0.05
end

local CHAT_RANGE_MULTIPLIERS = {
	scream = {"chatRangeMultScream", 4},
	mec = {"chatRangeMultMec", 0.25},
	mefar = {"chatRangeMultMeFar", 2},
	mefarfar = {"chatRangeMultMeFarFar", 4},
	itclose = {"chatRangeMultItClose", 0.25},
	itfar = {"chatRangeMultItFar", 2},
	itfarfar = {"chatRangeMultItFarFar", 4},
	ic = {nil, 1},
	w = {nil, 0.25},
	y = {nil, 2},
	me = {nil, 1},
	it = {nil, 1},
	looc = {nil, 1},
	roll = {nil, 1},
	havenrpgroll = {nil, 1},
}

local LANGUAGE_RANGE_MULTIPLIERS = {
	ic = {"languagesChatRangeMultSay", 1},
	w = {"languagesChatRangeMultWhisper", 0.25},
	y = {"languagesChatRangeMultYell", 2},
	scream = {"languagesChatRangeMultScream", 4},
}

function ix.spy.SquareChatRangeFromMultiplier(mult)
	local base = ix.config.Get("chatRange", 280)
	local range = base * (tonumber(mult) or 1)

	return range * range
end

function ix.spy.GetChatRangeSqr(chatType)
	local languageUid, speechMode = ix.spy.ParseLogLanguage(chatType)
	local rangeType = string.lower(speechMode or chatType or "")

	if (languageUid) then
		local langMult = LANGUAGE_RANGE_MULTIPLIERS[rangeType]

		if (langMult) then
			return ix.spy.SquareChatRangeFromMultiplier(ix.config.Get(langMult[1], langMult[2]))
		end
	end

	local multInfo = CHAT_RANGE_MULTIPLIERS[rangeType]

	if (multInfo) then
		local mult = multInfo[1] and ix.config.Get(multInfo[1], multInfo[2]) or multInfo[2]

		return ix.spy.SquareChatRangeFromMultiplier(mult)
	end

	local class = ix.chat.classes[rangeType]

	if (class) then
		if (isfunction(class.GetRange)) then
			local range = class:GetRange()

			if (isnumber(range)) then
				return range * range
			end
		end

		if (isnumber(class.range)) then
			return class.range
		end
	end

	return nil
end

function ix.spy.CanPositionHearChat(pos, speaker, chatType)
	if (!isvector(pos) or !IsValid(speaker)) then
		return false
	end

	if (!ix.spy.IsAllowedChatType(chatType)) then
		return false
	end

	local rangeSqr = ix.spy.GetChatRangeSqr(chatType)

	if (!rangeSqr) then
		return false
	end

	return speaker:GetPos():DistToSqr(pos) <= rangeSqr
end

function ix.spy.GetSpeakerDisplayName(speaker, anonymous)
	if (anonymous) then
		return L("someone")
	end

	return hook.Run("GetCharacterName", speaker, "ic")
		or (IsValid(speaker) and speaker:Name() or "Unknown")
end

function ix.spy.TrimLogList(logs)
	local maxEntries = ix.spy.GetMaxLogEntries()

	while (#logs > maxEntries) do
		table.remove(logs, 1)
	end
end

function ix.spy.RecordingStateText(item)
	if (!item or !item.GetData) then
		return "idle"
	end

	return item:GetData("recording", false) and "recording" or "idle"
end

function ix.spy.CanManageDevice(item, client)
	if (!item or !IsValid(client)) then
		return false
	end

	if (IsValid(item.entity)) then
		return item.entity:GetPos():Distance(client:GetPos()) <= 128
	end

	local ent = ix.spy.FindItemEntity(item:GetID())

	if (IsValid(ent) and ent:GetPos():Distance(client:GetPos()) <= 128) then
		return true
	end

	if (IsValid(item.player) and item.player == client) then
		return true
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (inventory and inventory:GetItemByID(item:GetID())) then
		return true
	end

	return false
end

function ix.spy.GetItemInstance(itemOrID)
	if (istable(itemOrID) and itemOrID.GetID) then
		return itemOrID
	end

	return ix.item.instances[tonumber(itemOrID)]
end

function ix.spy.FindItemEntity(itemID)
	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	for _, ent in ipairs(ents.FindByClass("ix_item")) do
		if (IsValid(ent) and ent.ixItemID == itemID) then
			return ent
		end
	end
end

function ix.spy.ResolveItemEntity(item)
	if (!item or !item.GetID) then
		return
	end

	if (IsValid(item.entity)) then
		return item.entity
	end

	local ent = ix.spy.FindItemEntity(item:GetID())

	if (IsValid(ent)) then
		item.entity = ent
	end

	return ent
end

function ix.spy.PlayerCanAccessItem(client, item)
	if (!IsValid(client) or !item) then
		return false
	end

	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	local inventory = character:GetInventory()

	if (inventory and inventory:GetItemByID(item:GetID())) then
		return true
	end

	if (IsValid(item.entity) and item.entity:GetPos():Distance(client:GetPos()) <= 128) then
		return true
	end

	local ent = ix.spy.FindItemEntity(item:GetID())

	if (IsValid(ent) and ent:GetPos():Distance(client:GetPos()) <= 128) then
		return true
	end

	return SERVER and client:IsAdmin() or false
end

function ix.spy.GetItemInventoryOwner(item)
	if (!item or !item.invID or item.invID == 0) then
		return
	end

	local inventory = ix.item.inventories[item.invID]

	if (!inventory) then
		return
	end

	return inventory:GetOwner()
end

function ix.spy.IsItemDropped(item)
	if (!item) then
		return false
	end

	if (IsValid(item.entity)) then
		return true
	end

	return IsValid(ix.spy.FindItemEntity(item:GetID()))
end

function ix.spy.GetItemListenPosition(item)
	if (!item) then
		return
	end

	if (ix.spy.IsParasiteDevice(item)) then
		local hostItem = ix.spy.GetParasiteHostItem(item)

		if (hostItem) then
			return ix.spy.ResolveItemWorldPosition(hostItem)
		end

		return
	end

	if (IsValid(item.entity)) then
		return item.entity:GetPos()
	end

	local ent = ix.spy.FindItemEntity(item:GetID())

	if (IsValid(ent)) then
		return ent:GetPos()
	end

	local owner = ix.spy.GetItemInventoryOwner(item)

	if (IsValid(owner)) then
		return owner:GetPos()
	end

	return ix.spy.ResolveItemWorldPosition(item)
end

function ix.spy.ItemPlacementMatches(item, placement)
	if (!item or !placement) then
		return false
	end

	if (ix.spy.IsParasiteDevice(item)) then
		return ix.spy.GetParasiteHostItem(item) != nil
	end

	local dropped = ix.spy.IsItemDropped(item)
	local inInventory = item.invID and item.invID > 0 and IsValid(ix.spy.GetItemInventoryOwner(item))

	if (placement == ix.spy.PLACEMENT.PLANTED) then
		return dropped
	end

	if (placement == ix.spy.PLACEMENT.WEARABLE) then
		return inInventory and !dropped
	end

	if (placement == ix.spy.PLACEMENT.FLEXIBLE) then
		return dropped or inInventory
	end

	return false
end

function ix.spy.IsItemRecording(item)
	if (!item or !item.GetData) then
		return false
	end

	return item:GetData("recording", false) == true
end

function ix.spy.NormalizeItemID(value)
	local id = tonumber(value)

	if (!id or id <= 0) then
		return
	end

	return id
end

function ix.spy.LoggerTapeSlotFilled(logger)
	if (!logger) then
		return false
	end

	return ix.spy.NormalizeItemID(logger:GetData("tapeID")) != nil
end

function ix.spy.GetLoggerTape(logger)
	if (!logger) then
		return
	end

	local tapeID = ix.spy.NormalizeItemID(logger:GetData("tapeID"))

	if (!tapeID) then
		return
	end

	local tape = ix.item.instances[tapeID]

	if (!istable(tape) or tape.uniqueID != "kas_band") then
		return
	end

	return tape, tapeID
end

function ix.spy.LoggerAllowsCassetteAccess(logger)
	if (!logger or logger.uniqueID != "kas_logger") then
		return false
	end

	return !ix.spy.IsItemDropped(logger)
end

function ix.spy.CanInsertTapeIntoLogger(logger, tape, client)
	if (!logger or logger.uniqueID != "kas_logger") then
		return false, "That device cannot accept cassettes."
	end

	if (!tape or tape.uniqueID != "kas_band") then
		return false, "Only KAS-Band cassettes can be inserted."
	end

	if (IsValid(client) and !ix.spy.CanManageDevice(logger, client)) then
		return false, "You cannot use that recorder right now."
	end

	if (!ix.spy.LoggerAllowsCassetteAccess(logger)) then
		return false, "Pick up the recorder before inserting a cassette."
	end

	if (logger:GetData("recording", false)) then
		return false, "Stop recording before changing cassettes."
	end

	if (ix.spy.LoggerTapeSlotFilled(logger)) then
		return false, "That recorder already has a cassette inserted."
	end

	if (tape:GetData("inLogger", false)) then
		return false, "That cassette is already inserted in another recorder."
	end

	if (IsValid(client)) then
		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory or !inventory:GetItemByID(tape:GetID())) then
			return false, "The cassette must be in your inventory."
		end

		if (!ix.spy.PlayerCanAccessItem(client, logger) or !ix.spy.PlayerCanAccessItem(client, tape)) then
			return false, "You cannot reach one of those items."
		end
	end

	return true
end

-- chunked ixSpyViewLogs: server hooks netstream.Start, client reassembles ixSpyViewLogsStream.
ix.spy.VIEW_LOGS_NET_BUDGET = 28000
ix.spy.VIEW_LOGS_STREAM_DELAY = 0.12
ix.spy.VIEW_LOGS_LOGS_PER_BATCH = 24

ix.spy.VIEW_LOGS_STREAM = {
	META = 0,
	LOGS = 1,
	CHANNEL = 2,
	DONE = 3,
}

function ix.spy.EstimateTableNetBytes(tbl)
	if (tbl == nil) then
		return 0
	end

	local ok, json = pcall(util.TableToJSON, tbl)

	if (ok and isstring(json)) then
		return #json
	end

	return 0
end

function ix.spy.SplitLogArrayForNet(logs, maxSize, maxEntries)
	logs = logs or {}
	maxSize = maxSize or ix.spy.VIEW_LOGS_NET_BUDGET
	maxEntries = maxEntries or ix.spy.VIEW_LOGS_LOGS_PER_BATCH

	if (#logs == 0) then
		return { {} }
	end

	local chunks = {}
	local batch = {}

	local function flushBatch()
		if (#batch > 0) then
			chunks[#chunks + 1] = batch
			batch = {}
		end
	end

	for _, entry in ipairs(logs) do
		local candidate = table.Copy(batch)
		candidate[#candidate + 1] = entry

		if (#candidate > maxEntries or ix.spy.EstimateTableNetBytes(candidate) > maxSize) then
			if (#batch > 0) then
				flushBatch()
				candidate = { entry }
			end

			if (ix.spy.EstimateTableNetBytes(candidate) > maxSize and istable(entry)) then
				local trimmed = table.Copy(entry)
				local text = tostring(trimmed.text or "")

				if (#text > 4096) then
					trimmed.text = string.sub(text, 1, 4096) .. "…"
				end

				chunks[#chunks + 1] = { trimmed }
			else
				batch = candidate
			end
		else
			batch = candidate
		end
	end

	flushBatch()

	if (#chunks == 0) then
		chunks[1] = {}
	end

	return chunks
end

function ix.spy.SplitChannelMapForNet(channels, maxSize)
	channels = channels or {}
	maxSize = maxSize or ix.spy.VIEW_LOGS_NET_BUDGET

	if (table.Count(channels) == 0) then
		return {}
	end

	local pieces = {}

	for channelKey, channel in pairs(channels) do
		if (istable(channel)) then
			channelKey = tostring(channelKey)
			local speakerNames = channel.speakerNames or {}
			local logChunks = ix.spy.SplitLogArrayForNet(channel.logs or {}, maxSize)

			for index, logs in ipairs(logChunks) do
				pieces[#pieces + 1] = {
					channelKey = channelKey,
					speakerNames = index == 1 and speakerNames or nil,
					logs = logs,
					merge = index > 1,
				}
			end
		end
	end

	return pieces
end

if (SERVER) then
	-- Verbose storage: server shadow only (item.ixSpyWorldShadow). Never inventory:Sync / netvars.
	-- Clients get index fields from CLIENT_ITEM_DATA_WHITELIST (fill % / x/y counts).
	-- Full log bodies stream only via ixSpyViewLogs when explicitly opened.
	ix.spy.SERVER_ONLY_ITEM_DATA_KEYS = {
		logs = true,
		entries = true,
		devices = true,
		archives = true,
		speakerNames = true,
		coldChunks = true,
		coldCount = true,
	}

	-- Presentation / index only — enough for item descriptions and tooltips.
	ix.spy.CLIENT_ITEM_DATA_WHITELIST = {
		kryp_08 = {
			enabled = true,
			frequency = true,
			receiverID = true,
			radioLogMerged = true,
		},
		fst82 = {
			recording = true,
			frequency = true,
			deviceName = true,
			adhered = true,
			adhereMode = true,
			adhereParent = true,
			adhereLocalPos = true,
			adhereLocalAng = true,
			parasiteHostItemID = true,
		},
		dkr12 = {
			recording = true,
			storedCount = true,
			adhered = true,
			adhereMode = true,
			adhereParent = true,
			adhereLocalPos = true,
			adhereLocalAng = true,
			parasiteHostItemID = true,
		},
		gest_kabel = {
			recording = true,
			storedCount = true,
			adhered = true,
			adhereMode = true,
			adhereParent = true,
			adhereLocalPos = true,
			adhereLocalAng = true,
			parasiteHostItemID = true,
		},
		kas_logger = {
			recording = true,
			tapeID = true,
			tapeStoredCount = true,
			tapeLabel = true,
		},
		kas_band = {
			label = true,
			inLogger = true,
			loggerID = true,
			storedCount = true,
		},
		nvs_modul = {
			nextArchiveID = true,
			nvsArchives = true,
			nvsLines = true,
			nvsBytes = true,
		},
	}

	function ix.spy.IsServerOnlyItemDataKey(key)
		return ix.spy.SERVER_ONLY_ITEM_DATA_KEYS[tostring(key or "")] == true
	end

	function ix.spy.FilterItemDataForClient(data, uniqueID)
		if (!istable(data)) then
			return {}
		end

		uniqueID = tostring(uniqueID or "")

		-- Spy items: index/presentation keys only (whitelist).
		if (uniqueID != "" and ix.spy.CLIENT_ITEM_DATA_WHITELIST and ix.spy.CLIENT_ITEM_DATA_WHITELIST[uniqueID]) then
			local whitelist = ix.spy.CLIENT_ITEM_DATA_WHITELIST[uniqueID]
			local filtered = {}

			for key, value in pairs(data) do
				if (whitelist[key]) then
					filtered[key] = value
				end
			end

			return filtered
		end

		if (table.IsEmpty(data)) then
			return data
		end

		-- Non-spy items: drop spy heavy keys and writing page bodies. Papers/books
		-- keep pages in a server shadow; clients use writtenCount and receive full
		-- text only via ixViewPaper when opened.
		local filtered = {}

		for key, value in pairs(data) do
			if (key != "pages" and !ix.spy.IsServerOnlyItemDataKey(key)) then
				filtered[key] = value
			end
		end

		return filtered
	end

	function ix.spy.PrepareInventoryItemsForSync(inventory)
		if (!istable(inventory) or !inventory.GetItems) then
			return
		end

		for _, item in pairs(inventory:GetItems(true)) do
			if (istable(item) and ix.spy.IsSpyStorageItem(item.uniqueID) and ix.spy.StripWorldItemData) then
				ix.spy.StripWorldItemData(item)

				if (item.uniqueID == "nvs_modul") then
					if (item:GetData("nvsArchives", nil) == nil) then
						item:SetData("nvsArchives", ix.spy.CountNvsArchives(item), false, true, true)
						item:SetData("nvsLines", ix.spy.CountNvsTotalLines(item), false, true, true)
						item:SetData("nvsBytes", ix.spy.CountNvsStoredBytes(item), false, true, true)
					end
				elseif (ix.spy.GetItemLogDataKey and ix.spy.GetItemLogDataKey(item.uniqueID)) then
					if (item:GetData("storedCount", nil) == nil) then
						item:SetData("storedCount", ix.spy.ComputeItemStoredCount(item), false, true, true)
					end
				end
			end
		end
	end

	function ix.spy.CanRemotelyArmTransmitter(transmitter)
		if (!istable(transmitter) or transmitter.uniqueID != "fst82") then
			return false
		end

		if (ix.spy.IsParasiteDevice(transmitter)) then
			return ix.spy.GetParasiteHostItem(transmitter) != nil
		end

		return ix.spy.ItemPlacementMatches(transmitter, transmitter.spyPlacement or ix.spy.PLACEMENT.FLEXIBLE)
	end

	function ix.spy.BuildFilteredInventorySlots(inventory)
		local slots = {}

		for x, items in pairs(inventory.slots or {}) do
			for y, item in pairs(items) do
				if (istable(item) and item.gridX == x and item.gridY == y) then
					slots[#slots + 1] = {
						x,
						y,
						item.uniqueID,
						item.id,
						ix.spy.FilterItemDataForClient(item.data, item.uniqueID),
					}
				end
			end
		end

		return slots
	end

	function ix.spy.SendInventorySyncImmediate(inventory, receiver)
		if (!istable(inventory) or !IsValid(receiver)) then
			return
		end

		ix.spy.PrepareInventoryItemsForSync(inventory)

		local slots = ix.spy.BuildFilteredInventorySlots(inventory)

		net.Start("ixInventorySync")
			net.WriteTable(slots)
			net.WriteUInt(inventory:GetID(), 32)
			net.WriteUInt(inventory.w, 6)
			net.WriteUInt(inventory.h, 6)
			net.WriteType(inventory.owner)
			net.WriteTable(inventory.vars or {})
		net.Send(receiver)

		for _, item in pairs(inventory:GetItems(true)) do
			if (istable(item) and item.Call) then
				item:Call("OnSendData", receiver)
			end
		end
	end

	-- i'm a fucking dumbass and didn't keep this. sorry haven — merc
	function ix.spy.InstallInventoryNetworkGuard()
		local invMeta = ix.meta.inventory

		if (!invMeta or !invMeta.Sync or !invMeta.SendSlot) then
			return
		end

		function invMeta:Sync(receiver)
			if (!IsValid(receiver)) then
				return
			end

			ix.spy.SendInventorySyncImmediate(self, receiver)
		end

		function invMeta:SendSlot(x, y, item)
			local receivers = self:GetReceivers()

			if (!receivers or #receivers == 0) then
				return
			end

			if (item and ix.spy.IsSpyStorageItem(item.uniqueID) and ix.spy.StripWorldItemData) then
				ix.spy.StripWorldItemData(item)
			end

			local sendData = {}

			if (item and istable(item.data) and !table.IsEmpty(item.data)) then
				sendData = ix.spy.FilterItemDataForClient(item.data, item.uniqueID)
			end

			net.Start("ixInventorySet")
				net.WriteUInt(self:GetID(), 32)
				net.WriteUInt(x, 6)
				net.WriteUInt(y, 6)
				net.WriteString(item and item.uniqueID or "")
				net.WriteUInt(item and item.id or 0, 32)
				net.WriteUInt(self.owner or 0, 32)
				net.WriteTable(sendData)
			net.Send(receivers)

			if (item) then
				for _, client in ipairs(receivers) do
					if (IsValid(client) and item.Call) then
						item:Call("OnSendData", client)
					end
				end
			end
		end
	end

	function ix.spy.InstallCharacterPanelNetworkGuard()
		local panelMeta = ix.meta.charPanel

		if (!panelMeta or !panelMeta.Sync or !panelMeta.SendSlot) then
			return
		end

		function panelMeta:Sync(receiver, fullUpdate, func)
			local slots = {}

			for category, item in pairs(self.slots or {}) do
				if (istable(item) and item.id) then
					slots[#slots + 1] = {
						item.uniqueID,
						item.id,
						item.outfitCategory or category,
						ix.spy.FilterItemDataForClient(item.data, item.uniqueID),
					}
				end
			end

			net.Start("ixCharPanelSync")
				net.WriteTable(slots)
				net.WriteUInt(self:GetID(), 32)
				net.WriteUInt(self.owner or 0, 32)
				net.WriteTable(self.vars or {})
			if (istable(receiver)) then
				net.Send(receiver)
			elseif (IsValid(receiver)) then
				net.Send(receiver)
			else
				net.Broadcast()
			end

			for _, v in pairs(self:GetItems()) do
				v:Call("OnSendData", receiver)
			end

			if (isfunction(func)) then
				func()
			end
		end

		function panelMeta:SendSlot(category, item)
			local receivers = self:GetReceivers()
			local sendData = {}

			if (item and istable(item.data) and !table.IsEmpty(item.data)) then
				sendData = ix.spy.FilterItemDataForClient(item.data, item.uniqueID)
			end

			net.Start("ixCharPanelSet")
				net.WriteUInt(self:GetID(), 32)
				net.WriteString(category)
				net.WriteString(item and item.uniqueID or "")
				net.WriteUInt(item and item.id or 0, 32)
				net.WriteUInt(self.owner or 0, 32)
				net.WriteTable(sendData)
			net.Send(receivers)
		end
	end

	function ix.spy.IsSpyStorageItem(uniqueID)
		return ix.spy.CLIENT_ITEM_DATA_WHITELIST
			and ix.spy.CLIENT_ITEM_DATA_WHITELIST[tostring(uniqueID or "")] ~= nil
	end

	function ix.spy.InstallItemDataNetworkGuard()
		local itemMeta = ix.meta.item

		if (!itemMeta or !itemMeta.SetData or !itemMeta.GetData) then
			return
		end

		if (!isfunction(ix.spy._baseItemSetData)) then
			ix.spy._baseItemSetData = itemMeta.SetData
		end

		if (!isfunction(ix.spy._baseItemGetData)) then
			ix.spy._baseItemGetData = itemMeta.GetData
		end

		local baseSetData = ix.spy._baseItemSetData
		local baseGetData = ix.spy._baseItemGetData

		-- Heavy storage is server-shadow only. Prefer shadow; auto-strip networked leaks.
		function itemMeta:GetData(key, default)
			-- Writing pages live on the instance shadow. This meta wrap is the
			-- fallback if a caller hits ix.meta.item.GetData instead of the
			-- base_writing override (spy recaptures Helix GetData and skips other wraps).
			if (SERVER and key == "pages" and ix.writing and ix.writing.IsWritingItem(self)) then
				local writingShadow = self.ixWritingWorldShadow

				if (istable(writingShadow) and writingShadow.pages != nil) then
					return writingShadow.pages
				end
			end

			if (SERVER and ix.spy.IsSpyStorageItem(self.uniqueID) and ix.spy.IsServerOnlyItemDataKey(key)) then
				self.data = self.data or {}

				if (self.data[key] != nil and isfunction(ix.spy.StripWorldItemData)) then
					ix.spy.StripWorldItemData(self)
				end

				local shadow = self.ixSpyWorldShadow

				if (istable(shadow) and shadow[key] != nil) then
					return shadow[key]
				end

				return default
			end

			return baseGetData(self, key, default)
		end

		function itemMeta:SetData(key, value, receivers, noSave, noCheckEntity)
			local isSpy = ix.spy.IsSpyStorageItem(self.uniqueID)
			local isHeavy = isSpy and ix.spy.IsServerOnlyItemDataKey(key)

			-- Verbose storage: never touch item.data, net, or entity netvars.
			if (isHeavy) then
				self.ixSpyWorldShadow = self.ixSpyWorldShadow or {}
				self.ixSpyWorldShadow[key] = value

				if (istable(self.data)) then
					self.data[key] = nil
				end

				if (!noSave and ix.db and isfunction(ix.spy.SaveItemDataWithShadow)) then
					ix.spy.SaveItemDataWithShadow(self)
				elseif (isfunction(ix.spy.StripWorldItemData)) then
					ix.spy.StripWorldItemData(self)
				end

				return
			end

			if (isSpy) then
				self.data = self.data or {}
				self.data[key] = value

				if (isfunction(ix.spy.StripWorldItemData)) then
					ix.spy.StripWorldItemData(self)
				end

				-- Rewrite entity from stripped light data only — never merge into a fat netvar.
				if (!noCheckEntity) then
					local ent = self:GetEntity()

					if (IsValid(ent)) then
						ent:SetNetVar("data", table.Copy(self.data or {}))
					end
				end

				if (receivers != false and (receivers or self:GetOwner())) then
					net.Start("ixInventoryData")
						net.WriteUInt(self:GetID(), 32)
						net.WriteString(key)
						net.WriteType(value)
					net.Send(receivers or self:GetOwner())
				end

				if (!noSave and ix.db and isfunction(ix.spy.SaveItemDataWithShadow)) then
					ix.spy.SaveItemDataWithShadow(self)
				end

				return
			end

			-- Writing pages live in ixWritingWorldShadow. Spy's captured baseSetData may
			-- be stock Helix (no shadow merge). Never JSON-save light item.data alone
			-- for writables — that blanks papers/books after restart.
			if (SERVER and ix.writing and ix.writing.IsWritingItem(self)) then
				if (ix.writing.IsServerOnlyItemDataKey and ix.writing.IsServerOnlyItemDataKey(key)) then
					self.ixWritingWorldShadow = self.ixWritingWorldShadow or {}

					if (key == "pages") then
						local incomingHas = ix.writing.PagesTableHasContent and ix.writing.PagesTableHasContent(value)
						local existingHas = ix.writing.PagesTableHasContent
							and ix.writing.PagesTableHasContent(self.ixWritingWorldShadow.pages)

						if (!incomingHas and existingHas and !self._ixWritingAllowEmptyPages) then
							if (istable(self.data)) then
								self.data[key] = nil
							end

							return
						end

						self.ixWritingWorldShadow.pages = istable(value) and table.Copy(value) or {}
						self._ixWritingAllowEmptyPages = nil
					else
						self.ixWritingWorldShadow[key] = value
					end

					if (istable(self.data)) then
						self.data[key] = nil
					end

					if (!noSave and isfunction(ix.writing.SaveItemDataWithShadow)) then
						ix.writing.SaveItemDataWithShadow(self)
					elseif (isfunction(ix.writing.StripWorldItemData)) then
						ix.writing.StripWorldItemData(self)
					end

					return
				end

				self.data = self.data or {}
				self.data[key] = value

				if (isfunction(ix.writing.StripWorldItemData)) then
					ix.writing.StripWorldItemData(self)
				end

				if (!noCheckEntity and isfunction(ix.writing.SyncItemWorldEntity)) then
					ix.writing.SyncItemWorldEntity(self)
				end

				if (receivers != false and (receivers or self:GetOwner())) then
					net.Start("ixInventoryData")
						net.WriteUInt(self:GetID(), 32)
						net.WriteString(key)
						net.WriteType(value)
					net.Send(receivers or self:GetOwner())
				end

				if (!noSave and isfunction(ix.writing.SaveItemDataWithShadow)) then
					ix.writing.SaveItemDataWithShadow(self)
				end

				return
			end

			return baseSetData(self, key, value, receivers, noSave, noCheckEntity)
		end
	end

	-- Wrap item OnRestored so DB-loaded payloads are shadowed before inventory:Sync.
	function ix.spy.InstallSpyItemLoadHooks()
		if (!ix.item or !ix.item.list) then
			return
		end

		for uniqueID, itemTable in pairs(ix.item.list) do
			if (!ix.spy.IsSpyStorageItem(uniqueID) or itemTable._spyHeavyLoadWrapped) then
				continue
			end

			local prev = itemTable.OnRestored

			itemTable.OnRestored = function(self, ...)
				if (isfunction(prev)) then
					prev(self, ...)
				end

				if (SERVER and ix.spy.FinalizeSpyItemLoad) then
					ix.spy.FinalizeSpyItemLoad(self)
				end
			end

			itemTable._spyHeavyLoadWrapped = true
		end
	end

	-- Strip any already-loaded spy items (incl. KAS-Bands) so live instances cannot
	-- still carry entries/logs in item.data from before the shadow guards existed.
	function ix.spy.StripLoadedSpyItemInstances()
		if (!ix.item or !ix.item.instances or !isfunction(ix.spy.FinalizeSpyItemLoad)) then
			return
		end

		for _, item in pairs(ix.item.instances) do
			if (istable(item) and ix.spy.IsSpyStorageItem(item.uniqueID)) then
				ix.spy.FinalizeSpyItemLoad(item)
			end
		end
	end

	-- need all three: the Sync guards strip server-only keys, else full item.data
	-- overflows the 64KB cap on inventory:Sync and blocks character load.

	-- Strip legacy fat item.data before Spawn() sets the entity netvar (saveitems path).
	function ix.spy.InstallItemSpawnGuard()
		local itemMeta = ix.meta.item

		if (!itemMeta or !itemMeta.Spawn or itemMeta._spySpawnWrapped) then
			return
		end

		local baseSpawn = itemMeta.Spawn

		function itemMeta:Spawn(position, angles)
			if (ix.spy.IsSpyStorageItem(self.uniqueID) and ix.spy.FinalizeSpyItemLoad) then
				ix.spy.FinalizeSpyItemLoad(self)
			end

			return baseSpawn(self, position, angles)
		end

		itemMeta._spySpawnWrapped = true
	end

	function ix.spy.InstallNetworkGuards()
		ix.spy.InstallItemDataNetworkGuard()
		ix.spy.InstallItemSpawnGuard()
		ix.spy.InstallInventoryNetworkGuard()
		ix.spy.InstallCharacterPanelNetworkGuard()
		ix.spy.InstallSpyItemLoadHooks()
		ix.spy.StripLoadedSpyItemInstances()

		if (isfunction(ix.spy.StartHygieneTimer)) then
			ix.spy.StartHygieneTimer()
		end
	end

	-- Install as soon as metas exist; PrePlayerLoadedCharacter is a safety re-install.
	hook.Add("InitializedPlugins", "ixSpyNetworkGuardsInit", function()
		ix.spy.InstallNetworkGuards()
	end)

	hook.Add("PrePlayerLoadedCharacter", "ixSpyNetworkGuardsFirst", function(client, character)
		ix.spy.InstallNetworkGuards()

		if (character and ix.spy.StripCharacterSpyItems) then
			ix.spy.StripCharacterSpyItems(character)
		end
	end, 1000)

	timer.Simple(0, function()
		if (ix.meta and ix.meta.item and ix.meta.inventory) then
			ix.spy.InstallNetworkGuards()
		end
	end)

	-- keep large payloads server-side. helix take/drop re-syncs every key, which
	-- overflows the net message on SendNetVar / ixInventoryData.
	function ix.spy.SetItemDataNoEntity(item, key, value, receivers, noSave)
		if (!item or !item.SetData) then
			return
		end

		item:SetData(key, value, receivers != nil and receivers or false, noSave, true)
	end

	util.AddNetworkString("ixSpyViewLogsStream")

	ix.spy._viewLogsQueue = ix.spy._viewLogsQueue or {}
	ix.spy._viewLogsQueueBusy = ix.spy._viewLogsQueueBusy or {}
	ix.spy._viewLogsPumpScheduled = ix.spy._viewLogsPumpScheduled or {}

	-- stash the real netstream.Start so a lua refresh doesn't wrap our own wrapper.
	if (!isfunction(ix.spy._baseNetstreamStart)) then
		ix.spy._baseNetstreamStart = netstream.Start
	end

	local baseNetstreamStart = ix.spy._baseNetstreamStart

	local function streamClientIndex(client)
		return IsValid(client) and client:EntIndex() or 0
	end

	local function pumpViewLogsQueue(client)
		if (!IsValid(client)) then
			return
		end

		local idx = streamClientIndex(client)

		if (ix.spy._viewLogsQueueBusy[idx]) then
			return
		end

		local queue = ix.spy._viewLogsQueue[idx]

		if (!queue or #queue == 0) then
			return
		end

		local job = table.remove(queue, 1)

		ix.spy._viewLogsQueueBusy[idx] = true
		job.fn()

		timer.Simple(job.delay or ix.spy.VIEW_LOGS_STREAM_DELAY, function()
			ix.spy._viewLogsQueueBusy[idx] = nil

			if (IsValid(client)) then
				pumpViewLogsQueue(client)
			end
		end)
	end

	local function scheduleViewLogsPump(client)
		if (!IsValid(client)) then
			return
		end

		local idx = streamClientIndex(client)

		if (ix.spy._viewLogsPumpScheduled[idx]) then
			return
		end

		ix.spy._viewLogsPumpScheduled[idx] = true

		timer.Simple(0, function()
			ix.spy._viewLogsPumpScheduled[idx] = nil

			if (IsValid(client)) then
				pumpViewLogsQueue(client)
			end
		end)
	end

	local function queueViewLogsSend(client, fn, delay)
		if (!IsValid(client) or !isfunction(fn)) then
			return
		end

		local idx = streamClientIndex(client)
		ix.spy._viewLogsQueue[idx] = ix.spy._viewLogsQueue[idx] or {}
		ix.spy._viewLogsQueue[idx][#ix.spy._viewLogsQueue[idx] + 1] = {
			fn = fn,
			delay = delay or ix.spy.VIEW_LOGS_STREAM_DELAY,
		}
	end

	local function sendViewLogsStreamPart(client, phase, merge, data)
		if (!IsValid(client)) then
			return
		end

		net.Start("ixSpyViewLogsStream")
			net.WriteUInt(phase or ix.spy.VIEW_LOGS_STREAM.META, 4)
			net.WriteBool(merge == true)
			net.WriteTable(data or {})
		net.Send(client)
	end

	local function stripHeavyViewLogFields(payload)
		payload = istable(payload) and table.Copy(payload) or {}

		local logs = payload.logs
		local entries = payload.entries
		local channels = payload.channels

		payload.logs = nil
		payload.entries = nil
		payload.channels = nil

		return payload, logs, entries, channels
	end

	local function streamViewLogs(client, payload)
		if (!IsValid(client) or !istable(payload)) then
			return
		end

		payload = table.Copy(payload)
		local meta, logs, entries, channels = stripHeavyViewLogFields(payload)
		channels = ix.spy.BuildClientRadioChannels(channels)
		local logList = logs

		if (meta.mode == "tape" and istable(entries)) then
			logList = entries
			meta.logField = "entries"
		else
			meta.logField = "logs"
		end

		local channelPieces = ix.spy.SplitChannelMapForNet(channels)
		local logChunks = istable(logList) and ix.spy.SplitLogArrayForNet(logList) or { {} }
		local needsStream = #logChunks > 1 or #channelPieces > 1
			or ix.spy.EstimateTableNetBytes(meta) + ix.spy.EstimateTableNetBytes(logList or {}) > ix.spy.VIEW_LOGS_NET_BUDGET

		if (!needsStream) then
			local direct = table.Copy(meta)
			direct.logs = logs or {}
			direct.entries = entries or {}
			direct.channels = channels or {}
			baseNetstreamStart(client, "ixSpyViewLogs", direct)

			return
		end

		queueViewLogsSend(client, function()
			sendViewLogsStreamPart(client, ix.spy.VIEW_LOGS_STREAM.META, false, meta)
		end)

		for index, chunk in ipairs(logChunks) do
			queueViewLogsSend(client, function()
				sendViewLogsStreamPart(client, ix.spy.VIEW_LOGS_STREAM.LOGS, index > 1, chunk)
			end)
		end

		for _, piece in ipairs(channelPieces) do
			queueViewLogsSend(client, function()
				sendViewLogsStreamPart(client, ix.spy.VIEW_LOGS_STREAM.CHANNEL, piece.merge == true, piece)
			end)
		end

		queueViewLogsSend(client, function()
			sendViewLogsStreamPart(client, ix.spy.VIEW_LOGS_STREAM.DONE, false, {})
		end)

		scheduleViewLogsPump(client)
	end

	local function deferViewLogsDispatch(client, payload)
		if (!IsValid(client) or !istable(payload)) then
			return
		end

		-- don't net.Start while still inside net.Receive; next tick avoids nested sends.
		timer.Simple(0, function()
			if (IsValid(client)) then
				streamViewLogs(client, payload)
			end
		end)
	end

	netstream.Start = function(first, name, ...)
		if (name != "ixSpyViewLogs") then
			return baseNetstreamStart(first, name, ...)
		end

		local payload = ...

		if (IsValid(first)) then
			deferViewLogsDispatch(first, payload)

			return
		end

		if (istable(first)) then
			for _, client in pairs(first) do
				if (IsValid(client)) then
					deferViewLogsDispatch(client, payload)
				end
			end

			return
		end

		return baseNetstreamStart(first, name, ...)
	end

	ix.spy.InstallNetworkGuards()
end

if (CLIENT) then
	ix.spy._pendingViewLogs = ix.spy._pendingViewLogs or {}

	local function resetPendingViewLogs()
		ix.spy._pendingViewLogs = {
			meta = nil,
			logs = {},
			entries = {},
			channels = {},
		}
	end

	local function deliverViewLogsPayload(payload)
		if (!istable(payload)) then
			return
		end

		local hook = netstream.stored and netstream.stored["ixSpyViewLogs"]

		if (hook) then
			hook(payload)

			return
		end

		timer.Simple(0, function()
			local retry = netstream.stored and netstream.stored["ixSpyViewLogs"]

			if (retry) then
				retry(payload)
			end
		end)
	end

	local function buildPendingViewLogsPayload()
		local pending = ix.spy._pendingViewLogs

		if (!istable(pending.meta)) then
			return
		end

		local payload = table.Copy(pending.meta)
		local logField = payload.logField == "entries" and "entries" or "logs"

		payload.logField = nil
		payload.logs = logField == "logs" and pending.logs or (payload.logs or {})
		payload.entries = logField == "entries" and pending.entries or (payload.entries or {})
		payload.channels = pending.channels or {}

		return payload
	end

	local function finalizePendingViewLogs()
		local payload = buildPendingViewLogsPayload()

		resetPendingViewLogs()

		if (!payload) then
			return
		end

		if (isfunction(ix.spy.OnViewLogsStreamDone)) then
			ix.spy.OnViewLogsStreamDone(payload)
		else
			deliverViewLogsPayload(payload)
		end
	end

	local function mergeChannelPiece(piece, merge)
		if (!istable(piece)) then
			return
		end

		local channelKey = tostring(piece.channelKey or "")

		if (channelKey == "") then
			return
		end

		local pending = ix.spy._pendingViewLogs
		pending.channels = pending.channels or {}
		pending.channels[channelKey] = pending.channels[channelKey] or {
			logs = {},
			speakerNames = {},
		}

		local channel = pending.channels[channelKey]
		local incomingLogs = piece.logs or {}

		if (merge) then
			for _, entry in ipairs(incomingLogs) do
				channel.logs[#channel.logs + 1] = entry
			end
		else
			channel.logs = incomingLogs
		end

		if (istable(piece.speakerNames)) then
			channel.speakerNames = table.Merge(channel.speakerNames or {}, piece.speakerNames)
		end
	end

	net.Receive("ixSpyViewLogsStream", function()
		local phase = net.ReadUInt(4)
		local merge = net.ReadBool()
		local data = net.ReadTable() or {}

		if (phase == ix.spy.VIEW_LOGS_STREAM.META) then
			resetPendingViewLogs()
			ix.spy._pendingViewLogs.meta = data

			if (isfunction(ix.spy.OnViewLogsStreamMeta)) then
				ix.spy.OnViewLogsStreamMeta(data)
			end

			return
		end

		if (!istable(ix.spy._pendingViewLogs.meta)) then
			return
		end

		if (phase == ix.spy.VIEW_LOGS_STREAM.LOGS) then
			local logField = ix.spy._pendingViewLogs.meta.logField == "entries" and "entries" or "logs"
			local target = logField == "entries" and ix.spy._pendingViewLogs.entries or ix.spy._pendingViewLogs.logs

			for _, entry in ipairs(data) do
				target[#target + 1] = entry
			end

			if (isfunction(ix.spy.OnViewLogsStreamLogs)) then
				ix.spy.OnViewLogsStreamLogs(data)
			end

			return
		end

		if (phase == ix.spy.VIEW_LOGS_STREAM.CHANNEL) then
			mergeChannelPiece(data, merge)

			if (isfunction(ix.spy.OnViewLogsStreamChannel)) then
				ix.spy.OnViewLogsStreamChannel(data)
			end

			return
		end

		if (phase == ix.spy.VIEW_LOGS_STREAM.DONE) then
			finalizePendingViewLogs()
		end
	end)
end
