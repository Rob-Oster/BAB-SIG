PLUGIN.name = "Haven's Telepathy"
PLUGIN.author = "Haven"
PLUGIN.description = "Telepathic chat suite gated by bioresonance proficiency tier."

local PLUGIN_ID = "havenstelepathy"

ix.util.Include(PLUGIN.folder .. "/languages/sh_english.lua")

local function rpgApi()
	return ix.haven and ix.haven.rpg
end

local function chatBaseRange()
	return ix.config.Get("chatRange", 280)
end

function PLUGIN:GetBioresonanceTier(ply)
	local rpg = rpgApi()

	if (rpg and rpg.GetPlayerBioresonanceTier) then
		return rpg.GetPlayerBioresonanceTier(ply)
	end

	return 0
end

function PLUGIN:MeetsBioresonanceTier(ply, minTier)
	local rpg = rpgApi()

	if (rpg and rpg.PlayerMeetsBioresonanceTier) then
		return rpg.PlayerMeetsBioresonanceTier(ply, minTier)
	end

	return minTier <= 0
end

function PLUGIN:IsPlayerTelepathic(ply)
	if (hook.Run("HavenTelepathyIsTelepathic", ply) == true) then
		return true
	end

	return self:GetBioresonanceTier(ply) >= 1
end

-- Strictly above Pianist (7). Any later bioresonance tier still qualifies.
PLUGIN.INTER_SERVER_PIANIST_TIER = 7
PLUGIN.INTER_SERVER_MIN_TIER = PLUGIN.INTER_SERVER_PIANIST_TIER + 1
PLUGIN.INTER_SERVER_BROADCAST_MIN_TIER = 5
PLUGIN.INTER_SERVER_BROADCAST_TRAIT = "bio_telepathic_broadcast_t5"

PLUGIN.DIRECTED_CHAT = {
	tpm = true,
	tpmanon = true,
	tpmit = true,
	tpmme = true,
	tpmanonme = true
}

PLUGIN.TBR_CHAT = {
	tbr = true,
	tbranon = true,
	tbrit = true,
	tbrme = true,
	tbranonme = true
}

PLUGIN.THINK_CHAT = {
	think = true,
	thinkit = true,
	thinkme = true
}

PLUGIN.AREA_CHAT = {
	t = true,
	tanon = true,
	tit = true,
	tme = true,
	tanonme = true,
	tbr = true,
	tbranon = true,
	tbrit = true,
	tbrme = true,
	tbranonme = true,
	telepathyyell = true,
	telepathywhisper = true,
	telepathyscream = true,
	telepathyyellanon = true,
	telepathywhisperanon = true,
	telepathyscreamanon = true,
	telepathymec = true,
	telepathyitclose = true,
	telepathymefar = true,
	telepathyitfar = true,
	telepathymefarfar = true,
	telepathyitfarfar = true,
	think = true,
	thinkit = true,
	thinkme = true
}

function PLUGIN:HasInterServerBroadcastTrait(ply)
	local character = ply.GetCharacter and ply:GetCharacter()

	if (!character or !character.HavenRpgHasTrait) then
		return false
	end

	local minTier = tonumber(self.INTER_SERVER_BROADCAST_MIN_TIER) or 5

	for tier = minTier, 20 do
		if (character:HavenRpgHasTrait("bio_telepathic_broadcast_t" .. tostring(tier))) then
			return true
		end
	end

	return character:HavenRpgHasTrait(self.INTER_SERVER_BROADCAST_TRAIT)
end

function PLUGIN:CanInterServerTelepathy(ply)
	if (!IsValid(ply)) then
		return false
	end

	-- Anything strictly higher than Pianist. Pianists need Broadcast T5+ as well.
	if (self:MeetsBioresonanceTier(ply, self.INTER_SERVER_MIN_TIER)) then
		return true
	end

	return self:HasInterServerBroadcastTrait(ply)
end

function PLUGIN:IsDirectedTelepathyChat(chatType)
	return self.DIRECTED_CHAT[tostring(chatType or "")] == true
end

function PLUGIN:IsAreaTelepathyChat(chatType)
	return self.AREA_CHAT[tostring(chatType or "")] == true
end

function PLUGIN:RemoteListenerCanHear(chatType, listener)
	chatType = tostring(chatType or "")

	if (!IsValid(listener) or !listener.GetCharacter or !listener:GetCharacter()) then
		return false
	end

	if (self.TBR_CHAT[chatType]) then
		return self:MeetsBioresonanceTier(listener, ix.config.Get("telepathyMinTierTbrHear", 2))
	end

	if (self.THINK_CHAT[chatType]) then
		return self:MeetsBioresonanceTier(listener, ix.config.Get("telepathyMinTierThinkHear", 3))
	end

	return true
end

local function capName(s)
	s = tostring(s or "")

	if (s == "") then
		return s
	end

	return s:sub(1, 1):upper() .. s:sub(2)
end

function PLUGIN:GetTelepathyPrint(chatType, text, data)
	data = data or {}
	text = tostring(text or "")
	chatType = tostring(chatType or "t")

	local speakerName = tostring(data.charName or "someone")
	local targetName = tostring(data.targetName or "someone")
	local anon = capName(data.anonLabel or "someone")
	local color = Color(196, 101, 88)

	local function cfgColor(key, fallback)
		local c = ix.config.Get(key, fallback)

		return (istable(c) and c.r) and c or fallback
	end

	if (chatType == "tpm") then
		return cfgColor("telepathyTpmColor", color), string.format("~<:// %s says telepathically to %s \"%s\" \\\\:>~", speakerName, targetName, text)
	elseif (chatType == "tpmanon") then
		return cfgColor("telepathyTpmColor", color), string.format("~<:// %s says telepathically to %s \"%s\" \\\\:>~", anon, targetName, text)
	elseif (chatType == "tpmit") then
		return cfgColor("telepathyTpmColor", color), string.format("~<:// %s \\\\:>~", text)
	elseif (chatType == "tpmme") then
		return cfgColor("telepathyTpmColor", color), string.format("~<:// %s %s \\\\:>~", speakerName, text)
	elseif (chatType == "tpmanonme") then
		return cfgColor("telepathyTpmColor", color), string.format("~<:// %s %s \\\\:>~", anon, text)
	elseif (self.THINK_CHAT[chatType]) then
		color = cfgColor("telepathyThinkColor", Color(207, 130, 83))

		if (chatType == "thinkit") then
			return color, string.format("—<:// %s \\\\:>—", text)
		elseif (chatType == "thinkme") then
			return color, string.format("—<:// %s %s \\\\:>—", speakerName, text)
		end

		return color, string.format("—<:// %s thinks \"%s\" \\\\:>—", speakerName, text)
	elseif (string.find(chatType, "whisper", 1, true) or chatType == "telepathymec" or chatType == "telepathyitclose") then
		color = cfgColor("telepathyWhisperColor", Color(140, 190, 255))
	elseif (string.find(chatType, "scream", 1, true) or string.find(chatType, "farfar", 1, true)) then
		color = cfgColor("telepathyScreamColor", Color(255, 70, 70))
	elseif (string.find(chatType, "yell", 1, true) or string.find(chatType, "far", 1, true)) then
		color = cfgColor("telepathyYellColor", Color(235, 120, 120))
	else
		color = Color(155, 135, 75)
	end

	if (chatType == "tit" or chatType == "tbrit" or chatType == "telepathyitclose" or chatType == "telepathyitfar" or chatType == "telepathyitfarfar") then
		return color, string.format("~<:// %s \\\\:>~", text)
	end

	if (chatType == "tme" or chatType == "tbrme" or chatType == "tanonme" or chatType == "tbranonme"
		or chatType == "telepathymec" or chatType == "telepathymefar" or chatType == "telepathymefarfar") then
		local who = (chatType == "tanonme" or chatType == "tbranonme") and anon or speakerName

		return color, string.format("~<:// %s %s \\\\:>~", who, text)
	end

	if (chatType == "tanon" or chatType == "tbranon" or string.find(chatType, "anon", 1, true)) then
		local verb = "says"

		if (string.find(chatType, "yell", 1, true)) then
			verb = "yells"
		elseif (string.find(chatType, "whisper", 1, true)) then
			verb = "whispers"
		elseif (string.find(chatType, "scream", 1, true)) then
			verb = "screams"
		end

		if (verb == "says") then
			return color, string.format("~<:// %s says telepathically \"%s\" \\\\:>~", anon, text)
		end

		return color, string.format("~<:// %s %s telepathically \"%s\" \\\\:>~", anon, verb, text)
	end

	local verb = "says"

	if (string.find(chatType, "yell", 1, true)) then
		verb = "yells"
	elseif (string.find(chatType, "whisper", 1, true)) then
		verb = "whispers"
	elseif (string.find(chatType, "scream", 1, true)) then
		verb = "screams"
	end

	if (verb == "says") then
		return color, string.format("~<:// %s says telepathically \"%s\" \\\\:>~", speakerName, text)
	end

	return color, string.format("~<:// %s %s telepathically \"%s\" \\\\:>~", speakerName, verb, text)
end

do
	local pm = FindMetaTable("Player")

	if (!pm.IsTelepathic) then
		function pm:IsTelepathic()
			local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get(PLUGIN_ID)

			return plugin and plugin.IsPlayerTelepathic and plugin:IsPlayerTelepathic(self) or false
		end
	end

	if (!pm.GetBioresonanceTier) then
		function pm:GetBioresonanceTier()
			local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get(PLUGIN_ID)

			return plugin and plugin.GetBioresonanceTier and plugin:GetBioresonanceTier(self) or 0
		end
	end
end

function PLUGIN:InitializedConfig()
	local category = "Telepathy"
	local tierData = {min = 0, max = 10, decimals = 0}

	ix.config.Add("telepathyMinTierThink", 0, "Minimum bioresonance tier to use /think commands (0 = anyone).", nil, {data = tierData, category = category})
	ix.config.Add("telepathyMinTierThinkHear", 3, "Minimum bioresonance tier to read others' /think messages (3 = Aufmerksam).", nil, {data = tierData, category = category})
	ix.config.Add("telepathyMinTierT", 4, "Minimum bioresonance tier to use /t and broadcast telepathy variants (4 = Lautsprecher).", nil, {data = tierData, category = category})
	ix.config.Add("telepathyMinTierTbr", 3, "Minimum bioresonance tier to use /tbr and telepaths-only variants (3 = Aufmerksam).", nil, {data = tierData, category = category})
	ix.config.Add("telepathyMinTierTbrHear", 2, "Minimum bioresonance tier to hear /tbr and telepaths-only messages (2 = Hörer).", nil, {data = tierData, category = category})
	ix.config.Add("telepathyMinTierTpm", 4, "Minimum bioresonance tier to use /tpm directed telepathy (4 = Lautsprecher).", nil, {data = tierData, category = category})

	ix.config.Add("telepathyTpmColor", Color(196, 101, 88, 255), "Color for directed telepathy (/TPM variants).", nil, {category = category})
	ix.config.Add("telepathyAreaMult", 1.2, "Range multiplier for /T and /TBR (x chatRange).", nil, {data = {min = 0.01, max = 20, decimals = 2}, category = category})
	ix.config.Add("telepathyTpmRangeMult", 1, "Range multiplier for /TPM listeners (x chatRange).", nil, {data = {min = 0.01, max = 20, decimals = 2}, category = category})

	ix.config.Add("telepathyYellColor", Color(235, 120, 120, 255), "Color for /telepathyyell and anon variant.", nil, {category = category})
	ix.config.Add("telepathyWhisperColor", Color(140, 190, 255, 255), "Color for /telepathywhisper and anon variant.", nil, {category = category})
	ix.config.Add("telepathyScreamColor", Color(255, 70, 70, 255), "Color for /telepathyscream and anon variant.", nil, {category = category})

	ix.config.Add("telepathyYellRangeMult", 4, "Range multiplier for telepathy yell variants (x chatRange).", nil, {data = {min = 0.01, max = 20, decimals = 2}, category = category})
	ix.config.Add("telepathyWhisperRangeMult", 0.5, "Range multiplier for telepathy whisper variants (x chatRange).", nil, {data = {min = 0.01, max = 20, decimals = 2}, category = category})
	ix.config.Add("telepathyScreamRangeMult", 6, "Range multiplier for telepathy scream variants (x chatRange).", nil, {data = {min = 0.01, max = 20, decimals = 2}, category = category})

	ix.config.Add("telepathyThinkColor", Color(207, 130, 83, 255), "Color for /think telepathy wrappers.", nil, {category = category})
	ix.config.Add("telepathyThinkRangeMult", 4, "Range multiplier for /think variants (x chatRange).", nil, {data = {min = 0.01, max = 20, decimals = 2}, category = category})
end

function PLUGIN:InitializedChatClasses()
	local plugin = ix.plugin.Get(PLUGIN_ID)

	local function notifyTierBlocked(speaker, configKey, defaultTier)
		if (!IsValid(speaker)) then
			return
		end

		local minTier = ix.config.Get(configKey, defaultTier)
		local rpg = rpgApi()
		local label = rpg and rpg.BioresonanceTierLabel and rpg.BioresonanceTierLabel(minTier) or tostring(minTier)

		speaker:NotifyLocalized("notTelepathicTier", minTier, label)
	end

	local function canSayTier(configKey, defaultTier)
		return function(self, speaker, text)
			if (!plugin:MeetsBioresonanceTier(speaker, ix.config.Get(configKey, defaultTier))) then
				notifyTierBlocked(speaker, configKey, defaultTier)

				return false
			end

			return true
		end
	end

	local canSayT = canSayTier("telepathyMinTierT", 4)
	local canSayTbr = canSayTier("telepathyMinTierTbr", 3)
	local canSayThink = canSayTier("telepathyMinTierThink", 0)

	local function hearByMult(multKey, defaultMult)
		return function(self, speaker, listener)
			local mult = ix.config.Get(multKey, defaultMult)
			local range = chatBaseRange() * mult

			return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= (range * range)
		end
	end

	local function hearBioresonanceOnly(multKey, defaultMult, hearConfigKey, hearDefault)
		local base = hearByMult(multKey, defaultMult)

		return function(self, speaker, listener)
			if (!plugin:MeetsBioresonanceTier(listener, ix.config.Get(hearConfigKey, hearDefault))) then
				return false
			end

			return base(self, speaker, listener)
		end
	end

	local function telepathyColor(configKey, fallback)
		local c = ix.config.Get(configKey, fallback)

		return (istable(c) and c.r) and c or fallback
	end

	local anonLabels = {
		"someone",
		"a voice",
		"someone or something unknown",
	}

	local function cap(s)
		if (!s or s == "") then
			return s
		end

		return s:sub(1, 1):upper() .. s:sub(2)
	end

	local function registerTextCommand(name, aliases, desc, chatClassId)
		ix.command.Add(name, {
			description = desc,
			arguments = ix.type.text,
			alias = aliases,
			OnCheckAccess = function() return true end,
			OnRun = function(self, client, message)
				if (SERVER) then
					message = string.Trim(tostring(message or ""))

					if (message == "") then
						return
					end

					ix.chat.Send(client, chatClassId, message)
				end
			end,
		})
	end

	local function registerTelepathySuite(baseId, canHearFunc, colorFunc, cmdBase, fullAlias, canSayFunc)
		ix.chat.Register(baseId, {
			format = "~<:// %s says telepathically \"%s\" \\\\:>~",
			GetColor = colorFunc,
			CanHear = canHearFunc,
			CanSay = canSayFunc,
		})
		ix.chat.Register(baseId .. "anon", {
			format = "~<:// %s says telepathically \"%s\" \\\\:>~",
			OnChatAdd = function(self, speaker, text)
				chat.AddText(colorFunc(), string.format(self.format, cap(anonLabels[math.random(1, #anonLabels)]), text))
			end,
			CanHear = canHearFunc,
			CanSay = canSayFunc,
		})
		ix.chat.Register(baseId .. "it", {
			format = "~<:// %s \\\\:>~",
			OnChatAdd = function(self, speaker, text)
				chat.AddText(colorFunc(), string.format(self.format, text))
			end,
			CanHear = canHearFunc,
			CanSay = canSayFunc,
		})
		ix.chat.Register(baseId .. "me", {
			format = "~<:// %s %s \\\\:>~",
			OnChatAdd = function(self, speaker, text)
				chat.AddText(colorFunc(), string.format(self.format, speaker:GetName(), text))
			end,
			CanHear = canHearFunc,
			CanSay = canSayFunc,
		})
		ix.chat.Register(baseId .. "anonme", {
			format = "~<:// %s %s \\\\:>~",
			OnChatAdd = function(self, speaker, text)
				chat.AddText(colorFunc(), string.format(self.format, cap(anonLabels[math.random(1, #anonLabels)]), text))
			end,
			CanHear = canHearFunc,
			CanSay = canSayFunc,
		})

		registerTextCommand(cmdBase, {fullAlias}, "@cmd" .. cmdBase:upper(), baseId)
		registerTextCommand(cmdBase .. "a", {fullAlias .. "anon"}, "@cmd" .. cmdBase:upper() .. "Anon", baseId .. "anon")
		registerTextCommand(cmdBase .. "it", {fullAlias .. "it"}, "@cmd" .. cmdBase:upper() .. "It", baseId .. "it")
		registerTextCommand(cmdBase .. "me", {fullAlias .. "me"}, "@cmd" .. cmdBase:upper() .. "Me", baseId .. "me")
		registerTextCommand(cmdBase .. "anonme", {fullAlias .. "anonme"}, "@cmd" .. cmdBase:upper() .. "AnonMe", baseId .. "anonme")
	end

	local areaColor = function()
		local c = ix.chat.classes.ic:GetColor(LocalPlayer and LocalPlayer() or nil, "")

		if (!c) then
			c = Color(200, 180, 120)
		end

		return Color(c.r, math.max(c.g - 45, 0), math.max(c.b - 45, 0))
	end

	local tbrColor = function()
		local c = ix.chat.classes.ic:GetColor(LocalPlayer and LocalPlayer() or nil, "")

		if (!c) then
			c = Color(200, 180, 120)
		end

		return Color(c.r, math.max(c.g - 60, 0), math.max(c.b - 60, 0))
	end

	registerTelepathySuite("t", hearByMult("telepathyAreaMult", 1.2), areaColor, "t", "telepathy", canSayT)
	registerTelepathySuite("tbr", hearBioresonanceOnly("telepathyAreaMult", 1.2, "telepathyMinTierTbrHear", 2), tbrColor, "tbr", "telepathybr", canSayTbr)

	local function registerRangeTelepathy(classID, verb, desc, colorKey, colorFallback, rangeKey, rangeDefault, prefixes, anon, canSayFunc)
		ix.chat.Register(classID, {
			format = "~<:// %s " .. verb .. " telepathically \"%s\" \\\\:>~",
			OnChatAdd = function(self, speaker, text)
				local c = telepathyColor(colorKey, colorFallback)
				local who = anon and cap(anonLabels[math.random(1, #anonLabels)]) or speaker:GetName()

				chat.AddText(c, string.format(self.format, who, text))
			end,
			CanHear = hearByMult(rangeKey, rangeDefault),
			CanSay = canSayFunc,
		})

		registerTextCommand(prefixes[1]:sub(2), {prefixes[2]:sub(2)}, desc, classID)
	end

	registerRangeTelepathy("telepathyyell", "yells", "@cmdTelepathyYell", "telepathyYellColor", Color(235, 120, 120, 255), "telepathyYellRangeMult", 4, {"/telepathyyell", "/ty"}, false, canSayT)
	registerRangeTelepathy("telepathywhisper", "whispers", "@cmdTelepathyWhisper", "telepathyWhisperColor", Color(140, 190, 255, 255), "telepathyWhisperRangeMult", 0.5, {"/telepathywhisper", "/tw"}, false, canSayT)
	registerRangeTelepathy("telepathyscream", "screams", "@cmdTelepathyScream", "telepathyScreamColor", Color(255, 70, 70, 255), "telepathyScreamRangeMult", 6, {"/telepathyscream", "/ts"}, false, canSayT)
	registerRangeTelepathy("telepathyyellanon", "yells", "@cmdTelepathyYellAnon", "telepathyYellColor", Color(235, 120, 120, 255), "telepathyYellRangeMult", 4, {"/telepathyyellanon", "/tay"}, true, canSayT)
	registerRangeTelepathy("telepathywhisperanon", "whispers", "@cmdTelepathyWhisperAnon", "telepathyWhisperColor", Color(140, 190, 255, 255), "telepathyWhisperRangeMult", 0.5, {"/telepathywhisperanon", "/taw"}, true, canSayT)
	registerRangeTelepathy("telepathyscreamanon", "screams", "@cmdTelepathyScreamAnon", "telepathyScreamColor", Color(255, 70, 70, 255), "telepathyScreamRangeMult", 6, {"/telepathyscreamanon", "/tas"}, true, canSayT)

	ix.chat.Register("telepathymec", {
		format = "~<:// %s %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyWhisperColor", Color(140, 190, 255, 255)), string.format(self.format, speaker:GetName(), text))
		end,
		CanHear = hearByMult("telepathyWhisperRangeMult", 0.5),
		CanSay = canSayT,
	})
	registerTextCommand("telepathymec", nil, "@cmdTelepathyMec", "telepathymec")

	ix.chat.Register("telepathyitclose", {
		format = "~<:// %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyWhisperColor", Color(140, 190, 255, 255)), string.format(self.format, text))
		end,
		CanHear = hearByMult("telepathyWhisperRangeMult", 0.5),
		CanSay = canSayT,
	})
	registerTextCommand("telepathyitclose", nil, "@cmdTelepathyItClose", "telepathyitclose")

	ix.chat.Register("telepathymefar", {
		format = "~<:// %s %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyYellColor", Color(235, 120, 120, 255)), string.format(self.format, speaker:GetName(), text))
		end,
		CanHear = hearByMult("telepathyYellRangeMult", 4),
		CanSay = canSayT,
	})
	registerTextCommand("telepathymefar", nil, "@cmdTelepathyMeFar", "telepathymefar")

	ix.chat.Register("telepathyitfar", {
		format = "~<:// %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyYellColor", Color(235, 120, 120, 255)), string.format(self.format, text))
		end,
		CanHear = hearByMult("telepathyYellRangeMult", 4),
		CanSay = canSayT,
	})
	registerTextCommand("telepathyitfar", nil, "@cmdTelepathyItFar", "telepathyitfar")

	ix.chat.Register("telepathymefarfar", {
		format = "~<:// %s %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyScreamColor", Color(255, 70, 70, 255)), string.format(self.format, speaker:GetName(), text))
		end,
		CanHear = hearByMult("telepathyScreamRangeMult", 6),
		CanSay = canSayT,
	})
	registerTextCommand("telepathymefarfar", nil, "@cmdTelepathyMeFarFar", "telepathymefarfar")

	ix.chat.Register("telepathyitfarfar", {
		format = "~<:// %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyScreamColor", Color(255, 70, 70, 255)), string.format(self.format, text))
		end,
		CanHear = hearByMult("telepathyScreamRangeMult", 6),
		CanSay = canSayT,
	})
	registerTextCommand("telepathyitfarfar", nil, "@cmdTelepathyItFarFar", "telepathyitfarfar")

	local function thinkCanHear(self, speaker, listener)
		if (listener == speaker) then
			return true
		end

		if (!plugin:MeetsBioresonanceTier(listener, ix.config.Get("telepathyMinTierThinkHear", 3))) then
			return false
		end

		local mult = ix.config.Get("telepathyThinkRangeMult", 4)
		local range = chatBaseRange() * mult

		return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= (range * range)
	end

	local function thinkColor()
		return telepathyColor("telepathyThinkColor", Color(207, 130, 83, 255))
	end

	ix.chat.Register("think", {
		format = "—<:// %s thinks \"%s\" \\\\:>—",
		GetColor = function() return thinkColor() end,
		CanHear = thinkCanHear,
		CanSay = canSayThink,
	})
	registerTextCommand("think", nil, "@cmdThink", "think")

	ix.chat.Register("thinkit", {
		format = "—<:// %s \\\\:>—",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(thinkColor(), string.format(self.format, text))
		end,
		CanHear = thinkCanHear,
		CanSay = canSayThink,
	})
	registerTextCommand("thinkit", nil, "@cmdThinkIt", "thinkit")

	ix.chat.Register("thinkme", {
		format = "—<:// %s %s \\\\:>—",
		GetColor = function() return thinkColor() end,
		CanHear = thinkCanHear,
		CanSay = canSayThink,
	})
	registerTextCommand("thinkme", nil, "@cmdThinkMe", "thinkme")

	local function speakerPrintName(speaker, data)
		data = data or {}

		if (IsValid(speaker)) then
			return speaker:GetName()
		end

		return tostring(data.charName or "someone")
	end

	local function targetPrintName(data)
		data = data or {}

		if (IsValid(data.target)) then
			return data.target:GetName()
		end

		return tostring(data.targetName or "someone")
	end

	local function runTpmSend(client, target, classId, message, extraData)
		if (!plugin:MeetsBioresonanceTier(client, ix.config.Get("telepathyMinTierTpm", 4))) then
			notifyTierBlocked(client, "telepathyMinTierTpm", 4)

			return false
		end

		if (client == target) then
			return
		end

		local sendData = {target = target}

		if (istable(extraData)) then
			for k, v in pairs(extraData) do
				sendData[k] = v
			end
		end

		ix.chat.Send(client, classId, message, false, {client, target}, sendData)
	end

	local function ResolveTpmTarget(identifier)
		if (IsValid(identifier)) then
			return identifier
		end

		if (isstring(identifier) and identifier != "") then
			return ix.util.FindPlayer(identifier)
		end
	end

	local function TryRemoteTpm(client, identifier, classId, message, extraData)
		if (!plugin:CanInterServerTelepathy(client)) then
			return "@notTelepathicInterserver"
		end

		local isl = ix.plugin.Get("havensinterserverlink")

		if (isl and isl.SendRemoteTPM and ix.config.Get("islInterServerTelepathy", true)) then
			return isl:SendRemoteTPM(client, identifier, classId, message, extraData)
		end

		return "@plyNoExist"
	end

	local function runTpmCommand(client, identifier, classId, message, extraData)
		local target = ResolveTpmTarget(identifier)

		if (IsValid(target)) then
			return runTpmSend(client, target, classId, message, extraData)
		end

		identifier = isstring(identifier) and string.Trim(identifier) or ""

		if (identifier == "") then
			return "@plyNoExist"
		end

		return TryRemoteTpm(client, identifier, classId, message, extraData)
	end

	ix.chat.Register("tpm", {
		format = "~<:// %s says telepathically to %s \"%s\" \\\\:>~",
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}
			chat.AddText(telepathyColor("telepathyTpmColor", Color(196, 101, 88, 255)), string.format(self.format, speakerPrintName(speaker, data), targetPrintName(data), text))
		end,
		CanHear = hearByMult("telepathyTpmRangeMult", 1),
		CanSay = canSayTier("telepathyMinTierTpm", 4),
	})
	ix.chat.Register("tpmanon", {
		format = "~<:// %s says telepathically to %s \"%s\" \\\\:>~",
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}
			chat.AddText(telepathyColor("telepathyTpmColor", Color(196, 101, 88, 255)), string.format(self.format, cap(data.anonLabel or "someone"), targetPrintName(data), text))
		end,
		CanHear = ix.chat.classes.tpm.CanHear,
		CanSay = ix.chat.classes.tpm.CanSay,
	})
	ix.chat.Register("tpmit", {
		format = "~<:// %s \\\\:>~",
		OnChatAdd = function(self, speaker, text)
			chat.AddText(telepathyColor("telepathyTpmColor", Color(196, 101, 88, 255)), string.format(self.format, text))
		end,
		CanHear = ix.chat.classes.tpm.CanHear,
		CanSay = ix.chat.classes.tpm.CanSay,
	})
	ix.chat.Register("tpmme", {
		format = "~<:// %s %s \\\\:>~",
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			chat.AddText(telepathyColor("telepathyTpmColor", Color(196, 101, 88, 255)), string.format(self.format, speakerPrintName(speaker, data), text))
		end,
		CanHear = ix.chat.classes.tpm.CanHear,
		CanSay = ix.chat.classes.tpm.CanSay,
	})
	ix.chat.Register("tpmanonme", {
		format = "~<:// %s %s \\\\:>~",
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}
			chat.AddText(telepathyColor("telepathyTpmColor", Color(196, 101, 88, 255)), string.format(self.format, cap(data.anonLabel or "someone"), text))
		end,
		CanHear = ix.chat.classes.tpm.CanHear,
		CanSay = ix.chat.classes.tpm.CanSay,
	})

	ix.command.Add("tpm", {
		description = "@cmdTPM",
		arguments = {ix.type.string, ix.type.text},
		alias = {"TPM", "telepathypm"},
		OnRun = function(self, client, identifier, message)
			return runTpmCommand(client, identifier, "tpm", message, nil)
		end,
	})
	ix.command.Add("tpmanon", {
		description = "@cmdTPMAnon",
		arguments = {ix.type.string, ix.type.text},
		alias = {"telepathypmanon"},
		OnRun = function(self, client, identifier, message)
			local anonLabel = anonLabels[math.random(1, #anonLabels)]

			return runTpmCommand(client, identifier, "tpmanon", message, {anonLabel = anonLabel})
		end,
	})
	ix.command.Add("tpmit", {
		description = "@cmdTPMIt",
		arguments = {ix.type.string, ix.type.text},
		alias = {"telepathypmit"},
		OnRun = function(self, client, identifier, message)
			return runTpmCommand(client, identifier, "tpmit", message, nil)
		end,
	})
	ix.command.Add("tpmme", {
		description = "@cmdTPMMe",
		arguments = {ix.type.string, ix.type.text},
		alias = {"telepathypmme"},
		OnRun = function(self, client, identifier, message)
			return runTpmCommand(client, identifier, "tpmme", message, nil)
		end,
	})
	ix.command.Add("tpmanonme", {
		description = "@cmdTPMAnonMe",
		arguments = {ix.type.string, ix.type.text},
		alias = {"telepathypmanonme"},
		OnRun = function(self, client, identifier, message)
			local anonLabel = anonLabels[math.random(1, #anonLabels)]

			return runTpmCommand(client, identifier, "tpmanonme", message, {anonLabel = anonLabel})
		end,
	})
end
