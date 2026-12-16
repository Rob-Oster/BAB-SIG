PLUGIN.title = "Ranged Actions"
PLUGIN.author = "Rewritten by Haven, based on original by SleepyMode"
PLUGIN.description = "Implements multiple range performance actions such as /MeFarFar."

function PLUGIN:InitializedConfig()
	-- Colors (defaults match your current values)
	ix.config.Add("chatColorMeFarFar", Color(81, 168, 198), "Color for /MeFF-style action (far far).", nil, {category = "chat"})
	ix.config.Add("chatColorMeFar", Color(61, 147, 149), "Color for /MeF-style action (far).", nil, {category = "chat"})
	ix.config.Add("chatColorItFarFar", Color(111, 98, 165), "Color for /ItFF-style narration (far far).", nil, {category = "chat"})
	ix.config.Add("chatColorItFar", Color(111, 98, 165), "Color for /ItF-style narration (far).", nil, {category = "chat"})
	ix.config.Add("chatColorItClose", Color(184, 164, 255), "Color for /ItC-style narration (close).", nil, {category = "chat"})
	ix.config.Add("chatColorScream", Color(220, 40, 40), "Color for /Scream in-character lines.", nil, {category = "chat"})
	ix.config.Add("chatColorMec", Color(220, 220, 115), "Color for /Mec and /ActionClose.", nil, {category = "chat"})

	-- Range multipliers vs chatRange (defaults match your current values)
	ix.config.Add("chatRangeMultMeFarFar", 4, "Hearing range multiplier for far-far /me (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})
	ix.config.Add("chatRangeMultMeFar", 2, "Hearing range multiplier for far /me (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})
	ix.config.Add("chatRangeMultItFarFar", 4, "Hearing range multiplier for far-far /it (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})
	ix.config.Add("chatRangeMultItFar", 2, "Hearing range multiplier for far /it (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})
	ix.config.Add("chatRangeMultItClose", 0.25, "Hearing range multiplier for close /it (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})
	ix.config.Add("chatRangeMultScream", 4, "Hearing range multiplier for /scream (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})
	
	ix.config.Add("chatRangeMultMec", 0.25, "Hearing range multiplier for close /me (× chatRange).", nil, {
		data = {min = 0.01, max = 20, decimals = 2},
		category = "chat"
	})

	local function hear(multKey, multDefault)
		return function(self, speaker, listener)
			local mult = ix.config.Get(multKey, multDefault)
			local range = ix.config.Get("chatRange", 280) * mult
			return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= (range * range)
		end
	end

	ix.chat.Register("mefarfar", {
		format = "--- %s %s",
		GetColor = function(self, speaker, text)
			return ix.config.Get("chatColorMeFarFar")
		end,
		CanHear = hear("chatRangeMultMeFarFar", 4),
		prefix = {"/MeFF", "/ActionFarFar", "/MeFarFar"},
		description = "@cmdMe",
		indicator = "chatPerforming",
		deadCanChat = true
	})

	ix.chat.Register("mefar", {
		format = "-- %s %s",
		GetColor = function(self, speaker, text)
			return ix.config.Get("chatColorMeFar")
		end,
		CanHear = hear("chatRangeMultMeFar", 2),
		prefix = {"/MeF", "/ActionFar", "/MeFar"},
		description = "@cmdMe",
		indicator = "chatPerforming",
		deadCanChat = true
	})
	
	ix.chat.Register("mec", {
		format = "** %s %s",
		GetColor = function(self, speaker, text)
			return ix.config.Get("chatColorMec")
		end,
		CanHear = hear("chatRangeMultMec", 0.25),
		prefix = {"/Mec", "/ActionClose"},
		description = "@cmdMec",
		indicator = "chatPerforming",
		deadCanChat = true
	})

	ix.chat.Register("itfarfar", {
		OnChatAdd = function(self, speaker, text)
			local c = ix.config.Get("chatColorItFarFar")
			chat.AddText(c, "--- " .. text)
		end,
		CanHear = hear("chatRangeMultItFarFar", 4),
		prefix = {"/ItFF", "/ItFarFar"},
		description = "@cmdIt",
		indicator = "chatPerforming",
		deadCanChat = true
	})

	ix.chat.Register("itfar", {
		OnChatAdd = function(self, speaker, text)
			local c = ix.config.Get("chatColorItFar")
			chat.AddText(c, "-- " .. text)
		end,
		CanHear = hear("chatRangeMultItFar", 2),
		prefix = {"/ItF", "/ItFar"},
		description = "@cmdIt",
		indicator = "chatPerforming",
		deadCanChat = true
	})

	ix.chat.Register("itclose", {
		OnChatAdd = function(self, speaker, text)
			local c = ix.config.Get("chatColorItClose")
			chat.AddText(c, "- " .. text)
		end,
		CanHear = hear("chatRangeMultItClose", 0.25),
		prefix = {"/ItC", "/ItClose"},
		description = "@cmdIt",
		indicator = "chatPerforming",
		deadCanChat = true
	})

	ix.chat.Register("scream", {
		format = "%s screams \"%s\"",
		GetColor = function(self, speaker, text)
			return ix.config.Get("chatColorScream")
		end,
		CanHear = hear("chatRangeMultScream", 4),
		prefix = {"/Scream", "/S"},
		description = "Scream in-character.",
		indicator = "chatYelling",
		deadCanChat = true
	})
end

function PLUGIN:InitializedChatClasses()
    ix.chat.classes["me"].format = "- %s %s"
    ix.chat.classes["me"].GetColor = function(self, speaker, text)
        local color = ix.config.Get("chatColor")
        return Color(
            math.min(color.r + 20, 255),
            math.min(color.g + 20, 255),
            math.min(color.b + 60, 255)
        )
    end
    ix.chat.classes["me"].CanHear = function(self, speaker, listener)
        local range = ix.config.Get("chatRange", 280) * 1
        return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= (range * range)
    end

    ix.chat.classes["it"].OnChatAdd = function(self, speaker, text)
        local color = ix.config.Get("chatColor")
        chat.AddText(Color(
            math.min(color.r + 20, 255),
            math.min(color.g + 20, 255),
            math.min(color.b + 60, 255)
        ), "- " .. text)
    end
    ix.chat.classes["it"].CanHear = function(self, speaker, listener)
        local range = ix.config.Get("chatRange", 280) * 1
        return (speaker:GetPos() - listener:GetPos()):LengthSqr() <= (range * range)
    end
end

-- Haven's Telepathy owns /tpm and /think (colors, range, tier gates). Registering
-- them here on lua refresh would overwrite those chat classes. Skip if that plugin is loaded.
if (ix.plugin and ix.plugin.Get and ix.plugin.Get("havenstelepathy")) then
	return
end

ix.config.Add("tpmChatColor", Color(196, 101, 88, 255), "Chat color for /TPM (direct telepathy to one person).", nil, {category = "Telepathy and Bioresonance"}) --quick and dirty sorry

local function tpmChatColor()
    local c = ix.config.Get("tpmChatColor")
    if istable(c) and c.r then
        return c
    end
    return Color(196, 101, 88, 255)
end

local tpmAnonLabels = {
    "someone",
    "a voice",
    "someone or something unknown"
}

local function tpmCapitalize(s)
    if !s or s == "" then return s end
    return s:sub(1, 1):upper() .. s:sub(2)
end

ix.chat.Register("tpm", {
    format = "~<:// %s speaks in the mind of %s \"%s\" \\\\:>~",
    OnChatAdd = function(self, speaker, text, bAnonymous, data)
        chat.AddText(tpmChatColor(), string.format(self.format, speaker:GetName(), data.target:GetName(), text))
    end,
    CanHear = function(self, speaker, listener)
        local dist = speaker:GetPos():Distance(listener:GetPos())
        if dist <= ix.config.Get("chatRange", 280) then
            return true
        end
        return false
    end,
    CanSay = function(self, speaker, text)
        if !speaker:IsBioresonant() then
            speaker:NotifyLocalized("notBioresonant")
            return false
        end
        return true
    end
})

ix.chat.Register("tpmanon", {
    format = "~<:// %s speaks in the mind of %s \"%s\" \\\\:>~",
    OnChatAdd = function(self, speaker, text, bAnonymous, data)
        local who = tpmCapitalize(data.anonLabel or "someone")
        chat.AddText(tpmChatColor(), string.format(self.format, who, data.target:GetName(), text))
    end,
    CanHear = ix.chat.classes.tpm.CanHear,
    CanSay = ix.chat.classes.tpm.CanSay
})

ix.chat.Register("tpmit", {
    format = "~<:// %s \\\\:>~",
    OnChatAdd = function(self, speaker, text, bAnonymous, data)
        chat.AddText(tpmChatColor(), string.format(self.format, text))
    end,
    CanHear = ix.chat.classes.tpm.CanHear,
    CanSay = ix.chat.classes.tpm.CanSay
})

ix.chat.Register("tpmme", {
    format = "~<:// %s %s \\\\:>~",
    OnChatAdd = function(self, speaker, text, bAnonymous, data)
        chat.AddText(tpmChatColor(), string.format(self.format, speaker:GetName(), text))
    end,
    CanHear = ix.chat.classes.tpm.CanHear,
    CanSay = ix.chat.classes.tpm.CanSay
})

ix.chat.Register("tpmanonme", {
    format = "~<:// %s %s \\\\:>~",
    OnChatAdd = function(self, speaker, text, bAnonymous, data)
        local who = tpmCapitalize(data.anonLabel or "someone")
        chat.AddText(tpmChatColor(), string.format(self.format, who, text))
    end,
    CanHear = ix.chat.classes.tpm.CanHear,
    CanSay = ix.chat.classes.tpm.CanSay
})

ix.command.Add("tpm", {
    description = "Quoted telepathy to one person; others see your character name.",
    arguments = {
        ix.type.player,
        ix.type.text
    },
    OnRun = function(self, client, target, message)
        if !client:IsBioresonant() then
            client:NotifyLocalized("notBioresonant")
            return false
        end
        if client != target then
            ix.chat.Send(client, "tpm", message, false, {client, target}, {target = target})
        end
    end
})

ix.command.Add("tpmanon", {
    description = "Quoted telepathy with a random anonymous sender label.",
    arguments = {
        ix.type.player,
        ix.type.text
    },
    OnRun = function(self, client, target, message)
        if !client:IsBioresonant() then
            client:NotifyLocalized("notBioresonant")
            return false
        end
        if client != target then
            local anonLabel = tpmAnonLabels[math.random(1, #tpmAnonLabels)]
            ix.chat.Send(client, "tpmanon", message, false, {client, target}, {target = target, anonLabel = anonLabel})
        end
    end
})

ix.command.Add("tpmit", {
    description = "Unquoted telepathy: only wrappers and your text (no names).",
    arguments = {
        ix.type.player,
        ix.type.text
    },
    OnRun = function(self, client, target, message)
        if !client:IsBioresonant() then
            client:NotifyLocalized("notBioresonant")
            return false
        end
        if client != target then
            ix.chat.Send(client, "tpmit", message, false, {client, target}, {target = target})
        end
    end
})

ix.command.Add("tpmme", {
    description = "Telepathic action line: your name plus unquoted text.",
    arguments = {
        ix.type.player,
        ix.type.text
    },
    OnRun = function(self, client, target, message)
        if !client:IsBioresonant() then
            client:NotifyLocalized("notBioresonant")
            return false
        end
        if client != target then
            ix.chat.Send(client, "tpmme", message, false, {client, target}, {target = target})
        end
    end
})

ix.command.Add("tpmanonme", {
    description = "Telepathic action line with a random anonymous sender label.",
    arguments = {
        ix.type.player,
        ix.type.text
    },
    OnRun = function(self, client, target, message)
        if !client:IsBioresonant() then
            client:NotifyLocalized("notBioresonant")
            return false
        end
        if client != target then
            local anonLabel = tpmAnonLabels[math.random(1, #tpmAnonLabels)]
            ix.chat.Send(client, "tpmanonme", message, false, {client, target}, {target = target, anonLabel = anonLabel})
        end
    end
})

--think commands

ix.config.Add("thinkChatRangeMult", 2, "Hearing range multiplier for /think (× chatRange).", nil, {
	data = {min = 0.01, max = 20, decimals = 2},
	category = "chat"
})
ix.config.Add("thinkChatColor", Color(207, 130, 83, 255), "Color for /think chat wrappers.", nil, {
	category = "chat"
})


local function thinkCanHear(self, speaker, listener)
	if !listener:IsBioresonant() and listener != speaker then
		return false
	end

	local dist = speaker:GetPos():Distance(listener:GetPos())
	local range = ix.config.Get("chatRange", 280) * ix.config.Get("thinkChatRangeMult", 2)
	return dist <= range
end

ix.chat.Register("think", {
	format = "—<:// %s thinks \"%s\" \\\\:>—",
	GetColor = function(self, speaker, text)
		return ix.config.Get("thinkChatColor", Color(207, 130, 83, 255))
	end,
	CanHear = thinkCanHear,
	CanSay = thinkCanSay
})
ix.chat.Register("thinkit", {
	OnChatAdd = function(self, speaker, text, bAnonymous, data)
		chat.AddText(ix.config.Get("thinkChatColor", Color(207, 130, 83, 255)), string.format("—<:// %s \\\\:>—", text))
	end,
	CanHear = thinkCanHear,
	CanSay = thinkCanSay
})
ix.chat.Register("thinkme", {
	format = "—<:// %s %s \\\\:>—",
	GetColor = function(self, speaker, text)
		return ix.config.Get("thinkChatColor", Color(207, 130, 83, 255))
	end,
	CanHear = thinkCanHear,
	CanSay = thinkCanSay
})
ix.command.Add("think", {
	description = "Telepathic thought line like conversing.",
	arguments = { ix.type.text },
	OnRun = function(self, client, message)
		ix.chat.Send(client, "think", message)
	end
})
ix.command.Add("thinkit", {
	description = "Telepathic thought line.",
	arguments = { ix.type.text },
	OnRun = function(self, client, message)
		ix.chat.Send(client, "thinkit", message)
	end
})
ix.command.Add("thinkme", {
	description = "Telepathic thought line like /me.",
	arguments = { ix.type.text },
	OnRun = function(self, client, message)
		ix.chat.Send(client, "thinkme", message)
	end
})