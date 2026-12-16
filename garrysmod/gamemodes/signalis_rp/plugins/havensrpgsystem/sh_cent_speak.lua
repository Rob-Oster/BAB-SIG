-- CENT proxy speech: /centsay /centw /centy /cents /centme /centradio (+ aliases).
-- Display names are resolved per listener so unrecognized viewers never see true names.
-- Client also draws the same chat line above the CENT's head with chatbox markup.

local rpg = ix.haven.rpg

local function fluencyFormula(speakerPct, listenerPct)
	local m = tonumber(ix.config.Get("languagesFluencyMultiplierRatio")) or 1.5
	local ks = tonumber(ix.config.Get("languagesSpeakerFluencyRatio")) or 1.2
	local kl = tonumber(ix.config.Get("languagesListenerFluencyRatio")) or 0.5
	local s = math.Clamp(tonumber(speakerPct) or 0, 0, 100) / 100
	local l = math.Clamp(tonumber(listenerPct) or 0, 0, 100) / 100

	if (l <= 0) then
		return 0
	end

	local r = math.min(1, m * (s ^ ks) * (l ^ kl))

	if (l > 0 and r > 0) then
		r = math.max(r, 0.01)
	end

	return math.Clamp(math.floor((r * 100) + 0.5), 0, 100)
end

local function maskForListener(text, langUid, speakerPct, listener, speakerAdmin)
	if (!IsValid(listener)) then
		return text
	end

	if (listener == speakerAdmin) then
		return text
	end

	local character = listener:GetCharacter()

	if (!character or !langUid or langUid == "") then
		return text
	end

	local listenerPct = character.GetEffectiveLanguageFluency and character:GetEffectiveLanguageFluency(langUid)

	if (listenerPct == nil) then
		return nil -- unrecognized language
	end

	if (listenerPct <= 0) then
		return ""
	end

	local readable = fluencyFormula(speakerPct, listenerPct)

	if (readable <= 0) then
		return ""
	end

	if (readable >= 100 or !ix.languages or !ix.languages.MaskTextForFluency) then
		return text
	end

	local seed = util.CRC(tostring(listener:SteamID64() or "") .. tostring(langUid) .. tostring(text))

	return ix.languages.MaskTextForFluency(text, readable, seed)
end

local function langLabel(uid)
	if (!uid or uid == "" or !ix.languages or !ix.languages.GetAll) then
		return nil
	end

	local def = ix.languages:GetAll()[uid]

	return def and (def.name or uid) or uid
end

local function resolveCentFromChat(speaker, data)
	data = istable(data) and data or {}
	local idx = tonumber(data.centIndex) or 0

	if (idx > 0) then
		local cent = Entity(idx)

		if (IsValid(cent) and cent:GetClass() == "ix_haven_cent") then
			return cent
		end
	end

	if (IsValid(speaker)) then
		local nw = Entity(speaker:GetNWInt("ixCentChatEnt", 0))

		if (IsValid(nw) and nw:GetClass() == "ix_haven_cent") then
			return nw
		end

		if (rpg.GetSpeakCent) then
			local bound = rpg.GetSpeakCent(speaker)

			if (IsValid(bound)) then
				return bound
			end
		end
	end
end

--- Distance from the CENT entity (not the GM body). Observers must be in range too —
--- blanket noclip→hear-all made CENT speech server-wide for every staff in Observer.
local function centRangeHear(cent, listener, mult)
	if (!IsValid(cent) or !IsValid(listener)) then
		return false
	end

	-- Match Helix: only charactered players receive IC-range chat.
	if (!listener:GetCharacter()) then
		return false
	end

	local range = (tonumber(ix.config.Get("chatRange", 280)) or 280) * (tonumber(mult) or 1)

	if (range <= 0) then
		return false
	end

	return listener:GetPos():DistToSqr(cent:GetPos()) <= (range * range)
end

local function formatSpeech(mode, name, body, langName)
	local verb = "says"

	if (mode == "w") then
		verb = "whispers"
	elseif (mode == "y") then
		verb = "yells"
	elseif (mode == "s") then
		verb = "screams"
	end

	local prefix = langName and ("[" .. langName .. "] ") or ""

	if (body == nil) then
		return prefix .. name .. " " .. verb .. " something."
	end

	if (body == "") then
		return prefix .. name .. " " .. verb .. " something."
	end

	return prefix .. name .. " " .. verb .. " \"" .. body .. "\""
end

local MODE_META = {
	ic = {chat = "cent_ic", mode = "ic", mult = 1, color = Color(255, 255, 150)},
	w = {chat = "cent_w", mode = "w", mult = 0.25, color = Color(255, 255, 175)},
	y = {chat = "cent_y", mode = "y", mult = 2, color = Color(255, 180, 120)},
	s = {chat = "cent_s", mode = "s", mult = 3, color = Color(255, 100, 100)},
	me = {chat = "cent_me", mode = "me", mult = 1, color = Color(255, 200, 175)},
	it = {chat = "cent_it", mode = "it", mult = 2, color = Color(255, 200, 175)},
	itclose = {chat = "cent_itclose", mode = "it", mult = 0.25, color = Color(255, 200, 175), itPrefix = "- "},
	itfar = {chat = "cent_itfar", mode = "it", mult = 2, color = Color(255, 200, 175), itPrefix = "-- "},
	itfarfar = {chat = "cent_itfarfar", mode = "it", mult = 4, color = Color(255, 200, 175), itPrefix = "--- "},
	radio = {chat = "cent_radio", mode = "radio", mult = nil, color = Color(164, 224, 91)}
}

-- Normal Helix chat types → CENT speak modes while possessing.
local POSSESS_CHAT_REDIRECT = {
	ic = "ic",
	w = "w",
	y = "y",
	scream = "s",
	me = "me",
	it = "it",
	itclose = "itclose",
	itfar = "itfar",
	itfarfar = "itfarfar",
	radio = "radio",
	radio_whisper = "radio",
	radio_yell = "radio",
	radio_scream = "radio",
	-- Languages plugin "no default language" classes.
	languages_nolang_ic = "ic",
	languages_nolang_w = "w",
	languages_nolang_y = "y",
	languages_nolang_scream = "s"
}

--- Map Helix / languages chat classes to a CENT speak mode.
--- Returns mode string, or `false` to cancel without speaking (language `_unknown` twin).
local function resolvePossessChatMode(chatType)
	chatType = string.lower(tostring(chatType or ""))

	local mapped = POSSESS_CHAT_REDIRECT[chatType]

	if (mapped) then
		return mapped
	end

	-- Languages dual-sends known + `_unknown`. CENT speak already handles fluency once.
	if (string.EndsWith(chatType, "_unknown")) then
		return false
	end

	if (string.StartWith(chatType, "whisper_")) then
		return "w"
	end

	if (string.StartWith(chatType, "yell_")) then
		return "y"
	end

	if (string.StartWith(chatType, "scream_")) then
		return "s"
	end

	-- Plain language uniqueID (default-speech IC remapped by 1havenslanguages).
	if (ix.languages and ix.languages.GetAll) then
		local all = ix.languages:GetAll()

		if (istable(all) and all[chatType]) then
			return "ic"
		end
	end

	return nil
end

--- Resolve the name this listener should see. Never falls back to a networked true name.
local function resolveCentChatName(cent, listener, data)
	data = istable(data) and data or {}

	if (IsValid(cent) and cent.GetDisplayNameFor) then
		return cent:GetDisplayNameFor(listener)
	end

	if (isstring(data.displayName) and data.displayName != "") then
		return data.displayName
	end

	local cover = data.unrecognizedName

	if (isstring(cover) and cover != "") then
		return cover
	end

	return "Unknown Figure"
end

if (CLIENT) then
	rpg.centOverhead = rpg.centOverhead or {}

	local OVERHEAD_DURATION = 8
	local OVERHEAD_FADE = 1.5
	local OVERHEAD_MAX_W = 420

	local function sanitizeChatChunk(chunk)
		chunk = tostring(chunk or "")

		if (ix.chat.format and ix.chat.format.Sanitize) then
			chunk = ix.chat.format.Sanitize(chunk)
		else
			chunk = chunk:gsub("<", "&lt;"):gsub(">", "&gt;")
		end

		if (ix.chat.format and ix.chat.format.FixLinkPunctuation) then
			chunk = ix.chat.format.FixLinkPunctuation(chunk)
		end

		chunk = chunk:gsub("%b**", function(value)
			local inner = value:utf8sub(2, -2)

			if (inner:find("%S")) then
				return "<i>" .. inner .. "</i>"
			end
		end)

		return chunk
	end

	--- Build the same markup string the Helix chatbox history panel would for a simple colored line.
	local function buildChatboxMarkup(color, text)
		color = color or Color(255, 255, 150)
		local buffer = {
			"<font=ixChatFont>",
			string.format("<color=%d,%d,%d>", color.r or 255, color.g or 255, color.b or 150),
			sanitizeChatChunk(text)
		}
		local markupText = table.concat(buffer)

		if (ix.chat.format and ix.chat.format.FixLinkPunctuation) then
			markupText = ix.chat.format.FixLinkPunctuation(markupText)
		end

		if (ix.chat.format and ix.chat.format.HoistMessageSize) then
			markupText = ix.chat.format.HoistMessageSize(markupText)
		end

		if (ix.chat.format and ix.chat.format.ApplyViewerAccessibility) then
			markupText = ix.chat.format.ApplyViewerAccessibility(markupText)
		end

		return markupText
	end

	function rpg.PushCentOverheadChat(cent, color, text)
		if (!IsValid(cent) or !isstring(text) or text == "") then
			return
		end

		local markupText = buildChatboxMarkup(color, text)
		local ok, object = pcall(ix.markup.Parse, markupText, OVERHEAD_MAX_W)

		if (!ok or !object) then
			ok, object = pcall(ix.markup.Parse, "<font=ixChatFont>" .. sanitizeChatChunk(text), OVERHEAD_MAX_W)
		end

		if (!ok or !object) then
			return
		end

		object.onDrawText = function(surfaceText, font, x, y, textColor, alignX, alignY, alpha)
			surface.SetFont(font)
			surface.SetTextPos(x + 1, y + 1)
			surface.SetTextColor(0, 0, 0, alpha)
			surface.DrawText(surfaceText)

			surface.SetTextPos(x, y)
			surface.SetTextColor(textColor.r or 255, textColor.g or 255, textColor.b or 255, alpha)
			surface.DrawText(surfaceText)
		end

		rpg.centOverhead[cent:EntIndex()] = {
			ent = cent,
			markup = object,
			expire = CurTime() + OVERHEAD_DURATION
		}
	end

	-- PostDrawHUD is after every RenderScreenspaceEffects pass (pixelation included),
	-- so CENT speak text is not baked into the pixel RT.
	hook.Add("PostDrawHUD", "ixSf2eCentOverheadChat", function()
		local now = CurTime()
		local eye = EyeAngles()
		local ang = Angle(0, eye.y - 90, 90)
		local need3D = false

		for _, entry in pairs(rpg.centOverhead) do
			if (IsValid(entry.ent) and entry.markup and now < (entry.expire or 0)) then
				need3D = true
				break
			end
		end

		if (!need3D) then
			for idx, entry in pairs(rpg.centOverhead) do
				local cent = entry.ent

				if (!IsValid(cent) or now >= (entry.expire or 0) or !entry.markup) then
					rpg.centOverhead[idx] = nil
				end
			end

			return
		end

		cam.Start3D()

		for idx, entry in pairs(rpg.centOverhead) do
			local cent = entry.ent

			if (!IsValid(cent) or now >= (entry.expire or 0) or !entry.markup) then
				rpg.centOverhead[idx] = nil
			else
				local alpha = 255
				local remaining = entry.expire - now

				if (remaining < OVERHEAD_FADE) then
					alpha = math.Clamp(math.floor(255 * (remaining / OVERHEAD_FADE)), 0, 255)
				end

				local pos = cent:GetPos()
				local mins, maxs = cent:GetModelRenderBounds()

				if (mins and maxs) then
					pos = cent:LocalToWorld(Vector(0, 0, maxs.z + 6))
				else
					pos = pos + Vector(0, 0, 72)
				end

				local scale = 0.08
				local h = entry.markup:GetHeight() or 16

				cam.Start3D2D(pos, ang, scale)
					-- Centered horizontally; sit just above the head bounding box.
					entry.markup:draw(0, -h, TEXT_ALIGN_CENTER, nil, alpha)
				cam.End3D2D()
			end
		end

		cam.End3D()
	end)
end

local function emitCentChatLine(meta, speaker, text, data)
	data = istable(data) and data or {}
	local cent = resolveCentFromChat(speaker, data)
	local listener = LocalPlayer()
	local name = resolveCentChatName(cent, listener, data)
	local line

	if (meta.mode == "me") then
		line = "*** " .. name .. " " .. tostring(text or "")
		chat.AddText(meta.color, line)

		if (CLIENT and rpg.PushCentOverheadChat) then
			rpg.PushCentOverheadChat(cent, meta.color, line)
		end

		return
	end

	if (meta.mode == "it") then
		local prefix = isstring(data.itPrefix) and data.itPrefix or (meta.itPrefix or "** ")
		line = prefix .. tostring(text or "")
		chat.AddText(meta.color, line)

		if (CLIENT and rpg.PushCentOverheadChat) then
			rpg.PushCentOverheadChat(cent, meta.color, line)
		end

		return
	end

	local langUid = data.lang
	local speakerPct = tonumber(data.speakerPct) or 100
	local label = langLabel(langUid)
	local body = maskForListener(text, langUid, speakerPct, listener, speaker)

	if (meta.mode == "radio") then
		local freq = tostring(data.freq or "?")
		local chan = tostring(data.chan or "")
		local head = string.format("[%s%s] ", freq, chan != "" and ("-" .. chan) or "")

		if (body == nil or body == "") then
			line = head .. name .. " radios something."
		else
			line = head .. name .. " radios \"" .. body .. "\""
		end

		chat.AddText(meta.color, line)

		if (CLIENT and rpg.PushCentOverheadChat) then
			rpg.PushCentOverheadChat(cent, meta.color, line)
		end

		return
	end

	line = formatSpeech(meta.mode, name, body, label)
	chat.AddText(meta.color, line)

	if (CLIENT and rpg.PushCentOverheadChat) then
		rpg.PushCentOverheadChat(cent, meta.color, line)
	end
end

hook.Add("InitializedChatClasses", "ixSf2eCentChat", function()
	local function registerSpeech(id, meta)
		ix.chat.Register(id, {
			color = meta.color,
			format = "%s",
			font = "ixChatFont",
			deadCanChat = true,
			CanHear = function(self, speaker, listener, data)
				local cent = resolveCentFromChat(speaker, data)

				if (!IsValid(cent)) then
					return false
				end

				if (meta.mode == "radio") then
					-- Fallback only when Send omitted receivers: same-freq OR IC-range eavesdrop.
					if (listener == speaker) then
						return true
					end

					local character = listener:GetCharacter()

					if (character and istable(data)) then
						local freq = tostring(data.freq or "")
						local theirFreq = tostring(character:GetData("frequency", "") or "")

						if (freq != "" and theirFreq == freq) then
							return true
						end
					end

					return centRangeHear(cent, listener, 1)
				end

				return centRangeHear(cent, listener, meta.mult)
			end,
			OnChatAdd = function(self, speaker, text, bAnonymous, data)
				emitCentChatLine(meta, speaker, text, data)
			end
		})
	end

	registerSpeech("cent_ic", MODE_META.ic)
	registerSpeech("cent_w", MODE_META.w)
	registerSpeech("cent_y", MODE_META.y)
	registerSpeech("cent_s", MODE_META.s)
	registerSpeech("cent_me", MODE_META.me)
	registerSpeech("cent_it", MODE_META.it)
	registerSpeech("cent_itclose", MODE_META.itclose)
	registerSpeech("cent_itfar", MODE_META.itfar)
	registerSpeech("cent_itfarfar", MODE_META.itfarfar)
	registerSpeech("cent_radio", MODE_META.radio)
end)

local function collectRadioReceivers(admin, cent, freq)
	local receivers = {}
	local seen = {}

	local function add(ply)
		if (IsValid(ply) and ply:IsPlayer() and !seen[ply]) then
			seen[ply] = true
			receivers[#receivers + 1] = ply
		end
	end

	add(admin)

	freq = tostring(freq or "")

	for _, ply in ipairs(player.GetAll()) do
		local character = ply:GetCharacter()

		if (character) then
			local theirFreq = tostring(character:GetData("frequency", "") or "")

			if (freq != "" and theirFreq == freq) then
				add(ply)
			end
		end

		if (IsValid(cent) and centRangeHear(cent, ply, 1)) then
			add(ply)
		end
	end

	return receivers
end

local function collectRangeReceivers(cent, mult, admin)
	local receivers = {}
	local seen = {}

	local function add(ply)
		if (IsValid(ply) and ply:IsPlayer() and !seen[ply]) then
			seen[ply] = true
			receivers[#receivers + 1] = ply
		end
	end

	-- Speaker always gets their own line (even without a character loaded).
	add(admin)

	for _, ply in ipairs(player.GetAll()) do
		if (ply != admin and centRangeHear(cent, ply, mult)) then
			add(ply)
		end
	end

	return receivers
end

--- Speak / act / radio as a CENT. Used by /cent* commands and possession chat redirect.
function rpg.RunCentChat(client, modeKey, text)
	if (CLIENT) then
		return
	end

	if (!IsValid(client) or !client:IsAdmin()) then
		return "Admin only."
	end

	text = string.Trim(tostring(text or ""))

	if (text == "") then
		return "Text required."
	end

	local cent = rpg.GetSpeakCent(client)

	if (!IsValid(cent)) then
		return "Aim at a CENT or Bind Speak first."
	end

	rpg.BindSpeakCent(client, cent)
	client:SetNWInt("ixCentChatEnt", cent:EntIndex())

	local meta = MODE_META[modeKey]

	if (!meta) then
		return "Unknown chat mode."
	end

	-- Match Helix IC/w/y auto-format for spoken CENT lines.
	if (ix.config.Get("chatAutoFormat") and (modeKey == "ic" or modeKey == "w" or modeKey == "y" or modeKey == "s")) then
		text = ix.chat.Format and ix.chat.Format(text) or text
	end

	local langUid = rpg.GetCentDefaultLanguage(cent)
	local langs = rpg.GetCentLanguages(cent)
	local speakerPct = (langUid and langs[langUid]) or 100
	-- Client resolves display names via GetDisplayNameFor — never ship a shared true name.
	local data = {
		centIndex = cent:EntIndex(),
		lang = langUid,
		speakerPct = speakerPct,
		itPrefix = meta.itPrefix,
		unrecognizedName = cent.GetUnrecognizedName and cent:GetUnrecognizedName() or nil
	}

	local receivers

	if (modeKey == "radio") then
		local character = client:GetCharacter()
		local freq = character and tostring(character:GetData("frequency", "100.0") or "100.0") or "100.0"
		local chan = character and tostring(character:GetData("channel", "1") or "1") or "1"

		data.freq = freq
		data.chan = chan
		receivers = collectRadioReceivers(client, cent, freq)
	else
		receivers = collectRangeReceivers(cent, meta.mult or 1, client)
	end

	if (!istable(receivers) or #receivers == 0) then
		return
	end

	-- Explicit receivers only — never fall through to Helix's default CanHear broadcast path.
	ix.chat.Send(client, meta.chat, text, false, receivers, data)
end

local function runCentChat(client, modeKey, text)
	return rpg.RunCentChat(client, modeKey, text)
end

-- While possessing a CENT, normal /say /me /it /w /y /scream /radio (and language chats) are the CENT.
hook.Add("PrePlayerMessageSend", "ixSf2ePossessCentChat", function(speaker, chatType, text, bAnonymous)
	if (!SERVER or !IsValid(speaker) or !rpg.IsPossessingCent or !rpg.IsPossessingCent(speaker)) then
		return
	end

	local modeKey = resolvePossessChatMode(chatType)

	-- Language `_unknown` twin: drop it (already handled / not a possess mode).
	if (modeKey == false) then
		return false
	end

	if (!modeKey) then
		return
	end

	local err = rpg.RunCentChat(speaker, modeKey, text)

	if (isstring(err) and err != "") then
		speaker:Notify(err)
	end

	return false
end)

local function addCentCommand(name, description, modeKey)
	ix.command.Add(name, {
		description = description,
		adminOnly = true,
		arguments = ix.type.text,
		OnRun = function(self, client, text)
			return runCentChat(client, modeKey, text)
		end
	})
end

addCentCommand("CentSay", "Speak IC as the aimed/bound CENT.", "ic")
addCentCommand("CentW", "Whisper as the aimed/bound CENT.", "w")
addCentCommand("CentY", "Yell as the aimed/bound CENT.", "y")
addCentCommand("CentS", "Scream as the aimed/bound CENT.", "s")
addCentCommand("CentMe", "Action as the aimed/bound CENT.", "me")
addCentCommand("CentIt", "Scene description from the aimed/bound CENT.", "it")
addCentCommand("CentRadio", "Radio as the aimed/bound CENT (uses your tuned frequency).", "radio")

ix.command.Add("CentBind", {
	description = "Bind speak-as target to the aimed CENT.",
	adminOnly = true,
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local cent = rpg.GetAimedCent(client)

		if (!IsValid(cent)) then
			rpg.BindSpeakCent(client, nil)
			return "Cleared CENT speak bind (no CENT aimed)."
		end

		rpg.BindSpeakCent(client, cent)

		return "Bound speak-as to " .. (cent:GetCentName() or "CENT")
	end
})
