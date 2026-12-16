
local PLUGIN = PLUGIN

PLUGIN.name = "Simple Nicknames"
PLUGIN.author = "alexgrist"
PLUGIN.description = "Allows players to nickname themselves and separates name/nickname recognition."
PLUGIN.license = [[
This is free and unencumbered software released into the public domain.

Anyone is free to copy, modify, publish, use, compile, sell, or
distribute this software, either in source code form or as a compiled
binary, for any purpose, commercial or non-commercial, and by any
means.

In jurisdictions that recognize copyright laws, the author or authors
of this software dedicate any and all copyright interest in the
software to the public domain. We make this dedication for the benefit
of the public at large and to the detriment of our heirs and
successors. We intend this dedication to be an overt act of
relinquishment in perpetuity of all present and future rights to this
software under copyright law.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.

For more information, please refer to <http://unlicense.org/>
]]

ix.lang.AddTable("english", {
	cmdSetNickname = "Set your nickname.",
	nicknameTooLong = "The nickname you chose is too long!",
	nicknameNowKnown = "You are now known as %s.",
	rgnNickLookingAt = "Allow the person you are looking at to recognize your nickname.",
	rgnNickWhisper = "Allow those in a whispering range to recognize your nickname.",
	rgnNickTalk = "Allow those in a talking range to recognize your nickname.",
	rgnNickYell = "Allow those in a yelling range to recognize your nickname."
})

-- Uppercase Z: lowercase z is Helix's stock demo flag.
PLUGIN.RECOGNITION_BYPASS_FLAG = "Z"

ix.flag.Add(PLUGIN.RECOGNITION_BYPASS_FLAG, "Disables recognition when given.")

local function ViewerBypassesRecognition(char)
	return char
		and char.HasFlags
		and char:HasFlags(PLUGIN.RECOGNITION_BYPASS_FLAG) == true
end

-- Strip every 'nickname' segment. Uses [^'] (not greedy '.*') so a quoted nick
-- can never swallow part of the real designation (e.g. trailing digits of L8510).
local function StripNicknameSegments(name)
	name = tostring(name or "")
	-- Repeat until stable: each pass removes one '...' chunk plus nearby spaces.
	local previous

	repeat
		previous = name
		name = string.gsub(name, "%s*'[^']*'%s*", " ")
	until (name == previous)

	return string.Trim(string.gsub(name, "%s+", " "))
end

local function ApplyNickname(realName, nickname)
	realName = StripNicknameSegments(realName)

	if (!isstring(nickname) or nickname == "" or nickname == "none") then
		return realName
	end

	-- Quotes inside the nick would break the '...' convention; drop them.
	nickname = string.gsub(nickname, "'", "")
	nickname = string.Trim(nickname)

	if (nickname == "") then
		return realName
	end

	return realName .. " '" .. nickname .. "'"
end

ix.command.Add("SetNickname", {
	description = "@cmdSetNickname",
	arguments = {
		bit.bor(ix.type.text, ix.type.optional)
	},
	OnRun = function(self, client, nickname)
		local character = client:GetCharacter()
		local name = character:GetName()

		if (isstring(nickname) and nickname != "" and nickname != "none") then
			if (nickname:len() > 24) then
				return "@nicknameTooLong"
			end

			name = ApplyNickname(name, nickname)
		else
			name = StripNicknameSegments(name)
		end

		character:SetName(name)
		return "@nicknameNowKnown", name
	end
})

--- Split "STCR-S2315 'Rook'" into real name and nickname parts.
function PLUGIN:SplitCharacterName(fullName)
	fullName = tostring(fullName or ""):Trim()

	local nick = string.match(fullName, "'([^']+)'")

	if (nick == "") then
		nick = nil
	end

	local realName = StripNicknameSegments(fullName)

	return realName, nick, fullName
end

local function ResolveCharacterID(id)
	if (!isnumber(id) and id.GetID) then
		id = id:GetID()
	end

	return id
end

--- mode: nil/"any" = Helix isGloballyRecognized
---       "name" = isGloballyRecognized or isGloballyRecognizedName
---       "nickname" = isGloballyRecognized or isGloballyRecognizedNickname
local function IsGloballyRecognizedCharacterID(id, mode)
	local other = ix.char.loaded[id]

	if (!other) then
		return false
	end

	local faction = ix.faction.indices[other:GetFaction()]

	if (!faction) then
		return false
	end

	-- Broad Helix flag covers both simple-nickname terms.
	if (faction.isGloballyRecognized) then
		return true
	end

	if (mode == "name" and faction.isGloballyRecognizedName) then
		return true
	end

	if (mode == "nickname" and faction.isGloballyRecognizedNickname) then
		return true
	end

	return false
end

local function HasRecognizedID(list, id)
	return list != "" and list:find("," .. id .. ",", 1, true) != nil
end

do
	local character = ix.meta.character

	if (SERVER) then
		function character:RecognizeNickname(id)
			id = ResolveCharacterID(id)

			local recognized = self:GetData("rgn_nick", "")

			if (HasRecognizedID(recognized, id)) then
				return false
			end

			self:SetData("rgn_nick", recognized .. "," .. id .. ",")

			return true
		end
	end

	function character:DoesRecognizeName(id)
		id = ResolveCharacterID(id)

		return hook.Run("IsCharacterNameRecognized", self, id)
	end

	function character:DoesRecognizeNickname(id)
		id = ResolveCharacterID(id)

		return hook.Run("IsCharacterNickRecognized", self, id)
	end
end

function PLUGIN:IsCharacterNameRecognized(char, id)
	id = ResolveCharacterID(id)

	if (char.id == id) then
		return true
	end

	if (ViewerBypassesRecognition(char)) then
		return true
	end

	if (IsGloballyRecognizedCharacterID(id, "name")) then
		return true
	end

	local recog = ix.plugin.Get("recognition")

	if (recog and isfunction(recog.IsCharacterRecognized)) then
		return recog:IsCharacterRecognized(char, id) == true
	end

	return HasRecognizedID(char:GetData("rgn", ""), id)
end

function PLUGIN:IsCharacterNickRecognized(char, id)
	id = ResolveCharacterID(id)

	if (char.id == id) then
		return true
	end

	if (ViewerBypassesRecognition(char)) then
		return true
	end

	if (IsGloballyRecognizedCharacterID(id, "nickname")) then
		return true
	end

	return HasRecognizedID(char:GetData("rgn_nick", ""), id)
end

-- Helix stock DoesRecognize (descriptions / scoreboard) — Z viewers see everyone.
-- Still do NOT treat nick recognition as Helix name recognition for players without Z.
function PLUGIN:IsCharacterRecognized(char, id)
	if (ViewerBypassesRecognition(char)) then
		return true
	end
end

function PLUGIN:IsGestaltCharacter(character)
	if (!character) then
		return false
	end

	if (character.GetFaction and character:GetFaction() == FACTION_GESTALT) then
		return true
	end

	local class = ix.class.GetClass(character.vars and character.vars.class)

	if (class and class.uniqueID == "gestalt_imperial") then
		return true
	end

	return false
end

function PLUGIN:GetGestaltUnrecognizedDisplay(chatType)
	local recog = ix.plugin.Get("recognition")

	if (chatType and recog and isfunction(recog.IsRecognizedChatType) and recog:IsRecognizedChatType(chatType)) then
		return "[" .. L"unknown" .. "]"
	end

	return L"unknown"
end

function PLUGIN:GetUnrecognizedChatDisplay(character, chatType)
	local description = character:GetDescription()

	if (description == "") then
		return "[" .. L"unknown" .. "]"
	end

	if (description:utf8len() > 40) then
		description = description:utf8sub(1, 37) .. "..."
	end

	return "[" .. description .. "]"
end

function PLUGIN:ShouldUseFullCharacterName(chatType, inTooltip)
	-- OOC channels never use recognition masking.
	if (chatType == "pm" or chatType == "ooc" or chatType == "looc") then
		return true
	end

	if (!chatType and !ix.config.Get("scoreboardRecognition", false) and !inTooltip) then
		return true
	end
end

function PLUGIN:ShouldUseReplikaClassDisplay(chatType, inTooltip)
	if (inTooltip) then
		return true
	end

	if (!chatType and ix.config.Get("scoreboardRecognition", false)) then
		return true
	end
end

function PLUGIN:IsRecognizedChatType(chatType)
	local recog = ix.plugin.Get("recognition")

	if (chatType and recog and isfunction(recog.IsRecognizedChatType)) then
		return recog:IsRecognizedChatType(chatType) == true
	end
end

function PLUGIN:GetReplikaClassDisplayName(character)
	local replikaPlugin = ix.plugin.Get("kanade_replika_naming_system")

	if (replikaPlugin and isfunction(replikaPlugin.GetReplikaClassDisplayName)) then
		return replikaPlugin:GetReplikaClassDisplayName(character)
	end
end

function PLUGIN:GetFullCharacterName(client)
	local character = IsValid(client) and client:GetCharacter()

	if (character) then
		return character:GetName()
	end

	return IsValid(client) and client:SteamName() or "Console"
end

local function GetRecognitionTargets(client, level)
	local targets = {}

	if (level < 1) then
		local entity = client:GetEyeTraceNoCursor().Entity

		if (IsValid(entity) and entity:IsPlayer() and entity:GetCharacter()
		and ix.chat.classes.ic:CanHear(client, entity)) then
			targets[1] = entity
		end
	else
		local class = "w"

		if (level == 2) then
			class = "ic"
		elseif (level == 3) then
			class = "y"
		end

		class = ix.chat.classes[class]

		for _, v in player.Iterator() do
			if (client != v and v:GetCharacter() and class:CanHear(client, v)) then
				targets[#targets + 1] = v
			end
		end
	end

	return targets
end

if (SERVER) then
	util.AddNetworkString("ixRecognizeNick")
	util.AddNetworkString("ixRecognizeMenuExtended")

	function PLUGIN:ShowSpare1(client)
		if (client:GetCharacter()) then
			net.Start("ixRecognizeMenuExtended")
			net.Send(client)

			-- Stop Helix stock recognition ShowSpare1 (name-only menu).
			return true
		end
	end

	net.Receive("ixRecognizeNick", function(length, client)
		local level = net.ReadUInt(2)

		if (!isnumber(level)) then
			return
		end

		local character = client:GetCharacter()

		if (!character) then
			return
		end

		local targets = GetRecognitionTargets(client, level)

		if (#targets == 0) then
			return
		end

		local id = character:GetID()
		local count = 0

		for _, v in ipairs(targets) do
			local targetChar = v:GetCharacter()

			if (targetChar and targetChar.RecognizeNickname and targetChar:RecognizeNickname(id)) then
				count = count + 1
			end
		end

		if (count > 0) then
			net.Start("ixRecognizeDone")
			net.Send(client)

			hook.Run("CharacterRecognized", client, id)
		end
	end)
end

local function TakeOverRecognizeMenu()
	if (!SERVER) then
		return
	end

	local recog = ix.plugin.Get("recognition")

	if (!recog or !isfunction(PLUGIN.ShowSpare1)) then
		return
	end

	HOOKS_CACHE.ShowSpare1 = HOOKS_CACHE.ShowSpare1 or {}
	HOOKS_CACHE.ShowSpare1[recog] = nil
	HOOKS_CACHE.ShowSpare1[PLUGIN] = PLUGIN.ShowSpare1
end

hook.Add("InitializedPlugins", "SimpleNicknames_RecognitionShowSpare1", TakeOverRecognizeMenu)
timer.Simple(0, TakeOverRecognizeMenu)
timer.Simple(1, TakeOverRecognizeMenu)

if (CLIENT) then
	function PLUGIN:PopulateImportantCharacterInfo(client, character, container)
		self.inTooltip = true
	end

	-- PM display (faction-colored names) lives in 1frameworkedits so it can run
	-- after this plugin loads. We only supply GetFullCharacterName for that.

	local function ApplyRecognitionOverrides()
		local recog = ix.plugin.Get("recognition")

		if (!recog or !isfunction(recog.GetCharacterName)) then
			return
		end

		if (!recog._simpleNicknamesBaseGetCharacterName) then
			recog._simpleNicknamesBaseGetCharacterName = recog.GetCharacterName
		end

		local baseGetCharacterName = recog._simpleNicknamesBaseGetCharacterName
		local baseGetCharacterDescription = recog.GetCharacterDescription

		function recog:GetCharacterName(client, chatType)
			if (client and client != LocalPlayer()) then
				local character = client:GetCharacter()
				local ourCharacter = LocalPlayer():GetCharacter()
				local inTooltip = PLUGIN.inTooltip

				PLUGIN.inTooltip = false

				if (ourCharacter and character) then
					if (PLUGIN:ShouldUseFullCharacterName(chatType, inTooltip)) then
						return character:GetName()
					end

					local playerRecognized = hook.Run("IsPlayerRecognized", client) == true
					local knowsName = playerRecognized or ourCharacter:DoesRecognizeName(character) == true
					local knowsNick = playerRecognized or ourCharacter:DoesRecognizeNickname(character) == true

					if (!knowsName and !knowsNick) then
						if (PLUGIN:IsRecognizedChatType(chatType)) then
							return PLUGIN:GetUnrecognizedChatDisplay(character, chatType)
						end

						if (PLUGIN:IsGestaltCharacter(character)) then
							return PLUGIN:GetGestaltUnrecognizedDisplay(chatType)
						end

						if (PLUGIN:ShouldUseReplikaClassDisplay(chatType, inTooltip)) then
							return PLUGIN:GetReplikaClassDisplayName(character) or L"unknown"
						end

						return baseGetCharacterName(self, client, chatType)
					end

					local realName, nick, fullName = PLUGIN:SplitCharacterName(character:GetName())

					if (knowsName and knowsNick) then
						return fullName ~= "" and fullName or realName
					elseif (knowsName) then
						return realName ~= "" and realName or fullName
					elseif (knowsNick) then
						return (nick and nick != "") and nick or (realName ~= "" and realName or L"unknown")
					end
				end
			end

			return baseGetCharacterName(self, client, chatType)
		end

		function recog:GetCharacterDescription(client)
			local ourCharacter = LocalPlayer() and LocalPlayer():GetCharacter() or nil

			if (client:GetCharacter() and client != LocalPlayer() and ourCharacter and
				!ourCharacter:DoesRecognizeName(client:GetCharacter()) and
				!hook.Run("IsPlayerRecognized", client)) then
				return L"noRecog"
			end
		end

		HOOKS_CACHE.GetCharacterName = HOOKS_CACHE.GetCharacterName or {}
		HOOKS_CACHE.GetCharacterName[recog] = recog.GetCharacterName

		if (isfunction(baseGetCharacterDescription)) then
			HOOKS_CACHE.GetCharacterDescription = HOOKS_CACHE.GetCharacterDescription or {}
			HOOKS_CACHE.GetCharacterDescription[recog] = recog.GetCharacterDescription
		end
	end

	hook.Add("InitializedPlugins", "SimpleNicknames_RecognitionOverrides", ApplyRecognitionOverrides, -100)

	timer.Simple(0, function()
		ApplyRecognitionOverrides()
	end)

	local function SendNameRecognition(level)
		net.Start("ixRecognize")
			net.WriteUInt(level, 2)
		net.SendToServer()
	end

	local function SendNicknameRecognition(level)
		net.Start("ixRecognizeNick")
			net.WriteUInt(level, 2)
		net.SendToServer()
	end

	net.Receive("ixRecognizeMenuExtended", function()
		local menu = DermaMenu()

		menu:AddOption(L"rgnLookingAt", function()
			SendNameRecognition(0)
		end)
		menu:AddOption(L"rgnWhisper", function()
			SendNameRecognition(1)
		end)
		menu:AddOption(L"rgnTalk", function()
			SendNameRecognition(2)
		end)
		menu:AddOption(L"rgnYell", function()
			SendNameRecognition(3)
		end)

		menu:AddSpacer()

		menu:AddOption(L"rgnNickLookingAt", function()
			SendNicknameRecognition(0)
		end)
		menu:AddOption(L"rgnNickWhisper", function()
			SendNicknameRecognition(1)
		end)
		menu:AddOption(L"rgnNickTalk", function()
			SendNicknameRecognition(2)
		end)
		menu:AddOption(L"rgnNickYell", function()
			SendNicknameRecognition(3)
		end)

		menu:Open()
		menu:MakePopup()
		menu:Center()
	end)
end
