ix.spy = ix.spy or {}

-- Old flat thresholds (systems / signal subskills) kept for migration reference.
ix.spy.SYSTEMS_STATUS_FLAT = 15
ix.spy.SYSTEMS_STORAGE_FLAT = 20
ix.spy.SIGNAL_TECH_FLAT = 20

function ix.spy.GetRpg()
	return ix.haven and ix.haven.rpg or nil
end

--- SF2e gate for listening-device inspection / FST tech. Passivetips never roll DCs.
function ix.spy.GetViewerRequirement(kind)
	local rpg = ix.spy.GetRpg()

	if (!rpg or !rpg.RequirementFromLegacyFlat) then
		return nil
	end

	if (kind == "systems_status") then
		return rpg.RequirementFromLegacyFlat({
			skill = "computers",
			flat = ix.spy.SYSTEMS_STATUS_FLAT,
			label = "Device Status"
		})
	end

	if (kind == "systems_storage") then
		return rpg.RequirementFromLegacyFlat({
			skill = "computers",
			flat = ix.spy.SYSTEMS_STORAGE_FLAT,
			label = "Device Storage"
		})
	end

	if (kind == "signal_tech") then
		return rpg.RequirementFromLegacyFlat({
			skill = "computers",
			flat = ix.spy.SIGNAL_TECH_FLAT,
			item = "systems_toolkit",
			label = "FST-82 Technical"
		})
	end

	if (kind == "parasite_detect") then
		return rpg.RequirementFromLegacyFlat({
			perception = true,
			flat = ix.spy.PARASITE_AWARENESS_THRESHOLD or 32,
			label = "Detect Listening Device"
		})
	end
end

function ix.spy.ViewerMeetsRequirement(character, kindOrReq)
	local rpg = ix.spy.GetRpg()

	if (!rpg or !rpg.MeetsRequirements) then
		return false
	end

	local req = isstring(kindOrReq) and ix.spy.GetViewerRequirement(kindOrReq) or kindOrReq

	return rpg.MeetsRequirements(character, req)
end

--- Legacy numeric shim (always 0 under SF2e). Prefer ViewerMeetsRequirement.
function ix.spy.GetViewerSubskillTotal(character, key)
	if (!character) then
		return 0
	end

	local rpg = ix.spy.GetRpg()

	if (rpg and rpg.GetSubskillDisplayTotal) then
		return rpg.GetSubskillDisplayTotal(character, key)
	end

	if (character.GetSubskill) then
		return math.max(math.floor(tonumber(character:GetSubskill(key, 0)) or 0), 0)
	end

	return 0
end

function ix.spy.GetViewerSystemsSkill(character)
	return ix.spy.GetViewerSubskillTotal(character, "systems")
end

function ix.spy.GetViewerSignalSkill(character)
	return ix.spy.GetViewerSubskillTotal(character, "signal")
end

function ix.spy.GetTooltipViewerCharacter(item)
	local character = LocalPlayer and IsValid(LocalPlayer()) and LocalPlayer():GetCharacter() or nil

	if (SERVER and item and item.player and IsValid(item.player)) then
		character = item.player:GetCharacter()
	end

	return character
end

function ix.spy.CharacterHasInventoryItem(character, uniqueID)
	if (!character or !uniqueID or uniqueID == "") then
		return false
	end

	local inventory = character:GetInventory()

	if (!inventory or !inventory.GetItemsByUniqueID) then
		return false
	end

	local items = inventory:GetItemsByUniqueID(uniqueID)

	return items and next(items) != nil
end

function ix.spy.CanViewFst82TechnicalDetails(character)
	return ix.spy.ViewerMeetsRequirement(character, "signal_tech")
end

function ix.spy.CanConfigureFst82Device(item, client)
	if (!ix.spy.CanManageDevice(item, client)) then
		return false
	end

	local character = IsValid(client) and client:GetCharacter()

	return ix.spy.CharacterHasInventoryItem(character, "systems_toolkit")
end

function ix.spy.CanConfigureFst82Frequency(item, client)
	if (!ix.spy.CanManageDevice(item, client)) then
		return false
	end

	local character = IsValid(client) and client:GetCharacter()

	return ix.spy.CanViewFst82TechnicalDetails(character)
end

function ix.spy.GetFst82TechnicalTooltipLines(item, character)
	if (!item or !ix.spy.CanViewFst82TechnicalDetails(character)) then
		return {}
	end

	local freq = ix.spy.NormalizeFrequency(item:GetData("frequency", ix.config.Get("spyDefaultFrequency", "412.5")))
	local label = item:GetData("deviceName", string.format("FST-82 #%d", item:GetID()))

	return {
		"Frequency: " .. freq .. " MHz",
		"Label: " .. label,
	}
end

function ix.spy.FormatStorageFillPercent(count)
	count = math.max(tonumber(count) or 0, 0)
	local maxEntries = ix.spy.GetMaxLogEntries()

	if (maxEntries <= 0) then
		return 0
	end

	return math.min(100, math.floor((count / maxEntries) * 1000) / 10)
end

function ix.spy.GetRecordingGatedTooltipLines(item, logCount, options, character)
	logCount = logCount or 0
	options = options or {}
	character = character or ix.spy.GetTooltipViewerCharacter(item)

	if (!item) then
		return {}
	end

	local lines = {}

	if (options.showStatus != false and ix.spy.ViewerMeetsRequirement(character, "systems_status")) then
		lines[#lines + 1] = "Status: " .. ix.spy.RecordingStateText(item)
	end

	if (options.showStorage != false and ix.spy.ViewerMeetsRequirement(character, "systems_storage")) then
		lines[#lines + 1] = string.format("Storage: %.1f%%", ix.spy.FormatStorageFillPercent(logCount))
	end

	return lines
end

function ix.spy.AppendRecordingTooltipLines(item, lines, logCount, options)
	logCount = logCount or 0
	options = options or {}

	if (!istable(lines) or !item) then
		return lines
	end

	for _, line in ipairs(ix.spy.GetRecordingGatedTooltipLines(item, logCount, options)) do
		lines[#lines + 1] = line
	end

	return lines
end

function ix.spy.GetItemLogDataKey(uniqueID)
	if (uniqueID == "kas_band") then
		return "entries"
	end

	if (uniqueID == "dkr12" or uniqueID == "gest_kabel" or uniqueID == "fst82") then
		return "logs"
	end
end

function ix.spy.ComputeItemStoredCount(item)
	if (!item) then
		return 0
	end

	local key = ix.spy.GetItemLogDataKey(item.uniqueID)

	if (key) then
		-- GetData resolves server-shadow storage; clients only have storedCount
		local data = item:GetData(key, nil)

		if (istable(data)) then
			return #data + (tonumber(item:GetData("coldCount", 0)) or 0)
		end
	end

	return math.max(tonumber(item:GetData("storedCount", 0)) or 0, 0)
end

function ix.spy.GetItemStoredCount(item)
	if (!item) then
		return 0
	end

	if (SERVER) then
		return ix.spy.ComputeItemStoredCount(item)
	end

	return math.max(tonumber(item:GetData("storedCount", 0)) or 0, 0)
end

function ix.spy.GetLoggerStoredCount(logger)
	if (!logger or logger.uniqueID != "kas_logger") then
		return 0
	end

	if (SERVER) then
		local tape = ix.spy.GetLoggerTape(logger)

		return tape and ix.spy.ComputeItemStoredCount(tape) or 0
	end

	return math.max(tonumber(logger:GetData("tapeStoredCount", 0)) or 0, 0)
end

function ix.spy.BuildRecordingItemDescription(item, extraLine)
	local lines = {item.description or ""}

	if (extraLine and extraLine != "") then
		lines[#lines + 1] = extraLine
	end

	return table.concat(lines, "\n")
end

function ix.spy.GetFactionUniqueIDFromSnapshot(snapshot)
	if (!istable(snapshot)) then
		return
	end

	if (isstring(snapshot.faction) and snapshot.faction != "") then
		return string.lower(snapshot.faction)
	end

	local idx = tonumber(snapshot.factionIndex)

	if (idx and ix.faction.indices[idx]) then
		return string.lower(ix.faction.indices[idx].uniqueID or "")
	end
end

function ix.spy.GetRecordedSpeakerLabel(character, snapshot)
	if (ix.spy.IsReplikaSnapshot(snapshot)) then
		return ix.spy.GetReplikaClassLabel(snapshot)
	end

	if (character and character.GetName and istable(snapshot)) then
		local factionIndex = tonumber(snapshot.factionIndex)
		local faction = factionIndex and ix.faction.indices[factionIndex]
			or ix.faction.Get(ix.spy.GetFactionUniqueIDFromSnapshot(snapshot) or "")

		if (faction and faction.isGloballyRecognized) then
			local name = tostring(character:GetName() or ""):Trim()

			if (name != "") then
				return name
			end
		end
	end

	return ix.spy.GetUnidentifiedSpeakerLabel(snapshot)
end

function ix.spy.GetClassUniqueIDFromSnapshot(snapshot)
	if (!istable(snapshot)) then
		return
	end

	if (isstring(snapshot.class) and snapshot.class != "" and snapshot.class != "Unknown") then
		return string.lower(snapshot.class)
	end

	local idx = tonumber(snapshot.classIndex)

	if (idx and ix.class.list[idx]) then
		return string.lower(ix.class.list[idx].uniqueID or "")
	end
end

function ix.spy.IsSnapshotFemale(snapshot)
	if (!istable(snapshot)) then
		return false
	end

	local classUID = ix.spy.GetClassUniqueIDFromSnapshot(snapshot)
	local classTable = classUID and ix.class.Get(classUID)
	local model = snapshot.model

	if (classTable and classTable.models and isstring(model) and model != "") then
		for _, data in pairs(classTable.models) do
			if (data.mdl == model and data.gender == "female") then
				return true
			end
		end
	end

	if (classUID and string.find(classUID, "replika", 1, true) and classUID != "replika_adlr") then
		return true
	end

	return snapshot.isFemale == true
end

function ix.spy.IsReplikaSnapshot(snapshot)
	if (!istable(snapshot)) then
		return false
	end

	local factionUID = ix.spy.GetFactionUniqueIDFromSnapshot(snapshot) or ""
	local classUID = ix.spy.GetClassUniqueIDFromSnapshot(snapshot) or ""

	return factionUID == "replika" or string.find(classUID, "replika", 1, true)
end

function ix.spy.IsReplikaSpeakerCharID(speakerCharID, speakerRow)
	if (istable(speakerRow)) then
		local factionUID = isstring(speakerRow.faction) and string.lower(speakerRow.faction) or ""
		local classUID = isstring(speakerRow.class) and string.lower(speakerRow.class) or ""

		if (factionUID == "replika" or string.find(classUID, "replika", 1, true)) then
			return true
		end
	end

	local loaded = ix.char.loaded[speakerCharID]

	if (loaded) then
		return ix.spy.IsReplikaSnapshot(ix.spy.BuildSpeakerSnapshot(loaded))
	end

	return false
end

function ix.spy.GetReplikaClassLabel(snapshot)
	local classUID = ix.spy.GetClassUniqueIDFromSnapshot(snapshot)
	local classTable = ix.class.Get(snapshot and snapshot.class) or (classUID and ix.class.Get(classUID))

	if (classTable and isstring(classTable.name) and classTable.name != "") then
		return classTable.name
	end

	if (classTable) then
		local shortName = isstring(classTable.shortName) and classTable.shortName:Trim() or ""

		if (shortName != "") then
			return shortName
		end
	end

	if (classUID) then
		local token = string.match(classUID, "replika_(.+)$") or classUID
		local label = string.match(token, "^(%a+)")

		if (label and label != "") then
			return string.upper(label)
		end
	end

	return "Replika"
end

function ix.spy.GetUnidentifiedSpeakerLabel(snapshot)
	if (!istable(snapshot)) then
		return "Unknown"
	end

	local factionUID = ix.spy.GetFactionUniqueIDFromSnapshot(snapshot) or ""
	local classUID = ix.spy.GetClassUniqueIDFromSnapshot(snapshot) or ""

	if (factionUID == "replika" or string.find(classUID, "replika", 1, true)) then
		return ix.spy.GetReplikaClassLabel(snapshot)
	end

	if (factionUID == "gestalt" or string.find(classUID, "gestalt", 1, true)) then
		if (ix.spy.IsSnapshotFemale(snapshot)) then
			return "Gestalt, Female"
		end

		return "Gestalt, Male"
	end

	return "Unknown"
end

function ix.spy.GetSpeakerKindFromSnapshot(snapshot)
	if (!istable(snapshot)) then
		return "unknown"
	end

	local factionUID = ix.spy.GetFactionUniqueIDFromSnapshot(snapshot) or ""
	local classUID = ix.spy.GetClassUniqueIDFromSnapshot(snapshot) or ""

	if (factionUID == "replika" or string.find(classUID, "replika", 1, true)) then
		return "replika"
	end

	if (factionUID == "gestalt" or string.find(classUID, "gestalt", 1, true)) then
		return "gestalt"
	end

	return "unknown"
end

function ix.spy.InferSpeakerKind(entry)
	if (!istable(entry)) then
		return "unknown"
	end

	if (isstring(entry.speakerKind) and entry.speakerKind != "") then
		return entry.speakerKind
	end

	local label = tostring(entry.speakerLabel or "")

	if (string.find(label, "Gestalt", 1, true)) then
		return "gestalt"
	end

	if (label == "Unknown" or label == L("someone")) then
		return "unknown"
	end

	if (label != "") then
		return "replika"
	end

	return "unknown"
end

function ix.spy.GetLogSpeakerColor(entry)
	local kind = ix.spy.InferSpeakerKind(entry)

	if (kind == "replika") then
		return Color(220, 80, 80)
	end

	if (kind == "gestalt") then
		return Color(100, 155, 230)
	end

	return Color(170, 100, 210)
end

function ix.spy.BuildSpeakerSnapshot(character)
	if (!character) then
		return
	end

	local classIndex = character.GetClass and character:GetClass() or nil
	local classTable = classIndex and ix.class.list[classIndex] or nil
	local factionIndex = character.GetFaction and character:GetFaction() or nil
	local factionTable = factionIndex and ix.faction.indices[factionIndex] or nil
	local player = character.GetPlayer and character:GetPlayer() or nil
	local model = character.GetModel and character:GetModel() or nil
	local isFemale = false

	if (IsValid(player) and player.IsFemale) then
		isFemale = player:IsFemale()
	end

	return {
		charID = character:GetID(),
		faction = factionTable and factionTable.uniqueID or character.vars.faction,
		factionIndex = factionIndex,
		class = classTable and classTable.uniqueID or character.vars.class,
		classIndex = classIndex,
		model = model,
		isFemale = isFemale,
	}
end

function ix.spy.GetLogSpeakerKey(entry)
	if (!istable(entry)) then
		return "unknown"
	end

	if (entry.anonymous) then
		return "anonymous"
	end

	if (entry.speakerCharID) then
		return tostring(entry.speakerCharID)
	end

	return entry.speakerKey or "unknown"
end

-- JSON round-trips turn digit string keys into numbers; re-key so name lookups match.
function ix.spy.NormalizeSpeakerNames(names)
	if (!istable(names)) then
		return {}
	end

	local out = {}

	for charID, name in pairs(names) do
		if (isstring(name) and name != "") then
			out[tostring(charID)] = name
		end
	end

	return out
end

function ix.spy.GetLogSpeakerDisplayName(entry, speakerNames)
	if (!istable(entry)) then
		return "Unknown"
	end

	if (entry.anonymous) then
		return L("someone")
	end

	local charID = entry.speakerCharID and tostring(entry.speakerCharID) or nil

	if (charID and istable(speakerNames)) then
		-- names loaded from JSON may carry numeric keys; check both
		local name = speakerNames[charID]

		if (!isstring(name) or name == "") then
			name = speakerNames[tonumber(charID)]
		end

		if (isstring(name) and name != "") then
			return name
		end
	end

	if (isstring(entry.speakerLabel) and entry.speakerLabel != "") then
		return entry.speakerLabel
	end

	return "Unknown"
end

function ix.spy.LogsHaveIdentifiableSpeakers(logs, speakerNames)
	return ix.spy.CountIdentifyWorkEntries(logs, speakerNames) > 0
end

function ix.spy.GetEntryLanguageUid(entry)
	if (!istable(entry) or !ix.spy.LogEntryHasLanguage(entry)) then
		return ""
	end

	local uid = tostring(entry.languageUid or ""):Trim()

	if (uid == "") then
		uid = ix.spy.GetServerDefaultLanguage()
	end

	return uid
end

function ix.spy.IsServerDefaultLogLanguage(languageUid)
	languageUid = tostring(languageUid or ""):Trim()
	local serverDefault = ix.spy.GetServerDefaultLanguage()

	if (serverDefault == "") then
		return languageUid == ""
	end

	return languageUid == "" or languageUid == serverDefault
end

function ix.spy.IsGloballyRecognizedSpeakerEntry(entry)
	if (!istable(entry) or entry.anonymous) then
		return false
	end

	-- replikas stay class-labelled until personally identified
	if (entry.speakerKind == "replika" or ix.spy.InferSpeakerKind(entry) == "replika") then
		return false
	end

	return false
end

function ix.spy.EntryNeedsIdentifyWork(entry, speakerNames)
	if (!istable(entry) or !entry.speakerCharID or entry.anonymous) then
		return false
	end

	if (ix.spy.IsGloballyRecognizedSpeakerEntry(entry)) then
		return false
	end

	local charID = tostring(entry.speakerCharID)

	if (istable(speakerNames)) then
		local name = speakerNames[charID]

		if (!isstring(name) or name == "") then
			name = speakerNames[tonumber(charID)]
		end

		if (isstring(name) and name != "") then
			return false
		end
	end

	return true
end

function ix.spy.CountIdentifyWorkEntries(logs, speakerNames)
	local count = 0

	for _, entry in ipairs(logs or {}) do
		if (ix.spy.EntryNeedsIdentifyWork(entry, speakerNames)) then
			count = count + 1
		end
	end

	return count
end

ix.spy.REVIEW_ENTRY_DURATION = 0.5
ix.spy.TRANSCRIBE_ENTRY_DURATION = 1

function ix.spy.GetServerDefaultLanguage()
	if (!ix.config) then
		return ""
	end

	return string.Trim(tostring(ix.config.Get("languagesServerDefault", "") or ""))
end

function ix.spy.GetServerDefaultLanguageName()
	return ix.spy.GetLogLanguageShortName(ix.spy.GetServerDefaultLanguage())
end

function ix.spy.LanguageUidCandidates(languageUid)
	languageUid = tostring(languageUid or ""):Trim()
	local candidates = {}

	if (languageUid == "") then
		return candidates
	end

	candidates[#candidates + 1] = languageUid

	if (string.sub(languageUid, 1, 9) == "language_") then
		candidates[#candidates + 1] = string.sub(languageUid, 10)
	else
		candidates[#candidates + 1] = "language_" .. languageUid
	end

	return candidates
end

function ix.spy.ResolveLanguageDef(languageUid)
	languageUid = tostring(languageUid or ""):Trim()

	if (languageUid == "" or !ix.languages) then
		return
	end

	local all

	if (isfunction(ix.languages.GetAll)) then
		all = ix.languages:GetAll()
	elseif (istable(ix.languages.stored)) then
		all = ix.languages.stored
	end

	if (!istable(all)) then
		return
	end

	for _, id in ipairs(ix.spy.LanguageUidCandidates(languageUid)) do
		local langDef = all[id]

		if (istable(langDef)) then
			return langDef
		end
	end

	if (isfunction(ix.languages.FindByID)) then
		for _, id in ipairs(ix.spy.LanguageUidCandidates(languageUid)) do
			local langDef = ix.languages:FindByID(id)

			if (istable(langDef)) then
				return langDef
			end
		end
	end
end

local function languageShortNameFromDef(langDef)
	if (!istable(langDef)) then
		return
	end

	local listName = isstring(langDef.helpListName) and langDef.helpListName:Trim() or ""

	if (listName != "") then
		return listName
	end

	local name = isstring(langDef.name) and langDef.name:Trim() or ""

	if (name != "") then
		return name
	end

	local displayName = isstring(langDef.helpDisplayName) and langDef.helpDisplayName:Trim() or ""

	if (displayName != "") then
		return displayName
	end
end

local function languageShortNameFromPresetSlug(slug)
	if (!isstring(slug) or slug == "" or !ix.langtables or !istable(ix.langtables.presets)) then
		return
	end

	local preset = ix.langtables.presets[slug]

	if (!istable(preset)) then
		return
	end

	local listName = isstring(preset.helpListName) and preset.helpListName:Trim() or ""

	if (listName != "") then
		return listName
	end

	local displayName = isstring(preset.helpDisplayName) and preset.helpDisplayName:Trim() or ""

	if (displayName != "") then
		return displayName
	end
end

function ix.spy.GetLogLanguageShortName(languageUid)
	languageUid = tostring(languageUid or ""):Trim()

	if (languageUid == "") then
		languageUid = ix.spy.GetServerDefaultLanguage()
	end

	if (languageUid == "") then
		return "Standard"
	end

	local name = languageShortNameFromDef(ix.spy.ResolveLanguageDef(languageUid))

	if (name) then
		return name
	end

	for _, id in ipairs(ix.spy.LanguageUidCandidates(languageUid)) do
		local slug = string.match(id, "^language_(.+)$") or id
		name = languageShortNameFromPresetSlug(slug)

		if (name) then
			return name
		end
	end

	-- stored value might already be a display name, not a uniqueID
	if (!string.find(languageUid, "^language_", 1, false)) then
		return languageUid
	end

	local slug = string.match(languageUid, "^language_(.+)$")

	if (slug) then
		slug = string.gsub(string.gsub(slug, "^sig_", ""), "_", " ")

		if (slug != "") then
			return slug:sub(1, 1):upper() .. slug:sub(2)
		end
	end

	return languageUid
end

-- returns language uniqueID, base speech mode, and whether to skip the send
function ix.spy.ParseLogLanguage(chatType)
	chatType = string.lower(chatType or "")

	if (chatType == "") then
		return nil, nil, false
	end

	if (string.sub(chatType, -8) == "_unknown") then
		return nil, nil, true
	end

	local all = ix.languages and ix.languages.GetAll and ix.languages:GetAll() or {}

	if (all[chatType]) then
		if (all[chatType].isSignLanguage == true) then
			return nil, nil, true
		end

		return chatType, "ic", false
	end

	local prefixes = {
		{"whisper_", "w"},
		{"yell_", "y"},
		{"scream_", "scream"},
	}

	for _, data in ipairs(prefixes) do
		local prefix, mode = data[1], data[2]

		if (string.sub(chatType, 1, #prefix) == prefix) then
			local lang = string.sub(chatType, #prefix + 1)

			if (all[lang]) then
				if (all[lang].isSignLanguage == true) then
					return nil, nil, true
				end

				return lang, mode, false
			end
		end
	end

	if (ix.spy.IsLanguagelessChatType(chatType)) then
		return nil, chatType, false
	end

	if (ix.spy.DEFAULT_CHAT_TYPES[chatType]) then
		local serverDefault = ix.spy.GetServerDefaultLanguage()

		if (serverDefault != "") then
			return serverDefault, chatType, false
		end

		return nil, chatType, false
	end

	if (ix.chat.classes[chatType]) then
		return nil, chatType, false
	end

	return nil, nil, false
end

function ix.spy.IsForeignLogLanguage(languageUid)
	languageUid = tostring(languageUid or "")

	if (languageUid == "") then
		return false
	end

	local serverDefault = ix.spy.GetServerDefaultLanguage()

	if (serverDefault == "") then
		return true
	end

	return languageUid != serverDefault
end

function ix.spy.GetViewerLanguageFluency(character, languageUid)
	if (!character or !languageUid or languageUid == "") then
		return nil
	end

	if (character.GetEffectiveLanguageFluency) then
		return character:GetEffectiveLanguageFluency(languageUid)
	end

	return nil
end

function ix.spy.IsLogEntryNotated(entry)
	if (!istable(entry)) then
		return false
	end

	if (entry.languageNotated == true) then
		return true
	end

	local uid = tostring(entry.notatedLanguageUid or "")

	return uid != ""
end

function ix.spy.GetLogLanguageTag(entry, viewerChar)
	if (!istable(entry) or !ix.spy.LogEntryHasLanguage(entry)) then
		return nil
	end

	local uid = ix.spy.GetEntryLanguageUid(entry)

	if (ix.spy.IsServerDefaultLogLanguage(uid)) then
		return ix.spy.GetLogLanguageShortName(uid)
	end

	if (ix.spy.IsLogEntryNotated(entry)) then
		local notatedName = entry.notatedLanguageName

		if (isstring(notatedName) and notatedName:Trim() != "") then
			return notatedName:Trim()
		end

		return ix.spy.GetLogLanguageShortName(entry.notatedLanguageUid or uid)
	end

	if (!ix.spy.CanViewerRecognizeLogLanguage(viewerChar, uid)) then
		return "???"
	end

	return ix.spy.GetLogLanguageShortName(uid)
end

function ix.spy.CanViewerRecognizeLogLanguage(viewerChar, languageUid)
	languageUid = tostring(languageUid or ""):Trim()

	if (languageUid == "") then
		languageUid = ix.spy.GetServerDefaultLanguage()
	end

	if (ix.spy.IsServerDefaultLogLanguage(languageUid)) then
		return true
	end

	if (!viewerChar) then
		return false
	end

	if (viewerChar.CanRecognizeLanguage and viewerChar:CanRecognizeLanguage(languageUid)) then
		return true
	end

	local eff = ix.spy.GetViewerLanguageFluency(viewerChar, languageUid)

	return eff != nil
end

function ix.spy.CanViewerNotateLogEntry(viewerChar, entry)
	if (!istable(entry) or !ix.spy.IsForeignLogLanguage(entry.languageUid)) then
		return false
	end

	if (ix.spy.IsLogEntryNotated(entry)) then
		return false
	end

	return ix.spy.CanViewerRecognizeLogLanguage(viewerChar, entry.languageUid)
end

function ix.spy.CanViewerTranslateLogEntry(viewerChar, entry)
	if (!istable(entry) or !ix.spy.IsForeignLogLanguage(entry.languageUid)) then
		return false
	end

	if (isstring(entry.translatedText) and entry.translatedText != "") then
		return false
	end

	local eff = ix.spy.GetViewerLanguageFluency(viewerChar, entry.languageUid)

	return eff != nil and eff >= 80
end

function ix.spy.GetLogDisplayText(entry, viewerChar)
	if (!istable(entry)) then
		return ""
	end

	if (!ix.spy.LogEntryHasLanguage(entry)) then
		return entry.text or ""
	end

	if (isstring(entry.translatedText) and entry.translatedText != "") then
		return entry.translatedText
	end

	local text = entry.text or ""
	local languageUid = entry.languageUid

	if (!ix.spy.IsForeignLogLanguage(languageUid)) then
		return text
	end

	if (!viewerChar or !ix.languages or !ix.languages.MaskTextForFluency) then
		return text
	end

	local eff = ix.spy.GetViewerLanguageFluency(viewerChar, languageUid)

	if (eff == nil) then
		return string.rep("?", math.min(#text, 12))
	end

	if (eff <= 0) then
		return string.rep("?", math.min(#text, 12))
	end

	if (eff >= 80) then
		return text
	end

	local seed = tonumber(entry.speakerCharID) or 0

	return ix.languages.MaskTextForFluency(text, eff, seed)
end

local LOG_TYPE_LABELS = {
	ic = "Speaking",
	w = "Whisper",
	y = "Yelling",
	scream = "Screaming",
	me = "Action",
	it = "Action",
	mec = "Action",
	itclose = "Action",
	mefar = "Conspicuous Action",
	mefarfar = "Conspicuous Action",
	itfar = "Conspicuous Action",
	itfarfar = "Conspicuous Action",
	roll = "Roll",
	havenrpgroll = "Roll",
	looc = "LOOC",
	ooc = "OOC",
	radio = "Radio Speaking",
	radio_whisper = "Radio Whisper",
	radio_yell = "Radio Yell",
	radio_scream = "Radio Scream",
	radio_eavesdrop = "Speaking",
	radio_eavesdrop_whisper = "Whispering",
	radio_eavesdrop_yell = "Yelling",
	radio_eavesdrop_scream = "Screaming",
}

local function chatBaseColor()
	return ix.config.Get("chatColor", Color(242, 230, 160))
end

local function languageSpeechColor(chatType)
	chatType = string.lower(chatType or "")

	if (chatType == "w") then
		return ix.config.Get("languagesChatColorWhisper", Color(220, 220, 115))
	end

	if (chatType == "y") then
		return ix.config.Get("languagesChatColorYell", Color(236, 234, 226))
	end

	if (chatType == "scream") then
		return ix.config.Get("languagesChatColorScream", Color(220, 40, 40))
	end

	return ix.config.Get("languagesChatColorIc", chatBaseColor())
end

local function onChatAddOnlyColor(chatType)
	chatType = string.lower(chatType or "")

	if (chatType == "it") then
		local color = chatBaseColor()

		return Color(math.min(color.r + 20, 255), math.min(color.g + 20, 255), math.min(color.b + 60, 255))
	end

	if (chatType == "itfar") then
		return ix.config.Get("chatColorItFar", Color(111, 98, 165))
	end

	if (chatType == "itfarfar") then
		return ix.config.Get("chatColorItFarFar", Color(111, 98, 165))
	end

	if (chatType == "itclose") then
		return ix.config.Get("chatColorItClose", Color(184, 164, 255))
	end

	if (chatType == "looc" or chatType == "ooc" or chatType == "roll" or chatType == "havenrpgroll") then
		return ix.spy.OOC_LOG_TAG_COLOR
	end
end

ix.spy.OOC_LOG_TAG_COLOR = Color(255, 80, 80)

ix.spy.OOC_LOG_CHAT_TYPES = {
	ooc = true,
	looc = true,
	roll = true,
	havenrpgroll = true,
}

function ix.spy.IsOutOfCharacterLogType(chatType)
	chatType = string.lower(tostring(chatType or ""))

	if (ix.spy.OOC_LOG_CHAT_TYPES[chatType]) then
		return true
	end

	local class = ix.chat and ix.chat.classes and ix.chat.classes[chatType]

	return istable(class) and class.isOOC == true
end

function ix.spy.GetLogTypeTagColor(chatType, entry)
	if (ix.spy.IsOutOfCharacterLogType(chatType)) then
		return ix.spy.OOC_LOG_TAG_COLOR
	end
end

function ix.spy.GetLogTypeLabel(chatType)
	chatType = string.lower(chatType or "")

	return LOG_TYPE_LABELS[chatType] or string.upper(chatType)
end

function ix.spy.GetLogTypeColor(chatType, entry)
	chatType = string.lower(chatType or "")

	if (istable(entry) and isstring(entry.languageUid) and entry.languageUid != "" and (chatType == "ic" or chatType == "w" or chatType == "y" or chatType == "scream")) then
		return languageSpeechColor(chatType)
	end

	local class = ix.chat and ix.chat.classes and ix.chat.classes[chatType]

	if (class) then
		if (isfunction(class.GetColor)) then
			local ok, color = pcall(class.GetColor, class, nil, "")

			if (ok and istable(color) and color.r) then
				return color
			end
		end

		if (class.color) then
			return class.color
		end
	end

	local fallback = onChatAddOnlyColor(chatType)

	if (fallback) then
		return fallback
	end

	return Color(200, 70, 70)
end

local ME_CHAT_TYPES = {
	me = true,
	mec = true,
	mefar = true,
	mefarfar = true,
}

local IT_CHAT_TYPES = {
	it = true,
	itclose = true,
	itfar = true,
	itfarfar = true,
}

function ix.spy.GetLogSpeakerDelimiter(chatType)
	chatType = string.lower(tostring(chatType or ""))

	if (ME_CHAT_TYPES[chatType]) then
		return " "
	end

	if (IT_CHAT_TYPES[chatType]) then
		return " | "
	end

	return ": "
end

function ix.spy.FormatLogLine(entry, speakerNames, viewerChar, lineNumber)
	local stamp = entry.timeStamp or "??:??:??"
	local lineTag = tonumber(lineNumber) and (" #%d"):format(lineNumber) or ""
	local langTag = ix.spy.GetLogLanguageTag(entry, viewerChar)
	local typeLabel = ix.spy.GetLogTypeLabel(entry.chatType)
	local speaker = ix.spy.GetLogSpeakerDisplayName(entry, speakerNames)
	local text = ix.spy.GetLogDisplayText(entry, viewerChar)
	local delimiter = ix.spy.GetLogSpeakerDelimiter(entry.chatType)

	if (langTag) then
		return string.format("[%s%s] [%s] [%s] %s%s%s", stamp, lineTag, langTag, typeLabel, speaker, delimiter, text)
	end

	return string.format("[%s%s] [%s] %s%s%s", stamp, lineTag, typeLabel, speaker, delimiter, text)
end

function ix.spy.BuildLogDisplayText(logs, speakerNames, heading, viewerChar)
	logs = logs or {}
	speakerNames = speakerNames or {}

	local lines = {}

	if (heading and heading != "") then
		lines[#lines + 1] = "Cassette label: " .. heading
		lines[#lines + 1] = ""
	end

	if (#logs == 0) then
		lines[#lines + 1] = "No recordings stored."

		return table.concat(lines, "\n")
	end

	for lineNumber, entry in ipairs(logs) do
		lines[#lines + 1] = ix.spy.FormatLogLine(entry, speakerNames, viewerChar, lineNumber)
	end

	return table.concat(lines, "\n")
end

function ix.spy.SliceLogsForTranscribe(logs, startLine, endLine)
	logs = logs or {}
	local total = #logs

	if (total == 0) then
		return {}
	end

	startLine = math.max(1, math.floor(tonumber(startLine) or 1))
	endLine = math.min(total, math.floor(tonumber(endLine) or total))

	if (startLine > endLine) then
		return {}
	end

	local slice = {}

	for i = startLine, endLine do
		local entry = logs[i]

		if (istable(entry)) then
			slice[#slice + 1] = table.Copy(entry)
		end
	end

	return slice
end

function ix.spy.GetTranscribeTargetMaxLines(uniqueID)
	uniqueID = tostring(uniqueID or "")

	if (uniqueID == "nvs_modul") then
		return ix.spy.GetNvsMaxLogEntries()
	end

	if (ix.spy.GetStorageItemLogDef(uniqueID)) then
		return ix.spy.GetMaxLogEntries()
	end
end

function ix.spy.StorageItemHasRecordings(item)
	if (!item) then
		return false
	end

	if (item.uniqueID == "nvs_modul") then
		return ix.spy.CountNvsArchives(item) > 0
	end

	if (!ix.spy.GetStorageItemLogDef(item.uniqueID)) then
		return false
	end

	return ix.spy.GetItemStoredCount(item) > 0
end

function ix.spy.GetTranscribeTargetDropdownLabel(item)
	if (!item) then
		return "Item"
	end

	if (item.base == "base_writing") then
		return ix.spy.GetWritingItemDropdownLabel(item)
	end

	local label = isfunction(item.GetName) and item:GetName() or item.name or item.uniqueID

	if (item.uniqueID == "nvs_modul") then
		local archiveCount = ix.spy.CountNvsArchives(item)
		local maxArchives = ix.spy.GetNvsMaxArchives()

		return string.format("%s | %d / %d archives", label, archiveCount, maxArchives)
	end

	if (ix.spy.StorageItemHasRecordings(item)) then
		return string.format("%s | %d lines stored", label, ix.spy.GetItemStoredCount(item))
	end

	return label
end

function ix.spy.TranscribeTargetNeedsWritingTool(item)
	return item and item.base == "base_writing"
end

function ix.spy.TranscribeTargetHasLineRange(item)
	if (!item) then
		return false
	end

	return item.base != "base_writing" and ix.spy.GetTranscribeTargetMaxLines(item.uniqueID) != nil
end

function ix.spy.WritingPageHasContent(content)
	if (isstring(content)) then
		return content:Trim() != ""
	end

	return istable(content)
end

function ix.spy.TrimEmptyWritingPages(pages, startFromPage0)
	startFromPage0 = startFromPage0 == true
	local startIndex = startFromPage0 and 0 or 1
	local highest = nil

	for idx, content in pairs(pages or {}) do
		local numIdx = tonumber(idx)

		if (numIdx and numIdx >= startIndex and ix.spy.WritingPageHasContent(content)) then
			highest = highest and math.max(highest, numIdx) or numIdx
		end
	end

	if (!highest) then
		return {[startIndex] = ""}
	end

	local trimmed = {}

	for idx = startIndex, highest do
		trimmed[idx] = pages[idx] or ""
	end

	return trimmed
end

function ix.spy.GetWritingLastContentPageIndex(pages, startFromPage0)
	startFromPage0 = startFromPage0 == true
	local startIndex = startFromPage0 and 0 or 1
	local highest = startIndex - 1

	for idx, content in pairs(pages or {}) do
		local numIdx = tonumber(idx)

		if (numIdx and numIdx >= startIndex and ix.spy.WritingPageHasContent(content)) then
			highest = math.max(highest, numIdx)
		end
	end

	if (highest < startIndex) then
		return startIndex
	end

	return highest
end

function ix.spy.GetWritingDisplayedPageCount(pages, startFromPage0)
	startFromPage0 = startFromPage0 == true
	local lastIndex = ix.spy.GetWritingLastContentPageIndex(pages, startFromPage0)
	local startIndex = startFromPage0 and 0 or 1

	if (startFromPage0) then
		return math.max(1, lastIndex + 1)
	end

	return math.max(1, lastIndex)
end

function ix.spy.EntryNeedsLanguageWork(viewerChar, entry)
	if (!istable(entry) or !viewerChar or !ix.spy.LogEntryHasLanguage(entry)) then
		return false
	end

	if (ix.spy.IsServerDefaultLogLanguage(ix.spy.GetEntryLanguageUid(entry))) then
		return false
	end

	return ix.spy.CanViewerNotateLogEntry(viewerChar, entry) or ix.spy.CanViewerTranslateLogEntry(viewerChar, entry)
end

function ix.spy.CountLanguageWorkEntries(logs, viewerChar)
	local count = 0

	for _, entry in ipairs(logs or {}) do
		if (ix.spy.EntryNeedsLanguageWork(viewerChar, entry)) then
			count = count + 1
		end
	end

	return count
end

function ix.spy.ComputeTranslateDuration(logs, viewerChar)
	return ix.spy.CountLanguageWorkEntries(logs, viewerChar) * ix.spy.REVIEW_ENTRY_DURATION
end

function ix.spy.LogsHaveLanguageWorkRemaining(logs)
	for _, entry in ipairs(logs or {}) do
		if (!istable(entry) or !ix.spy.IsForeignLogLanguage(entry.languageUid)) then
			continue
		end

		if (!ix.spy.IsLogEntryNotated(entry)) then
			return true
		end

		if (!isstring(entry.translatedText) or entry.translatedText == "") then
			return true
		end
	end

	return false
end

function ix.spy.LogsViewerCanLanguageWork(logs, viewerChar)
	return ix.spy.CountLanguageWorkEntries(logs, viewerChar) > 0
end

function ix.spy.LogsHaveUntranslatedForeignLines(logs)
	return ix.spy.LogsHaveLanguageWorkRemaining(logs)
end

function ix.spy.ComputeIdentifyDuration(logs, speakerNames)
	return ix.spy.CountIdentifyWorkEntries(logs, speakerNames) * ix.spy.REVIEW_ENTRY_DURATION
end

function ix.spy.ComputeTranscribeDuration(logs)
	return #(logs or {}) * ix.spy.TRANSCRIBE_ENTRY_DURATION
end

function ix.spy.WritingItemHasCustomTitle(item)
	if (!item or !item.GetData) then
		return false
	end

	local title = item:GetData("title", nil)

	return isstring(title) and title:Trim() != ""
end

function ix.spy.GetWritingItemTypeName(item)
	if (!item) then
		return "Paper"
	end

	return (CLIENT and L(item.name) or item.name) or item.uniqueID or "Paper"
end

function ix.spy.GetWritingItemDropdownLabel(item)
	if (!item) then
		return "Paper"
	end

	local typeName = ix.spy.GetWritingItemTypeName(item)

	if (ix.spy.WritingItemHasCustomTitle(item)) then
		return string.format("%s | %s", item:GetData("title"), typeName)
	end

	return typeName
end

function ix.spy.WritingItemHasContent(item)
	if (!item or !item.GetData) then
		return false
	end

	if (ix.writing and ix.writing.ItemHasContent) then
		return ix.writing.ItemHasContent(item)
	end

	local writingPlugin = ix.plugin.Get("writing")

	if (writingPlugin and writingPlugin.WritingItemHasContent) then
		return writingPlugin:WritingItemHasContent(item)
	end

	local writtenCount = tonumber(item:GetData("writtenCount", nil))

	if (writtenCount != nil) then
		return writtenCount > 0 or item:GetData("owner", 0) != 0
	end

	for _, page in pairs(item:GetData("pages", {})) do
		if (isstring(page) and page:Trim() != "") then
			return true
		end

		if (istable(page)) then
			return true
		end
	end

	return false
end

function ix.spy.SplitTextForWritingPages(text, maxPages, maxLength, startFromPage0)
	maxPages = math.max(1, tonumber(maxPages) or 1)
	maxLength = math.max(1, tonumber(maxLength) or 512)
	startFromPage0 = startFromPage0 == true

	local startIndex = startFromPage0 and 0 or 1
	local pages = {}
	text = tostring(text or "")

	if (text == "") then
		return {[startIndex] = ""}
	end

	local pageNum = 0
	local offset = 1

	while (pageNum < maxPages and offset <= #text) do
		pages[startIndex + pageNum] = string.sub(text, offset, offset + maxLength - 1)
		offset = offset + maxLength
		pageNum = pageNum + 1
	end

	return ix.spy.TrimEmptyWritingPages(pages, startFromPage0)
end

function ix.spy.ResolveTranscriptionHeading(source, storage)
	if (ix.spy.IsLogSourceReceiver(source)) then
		return nil
	end

	if (source.uniqueID == "nvs_modul") then
		return nil
	end

	if (source.uniqueID == "kas_band") then
		local label = source:GetData("label", "")

		if (isstring(label) and label:Trim() != "") then
			return label:Trim()
		end
	end

	return nil
end

function ix.spy.ResolveTranscriptionTitle(source, storage, deviceKey)
	if (ix.spy.IsLogSourceReceiver(source)) then
		return ix.spy.GetReceiverDeviceDisplayName(storage, deviceKey)
	end

	if (source.uniqueID == "nvs_modul") then
		return ix.spy.GetNvsArchiveDisplayName(storage, deviceKey)
	end

	if (source.uniqueID == "kas_band") then
		local label = source:GetData("label", "")

		if (isstring(label) and label:Trim() != "") then
			return label:Trim()
		end
	end

	return isfunction(source.GetName) and source:GetName() or (source.name or "Recording")
end

ix.spy.TRANSCRIBE_WRITING_TOOL_IDS = {
	pen = true,
	pencil = true,
}

function ix.spy.PlayerHasTranscribeWritingTool(client)
	if (!IsValid(client)) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return false
	end

	for _, item in pairs(inventory:GetItems(false)) do
		if (ix.spy.TRANSCRIBE_WRITING_TOOL_IDS[item.uniqueID]) then
			return true
		end
	end

	return false
end
