
ix.languages = ix.languages or {stored = {}}
-- SERVER: items / other plugins set fluency with `ix.languages.ApplyCharacterFluency` (see `plugins/1havenslanguages/sh_meta.lua`).

--- @param langDef table|nil
--- @param percentOrNil number|nil 0–100 or nil = unknown
--- @return string
function ix.languages.GetFluencyLabel(langDef, percentOrNil)
	if (percentOrNil == nil) then
		if (langDef and isstring(langDef.fluencyLabelUnknown) and langDef.fluencyLabelUnknown != "") then
			return langDef.fluencyLabelUnknown
		end
		return "Unknown"
	end
	if (langDef and istable(langDef.fluencyBands)) then
		local p = percentOrNil
		for _, band in ipairs(langDef.fluencyBands) do
			if (isnumber(band.min) and isnumber(band.max) and p >= band.min and p <= band.max and isstring(band.label)) then
				return band.label
			end
		end
	end
	if (percentOrNil <= 0) then
		return "Recognized"
	end
	if (percentOrNil >= 100) then
		return "Perfect"
	end
	if (percentOrNil < 10) then return "Beginner" end
	if (percentOrNil < 20) then return "Novice" end
	if (percentOrNil < 30) then return "Fair" end
	if (percentOrNil < 40) then return "Basic" end
	if (percentOrNil < 50) then return "Functional" end
	if (percentOrNil < 60) then return "Proficient" end
	if (percentOrNil < 70) then return "Advanced" end
	if (percentOrNil < 80) then return "Articulate" end
	if (percentOrNil < 90) then return "Fluent" end
	return "Native"
end

--- Deterministic per-word seed: same hearer + speaker + fluency + message text ⇒ same masking (hash-like).
local function fluencyHearSeed(listener, speaker, text, effPct)
	local lid = (IsValid(listener) and listener:IsPlayer() and listener:SteamID64()) or 0
	local sid = (IsValid(speaker) and speaker:IsPlayer() and speaker:SteamID64()) or (IsValid(speaker) and speaker:EntIndex()) or 0
	local crc = util.CRC(tostring(lid) .. "\t" .. tostring(sid) .. "\t" .. tostring(effPct) .. "\t" .. tostring(text or ""))
	return tonumber(crc) or tonumber(crc, 16) or 0
end

local function normalizedFluency01(v)
	v = tonumber(v) or 0
	return math.Clamp(v, 0, 100) / 100
end

local function computeReadablePercent(speakerPct, listenerPct)
	local m = tonumber(ix.config.Get("languagesFluencyMultiplierRatio", 1.5)) or 1.5
	local ks = tonumber(ix.config.Get("languagesSpeakerFluencyRatio", 1.2)) or 1.2
	local kl = tonumber(ix.config.Get("languagesListenerFluencyRatio", 0.5)) or 0.5

	local s = normalizedFluency01(speakerPct)
	local l = normalizedFluency01(listenerPct)
	-- No modeled readability until the listener has >0 effective fluency (recognition-only = 0).
	-- Also avoids Lua `0^0` => 1 when `kl` is misconfigured to 0, which wrongly enabled partial masking.
	if (l <= 0) then
		return 0
	end
	local r = math.min(1, m * (s ^ ks) * (l ^ kl))
	-- Keep a partial mask path for any listener with >0 grasp.
	if (l > 0 and r > 0) then
		r = math.max(r, 0.01)
	end
	return math.Clamp(math.floor((r * 100) + 0.5), 0, 100)
end

local function getPairReadablePercent(languageUid, speaker, listener, listenerEff)
	-- Requirement: you always fully understand your own produced line.
	if (IsValid(listener) and IsValid(speaker) and listener == speaker) then
		return 100
	end

	local speakerEff = 0
	local sch = IsValid(speaker) and speaker.GetCharacter and speaker:GetCharacter() or nil
	if (sch and sch.GetEffectiveLanguageFluency) then
		local se = sch:GetEffectiveLanguageFluency(languageUid)
		if (se != nil) then
			speakerEff = se
		end
	end

	if ((tonumber(listenerEff) or 0) <= 0) then
		return 0
	end

	return computeReadablePercent(speakerEff, listenerEff)
end

--- Mask spoken text for partial fluency; preserves spaces and non-word punctuation runs.
--- @param effPct number 1–99
function ix.languages.MaskTextForFluency(text, effPct, seed)
	text = tostring(text or "")
	if (effPct >= 100) then return text end
	if (effPct <= 0) then return text end
	local out = {}
	local idx = 0
	for fragment in string.gmatch(text, "%S+") do
		local leading, core, trailing = string.match(fragment, "^(%W*)([%w]+)(%W*)$")
		if (!core or core == "") then
			out[#out + 1] = fragment
		else
			idx = idx + 1
			local show = util.SharedRandom("ixlf" .. tostring(idx), 1, 100, seed) <= effPct
			if (show) then
				out[#out + 1] = fragment
			else
				out[#out + 1] = (leading or "") .. string.rep("?", #core) .. (trailing or "")
			end
		end
	end
	-- Rejoin: original spaces between tokens are lost by %S+ split; approximate by single space (acceptable for RP chat).
	return table.concat(out, " ")
end

--- Random line from a pool: `fmt` may be a string or an array of strings (each must contain `%s` for the speaker name).
local function pickFormatVariant(fmt)
	if (isstring(fmt) and fmt != "") then
		return fmt
	end
	if (!istable(fmt)) then
		return nil
	end
	local opts = {}
	for _, s in ipairs(fmt) do
		if (isstring(s) and s != "") then
			opts[#opts + 1] = s
		end
	end
	if (#opts == 0) then
		return nil
	end
	return opts[math.random(#opts)]
end

--- First pool entry for `ix.chat.Register(..., format = ...)` (Helix expects a string there).
local function firstFormatStringForRegister(fmt, fallback)
	if (isstring(fmt) and fmt != "") then
		return fmt
	end
	if (istable(fmt)) then
		for _, s in ipairs(fmt) do
			if (isstring(s) and s != "") then
				return s
			end
		end
	end
	return fallback
end

local function resolveFormatWithOptionalPool(fmt, fallback)
	local picked = pickFormatVariant(fmt)
	if (picked) then
		return picked
	end
	if (isstring(fmt) and fmt != "") then
		return fmt
	end
	return fallback
end

--- Line shown when the listener has no grasp of the language (nil fluency / no character data).
local function unrecognizedLine(language, mode, speaker, text, name)
	local uid = language.uniqueID
	local hooked = hook.Run("ixLanguagesGetUnrecognizedDescription", uid, mode, speaker, text, name)
	if (isstring(hooked) and hooked != "") then
		return hooked
	end

	local plug = ix.languages.GetLangPlugin and ix.languages.GetLangPlugin() or nil
	local fmt
	if (mode == "whisper") then
		fmt = language.formatUnrecognizedWhisper or language.formatUnrecognized
	elseif (mode == "yell") then
		fmt = language.formatUnrecognizedYell or language.formatUnrecognized
	elseif (mode == "scream") then
		fmt = language.formatUnrecognizedScream or language.formatUnrecognized
	else
		fmt = language.formatUnrecognized
	end

	if (!fmt and language.isSignLanguage == true) then
		if (mode == "whisper") then
			fmt = "%s discreetly gestures something with their hands."
		elseif (mode == "yell") then
			fmt = "%s broadly gestures something with their hands."
		elseif (mode == "scream") then
			fmt = "%s wildly gestures some something with their hands."
		else
			fmt = "%s gestures something with their hands."
		end
	end

	if (!fmt and plug) then
		if (mode == "whisper") then
			fmt = plug.UNRECOGNIZED_WHISPER or plug.UNRECOGNIZED_SAY
		elseif (mode == "yell") then
			fmt = plug.UNRECOGNIZED_YELL or plug.UNRECOGNIZED_SAY
		elseif (mode == "scream") then
			fmt = plug.UNRECOGNIZED_SCREAM or plug.UNRECOGNIZED_SAY
		else
			fmt = plug.UNRECOGNIZED_SAY
		end
	end

	fmt = resolveFormatWithOptionalPool(fmt, "%s communicates in a language you do not understand.")
	return string.format(fmt, name)
end

local function formatUnknownForMode(language, mode, name)
	if (language.isSignLanguage == true) then
		local langLabel = language.name or language.uniqueID or "sign language"
		if (mode == "whisper") then
			return string.format("%s discreetly gestures something in %s.", name, langLabel)
		elseif (mode == "yell") then
			return string.format("%s broadly gestures something in %s.", name, langLabel)
		elseif (mode == "scream") then
			return string.format("%s wildly gestures something in %s.", name, langLabel)
		end
		return string.format("%s gestures something in %s.", name, langLabel)
	end

	local fmt
	if (mode == "whisper") then
		fmt = language.formatWhisperingUnknown or language.formatUnknown
	elseif (mode == "yell") then
		fmt = language.formatYellingUnknown or language.formatUnknown
	elseif (mode == "scream") then
		fmt = language.formatScreamingUnknown or language.formatUnknown
	else
		fmt = language.formatUnknown
	end
	fmt = resolveFormatWithOptionalPool(fmt, "%s says something.")
	return string.format(fmt, name)
end

local function formatKnownForMode(language, mode, name, quotedText)
	if (language.isSignLanguage == true) then
		local langLabel = language.name or language.uniqueID or "sign language"
		if (mode == "whisper") then
			return string.format("%s discreetly gestures in %s \"%s\"", name, langLabel, quotedText)
		elseif (mode == "yell") then
			return string.format("%s broadly gestures in %s \"%s\"", name, langLabel, quotedText)
		elseif (mode == "scream") then
			return string.format("%s wildly gestures in %s \"%s\"", name, langLabel, quotedText)
		end
		return string.format("%s gestures in %s \"%s\"", name, langLabel, quotedText)
	end

	local fmt
	if (mode == "whisper") then
		fmt = language.formatWhispering or language.format
	elseif (mode == "yell") then
		fmt = language.formatYelling or language.format
	elseif (mode == "scream") then
		fmt = language.formatScreaming or language.format
	else
		fmt = language.format
	end
	fmt = fmt or "%s says \"%s\""
	--- Default lang table uses "speaks in"; for any grasp above 0%% we use "says in" (quoted line paths).
	if (isstring(fmt)) then
		fmt = string.gsub(fmt, "speaks in", "says in", 1)
	end
	return string.format(fmt, name, quotedText)
end

local function shortMonikerVerb(mode, isSign)
	if (isSign) then
		if (mode == "whisper") then
			return "discreetly gestures"
		elseif (mode == "yell") then
			return "broadly gestures"
		elseif (mode == "scream") then
			return "wildly gestures"
		end
		return "gestures"
	end

	if (mode == "whisper") then
		return "whispers"
	elseif (mode == "yell") then
		return "yells"
	elseif (mode == "scream") then
		return "screams"
	end
	return "says"
end

local function safeQuotedSpeechBody(s)
	s = tostring(s or "")
	return s
end

local function shortMonikerRecognizedUnknownLine(language, mode, name)
	local verb = shortMonikerVerb(mode, language.isSignLanguage == true)
	return name .. " " .. verb .. " something."
end

--- Client option `languagesShortMonikers`: `[Language] Name says "..."` style (see `sh_plugin.lua`).
local function formatShortMonikerLine(language, mode, speaker, text, name, listener, data)
	local langLabel = language.name or language.uniqueID or "?"
	local tag = "[" .. langLabel .. "] "
	local verb = shortMonikerVerb(mode, language.isSignLanguage == true)

	local ch = IsValid(listener) and listener:GetCharacter()
	if (!ch or !ch.GetEffectiveLanguageFluency) then
		return unrecognizedLine(language, mode, speaker, text, name)
	end
	local eff = ch:GetEffectiveLanguageFluency(language.uniqueID)
	if (eff == nil) then
		return unrecognizedLine(language, mode, speaker, text, name)
	end
	if (IsValid(listener) and IsValid(speaker) and listener == speaker) then
		return tag .. name .. " " .. verb .. " \"" .. safeQuotedSpeechBody(text) .. "\""
	end
	if (eff <= 0) then
		return tag .. shortMonikerRecognizedUnknownLine(language, mode, name)
	end

	local body = tostring(text or "")
	local readablePct = getPairReadablePercent(language.uniqueID, speaker, listener, eff)
	if (readablePct <= 0) then
		return tag .. shortMonikerRecognizedUnknownLine(language, mode, name)
	end
	if (readablePct < 100) then
		local seed = fluencyHearSeed(listener, speaker, tostring(language.uniqueID or "") .. "\t" .. tostring(mode or "") .. "\t" .. tostring(text or ""), readablePct)
		body = ix.languages.MaskTextForFluency(text, readablePct, seed)
	end
	return tag .. name .. " " .. verb .. " \"" .. safeQuotedSpeechBody(body) .. "\""
end

local function hearLineForListener(language, mode, speaker, text, name, listener, data)
	-- Short monikers apply to both spoken and sign languages; sign verbs are handled in `shortMonikerVerb`.
	if (CLIENT and ix.option and ix.option.Get and ix.option.Get("languagesShortMonikers", true)) then
		return formatShortMonikerLine(language, mode, speaker, text, name, listener, data)
	end

	local ch = IsValid(listener) and listener:GetCharacter()
	if (!ch or !ch.GetEffectiveLanguageFluency) then
		return unrecognizedLine(language, mode, speaker, text, name)
	end
	local eff = ch:GetEffectiveLanguageFluency(language.uniqueID)
	if (eff == nil) then
		return unrecognizedLine(language, mode, speaker, text, name)
	end
	if (IsValid(listener) and IsValid(speaker) and listener == speaker) then
		return formatKnownForMode(language, mode, name, text)
	end
	if (eff <= 0) then
		return formatUnknownForMode(language, mode, name)
	end

	local readablePct = getPairReadablePercent(language.uniqueID, speaker, listener, eff)
	if (readablePct <= 0) then
		return formatUnknownForMode(language, mode, name)
	end
	if (readablePct >= 100) then
		return formatKnownForMode(language, mode, name, text)
	end
	local seed = fluencyHearSeed(listener, speaker, tostring(language.uniqueID or "") .. "\t" .. tostring(mode or "") .. "\t" .. tostring(text or ""), readablePct)
	local masked = ix.languages.MaskTextForFluency(text, readablePct, seed)
	return formatKnownForMode(language, mode, name, masked)
end

--- Public helper for other UI surfaces (e.g. chat heads) to mirror listener-facing language text.
function ix.languages.FormatHeardLineForListener(language, mode, speaker, text, name, listener, data)
	if (!istable(language)) then
		return tostring(text or "")
	end
	mode = tostring(mode or "say")
	return hearLineForListener(language, mode, speaker, text, name, listener, data)
end

local function langScreamChatColor(speaker)
	if (!CLIENT or !IsValid(speaker)) then
		return ix.config.Get("languagesChatColorScream", Color(220, 40, 40))
	end
	local lp = LocalPlayer()
	if (IsValid(lp) and speaker == lp) then
		return ix.config.Get("languagesChatColorScreamListen", Color(255, 100, 100))
	end
	if (IsValid(lp) and lp:GetEyeTrace().Entity == speaker) then
		return ix.config.Get("languagesChatColorScreamListen", Color(255, 100, 100))
	end
	return ix.config.Get("languagesChatColorScream", Color(220, 40, 40))
end

--- Matches per-language scream lines (used by unintelligible scream too).
function ix.languages.GetScreamChatColor(speaker)
	return langScreamChatColor(speaker)
end

local LANGUAGE_TABLE = {__index = LANGUAGE_TABLE}
LANGUAGE_TABLE.name = "Language Base"
LANGUAGE_TABLE.uniqueID = "language_base"
LANGUAGE_TABLE.category = "Human"
LANGUAGE_TABLE.color = Color(255, 255, 150)
LANGUAGE_TABLE.format = "%s says \"%s\""
--- No default icon: `chatIcon = nil` on a language removes the key, so a metatable default here would wrongly show an icon.
LANGUAGE_TABLE.chatIcon = nil
LANGUAGE_TABLE.phrases = {}

function LANGUAGE_TABLE:__tostring()
	return "LANGUAGE["..self.uniqueID.."]"
end

function LANGUAGE_TABLE:Register()
	return ix.languages:Register(self)
end

function LANGUAGE_TABLE:Override(varName, value)
	self[varName] = value
end

function ix.languages:GetAll()
	return self.stored
end

function ix.languages:New(language)
	local object = {}
	setmetatable(object, LANGUAGE_TABLE)
	LANGUAGE_TABLE.__index = LANGUAGE_TABLE
	return object
end

--- Full quoted line (100% / speaks / polyglot path).
local function charHearsFullFluent(listener, langId)
	local ch = listener:GetCharacter()
	if (!IsValid(listener) or !ch or !ch.GetEffectiveLanguageFluency) then return false end
	return ch:GetEffectiveLanguageFluency(langId) == 100
end

local function charHearsUnknownChannel(listener, langId)
	return !charHearsFullFluent(listener, langId)
end

local function canCharacterProduceLanguage(char, langId)
	if (!char) then return false end
	if (char.GetEffectiveLanguageFluency) then
		local eff = char:GetEffectiveLanguageFluency(langId)

		return isnumber(eff) and eff >= 1
	end
	if (char.CanSpeakLanguage and char:CanSpeakLanguage(langId)) then
		return true
	end
	return false
end

local function isWindowLikeTraceHit(tr)
	if (!tr) then return false end

	if (tr.MatType == MAT_GLASS) then
		return true
	end

	local contents = tr.Contents or 0
	if (bit.band(contents, CONTENTS_WINDOW) != 0) then
		return true
	end

	local ent = tr.Entity
	if (!IsValid(ent)) then
		return false
	end

	local cls = string.lower(ent:GetClass() or "")
	if (cls == "func_breakable_surf" or cls == "func_window") then
		return true
	end

	return false
end

local function isSignLanguageVisibleToListener(speaker, listener)
	if (!IsValid(speaker) or !IsValid(listener)) then return false end
	if (!speaker.GetPos or !listener.GetPos) then return false end
	-- You always "see" your own signing; LOS / view pitch checks would hide self-chat (e.g. looking straight up).
	if (speaker == listener) then
		return true
	end

	local eye = listener:EyePos()
	local toSpeaker = (speaker:GetPos() + speaker:OBBCenter()) - eye
	local distSqr = toSpeaker:LengthSqr()
	if (distSqr <= 0.0001) then
		return true
	end

	local dir = toSpeaker:GetNormalized()
	local forward = listener:EyeAngles():Forward()
	if (forward:Dot(dir) <= 0.02) then
		return false
	end

	local target = speaker:GetPos() + speaker:OBBCenter()
	local filter = {listener}
	local startPos = eye

	-- Retrace through transparent/window hits; stop on true occluders (props/entities/world).
	for i = 1, 8 do
		local tr = util.TraceLine({
			start = startPos,
			endpos = target,
			filter = filter,
			mask = MASK_SHOT
		})

		if (!tr.Hit or tr.Entity == speaker) then
			return true
		end

		if (!isWindowLikeTraceHit(tr)) then
			return false
		end

		local stepDir = (target - startPos):GetNormalized()
		startPos = tr.HitPos + stepDir * 2
		if (IsValid(tr.Entity) and tr.Entity != speaker) then
			filter[#filter + 1] = tr.Entity
		end
	end

	return false
end

function ix.languages:Register(language)
	language.uniqueID = string.lower(string.gsub(language.uniqueID or string.gsub(language.name, "%s", "_"), "['%.]", ""))
	self.stored[language.uniqueID] = language

	local uid = language.uniqueID
	local isSign = language.isSignLanguage == true

	--- Radius = `chatRange × mult` (same as Ranged Actions). Compare `LengthSqr` to `radius²`, not `(chatRange²)×mult`.
	local function canHearLanguageChannel(speaker, listener, multKey, defaultMult)
		if (!IsValid(speaker) or !IsValid(listener)) then
			return false
		end
		if (speaker == listener) then
			return true
		end
		local mult = tonumber(ix.config.Get(multKey, defaultMult)) or defaultMult
		local chatRange = ix.config.Get("chatRange", 280)
		local range = chatRange * mult
		if (isSign) then
			range = range * (tonumber(ix.config.Get("languagesSignLanguageRangeMultiplier", 0.5)) or 0.5)
			if (!isSignLanguageVisibleToListener(speaker, listener)) then
				return false
			end
		end
		local maxDistSqr = range * range
		return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= maxDistSqr
	end

	local function chatIconMaterialOrNil(path)
		if (!CLIENT or !isstring(path)) then return nil end
		path = path:Trim()
		if (path == "") then return nil end
		local m = ix.util.GetMaterial(path)
		if (!m or m:IsError()) then return nil end
		return m
	end

	local function langChatListenColor(speaker, mode)
		if (!CLIENT or !IsValid(speaker)) then
			if (mode == "whisper") then
				return ix.config.Get("languagesChatColorWhisper", Color(220, 220, 115))
			end
			if (mode == "yell") then
				return ix.config.Get("languagesChatColorYell", Color(236, 234, 226))
			end
			if (mode == "scream") then
				return langScreamChatColor(speaker)
			end
			return ix.config.Get("languagesChatColorIc", ix.config.Get("chatColor"))
		end
		local lp = LocalPlayer()
		-- Green "listen" color should mean "looking at that speaker",
		-- not "hearing yourself" (speaker == local player).
		local listen = IsValid(lp) and (lp:GetEyeTrace().Entity == speaker)
		if (mode == "say") then
			if (listen) then
				return ix.config.Get("languagesChatColorIcListen", ix.config.Get("chatListenColor"))
			end
			return ix.config.Get("languagesChatColorIc", ix.config.Get("chatColor"))
		end
		if (mode == "whisper") then
			return ix.config.Get("languagesChatColorWhisper", Color(220, 220, 115))
		end
		if (mode == "yell") then
			return ix.config.Get("languagesChatColorYell", Color(236, 234, 226))
		end
		if (mode == "scream") then
			return langScreamChatColor(speaker)
		end
		return ix.config.Get("chatColor")
	end

	local function chatAddWithOptionalIcon(mat, color, textLine)
		if (!CLIENT) then return end
		if (mat) then
			chat.AddText(mat, color, textLine)
		else
			chat.AddText(color, textLine)
		end
	end

	local function knownLanguageOnChatAdd(mode)
		return function(self, speaker, text, bAnonymous, data)
			local color = self:GetColor(self, speaker, text)
			local iconMat = chatIconMaterialOrNil(self.icon)
			local name = bAnonymous and L"someone" or
				hook.Run("GetCharacterName", speaker, "ic") or
				(IsValid(speaker) and speaker:Name() or "Console")
			chatAddWithOptionalIcon(iconMat, color, hearLineForListener(language, mode, speaker, text, name, LocalPlayer(), data))
		end
	end

	local function onLangProduceCommandAccess(self, client)
		return IsValid(client) and client:GetCharacter() and canCharacterProduceLanguage(client:GetCharacter(), uid)
	end

	ix.command.Add(string.Replace(language.uniqueID, "language_", ""), {
		arguments = ix.type.text,
		description = "Allows you to say something in the " .. string.lower(language.name) .. " language",
		indicator = "chatTalking",
		OnCheckAccess = onLangProduceCommandAccess,
		OnRun = function(this, client, message)
			if (!client:GetCharacter()) then return end
			if (!message or string.Trim(message) == "") then return end
			if (canCharacterProduceLanguage(client:GetCharacter(), language.uniqueID)) then
				ix.chat.Send(client, language.uniqueID, message)
				ix.chat.Send(client, language.uniqueID .. "_unknown", message)
			else
				client:Notify("You don't know such a language!")
			end
		end
	})

	ix.chat.Register(language.uniqueID, {
		format = language.format,
		icon = language.chatIcon,
		deadCanChat = false,
		indicator = "chatTalking",
		GetColor = function(self, speaker, text)
			return langChatListenColor(speaker, "say")
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultSay", 1) and charHearsFullFluent(listener, uid)
		end,
		OnChatAdd = knownLanguageOnChatAdd("say"),
	})

	ix.chat.Register(language.uniqueID .. "_unknown", {
		format = firstFormatStringForRegister(language.formatUnknown, "%s says something."),
		icon = language.chatIcon,
		deadCanChat = false,
		indicator = "chatTalking",
		GetColor = function(self, speaker, text)
			return langChatListenColor(speaker, "say")
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultSay", 1) and charHearsUnknownChannel(listener, uid)
		end,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			local color = self:GetColor(self, speaker, text)
			local iconMat = chatIconMaterialOrNil(self.icon)
			local name = bAnonymous and L"someone" or
				hook.Run("GetCharacterName", speaker, "ic") or
				(IsValid(speaker) and speaker:Name() or "Console")
			chatAddWithOptionalIcon(iconMat, color, hearLineForListener(language, "say", speaker, text, name, LocalPlayer(), data))
		end
	})

	ix.command.Add("w" .. string.Replace(language.uniqueID, "language_", ""), {
		arguments = ix.type.text,
		description = "Allows you to whisper something in the " .. string.lower(language.name) .. " language",
		indicator = "chatWhispering",
		OnCheckAccess = onLangProduceCommandAccess,
		OnRun = function(this, client, message)
			if (!client:GetCharacter()) then return end
			if (!message or string.Trim(message) == "") then return end
			if (canCharacterProduceLanguage(client:GetCharacter(), language.uniqueID)) then
				ix.chat.Send(client, "whisper_" .. language.uniqueID, message)
				ix.chat.Send(client, "whisper_" .. language.uniqueID .. "_unknown", message)
			else
				client:Notify("You don't know such a language!")
			end
		end
	})

	ix.chat.Register("whisper_" .. language.uniqueID, {
		format = language.formatWhispering,
		icon = language.chatIcon,
		deadCanChat = false,
		indicator = "chatWhispering",
		GetColor = function(self, speaker, text)
			return langChatListenColor(speaker, "whisper")
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultWhisper", 0.25) and charHearsFullFluent(listener, uid)
		end,
		OnChatAdd = knownLanguageOnChatAdd("whisper"),
	})

	ix.chat.Register("whisper_" .. language.uniqueID .. "_unknown", {
		format = firstFormatStringForRegister(language.formatWhisperingUnknown, "%s whispers something."),
		icon = language.chatIcon,
		deadCanChat = false,
		indicator = "chatWhispering",
		GetColor = function(self, speaker, text)
			return langChatListenColor(speaker, "whisper")
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultWhisper", 0.25) and charHearsUnknownChannel(listener, uid)
		end,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			local color = self:GetColor(self, speaker, text)
			local iconMat = chatIconMaterialOrNil(self.icon)
			local name = bAnonymous and L"someone" or
				hook.Run("GetCharacterName", speaker, "ic") or
				(IsValid(speaker) and speaker:Name() or "Console")
			chatAddWithOptionalIcon(iconMat, color, hearLineForListener(language, "whisper", speaker, text, name, LocalPlayer(), data))
		end
	})

	ix.command.Add("y" .. string.Replace(language.uniqueID, "language_", ""), {
		arguments = ix.type.text,
		description = "Lets you yell something in the " .. string.lower(language.name) .. " language",
		indicator = "chatYelling",
		OnCheckAccess = onLangProduceCommandAccess,
		OnRun = function(this, client, message)
			if (!client:GetCharacter()) then return end
			if (!message or string.Trim(message) == "") then return end
			if (canCharacterProduceLanguage(client:GetCharacter(), language.uniqueID)) then
				ix.chat.Send(client, "yell_" .. language.uniqueID, message)
				ix.chat.Send(client, "yell_" .. language.uniqueID .. "_unknown", message)
			else
				client:Notify("You don't know such a language!")
			end
		end
	})

	ix.chat.Register("yell_" .. language.uniqueID, {
		format = language.formatYelling,
		icon = language.chatIcon,
		deadCanChat = false,
		indicator = "chatYelling",
		GetColor = function(self, speaker, text)
			return langChatListenColor(speaker, "yell")
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultYell", 2.0) and charHearsFullFluent(listener, uid)
		end,
		OnChatAdd = knownLanguageOnChatAdd("yell"),
	})

	ix.chat.Register("yell_" .. language.uniqueID .. "_unknown", {
		format = firstFormatStringForRegister(language.formatYellingUnknown, "%s yells something."),
		icon = language.chatIcon,
		deadCanChat = false,
		indicator = "chatYelling",
		GetColor = function(self, speaker, text)
			return langChatListenColor(speaker, "yell")
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultYellUnknown", 2.0) and charHearsUnknownChannel(listener, uid)
		end,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			local color = self:GetColor(self, speaker, text)
			local iconMat = chatIconMaterialOrNil(self.icon)
			local name = bAnonymous and L"someone" or
				hook.Run("GetCharacterName", speaker, "ic") or
				(IsValid(speaker) and speaker:Name() or "Console")
			chatAddWithOptionalIcon(iconMat, color, hearLineForListener(language, "yell", speaker, text, name, LocalPlayer(), data))
		end
	})

	-- Per-language scream: /sc<short> (e.g. language_vo → /scvo). "s" alone was easy to miss in autocomplete vs /SetVoicemail.
	ix.command.Add("sc" .. string.Replace(language.uniqueID, "language_", ""), {
		arguments = ix.type.text,
		description = "Lets you scream something in the " .. string.lower(language.name) .. " language",
		indicator = "chatYelling",
		OnCheckAccess = onLangProduceCommandAccess,
		OnRun = function(this, client, message)
			if (!client:GetCharacter()) then return end
			if (!message or string.Trim(message) == "") then return end
			if (canCharacterProduceLanguage(client:GetCharacter(), language.uniqueID)) then
				ix.chat.Send(client, "scream_" .. language.uniqueID, message)
				ix.chat.Send(client, "scream_" .. language.uniqueID .. "_unknown", message)
			else
				client:Notify("You don't know such a language!")
			end
		end
	})

	ix.chat.Register("scream_" .. language.uniqueID, {
		format = language.formatScreaming,
		icon = language.chatIcon,
		deadCanChat = true,
		indicator = "chatYelling",
		GetColor = function(self, speaker, text)
			return langScreamChatColor(speaker)
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultScream", 4) and charHearsFullFluent(listener, uid)
		end,
		OnChatAdd = knownLanguageOnChatAdd("scream"),
	})

	ix.chat.Register("scream_" .. language.uniqueID .. "_unknown", {
		format = firstFormatStringForRegister(language.formatScreamingUnknown, "%s screams something."),
		icon = language.chatIcon,
		deadCanChat = true,
		indicator = "chatYelling",
		GetColor = function(self, speaker, text)
			return langScreamChatColor(speaker)
		end,
		CanHear = function(self, speaker, listener)
			return canHearLanguageChannel(speaker, listener, "languagesChatRangeMultScreamUnknown", 4) and charHearsUnknownChannel(listener, uid)
		end,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			local color = self:GetColor(self, speaker, text)
			local iconMat = chatIconMaterialOrNil(self.icon)
			local name = bAnonymous and L"someone" or
				hook.Run("GetCharacterName", speaker, "ic") or
				(IsValid(speaker) and speaker:Name() or "Console")
			chatAddWithOptionalIcon(iconMat, color, hearLineForListener(language, "scream", speaker, text, name, LocalPlayer(), data))
		end
	})

	if (CLIENT) then
		CHAT_RECOGNIZED = CHAT_RECOGNIZED or {}
		CHAT_RECOGNIZED[language.uniqueID] = true
		CHAT_RECOGNIZED[language.uniqueID .. "_unknown"] = true
		CHAT_RECOGNIZED["yell_" .. language.uniqueID .. "_unknown"] = true
		CHAT_RECOGNIZED["yell_" .. language.uniqueID] = true
		CHAT_RECOGNIZED["whisper_" .. language.uniqueID] = true
		CHAT_RECOGNIZED["whisper_" .. language.uniqueID .. "_unknown"] = true
		CHAT_RECOGNIZED["scream_" .. language.uniqueID] = true
		CHAT_RECOGNIZED["scream_" .. language.uniqueID .. "_unknown"] = true
	end
end

function ix.languages:FindByID(identifier)
	if (identifier and identifier != 0 and type(identifier) != "boolean") then
		if (self.stored[identifier]) then
			return self.stored[identifier]
		end

		local lowerName = string.lower(identifier)
		local language = nil

		for _, v in pairs(self.stored) do
			local languageName = v.name

			if (string.find(string.lower(languageName), lowerName)
			and (!language or string.len(languageName) < string.len(language.name))) then
				language = v
			end
		end

		return language
	end
end
