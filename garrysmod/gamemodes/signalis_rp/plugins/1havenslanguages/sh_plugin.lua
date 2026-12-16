
PLUGIN.name = "Languages Extended"
PLUGIN.author = "Haven (Original by Bilwin)"
PLUGIN.version = 2.1
PLUGIN.schema = "Any"

PLUGIN.POLYGLOT_FLAG = "P"
PLUGIN.RECOGNIZER_FLAG = "R"

PLUGIN.UNRECOGNIZED_SAY = "%s communicates in a language you do not understand."
PLUGIN.UNRECOGNIZED_WHISPER = "%s whispers in a language you do not understand."
PLUGIN.UNRECOGNIZED_YELL = "%s yells in a language you do not understand."
PLUGIN.UNRECOGNIZED_SCREAM = "%s screams in a language you do not understand."

--- Random listener lines when the speaker has no speakable language (`languages_nolang_*`). %s = name.
PLUGIN.NOLANG_POOL_IC = {
	"%s jabbers and grunts unintelligibly.",
	"%s mouths sounds that never resolve into words you know.",
	"%s speaks in a cadence of pure nonsense.",
	"%s offers a string of syllables that slide off the ear.",
	"%s mutters something utterly incoherent.",
}
PLUGIN.NOLANG_POOL_WHISPER = {
	"%s whispers nonsense-speak.",
	"%s breathes a thread of sound you cannot parse.",
	"%s whispers a jumble that never clicks as language.",
	"%s hisses quiet gibberish at the air.",
}
PLUGIN.NOLANG_POOL_YELL = {
	"%s yells a torrent of meaningless noise.",
	"%s shouts syllables that scatter without sense.",
	"%s belts out sounds that carry no meaning for you.",
}
PLUGIN.NOLANG_POOL_SCREAM = {
	"%s screams raw gibberish into the void.",
	"%s lets out a wail of odd garbled sound.",
	"%s screeches a mess of vowels and noise.",
}

PLUGIN.NO_DEFAULT_PREF_DATA = "ixLanguagesNoDefaultPref"

ix.lang.AddTable("english", {
	languages = "Languages",
	languagesHelpLegendTitle = "Fluency Key",
	languagesHelpClearDefault = "Clear default",
	languagesHelpSetDefaultTip = "Click to use this language as your default speech language.",
	languagesHelpSetDefaultNeedFluency = "You need at least 1%% fluency in a language to set it as default from the help list.",
	languagesHelpSearch = "Search languages…",
	languagesHelpLegendHintFluent = "Full grasp",
	languagesHelpLegendHintPartial = "Some grasp",
	languagesHelpLegendHintRec = "Heard only",
	languagesHelpLegendHintUnknown = "—",
	languagesHelpLegendRangeFluent = "100%%",
	languagesHelpLegendRangePartial = "1–99%%",
	languagesHelpLegendRangeRec = "0%%",
	languagesHelpLegendRangeUnknown = "—",
	languagesHelpSeenOnly = "Recognized",
	languagesHelpInBetween = "Partial",
	languagesLangMenu = "Language Menu",
	languagesLangMenuTitle = "Fluency: %s",
	languagesLangMenuSave = "Save changes",
	languagesLangMenuSaveDone = "Language fluency saved.",
	languagesLangMenuBulkFluent = "All fluent",
	languagesLangMenuMasterCategory = "All languages",
	languagesLangMenuCatAvgMixed = "≈ %d%%",
	languagesLangMenuBulkRec = "All recognized (0%%)",
	languagesLangMenuBulkClear = "Clear all",
	languagesLangMenuCatFluent = "Category: fluent",
	languagesLangMenuCatClear = "Category: clear",
	languagesLangMenuPctFluent = "Fluent",
	languagesPolyglotFlag = "You are a polyglot and effectively know all languages.",
	languagesPolyglotHook = "Something has granted you universal language comprehension.",
	languagesRecognizerFlag = "You recognize every language.",
	languagesRecognizerHook = "Something lets you recognize all languages.",
	languagesKnown = "Known",
	languagesRecognized = "Recognized",
	languagesUnknown = "Unknown",
	languagesHelpLegendUnknown = "Unknown",
	languagesUncategorized = "Uncategorized",
	optLanguagesShortMonikers = "Use short language monikers?",
	optdLanguagesShortMonikers = "When enabled, language lines read: [Language] Name says/whispers/yells/screams \"…\". When disabled, each language's own format strings are used.",
	optLanguagesShowHelpIds = "Show language IDs?",
	optdLanguagesShowHelpIds = "When enabled, the Languages help tab shows each row's internal ID (e.g. language_ru). Off by default.",
	languagesRequireDefaultSpeech = "Set a default speech language (e.g. /SpeakLang <language>) before using IC, whisper, yell, or scream.",
})

ix.lang.AddTable("german", {
	languages = "Sprachen",
	languagesHelpLegendTitle = "Sprachniveaus",
	languagesHelpClearDefault = "Standard löschen",
	languagesHelpSetDefaultTip = "Klicken, um diese Sprache als Standardsprache zu nutzen.",
	languagesHelpSetDefaultNeedFluency = "Mindestens 1%% Kenntnis nötig, um die Sprache hier als Standard zu setzen.",
	languagesHelpSearch = "Sprachen durchsuchen…",
	languagesHelpLegendHintFluent = "Volle Beherrschung",
	languagesHelpLegendHintPartial = "Teilweise",
	languagesHelpLegendHintRec = "Nur gehört",
	languagesHelpLegendHintUnknown = "—",
	languagesHelpLegendRangeFluent = "100%%",
	languagesHelpLegendRangePartial = "1–99%%",
	languagesHelpLegendRangeRec = "0%%",
	languagesHelpLegendRangeUnknown = "—",
	languagesHelpSeenOnly = "Erkannt",
	languagesHelpInBetween = "Teilweise",
	languagesLangMenu = "Sprachmenü",
	languagesLangMenuTitle = "Sprachstand: %s",
	languagesLangMenuSave = "Änderungen speichern",
	languagesLangMenuSaveDone = "Sprachkenntnisse gespeichert.",
	languagesPolyglotFlag = "Du bist ein Polyglott und beherrscht praktisch alle Sprachen.",
	languagesPolyglotHook = "Etwas hat dir universelles Sprachverständnis verliehen.",
	languagesRecognizerFlag = "Du erkennst jede Sprache.",
	languagesRecognizerHook = "Etwas lässt dich alle Sprachen erkennen.",
	languagesKnown = "Bekannt",
	languagesRecognized = "Erkannt",
	languagesUnknown = "Unbekannt",
	languagesHelpLegendUnknown = "Unbekannt",
	languagesUncategorized = "Nicht kategorisiert",
	languagesLangMenuBulkFluent = "Alle fließend",
	languagesLangMenuMasterCategory = "Alle Sprachen",
	languagesLangMenuCatAvgMixed = "≈ %d%%",
	languagesLangMenuBulkRec = "Alle erkannt (0%%)",
	languagesLangMenuBulkClear = "Alle löschen",
	languagesLangMenuCatFluent = "Kategorie: fließend",
	languagesLangMenuCatClear = "Kategorie: löschen",
	languagesLangMenuPctFluent = "Fließend",
	optLanguagesShortMonikers = "Kurze Sprachbezeichnungen verwenden?",
	optdLanguagesShortMonikers = "Wenn aktiviert, lauten die Zeilen: [Sprache] Name sagt/flüstert/ruft/schreit „…“. Wenn deaktiviert, werden die eigenen Format-Strings der jeweiligen Sprache verwendet.",
	languagesRequireDefaultSpeech = "Lege zuerst eine Standardsprache fest (z. B. /SpeakLang <Sprache>), bevor du IC, Flüstern, Rufen oder Schreien verwendest.",
})

ix.lang.AddTable("russian", {
	languages = "Языки",
	languagesHelpLegendTitle = "Уровни владения",
	languagesHelpClearDefault = "Сбросить язык по умолчанию",
	languagesHelpSetDefaultTip = "Нажмите, чтобы сделать этот язык языком речи по умолчанию.",
	languagesHelpSetDefaultNeedFluency = "Нужно минимум 1%% владения, чтобы назначить язык по умолчанию из справки.",
	languagesHelpSearch = "Поиск по языкам…",
	languagesHelpLegendHintFluent = "Полное владение",
	languagesHelpLegendHintPartial = "Частично",
	languagesHelpLegendHintRec = "Только на слух",
	languagesHelpLegendHintUnknown = "—",
	languagesHelpLegendRangeFluent = "100%%",
	languagesHelpLegendRangePartial = "1–99%%",
	languagesHelpLegendRangeRec = "0%%",
	languagesHelpLegendRangeUnknown = "—",
	languagesHelpSeenOnly = "Распознано",
	languagesHelpInBetween = "Частично",
	languagesLangMenu = "Меню языков",
	languagesLangMenuTitle = "Владение: %s",
	languagesLangMenuSave = "Сохранить изменения",
	languagesLangMenuSaveDone = "Владение языками сохранено.",
	languagesPolyglotFlag = "Вы полиглот и фактически знаете все языки.",
	languagesPolyglotHook = "Что-то даровало вам всеобщее понимание языков.",
	languagesRecognizerFlag = "Вы узнаёте каждый язык.",
	languagesRecognizerHook = "Что-то позволяет вам распознавать все языки.",
	languagesKnown = "Известен",
	languagesRecognized = "Распознан",
	languagesUnknown = "Неизвестен",
	languagesHelpLegendUnknown = "Неизвестно",
	languagesUncategorized = "Без категории",
	languagesLangMenuBulkFluent = "Все свободно",
	languagesLangMenuMasterCategory = "Все языки",
	languagesLangMenuCatAvgMixed = "≈ %d%%",
	languagesLangMenuBulkRec = "Все распознаны (0%%)",
	languagesLangMenuBulkClear = "Очистить все",
	languagesLangMenuCatFluent = "Категория: макс.",
	languagesLangMenuCatClear = "Категория: сброс",
	languagesLangMenuPctFluent = "Свободно",
	optLanguagesShortMonikers = "Использовать краткие названия языков?",
	optdLanguagesShortMonikers = "Если включено, строки чата выглядят так: [Язык] Имя говорит/шепчет/кричит/орет «...». Если выключено, используются уникальные строки форматирования каждого языка.",
	languagesRequireDefaultSpeech = "Сначала задайте язык речи по умолчанию (например, /SpeakLang <язык>), прежде чем использовать IC, шёпот, крик или вопль.",
})


ix.util.Include("libs/sh_languages.lua")
ix.util.Include("libs/sh_langtables.lua")
ix.util.Include("sh_meta.lua")
ix.util.Include("sh_languages.lua")
ix.util.Include("sv_langmenu.lua")
ix.util.Include("cl_langmenu.lua")
ix.util.Include("cl_languages_help.lua")

ix.flag.Add(PLUGIN.POLYGLOT_FLAG, "Polyglot: speaks and understands every language.")
ix.flag.Add(PLUGIN.RECOGNIZER_FLAG, "Linguist: recognizes every language.")

--- Resolved plugin table for this fork (folder `1havenslanguages`); other code must not use `ix.plugin.Get("languages")` unless a stub exists.
function ix.languages.GetLangPlugin()
	return ix.plugin.Get("1havenslanguages") or ix.plugin.Get("languages")
end

ix.config.Add("languagesServerDefault", "", "New characters learn this language uniqueID and use it as default speech (empty = off).", nil, {
	category = "Languages"
})

ix.config.Add("languagesForceDefaultEveryLoad", true, "If yes and Languages Server Default is set, characters receive that language on every load if missing. If no, default is granted once per character (see HasGivenDefault* data).", nil, {
	category = "Languages"
})

ix.config.Add("languagesAllowNoLanguage", true, "When yes: plain IC / whisper / yell / scream use normal Helix chat if you cleared your default (or have none) while still knowing languages; no auto-pick of a default. /CharDefaultLangClear keeps you off a default even when a server default language exists. When no: you are prompted to set a default, or the server default is applied after clear. Characters who speak no language broadcast random unintelligible listener lines.", nil, {
	category = "Languages"
})

ix.config.Add("languagesSignLanguageRangeMultiplier", 0.5, "Extra multiplier applied to the linear hearing radius for sign languages (applied after the mode multiplier × chatRange).", nil, {
	data = {min = 0, max = 3, decimals = 2},
	category = "Languages"
})

--- Hearing radius = `chatRange × mult` (same convention as Ranged Actions). Distance check uses squared length vs `radius²`.
local langRangeCfg = {min = 0.01, max = 20, decimals = 2}
ix.config.Add("languagesChatRangeMultSay", 1, "Language IC / say: × Helix `chatRange` for hearing radius.", nil, {data = langRangeCfg, category = "Languages"})
ix.config.Add("languagesChatRangeMultWhisper", 0.25, "Language whisper: × `chatRange` (default matches Ranged Actions close /me: `chatRangeMultMec`).", nil, {data = langRangeCfg, category = "Languages"})
ix.config.Add("languagesChatRangeMultYell", 2.0, "Language yell (fluent listeners): × `chatRange` hearing radius multiplier.", nil, {data = langRangeCfg, category = "Languages"})
ix.config.Add("languagesChatRangeMultYellUnknown", 2.0, "Language yell (partial/unknown listeners): × `chatRange` hearing radius multiplier.", nil, {data = langRangeCfg, category = "Languages"})
ix.config.Add("languagesChatRangeMultScream", 4, "Language scream (fluent): × `chatRange` (default `4`, same as Ranged Actions `chatRangeMultScream`).", nil, {data = langRangeCfg, category = "Languages"})
ix.config.Add("languagesChatRangeMultScreamUnknown", 4, "Language scream (partial/unknown): × `chatRange` (default `4`, same as fluent scream and Ranged Actions `chatRangeMultScream`).", nil, {data = langRangeCfg, category = "Languages"})

ix.config.Add("languagesChatColorIc", Color(255, 255, 150), "Color for language IC lines (distant readers).", nil, {category = "Languages"})
ix.config.Add("languagesChatColorIcListen", Color(175, 255, 150), "Color when you are the speaker or looking at them (language IC).", nil, {category = "Languages"})
ix.config.Add("languagesChatColorWhisper", Color(220, 220, 115), "Color for language whisper (default: Ranged Actions `chatColorMec`).", nil, {category = "Languages"})
ix.config.Add("languagesChatColorYell", Color(236, 234, 226), "Color for language yell (warm off-white; tune in config).", nil, {category = "Languages"})
ix.config.Add("languagesChatColorScream", Color(220, 40, 40), "Color for language scream at a distance (default: Ranged Actions `chatColorScream`).", nil, {category = "Languages"})
ix.config.Add("languagesChatColorScreamListen", Color(255, 100, 100), "Color for language scream when you are the speaker or looking at them.", nil, {category = "Languages"})

ix.config.Add("languagesFluencyMultiplierRatio", 1.5, "Multiplier M used by readability formula: R = min(1, M * S^ks * L^kl).", nil, {
	data = {min = 0, max = 5, decimals = 2},
	category = "Languages"
})

ix.config.Add("languagesListenerFluencyRatio", 0.5, "Listener exponent kl used by readability formula: R = min(1, M * S^ks * L^kl). Lower values are more forgiving to listeners.", nil, {
	data = {min = 0, max = 5, decimals = 2},
	category = "Languages"
})

ix.config.Add("languagesSpeakerFluencyRatio", 1.2, "Speaker exponent ks used by readability formula: R = min(1, M * S^ks * L^kl). Higher values punish low-fluency speakers more.", nil, {
	data = {min = 0, max = 5, decimals = 2},
	category = "Languages"
})

ix.char.RegisterVar("additionalLanguages", {
	field = "additionalLanguages",
	fieldType = ix.type.string,
	bNetworked = true,
	bNoDisplay = true,
	default = ""
})

ix.char.RegisterVar("defaultSpeakLanguage", {
	field = "defaultSpeakLanguage",
	fieldType = ix.type.string,
	bNetworked = true,
	bNoDisplay = true,
	default = ""
})

ix.char.RegisterVar("recognizedLanguages", {
	field = "recognizedLanguages",
	fieldType = ix.type.string,
	bNetworked = true,
	bNoDisplay = true,
	default = ""
})

ix.char.RegisterVar("languageFluency", {
	field = "languageFluency",
	fieldType = ix.type.string,
	bNetworked = true,
	bNoDisplay = true,
	default = ""
})

ix.char.RegisterVar("languageServerDefaultGrant", {
	field = "languageServerDefaultGrant",
	fieldType = ix.type.string,
	bNetworked = true,
	bNoDisplay = true,
	default = ""
})

--- Auto-granted server default language; used by RemoveLanguage protection when matching grant.
function PLUGIN:ShouldBlockProtectedDefaultRemoval(character, language, opts)
	if (istable(opts) and opts.force == true) then
		return false
	end
	local grant = character.GetLanguageServerDefaultGrant and character:GetLanguageServerDefaultGrant() or ""
	if (grant == "" or grant != language) then
		return false
	end

	if (ix.config.Get("languagesForceDefaultEveryLoad", true)) then
		return true
	end

	-- Also protected when players are required to keep a default language.
	return ix.config.Get("languagesAllowNoLanguage", true) == false
end

function PLUGIN:OnCharacterCreated(client, character)
	local def = ix.config.Get("languagesServerDefault", "")
	def = tostring(def or ""):Trim()
	if (def == "" or !ix.languages:GetAll()[def]) then
		return
	end
	if (!character:CanSpeakLanguage(def)) then
		character:AddLanguage(def)
		if (character.SetLanguageServerDefaultGrant) then
			character:SetLanguageServerDefaultGrant(def)
		end
	end
	if (character.SetDefaultSpeakLanguage) then
		character:SetDefaultSpeakLanguage(def)
	end
end

function PLUGIN:CharacterLoaded(character)
	if (!SERVER) then return end
	local client = character:GetPlayer()
	if (!IsValid(client)) then return end

	if (character.MigrateLanguageFluencyFromLegacy) then
		character:MigrateLanguageFluencyFromLegacy()
	end

	local def = character.GetDefaultSpeakLanguage and character:GetDefaultSpeakLanguage() or ""
	def = tostring(def):Trim()
	if (def != "" and character.SetDefaultSpeakLanguage) then
		local all = ix.languages:GetAll() or {}
		if (!all[def]) then
			character:SetDefaultSpeakLanguage("")
			client:Notify("Your default speech language was cleared (invalid language).")
		else
			local effDef = character.GetEffectiveLanguageFluency and character:GetEffectiveLanguageFluency(def) or nil
			if (!character:CanSpeakLanguage(def) and (effDef == nil or effDef < 1)) then
				character:SetDefaultSpeakLanguage("")
				client:Notify("Your default speech language was cleared because your character no longer knows it.")
			end
		end
	end

	local srv = ix.config.Get("languagesServerDefault", "")
	srv = tostring(srv or ""):Trim()
	if (srv == "" or !ix.languages:GetAll()[srv]) then
		return
	end

	local playerOptedOut = character.GetData and character:GetData(self.NO_DEFAULT_PREF_DATA, false) == true

	local force = ix.config.Get("languagesForceDefaultEveryLoad", true)
	if (force) then
		if (!character:CanSpeakLanguage(srv)) then
			character:AddLanguage(srv)
			if (character.SetLanguageServerDefaultGrant) then
				character:SetLanguageServerDefaultGrant(srv)
			end
		end
		if (!playerOptedOut and character.SetDefaultSpeakLanguage) then
			character:SetDefaultSpeakLanguage(srv)
		end
	else
		local key = "HasGivenDefault" .. srv
		if (!character:GetData(key, false)) then
			if (!character:CanSpeakLanguage(srv)) then
				character:AddLanguage(srv)
				if (character.SetLanguageServerDefaultGrant) then
					character:SetLanguageServerDefaultGrant(srv)
				end
			end
			if (!playerOptedOut and character.SetDefaultSpeakLanguage) then
				character:SetDefaultSpeakLanguage(srv)
			end
			character:SetData(key, true)
		end
	end

	-- RPG integration: when players must keep a default language, the server
	-- default behaves like an admin floor at 100% — allocation can't drop below
	-- it and it costs no language pool points. Skipped once staff have touched
	-- floors explicitly (admin clears are respected).
	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.SetLanguageAdminFloor and rpg.GetLanguageAdminFloor
		and ix.config.Get("languagesAllowNoLanguage", true) == false
		and !(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT and character.GetData and character:GetData(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT) == true)) then

		local needsSave = false

		if (rpg.GetLanguageAdminFloor(character, srv) < 100) then
			rpg.SetLanguageAdminFloor(character, srv, 100)
			needsSave = true
		end

		-- Also ensure the character actually has 100% fluency in the server default.
		-- The floor protects the minimum, but fluency must be set separately.
		-- Check effective fluency in case a bonus source is already providing it.
		local eff = character.GetEffectiveLanguageFluency and character:GetEffectiveLanguageFluency(srv) or 0
		if (character.AddLanguage and eff < 100) then
			character:AddLanguage(srv)
			needsSave = true
		end

		if (needsSave) then
			character:Save()
		end
	end
end

--- Plain voice lines when the character speaks no language at all (`languages_nolang_*`). %s = name.
--- Also invoked from a high-priority `InitializedChatClasses` hook so these classes exist on the server even if another plugin's `InitializedChatClasses` errors before ours runs (Helix plugin hooks are not pcall-wrapped).
function PLUGIN:RegisterNoLangChatClasses()
	local plug = self
	local function nlSpeakerName(speaker, bAnonymous)
		return bAnonymous and L"someone" or
			hook.Run("GetCharacterName", speaker, "ic") or
			(IsValid(speaker) and speaker:Name() or "Console")
	end

	local function nlCanHearRange(multKey, defaultMult)
		return function(self, speaker, listener)
			local mult = tonumber(ix.config.Get(multKey, defaultMult)) or defaultMult
			local range = ix.config.Get("chatRange", 280) * mult
			return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= (range * range)
		end
	end

	local function nlChatColor(speaker, mode)
		if (CLIENT and IsValid(speaker)) then
			local lp = LocalPlayer()
			-- Green "listen" color should mean "looking at that speaker", not "hearing yourself".
			local listen = IsValid(lp) and (lp:GetEyeTrace().Entity == speaker)
			if (mode == "say" and listen) then
				return ix.config.Get("languagesChatColorIcListen", ix.config.Get("chatListenColor"))
			end
			if (mode == "say") then
				return ix.config.Get("languagesChatColorIc", ix.config.Get("chatColor"))
			end
			if (mode == "whisper") then
				return ix.config.Get("languagesChatColorWhisper", Color(220, 220, 115))
			end
			if (mode == "yell") then
				return ix.config.Get("languagesChatColorYell", Color(236, 234, 226))
			end
		end
		if (mode == "whisper") then
			return ix.config.Get("languagesChatColorWhisper", Color(220, 220, 115))
		end
		if (mode == "yell") then
			return ix.config.Get("languagesChatColorYell", Color(236, 234, 226))
		end
		return ix.config.Get("languagesChatColorIc", ix.config.Get("chatColor"))
	end

	local function nlScreamColor(speaker)
		if (ix.languages.GetScreamChatColor) then
			return ix.languages.GetScreamChatColor(speaker)
		end
		if (CLIENT and IsValid(speaker)) then
			local lp = LocalPlayer()
			if (IsValid(lp) and (speaker == lp or lp:GetEyeTrace().Entity == speaker)) then
				return ix.config.Get("languagesChatColorScreamListen", Color(255, 100, 100))
			end
		end
		return ix.config.Get("languagesChatColorScream", Color(220, 40, 40))
	end

	local function registerNoLangChat(classId, fmtField, pool, indicator, multKey, defaultMult, deadOk, colorMode)
		local fallback = plug[fmtField] or plug.UNRECOGNIZED_SAY
		ix.chat.Register(classId, {
			format = "%s \"%s\"",
			deadCanChat = deadOk,
			indicator = indicator,
			GetColor = function(self, speaker, text)
				if (colorMode == "scream") then
					return nlScreamColor(speaker)
				end
				return nlChatColor(speaker, colorMode)
			end,
			CanHear = nlCanHearRange(multKey, defaultMult),
			OnChatAdd = function(self, speaker, text, bAnonymous, data)
				local name = nlSpeakerName(speaker, bAnonymous)
				local p = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
				local usePool = pool or {}
				local line
				if (istable(usePool) and #usePool > 0) then
					line = string.format(usePool[math.random(#usePool)], name)
				else
					local fmt = (p and p[fmtField]) or fallback
					line = string.format(fmt, name)
				end
				chat.AddText(self:GetColor(speaker, text), line)
			end,
		})
	end

	registerNoLangChat("languages_nolang_ic", "UNRECOGNIZED_SAY", plug.NOLANG_POOL_IC, "chatTalking", "languagesChatRangeMultSay", 1, false, "say")
	registerNoLangChat("languages_nolang_w", "UNRECOGNIZED_WHISPER", plug.NOLANG_POOL_WHISPER, "chatWhispering", "languagesChatRangeMultWhisper", 0.25, false, "whisper")
	registerNoLangChat("languages_nolang_y", "UNRECOGNIZED_YELL", plug.NOLANG_POOL_YELL, "chatYelling", "languagesChatRangeMultYell", 2.0, false, "yell")
	registerNoLangChat("languages_nolang_scream", "UNRECOGNIZED_SCREAM", plug.NOLANG_POOL_SCREAM, "chatYelling", "languagesChatRangeMultScream", 4, true, "scream")
end

function PLUGIN:InitializedChatClasses()
	local plug = self
	self:RegisterNoLangChatClasses()

	ix.command.Add("CharDefaultLang", {
		description = "Set default speech: plain IC, whisper, yell, and scream route through this language.",
		arguments = {ix.type.string},
		OnRun = function(self, client, langQuery)
			plug:LangSetDefaultSpeech(client, langQuery, {})
		end
	})

	ix.command.Add("CharDefaultLangClear", {
		description = "Clear your default speech language.",
		OnRun = function(self, client)
			plug:LangClearDefaultSpeech(client)
		end
	})

	ix.command.Add("CharAddLanguage", {
		description = "Let the specified player speak the specified language",
		adminOnly = true,
		arguments = {ix.type.character, ix.type.string},
		OnRun = function(self, client, character, language)
			if (character and IsValid(character:GetPlayer())) then
				if (ix.languages:GetAll()[language]) then
					character:AddLanguage(language)
					client:Notify("Character "..character:GetName().." ("..character:GetPlayer():SteamID()..") now knows "..ix.languages:GetAll()[language].name)
				else
					client:Notify("The specified language was not found.")
				end
			else
				client:Notify("There is no such player")
			end
		end
	})

	ix.command.Add("CharRemoveLanguage", {
		description = "Take away from the specified character the ability to speak the specified language",
		adminOnly = true,
		arguments = {ix.type.character, ix.type.string},
		OnRun = function(self, client, character, language)
			if (character and IsValid(character:GetPlayer())) then
				if (ix.languages:GetAll()[language]) then
					character:RemoveLanguage(language, {force = true})
					client:Notify("Removed "..ix.languages:GetAll()[language].name.." from "..character:GetName().." ("..character:GetPlayer():SteamID()..")")
				else
					client:Notify("The specified language was not found.")
				end
			else
				client:Notify("There is no such player")
			end
		end
	})

	ix.command.Add("CharAddRecognizedLanguage", {
		description = "Grant language recognition.",
		adminOnly = true,
		arguments = {ix.type.character, ix.type.string},
		OnRun = function(self, client, character, language)
			if (character and IsValid(character:GetPlayer())) then
				if (ix.languages:GetAll()[language]) then
					character:AddRecognizedLanguage(language)
					client:Notify(character:GetName().." now recognizes "..ix.languages:GetAll()[language].name)
				else
					client:Notify("The specified language was not found.")
				end
			else
				client:Notify("Invalid character.")
			end
		end
	})

	ix.command.Add("CharRemoveRecognizedLanguage", {
		description = "Remove language recognition from a character.",
		adminOnly = true,
		arguments = {ix.type.character, ix.type.string},
		OnRun = function(self, client, character, language)
			if (character and IsValid(character:GetPlayer())) then
				if (ix.languages:GetAll()[language]) then
					character:RemoveRecognizedLanguage(language)
					client:Notify("Removed recognition of "..ix.languages:GetAll()[language].name.." from "..character:GetName())
				else
					client:Notify("The specified language was not found.")
				end
			else
				client:Notify("Invalid character.")
			end
		end
	})

	ix.command.Add("CharAddLanguageCategory", {
		description = "Grant all languages of a specific category to a character. Categories include: Human, Nonhuman, Esoteric.",
		adminOnly = true,
		arguments = {
			ix.type.character,
			ix.type.string
		},
		OnRun = function(self, client, character, category)
			if (character and IsValid(character:GetPlayer())) then
				local count = 0
				for id, lang in pairs(ix.languages:GetAll()) do
					if (lang.category == category) then
						if (!character:CanSpeakLanguage(lang.uniqueID)) then
							character:AddLanguage(lang.uniqueID)
							count = count + 1
						end
					end
				end

				if (count > 0) then
					client:Notify(string.format("Granted %d %s languages to %s", count, category, character:GetName()))
				else
					client:Notify(string.format("No new %s languages were added (category not found or character already knows them)", category))
				end
			else
				client:Notify("Invalid character!")
			end
		end
	})

	ix.command.Add("CharRemoveLanguageCategory", {
		description = "Remove all languages of a specific category from a character. Categories include: Human, Nonhuman, Esoteric.",
		adminOnly = true,
		arguments = {
			ix.type.character,
			ix.type.string
		},
		OnRun = function(self, client, character, category)
			if (character and IsValid(character:GetPlayer())) then
				local count = 0
				for id, lang in pairs(ix.languages:GetAll()) do
					if (lang.category == category) then
						local canSpeak = character:CanSpeakLanguage(lang.uniqueID)
						local canRecognize = character.CanRecognizeLanguage and character:CanRecognizeLanguage(lang.uniqueID)
						if (canSpeak or canRecognize) then
							character:RemoveLanguage(lang.uniqueID, {force = true})
							count = count + 1
						end
					end
				end

				if (count > 0) then
					client:Notify(string.format("Removed %d %s languages from %s", count, category, character:GetName()))
				else
					client:Notify(string.format("No %s languages were removed (category not found or character didn't know them)", category))
				end
			else
				client:Notify("Invalid character!")
			end
		end
	})

	ix.command.Add("CharAddRecognizedLanguageCategory", {
		description = "Grant recognition (0% fluency) for all languages in a category.",
		adminOnly = true,
		arguments = {
			ix.type.character,
			ix.type.string
		},
		OnRun = function(self, client, character, category)
			if (character and IsValid(character:GetPlayer())) then
				local count = 0
				local rec = character.GetRecognizedLanguageIdList and character:GetRecognizedLanguageIdList() or {}
				for id, lang in pairs(ix.languages:GetAll()) do
					if (lang.category == category) then
						if (!character:CanSpeakLanguage(lang.uniqueID) and !table.HasValue(rec, lang.uniqueID)) then
							character:AddRecognizedLanguage(lang.uniqueID)
							rec[#rec + 1] = lang.uniqueID
							count = count + 1
						end
					end
				end

				if (count > 0) then
					client:Notify(string.format("Granted recognition for %d %s languages to %s", count, category, character:GetName()))
				else
					client:Notify(string.format("No new %s recognition added (category not found or character already recognizes/knows them)", category))
				end
			else
				client:Notify("Invalid character!")
			end
		end
	})

	ix.command.Add("CharRemoveRecognizedLanguageCategory", {
		description = "Remove recognition for all languages in a category (does not remove spoken languages).",
		adminOnly = true,
		arguments = {
			ix.type.character,
			ix.type.string
		},
		OnRun = function(self, client, character, category)
			if (character and IsValid(character:GetPlayer())) then
				local count = 0
				local rec = character.GetRecognizedLanguageIdList and character:GetRecognizedLanguageIdList() or {}
				for id, lang in pairs(ix.languages:GetAll()) do
					if (lang.category == category) then
						if (!character:CanSpeakLanguage(lang.uniqueID) and table.HasValue(rec, lang.uniqueID)) then
							character:RemoveRecognizedLanguage(lang.uniqueID)
							count = count + 1
						end
					end
				end

				if (count > 0) then
					client:Notify(string.format("Removed recognition for %d %s languages from %s", count, category, character:GetName()))
				else
					client:Notify(string.format("No %s recognition removed (category not found or character did not recognize them / knows them)", category))
				end
			else
				client:Notify("Invalid character!")
			end
		end
	})

	ix.command.Add("GetLanguages", {
		description = "Print a character's recognized-or-better languages (by category) to your console.",
		adminOnly = true,
		arguments = {ix.type.character},
		OnRun = function(self, client, target)
			if (!IsValid(client) or !target) then
				return
			end

			local function printCon(msg)
				client:PrintMessage(HUD_PRINTCONSOLE, tostring(msg) .. "\n")
			end

			local rows = {}
			for uid, def in pairs(ix.languages:GetAll() or {}) do
				if (istable(def) and isstring(uid)) then
					local eff = target.GetEffectiveLanguageFluency and target:GetEffectiveLanguageFluency(uid) or nil
					if (eff != nil) then
						rows[#rows + 1] = {
							uid = uid,
							name = def.name or uid,
							category = def.category or "",
							eff = eff,
							def = def,
						}
					end
				end
			end

			table.sort(rows, function(a, b)
				local ca = (a.category or ""):lower()
				local cb = (b.category or ""):lower()
				if (ca != cb) then return ca < cb end
				return (a.name or ""):lower() < (b.name or ""):lower()
			end)

			printCon(string.format("=== Languages: %s ===", target:GetName()))
			if (#rows == 0) then
				printCon("(No languages at recognized level or higher.)")
				client:Notify("Language list printed to console (empty).")
				return
			end

			local lastCat = nil
			for _, row in ipairs(rows) do
				local cat = row.category != "" and row.category or L("languagesUncategorized", client)
				if (cat != lastCat) then
					lastCat = cat
					printCon("")
					printCon("[" .. cat .. "]")
				end
				local band = ix.languages.GetFluencyLabel and ix.languages.GetFluencyLabel(row.def, row.eff) or "?"
				printCon(string.format("  %s | %s | %d%% | %s", row.uid, row.name, row.eff, band))
			end

			client:Notify("Language list printed to your console.")
		end
	})

	ix.command.Add("LangMenu", {
		description = "Open the admin language fluency menu for a player (defaults to yourself).",
		adminOnly = true,
		arguments = {bit.bor(ix.type.player, ix.type.optional)},
		OnRun = function(self, client, target)
			target = target or client
			if (!IsValid(target) or !target:IsPlayer()) then
				return "Invalid player."
			end
			net.Start("ixLangMenuOpen")
			net.WriteEntity(target)
			net.Send(client)
		end
	})

	-- Native scream command: routes through `ix.chat.Send(..., "scream", ...)` so default-language / nolang logic in this plugin applies.
	ix.command.Add("Scream", {
		description = "Scream out loud. Uses your default speech language when set; otherwise normal scream chat.",
		arguments = ix.type.text,
		alias = {"s"},
		OnRun = function(self, client, message)
			if (!IsValid(client) or !client:GetCharacter()) then
				return "@noChar"
			end
			local text = tostring(message or ""):gsub("^%s+", ""):gsub("%s+$", "")
			if (text == "") then
				return "@invalidArg"
			end
			ix.chat.Send(client, "scream", text)
			return ""
		end
	})
end

--- opts.requireFluencyOne: from help UI — require effective fluency ≥ 1.
local function notifyDefaultSpeechResult(client, message)
	if (!IsValid(client) or !isstring(message) or message == "") then return end
	client:Notify(message)
end

function PLUGIN:LangSetDefaultSpeech(client, langQuery, opts)
	opts = opts or {}
	if (!SERVER or !IsValid(client)) then return end
	local character = client:GetCharacter()
	if (!character) then
		notifyDefaultSpeechResult(client, "No character is loaded.")
		return
	end

	langQuery = tostring(langQuery or ""):Trim()
	if (langQuery == "") then
		notifyDefaultSpeechResult(client, "No language was specified.")
		return
	end

	local lang = ix.languages:FindByID(langQuery)
	if (!lang) then
		notifyDefaultSpeechResult(client, "Language not found.")
		return
	end

	local uid = lang.uniqueID
	local eff = character.GetEffectiveLanguageFluency and character:GetEffectiveLanguageFluency(uid) or nil
	if (opts.requireFluencyOne == true) then
		if (eff == nil or eff < 1) then
			notifyDefaultSpeechResult(client, L("languagesHelpSetDefaultNeedFluency", client))
			return
		end
	elseif (!character:CanSpeakLanguage(uid) and eff == nil) then
		notifyDefaultSpeechResult(client, "Your character does not know that language.")
		return
	end

	character:SetDefaultSpeakLanguage(uid)
	if (character.SetData) then
		character:SetData(self.NO_DEFAULT_PREF_DATA, false)
	end
	notifyDefaultSpeechResult(client, "Default speech language set to " .. (lang.name or uid) .. ".")
end

function PLUGIN:LangClearDefaultSpeech(client)
	if (!SERVER or !IsValid(client)) then return end
	local character = client:GetCharacter()
	if (!character) then
		notifyDefaultSpeechResult(client, "No character is loaded.")
		return
	end

	local allowNone = ix.config.Get("languagesAllowNoLanguage", true)

	if (allowNone) then
		character:SetDefaultSpeakLanguage("")
		if (character.SetData) then
			character:SetData(self.NO_DEFAULT_PREF_DATA, true)
		end
		notifyDefaultSpeechResult(client, "Default speech language cleared. You now have no default speech language.")
		return
	end

	if (character.SetData) then
		character:SetData(self.NO_DEFAULT_PREF_DATA, false)
	end
	local srv = tostring(ix.config.Get("languagesServerDefault", "") or ""):Trim()
	local def = ix.languages:GetAll()[srv]
	if (def and character.SetDefaultSpeakLanguage) then
		local eff = character.GetEffectiveLanguageFluency and character:GetEffectiveLanguageFluency(srv) or nil
		if (!character:CanSpeakLanguage(srv) and (eff == nil or eff < 1)) then
			notifyDefaultSpeechResult(client, "You cannot clear to the server default — your character does not know " .. (def.name or srv) .. ".")
			return
		end
		if (!character:CanSpeakLanguage(srv)) then
			character:AddLanguage(srv)
			if (character.SetLanguageServerDefaultGrant) then
				character:SetLanguageServerDefaultGrant(srv)
			end
		end
		character:SetDefaultSpeakLanguage(srv)
		notifyDefaultSpeechResult(client, "Default speech language set to " .. (def.name or srv) .. " (server default).")
	else
		character:SetDefaultSpeakLanguage("")
		notifyDefaultSpeechResult(client, "Default speech language cleared. No server default was configured, so you now have no default language.")
	end
end

function PLUGIN:InitializedPlugins()
	-- Shared registration: command list must exist on both realms in this sh_ file.
	self:InitializedChatClasses()

	if (!SERVER) then
		return
	end

	local plug = self
	util.AddNetworkString("ixLangHelpClearDefault")
	util.AddNetworkString("ixLangHelpSetDefault")
	net.Receive("ixLangHelpClearDefault", function(_, client)
		plug:LangClearDefaultSpeech(client)
	end)
	net.Receive("ixLangHelpSetDefault", function(_, client)
		local uid = net.ReadString()
		plug:LangSetDefaultSpeech(client, uid, {
			requireFluencyOne = true
		})
	end)

	local baseSend = ix.languages._OriginalChatSend or ix.chat.Send
	ix.languages._OriginalChatSend = baseSend

	local function charKnowsEveryLanguage(char)
		return hook.Run("ixLanguagesKnowsEveryLanguage", char) == true
	end

	local function characterHasAnySpeakable(char)
		if (charKnowsEveryLanguage(char)) then
			return true
		end
		for uid in pairs(ix.languages:GetAll() or {}) do
			if (char:CanSpeakLanguage(uid)) then
				return true
			end
		end
		return false
	end

	function ix.chat.Send(speaker, chatType, text, bAnonymous, receivers, data)
		if (IsValid(speaker) and !receivers and isstring(chatType)) then
			local char = speaker:GetCharacter()
			if (char) then
				local rpg = ix.haven and ix.haven.rpg
				-- Possessing a CENT: do not remap to language dual-send / demand player default.
				-- CENT speak uses the CENT's languages and PrePlayerMessageSend redirect.
				local possessing = rpg and rpg.IsPossessingCent and rpg.IsPossessingCent(speaker)

				if (possessing and (chatType == "ic" or chatType == "w" or chatType == "y" or chatType == "scream")) then
					return baseSend(speaker, chatType, text, bAnonymous, receivers, data)
				end

				local all = ix.languages:GetAll() or {}
				local def = char.GetDefaultSpeakLanguage and char:GetDefaultSpeakLanguage() or ""
				def = tostring(def):Trim()

				if (def != "") then
					if (!all[def]) then
						def = ""
					else
						local effD = char.GetEffectiveLanguageFluency and char:GetEffectiveLanguageFluency(def) or nil
						if (!char:CanSpeakLanguage(def) and (effD == nil or effD < 1)) then
							def = ""
						end
					end
				end
				local allowNone = ix.config.Get("languagesAllowNoLanguage", true)

				local effRoute = char.GetEffectiveLanguageFluency and char:GetEffectiveLanguageFluency(def) or nil
				if (def != "" and all[def] and (char:CanSpeakLanguage(def) or (effRoute != nil and effRoute >= 1))) then
					local knownType, unknownType
					if (chatType == "ic") then
						knownType, unknownType = def, def .. "_unknown"
					elseif (chatType == "w") then
						knownType, unknownType = "whisper_" .. def, "whisper_" .. def .. "_unknown"
					elseif (chatType == "y") then
						knownType, unknownType = "yell_" .. def, "yell_" .. def .. "_unknown"
					elseif (chatType == "scream") then
						local sk = "scream_" .. def
						if (ix.chat.classes[sk]) then
							knownType, unknownType = sk, sk .. "_unknown"
						end
					end
					if (knownType and unknownType and ix.chat.classes[knownType]) then
						baseSend(speaker, knownType, text, bAnonymous, receivers, data)
						baseSend(speaker, unknownType, text, bAnonymous, receivers, data)
						return text
					end
				end

				if (chatType == "ic" or chatType == "w" or chatType == "y" or chatType == "scream") then
					if (!characterHasAnySpeakable(char)) then
						if (!allowNone) then
							local map = {
								ic = "languages_nolang_ic",
								w = "languages_nolang_w",
								y = "languages_nolang_y",
								scream = "languages_nolang_scream",
							}
							local alt = map[chatType]
							if (alt and ix.chat.classes[alt]) then
								baseSend(speaker, alt, text, bAnonymous, receivers, data)
							else
								speaker:Notify("No-language chat class is not registered (" .. tostring(alt or chatType) .. ").")
							end
							return text
						end
					elseif (!allowNone) then
						speaker:Notify(L("languagesRequireDefaultSpeech", speaker))
						return ""
					end
				end
			end
		end
		return baseSend(speaker, chatType, text, bAnonymous, receivers, data)
	end
end


-- Plugin `InitializedChatClasses` methods run in arbitrary order; if another plugin errors first, Helix stops the chain and ours may never register `languages_nolang_*`. Run again from a normal hook (high priority = early among hook.Add callbacks) so the server always has these classes before language defs register.
hook.Add("InitializedChatClasses", "ixLanguagesEnsureNoLangChatClasses", function()
	local p = ix.plugin.Get("1havenslanguages")
	if (p and p.RegisterNoLangChatClasses) then
		p:RegisterNoLangChatClasses()
	end
end, 100)

