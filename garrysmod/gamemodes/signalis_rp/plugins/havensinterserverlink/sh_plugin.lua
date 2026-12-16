local PLUGIN = PLUGIN

PLUGIN.name = "Haven Inter-Server Link"
PLUGIN.author = "Haven"
PLUGIN.description = "Relays OOC, /globalevent, super-radio, PMs, telepathy, Itemforge library resync, and connect/disconnect between BSIG game nodes through SERV-C."

-- Brighter than Helix /Event Color(255, 150, 0).
PLUGIN.SUPER_EVENT_COLOR = Color(255, 200, 40)
PLUGIN.CONNECT_TAG_COLOR = Color(255, 40, 40)
PLUGIN.MAX_TEXT_LENGTH = 2048

ix.config.Add("islServerTag", "", "This node's tag (BSIG-N1, BSIG-N2, BSIG-DEV, …). Must be unique per game server.", function()
	if (SERVER) then
		hook.Run("ISLConfigChanged")
	end
end, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerOOC", true, "Enable inter-server OOC chat?", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerEvents", true, "Enable inter-server /globalevent messages?", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islIncludeDevMesh", true, "Show OOC, super-events, super-radio, PMs, telepathy, and connect/disconnect from the opposite mesh (live vs BSIG-DEV). Leave on to watch live RP from DEV.", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerRadio", true, "Enable inter-server super radio (ITEM.superRadio / ix_superradio stations)?", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerPM", true, "Enable inter-server /pm and /reply when the target is not on this node?", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerConnect", true, "Relay Helix connect/disconnect chat to other linked nodes?", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerTelepathy", true, "Enable inter-server directed telepathy (/tpm variants only) for bioresonance higher than Pianist, or Telepathic Broadcast T5. Pianists also need T5. Area /t /tbr /tit stay local.", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islInterServerItemForge", true, "When a mysqloo node saves Itemforge library data to the shared DB, notify other mysqloo nodes over ISL so they reload ix_itemforge_kv. Always refused on sqlite/sv.db.", nil, {
	category = "Inter-Server Link"
})

ix.util.Include("sv_plugin.lua")
ix.util.Include("sh_commands.lua")
ix.util.Include("sh_scoreboard.lua")
ix.util.Include("sh_locationkey.lua")
ix.util.Include("sv_travel.lua")

local function NormalizeTag(tag)
	if (!isstring(tag)) then
		return ""
	end

	tag = string.Trim(tag):upper()
	tag = tag:gsub("[^A-Z0-9_%-]", "")

	if (#tag > 32) then
		tag = tag:sub(1, 32)
	end

	return tag
end

local function IsDevTag(tag)
	tag = NormalizeTag(tag)

	return tag != "" and tag:find("-DEV", 1, true) != nil
end

function PLUGIN:NormalizeTag(tag)
	return NormalizeTag(tag)
end

function PLUGIN:GetLocalTag()
	return NormalizeTag(ix.config.Get("islServerTag", ""))
end

-- Recipients decide visibility. Hub still delivers; this only filters what this node shows.
function PLUGIN:ShouldAcceptRemoteTag(sourceTag)
	sourceTag = NormalizeTag(sourceTag)

	local localTag = self:GetLocalTag()

	if (sourceTag == "" or localTag == "" or sourceTag == localTag) then
		return false
	end

	if (IsDevTag(sourceTag) == IsDevTag(localTag)) then
		return true
	end

	return ix.config.Get("islIncludeDevMesh", true)
end

-- Travel clear-check / handoff may be same-tag (armed debug self-loop). Chat/presence still use ShouldAcceptRemoteTag.
function PLUGIN:ShouldAcceptTravelSourceTag(sourceTag)
	sourceTag = NormalizeTag(sourceTag)
	local localTag = self:GetLocalTag()

	if (sourceTag == "" or localTag == "") then
		return false
	end

	if (sourceTag == localTag) then
		return true
	end

	return self:ShouldAcceptRemoteTag(sourceTag)
end

function PLUGIN:TruncateText(text)
	text = tostring(text or "")
	text = string.Trim(text)
	text = string.gsub(text, "%s+", " ")

	local maxLength = self.MAX_TEXT_LENGTH

	if (text:utf8len() > maxLength) then
		text = text:utf8sub(1, maxLength)
	end

	return text
end

function PLUGIN:GetCharacterFactionUniqueID(character)
	if (!character or !character.GetFaction) then
		return ""
	end

	local faction = ix.faction.Get(character:GetFaction())

	if (istable(faction) and isstring(faction.uniqueID) and faction.uniqueID != "") then
		return faction.uniqueID
	end

	return ""
end

function PLUGIN:GetPlayerFactionUniqueID(client)
	if (!IsValid(client) or !client.GetCharacter) then
		return ""
	end

	return self:GetCharacterFactionUniqueID(client:GetCharacter())
end

-- Recipient node resolves color from its own faction table so TEAM indexes do not have to match.
function PLUGIN:GetFactionColor(uniqueID, fallback)
	fallback = fallback or color_white

	if (!isstring(uniqueID) or uniqueID == "") then
		return fallback
	end

	local faction = ix.faction.Get(uniqueID)

	if (!istable(faction)) then
		local index = ix.faction.GetIndex(uniqueID)

		if (index) then
			faction = ix.faction.Get(index)
		end
	end

	if (istable(faction)) then
		if (IsColor(faction.color)) then
			return faction.color
		end

		if (faction.index) then
			return team.GetColor(faction.index) or fallback
		end
	end

	return fallback
end

-- Immediate parent plus ancestors. ULX first, then CAMI (Helix / other admin mods).
function PLUGIN:GetULXInheritChain(usergroup)
	local chain = {}
	local seen = {}
	local current = string.Trim(tostring(usergroup or ""))

	while (current != "" and !seen[string.lower(current)]) do
		seen[string.lower(current)] = true
		chain[#chain + 1] = current

		local parent = ""

		if (ULib and ULib.ucl) then
			if (isfunction(ULib.ucl.groupInheritsFrom)) then
				parent = tostring(ULib.ucl.groupInheritsFrom(current) or "")
			elseif (ULib.ucl.groups and ULib.ucl.groups[current]) then
				local group = ULib.ucl.groups[current]
				parent = tostring(group.inherit_from or group.inheritFrom or "")
			end
		end

		if (parent == "" and CAMI and CAMI.GetUsergroup) then
			local group = CAMI.GetUsergroup(current)

			if (group) then
				parent = tostring(group.Inherits or group.inherits or "")
			end
		end

		current = string.Trim(parent)
	end

	return chain
end

function PLUGIN:GetSpeakerRankPayload(speaker)
	local usergroup = ""

	if (IsValid(speaker) and speaker.GetUserGroup) then
		usergroup = tostring(speaker:GetUserGroup() or "")
	end

	local chain = self:GetULXInheritChain(usergroup)

	return usergroup, chain[2] or "", table.concat(chain, ",")
end

function PLUGIN:CollectRankGroups(data)
	local groups = {}
	local seen = {}

	local function add(value)
		if (!isstring(value) or value == "") then
			return
		end

		for part in string.gmatch(value, "[^,]+") do
			local name = string.lower(string.Trim(part))

			if (name != "" and !seen[name]) then
				seen[name] = true
				groups[#groups + 1] = name
			end
		end
	end

	add(data.usergroup)
	add(data.inheritFrom)
	add(data.inheritChain)

	for _, inherited in ipairs(self:GetULXInheritChain(data.usergroup)) do
		add(inherited)
	end

	return groups
end

-- Schema exact-group icons first (same list as local OOC). Do not use inherit here:
-- root inherits superadmin, which would wrongly become a shield.
function PLUGIN:GetOOCIconPath(data)
	data = data or {}

	if (Schema.GetOOCRankIcon) then
		local schemaIcon = Schema:GetOOCRankIcon(data.usergroup)

		if (schemaIcon) then
			return schemaIcon
		end
	end

	local groups = self:CollectRankGroups(data)

	local function has(name)
		for i = 1, #groups do
			if (groups[i] == name) then
				return true
			end
		end

		return false
	end

	if (has("root") or has("superadmin") or has("senior staff") or tobool(data.isSuperAdmin)) then
		return "icon16/babylon/penrose_pink.png"
	elseif (has("admin") or has("gamemaster") or has("moderator") or tobool(data.isAdmin)) then
		return "icon16/babylon/penrose_red.png"
	elseif (has("operator")) then
		return "icon16/babylon/penrose_orange.png"
	elseif (has("vip") or has("donator") or has("donor")) then
		return "icon16/babylon/player.png"
	end

	if (Schema.oocRankIcons and Schema.oocRankIcons["user"]) then
		return Schema.oocRankIcons["user"]
	end

	return "icon16/babylon/player.png"
end

function PLUGIN:GetOOCIcon(data)
	return Material(self:GetOOCIconPath(data))
end

local function RegisterChatClasses()
	ix.chat.Register("isl_ooc", {
		CanSay = function(self, speaker)
			return !IsValid(speaker)
		end,
		CanHear = function()
			return true
		end,
		deadCanChat = true,
		bNoIndicator = true,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}

			if (!ix.config.Get("allowGlobalOOC")) then
				return
			end

			if (!ix.config.Get("islInterServerOOC", true)) then
				return
			end

			local tag = isstring(data.tag) and data.tag or "REMOTE"
			local charName = isstring(data.charName) and data.charName or "Unknown"
			local steamName = isstring(data.steamName) and data.steamName or charName
			local plyText = charName

			if (steamName != charName and ix.option.Get("showOOCNicknames", false)) then
				plyText = charName .. " (" .. steamName .. ")"
			end

			local fallback = Color(
				tonumber(data.colorR) or 255,
				tonumber(data.colorG) or 255,
				tonumber(data.colorB) or 255
			)
			local nameColor = PLUGIN:GetFactionColor(data.faction, fallback)
			local icon = PLUGIN:GetOOCIcon(data)

			chat.AddText(icon, Color(255, 50, 50), "[OOC " .. tag .. "] ", nameColor, plyText, color_white, ": " .. text)
		end
	})

	ix.chat.Register("isl_se", {
		CanSay = function(self, speaker)
			return !IsValid(speaker)
		end,
		CanHear = function()
			return true
		end,
		deadCanChat = true,
		bNoIndicator = true,
		OnChatAdd = function(self, speaker, text)
			if (!ix.config.Get("islInterServerEvents", true)) then
				return
			end

			chat.AddText(PLUGIN.SUPER_EVENT_COLOR, "[SE] " .. text)
		end
	})

	ix.chat.Register("isl_connect", {
		CanSay = function(self, speaker)
			return !IsValid(speaker)
		end,
		CanHear = function()
			return true
		end,
		deadCanChat = true,
		bNoIndicator = true,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}

			if (!ix.config.Get("islInterServerConnect", true)) then
				return
			end

			local tag = isstring(data.tag) and data.tag or "REMOTE"
			local icon = ix.util.GetMaterial("icon16/user_add.png")

			chat.AddText(
				icon,
				PLUGIN.CONNECT_TAG_COLOR, "[" .. tag .. "] ",
				Color(150, 150, 200), L("playerConnected", text)
			)
		end
	})

	ix.chat.Register("isl_disconnect", {
		CanSay = function(self, speaker)
			return !IsValid(speaker)
		end,
		CanHear = function()
			return true
		end,
		deadCanChat = true,
		bNoIndicator = true,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}

			if (!ix.config.Get("islInterServerConnect", true)) then
				return
			end

			local tag = isstring(data.tag) and data.tag or "REMOTE"
			local icon = ix.util.GetMaterial("icon16/user_delete.png")

			chat.AddText(
				icon,
				PLUGIN.CONNECT_TAG_COLOR, "[" .. tag .. "] ",
				Color(200, 150, 200), L("playerDisconnected", text)
			)
		end
	})

	ix.chat.Register("isl_telepathy", {
		CanSay = function(self, speaker)
			return !IsValid(speaker)
		end,
		CanHear = function()
			return true
		end,
		deadCanChat = true,
		bNoIndicator = true,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}

			if (!ix.config.Get("islInterServerTelepathy", true)) then
				return
			end

			local tele = ix.plugin.Get("havenstelepathy")

			if (!tele or !tele.GetTelepathyPrint) then
				return
			end

			local color, line = tele:GetTelepathyPrint(data.chatType or "t", text, data)

			chat.AddText(color, line)
		end
	})
end

hook.Add("InitializedChatClasses", "ixISLChatClasses", RegisterChatClasses)

if (ix.chat.classes and ix.chat.classes.ooc) then
	RegisterChatClasses()
end