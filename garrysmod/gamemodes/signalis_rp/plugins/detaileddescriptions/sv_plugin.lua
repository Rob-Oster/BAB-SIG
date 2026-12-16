local PLUGIN = PLUGIN

util.AddNetworkString("ixOpenDetailedDescriptions")
util.AddNetworkString("ixSetDetailedDescriptions")
util.AddNetworkString("ixEditDetailedDescriptions")
util.AddNetworkString("ixDetDescRosterSyncRequest")
util.AddNetworkString("ixDetDescRosterSyncChunk")

local function HasRecognizedID(list, id)
	return PLUGIN:HasRecognizedID(list, id)
end

local function AddRecognizedID(character, key, id)
	local list = character:GetData(key, "")

	if (HasRecognizedID(list, id)) then
		return false
	end

	character:SetData(key, list .. "," .. id .. ",")

	return true
end

--- Syncs the public description-image NetVars for a character's player.
-- detDescImg = usable raw URL; detDescImgErr = configured but invalid/blocked.
-- @realm server
-- @char character
function PLUGIN:SyncDescriptionImageNetVar(character)
	if (!character) then
		return
	end

	local client = character:GetPlayer()

	if (!IsValid(client)) then
		return
	end

	local raw = character:GetData("textDetDescDataURL", nil)
	local hasConfigured = isstring(raw) and string.Trim(raw) != "" and raw != "No detailed description found."
		and raw != "Reference Image URL"
	local valid, normalized = self:IsValidDescriptionImageURL(raw)
	local allowed = self:CharacterCanUseDescriptionImages(character)

	if (valid and allowed) then
		client:SetNetVar("detDescImg", normalized)
		client:SetNetVar("detDescImgErr", nil)
	elseif (hasConfigured) then
		client:SetNetVar("detDescImg", nil)
		client:SetNetVar("detDescImgErr", true)
	else
		client:SetNetVar("detDescImg", nil)
		client:SetNetVar("detDescImgErr", nil)
	end
end

function PLUGIN:CharacterLoaded(character)
	self:SyncDescriptionImageNetVar(character)
end

function PLUGIN:PlayerLoadedCharacter(client, character, currentChar)
	self:SyncDescriptionImageNetVar(character)
end

local function SplitNameParts(fullName)
	local nickPlugin = ix.plugin.Get("simple_nicknames")

	if (nickPlugin and nickPlugin.SplitCharacterName) then
		return nickPlugin:SplitCharacterName(fullName)
	end

	fullName = tostring(fullName or ""):Trim()
	local nick = string.match(fullName, "'([^']+)'")

	return fullName, nick, fullName
end

local function DecodeCharacterData(raw)
	if (istable(raw)) then
		return raw
	end

	if (!isstring(raw) or raw == "") then
		return {}
	end

	local ok, decoded = pcall(util.JSONToTable, raw)

	if (ok and istable(decoded)) then
		return decoded
	end

	return {}
end

--- Builds a roster payload entry for a viewer looking at a target character ID.
-- @realm server
-- @char viewer
-- @number targetID
-- @tparam table source name/description/model/data fields
-- @treturn table|nil
function PLUGIN:BuildRosterEntry(viewer, targetID, source)
	if (!viewer or !targetID or !istable(source)) then
		return nil
	end

	local hasName = HasRecognizedID(viewer:GetData("rgn", ""), targetID)
	local hasNick = HasRecognizedID(viewer:GetData("rgn_nick", ""), targetID)
	local hasExam = HasRecognizedID(viewer:GetData("rgn_exam", ""), targetID)

	if (!hasName and !hasNick and !hasExam) then
		return nil
	end

	local realName, nick = SplitNameParts(source.name or "")
	local data = DecodeCharacterData(source.data)
	local imageURL = data.textDetDescDataURL or ""
	local detDesc = data.textDetDescData or ""

	-- Flag gate: prefer loaded character; otherwise read flags from the character data blob.
	local targetCanImage
	local loaded = ix.char.loaded[targetID]

	if (loaded) then
		targetCanImage = self:CharacterCanUseDescriptionImages(loaded)
	else
		local flags = tostring(data.f or "")
		local hasFlag = flags:find(self.FLAG, 1, true) != nil
		local allowlist = ix.config.Get("detDescImageAllowlist", false)
		targetCanImage = allowlist and hasFlag or (!allowlist and !hasFlag)
	end

	local canDetDesc = self:CanViewerSeeDetailedDescription(viewer, targetID)
	local canImage = targetCanImage and self:CanViewerSeeDescriptionImage(viewer, targetID)
		and self:IsValidDescriptionImageURL(imageURL)

	if (!canImage) then
		imageURL = ""
	elseif (!self:IsValidDescriptionImageURL(imageURL)) then
		imageURL = ""
		canImage = false
	end

	if (!canDetDesc) then
		detDesc = ""
	end

	local function trimField(str, maxLen)
		str = tostring(str or "")

		if (#str > maxLen) then
			return string.sub(str, 1, maxLen)
		end

		return str
	end

	local emergentKey = (ix.haven and ix.haven.rpg and ix.haven.rpg.DATA_EMERGENT_ACTION) or "haven_rpg_emergent_action"
	local persistentKey = (ix.haven and ix.haven.rpg and ix.haven.rpg.DATA_PERSISTENT_ACTION) or "haven_rpg_static_action"
	local emergentAction = ""
	local persistentAction = ""

	-- Actions ride along with the normal description when the viewer can see it.
	if (hasName or hasNick or hasExam) then
		emergentAction = tostring(data[emergentKey] or "")
		persistentAction = tostring(data[persistentKey] or "")
	end

	-- Helix stores faction as uniqueID string in DB; GetFaction() returns the numeric index.
	local factionID = ""

	if (loaded) then
		local idx = loaded.GetFaction and loaded:GetFaction()
		local fac = idx and ix.faction.indices[idx]
		factionID = (fac and fac.uniqueID) or tostring(loaded.vars and loaded.vars.faction or "")
	else
		factionID = tostring(source.faction or "")
	end

	local entry = {
		id = targetID,
		name = trimField(realName or source.name or "", 128),
		nick = trimField(nick or "", 64),
		fullName = trimField(source.name or "", 128),
		description = trimField(source.description or "", 1024),
		model = trimField(source.model or "models/error.mdl", 260),
		skin = tonumber(data.skin) or 0,
		faction = trimField(factionID, 64),
		detDesc = trimField(detDesc, 8000),
		imageURL = trimField(imageURL, self.MAX_URL_LENGTH),
		emergentAction = trimField(emergentAction, 1024),
		persistentAction = trimField(persistentAction, 1024),
		hasName = hasName,
		hasNick = hasNick,
		hasExam = hasExam,
		canDetDesc = canDetDesc,
		canImage = canImage == true,
	}

	entry.rev = self:ComputeRosterRevision(entry)

	return entry
end

local function CollectLoadedSources(idList)
	local found = {}
	local missing = {}

	for _, id in ipairs(idList) do
		local loaded = ix.char.loaded[id]

		if (loaded) then
			local idx = loaded:GetFaction()
			local fac = ix.faction.indices[idx]

			found[id] = {
				name = loaded:GetName(),
				description = loaded:GetDescription(),
				model = loaded:GetModel(),
				faction = (fac and fac.uniqueID) or (loaded.vars and loaded.vars.faction) or "",
				data = loaded:GetData() or {},
			}
		else
			missing[#missing + 1] = id
		end
	end

	return found, missing
end

local function FetchCharacterSources(idList, callback)
	local found, missing = CollectLoadedSources(idList)

	if (#missing == 0) then
		callback(found)
		return
	end

	local query = mysql:Select("ix_characters")
		query:Select("id")
		query:Select("name")
		query:Select("description")
		query:Select("model")
		query:Select("faction")
		query:Select("data")
		query:WhereIn("id", missing)
		query:Callback(function(result)
			if (istable(result)) then
				for _, row in ipairs(result) do
					local id = tonumber(row.id)

					if (id) then
						found[id] = {
							name = row.name,
							description = row.description,
							model = row.model,
							faction = row.faction,
							data = row.data,
						}
					end
				end
			end

			callback(found)
		end)
	query:Execute()
end

local function ClampNetString(str, maxLen)
	str = tostring(str or "")

	if (#str > maxLen) then
		return string.sub(str, 1, maxLen)
	end

	return str
end

local function WriteRosterEntry(entry)
	net.WriteUInt(entry.id, 32)
	net.WriteString(ClampNetString(entry.rev, 32))
	net.WriteString(ClampNetString(entry.name, 128))
	net.WriteString(ClampNetString(entry.nick, 64))
	net.WriteString(ClampNetString(entry.fullName, 128))
	net.WriteString(ClampNetString(entry.description, 1024))
	net.WriteString(ClampNetString(entry.model, 260))
	net.WriteUInt(math.Clamp(tonumber(entry.skin) or 0, 0, 255), 8)
	net.WriteString(ClampNetString(entry.faction, 64))
	net.WriteString(ClampNetString(entry.detDesc, 8000))
	net.WriteString(ClampNetString(entry.imageURL, PLUGIN.MAX_URL_LENGTH))
	net.WriteString(ClampNetString(entry.emergentAction, 1024))
	net.WriteString(ClampNetString(entry.persistentAction, 1024))
	net.WriteBool(entry.hasName == true)
	net.WriteBool(entry.hasNick == true)
	net.WriteBool(entry.hasExam == true)
	net.WriteBool(entry.canDetDesc == true)
	net.WriteBool(entry.canImage == true)
end

local function SendRosterChunks(client, entries)
	local chunkSize = PLUGIN.ROSTER_CHUNK_SIZE
	local total = #entries
	local index = 1

	if (total == 0) then
		net.Start("ixDetDescRosterSyncChunk")
			net.WriteBool(true)
			net.WriteUInt(0, 8)
		net.Send(client)
		return
	end

	local function sendNext()
		if (!IsValid(client)) then
			return
		end

		local batch = {}

		while (index <= total and #batch < chunkSize) do
			batch[#batch + 1] = entries[index]
			index = index + 1
		end

		local finished = index > total

		net.Start("ixDetDescRosterSyncChunk")
			net.WriteBool(finished)
			net.WriteUInt(#batch, 8)

			for _, entry in ipairs(batch) do
				WriteRosterEntry(entry)
			end
		net.Send(client)

		if (!finished) then
			timer.Simple(0.05, sendNext)
		end
	end

	sendNext()
end

net.Receive("ixDetDescRosterSyncRequest", function(_, client)
	local character = IsValid(client) and client:GetCharacter()

	if (!character) then
		return
	end

	-- Rate-limit roster pulls.
	local now = CurTime()

	if (client.ixDetDescRosterNext and client.ixDetDescRosterNext > now) then
		return
	end

	client.ixDetDescRosterNext = now + 1

	local count = net.ReadUInt(16)

	if (count > 2048) then
		return
	end

	local clientRevs = {}

	for i = 1, count do
		local id = net.ReadUInt(32)
		local rev = net.ReadString()

		if (id > 0) then
			clientRevs[id] = rev
		end
	end

	local knownSet = PLUGIN:GetRosterKnownSet(character)
	local knownList = {}

	for id in pairs(knownSet) do
		-- Never let the client invent tracking for real characters they do not know.
		knownList[#knownList + 1] = id
	end

	if (#knownList == 0) then
		SendRosterChunks(client, {})
		return
	end

	FetchCharacterSources(knownList, function(sources)
		if (!IsValid(client) or client:GetCharacter() != character) then
			return
		end

		local deltas = {}

		for _, id in ipairs(knownList) do
			local source = sources[id]

			-- Missing DB row (fully purged) — skip safely; client may keep a stale local copy.
			if (source) then
				local entry = PLUGIN:BuildRosterEntry(character, id, source)

				if (entry and clientRevs[id] != entry.rev) then
					deltas[#deltas + 1] = entry
				end
			end
		end

		SendRosterChunks(client, deltas)
	end)
end)

net.Receive("ixEditDetailedDescriptions", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local textEntryURL = net.ReadString()
	local text = net.ReadString()
	local callingClientSteamName = net.ReadString()

	-- Preserve original admin-edit targeting by Steam name.
	local target = client

	for _, ply in player.Iterator() do
		if (ply:SteamName() == callingClientSteamName) then
			target = ply
			break
		end
	end

	if (!IsValid(target) or !target:GetCharacter()) then
		return
	end

	-- Only the editing client (or staff using the existing flow) should land here; keep parity with original.
	if (target != client and !client:IsAdmin()) then
		return
	end

	local character = target:GetCharacter()
	character:SetData("textDetDescData", text)

	local trimmed = string.Trim(tostring(textEntryURL or ""))

	if (trimmed == "" or trimmed == "Reference Image URL") then
		character:SetData("textDetDescDataURL", nil)
		PLUGIN:SyncDescriptionImageNetVar(character)
		return
	end

	local valid, normalized = PLUGIN:IsValidDescriptionImageURL(trimmed)

	if (!valid) then
		client:NotifyLocalized("detDescInvalidURL")
		PLUGIN:SyncDescriptionImageNetVar(character)
		return
	end

	if (!PLUGIN:CharacterCanUseDescriptionImages(character)) then
		client:NotifyLocalized("detDescImageBlocked")
		PLUGIN:SyncDescriptionImageNetVar(character)
		return
	end

	character:SetData("textDetDescDataURL", normalized)
	PLUGIN:SyncDescriptionImageNetVar(character)
end)

function PLUGIN:OnPlayerOptionSelected(client, callingClient, option)
	if (option != "Examine") then
		return
	end

	if (!IsValid(client) or !IsValid(callingClient)) then
		return
	end

	local targetChar = client:GetCharacter()
	local viewerChar = callingClient:GetCharacter()

	if (!targetChar or !viewerChar) then
		return
	end

	if (ix.config.Get("detDescExamineRecognition", true) and viewerChar:GetID() != targetChar:GetID()) then
		AddRecognizedID(viewerChar, "rgn_exam", targetChar:GetID())
	end

	local textEntryData = targetChar:GetData("textDetDescData", nil) or "No detailed description found."
	local textEntryDataURL = targetChar:GetData("textDetDescDataURL", nil) or "No detailed description found."

	-- Hide blocked/invalid image URL from the examine UI button path.
	if (!PLUGIN:CharacterCanUseDescriptionImages(targetChar)
		or !PLUGIN:IsValidDescriptionImageURL(textEntryDataURL)) then
		if (textEntryDataURL != "No detailed description found.") then
			textEntryDataURL = "No detailed description found."
		end
	end

	net.Start("ixOpenDetailedDescriptions")
		net.WriteEntity(client)
		net.WriteString(textEntryData)
		net.WriteString(textEntryDataURL)
	net.Send(callingClient)
end
