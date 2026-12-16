local CHAR = ix.meta.character
local tostring = tostring

local function splitLangString(raw)
	raw = tostring(raw or "")
	if (raw == "") then return {} end
	local out = {}
	for piece in string.gmatch(raw, "[^;]+") do
		piece = string.Trim(piece)
		if (piece ~= "") then
			out[#out + 1] = piece
		end
	end
	return out
end

local function joinLangList(list)
	return table.concat(list, ";")
end

function CHAR:GetLanguageIdList()
	return splitLangString(self:GetAdditionalLanguages())
end

function CHAR:GetRecognizedLanguageIdList()
	return splitLangString(self.GetRecognizedLanguages and self:GetRecognizedLanguages() or "")
end

--- @return table<string, number>
function CHAR:GetLanguageFluencyMap()
	local raw = self.GetLanguageFluency and self:GetLanguageFluency() or ""
	raw = tostring(raw):Trim()
	if (raw == "") then return {} end
	local ok, t = pcall(util.JSONToTable, raw)
	if (ok and istable(t)) then
		return t
	end
	return {}
end

if (SERVER) then
	function CHAR:SetLanguageFluencyMap(map)
		if (!istable(map)) then map = {} end
		self:SetLanguageFluency(util.TableToJSON(map))
	end

	--- @param pct number 0-100
	function CHAR:SetLanguageFluencyPercent(uid, pct)
		uid = tostring(uid or ""):Trim()
		if (uid == "") then return end
		pct = math.Clamp(math.floor(tonumber(pct) or 0), 0, 100)
		local map = self:GetLanguageFluencyMap()
		map[uid] = pct
		self:SetLanguageFluencyMap(map)
	end

	function CHAR:ClearLanguageFluencyPercent(uid)
		uid = tostring(uid or ""):Trim()
		if (uid == "") then return end
		local map = self:GetLanguageFluencyMap()
		map[uid] = nil
		self:SetLanguageFluencyMap(map)
	end

	--- One-time merge from `additionalLanguages` / `recognizedLanguages` into JSON fluency map.
	function CHAR:MigrateLanguageFluencyFromLegacy()
		if (self:GetData("ixLanguageFluencyMigrated")) then return end

		-- Haven RPG stores authoritative allocations separately; do not clobber that map.
		local havenRpg = ix.haven and ix.haven.rpg
		if (havenRpg and isstring(havenRpg.DATA_LANGUAGES)) then
			local havenMap = self:GetData(havenRpg.DATA_LANGUAGES)

			if (istable(havenMap) and next(havenMap) != nil) then
				self:SetData("ixLanguageFluencyMigrated", true)

				return
			end
		end

		local map = self:GetLanguageFluencyMap()

		for _, lid in ipairs(self:GetLanguageIdList()) do
			if (map[lid] == nil) then
				map[lid] = 100
			end
		end

		for _, lid in ipairs(self:GetRecognizedLanguageIdList()) do
			if (map[lid] == nil) then
				map[lid] = 0
			end
		end

		self:SetLanguageFluencyMap(map)
		self:SetData("ixLanguageFluencyMigrated", true)
	end
end

--- Effective comprehension 0–100, or `nil` if unknown. Polyglot / knows-all = 100; Linguist / recognizes-all = floor 0 for any defined language.
function CHAR:GetEffectiveLanguageFluency(language)
	if (hook.Run("ixLanguagesKnowsEveryLanguage", self) == true) then
		return 100
	end
	local langPlug = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
	if (langPlug and langPlug.POLYGLOT_FLAG and self.HasFlags and self:HasFlags(langPlug.POLYGLOT_FLAG)) then
		return 100
	end

	local map = self.GetLanguageFluencyMap and self:GetLanguageFluencyMap() or {}
	local fromMap = map[language]

	-- Fluency JSON is authoritative for display and partial tiers; speak list alone must not mask it.
	if (isnumber(fromMap)) then
		return math.Clamp(math.floor(fromMap), 0, 100)
	end

	if (self:CanSpeakLanguage(language)) then
		return 100
	end

	local inRec = false
	local recList = self.GetRecognizedLanguageIdList and self:GetRecognizedLanguageIdList() or {}
	if (!table.IsEmpty(recList) and table.HasValue(recList, language)) then
		inRec = true
	end

	local hookOne = hook.Run("ixLanguagesCharacterRecognizesLanguage", self, language) == true
	local hookAll = hook.Run("ixLanguagesRecognizesEveryLanguage", self) == true
	local flagRec = langPlug and langPlug.RECOGNIZER_FLAG and self.HasFlags and self:HasFlags(langPlug.RECOGNIZER_FLAG)

	local e = -1
	if (inRec) then
		e = math.max(e, 0)
	end
	if (hookOne) then
		e = math.max(e, 0)
	end
	if (hookAll or flagRec) then
		e = math.max(e, 0)
	end

	if (e < 0) then
		return nil
	end
	return math.Clamp(e, 0, 100)
end

function CHAR:GetLanguageFluencyPercent(uid)
	local m = self.GetLanguageFluencyMap and self:GetLanguageFluencyMap() or {}
	return m[tostring(uid)]
end

function CHAR:GetLanguageFluencyLabel(uid)
	local def = ix.languages:GetAll()[tostring(uid)]
	local eff = self.GetEffectiveLanguageFluency and self:GetEffectiveLanguageFluency(uid)
	return ix.languages.GetFluencyLabel(def, eff)
end

function CHAR:CanSpeakLanguage(language)
	-- Other plugins (e.g. Language Tutor block mode): must run before polyglot / lists / fluency.
	if (hook.Run("ixLanguagesIsLanguageBlocked", self, language) == true) then
		return false
	end

	local langPlug = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
	if (hook.Run("ixLanguagesKnowsEveryLanguage", self) == true) then
		return true
	end
	if (langPlug and langPlug.POLYGLOT_FLAG and self.HasFlags and self:HasFlags(langPlug.POLYGLOT_FLAG)) then
		return true
	end

	local charLanguages = splitLangString(self:GetAdditionalLanguages())
	if (!table.IsEmpty(charLanguages) and table.HasValue(charLanguages, language)) then
		return true
	end

	return false
end

--- True if the character can tell which language is being spoken (recognition list, Linguist, hooks).
function CHAR:CanRecognizeLanguage(language)
	if (hook.Run("ixLanguagesCharacterRecognizesLanguage", self, language) == true) then
		return true
	end
	if (hook.Run("ixLanguagesRecognizesEveryLanguage", self) == true) then
		return true
	end
	local langPlug = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
	if (langPlug and langPlug.RECOGNIZER_FLAG and self.HasFlags and self:HasFlags(langPlug.RECOGNIZER_FLAG)) then
		return true
	end

	local rec = self:GetRecognizedLanguageIdList()
	return !table.IsEmpty(rec) and table.HasValue(rec, language)
end

--- Legacy: "understands" for routing; true if effective fluency is defined (0–100), including 0% recognized.
function CHAR:CanUnderstandSpokenLanguage(language)
	return self:GetEffectiveLanguageFluency(language) != nil
end

if (SERVER) then
	function CHAR:AddLanguage(language)
		local langTable = ix.languages:GetAll()[language]
		if (langTable) then
			if (self:CanSpeakLanguage(language)) then return end
			self:SetAdditionalLanguages(tostring(self:GetAdditionalLanguages()) .. ";" .. tostring(language))
			self:SetLanguageFluencyPercent(language, 100)
			local rec = self:GetRecognizedLanguageIdList()
			if (table.HasValue(rec, language)) then
				table.RemoveByValue(rec, language)
				if (self.SetRecognizedLanguages) then
					self:SetRecognizedLanguages(joinLangList(rec))
				end
			end
			hook.Run("CharacterLearnedLanguage", self, language, langTable)
		else
			return false, "unknown table"
		end
	end

	function CHAR:RemoveLanguage(language, opts)
		opts = opts or {}
		local langPlug = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
		if (langPlug and langPlug.ShouldBlockProtectedDefaultRemoval and langPlug:ShouldBlockProtectedDefaultRemoval(self, language, opts)) then
			return false, "protected"
		end

		local langTable = ix.languages:GetAll()[language]
		if (!langTable) then
			return false, "unknown table"
		end

		local charLanguages = splitLangString(self:GetAdditionalLanguages())
		local wasInSpeakList = table.HasValue(charLanguages, language)
		if (wasInSpeakList) then
			table.RemoveByValue(charLanguages, language)
			self:SetAdditionalLanguages(joinLangList(charLanguages))
		end

		if (self.ClearLanguageFluencyPercent) then
			self:ClearLanguageFluencyPercent(language)
		end

		if (self.GetDefaultSpeakLanguage and self:GetDefaultSpeakLanguage() == language) then
			if (self.SetDefaultSpeakLanguage) then
				self:SetDefaultSpeakLanguage("")
			end
		end

		if (self.GetLanguageServerDefaultGrant and self:GetLanguageServerDefaultGrant() == language and self.SetLanguageServerDefaultGrant) then
			self:SetLanguageServerDefaultGrant("")
		end

		local keepRecognition = false
		if (hook.Run("ixLanguagesRecognizesEveryLanguage", self) == true) then
			keepRecognition = true
		elseif (langPlug and langPlug.RECOGNIZER_FLAG and self.HasFlags and self:HasFlags(langPlug.RECOGNIZER_FLAG)) then
			keepRecognition = true
		end
		if (!keepRecognition) then
			local rec = self:GetRecognizedLanguageIdList()
			if (table.HasValue(rec, language)) then
				table.RemoveByValue(rec, language)
				if (self.SetRecognizedLanguages) then
					self:SetRecognizedLanguages(joinLangList(rec))
				end
			end
		end

		hook.Run("CharacterUnLearnedLanguage", self, language, langTable)
	end

	function CHAR:AddRecognizedLanguage(language)
		local langTable = ix.languages:GetAll()[language]
		if (!langTable) then
			return false, "unknown table"
		end
		if (self:CanSpeakLanguage(language)) then return end
		local list = self:GetRecognizedLanguageIdList()
		if (table.HasValue(list, language)) then return end
		list[#list + 1] = language
		if (self.SetRecognizedLanguages) then
			self:SetRecognizedLanguages(joinLangList(list))
		end
		local map = self:GetLanguageFluencyMap()
		if (!(isnumber(map[language]) and map[language] > 0)) then
			self:SetLanguageFluencyPercent(language, 0)
		end
		hook.Run("CharacterRecognizedLanguage", self, language, langTable)
	end

	function CHAR:RemoveRecognizedLanguage(language)
		local langTable = ix.languages:GetAll()[language]
		if (!langTable) then
			return false, "unknown table"
		end
		local list = self:GetRecognizedLanguageIdList()
		if (!table.HasValue(list, language)) then return end
		table.RemoveByValue(list, language)
		if (self.SetRecognizedLanguages) then
			self:SetRecognizedLanguages(joinLangList(list))
		end
		-- Keep JSON fluency when it is partial (1–99); only clear when nothing meaningful remains.
		local map = self:GetLanguageFluencyMap()
		local val = map[language]
		if (!(isnumber(val) and val > 0) and self.ClearLanguageFluencyPercent) then
			self:ClearLanguageFluencyPercent(language)
		end
		hook.Run("CharacterUnrecognizedLanguage", self, language, langTable)
	end

	--- Items / other plugins: `pct` -1 clears; 0 recognition; 1–99 partial; 100 fluent (AddLanguage).
	--- opts.demoteFromSpeak: allow RemoveLanguage when lowering from spoken. opts.force: bypass default-grant protection on RemoveLanguage.
	function ix.languages.ApplyCharacterFluency(character, languageUid, pct, opts)
		opts = opts or {}
		if (!character) then return false, "nochar" end
		languageUid = tostring(languageUid or ""):Trim()
		if (languageUid == "" or !ix.languages:GetAll()[languageUid]) then
			return false, "nolang"
		end

		-- `RemoveLanguage` clears default speech when it matches; re-apply after partial map write (1–99).
		local restoreDefaultSpeakAfterPartial = false

		local p = math.floor(tonumber(pct) or -999)

		if (p < 0) then
			if (character:CanSpeakLanguage(languageUid)) then
				if (!opts.demoteFromSpeak) then return false, "speaking" end
				character:RemoveLanguage(languageUid, {force = opts.force == true})
			end
			if (table.HasValue(character:GetRecognizedLanguageIdList(), languageUid)) then
				character:RemoveRecognizedLanguage(languageUid)
			end
			if (character.ClearLanguageFluencyPercent) then
				character:ClearLanguageFluencyPercent(languageUid)
			end
			return true
		end

		p = math.Clamp(p, 0, 100)

		if (p >= 100) then
			if (!character:CanSpeakLanguage(languageUid)) then
				character:AddLanguage(languageUid)
			end
			return true
		end

		if (character:CanSpeakLanguage(languageUid)) then
			if (!opts.demoteFromSpeak) then return false, "speaking" end
			if (p >= 1 and character.GetDefaultSpeakLanguage and character:GetDefaultSpeakLanguage() == languageUid) then
				restoreDefaultSpeakAfterPartial = true
			end
			character:RemoveLanguage(languageUid, {force = opts.force == true})
		end

		if (p == 0) then
			if (!table.HasValue(character:GetRecognizedLanguageIdList(), languageUid)) then
				character:AddRecognizedLanguage(languageUid)
			else
				character:SetLanguageFluencyPercent(languageUid, 0)
			end
			return true
		end

		if (table.HasValue(character:GetRecognizedLanguageIdList(), languageUid)) then
			character:RemoveRecognizedLanguage(languageUid)
		end
		character:SetLanguageFluencyPercent(languageUid, p)
		if (restoreDefaultSpeakAfterPartial and character.SetDefaultSpeakLanguage) then
			character:SetDefaultSpeakLanguage(languageUid)
		end
		return true
	end

	--- Compatibility: external code may call this name instead of `ApplyCharacterFluency`.
	function ix.languages.SetCharacterLanguageFluencyPercent(character, languageUid, pct, opts)
		return ix.languages.ApplyCharacterFluency(character, languageUid, pct, opts)
	end
end
