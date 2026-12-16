PLUGIN.name = "Framework Edits"
PLUGIN.author = "Astral"
PLUGIN.version = "1.1"
PLUGIN.description = "Adds support for sitting down."

-- Helix entity-menu ranges (defaults were open/interact 96, linger 256).
-- Open is slightly longer than stock; interact/linger use 2x open for padding.
ix.frameworkEdits = ix.frameworkEdits or {}
ix.frameworkEdits.ENTITY_MENU_OPEN_RANGE = 128
ix.frameworkEdits.ENTITY_MENU_INTERACT_RANGE = 256 -- also Helix menu linger distance

-- PM: faction colors on names, stock green for the rest.
-- PMs are OOC — always show real character names (never recognition / "?").
-- This plugin loads before simple_nicknames, so we re-apply after plugins init.
local function ApplyPmFactionNameColors()
	if (!CLIENT) then
		return
	end

	local pmClass = ix.chat.classes and ix.chat.classes.pm

	if (!pmClass) then
		ix.chat.Register("pm", {
			format = "[PM] %s -> %s: %s",
			color = Color(125, 150, 75, 255),
			deadCanChat = true,
			OnChatAdd = function() end
		})
		pmClass = ix.chat.classes.pm
	end

	local green = Color(125, 150, 75, 255)
	pmClass.color = green
	pmClass.format = "[PM] %s -> %s: %s"
	pmClass.deadCanChat = true

	function pmClass:OnChatAdd(speaker, text, bAnonymous, data)
		data = data or {}

		-- Character:GetName / SteamName only — never Player:GetName (recognition wraps it).
		-- Remote ISL PMs pass names in data because the other person is not an entity here.
		local function resolveName(ply, fallback)
			if (IsValid(ply)) then
				local character = ply:GetCharacter()

				if (character) then
					return character:GetName()
				end

				return ply:SteamName()
			end

			if (isstring(fallback) and fallback != "") then
				return fallback
			end

			return "Unknown"
		end

		local function resolveColor(ply, faction, r, g, b)
			if (IsValid(ply)) then
				return team.GetColor(ply:Team())
			end

			local fallback = Color(tonumber(r) or green.r, tonumber(g) or green.g, tonumber(b) or green.b)
			local isl = ix.plugin.Get("havensinterserverlink")

			if (isl and isl.GetFactionColor) then
				return isl:GetFactionColor(faction, fallback)
			end

			return fallback
		end

		local targetEnt = data.target
		local speakerColor = resolveColor(speaker, data.faction, data.colorR, data.colorG, data.colorB)
		local targetColor = resolveColor(targetEnt, data.targetFaction, data.targetColorR, data.targetColorG, data.targetColorB)

		chat.AddText(
			green, "[PM] ",
			speakerColor, resolveName(speaker, data.charName),
			green, " -> ",
			targetColor, resolveName(targetEnt, data.targetName),
			green, ": ",
			green, text
		)

		if (IsValid(LocalPlayer()) and LocalPlayer() != speaker) then
			surface.PlaySound("hl1/fvox/bell.wav")
		end
	end
end

if (CLIENT) then
	hook.Add("InitializedPlugins", "ixFrameworkEditsPmFactionColors", function()
		ApplyPmFactionNameColors()
		timer.Simple(0, ApplyPmFactionNameColors)
	end)

	hook.Add("InitializedChatClasses", "ixFrameworkEditsPmFactionColors", ApplyPmFactionNameColors)
end

-- Helix /Reply is silent when ixLastPM is missing, and /PM only stamps the receiver.
-- Treat last-PM as the conversation partner (both sides) and notify on failure.
-- Target lookup is local first (same as Helix FindPlayer). If they are not on this
-- node, havensinterserverlink asks SERV-C to query the other game servers.
do
	local function RememberLocalPM(client, target)
		target.ixLastPM = client
		client.ixLastPM = target
		client.ixLastPMRemote = nil
		target.ixLastPMRemote = nil
	end

	local function SendLocalPM(client, target, message)
		local voiceMail = target:GetData("vm")

		if (voiceMail and voiceMail:find("%S")) then
			return target:GetName() .. ": " .. voiceMail
		end

		if ((client.ixNextPM or 0) >= CurTime()) then
			return
		end

		ix.chat.Send(client, "pm", message, false, {client, target}, {target = target})
		client.ixNextPM = CurTime() + 0.5
		RememberLocalPM(client, target)
	end

	local function TryRemotePM(client, identifier, message)
		local isl = ix.plugin.Get("havensinterserverlink")

		if (isl and isl.SendRemotePM and ix.config.Get("islInterServerPM", true)) then
			return isl:SendRemotePM(client, identifier, message)
		end

		return "@plyNoExist"
	end

	local function ResolvePMTarget(identifier)
		if (IsValid(identifier)) then
			return identifier
		end

		if (isstring(identifier) and identifier != "") then
			return ix.util.FindPlayer(identifier)
		end
	end

	local function PatchPmReplyCommands()
		local pm = ix.command.list["pm"]
		local reply = ix.command.list["reply"]

		if (pm) then
			-- String so OnRun still runs when the target is on another node.
			pm.arguments = {ix.type.string, ix.type.text}
			pm.OnRun = function(self, client, identifier, message)
				local target = ResolvePMTarget(identifier)

				if (IsValid(target)) then
					return SendLocalPM(client, target, message)
				end

				identifier = isstring(identifier) and string.Trim(identifier) or ""

				if (identifier == "") then
					return "@plyNoExist"
				end

				return TryRemotePM(client, identifier, message)
			end

			pm._ixFrameworkEditsPmPatched = true
		end

		if (reply) then
			reply.OnRun = function(self, client, message)
				message = isstring(message) and string.Trim(message) or ""

				if (message == "") then
					return "Reply message cannot be empty."
				end

				local target = client.ixLastPM

				-- They may have moved onto this node since the last remote PM.
				if (!IsValid(target) and istable(client.ixLastPMRemote) and client.ixLastPMRemote.steamid64) then
					target = player.GetBySteamID64(tostring(client.ixLastPMRemote.steamid64))

					if (IsValid(target)) then
						RememberLocalPM(client, target)
					end
				end

				if (IsValid(target)) then
					return SendLocalPM(client, target, message)
				end

				if (istable(client.ixLastPMRemote) and client.ixLastPMRemote.steamid64) then
					return TryRemotePM(client, tostring(client.ixLastPMRemote.steamid64), message)
				end

				return "You have no one to reply to."
			end

			reply._ixFrameworkEditsReplyPatched = true
		end
	end

	hook.Add("InitializedPlugins", "ixFrameworkEditsPmReplyFix", PatchPmReplyCommands)
	timer.Simple(0, PatchPmReplyCommands)
end

if (SERVER) then
	--- Nested bags often have no character_id owner. Resolve every player who should see
	--- this inventory: formal owner, current receivers, or anyone carrying the bag item.
	local function havenPlayersForInventory(inventory)
		local found = {}

		local function add(ply)
			if (IsValid(ply) and ply:IsPlayer() and ply:GetCharacter()) then
				found[ply] = true
			end
		end

		if (!istable(inventory)) then
			return found
		end

		if (inventory.GetOwner) then
			add(inventory:GetOwner())
		end

		if (inventory.GetReceivers) then
			for _, ply in ipairs(inventory:GetReceivers() or {}) do
				add(ply)
			end
		end

		local invID = inventory.GetID and inventory:GetID()

		if (isnumber(invID) and invID > 0) then
			for _, ply in ipairs(player.GetAll()) do
				local char = ply:GetCharacter()
				local main = char and char.GetInventory and char:GetInventory()

				if (!main) then
					continue
				end

				if (main.GetID and main:GetID() == invID) then
					add(ply)
					continue
				end

				if (!main.GetItems) then
					continue
				end

				for _, bagItem in pairs(main:GetItems(true) or {}) do
					local nestedID = tonumber(bagItem.GetData and bagItem:GetData("id", nil) or nil)

					if (nestedID == invID) then
						add(ply)
						break
					end
				end
			end
		end

		return found
	end

	ix.haven = ix.haven or {}
	ix.haven.PlayersForInventory = havenPlayersForInventory

	-- Pickup replication is Inventory:Add -> SendSlot, same as the old Helix that
	-- always showed the item. A follow-up full Sync builds a new client inventory
	-- object and the open panel keeps the previous one, so only items that get
	-- their own Sync (bags) stay visible.

	local function ApplyEntityMenuInteractRange()
		local gm = gmod.GetGamemode() or GAMEMODE

		if (!gm) then
			return
		end

		local rangeSqr = ix.frameworkEdits.ENTITY_MENU_INTERACT_RANGE
			* ix.frameworkEdits.ENTITY_MENU_INTERACT_RANGE

		-- Override gamemode only (not a PLUGIN hook that returns true).
		-- Other plugins like charsearch still run first via hook.Run and can deny.
		function gm:CanPlayerInteractEntity(client, entity, option, data)
			if (!IsValid(client) or !IsValid(entity)) then
				return false
			end

			return entity:GetPos():DistToSqr(client:GetPos()) <= rangeSqr
		end
	end

	hook.Add("PostGamemodeLoaded", "ixFrameworkEditsEntityMenuInteractRange", ApplyEntityMenuInteractRange)
	timer.Simple(0, ApplyEntityMenuInteractRange)

	-- Helix ExtractArgs strips surrounding quotes from tokens. Chat prefixes (/me, /y, …)
	-- never hit that path, but commands with ix.type.text (/pm, /pit, telepathy, …) do —
	-- so RP quotes vanish. Rebuild the text arg from the raw remainder instead.
	do
		local function GetTextArgumentIndex(command)
			if (!command or !istable(command.arguments)) then
				return nil
			end

			for i = 1, #command.arguments do
				local argType = command.arguments[i]
				local bOptional = bit.band(argType, ix.type.optional) == ix.type.optional

				argType = bOptional and bit.bxor(argType, ix.type.optional) or argType

				if (argType == ix.type.text) then
					return i
				end
			end
		end

		-- Same walk as ix.command.ExtractArgs, but returns the unparsed tail for the text arg.
		local function GetRawTextArgument(text, startArgument)
			if (!isstring(text) or text == "") then
				return ""
			end

			if (!startArgument or startArgument <= 1) then
				return text
			end

			local skip = 0
			local finished = 0
			local curString = ""

			for i = 1, text:utf8len() do
				if (i <= skip) then continue end

				local c = text:utf8sub(i, i)

				if (c == "\"") then
					local match = text:utf8sub(i):match("%b\"\"")

					if (match) then
						curString = ""
						skip = i + match:utf8len()
						finished = finished + 1

						if (finished == startArgument - 1) then
							return text:utf8sub(skip + 1)
						end
					else
						curString = curString .. c
					end
				elseif (c == " " and curString != "") then
					finished = finished + 1

					if (finished == startArgument - 1) then
						return text:utf8sub(i + 1)
					end

					curString = ""
				else
					if (c == " " and curString == "") then
						continue
					end

					curString = curString .. c
				end
			end

			return ""
		end

		local function PreserveTextQuotes(commandName, arguments, rawRemainder)
			local command = ix.command.list[tostring(commandName):lower()]
			local textIndex = GetTextArgumentIndex(command)

			if (!textIndex or !istable(arguments)) then
				return
			end

			local rawText = GetRawTextArgument(rawRemainder, textIndex)

			for i = #arguments, textIndex, -1 do
				arguments[i] = nil
			end

			arguments[textIndex] = rawText
		end

		local oldParse = ix.command.Parse

		function ix.command.Parse(client, text, realCommand, arguments)
			if (!arguments and isstring(text) and (realCommand or text:utf8sub(1, 1) == "/")) then
				local match = realCommand or text:utf8lower():match("/([_%w]+)")

				if (!match) then
					local post = string.Explode(" ", text)
					local len = string.len(post[1] or "")

					match = post[1] and post[1]:utf8sub(2, len) or nil
				end

				if (match) then
					match = match:utf8lower()

					if (ix.command.list[match]) then
						local remainder = text:utf8sub(match:utf8len() + 3)

						arguments = ix.command.ExtractArgs(remainder)
						PreserveTextQuotes(match, arguments, remainder)

						return oldParse(client, text, match, arguments)
					end
				end
			end

			return oldParse(client, text, realCommand, arguments)
		end
	end

	-- Scoreboard admin actions (health / armor / description / whitelist).
	do
		util.AddNetworkString("ixFrameworkEditsSetHealth")
		util.AddNetworkString("ixFrameworkEditsSetArmor")
		util.AddNetworkString("ixFrameworkEditsEditDescription")
		util.AddNetworkString("ixFrameworkEditsBodygroupView")
		util.AddNetworkString("ixFrameworkEditsChangeModel")
		util.AddNetworkString("ixFrameworkEditsChangeName")
		util.AddNetworkString("ixFrameworkEditsChangeNickname")
		util.AddNetworkString("ixFrameworkEditsFlagsOpen")
		util.AddNetworkString("ixFrameworkEditsFlagsData")
		util.AddNetworkString("ixFrameworkEditsFlagsApply")
		util.AddNetworkString("ixFrameworkEditsWhitelistOptions")
		util.AddNetworkString("ixFrameworkEditsWhitelistOptionsData")
		util.AddNetworkString("ixFrameworkEditsWhitelistApply")

		local function HasAdminContext(client)
			return IsValid(client) and CAMI.PlayerHasAccess(client, "Helix - Admin Context Options", nil)
		end

		local function HasFactionWhitelistAccess(client)
			return IsValid(client) and CAMI.PlayerHasAccess(client, "Helix - Manage Character Whitelist", nil)
		end

		local function HasClassWhitelistAccess(client)
			return IsValid(client) and CAMI.PlayerHasAccess(client, "Helix - Manage Class Whitelist", nil)
		end

		-- isDefault / availableByDefault act as forced access (Signalis "force whitelist").
		local function FactionNeedsWhitelist(data)
			return data and !data.isDefault and !data.availableByDefault
		end

		local function ClassNeedsWhitelist(data)
			return data and !data.isDefault and !data.availableByDefault
		end

		net.Receive("ixFrameworkEditsSetHealth", function(_, client)
			if (!HasAdminContext(client)) then return end

			local target = net.ReadEntity()
			local health = net.ReadUInt(16)

			if (!IsValid(target) or !target:IsPlayer()) then return end

			health = math.Clamp(health, 0, 10000)
			target:SetHealth(health)

			if (target:Health() == 0) then
				target:Kill()
			end
		end)

		net.Receive("ixFrameworkEditsSetArmor", function(_, client)
			if (!HasAdminContext(client)) then return end

			local target = net.ReadEntity()
			local armor = net.ReadUInt(16)

			if (!IsValid(target) or !target:IsPlayer()) then return end

			armor = math.Clamp(armor, 0, 10000)
			target:SetArmor(armor)
		end)

		net.Receive("ixFrameworkEditsEditDescription", function(_, client)
			if (!HasAdminContext(client)) then return end

			local target = net.ReadEntity()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			local character = target:GetCharacter()

			if (!character) then return end

			client:RequestString("Set the character's description.", "New Description", function(text)
				if (IsValid(target) and target:GetCharacter()) then
					target:GetCharacter():SetDescription(text)
				end
			end, character:GetDescription())
		end)

		net.Receive("ixFrameworkEditsChangeModel", function(_, client)
			if (!IsValid(client) or !ix.command.HasAccess(client, "CharSetModel")) then
				return
			end

			local target = net.ReadEntity()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			local character = target:GetCharacter()

			if (!character) then return end

			client:RequestString("Change Playermodel", "Model path", function(model)
				if (!IsValid(target) or !target:GetCharacter() or !model or model == "") then
					return
				end

				ix.command.Run(client, "CharSetModel", {target:GetName(), model})
			end, target:GetModel() or "")
		end)

		net.Receive("ixFrameworkEditsChangeName", function(_, client)
			if (!IsValid(client) or !ix.command.HasAccess(client, "CharSetName")) then
				return
			end

			local target = net.ReadEntity()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			local character = target:GetCharacter()

			if (!character) then return end

			-- Empty name triggers Helix's built-in RequestString rename flow.
			ix.command.Run(client, "CharSetName", {target:GetName(), ""})
		end)

		net.Receive("ixFrameworkEditsChangeNickname", function(_, client)
			if (!HasAdminContext(client) and !client:IsAdmin()) then
				return
			end

			local target = net.ReadEntity()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			local character = target:GetCharacter()

			if (!character) then return end

			local fullName = character:GetName()
			local currentNick = string.match(fullName, "'([^']+)'") or ""

			client:RequestString("Change Nickname", "Nickname (blank or none to clear)", function(nickname)
				if (!IsValid(target)) then return end

				local char = target:GetCharacter()

				if (!char) then return end

				local nickPlugin = ix.plugin.Get("simple_nicknames")
				local name = char:GetName()

				if (nickPlugin and nickPlugin.SplitCharacterName) then
					local realName = select(1, nickPlugin:SplitCharacterName(name))

					if (isstring(nickname) and nickname != "" and nickname != "none") then
						if (nickname:len() > 24) then
							client:NotifyLocalized("nicknameTooLong")
							return
						end

						nickname = string.gsub(string.Trim(nickname), "'", "")
						name = realName .. " '" .. nickname .. "'"
					else
						name = realName
					end
				else
					-- Fallback if simple_nicknames is missing: never use greedy '.*'.
					if (isstring(nickname) and nickname != "" and nickname != "none") then
						if (nickname:len() > 24) then
							client:NotifyLocalized("nicknameTooLong")
							return
						end

						name = string.gsub(name, "%s*'[^']*'%s*", " ")
						name = string.Trim(string.gsub(name, "%s+", " "))
						nickname = string.gsub(string.Trim(nickname), "'", "")
						name = name .. " '" .. nickname .. "'"
					else
						name = string.gsub(name, "%s*'[^']*'%s*", " ")
						name = string.Trim(string.gsub(name, "%s+", " "))
					end
				end

				char:SetName(name)
				client:Notify("Nickname updated: " .. name)

				if (target != client) then
					target:Notify("Your nickname was updated: " .. name)
				end
			end, currentNick)
		end)

		net.Receive("ixFrameworkEditsBodygroupView", function(_, client)
			if (!IsValid(client) or !ix.command.HasAccess(client, "CharEditBodygroup")) then
				return
			end

			local target = net.ReadEntity()

			if (!IsValid(target) or !target:IsPlayer()) then
				target = client
			end

			net.Start("ixBodygroupView")
				net.WriteEntity(target)
			net.Send(client)
		end)

		local function GetPlayerFlagsPlugin()
			-- Single-file plugin path is sh_playerflags.lua → uniqueID "sh_playerflags".
			local plugin = (ix.plugin.Get and ix.plugin.Get("sh_playerflags"))
				or ix.plugin.list["sh_playerflags"]
				or (ix.plugin.Get and ix.plugin.Get("playerflags"))
				or ix.plugin.list["playerflags"]

			if (plugin) then
				return plugin
			end

			for _, v in pairs(ix.plugin.list or {}) do
				if (istable(v) and isfunction(v.GetPlayerFlags) and isfunction(v.SetPlayerFlags)) then
					return v
				end
			end
		end

		local function SanitizeFlagString(flags)
			if (!isstring(flags)) then
				return ""
			end

			local seen = {}
			local out = {}

			for i = 1, #flags do
				local flag = flags[i]

				if (ix.flag.list[flag] and !seen[flag]) then
					seen[flag] = true
					out[#out + 1] = flag
				end
			end

			return table.concat(out)
		end

		local function ApplyCharacterFlags(character, newFlags)
			local oldFlags = character:GetFlags() or ""
			newFlags = SanitizeFlagString(newFlags)

			local toTake = ""
			local toGive = ""

			for i = 1, #oldFlags do
				local flag = oldFlags[i]

				if (!newFlags:find(flag, 1, true)) then
					toTake = toTake .. flag
				end
			end

			for i = 1, #newFlags do
				local flag = newFlags[i]

				if (!oldFlags:find(flag, 1, true)) then
					toGive = toGive .. flag
				end
			end

			if (toTake != "") then
				character:TakeFlags(toTake)
			end

			if (toGive != "") then
				character:GiveFlags(toGive)
			end

			return newFlags
		end

		local function ApplyPlayerFlags(target, newFlags)
			local plugin = GetPlayerFlagsPlugin()

			if (!plugin) then
				return nil
			end

			local oldFlags = plugin:GetPlayerFlags(target) or ""
			newFlags = SanitizeFlagString(newFlags)

			local toTake = ""
			local toGive = ""

			for i = 1, #oldFlags do
				local flag = oldFlags[i]

				if (!newFlags:find(flag, 1, true)) then
					toTake = toTake .. flag
				end
			end

			for i = 1, #newFlags do
				local flag = newFlags[i]

				if (!oldFlags:find(flag, 1, true)) then
					toGive = toGive .. flag
				end
			end

			if (toTake != "") then
				plugin:TakePlayerFlags(target, toTake)
			end

			if (toGive != "") then
				plugin:GivePlayerFlags(target, toGive)
			end

			return newFlags
		end

		net.Receive("ixFrameworkEditsFlagsOpen", function(_, client)
			local target = net.ReadEntity()
			local bPlayer = net.ReadBool()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			local current = ""

			if (bPlayer) then
				if (!ix.command.HasAccess(client, "PlyGiveFlag")) then return end

				local plugin = GetPlayerFlagsPlugin()

				if (!plugin) then
					client:Notify("Player flags plugin is not loaded.")
					return
				end

				current = plugin:GetPlayerFlags(target) or ""
			else
				if (!ix.command.HasAccess(client, "CharGiveFlag")) then return end

				local character = target:GetCharacter()

				if (!character) then
					client:Notify("Target has no character.")
					return
				end

				current = character:GetFlags() or ""
			end

			net.Start("ixFrameworkEditsFlagsData")
				net.WriteEntity(target)
				net.WriteBool(bPlayer)
				net.WriteString(current)
			net.Send(client)
		end)

		net.Receive("ixFrameworkEditsFlagsApply", function(_, client)
			local target = net.ReadEntity()
			local bPlayer = net.ReadBool()
			local flags = net.ReadString()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			if (bPlayer) then
				if (!ix.command.HasAccess(client, "PlyGiveFlag")) then return end

				local result = ApplyPlayerFlags(target, flags)

				if (result == nil) then
					client:Notify("Player flags plugin is not loaded.")
					return
				end

				client:Notify(string.format("Set player flags for %s to \"%s\".", target:SteamName(), result))
			else
				if (!ix.command.HasAccess(client, "CharGiveFlag")) then return end

				local character = target:GetCharacter()

				if (!character) then
					client:Notify("Target has no character.")
					return
				end

				local result = ApplyCharacterFlags(character, flags)
				client:Notify(string.format("Set character flags for %s to \"%s\".", character:GetName(), result))
			end
		end)

		net.Receive("ixFrameworkEditsWhitelistOptions", function(_, client)
			local target = net.ReadEntity()
			local bClass = net.ReadBool()
			local bRemove = net.ReadBool()

			if (!IsValid(target) or !target:IsPlayer()) then return end

			if (bClass and !HasClassWhitelistAccess(client)) then return end
			if (!bClass and !HasFactionWhitelistAccess(client)) then return end

			local options = {}

			if (bClass) then
				for index, data in ipairs(ix.class.list) do
					if (!ClassNeedsWhitelist(data)) then continue end

					local has = target:HasClassWhitelist(index)

					if (bRemove and !has) then continue end
					if (!bRemove and has) then continue end

					options[#options + 1] = {
						index = index,
						name = isstring(data.name) and L(data.name, client) or tostring(data.uniqueID or index)
					}
				end
			else
				for index, data in ipairs(ix.faction.indices) do
					if (!FactionNeedsWhitelist(data)) then continue end

					local has = target:HasWhitelist(index)

					if (bRemove and !has) then continue end
					if (!bRemove and has) then continue end

					options[#options + 1] = {
						index = index,
						name = isstring(data.name) and L(data.name, client) or tostring(data.uniqueID or index)
					}
				end
			end

			table.sort(options, function(a, b)
				return a.name < b.name
			end)

			net.Start("ixFrameworkEditsWhitelistOptionsData")
				net.WriteEntity(target)
				net.WriteBool(bClass)
				net.WriteBool(bRemove)
				net.WriteUInt(#options, 16)

				for _, option in ipairs(options) do
					net.WriteUInt(option.index, 16)
					net.WriteString(option.name)
				end
			net.Send(client)
		end)

		net.Receive("ixFrameworkEditsWhitelistApply", function(_, client)
			local target = net.ReadEntity()
			local bClass = net.ReadBool()
			local bRemove = net.ReadBool()
			local index = net.ReadUInt(16)

			if (!IsValid(target) or !target:IsPlayer()) then return end

			if (bClass) then
				if (!HasClassWhitelistAccess(client)) then return end

				local data = ix.class.list[index]

				if (!ClassNeedsWhitelist(data)) then return end

				if (bRemove) then
					if (!target:HasClassWhitelist(index)) then return end
					if (!target:SetClassWhitelisted(index, false)) then return end

					for _, v in player.Iterator() do
						if (HasClassWhitelistAccess(v) or v == target) then
							v:NotifyLocalized("unwhitelist", client:GetName(), target:GetName(), L(data.name, v))
						end
					end
				else
					if (!target:SetClassWhitelisted(index, true)) then return end

					for _, v in player.Iterator() do
						if (HasClassWhitelistAccess(v) or v == target) then
							v:NotifyLocalized("whitelist", client:GetName(), target:GetName(), L(data.name, v))
						end
					end
				end
			else
				if (!HasFactionWhitelistAccess(client)) then return end

				local data = ix.faction.indices[index]

				if (!FactionNeedsWhitelist(data)) then return end

				if (bRemove) then
					if (!target:HasWhitelist(index)) then return end
					if (!target:SetWhitelisted(index, false)) then return end

					for _, v in player.Iterator() do
						if (HasFactionWhitelistAccess(v) or v == target) then
							v:NotifyLocalized("unwhitelist", client:GetName(), target:GetName(), L(data.name, v))
						end
					end
				else
					if (!target:SetWhitelisted(index, true)) then return end

					for _, v in player.Iterator() do
						if (HasFactionWhitelistAccess(v) or v == target) then
							v:NotifyLocalized("whitelist", client:GetName(), target:GetName(), L(data.name, v))
						end
					end
				end
			end
		end)
	end

	return
end

-- Scoreboard: PM prefills + admin context options.
do
	local function CloseScoreboardMenu()
		if (IsValid(ix.gui.menu)) then
			ix.gui.menu:Remove()
		end
	end

	local function OpenPMChat(target)
		if (!IsValid(target) or !IsValid(ix.gui.chat)) then
			return
		end

		local name = target:GetName() or ""
		name = name:gsub("\"", "")

		local text = string.format("/pm \"%s\" ", name)

		CloseScoreboardMenu()

		ix.gui.chat:SetActive(true)

		if (IsValid(ix.gui.chat.entry)) then
			ix.gui.chat.entry:SetText(text)
			ix.gui.chat.entry:SetCaretPos(#text)
			ix.gui.chat.entry:RequestFocus()
		end

		if (ix.gui.chat.OnTextChanged) then
			ix.gui.chat:OnTextChanged(text)
		else
			hook.Run("ChatTextChanged", text)
		end
	end

	local function OpenWhitelistPicker(target, bClass, bRemove, options)
		if (!IsValid(target)) then
			return
		end

		if (!istable(options) or #options == 0) then
			if (bRemove) then
				LocalPlayer():Notify(bClass and "No class whitelists to remove." or "No faction whitelists to remove.")
			else
				LocalPlayer():Notify(bClass and "No class whitelists available to grant." or "No faction whitelists available to grant.")
			end

			return
		end

		CloseScoreboardMenu()

		local kind = bClass and "class" or "faction"
		local action = bRemove and "Dewhitelist" or "Whitelist"
		local frame = vgui.Create("DFrame")
		frame:SetSize(360, 140)
		frame:Center()
		frame:SetTitle(string.format("%s %s — %s", action, kind, target:GetName()))
		frame:MakePopup()

		local combo = frame:Add("DComboBox")
		combo:Dock(TOP)
		combo:DockMargin(8, 8, 8, 4)
		combo:SetTall(28)

		for _, option in ipairs(options) do
			combo:AddChoice(option.name, option.index)
		end

		combo:ChooseOptionID(1)

		local apply = frame:Add("DButton")
		apply:Dock(BOTTOM)
		apply:DockMargin(8, 4, 8, 8)
		apply:SetTall(28)
		apply:SetText(action)
		apply.DoClick = function()
			local _, index = combo:GetSelected()

			if (!index) then
				return
			end

			net.Start("ixFrameworkEditsWhitelistApply")
				net.WriteEntity(target)
				net.WriteBool(bClass)
				net.WriteBool(bRemove)
				net.WriteUInt(index, 16)
			net.SendToServer()

			frame:Close()
		end
	end

	local function OpenFlagsEditor(target, bPlayer, currentFlags)
		if (!IsValid(target)) then
			return
		end

		CloseScoreboardMenu()

		local kind = bPlayer and "PLAYER" or "CHARACTER"
		local name = bPlayer and target:SteamName() or (target:GetName() or target:SteamName())

		local frame = vgui.Create("DFrame")
		frame:SetSize(460, 420)
		frame:Center()
		frame:SetTitle(string.format("Set Flags: %s — %s", kind, name))
		frame:MakePopup()

		local hint = frame:Add("DLabel")
		hint:Dock(TOP)
		hint:DockMargin(8, 4, 8, 0)
		hint:SetTall(48)
		hint:SetWrap(true)
		hint:SetText("Edit the flag string below. Add or remove letters to change access. Flags are case-sensitive (e.g. v and V are different). Unknown letters are ignored.")
		hint:SetContentAlignment(4)

		local listLabel = frame:Add("DLabel")
		listLabel:Dock(TOP)
		listLabel:DockMargin(8, 8, 8, 0)
		listLabel:SetText("Available flags:")
		listLabel:SetFont("DermaDefaultBold")
		listLabel:SizeToContents()

		local scroll = frame:Add("DScrollPanel")
		scroll:Dock(FILL)
		scroll:DockMargin(8, 4, 8, 4)

		for flag, info in SortedPairs(ix.flag.list) do
			local line = scroll:Add("DLabel")
			line:Dock(TOP)
			line:DockMargin(0, 0, 0, 2)
			line:SetText(string.format("%s: %s", flag, info.description or "No description"))
			line:SetWrap(true)
			line:SetAutoStretchVertical(true)
			line:SetContentAlignment(4)
		end

		local bottom = frame:Add("Panel")
		bottom:Dock(BOTTOM)
		bottom:SetTall(64)
		bottom:DockMargin(8, 0, 8, 8)

		local entryLabel = bottom:Add("DLabel")
		entryLabel:Dock(TOP)
		entryLabel:SetText(bPlayer and "Player flags:" or "Character flags:")
		entryLabel:SizeToContents()

		local entry = bottom:Add("DTextEntry")
		entry:Dock(FILL)
		entry:DockMargin(0, 4, 0, 4)
		entry:SetText(currentFlags or "")
		entry:SetUpdateOnType(true)
		entry:RequestFocus()
		entry:SetCaretPos(#(currentFlags or ""))

		local apply = bottom:Add("DButton")
		apply:Dock(BOTTOM)
		apply:SetTall(24)
		apply:SetText("Apply Flags")
		apply.DoClick = function()
			if (!IsValid(target)) then
				frame:Close()
				return
			end

			net.Start("ixFrameworkEditsFlagsApply")
				net.WriteEntity(target)
				net.WriteBool(bPlayer)
				net.WriteString(entry:GetValue() or "")
			net.SendToServer()

			frame:Close()
		end
	end

	net.Receive("ixFrameworkEditsFlagsData", function()
		local target = net.ReadEntity()
		local bPlayer = net.ReadBool()
		local current = net.ReadString()

		OpenFlagsEditor(target, bPlayer, current)
	end)

	local function RequestFlagsEditor(target, bPlayer)
		if (!IsValid(target)) then
			return
		end

		net.Start("ixFrameworkEditsFlagsOpen")
			net.WriteEntity(target)
			net.WriteBool(bPlayer)
		net.SendToServer()
	end

	net.Receive("ixFrameworkEditsWhitelistOptionsData", function()
		local target = net.ReadEntity()
		local bClass = net.ReadBool()
		local bRemove = net.ReadBool()
		local count = net.ReadUInt(16)
		local options = {}

		for _ = 1, count do
			options[#options + 1] = {
				index = net.ReadUInt(16),
				name = net.ReadString()
			}
		end

		OpenWhitelistPicker(target, bClass, bRemove, options)
	end)

	local function RequestWhitelistOptions(target, bClass, bRemove)
		if (!IsValid(target)) then
			return
		end

		net.Start("ixFrameworkEditsWhitelistOptions")
			net.WriteEntity(target)
			net.WriteBool(bClass)
			net.WriteBool(bRemove == true)
		net.SendToServer()
	end

	local function HasAdminContext()
		return CAMI.PlayerHasAccess(LocalPlayer(), "Helix - Admin Context Options", nil)
	end

	hook.Add("PopulateScoreboardPlayerMenu", "ixFrameworkEditsScoreboardMenu", function(target, menu)
		if (!IsValid(target) or !IsValid(menu)) then
			return
		end

		if (target != LocalPlayer()) then
			menu:AddOption("PM User", function()
				OpenPMChat(target)
			end):SetIcon("icon16/email.png")
		end

		local bAdmin = HasAdminContext()
		local bFactionWL = CAMI.PlayerHasAccess(LocalPlayer(), "Helix - Manage Character Whitelist", nil)
		local bClassWL = CAMI.PlayerHasAccess(LocalPlayer(), "Helix - Manage Class Whitelist", nil)
		local bBodygroups = ix.command.HasAccess(LocalPlayer(), "CharEditBodygroup")
		local bSetModel = ix.command.HasAccess(LocalPlayer(), "CharSetModel") and target:GetCharacter() != nil
		local bSetName = ix.command.HasAccess(LocalPlayer(), "CharSetName") and target:GetCharacter() != nil
		local bSetNick = (bAdmin or LocalPlayer():IsAdmin()) and target:GetCharacter() != nil
		local bCharFlags = ix.command.HasAccess(LocalPlayer(), "CharGiveFlag") and target:GetCharacter() != nil
		local bPlyFlags = ix.command.HasAccess(LocalPlayer(), "PlyGiveFlag")
		local bLang = LocalPlayer():IsAdmin()
		local bSanity = LocalPlayer():IsAdmin()
		local bRpg = LocalPlayer():IsAdmin() and target:GetCharacter() != nil
		-- ULX "teleport" is the reliable bring; fall back to bring permission if teleport isn't listed.
		local bUlxBring = target != LocalPlayer() and isfunction(LocalPlayer().query)
			and (LocalPlayer():query("ulx teleport") or LocalPlayer():query("ulx bring"))
		local bUlxGoto = target != LocalPlayer() and isfunction(LocalPlayer().query) and LocalPlayer():query("ulx goto")
		local bUlxReturn = target != LocalPlayer() and isfunction(LocalPlayer().query) and LocalPlayer():query("ulx return")

		if (!bAdmin and !bFactionWL and !bClassWL and !bBodygroups and !bSetModel and !bSetName
		and !bSetNick and !bCharFlags and !bPlyFlags and !bLang and !bSanity and !bRpg
		and !bUlxBring and !bUlxGoto and !bUlxReturn) then
			return
		end

		menu:AddSpacer()

		if (bAdmin) then
			menu:AddOption("Health", function()
				CloseScoreboardMenu()

				Derma_StringRequest("Set Health", "Enter health amount:", tostring(target:Health()), function(text)
					local value = tonumber(text)

					if (value == nil) then
						return
					end

					value = math.Clamp(math.floor(value), 0, 10000)

					net.Start("ixFrameworkEditsSetHealth")
						net.WriteEntity(target)
						net.WriteUInt(value, 16)
					net.SendToServer()
				end)
			end):SetIcon("icon16/heart.png")

			menu:AddOption("Armor", function()
				CloseScoreboardMenu()

				Derma_StringRequest("Set Armor", "Enter armor amount:", tostring(target:Armor()), function(text)
					local value = tonumber(text)

					if (value == nil) then
						return
					end

					value = math.Clamp(math.floor(value), 0, 10000)

					net.Start("ixFrameworkEditsSetArmor")
						net.WriteEntity(target)
						net.WriteUInt(value, 16)
					net.SendToServer()
				end)
			end):SetIcon("icon16/shield.png")

			menu:AddOption("Edit Description", function()
				CloseScoreboardMenu()
				net.Start("ixFrameworkEditsEditDescription")
					net.WriteEntity(target)
				net.SendToServer()
			end):SetIcon("icon16/book_edit.png")
		end

		if (bSetModel) then
			menu:AddOption("Change Playermodel", function()
				CloseScoreboardMenu()
				net.Start("ixFrameworkEditsChangeModel")
					net.WriteEntity(target)
				net.SendToServer()
			end):SetIcon("icon16/user_suit.png")
		end

		if (bSetName) then
			menu:AddOption("Change Character Name", function()
				CloseScoreboardMenu()
				net.Start("ixFrameworkEditsChangeName")
					net.WriteEntity(target)
				net.SendToServer()
			end):SetIcon("icon16/textfield_rename.png")
		end

		if (bSetNick) then
			menu:AddOption("Change Nickname", function()
				CloseScoreboardMenu()
				net.Start("ixFrameworkEditsChangeNickname")
					net.WriteEntity(target)
				net.SendToServer()
			end):SetIcon("icon16/tag_blue_edit.png")
		end

		if (bCharFlags) then
			menu:AddOption("Set Flags: CHARACTER", function()
				RequestFlagsEditor(target, false)
			end):SetIcon("icon16/flag_green.png")
		end

		if (bPlyFlags) then
			menu:AddOption("Set Flags: PLAYER", function()
				RequestFlagsEditor(target, true)
			end):SetIcon("icon16/flag_blue.png")
		end

		if (bBodygroups) then
			menu:AddOption("Edit Bodygroups", function()
				CloseScoreboardMenu()
				net.Start("ixFrameworkEditsBodygroupView")
					net.WriteEntity(target)
				net.SendToServer()
			end):SetIcon("icon16/user_edit.png")
		end

		if (bLang and ix.langmenu and ix.langmenu.Open) then
			menu:AddOption(L("languagesLangMenu"), function()
				CloseScoreboardMenu()
				ix.langmenu.Open(target)
			end):SetIcon("icon16/comments.png")
		end

		if (bSanity and ix.sanitymenu and ix.sanitymenu.Open) then
			menu:AddOption(L("sanityMenuPropLabel"), function()
				CloseScoreboardMenu()

				local ch = target:GetCharacter()
				local snap = ch and ch.GetHavenSanityEffects and ch:GetHavenSanityEffects() or ""
				ix.sanitymenu.Open(target, snap)
			end):SetIcon("icon16/comments.png")
		end

		if (bRpg) then
			menu:AddOption(L("havenRpgMenu"), function()
				CloseScoreboardMenu()
				net.Start("ixRpgMenuRequestOpen")
					net.WriteEntity(target)
				net.SendToServer()
			end):SetIcon("icon16/chart_bar.png")
		end

		if (bFactionWL) then
			menu:AddOption("Whitelist Faction", function()
				RequestWhitelistOptions(target, false, false)
			end):SetIcon("icon16/group_add.png")

			menu:AddOption("Dewhitelist Faction", function()
				RequestWhitelistOptions(target, false, true)
			end):SetIcon("icon16/group_delete.png")
		end

		if (bClassWL) then
			menu:AddOption("Whitelist Class", function()
				RequestWhitelistOptions(target, true, false)
			end):SetIcon("icon16/user_add.png")

			menu:AddOption("Dewhitelist Class", function()
				RequestWhitelistOptions(target, true, true)
			end):SetIcon("icon16/user_delete.png")
		end

		if (bUlxBring or bUlxGoto or bUlxReturn) then
			menu:AddSpacer()
		end

		local function UlxTargetCommand(cmd)
			local charName = (target:GetName() or ""):gsub("\"", "")
			LocalPlayer():ConCommand(string.format("%s \"%s\"", cmd, charName))
		end

		if (bUlxBring) then
			menu:AddOption("ULX Bring", function()
				CloseScoreboardMenu()
				-- ULX teleport = bring player to you (more reliable than ulx bring).
				UlxTargetCommand("ulx teleport")
			end):SetIcon("icon16/arrow_in.png")
		end

		if (bUlxGoto) then
			menu:AddOption("ULX Goto", function()
				CloseScoreboardMenu()
				UlxTargetCommand("ulx goto")
			end):SetIcon("icon16/arrow_right.png")
		end

		if (bUlxReturn) then
			menu:AddOption("ULX Return", function()
				CloseScoreboardMenu()
				UlxTargetCommand("ulx return")
			end):SetIcon("icon16/arrow_undo.png")
		end
	end)
end

-- Client: match Helix GM:KeyRelease, but open range 128 instead of 96.
local function ApplyEntityMenuOpenRange()
	local gm = gmod.GetGamemode() or GAMEMODE

	if (!gm) then
		return
	end

	local openRange = ix.frameworkEdits.ENTITY_MENU_OPEN_RANGE

	function gm:KeyRelease(client, key)
		if (!IsFirstTimePredicted()) then
			return
		end

		if (key == IN_USE) then
			if (ix.menu and !ix.menu.IsOpen()) then
				local data = {}
				data.start = client:GetShootPos()
				data.endpos = data.start + client:GetAimVector() * openRange
				data.filter = client

				local entity = util.TraceLine(data).Entity

				if (IsValid(entity) and isfunction(entity.GetEntityMenu)) then
					hook.Run("ShowEntityMenu", entity)
				end
			end

			timer.Remove("ixItemUse")

			client.ixInteractionTarget = nil
			client.ixInteractionStartTime = nil
		end
	end
end

hook.Add("PostGamemodeLoaded", "ixFrameworkEditsEntityMenuOpenRange", ApplyEntityMenuOpenRange)
timer.Simple(0, ApplyEntityMenuOpenRange)

-- Menu linger stays Helix stock 256 (ixEntityMenu Think uses 65536) — same as ENTITY_MENU_INTERACT_RANGE.

-- Helix creates ixCheckTargetEntity in cl_hooks.lua at include time. On a full client
-- load that can win a race / get recreated after us — reinstall late and stabilize tips.
if (CLIENT) then
	ix.lang.AddTable("english", {
		Accessibility = "Accessibility",
		optCenteredHudTooltips = "Centered HUD tooltips?",
		optdCenteredHudTooltips = "Draw look-at entity tooltips in the center of the screen. Minimal HUD tooltips always stay centered.",
		optSolidHudTooltipBackground = "Solid HUD tooltip background?",
		optdSolidHudTooltipBackground = "Draw an opaque black background behind look-at entity tooltips for higher contrast.",
		optEntityTooltipHighlight = "Highlight tooltip entities?",
		optdEntityTooltipHighlight = "Tint the entity you are looking at (when it shows a HUD tooltip) without changing its transparency.",
		optEntityTooltipHighlightColor = "Tooltip entity highlight color",
		optdEntityTooltipHighlightColor = "Color used when Highlight tooltip entities is enabled.",
		optInventorySlotHatchingSpacing = "Inventory Slot Hatching Spacing",
		optdInventorySlotHatchingSpacing = "Pixel gap between red diagonal hatch lines on occupied inventory slots. Higher = fewer lines.",
		optInventorySlotHatchingOpacity = "Inventory Slot Hatching Opacity",
		optdInventorySlotHatchingOpacity = "Opacity of the occupied-slot hatch (0–100%%).",
	})

	ix.option.Add("centeredHudTooltips", ix.type.bool, false, {
		category = "Accessibility"
	})

	ix.option.Add("solidHudTooltipBackground", ix.type.bool, false, {
		category = "Accessibility"
	})

	ix.option.Add("entityTooltipHighlight", ix.type.bool, false, {
		category = "Accessibility"
	})

	ix.option.Add("entityTooltipHighlightColor", ix.type.color, Color(255, 0, 0), {
		category = "Accessibility"
	})

	-- Defaults match the current hatch look (14px spacing, 5% opacity).
	ix.option.Add("inventorySlotHatchingSpacing", ix.type.number, 14, {
		category = "appearance",
		min = 4,
		max = 48,
		decimals = 0
	})

	ix.option.Add("inventorySlotHatchingOpacity", ix.type.number, 5, {
		category = "appearance",
		min = 0,
		max = 100,
		decimals = 0
	})
end

do
	local function ResolveSeatEntity(entity)
		if (!IsValid(entity)) then
			return entity
		end

		if (entity:IsVehicle() and entity:GetNWBool("playerdynseat", false)) then
			local driver = entity:GetDriver()

			if (IsValid(driver) and driver:IsPlayer()) then
				return driver
			end
		end

		for _, ent in ipairs(ents.FindInSphere(entity:GetPos(), 16)) do
			if (IsValid(ent)
			and ent:IsVehicle()
			and ent:GetNWBool("playerdynseat", false)
			and ent:GetParent() == entity) then
				local driver = ent:GetDriver()

				if (IsValid(driver) and driver:IsPlayer()) then
					return driver
				end
			end
		end

		return entity
	end

	local function ShouldCenterEntityInfoTooltip()
		-- Stock Helix minimal tips are screen-centered; keep that for accessibility.
		if (ix.option.Get("minimalTooltips", false)) then
			return true
		end

		return ix.option.Get("centeredHudTooltips", false)
	end

	-- Client-only look-at entity tint (RGB modulation; does not alter entity alpha).
	local highlightEntity
	local highlightPrevOverride

	local function ClearEntityTooltipHighlight()
		if (IsValid(highlightEntity)) then
			highlightEntity.RenderOverride = highlightPrevOverride
		end

		highlightEntity = nil
		highlightPrevOverride = nil
	end

	local function SetEntityTooltipHighlight(entity)
		if (!CLIENT) then
			return
		end

		if (!ix.option.Get("entityTooltipHighlight", false) or !IsValid(entity)) then
			ClearEntityTooltipHighlight()
			return
		end

		if (highlightEntity == entity) then
			return
		end

		ClearEntityTooltipHighlight()

		highlightEntity = entity
		highlightPrevOverride = entity.RenderOverride

		entity.RenderOverride = function(self)
			local col = ix.option.Get("entityTooltipHighlightColor", Color(255, 0, 0))
			local r = (istable(col) and tonumber(col.r) or 255) / 255
			local g = (istable(col) and tonumber(col.g) or 0) / 255
			local b = (istable(col) and tonumber(col.b) or 0) / 255

			render.SetColorModulation(r, g, b)

			if (isfunction(highlightPrevOverride)) then
				highlightPrevOverride(self)
			else
				self:DrawModel()
			end

			render.SetColorModulation(1, 1, 1)
		end
	end

	--- Opaque black tip background when Accessibility option is on (form-fitting panel size).
	function ix.frameworkEdits.ApplyEntityInfoTooltipContrast(tooltip)
		if (!IsValid(tooltip) or tooltip.ixSolidTipPaint) then
			return
		end

		tooltip.ixSolidTipPaint = true

		local oldPaint = tooltip.Paint

		if (!isfunction(oldPaint)) then
			return
		end

		function tooltip:Paint(width, height)
			if (!ix.option.Get("solidHudTooltipBackground", false)) then
				return oldPaint(self, width, height)
			end

			local skin = self:GetSkin()
			local prevTip = skin and skin.PaintTooltipBackground
			local prevMin = skin and skin.PaintTooltipMinimalBackground

			local function paintSolid(_, _, w, h)
				surface.SetDrawColor(0, 0, 0, 255)
				surface.DrawRect(0, 0, w, h)
			end

			if (skin) then
				skin.PaintTooltipBackground = paintSolid
				skin.PaintTooltipMinimalBackground = paintSolid
			end

			local ok, err = pcall(oldPaint, self, width, height)

			if (skin) then
				skin.PaintTooltipBackground = prevTip
				skin.PaintTooltipMinimalBackground = prevMin
			end

			if (!ok) then
				ErrorNoHalt("[frameworkedits] solid tooltip paint: ", tostring(err), "\n")
			end
		end
	end

	--- Anchor entity tips near the target. Helix stock Think flips between screen-center
	--- (weapon raised) and right-half clamp; bad ToScreen projections also clamp to every
	--- screen edge and look like corner teleporting.
	function ix.frameworkEdits.StabilizeEntityInfoTooltip(tooltip)
		if (!IsValid(tooltip) or tooltip.ixStableEntityTip) then
			return
		end

		tooltip.ixStableEntityTip = true
		tooltip.bHideArrowWhenRaised = false
		-- Helix Paint clamps arrow ToScreen to 0/ScrW when follow is on — that alone hits corners.
		tooltip.bArrowFollowEntity = false

		ix.frameworkEdits.ApplyEntityInfoTooltipContrast(tooltip)

		tooltip.Think = function(self)
			if (self.bClosing) then
				return
			end

			local wide, tall = self:GetWide(), self:GetTall()

			if (wide < 1 or tall < 1) then
				return
			end

			-- Centered / minimal: below screen center so the look-at target stays visible.
			if (ShouldCenterEntityInfoTooltip()) then
				local x = math.floor(ScrW() * 0.5 - wide * 0.5)
				local y = math.floor(ScrH() * 0.5 + (self.mousePadding or 16))
				local maxY = math.max(8, ScrH() - tall - 8)

				y = math.Clamp(y, 8, maxY)
				self.ixStableX, self.ixStableY = nil, nil
				self.bDrawArrow = false
				self:SetDrawArrow(false)
				self:SetPos(x, y)

				return
			end

			local ent = self.ixAimEntity or self.entity

			if (!IsValid(ent)) then
				return
			end

			local center = ent:LocalToWorld(ent:OBBCenter())
			local eyePos = EyePos()
			local toEnt = center - eyePos
			local distSqr = toEnt:LengthSqr()

			if (distSqr < 4) then
				return
			end

			-- Behind / extreme periphery projections wrap and clamp to random corners.
			toEnt:Normalize()

			if (EyeAngles():Forward():Dot(toEnt) < 0.25) then
				return
			end

			local screen = center:ToScreen()

			if (screen.visible == false) then
				return
			end

			local sx, sy = tonumber(screen.x), tonumber(screen.y)

			if (!sx or !sy or sx != sx or sy != sy) then
				return
			end

			local scrW, scrH = ScrW(), ScrH()
			local margin = 72

			-- Reject wrapped off-screen projections instead of clamping them onto corners.
			if (sx < -margin or sy < -margin or sx > scrW + margin or sy > scrH + margin) then
				return
			end

			local x = math.floor(sx + 40)
			local y = math.floor(sy - tall * 0.5)
			local maxX = math.max(8, scrW - wide - 8)
			local maxY = math.max(8, scrH - tall - 8)

			x = math.Clamp(x, 8, maxX)
			y = math.Clamp(y, 8, maxY)

			-- Soften residual spikes without a long sticky grace.
			if (self.ixStableX and self.ixStableY) then
				local maxStep = 90
				local dx, dy = x - self.ixStableX, y - self.ixStableY

				if (math.abs(dx) > maxStep) then
					x = self.ixStableX + ((dx > 0) and maxStep or -maxStep)
				end

				if (math.abs(dy) > maxStep) then
					y = self.ixStableY + ((dy > 0) and maxStep or -maxStep)
				end
			end

			self.ixStableX, self.ixStableY = x, y
			self:SetDrawArrow(true)
			self:SetPos(x, y)

			self.arrowX = math.Clamp(sx, 8, scrW - 8)
			self.arrowY = math.Clamp(sy, 8, scrH - 8)
		end

		tooltip.OnRemove = function(self)
			if (IsValid(highlightEntity) and (highlightEntity == self.ixAimEntity or highlightEntity == self.entity)) then
				ClearEntityTooltipHighlight()
			end
		end
	end

	local function InstallEntityTooltipTargetTimer()
		if (!CLIENT) then
			return
		end

		timer.Remove("ixCheckTargetEntity")

		local aimLength = 0.35
		local loseAimGrace = 0.15 -- brief hold only; longer grace felt sticky
		local aimTime = 0
		local aimEntity
		local lastEntity
		local lastTrace = {}
		local loseAimAt = 0
		local tipRange = ix.frameworkEdits.ENTITY_MENU_INTERACT_RANGE or 256

		timer.Create("ixCheckTargetEntity", 0.1, 0, function()
			local client = LocalPlayer()
			local time = SysTime()

			if (!IsValid(client)) then
				return
			end

			local character = client:GetCharacter()

			if (!character) then
				ClearEntityTooltipHighlight()
				return
			end

			lastTrace.start = client:GetShootPos()
			lastTrace.endpos = lastTrace.start + client:GetAimVector() * tipRange
			lastTrace.filter = client
			lastTrace.mask = MASK_SHOT_HULL

			local traced = util.TraceHull(lastTrace).Entity
			lastEntity = ResolveSeatEntity(traced)

			if (lastEntity != aimEntity) then
				aimTime = time + aimLength
				aimEntity = lastEntity
			end

			local panel = ix.gui.entityInfo
			local bShouldShow = time >= aimTime and (!IsValid(ix.gui.menu) or ix.gui.menu.bClosing) and
				(!IsValid(ix.gui.characterMenu) or ix.gui.characterMenu.bClosing)

			local bShouldPopulate = true

			if (IsValid(lastEntity) and lastEntity.OnShouldPopulateEntityInfo) then
				bShouldPopulate = lastEntity:OnShouldPopulateEntityInfo()
			end

			local bValidTarget = bShouldShow and IsValid(lastEntity) and hook.Run("ShouldPopulateEntityInfo", lastEntity) != false and
				(lastEntity.PopulateEntityInfo or bShouldPopulate)

			if (bValidTarget) then
				loseAimAt = 0

				-- Track the aimed world ent separately from GetEntity() (player-linked props
				-- populate from the player netvar then retarget .entity).
				local tracked = IsValid(panel) and panel.ixAimEntity or nil

				if (!IsValid(panel) or tracked != lastEntity) then
					if (IsValid(ix.gui.entityInfo)) then
						ix.gui.entityInfo:Remove()
					end

					local infoPanel = vgui.Create(ix.option.Get("minimalTooltips", false) and "ixTooltipMinimal" or "ixTooltip")
					local entityPlayer = lastEntity:GetNetVar("player")

					if (IsValid(entityPlayer)) then
						infoPanel:SetEntity(entityPlayer)
						infoPanel.entity = lastEntity
					else
						infoPanel:SetEntity(lastEntity)
					end

					infoPanel.ixAimEntity = lastEntity
					-- StabilizeEntityInfoTooltip decides arrow (off when centered/minimal).
					infoPanel:SetDrawArrow(!ShouldCenterEntityInfoTooltip())
					ix.frameworkEdits.StabilizeEntityInfoTooltip(infoPanel)
					ix.gui.entityInfo = infoPanel
				elseif (IsValid(panel) and !panel.ixStableEntityTip) then
					ix.frameworkEdits.StabilizeEntityInfoTooltip(panel)
				end

				SetEntityTooltipHighlight(lastEntity)
			elseif (IsValid(panel)) then
				if (loseAimAt <= 0) then
					loseAimAt = time + loseAimGrace
				elseif (time >= loseAimAt) then
					loseAimAt = 0
					panel:Remove()
					ClearEntityTooltipHighlight()
				end
			else
				loseAimAt = 0
				ClearEntityTooltipHighlight()
			end
		end)
	end

	if (CLIENT) then
		InstallEntityTooltipTargetTimer()
		hook.Add("InitPostEntity", "ixFrameworkEditsEntityTooltipTimer", InstallEntityTooltipTargetTimer)
		hook.Add("OnReloaded", "ixFrameworkEditsEntityTooltipTimer", InstallEntityTooltipTargetTimer)
		hook.Add("InitializedPlugins", "ixFrameworkEditsEntityTooltipTimer", function()
			timer.Simple(0, InstallEntityTooltipTargetTimer)
		end)

		-- Drop highlight if the option is turned off while looking at something.
		hook.Add("InitializedPlugins", "ixFrameworkEditsTooltipHighlightOption", function()
			local opt = ix.option.stored and ix.option.stored.entityTooltipHighlight

			if (opt) then
				opt.OnChanged = function(_, value)
					if (!value) then
						ClearEntityTooltipHighlight()
					end
				end
			end
		end)
	end
end

-- Helix menu tabs and category headers hardcode Roboto / genericFont instead of ix.config "font".
-- VT323 and similar title fonts also sit visually low; nudge them up globally.
local CATEGORY_FONT = "ixHavenCategoryFont"
local CATEGORY_FONT_BLUR = "ixHavenCategoryBlurFont"
local INV_SLOT_FONT = "ixHavenInvSlotFont"
local TITLE_FONT_INSET_Y = 0
local CATEGORY_TEXT_Y = 2
local INV_BG = Color(32, 32, 32, 255) -- reads ~rgb(19,19,19) once Helix menu layers composite
local INV_LINE_OCCUPIED_ALPHA = 26
local INV_LINE_MULTI_OCCUPIED_ALPHA = math.floor(INV_LINE_OCCUPIED_ALPHA * 0.5)
-- Occupied-cell hatch defaults (overridable via Appearance options).
local INV_OCCUPIED_HATCH_R = 200
local INV_OCCUPIED_HATCH_G = 48
local INV_OCCUPIED_HATCH_B = 48
local INV_OCCUPIED_HATCH_OPACITY_DEFAULT = 5 -- percent
local INV_OCCUPIED_HATCH_SPACING_DEFAULT = 14
local INV_OCCUPIED_HATCH_SPACING_MIN = 4
local INV_OCCUPIED_HATCH_SPACING_MAX = 48
local INV_OCCUPIED_HATCH_PASSES = 3
local INV_GRID_OFFSET_X = 4
local INV_FRAME_INSET = 1
local INV_BRACKET_LEN = 8
local INV_BRACKET_THICK = 1
local INV_SLOT_BRACKET_LEN = 4
local INV_SLOT_BRACKET_THICK = 1
local DRAG_OVERLAY_CORNER_SIZE = 48
local DRAG_OVERLAY_CENTER_SCALE = 0.6
local INV_TITLE_PAD_X = 6
local INV_TITLE_PAD_EXTRA = 6
local DRAG_OVERLAY_CORNERS = {
	tl = "havens/vgui/ui_overlay_equipitem_tl.png",
	tr = "havens/vgui/ui_overlay_equipitem_tr.png",
	bl = "havens/vgui/ui_overlay_equipitem_bl.png",
	br = "havens/vgui/ui_overlay_equipitem_br.png",
}
local DRAG_OVERLAY_CENTER = {
	success = "havens/vgui/ui_overlay_equipitemyes.png",
	error = "havens/vgui/ui_overlay_equipitemno.png",
	combine = "havens/vgui/ui_overlay_combineitems.png",
}
local dragOverlayMaterials = {}
local appliedTitleFont
local titleFontPatchesApplied = false

local MENU_BUTTON_INSET_X = ScreenScale(14) * 0.5

local TITLE_FONT_NAMES = {
	["ix3D2DFont"] = true,
	["ix3D2DMediumFont"] = true,
	["ix3D2DSmallFont"] = true,
	["ixTitleFont"] = true,
	["ixSubTitleFont"] = true,
	["ixToolTipText"] = true,
	["ixMenuButtonFont"] = true,
	["ixMenuButtonFontSmall"] = true,
	[CATEGORY_FONT] = true,
	[CATEGORY_FONT_BLUR] = true,
}

local function IsTitleFont(font)
	return font != nil and TITLE_FONT_NAMES[font] == true
end

local function MenuButtonFontSize()
	return math.max(ScreenScale(15), 22)
end

local function MenuButtonSmallFontSize()
	return math.max(ScreenScale(11), 16)
end

local function CategoryFontSize()
	return 25
end

local function InvSlotFontSize()
	return math.max(ScreenScale(7), 11)
end

local function GetHavenInvColor(alpha)
	local color = ix.config.Get("color") or color_white

	return Color(color.r, color.g, color.b, alpha or 255)
end

local function HavenInvLine(alpha)
	return GetHavenInvColor(alpha)
end

local function GetDragOverlayMaterial(path)
	if (dragOverlayMaterials[path] == nil) then
		dragOverlayMaterials[path] = Material(path, "noclamp")
	end

	return dragOverlayMaterials[path]
end

local function DrawDragOverlayTexture(material, x, y, w, h)
	if (!material or material:IsError()) then
		return
	end

	render.PushFilterMin(TEXFILTER.NONE)
	render.PushFilterMag(TEXFILTER.NONE)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(material)
	surface.DrawTexturedRect(x, y, w, h)
	render.PopFilterMag()
	render.PopFilterMin()
end

local function DrawDragOverlayCorners(x, y, w, h)
	local size = DRAG_OVERLAY_CORNER_SIZE

	DrawDragOverlayTexture(GetDragOverlayMaterial(DRAG_OVERLAY_CORNERS.tl), x, y, size, size)
	DrawDragOverlayTexture(GetDragOverlayMaterial(DRAG_OVERLAY_CORNERS.tr), x + w - size, y, size, size)
	DrawDragOverlayTexture(GetDragOverlayMaterial(DRAG_OVERLAY_CORNERS.bl), x, y + h - size, size, size)
	DrawDragOverlayTexture(GetDragOverlayMaterial(DRAG_OVERLAY_CORNERS.br), x + w - size, y + h - size, size, size)
end

local function DrawDragOverlayCenter(material, x, y, w, h)
	if (!material or material:IsError()) then
		return
	end

	local matW, matH = material:Width(), material:Height()

	if (matW <= 0 or matH <= 0) then
		return
	end

	local scale = math.min(w / matW, h / matH) * DRAG_OVERLAY_CENTER_SCALE
	local drawW = math.floor(matW * scale)
	local drawH = math.floor(matH * scale)
	local drawX = x + math.floor((w - drawW) * 0.5)
	local drawY = y + math.floor((h - drawH) * 0.5)

	DrawDragOverlayTexture(material, drawX, drawY, drawW, drawH)
end

local function PaintHavenInventoryDragOverlay(panel, x, y, w, h, state, bracketsOnly)
	local fillColor

	if (state == "success") then
		fillColor = ColorAlpha(derma.GetColor("Success", panel, Color(0, 200, 0)), 20)
	elseif (state == "error") then
		fillColor = ColorAlpha(derma.GetColor("Error", panel, Color(200, 0, 0)), 20)
	elseif (state == "warn") then
		fillColor = Color(255, 255, 0, 40)
	else
		fillColor = ColorAlpha(derma.GetColor("Info", panel, Color(0, 0, 200)), 20)
	end

	surface.SetDrawColor(fillColor)
	surface.DrawRect(x, y, w, h)
	DrawDragOverlayCorners(x, y, w, h)

	if (!bracketsOnly and state != "success" and DRAG_OVERLAY_CENTER[state]) then
		DrawDragOverlayCenter(GetDragOverlayMaterial(DRAG_OVERLAY_CENTER[state]), x, y, w, h)
	end
end

local function GetInventoryDropCell(invPanel, mouseX, mouseY, gridW, gridH)
	local iconSize = invPanel.iconSize

	if (!iconSize) then
		return
	end

	local dropX = math.ceil((mouseX - 4 - (gridW - 1) * iconSize) / iconSize)
	local dropY = math.ceil((mouseY - invPanel:GetPadding(2) - (gridH - 1) * iconSize) / iconSize)

	return dropX, dropY
end

local function RelinkInventorySlotItems(invPanel)
	if (!invPanel.slots or !invPanel.panels) then
		return
	end

	for _, icon in pairs(invPanel.panels) do
		if (!IsValid(icon) or !icon.gridX or !icon.gridY) then
			continue
		end

		local iconW = icon.gridW or 1
		local iconH = icon.gridH or 1

		icon.slots = {}

		for x = 0, iconW - 1 do
			for y = 0, iconH - 1 do
				local slot = invPanel.slots[icon.gridX + x] and invPanel.slots[icon.gridX + x][icon.gridY + y]

				if (IsValid(slot)) then
					slot.item = icon
					icon.slots[#icon.slots + 1] = slot
				end
			end
		end
	end
end

local function CanPlaceItemAt(invPanel, dropX, dropY, gridW, gridH, itemPanel)
	local inventory = ix.item.inventories[invPanel.invID]

	if (inventory) then
		local invWidth, invHeight = inventory:GetSize()

		if (dropX < 1 or dropY < 1 or
			dropX + gridW - 1 > invWidth or
		 dropY + gridH - 1 > invHeight) then
			return false
		end
	end

	local ignoreItem = itemPanel and itemPanel.itemTable

	for x = 0, gridW - 1 do
		for y = 0, gridH - 1 do
			local gx = dropX + x
			local gy = dropY + y

			if (!invPanel:IsEmpty(gx, gy, itemPanel)) then
				return false
			end

			if (inventory) then
				local existing = inventory:GetItemAt(gx, gy)

				if (existing and (!ignoreItem or existing.id != ignoreItem.id)) then
					return false
				end
			end

			if (invPanel.panels) then
				for _, icon in pairs(invPanel.panels) do
					if (!IsValid(icon) or icon == itemPanel or !icon.gridX or !icon.gridY) then
						continue
					end

					local iconW = icon.gridW or 1
					local iconH = icon.gridH or 1

					if (gx >= icon.gridX and gx < icon.gridX + iconW and
						gy >= icon.gridY and gy < icon.gridY + iconH) then
						return false
					end
				end
			end
		end
	end

	return true
end

ix.haven = ix.haven or {}
ix.haven.PaintDragOverlay = PaintHavenInventoryDragOverlay
ix.haven._inventoryBase = ix.haven._inventoryBase or {}

local function IsHavenDragPreviewInventory(panel)
	return IsValid(panel) and panel.invID != nil and (panel.bHavenInventoryStyle or panel.bCharSearchPanel)
end

function ix.haven.FindInventoryAtMouse()
	local mx, my = gui.MouseX(), gui.MouseY()

	local function panelContains(panel)
		if (!IsHavenDragPreviewInventory(panel)) then
			return false
		end

		local lx, ly = panel:ScreenToLocal(mx, my)

		return lx >= 0 and ly >= 0 and lx <= panel:GetWide() and ly <= panel:GetTall()
	end

	local candidates = {}
	local seen = {}

	local function addCandidate(panel)
		if (!IsHavenDragPreviewInventory(panel) or seen[panel]) then
			return
		end

		seen[panel] = true
		candidates[#candidates + 1] = panel
	end

	if (ix.haven.invShell and ix.haven.invShell.CollectMenuBagPanels) then
		for _, bag in ipairs(ix.haven.invShell.CollectMenuBagPanels()) do
			addCandidate(bag)
		end
	end

	if (IsValid(ix.gui.openedStorage)) then
		local storageView = ix.gui.openedStorage

		for _, child in pairs(storageView:GetChildren()) do
			if (IsValid(child) and child != storageView.storageBackdrop) then
				addCandidate(child)
			end
		end
	end

	if (IsValid(ix.gui.inv1)) then
		addCandidate(ix.gui.inv1)
	end

	-- Char-search main grids + nested bag panels (some are unparented popups).
	if (IsValid(ix.gui.charSearchFrame)) then
		local function collectSearchPanels(panel)
			if (!IsValid(panel)) then
				return
			end

			if (panel.bCharSearchPanel) then
				addCandidate(panel)
			end

			for _, child in ipairs(panel:GetChildren()) do
				collectSearchPanels(child)
			end
		end

		collectSearchPanels(ix.gui.charSearchFrame)
	end

	if (istable(ix.gui)) then
		for key, panel in pairs(ix.gui) do
			if (isstring(key) and string.sub(key, 1, 3) == "inv" and IsValid(panel) and panel.bCharSearchPanel) then
				addCandidate(panel)
			end
		end
	end

	for _, panel in ipairs(candidates) do
		if (panelContains(panel)) then
			return panel
		end
	end
end

--- Every open ixInventory panel currently showing this inventory id.
--- Char-search keeps duplicate views (search grids + bag popups) that Helix's
--- single ix.gui["inv"..id] lookup misses.
function ix.haven.ForEachInventoryPanel(invID, fn)
	if (!invID or !isfunction(fn)) then
		return
	end

	local seen = {}

	local function consider(panel)
		if (!IsValid(panel) or seen[panel] or panel.invID != invID) then
			return
		end

		seen[panel] = true
		fn(panel)
	end

	consider(ix.gui["inv" .. tostring(invID)])

	local character = LocalPlayer():GetCharacter()
	local mainInv = character and character:GetInventory()

	if (mainInv and mainInv:GetID() == invID) then
		consider(ix.gui.inv1)
		consider(ix.gui["inv1"])
	end

	if (ix.haven.invShell and ix.haven.invShell.CollectMenuBagPanels) then
		for _, bag in ipairs(ix.haven.invShell.CollectMenuBagPanels()) do
			consider(bag)
		end
	end

	if (IsValid(ix.gui.charSearchFrame)) then
		consider(ix.gui.charSearchFrame.searchMyInv)
		consider(ix.gui.charSearchFrame.searchTheirInv)

		local function walk(panel)
			if (!IsValid(panel)) then
				return
			end

			if (panel.bCharSearchPanel) then
				consider(panel)
			end

			for _, child in ipairs(panel:GetChildren()) do
				walk(child)
			end
		end

		walk(ix.gui.charSearchFrame)
	end

	if (istable(ix.gui)) then
		for key, panel in pairs(ix.gui) do
			if (isstring(key) and string.sub(key, 1, 3) == "inv") then
				consider(panel)
			end
		end
	end
end

local function HavenRemoveInventoryPanelIcon(panel, itemID)
	if (!IsValid(panel) or !panel.panels or !itemID) then
		return
	end

	local icon = panel.panels[itemID]
	panel.panels[itemID] = nil

	if (!IsValid(icon)) then
		return
	end

	-- Optimistic cross-inventory Move reparents the icon but leaves the source
	-- panel.panels[id] pointing at it. Destroying that ref would delete the icon
	-- from the destination grid (appear → vanish).
	if (icon:GetParent() != panel) then
		return
	end

	for _, slot in ipairs(icon.slots or {}) do
		if (IsValid(slot) and slot.item == icon) then
			slot.item = nil
		end
	end

	icon:Remove()
end

local function iconIsShown(panel, icon)
	if (!IsValid(icon) or !IsValid(panel)) then
		return false
	end

	if (icon:GetParent() != panel or !icon:IsVisible()) then
		return false
	end

	if (icon:GetWide() < 8 or icon:GetTall() < 8) then
		return false
	end

	local x, y = icon:GetPos()

	-- Occupies the drop grid while sitting outside the panel — looks empty, blocks placement.
	if (x + icon:GetWide() <= 0 or y + icon:GetTall() <= 0) then
		return false
	end

	if (x >= panel:GetWide() or y >= panel:GetTall()) then
		return false
	end

	return true
end

ix.haven = ix.haven or {}
ix.haven.IconIsShown = iconIsShown

local function HavenFindInventoryPanelIcon(panel, itemID)
	if (!IsValid(panel) or !itemID) then
		return
	end

	local icon = panel.panels and panel.panels[itemID]

	if (IsValid(icon) and icon:GetParent() == panel) then
		return icon
	end

	for _, child in ipairs(panel:GetChildren()) do
		if (IsValid(child) and (child.itemID == itemID or (child.itemTable and child.itemTable.id == itemID))) then
			return child
		end
	end
end

local function HavenAddInventoryPanelIcon(panel, item, x, y)
	if (!IsValid(panel) or !item or !item.id) then
		return
	end

	local existing = HavenFindInventoryPanelIcon(panel, item.id)

	if (IsValid(existing) and !iconIsShown(panel, existing)) then
		if (existing.slots) then
			for _, slot in ipairs(existing.slots) do
				if (IsValid(slot) and slot.item == existing) then
					slot.item = nil
				end
			end
		end

		existing:Remove()
		existing = nil

		if (panel.panels) then
			panel.panels[item.id] = nil
		end
	end

	if (IsValid(existing)) then
		panel.panels = panel.panels or {}
		panel.panels[item.id] = existing
		existing.itemID = item.id
		existing.itemTable = item
		existing.inventoryID = panel.invID

		if (existing.Move) then
			existing:Move(x, y, panel, true)
		end

		if (ix.itemforge and ix.itemforge.SyncInventoryIcon) then
			ix.itemforge.SyncInventoryIcon(existing, item, item.id)
		end

		return existing
	end

	if (item.ApplyGridOrientation) then
		item:ApplyGridOrientation()
	end

	-- Ensure multi-cell occupancy so AddIcon slot linking succeeds.
	local width = item.width or 1
	local height = item.height or 1
	local inventory = ix.item.inventories[panel.invID]

	if (inventory and inventory.slots) then
		for ox = 0, width - 1 do
			for oy = 0, height - 1 do
				local gx, gy = x + ox, y + oy
				inventory.slots[gx] = inventory.slots[gx] or {}
				inventory.slots[gx][gy] = item
			end
		end
	end

	local icon = panel:AddIcon(
		item.GetModel and item:GetModel() or item.model or "models/props_junk/popcan01a.mdl",
		x, y,
		width,
		height,
		item.GetSkin and item:GetSkin() or item.skin,
		item.GetBodygroups and item:GetBodygroups() or item.bodygroups
	)

	if (!IsValid(icon)) then
		return
	end

	if (ix.itemforge and ix.itemforge.BindItemTooltip) then
		ix.itemforge.BindItemTooltip(icon, item.id)
	else
		icon:SetHelixTooltip(function(tooltip)
			ix.hud.PopulateItemTooltip(tooltip, item)
		end)
	end

	icon.itemID = item.id
	panel.panels[item.id] = icon

	if (ix.itemforge and ix.itemforge.SyncInventoryIcon) then
		ix.itemforge.SyncInventoryIcon(icon, item, item.id)
	end

	return icon
end

--- Slot data is already on the client (drop overlay goes red) but the icon was never
--- drawn, or a live icon is parked off the grid. Rebuild from local slots — no server round trip.
function ix.haven.ForceInventoryIcons(panel)
	if (!IsValid(panel) or !panel.invID) then
		return
	end

	local inventory = ix.item.inventories[panel.invID]

	if (!inventory or !inventory.slots) then
		return
	end

	panel.panels = panel.panels or {}

	local seen = {}

	for x, column in pairs(inventory.slots) do
		if (!istable(column)) then
			continue
		end

		for y, item in pairs(column) do
			if (!istable(item) or !item.id or seen[item.id]) then
				continue
			end

			if ((item.gridX or x) != x or (item.gridY or y) != y) then
				continue
			end

			seen[item.id] = true

			local icon = panel.panels[item.id]

			if (iconIsShown(panel, icon)) then
				continue
			end

			HavenAddInventoryPanelIcon(panel, item, item.gridX or x, item.gridY or y)
		end
	end
end

-- Bump when receiver logic changes. Always re-bind net.Receive in PatchInventoryNetUI:
-- lua_refresh of Helix sh_item.lua reinstalls stock ixInventorySet/Remove/Move and steals
-- pickups until a full reconnect (old version guard skipped re-binding after first load).
-- Stock Set only writes ix.item.inventories[id]; if that object != character.vars.inv, the
-- item never appears in the client's inventory data (not just missing icons).
local HAVEN_INV_NET_UI_VERSION = 10
local havenInvNetReceivers = havenInvNetReceivers or {}

--- Make a bag/inventory panel show newly Set items (slots alone are not enough).
local function HavenEnsurePanelShowsItem(panel, inventory, item, x, y)
	if (!IsValid(panel) or !item) then
		return
	end

	-- Shell bags start PaintedManually while pending layout; force paint-ready
	-- so icons are not invisible. (No GetPaintedManually on Panel — use visibility.)
	local shellParent = IsValid(ix.gui.havenInventoryShell)
		and panel:GetParent() == ix.gui.havenInventoryShell
	local needsReady = panel._havenBagPendingLayout or (shellParent and !panel:IsVisible())

	if (needsReady) then
		panel._havenBagPendingLayout = nil

		if (ix.haven.invShell and ix.haven.invShell.SetBagPanelReady) then
			ix.haven.invShell.SetBagPanelReady(panel, true)
		else
			panel:SetVisible(true)
			panel:SetPaintedManually(false)
		end
	end

	local icon = HavenAddInventoryPanelIcon(panel, item, x, y)

	-- AddIcon can no-op if grid slots were not built yet — full rebuild recovers.
	if (!IsValid(icon) and inventory and panel.SetInventory) then
		panel:SetInventory(inventory)
		icon = panel.panels and panel.panels[item.id]
	end

	return icon
end

-- If a nested bag inventory was never Synced this session, create an empty client
-- shell from the bag item we already have so ixInventorySet can apply without a
-- full bag Sync (which was morphing unrelated item instances on the client).
local function HavenEnsureClientInventory(invID, owner)
	local inventory = ix.item.inventories[invID]

	if (inventory) then
		return inventory
	end

	local character = owner != 0 and ix.char.loaded[owner] or LocalPlayer():GetCharacter()

	if (!character or !character.GetInventory) then
		return nil
	end

	local function tryAttachFromBagItem(bagItem)
		if (!istable(bagItem)) then
			return nil
		end

		local nestedID = tonumber(bagItem.GetData and bagItem:GetData("id", nil) or nil)

		if (nestedID != invID) then
			return nil
		end

		local w = math.max(tonumber(bagItem.invWidth) or 1, 1)
		local h = math.max(tonumber(bagItem.invHeight) or 1, 1)
		local created = ix.inventory.Create(w, h, invID)

		created.slots = {}
		created.vars = created.vars or {}
		created.vars.isBag = bagItem.uniqueID

		if (created.SetOwner and character.GetID) then
			created:SetOwner(character:GetID())
		end

		character.vars.inv = character.vars.inv or {}

		local alreadyListed = false

		for _, inv in ipairs(character:GetInventory(true) or {}) do
			if (inv and inv.GetID and inv:GetID() == invID) then
				alreadyListed = true
				break
			end
		end

		if (!alreadyListed) then
			character.vars.inv[#character.vars.inv + 1] = created
		end

		return created
	end

	local mainInv = character:GetInventory()

	if (mainInv and mainInv.GetItems) then
		for _, bagItem in pairs(mainInv:GetItems(true) or {}) do
			local created = tryAttachFromBagItem(bagItem)

			if (created) then
				return created
			end
		end
	end

	for _, inv in ipairs(character:GetInventory(true) or {}) do
		if (!inv or !inv.GetItems) then
			continue
		end

		for _, bagItem in pairs(inv:GetItems(true) or {}) do
			local created = tryAttachFromBagItem(bagItem)

			if (created) then
				return created
			end
		end
	end

	return nil
end

local function HavenApplyInventorySet(invID, x, y, uniqueID, id, owner, data)
	local inventory = HavenEnsureClientInventory(invID, owner) or ix.item.inventories[invID]

	if (!inventory) then
		return false
	end

	local character = owner != 0 and ix.char.loaded[owner] or LocalPlayer():GetCharacter()

	if (character and owner != 0 and inventory.SetOwner) then
		inventory:SetOwner(owner)
	end

	-- Sets always land on ix.item.inventories[invID], but the UI and character:GetInventory()
	-- read character.vars.inv. If a Sync/rebuild left those pointing at different objects,
	-- the item is "in" one and invisible in the other until the character reloads.
	if (character and character.vars and istable(character.vars.inv)) then
		for index, listed in ipairs(character.vars.inv) do
			if (istable(listed) and listed.GetID and listed:GetID() == invID and listed != inventory) then
				character.vars.inv[index] = inventory
			end
		end
	end

	local item

	if (uniqueID != "" and id != 0) then
		-- Match Helix stock: always New(uniqueID, id). Preferring instances[id]
		-- kept a stale metatable when Sync/Set raced, so pickups showed as a
		-- recently-seen weapon while the server (and equip) stayed correct.
		item = ix.item.New(uniqueID, id)

		if (!item) then
			return false
		end

		item.invID = invID
		item.data = data or {}
		item.gridX = x
		item.gridY = y

		if (CLIENT and ix.itemforge and ix.itemforge.RebindForgeItemInstance) then
			item = ix.itemforge.RebindForgeItemInstance(item, uniqueID)
		end

		if (item.ApplyGridOrientation) then
			item:ApplyGridOrientation()
		end

		-- Expand full footprint even when no bag panel is open, so later drops
		-- cannot treat occupied cells as empty.
		ix.haven.SyncInventorySlotItem(inventory, x, y, item)

		-- Menu panel was SetInventory(character:GetInventory()). That object can
		-- differ from ix.item.inventories[id]. AddIcon reads the registry and
		-- drops the icon when the item was only written onto the other one.
		local registry = ix.item.inventories[invID]

		if (registry and registry != inventory) then
			ix.haven.SyncInventorySlotItem(registry, x, y, item)
		end

		if (character and character.GetInventory) then
			local listed = character:GetInventory()

			if (listed and listed != inventory and listed.GetID and listed:GetID() == invID) then
				ix.haven.SyncInventorySlotItem(listed, x, y, item)
			end
		end

		if (item.isBag) then
			local mainInv = character and character.GetInventory and character:GetInventory()

			MsgC(Color(120, 200, 255), string.format(
				"[ixInvSet] bag %s #%s -> inv %s (%d,%d) | main inv %s | sameObject=%s | slotHolds=%s\n",
				tostring(uniqueID), tostring(id), tostring(invID), x, y,
				tostring(mainInv and mainInv.GetID and mainInv:GetID()),
				tostring(mainInv == inventory),
				tostring(inventory.slots[x] and inventory.slots[x][y] == item)
			))
		end
	else
		inventory.slots[x] = inventory.slots[x] or {}
		inventory.slots[x][y] = nil
	end

	if (!item) then
		return true
	end

	local sawPanel = false
	local iconMissing = false

	ix.haven.ForEachInventoryPanel(invID, function(panel)
		sawPanel = true
		HavenEnsurePanelShowsItem(panel, inventory, item, x, y)

		if (!IsValid(panel.panels and panel.panels[item.id])) then
			iconMissing = true
		end
	end)

	-- Slot data is already local. Draw any icon that didn't land — do not Sync the inventory.
	local forceInvID = invID

	timer.Create("ixHavenForceIcons_" .. tostring(forceInvID), 0.05, 1, function()
		if (!ix.haven.ForEachInventoryPanel or !ix.haven.ForceInventoryIcons) then
			return
		end

		ix.haven.ForEachInventoryPanel(forceInvID, function(panel)
			ix.haven.ForceInventoryIcons(panel)
		end)
	end)

	-- Bag was open last session / marked in local state, but the panel is gone.
	-- Only reopen it while the inventory menu is actually up — never pop bag UI
	-- from a world pickup into a nested bag with inventory closed.
	-- Slot data is already synced above so the bag is correct when they open later.
	local inventoryUIOpen = IsValid(ix.gui.menu) and !ix.gui.menu.bClosing
		and (IsValid(ix.gui.havenInventoryShell) or IsValid(ix.gui.menuInventoryContainer))

	if (!sawPanel and inventoryUIOpen and ix.haven.bagUI) then
		local state = ix.haven.bagUI.GetLocalState and ix.haven.bagUI.GetLocalState()
		local bagMarkedOpen = false

		if (state and istable(state.open)) then
			for _, openID in ipairs(state.open) do
				if (tonumber(openID) == invID) then
					bagMarkedOpen = true
					break
				end
			end
		end

		if (bagMarkedOpen and ix.haven.bagUI.OpenMenuBag) then
			local character2 = LocalPlayer():GetCharacter()
			local mainInv = character2 and character2:GetInventory()

			if (mainInv) then
				for _, bagItem in pairs(mainInv:GetItems(true) or {}) do
					if (istable(bagItem) and tonumber(bagItem.GetData and bagItem:GetData("id")) == invID) then
						ix.haven.bagUI.OpenMenuBag(bagItem, true)

						ix.haven.ForEachInventoryPanel(invID, function(panel)
							HavenEnsurePanelShowsItem(panel, inventory, item, x, y)
						end)

						break
					end
				end
			end
		end
	end

	return true
end

local function PatchInventoryNetUI()
	ix.haven._inventoryNetUIVersion = HAVEN_INV_NET_UI_VERSION

	-- Re-bind every call. Stock Helix receivers are reinstalled on lua_refresh of sh_item.lua.
	-- Keep function identity so we can detect when Helix steals the receiver again.
	havenInvNetReceivers.ixInventorySet = function()
		local invID = net.ReadUInt(32)
		local x, y = net.ReadUInt(6), net.ReadUInt(6)
		local uniqueID = net.ReadString()
		local id = net.ReadUInt(32)
		local owner = net.ReadUInt(32)
		local data = net.ReadTable()

		-- Helix gated this on ix.char.loaded[owner], which fails for searchers
		-- viewing another character's inventory (slots never update, icons vanish).
		-- Bag Sets can also arrive before the nested inventory object exists — queue briefly.
		-- Dual-write into character.vars.inv so the ITEM itself exists after lua_refresh.
		if (!HavenApplyInventorySet(invID, x, y, uniqueID, id, owner, data)) then
			local queuedInvID, queuedX, queuedY = invID, x, y
			local queuedUniqueID, queuedID, queuedOwner, queuedData = uniqueID, id, owner, data

			timer.Create("ixHavenInvSetRetry_" .. tostring(queuedInvID) .. "_" .. tostring(queuedID), 0.05, 20, function()
				if (HavenApplyInventorySet(queuedInvID, queuedX, queuedY, queuedUniqueID, queuedID, queuedOwner, queuedData)) then
					timer.Remove("ixHavenInvSetRetry_" .. tostring(queuedInvID) .. "_" .. tostring(queuedID))
				end
			end)
		end
	end

	havenInvNetReceivers.ixInventoryRemove = function()
		local id = net.ReadUInt(32)
		local invID = net.ReadUInt(32)
		local inventory = ix.item.inventories[invID]

		if (!inventory) then
			return
		end

		inventory:Remove(id)

		-- Helix client Remove clears slots but leaves item.invID pointing at this inventory.
		-- That made bag/container panels refuse to close on world drop (invID still != 0).
		local item = ix.item.instances[id]

		if (item and item.invID == invID) then
			local stillHere = false

			if (inventory.GetItems) then
				for _, slotItem in pairs(inventory:GetItems(true) or {}) do
					if (slotItem and slotItem.id == id) then
						stillHere = true
						break
					end
				end
			end

			if (!stillHere) then
				item.invID = 0
			end
		end

		-- Keep character.vars.inv in sync when registry and char inventory are split after refresh.
		local character = LocalPlayer():GetCharacter()
		local mainInv = character and character:GetInventory()

		if (mainInv and mainInv:GetID() == invID and mainInv != inventory) then
			mainInv:Remove(id)
		end

		ix.haven.ForEachInventoryPanel(invID, function(panel)
			HavenRemoveInventoryPanelIcon(panel, id)
		end)

		-- Also hit Helix's inv1 alias when this is the local main inventory.
		if (mainInv and mainInv:GetID() == invID and IsValid(ix.gui.inv1)) then
			HavenRemoveInventoryPanelIcon(ix.gui.inv1, id)
		end

		item = ix.item.instances[id]

		if (!item) then
			return
		end

		-- Bags / containers / envelopes — close their window only if the item did not
		-- just move onto the equipment pane (equip used to feel like a world drop).
		local nestedInvID = item.GetData and tonumber(item:GetData("id", nil) or nil) or nil

		if (!nestedInvID and item.isBag and item.GetInventory) then
			local nested = item:GetInventory()
			nestedInvID = nested and nested:GetID() or nil
		end

		if (nestedInvID) then
			local bagPanel = ix.gui["inv" .. nestedInvID]
			local itemID = id

			-- Brief delay so inv→inv Moves/Sets can land before we decide this was a world drop.
			timer.Simple(0.12, function()
				if (!IsValid(bagPanel)) then
					return
				end

				local still = ix.item.instances[itemID]

				-- Equipped on the character panel — keep the bag open.
				if (still and still.panelID and tonumber(still.panelID) > 0) then
					return
				end

				-- Genuinely still sitting in some inventory's slots (moved, not dropped).
				if (still and still.invID and still.invID != 0) then
					local checkInv = ix.item.inventories[still.invID]

					if (checkInv and checkInv.GetItems) then
						for _, slotItem in pairs(checkInv:GetItems(true) or {}) do
							if (slotItem and slotItem.id == itemID) then
								return
							end
						end
					end
				end

				bagPanel:Remove()

				if (ix.haven.bagUI and ix.haven.bagUI.SetBagOpen) then
					ix.haven.bagUI.SetBagOpen(nestedInvID, false)
				end
			end)
		end
	end

	havenInvNetReceivers.ixInventoryMove = function()
		local invID = net.ReadUInt(32)
		local inventory = ix.item.inventories[invID]

		if (!inventory) then
			return
		end

		local itemID = net.ReadUInt(32)
		local oldX = net.ReadUInt(6)
		local oldY = net.ReadUInt(6)
		local x = net.ReadUInt(6)
		local y = net.ReadUInt(6)
		local item = ix.item.instances[itemID]

		if (item) then
			local previousX, previousY = item.gridX, item.gridY

			item.gridX = x
			item.gridY = y
			item.invID = inventory:GetID()

			if (item.ApplyGridOrientation) then
				item:ApplyGridOrientation()
			end

			local width, height = item.width or 1, item.height or 1
			local invW, invH = inventory:GetSize()

			if (x < 1 or y < 1 or x + width - 1 > invW or y + height - 1 > invH) then
				item.gridX, item.gridY = previousX, previousY

				if (item.ApplyGridOrientation) then
					item:ApplyGridOrientation()
				end

				return
			end

			for _, column in pairs(inventory.slots) do
				if (istable(column)) then
					for slotY, found in pairs(column) do
						if (found == item or (istable(found) and found.id == item.id)) then
							column[slotY] = nil
						end
					end
				end
			end

			for offsetX = 0, width - 1 do
				for offsetY = 0, height - 1 do
					local slotX = x + offsetX

					inventory.slots[slotX] = inventory.slots[slotX] or {}
					inventory.slots[slotX][y + offsetY] = item
				end
			end

			-- Dual-write into character.vars.inv when registry diverged after lua_refresh.
			local character = LocalPlayer():GetCharacter()
			local mainInv = character and character:GetInventory()

			if (mainInv and mainInv:GetID() == invID and mainInv != inventory) then
				for _, column in pairs(mainInv.slots or {}) do
					if (istable(column)) then
						for slotY, found in pairs(column) do
							if (found == item or (istable(found) and found.id == item.id)) then
								column[slotY] = nil
							end
						end
					end
				end

				for offsetX = 0, width - 1 do
					for offsetY = 0, height - 1 do
						local slotX = x + offsetX

						mainInv.slots[slotX] = mainInv.slots[slotX] or {}
						mainInv.slots[slotX][y + offsetY] = item
					end
				end
			end
		end

		ix.haven.ForEachInventoryPanel(invID, function(panel)
			local icon = panel.panels and panel.panels[itemID]

			if (IsValid(icon) and icon.Move) then
				icon:Move(x, y, panel, true)
			end
		end)

		if (item and ix.item.RefreshRotatedIcon) then
			ix.item.RefreshRotatedIcon(item)
		end
	end

	net.Receive("ixInventorySet", havenInvNetReceivers.ixInventorySet)
	net.Receive("ixInventoryRemove", havenInvNetReceivers.ixInventoryRemove)
	net.Receive("ixInventoryMove", havenInvNetReceivers.ixInventoryMove)
end

local function EnsureHavenInventoryNetReceivers()
	if (SERVER) then
		return
	end

	if (!havenInvNetReceivers.ixInventorySet) then
		PatchInventoryNetUI()
		return
	end

	local receivers = net.Receivers or {}

	-- GMod lowercases net message names in Receivers.
	if (receivers["ixinventoryset"] != havenInvNetReceivers.ixInventorySet
		or receivers["ixinventoryremove"] != havenInvNetReceivers.ixInventoryRemove
		or receivers["ixinventorymove"] != havenInvNetReceivers.ixInventoryMove) then
		net.Receive("ixInventorySet", havenInvNetReceivers.ixInventorySet)
		net.Receive("ixInventoryRemove", havenInvNetReceivers.ixInventoryRemove)
		net.Receive("ixInventoryMove", havenInvNetReceivers.ixInventoryMove)
	end
end

local function ScheduleHavenInventoryNetReclaim()
	if (SERVER) then
		return
	end

	EnsureHavenInventoryNetReceivers()

	-- Helix sh_item.lua often finishes after our OnReloaded; reclaim on a short cascade.
	for _, delay in ipairs({0, 0.05, 0.25, 1.0, 2.0}) do
		timer.Simple(delay, EnsureHavenInventoryNetReceivers)
	end

	timer.Create("ixHavenInvNetReclaim", 2, 0, EnsureHavenInventoryNetReceivers)
end

local HAVEN_INV_PATCH_VERSION = 13

local function GetInventoryTitleBandHeight()
	surface.SetFont(INV_SLOT_FONT)

	return select(2, surface.GetTextSize("W@")) + INV_TITLE_PAD_EXTRA
end

local function EnsureHavenInventoryTitleLayout(panel)
	if (!panel.bHavenInventoryStyle) then
		return
	end

	if (panel.havenTitle and panel.havenTitle != "") then
		local left, top, right, bottom = panel:GetDockPadding()
		local titleHeight = GetInventoryTitleBandHeight()

		if (top != titleHeight) then
			panel:DockPadding(left, titleHeight, right, bottom)

			if (panel.RebuildItems and isnumber(panel.gridW) and isnumber(panel.gridH) and panel.slots) then
				panel:RebuildItems()
			end
		end
	end
end

local function ApplyHavenInventoryTitle(panel, text)
	if (!panel.bHavenInventoryStyle or !IsValid(panel.lblTitle)) then
		return
	end

	if (text == nil) then
		text = panel:GetTitle()
	end

	if (text == nil or text == "") then
		return
	end

	panel.havenTitle = text
	panel.lblTitle:SetText("")
	panel.lblTitle:SetVisible(false)
	EnsureHavenInventoryTitleLayout(panel)
end

local function IsMultiSlotItemIcon(itemIcon)
	if (!IsValid(itemIcon)) then
		return false
	end

	return (itemIcon.gridW or 1) > 1 or (itemIcon.gridH or 1) > 1
end

local function GetInventoryGridBounds(panel)
	if (!panel.gridW or !panel.gridH or !panel.iconSize) then
		return
	end

	local x = INV_GRID_OFFSET_X
	local y = panel:GetPadding(2)
	local w = panel.gridW * panel.iconSize
	local h = panel.gridH * panel.iconSize

	return x, y, w, h
end

local function DrawCornerBrackets(x, y, w, h, col, len, thick)
	len = len or INV_BRACKET_LEN
	thick = thick or INV_BRACKET_THICK
	surface.SetDrawColor(col)

	surface.DrawRect(x, y, len, thick)
	surface.DrawRect(x, y, thick, len)

	surface.DrawRect(x + w - len, y, len, thick)
	surface.DrawRect(x + w - thick, y, thick, len)

	surface.DrawRect(x, y + h - thick, len, thick)
	surface.DrawRect(x, y + h - len, thick, len)

	surface.DrawRect(x + w - len, y + h - thick, len, thick)
	surface.DrawRect(x + w - thick, y + h - len, thick, len)
end

--- Parallel diagonals clipped by the panel. Drawn on slot cells (under item icons).
local function DrawOccupiedSlotHatch(width, height)
	local spacing = INV_OCCUPIED_HATCH_SPACING_DEFAULT
	local opacityPct = INV_OCCUPIED_HATCH_OPACITY_DEFAULT

	if (ix.option and ix.option.Get) then
		spacing = tonumber(ix.option.Get("inventorySlotHatchingSpacing", spacing)) or spacing
		opacityPct = tonumber(ix.option.Get("inventorySlotHatchingOpacity", opacityPct)) or opacityPct
	end

	spacing = math.Clamp(math.floor(spacing), INV_OCCUPIED_HATCH_SPACING_MIN, INV_OCCUPIED_HATCH_SPACING_MAX)
	opacityPct = math.Clamp(math.floor(opacityPct), 0, 100)

	if (opacityPct <= 0) then
		return
	end

	local alpha = math.floor(255 * (opacityPct / 100))
	local passes = math.max(1, math.floor(tonumber(INV_OCCUPIED_HATCH_PASSES) or 1))

	surface.SetDrawColor(INV_OCCUPIED_HATCH_R, INV_OCCUPIED_HATCH_G, INV_OCCUPIED_HATCH_B, alpha)

	-- Offset 1px passes thicken the stroke without chunky DrawRect bars.
	for pass = 0, passes - 1 do
		local ox = pass

		for i = -height, width, spacing do
			surface.DrawLine(i + ox, 0, i + height + ox, height)
		end
	end
end

local function PaintHavenInventoryGridFrame(panel)
	local gx, gy, gw, gh = GetInventoryGridBounds(panel)

	if (!gx) then
		return
	end

	local inset = INV_FRAME_INSET

	gx = gx + inset
	gy = gy + inset
	gw = math.max(0, gw - inset * 2)
	gh = math.max(0, gh - inset * 2)

	local lineColor = GetHavenInvColor()

	surface.SetDrawColor(lineColor)
	surface.DrawOutlinedRect(gx, gy, gw, gh)
	DrawCornerBrackets(gx, gy, gw, gh, lineColor)
end

local function PaintHavenInventoryBackground(panel, w, h)
	surface.SetDrawColor(INV_BG)
	surface.DrawRect(0, 0, w, h)

	local title = panel.havenTitle

	if (title and title != "") then
		local bandHeight = panel:GetPadding(2)

		surface.SetFont(INV_SLOT_FONT)
		surface.SetTextColor(GetHavenInvColor())

		local titleText = string.upper(title)
		local _, textHeight = surface.GetTextSize(titleText)

		surface.SetTextPos(
			INV_TITLE_PAD_X,
			math.max(0, math.floor(bandHeight * 0.5 - textHeight * 0.5))
		)
		surface.DrawText(titleText)
	end
end

local function PaintHavenInventoryOverlay(panel, w, h)
	local inset = INV_FRAME_INSET
	local frameW = math.max(0, w - inset * 2)
	local frameH = math.max(0, h - inset * 2)
	local lineColor = GetHavenInvColor()

	surface.SetDrawColor(lineColor)
	surface.DrawOutlinedRect(inset, inset, frameW, frameH)
	DrawCornerBrackets(inset, inset, frameW, frameH, lineColor)
end

local function PaintHavenInventoryChrome(panel, w, h)
	PaintHavenInventoryGridFrame(panel)
	PaintHavenInventoryOverlay(panel, w, h)
end

local function CaptureHelixInventoryBase(invMeta)
	if (invMeta._havenPatchVersion == HAVEN_INV_PATCH_VERSION or invMeta.PaintOver == ix.haven.InventoryPaintOver) then
		return
	end

	ix.haven._inventoryBase.Init = invMeta.Init
	ix.haven._inventoryBase.SetTitle = invMeta.SetTitle
	ix.haven._inventoryBase.SetInventory = invMeta.SetInventory
	ix.haven._inventoryBase.Paint = invMeta.Paint
	ix.haven._inventoryBase.PaintOver = invMeta.PaintOver
	ix.haven._inventoryBase.BuildSlots = invMeta.BuildSlots
	ix.haven._inventoryBase.PaintDragPreview = invMeta.PaintDragPreview
	ix.haven._inventoryBase.PaintManual = invMeta.PaintManual

	if (!ix.haven._inventoryBase.PaintManual) then
		local dframeMeta = vgui.GetControlTable("DFrame")
		ix.haven._inventoryBase.PaintManual = dframeMeta and dframeMeta.PaintManual
	end

	ix.haven._inventoryBase.ReceiveDrop = invMeta.ReceiveDrop

	if (!ix.haven._inventoryBase.ShowCloseButton) then
		local dframeMeta = vgui.GetControlTable("DFrame")

		ix.haven._inventoryBase.ShowCloseButton = invMeta.ShowCloseButton or (dframeMeta and dframeMeta.ShowCloseButton)
	end
end

function ix.haven.InventoryShowCloseButton(self, show)
	if (ix.haven._inventoryBase.ShowCloseButton) then
		ix.haven._inventoryBase.ShowCloseButton(self, show)
	end

	-- DFrame:ShowCloseButton shows minimize and maximize along with close.
	-- Helix's skin paints those two as nothing. The spawnmenu skin does not.
	if (IsValid(self.btnMinim)) then
		self.btnMinim:SetVisible(false)
		self.btnMinim:SetMouseInputEnabled(false)
	end

	if (IsValid(self.btnMaxim)) then
		self.btnMaxim:SetVisible(false)
		self.btnMaxim:SetMouseInputEnabled(false)
	end

	if (show and ix.haven.invShell) then
		ix.haven.invShell.ApplyInventoryCloseButtonLayout(self)
	end
end

function ix.haven.RefreshInventoryGridLayout(panel)
	if (!IsValid(panel) or !panel.bHavenInventoryStyle) then
		return
	end

	if (panel.havenTitle and panel.havenTitle != "") then
		EnsureHavenInventoryTitleLayout(panel)

		return
	end

	-- Keep Helix's symmetric SetTitle(nil) padding (5,5,5,5). Zeroing only the top
	-- breaks PerformLayout's iconSize math (height - top + bottom) and desyncs slots
	-- from icons unless RebuildItems runs after every padding change.
	panel:SetTitle(nil)

	if (panel.gridW and panel.gridH and panel.SetGridSize) then
		panel:SetGridSize(panel.gridW, panel.gridH)

		if (panel.RebuildItems) then
			panel:RebuildItems()
		end
	end
end

function ix.haven.InventoryInit(self, ...)
	self.bHavenInventoryStyle = true
	ix.haven._inventoryBase.Init(self, ...)
	self:SetPaintBackgroundEnabled(false)
end

function ix.haven.InventoryPaint(self, width, height)
	if (self.bHavenInventoryStyle and self.bHavenStorageNoBackground) then
		local title = self.havenTitle

		if (title and title != "") then
			local bandHeight = self:GetPadding(2)

			surface.SetFont(INV_SLOT_FONT)
			surface.SetTextColor(GetHavenInvColor())

			local titleText = string.upper(title)
			local _, textHeight = surface.GetTextSize(titleText)

			surface.SetTextPos(
				INV_TITLE_PAD_X,
				math.max(0, math.floor(bandHeight * 0.5 - textHeight * 0.5))
			)
			surface.DrawText(titleText)
		end

		return
	end

	if (self.bHavenInventoryStyle) then
		PaintHavenInventoryBackground(self, width, height)
		return
	end

	if (ix.haven._inventoryBase.Paint) then
		ix.haven._inventoryBase.Paint(self, width, height)
	end
end

function ix.haven.GetInventoryItemModel(item)
	if (!item) then
		return "models/props_junk/popcan01a.mdl"
	end

	if (isfunction(item.GetModel)) then
		local model = item:GetModel()

		if (isstring(model) and model != "") then
			return model
		end
	end

	if (isstring(item.model) and item.model != "") then
		return item.model
	end

	return "models/props_junk/popcan01a.mdl"
end

function ix.haven.ResolveInventorySlotItem(data)
	if (!istable(data) or !data.id) then
		return
	end

	local function isRenderableItem(item)
		return item and isfunction(item.GetID) and isfunction(item.GetModel)
	end

	local item = ix.item.instances[data.id]
	local uniqueID = data.uniqueID or (item and item.uniqueID)

	-- Slot / net data wins over a stale instances[id] with the wrong uniqueID.
	if (uniqueID and uniqueID != "" and item and item.uniqueID and item.uniqueID != uniqueID) then
		item = nil
	end

	if (isRenderableItem(item) and (!uniqueID or item.uniqueID == uniqueID)) then
		if (CLIENT and ix.itemforge and ix.itemforge.RebindForgeItemInstance) then
			return ix.itemforge.RebindForgeItemInstance(item)
		end

		return item
	end

	if (isRenderableItem(data) and (!uniqueID or data.uniqueID == uniqueID)) then
		if (CLIENT and ix.itemforge and ix.itemforge.RebindForgeItemInstance) then
			return ix.itemforge.RebindForgeItemInstance(data)
		end

		return data
	end

	if (uniqueID and uniqueID != "" and ix.item and ix.item.New) then
		if (ix.itemforge and ix.itemforge.TryEnsureForgeItemDef) then
			ix.itemforge.TryEnsureForgeItemDef(uniqueID)
		elseif (ix.itemforge and ix.itemforge.EnsureForgeItemStub) then
			ix.itemforge.EnsureForgeItemStub(uniqueID)
		end

		if (item and item.uniqueID == uniqueID and !isfunction(item.GetID)) then
			local stockItem = ix.item.list[uniqueID]

			if (stockItem) then
				setmetatable(item, {
					__index = stockItem,
					__eq = stockItem.__eq,
					__tostring = stockItem.__tostring
				})
			else
				ix.item.instances[data.id] = nil
				item = nil
			end
		end

		if (!isRenderableItem(item) or (item.uniqueID and item.uniqueID != uniqueID)) then
			item = ix.item.New(uniqueID, data.id)
		end

		if (item and istable(data.data)) then
			item.data = data.data
		end

		if (isRenderableItem(item)) then
			if (CLIENT and ix.itemforge and ix.itemforge.RebindForgeItemInstance) then
				return ix.itemforge.RebindForgeItemInstance(item)
			end

			return item
		end
	end
end

function ix.haven.SyncInventorySlotItem(inventory, x, y, item)
	if (!inventory or !inventory.slots or !item or !isfunction(item.GetID)) then
		return
	end

	if (item.ApplyGridOrientation) then
		item:ApplyGridOrientation()
	end

	item.gridX = item.gridX or x
	item.gridY = item.gridY or y

	-- Only the origin cell should expand the footprint. Other occupied cells
	-- are the same item and must not be treated as a second origin.
	if (item.gridX != x or item.gridY != y) then
		return
	end

	local width = math.max(tonumber(item.width) or 1, 1)
	local height = math.max(tonumber(item.height) or 1, 1)
	local invW, invH = inventory:GetSize()

	for offsetX = 0, width - 1 do
		for offsetY = 0, height - 1 do
			local slotX, slotY = x + offsetX, y + offsetY

			if (slotX < 1 or slotY < 1 or slotX > invW or slotY > invH) then
				continue
			end

			local slotItem = inventory.slots[slotX] and inventory.slots[slotX][slotY]

			if (slotItem and slotItem != item and !(istable(slotItem) and slotItem.id == item.id)) then
				continue
			end

			inventory.slots[slotX] = inventory.slots[slotX] or {}
			inventory.slots[slotX][slotY] = item
		end
	end
end

function ix.haven.InventorySetInventoryCore(self, inventory, bFitParent)
	if (!inventory or !inventory.slots) then
		return
	end

	local invWidth, invHeight = inventory:GetSize()
	self.invID = inventory:GetID()

	local character = LocalPlayer():GetCharacter()
	local mainInventory = character and character:GetInventory()

	-- Char-search / standalone panels must not join inv1.childPanels or they become
	-- invisible (PaintedManually) and can corrupt the local bag shell layout.
	-- Shell bags are real windows. Registering them as inv1 children makes the
	-- main inventory's removal close them a frame after the menu opens.
	local bagParent = self:GetParent()
	local shellBag = IsValid(ix.gui.havenInventoryShell) and bagParent == ix.gui.havenInventoryShell

	if (self.bCharSearchPanel or self.bStandaloneInventory or shellBag) then
		-- Size comes from SetGridSize below.
	elseif (IsValid(ix.gui.inv1) and ix.gui.inv1.childPanels and inventory != mainInventory) then
		self:SetIconSize(ix.gui.inv1:GetIconSize())
		self:SetPaintedManually(true)
		self.bNoBackgroundBlur = true

		ix.gui.inv1.childPanels[#ix.gui.inv1.childPanels + 1] = self
	elseif (bFitParent) then
		self:FitParent(invWidth, invHeight)
	else
		self:SetSize(self.iconSize, self.iconSize)
	end

	self:SetGridSize(invWidth, invHeight)

	for x, items in pairs(inventory.slots) do
		for y, data in pairs(items) do
			local item = ix.haven.ResolveInventorySlotItem(data)

			if (!item or !isfunction(item.GetID)) then
				continue
			end

			ix.haven.SyncInventorySlotItem(inventory, x, y, item)

			-- Old Helix drew an icon for any occupied slot. Skipping when gridX was
			-- never set (stock Sync/Set only wrote the cell) left the item in the
			-- data and off the panel.
			if (!isnumber(item.gridX) or !isnumber(item.gridY)) then
				item.gridX = x
				item.gridY = y
			end

			if (item.gridX != x or item.gridY != y) then
				continue
			end

			local itemID = item:GetID()

			if (CLIENT and ix.itemforge and ix.itemforge.RebindForgeItemInstance) then
				item = ix.itemforge.RebindForgeItemInstance(item)
			end

			if (IsValid(self.panels[itemID])) then
				local icon = self.panels[itemID]
				local keepIcon = true

				if (CLIENT and ix.itemforge and ix.itemforge.SyncInventoryIcon) then
					keepIcon = ix.itemforge.SyncInventoryIcon(icon, item, itemID)
				end

				-- Never drop the live icon when the grid size disagrees. That
				-- removed forged items on the client while the server still had them.
				if (keepIcon) then
					local itemW = item.width or 1
					local itemH = item.height or 1

					if (icon.gridX != x or icon.gridY != y or icon.gridW != itemW or icon.gridH != itemH) then
						local iconSize = self.iconSize or 64

						icon.gridX = x
						icon.gridY = y
						icon.gridW = itemW
						icon.gridH = itemH
						icon:SetSize(itemW * iconSize, itemH * iconSize)
						icon:SetPos((x - 1) * iconSize + 4, (y - 1) * iconSize + self:GetPadding(2))
					end

					if (ix.item.SetupRotatedIcon) then
						ix.item.SetupRotatedIcon(icon, item)
					end
				end

				continue
			end

			local skin = isfunction(item.GetSkin) and item:GetSkin() or item.skin or 0
			local bodygroups = isfunction(item.GetBodygroups) and item:GetBodygroups() or item.bodygroups

			local icon = self:AddIcon(
				ix.haven.GetInventoryItemModel(item),
				x, y,
				item.width or 1,
				item.height or 1,
				skin,
				bodygroups
			)

			if (IsValid(icon)) then
				if (CLIENT and ix.itemforge and ix.itemforge.BindItemTooltip) then
					ix.itemforge.BindItemTooltip(icon, itemID)
				else
					icon:SetHelixTooltip(function(tooltip)
						ix.hud.PopulateItemTooltip(tooltip, item)
					end)
				end

				self.panels[itemID] = icon
			end
		end
	end
end

function ix.haven.InventorySetInventory(self, inventory, bFitParent)
	ix.haven.InventorySetInventoryCore(self, inventory, bFitParent)

	if (self.bHavenInventoryStyle and (!self.havenTitle or self.havenTitle == "")) then
		local invShell = ix.haven.invShell
		local deferRefresh = invShell and (invShell._inventorySetupActive
			or (invShell.HasPendingBagLayout and invShell.HasPendingBagLayout()))

		if (!deferRefresh) then
			ix.haven.RefreshInventoryGridLayout(self)
		end
	end

	if (self.bHavenInventoryStyle and self.havenTitle and self.havenTitle != "") then
		EnsureHavenInventoryTitleLayout(self)
	end

	if (self.bHavenInventoryStyle and IsValid(ix.gui.menuInventoryContainer)) then
		local parent = self:GetParent()
		local client = LocalPlayer()
		local character = IsValid(client) and client.GetCharacter and client:GetCharacter()
		local mainInventory = character and character:GetInventory()

		if (IsValid(parent) and parent == ix.gui.menuInventoryContainer and mainInventory and self.invID != mainInventory:GetID()) then
			self:SetPaintedManually(false)

			if (IsValid(ix.gui.inv1) and ix.gui.inv1.childPanels) then
				for index, childPanel in ipairs(ix.gui.inv1.childPanels) do
					if (childPanel == self) then
						table.remove(ix.gui.inv1.childPanels, index)
						break
					end
				end
			end

			if (ix.haven.invShell and ix.haven.invShell.IsBagInventoryPanel(self)) then
				ix.haven.invShell.SetupBagPanel(self)
			end
		end
	end

	if (self.bHavenInventoryStyle and IsValid(ix.gui.openedStorage)) then
		local storageView = ix.gui.openedStorage
		local parent = self:GetParent()

		if (IsValid(parent) and parent == storageView and self != storageView.storageInventory and self != storageView.playerInventoryPanel) then
			self:SetPaintedManually(false)
			self:SetDraggable(false)
			self:SetSizable(false)

			if (IsValid(ix.gui.inv1) and ix.gui.inv1.childPanels) then
				for index, childPanel in ipairs(ix.gui.inv1.childPanels) do
					if (childPanel == self) then
						table.remove(ix.gui.inv1.childPanels, index)
						break
					end
				end
			end

			if (ix.haven.invShell) then
				ix.haven.invShell.ApplyInventoryCloseButtonLayout(self)
				ix.haven.invShell.SetupStorageBagPanel(self)
			end
		end
	end
end

function ix.haven.InventorySetTitle(self, text)
	ix.haven._inventoryBase.SetTitle(self, text)

	if (!self.bHavenInventoryStyle) then
		return
	end

	if (text == nil) then
		self.havenTitle = nil

		if (self.gridW and self.gridH) then
			self:SetGridSize(self.gridW, self.gridH)
		end

		return
	end

	ApplyHavenInventoryTitle(self, text)

	if (ix.haven.invShell) then
		ix.haven.invShell.ApplyInventoryCloseButtonLayout(self)

		if (ix.haven.invShell.IsBagInventoryPanel(self) and ix.haven.invShell.BagPanelNeedsLayoutSetup(self)) then
			ix.haven.invShell.SetupBagPanel(self)
		end
	end
end

function ix.haven.InventoryPaintOver(self, width, height)
	local itemPanel = (dragndrop.GetDroppable() or {})[1]

	if (IsValid(itemPanel) and itemPanel.GetItemTable and dragndrop.IsDragging()) then
		if (ix.haven.FindInventoryAtMouse() == self) then
			self:PaintDragPreview(width, height, 0, 0, itemPanel)
		end
	elseif (ix.haven._inventoryBase.PaintOver) then
		ix.haven._inventoryBase.PaintOver(self, width, height)
	end

	if (self.bHavenInventoryStyle) then
		if (self.bHavenStorageNoBackground) then
			PaintHavenInventoryGridFrame(self, width, height)
			return
		end

		PaintHavenInventoryChrome(self, width, height)
	end
end

function ix.haven.InventoryPaintManual(self, maintainDepth)
	local paintManual = ix.haven._inventoryBase.PaintManual

	if (!paintManual) then
		local dframeMeta = vgui.GetControlTable("DFrame")
		paintManual = dframeMeta and dframeMeta.PaintManual
	end

	if (paintManual) then
		return paintManual(self, maintainDepth)
	end
end

function ix.haven.InventoryBuildSlots(self, ...)
	if (ix.haven._inventoryBase.BuildSlots) then
		ix.haven._inventoryBase.BuildSlots(self, ...)
	end

	RelinkInventorySlotItems(self)

	if (!self.bHavenInventoryStyle or !self.slots) then
		return
	end

	for x = 1, self.gridW or 0 do
		local row = self.slots[x]

		if (!row) then
			continue
		end

		for y = 1, self.gridH or 0 do
			local slot = row[y]

			if (IsValid(slot)) then
				slot:SetPaintBackground(false)
			end
		end
	end
end

function ix.haven.InventoryPaintDragPreview(self, width, height, mouseX, mouseY, itemPanel)
	local iconSize = self.iconSize
	local item = itemPanel.GetItemTable and itemPanel:GetItemTable()
	local useHavenOverlay = self.bHavenInventoryStyle or self.bCharSearchPanel

	if (!item or !iconSize) then
		if (ix.haven._inventoryBase.PaintDragPreview) then
			ix.haven._inventoryBase.PaintDragPreview(self, width, height, mouseX, mouseY, itemPanel)
		end

		return
	end

	if (useHavenOverlay) then
		mouseX, mouseY = self:ScreenToLocal(gui.MouseX(), gui.MouseY())
	end

	local gridW, gridH = itemPanel.gridW or item.width or 1, itemPanel.gridH or item.height or 1

	if (itemPanel.GetPendingGridSize) then
		gridW, gridH = itemPanel:GetPendingGridSize()
	end
	local previewW = gridW * iconSize
	local previewH = gridH * iconSize
	local dropX, dropY = GetInventoryDropCell(self, mouseX, mouseY, gridW, gridH)
	local hoveredPanel = vgui.GetHoveredPanel()

	if (IsValid(hoveredPanel) and hoveredPanel != itemPanel and hoveredPanel.GetItemTable) then
		local hoveredItem = hoveredPanel:GetItemTable()

		if (hoveredItem) then
			local info = hoveredItem.functions.combine

			if (info and info.OnCanRun and info.OnCanRun(hoveredItem, {item.id}) != false) then
				local combineX = hoveredPanel.x
				local combineY = hoveredPanel.y
				local combineW = hoveredPanel:GetWide()
				local combineH = hoveredPanel:GetTall()

				if (useHavenOverlay) then
					PaintHavenInventoryDragOverlay(self, combineX, combineY, combineW, combineH, "combine")
				else
					surface.SetDrawColor(ColorAlpha(derma.GetColor("Info", self, Color(200, 0, 0)), 20))
					surface.DrawRect(combineX, combineY, combineW, combineH)
				end

				self.combineItem = hoveredItem

				return
			end
		end
	end

	self.combineItem = nil

	if (!dropX or !dropY) then
		return
	end

	local bEmpty = CanPlaceItemAt(self, dropX, dropY, gridW, gridH, itemPanel)
	local previewX = (dropX - 1) * iconSize + 4
	local previewY = (dropY - 1) * iconSize + self:GetPadding(2)
	local previewState = bEmpty and "success" or "error"

	if (useHavenOverlay) then
		PaintHavenInventoryDragOverlay(self, previewX, previewY, previewW, previewH, previewState)
	else
		local previewColor = ColorAlpha(derma.GetColor(bEmpty and "Success" or "Error", self, Color(200, 0, 0)), 20)

		surface.SetDrawColor(previewColor)
		surface.DrawRect(previewX, previewY, previewW, previewH)
	end
end

function ix.haven.InventoryReceiveDrop(self, panels, bDropped, menuIndex, x, y)
	local panel = panels[1]

	if (!IsValid(panel)) then
		self.previewPanel = nil
		return
	end

	if (bDropped) then
		local inventory = ix.item.inventories[self.invID]
		local item = panel.GetItemTable and panel:GetItemTable()
		local gridW, gridH = panel.gridW or (item and item.width) or 1, panel.gridH or (item and item.height) or 1

		if (panel.GetPendingGridSize) then
			gridW, gridH = panel:GetPendingGridSize()
		end
		local mouseX, mouseY = self:ScreenToLocal(gui.MouseX(), gui.MouseY())
		local dropX, dropY = GetInventoryDropCell(self, mouseX, mouseY, gridW, gridH)

		if (inventory and panel.OnDrop and dropX and dropY) then
			if (CanPlaceItemAt(self, dropX, dropY, gridW, gridH, panel) or self.combineItem) then
				panel:OnDrop(true, self, inventory, dropX, dropY)
			end
		end

		self.previewPanel = nil
		self.combineItem = nil
		return
	end

	if (ix.haven._inventoryBase.ReceiveDrop) then
		ix.haven._inventoryBase.ReceiveDrop(self, panels, bDropped, menuIndex, x, y)
	else
		self.previewPanel = panel
		self.previewX = x
		self.previewY = y
	end
end

function ix.haven.ItemIconPaint(self, width, height)
	self:ExtraPaint(width, height)
end

local function PatchInventoryVisuals()
	PatchInventoryNetUI()

	local skin = derma.GetNamedSkin("helix")

	if (skin and skin._havenInventoryPatchVersion != HAVEN_INV_PATCH_VERSION) then
		local oldPaintFrame = skin.PaintFrame
		local oldPaintBaseFrame = skin.PaintBaseFrame

		function skin:PaintInventorySlot(panel, width, height)
			local itemIcon = panel.item
			local occupied = IsValid(itemIcon)
			local lineColor

			if (occupied) then
				-- Slot panels sit under item icons (z = -999), so hatch reads through gaps.
				DrawOccupiedSlotHatch(width, height)

				if (IsMultiSlotItemIcon(itemIcon)) then
					lineColor = HavenInvLine(INV_LINE_MULTI_OCCUPIED_ALPHA)
				else
					lineColor = HavenInvLine(INV_LINE_OCCUPIED_ALPHA)
				end
			else
				lineColor = GetHavenInvColor()
			end

			surface.SetDrawColor(lineColor)
			surface.DrawOutlinedRect(0, 0, width, height)

			if (occupied) then
				DrawCornerBrackets(
					0, 0, width, height, GetHavenInvColor(),
					INV_SLOT_BRACKET_LEN, INV_SLOT_BRACKET_THICK
				)
			end
		end

		function skin:PaintFrame(panel)
			if (IsValid(panel) and panel.bHavenInventoryStyle) then
				return
			end

			return oldPaintFrame(self, panel)
		end

		function skin:PaintBaseFrame(panel, width, height)
			if (IsValid(panel) and panel.bHavenInventoryStyle) then
				return
			end

			if (oldPaintBaseFrame) then
				return oldPaintBaseFrame(self, panel, width, height)
			end
		end

		skin._havenInventoryPatchVersion = HAVEN_INV_PATCH_VERSION
	end

	local invMeta = vgui.GetControlTable("ixInventory")

	if (!invMeta) then
		return false, false
	end

	if (invMeta.ReceiveDrop == ix.haven.InventoryReceiveDrop) then
		if (invMeta.ShowCloseButton != ix.haven.InventoryShowCloseButton) then
			invMeta.ShowCloseButton = ix.haven.InventoryShowCloseButton
		end

		return true, false
	end

	CaptureHelixInventoryBase(invMeta)

	invMeta.Init = ix.haven.InventoryInit
	invMeta.Paint = ix.haven.InventoryPaint
	invMeta.SetInventory = ix.haven.InventorySetInventory
	invMeta.SetTitle = ix.haven.InventorySetTitle
	invMeta.PaintOver = ix.haven.InventoryPaintOver
	invMeta.PaintManual = ix.haven.InventoryPaintManual
	invMeta.BuildSlots = ix.haven.InventoryBuildSlots
	invMeta.PaintDragPreview = ix.haven.InventoryPaintDragPreview
	invMeta.ReceiveDrop = ix.haven.InventoryReceiveDrop
	invMeta.ShowCloseButton = ix.haven.InventoryShowCloseButton
	invMeta._havenPatchVersion = HAVEN_INV_PATCH_VERSION

	local itemIconMeta = vgui.GetControlTable("ixItemIcon")

	if (itemIconMeta and itemIconMeta.Paint and itemIconMeta.Paint != ix.haven.ItemIconPaint) then
		ix.haven._itemIconPaint = itemIconMeta.Paint
		itemIconMeta.Paint = ix.haven.ItemIconPaint
		itemIconMeta._havenPatchVersion = HAVEN_INV_PATCH_VERSION
	end

	-- Equip onto the char panel should not also fire Helix's world-drop OnRelease.
	if (itemIconMeta and !itemIconMeta._havenEquipDropGuard) then
		itemIconMeta._havenEquipDropGuard = true
		local oldMouseReleased = itemIconMeta.OnMouseReleased

		itemIconMeta.OnMouseReleased = function(self, code)
			local item = self.itemTable or (self.GetItemTable and self:GetItemTable())
			local suppressID = ix.haven and ix.haven.suppressItemWorldDrop

			if (suppressID and item and item.id == suppressID) then
				self:DragMouseRelease(code)
				self:SetZPos(99)
				self:MouseCapture(false)
				ix.haven.suppressItemWorldDrop = nil
				return
			end

			if (oldMouseReleased) then
				return oldMouseReleased(self, code)
			end
		end
	end

	local storageMeta = vgui.GetControlTable("ixStorageView")

	if (storageMeta and storageMeta._havenPatchVersion != HAVEN_INV_PATCH_VERSION) then
		local oldInit = storageMeta.Init
		local oldOnChildAdded = storageMeta.OnChildAdded
		local oldSetLocalInventory = storageMeta.SetLocalInventory
		local oldSetStorageInventory = storageMeta.SetStorageInventory
		local oldSetStorageMoney = storageMeta.SetStorageMoney
		local oldSetLocalMoney = storageMeta.SetLocalMoney
		local oldOnRemove = storageMeta.OnRemove

		local STORAGE_PANEL_GAP = 8
		local STORAGE_BACKDROP_PAD = 12

		local function ConfigureStorageInventoryPanel(panel)
			if (!IsValid(panel)) then
				return
			end

			panel.bHavenStorageNoBackground = true
			panel:SetPaintedManually(false)
			panel:SetDraggable(false)
			panel:SetSizable(false)
			panel:SetZPos(20)

			if (ix.haven.invShell) then
				ix.haven.invShell.ApplyInventoryCloseButtonLayout(panel)
			end
		end

		local function GetStoragePlayerInventoryPanel(storageView)
			if (!IsValid(storageView)) then
				return
			end

			if (IsValid(storageView.playerInventoryPanel)) then
				return storageView.playerInventoryPanel
			end

			for _, child in ipairs(storageView:GetChildren()) do
				if (IsValid(child) and child.bHavenInventoryStyle and child != storageView.storageInventory and child != storageView.storageBackdrop) then
					return child
				end
			end
		end

		function storageMeta:HavenLayoutStoragePanels()
			local storagePanel = self.storageInventory
			local playerPanel = GetStoragePlayerInventoryPanel(self)

			if (!IsValid(storagePanel) or !IsValid(playerPanel)) then
				return
			end

			local screenW, screenH = self:GetWide(), self:GetTall()
			local totalW = storagePanel:GetWide() + STORAGE_PANEL_GAP + playerPanel:GetWide()
			local totalH = math.max(storagePanel:GetTall(), playerPanel:GetTall())
			local groupX = math.floor((screenW - totalW) * 0.5)
			local groupY = math.floor((screenH - totalH) * 0.5)

			storagePanel:SetPos(groupX, groupY + math.floor((totalH - storagePanel:GetTall()) * 0.5))
			playerPanel:SetPos(
				groupX + storagePanel:GetWide() + STORAGE_PANEL_GAP,
				groupY + math.floor((totalH - playerPanel:GetTall()) * 0.5)
			)

			if (IsValid(self.storageBackdrop)) then
				self.storageBackdrop:SetPos(
					groupX - STORAGE_BACKDROP_PAD,
					groupY - STORAGE_BACKDROP_PAD
				)
				self.storageBackdrop:SetSize(
					totalW + STORAGE_BACKDROP_PAD * 2,
					totalH + STORAGE_BACKDROP_PAD * 2
				)
				self.storageBackdrop:SetVisible(true)
				self.storageBackdrop:MoveToBack()
			end

			storagePanel:SetVisible(true)
			playerPanel:SetVisible(true)

			ConfigureStorageInventoryPanel(storagePanel)
			ConfigureStorageInventoryPanel(playerPanel)

			if (ix.haven.invShell) then
				ix.haven.invShell.ApplyInventoryCloseButtonLayout(storagePanel)
				ix.haven.invShell.ApplyInventoryCloseButtonLayout(playerPanel)
			end
		end

		storageMeta.OnChildAdded = function(self, panel)
			if (!IsValid(panel)) then
				return
			end

			if (panel == self.storageBackdrop or panel.bHavenInventoryStyle or panel:GetClassName() == "ixInventory") then
				panel:SetPaintedManually(false)

				if (panel:GetClassName() == "ixInventory" and (panel == self.storageInventory or panel == self.playerInventoryPanel)) then
					panel:SetDraggable(false)
					panel:SetSizable(false)
				end

				return
			end

			if (oldOnChildAdded) then
				oldOnChildAdded(self, panel)
			else
				panel:SetPaintedManually(true)
			end
		end

		storageMeta.Paint = function(self, width, height)
			ix.util.DrawBlurAt(0, 0, width, height)
		end

		storageMeta.Init = function(self, ...)
			if (IsValid(ix.gui.menu) and IsValid(ix.gui.inv1)) then
				self._havenMenuInv1 = ix.gui.inv1
				ix.gui.menu:SetVisible(false)
			end

			if (IsValid(ix.gui.havenInventoryShell)) then
				ix.gui.havenInventoryShell:SetVisible(false)
			end

			if (oldInit) then
				oldInit(self, ...)
			end

			self.playerInventoryPanel = ix.gui.inv1

			self.storageBackdrop = self:Add("DPanel")
			self.storageBackdrop:SetPaintBackground(false)
			self.storageBackdrop:SetZPos(1)
			self.storageBackdrop:SetVisible(false)
			self.storageBackdrop:SetPaintedManually(false)
			self.storageBackdrop.Paint = function(backdrop, width, height)
				surface.SetDrawColor(INV_BG)
				surface.DrawRect(0, 0, width, height)
				PaintHavenInventoryOverlay(backdrop, width, height)
			end

			ConfigureStorageInventoryPanel(self.storageInventory)
			ConfigureStorageInventoryPanel(self.playerInventoryPanel)

			if (IsValid(self.playerInventoryPanel)) then
				self.playerInventoryPanel:SetTitle(L"inv")
			end

			if (IsValid(self.storageInventory)) then
				self.storageInventory:SetVisible(false)
			end

			if (IsValid(self.playerInventoryPanel)) then
				self.playerInventoryPanel:SetVisible(false)
			end

			timer.Simple(0, function()
				if (IsValid(self)) then
					self:HavenLayoutStoragePanels()
				end
			end)
		end

		storageMeta.SetLocalInventory = function(self, inventory)
			local panel = GetStoragePlayerInventoryPanel(self)

			if (IsValid(panel) and inventory) then
				panel:SetInventory(inventory)

				if (!panel.havenTitle or panel.havenTitle == "") then
					panel:SetTitle(L"inv")
				end

				self:HavenLayoutStoragePanels()
			elseif (oldSetLocalInventory) then
				oldSetLocalInventory(self, inventory)
				self:HavenLayoutStoragePanels()
			end
		end

		storageMeta.SetStorageInventory = function(self, inventory)
			if (oldSetStorageInventory) then
				oldSetStorageInventory(self, inventory)
			end

			ConfigureStorageInventoryPanel(self.storageInventory)
			self:HavenLayoutStoragePanels()
		end

		storageMeta.SetStorageMoney = function(self, money)
			if (oldSetStorageMoney) then
				oldSetStorageMoney(self, money)
			end

			self:HavenLayoutStoragePanels()
		end

		storageMeta.SetLocalMoney = function(self, money)
			if (oldSetLocalMoney) then
				oldSetLocalMoney(self, money)
			end

			self:HavenLayoutStoragePanels()
		end

		storageMeta.OnRemove = function(self, ...)
			if (IsValid(self._havenMenuInv1)) then
				ix.gui.inv1 = self._havenMenuInv1
			end

			if (IsValid(ix.gui.menu) and self._havenMenuInv1) then
				ix.gui.menu:SetVisible(true)
			end

			if (IsValid(ix.gui.havenInventoryShell)) then
				ix.gui.havenInventoryShell:SetVisible(true)
				ix.gui.havenInventoryShell:InvalidateLayout(true)
			end

			if (oldOnRemove) then
				oldOnRemove(self, ...)
			end
		end

		storageMeta._havenPatchVersion = HAVEN_INV_PATCH_VERSION
	end

	return true, true
end

local function EnsureInventoryPatchHooks()
	local function tryPatch()
		local ok, applied = PatchInventoryVisuals()

		if (ok and applied and ix.weight and ix.weight.RefreshOpenInventoryBar) then
			ix.weight.RefreshOpenInventoryBar()
		end

		-- Helix sh_item.lua can finish after our patch and steal receivers again.
		ScheduleHavenInventoryNetReclaim()
	end

	hook.Add("InitializedConfig", "ixHavenInventoryVisuals", tryPatch)
	hook.Add("InitPostEntity", "ixHavenInventoryVisuals", tryPatch)
	hook.Add("CharacterLoaded", "ixHavenInventoryVisuals", tryPatch)
	-- Helix shared item lib refresh reinstalls stock inventory net receivers; reclaim them.
	hook.Add("OnReloaded", "ixHavenInventoryVisuals", tryPatch)
	hook.Add("CreateMenuButtons", "ixHavenInventoryVisuals", function()
		PatchInventoryVisuals()
		ScheduleHavenInventoryNetReclaim()
	end)

	timer.Remove("ixHavenInventoryVisualsRetry")
	timer.Create("ixHavenInventoryVisualsRetry", 0.5, 30, function()
		local ok, applied = PatchInventoryVisuals()

		if (ok) then
			if (applied and ix.weight and ix.weight.RefreshOpenInventoryBar) then
				ix.weight.RefreshOpenInventoryBar()
			end

			timer.Remove("ixHavenInventoryVisualsRetry")
		end
	end)
end

local function ApplyTitleFontInset(panel, font)
	if (!IsValid(panel) or !IsTitleFont(font) or !panel.SetTextInset or panel._havenTitleInsetX == nil) then
		return
	end

	panel:SetTextInset(panel._havenTitleInsetX, TITLE_FONT_INSET_Y)
end

local function PatchTitleFontControls()
	if (titleFontPatchesApplied) then
		return
	end

	titleFontPatchesApplied = true

	for _, className in ipairs({"ixMenuButton", "ixMenuSelectionButton"}) do
		local panelMeta = vgui.GetControlTable(className)

		if (!panelMeta or !panelMeta.Init) then
			continue
		end

		local oldInit = panelMeta.Init

		panelMeta.Init = function(self, ...)
			self._havenTitleInsetX = MENU_BUTTON_INSET_X
			oldInit(self, ...)

			local font = self.GetFont and self:GetFont() or "ixMenuButtonFont"

			ApplyTitleFontInset(self, font)
		end
	end

	local sectionMeta = vgui.GetControlTable("ixMenuSelectionList")

	if (sectionMeta and sectionMeta.AddButton) then
		local oldAddButton = sectionMeta.AddButton

		sectionMeta.AddButton = function(self, name, buttonList)
			local button = oldAddButton(self, name, buttonList)

			if (IsValid(button)) then
				button._havenTitleInsetX = MENU_BUTTON_INSET_X * 2
				ApplyTitleFontInset(button, "ixMenuButtonFontSmall")
			end

			return button
		end
	end

	local skin = derma.GetNamedSkin("helix")

	if (skin and !skin._havenCategoryPaintPatched) then
		skin._havenCategoryPaintPatched = true

		function skin:PaintCategoryPanel(panel, text, color)
			text = text or ""
			color = color or ix.config.Get("color")

			surface.SetFont(self.fontCategoryBlur)

			local textHeight = select(2, surface.GetTextSize(text)) + 6
			local width, height = panel:GetSize()

			surface.SetDrawColor(0, 0, 0, 100)
			surface.DrawRect(0, textHeight, width, height - textHeight)

			self:DrawImportantBackground(0, 0, width, textHeight, color)

			surface.SetTextColor(color_black)
			surface.SetTextPos(4, CATEGORY_TEXT_Y)
			surface.DrawText(text)

			surface.SetFont(self.fontCategory)
			surface.SetTextColor(color_white)
			surface.SetTextPos(4, CATEGORY_TEXT_Y)
			surface.DrawText(text)

			surface.SetDrawColor(color)
			surface.DrawOutlinedRect(0, 0, width, height)

			return 1, textHeight, 1, 1
		end
	end
end

local function ConfigureMenuButton(button, font)
	if (!IsValid(button) or !button.SetFont) then
		return
	end

	if (button._havenTitleInsetX == nil) then
		button._havenTitleInsetX = MENU_BUTTON_INSET_X
	end

	button:SetFont(font)
	ApplyTitleFontInset(button, font)
	button:SizeToContents()
end

local function RefreshMenuFonts()
	local menu = ix.gui.menu

	if (!IsValid(menu)) then
		return
	end

	if (menu.tabs and menu.tabs.buttons) then
		for _, button in ipairs(menu.tabs.buttons) do
			ConfigureMenuButton(button, "ixMenuButtonFont")

			if (button.GetSectionPanel) then
				local section = button:GetSectionPanel()

				if (IsValid(section)) then
					for _, child in ipairs(section:GetChildren()) do
						ConfigureMenuButton(child, "ixMenuButtonFontSmall")
					end
				end
			end
		end
	end

	if (IsValid(menu.buttons)) then
		for _, button in ipairs(menu.buttons:GetChildren()) do
			ConfigureMenuButton(button, "ixMenuButtonFont")
		end
	end
end

local function RecreateTitleFonts(titleFont)
	surface.CreateFont("ix3D2DFont", {
		font = titleFont,
		size = 128,
		extended = true,
		weight = 100,
	})

	surface.CreateFont("ix3D2DMediumFont", {
		font = titleFont,
		size = 48,
		extended = true,
		weight = 100,
	})

	surface.CreateFont("ix3D2DSmallFont", {
		font = titleFont,
		size = 24,
		extended = true,
		weight = 400,
	})

	surface.CreateFont("ixTitleFont", {
		font = titleFont,
		size = ScreenScale(30),
		extended = true,
		weight = 100,
	})

	surface.CreateFont("ixSubTitleFont", {
		font = titleFont,
		size = ScreenScale(16),
		extended = true,
		weight = 100,
	})

	surface.CreateFont("ixToolTipText", {
		font = titleFont,
		size = 20,
		extended = true,
		weight = 500,
	})

	local categorySize = CategoryFontSize()

	surface.CreateFont(CATEGORY_FONT, {
		font = titleFont,
		size = categorySize,
		extended = true,
		weight = 200,
	})

	surface.CreateFont(CATEGORY_FONT_BLUR, {
		font = titleFont,
		size = categorySize,
		extended = true,
		weight = 200,
		blursize = 4,
	})

	surface.CreateFont("ixMenuButtonFont", {
		font = titleFont,
		size = MenuButtonFontSize(),
		extended = true,
		weight = 100,
	})

	surface.CreateFont("ixMenuButtonFontSmall", {
		font = titleFont,
		size = MenuButtonSmallFontSize(),
		extended = true,
		weight = 100,
	})

	surface.CreateFont(INV_SLOT_FONT, {
		font = titleFont,
		size = InvSlotFontSize(),
		extended = true,
		weight = 400,
	})
end

local function ApplyTitleFontOverrides(titleFont)
	if (!titleFont or titleFont == "") then
		titleFont = "Roboto Th"
	end

	PatchTitleFontControls()
	PatchInventoryVisuals()

	if (appliedTitleFont == titleFont) then
		RefreshMenuFonts()
		return
	end

	appliedTitleFont = titleFont

	RecreateTitleFonts(titleFont)

	local skin = derma.GetNamedSkin("helix")

	if (skin) then
		skin.fontCategory = CATEGORY_FONT
		skin.fontCategoryBlur = CATEGORY_FONT_BLUR
	end

	RefreshMenuFonts()
end

local function QueueTitleFontOverrides(titleFont)
	timer.Create("ixFrameworkEditsTitleFonts", 0, 1, function()
		ApplyTitleFontOverrides(titleFont)
	end)
end

function PLUGIN:LoadFonts(font, genericFont)
	QueueTitleFontOverrides(font)
end

-- Disable Helix weapon wheel while ADS on weapons that opt in
-- (SWEP.BlockWeaponSelectWhileAiming). Return nil so other bind hooks
-- (e.g. ADS zoom) still receive invprev/invnext.
local function WeaponBlocksWheelWhileAiming(weapon)
	if (!IsValid(weapon) or !weapon.BlockWeaponSelectWhileAiming) then
		return false
	end

	if (isfunction(weapon.GetSightAmount)) then
		return weapon:GetSightAmount() > 0.5
	end

	if (isfunction(weapon.GetInSights)) then
		return tobool(weapon:GetInSights())
	end

	return false
end

local function PatchWepSelectAimingBlock()
	if (!CLIENT) then
		return
	end

	local wepSelect = ix.plugin.Get and ix.plugin.Get("wepselect") or ix.plugin.list["wepselect"]

	if (!istable(wepSelect) or wepSelect._havenAimingWheelPatched) then
		return
	end

	local oldBindPress = wepSelect.PlayerBindPress

	if (!isfunction(oldBindPress)) then
		return
	end

	wepSelect._havenAimingWheelPatched = true

	function wepSelect:PlayerBindPress(client, bind, pressed)
		if (pressed) then
			local lower = tostring(bind or ""):lower()

			if ((lower:find("invprev") or lower:find("invnext"))
			and WeaponBlocksWheelWhileAiming(IsValid(client) and client:GetActiveWeapon() or NULL)) then
				self.alpha = 0
				self.alphaDelta = 0
				self.infoAlpha = 0
				return
			end
		end

		return oldBindPress(self, client, bind, pressed)
	end

	-- Helix caches the function reference at plugin load; update it too.
	if (HOOKS_CACHE and HOOKS_CACHE["PlayerBindPress"]) then
		HOOKS_CACHE["PlayerBindPress"][wepSelect] = wepSelect.PlayerBindPress
	end
end

function PLUGIN:InitializedPlugins()
	PatchInventoryVisuals()
	EnsureInventoryPatchHooks()
	ScheduleHavenInventoryNetReclaim()
	PatchWepSelectAimingBlock()
end

if (CLIENT) then
	hook.Add("InitializedPlugins", "ixFrameworkEditsWepSelectAiming", PatchWepSelectAimingBlock)
	timer.Simple(0, PatchWepSelectAimingBlock)
end

EnsureInventoryPatchHooks()
PatchInventoryVisuals()
ScheduleHavenInventoryNetReclaim()

local COLOR_PICKER_SUBMIT_HEIGHT = 28

local function ApplyColorPickerValue(row, picker)
	if (!IsValid(row) or !IsValid(picker)) then
		return
	end

	local newColor = picker:GetValue()

	row.color = newColor
	row:OnValueChanged(newColor)
end

local function PatchColorPicker()
	local pickerMeta = vgui.GetControlTable("ixSettingsRowColorPicker")

	if (!pickerMeta or pickerMeta._havenColorPickerPatched) then
		return
	end

	pickerMeta._havenColorPickerPatched = true

	local oldInit = pickerMeta.Init

	pickerMeta.Init = function(self, ...)
		oldInit(self, ...)

		self.realHeight = self.realHeight + COLOR_PICKER_SUBMIT_HEIGHT + 4
		self.height = self.realHeight
		self:SetTall(self.realHeight)

		self.submit = self:Add("DButton")
		self.submit:Dock(BOTTOM)
		self.submit:SetTall(COLOR_PICKER_SUBMIT_HEIGHT)
		self.submit:DockMargin(0, 4, 0, 0)
		self.submit:SetText("SUBMIT")
		self.submit:SetFont("ixGenericFont")
		self.submit.DoClick = function()
			self:Submit()
		end
		self.submit.Paint = function(button, width, height)
			local col = ix.config.Get("color")

			surface.SetDrawColor(0, 0, 0, 180)
			surface.DrawRect(0, 0, width, height)

			surface.SetDrawColor(col)
			surface.DrawOutlinedRect(0, 0, width, height)
		end
	end

	function pickerMeta:Submit()
		if (IsValid(self.attached)) then
			ApplyColorPickerValue(self.attached, self)
		end

		LocalPlayer():EmitSound("buttons/button15.wav", 75, 120, 0.25)
	end

	local rowMeta = vgui.GetControlTable("ixSettingsRowColor")

	if (rowMeta and rowMeta.OpenPicker) then
		local oldOpenPicker = rowMeta.OpenPicker

		rowMeta.OpenPicker = function(self)
			oldOpenPicker(self)

			if (!IsValid(self.picker)) then
				return
			end

			self.picker.attached = self

			self.picker.OnValueChanged = function(picker)
				ApplyColorPickerValue(self, picker)
			end
		end
	end
end

PatchColorPicker()

-- ============================================================================================
-- Inventory integrity: self-heal for items/bags that exist on the server but never reach the client.
-- Pickups / transfers replicate as single ixInventorySet / ixInventoryRemove messages; if one is dropped
-- or applied against a stale client object, nothing ever corrects it. The server sends a manifest of each
-- reachable inventory after changes (and periodically); the client verifies it and requests a resync for
-- anything that differs. A second check rebuilds inventory panels whose icons disagree with the data
-- (same idea as charsearch.lua reconcileSearchGrid). Wrapped in a function so it adds no top-level locals.
-- ============================================================================================
-- (Leading semicolon: without it Lua parses this as a call on PatchColorPicker()'s result.)
;(function()
	-- PLUGIN is only a global while Helix loads this file; timers / net callbacks need their own reference.
	local PLUGIN = PLUGIN

	local MANIFEST_DELAY       = 0.75   -- after a change, wait for the Set/Remove messages to land first
	local MANIFEST_SWEEP       = 30     -- periodic full check for every player
	local CLIENT_CHECK_DELAY   = 1.0    -- client waits this long (retry timers / deferred slots) before judging
	local CLIENT_HEAL_ATTEMPTS = 3      -- per inventory, per window
	local CLIENT_HEAL_WINDOW   = 60
	local SERVER_HEAL_COOLDOWN = 1.5
	local MAX_HEAL_INVENTORIES = 15

	local function normalizeUID(uniqueID)
		return (string.gsub(tostring(uniqueID or ""), "%s+", "_"))
	end

	local function manifestRow(item)
		return string.format("%s|%d|%d", normalizeUID(item.uniqueID), tonumber(item.gridX) or 0, tonumber(item.gridY) or 0)
	end

	local function nestedInventoryID(item)
		if (!istable(item) or !isfunction(item.GetData)) then
			return nil
		end

		local raw = item:GetData("id", nil)

		if (raw == nil or raw == "") then
			return nil
		end

		return tonumber(raw)
	end

	if (SERVER) then
		util.AddNetworkString("ixHavenInvManifest")
		util.AddNetworkString("ixHavenInvHeal")

		local restoringBags = {}

		--- Nested bags often have no character owner. Use owner + receivers + bag carriers.
		local function playersForInventory(inventory)
			if (ix.haven and ix.haven.PlayersForInventory) then
				return ix.haven.PlayersForInventory(inventory)
			end

			return {}
		end

		local function scheduleManifestsForInventory(inventory, delay)
			for ply in pairs(playersForInventory(inventory)) do
				PLUGIN:ScheduleInvManifest(ply, delay)
			end
		end

		--- Bag inventory exists on the server only after its DB restore. If the bag was picked up before that
		--- finished (or was never loaded this session) nothing ever sent it to the player.
		local function ensureBagLoaded(client, character, bagItem, bagInvID)
			if (restoringBags[bagInvID] and restoringBags[bagInvID] > CurTime()) then
				return
			end

			if (!isnumber(bagInvID) or bagInvID < 0 or !ix.inventory or !ix.inventory.Restore) then
				return
			end

			restoringBags[bagInvID] = CurTime() + 10

			local charID = character:GetID()

			ix.inventory.Restore(bagInvID, tonumber(bagItem.invWidth) or 4, tonumber(bagItem.invHeight) or 2, function(inv)
				restoringBags[bagInvID] = nil

				if (!inv or !IsValid(client) or client:GetCharacter() != character) then
					return
				end

				inv.vars = inv.vars or {}
				inv.vars.isBag = bagItem.uniqueID or true

				if (inv.SetOwner) then
					inv:SetOwner(charID, true)
				end

				inv:AddReceiver(client)
				inv:Sync(client)

				PLUGIN:ScheduleInvManifest(client, 1.5)
			end)
		end

		--- Every inventory the character can actually reach: main inventory plus nested bags, walked from the
		--- items themselves (not character.vars.inv, which can still list bags that were dropped).
		local function collectReachableInventories(client, character)
			local ordered, seen = {}, {}
			local main = character.GetInventory and character:GetInventory()

			if (!main or !main.GetItems) then
				return ordered
			end

			local queue = {main}

			while (#queue > 0) do
				local inventory = table.remove(queue, 1)
				local invID = inventory:GetID()

				if (!seen[invID]) then
					seen[invID] = true
					ordered[#ordered + 1] = inventory

					for _, item in pairs(inventory:GetItems(true)) do
						local nestedID = nestedInventoryID(item)

						if (nestedID and nestedID != invID and !seen[nestedID]) then
							local nested = ix.item.inventories[nestedID]

							if (nested and nested.slots) then
								queue[#queue + 1] = nested
							else
								ensureBagLoaded(client, character, item, nestedID)
							end
						end
					end
				end
			end

			return ordered
		end

		local function sendManifest(client)
			if (!IsValid(client)) then return end

			local character = client:GetCharacter()
			if (!character) then return end

			local manifest = {}

			for _, inventory in ipairs(collectReachableInventories(client, character)) do
				local rows = {}

				for id, item in pairs(inventory:GetItems(true)) do
					rows[id] = manifestRow(item)
				end

				manifest[inventory:GetID()] = rows
			end

			net.Start("ixHavenInvManifest")
				net.WriteTable(manifest)
			net.Send(client)
		end

		--- Debounced: several changes in a row (multi-item pickup, transfers) produce one manifest.
		function PLUGIN:ScheduleInvManifest(client, delay)
			if (!IsValid(client)) then return end

			timer.Create("ixHavenInvManifest_" .. client:UserID(), delay or MANIFEST_DELAY, 1, function()
				sendManifest(client)
			end)
		end

		hook.Add("InventoryItemAdded", "ixHavenInvIntegrity", function(oldInventory, newInventory, item)
			scheduleManifestsForInventory(oldInventory)
			scheduleManifestsForInventory(newInventory)
		end)

		hook.Add("InventoryItemRemoved", "ixHavenInvIntegrity", function(inventory, item)
			scheduleManifestsForInventory(inventory)
		end)

		-- Drop→world and bag→main both hit this; covers cases where Add/Remove owner lookup misses.
		hook.Add("OnItemTransferred", "ixHavenInvIntegrity", function(item, curInv, newInv)
			scheduleManifestsForInventory(curInv)
			scheduleManifestsForInventory(newInv)
		end)

		hook.Add("PlayerDisconnected", "ixHavenInvIntegrity", function(client)
			timer.Remove("ixHavenInvManifest_" .. client:UserID())
			timer.Remove("ixHavenInvHealDeferred_" .. client:UserID())
			client.ixHavenInvHealPending = nil
		end)

		timer.Create("ixHavenInvManifestSweep", MANIFEST_SWEEP, 0, function()
			for _, client in ipairs(player.GetAll()) do
				if (IsValid(client) and client:GetCharacter()) then
					PLUGIN:ScheduleInvManifest(client, math.Rand(0.1, 4))
				end
			end
		end)

		--- Apply a heal for specific inventory IDs. Never silently drop requests: if we are on
		--- cooldown (drop→pickup in under ~1.5s), queue and flush when the cooldown ends.
		local function applyInvHeal(client, requestedIDs)
			if (!IsValid(client) or !istable(requestedIDs) or #requestedIDs == 0) then
				return
			end

			local character = client:GetCharacter()
			if (!character) then return end

			local reachable = {}

			for _, inventory in ipairs(collectReachableInventories(client, character)) do
				reachable[inventory:GetID()] = inventory
			end

			local synced = false

			for _, invID in ipairs(requestedIDs) do
				local inventory = reachable[invID]

				-- Only ever resync inventories this character actually owns / carries.
				-- Prefer per-slot SendSlot over full Sync: Sync rebuilds the whole client
				-- inventory and races rapid pickups (in-flight Sets get wiped).
				if (inventory) then
					inventory:AddReceiver(client)

					local items = inventory.GetItems and inventory:GetItems(true) or {}
					local anySlot = false

					for _, healItem in pairs(items) do
						if (healItem and healItem.gridX and healItem.gridY and inventory.SendSlot) then
							inventory:SendSlot(healItem.gridX, healItem.gridY, healItem)
							anySlot = true
						end
					end

					-- Empty or no grid data — fall back to Sync so the client still gets a shell.
					if (!anySlot and inventory.Sync) then
						inventory:Sync(client)
					end

					synced = true
				end
			end

			if (synced) then
				client.ixHavenInvHealNext = CurTime() + SERVER_HEAL_COOLDOWN
				-- Verify the repair took; the client caps how many times it will ask.
				PLUGIN:ScheduleInvManifest(client, 1.5)
			end
		end

		local function queueInvHeal(client, requestedIDs)
			if (!IsValid(client) or !istable(requestedIDs)) then
				return
			end

			client.ixHavenInvHealPending = client.ixHavenInvHealPending or {}

			for _, invID in ipairs(requestedIDs) do
				client.ixHavenInvHealPending[invID] = true
			end

			local wait = math.max(0.05, (client.ixHavenInvHealNext or 0) - CurTime())
			local timerName = "ixHavenInvHealDeferred_" .. client:UserID()

			timer.Create(timerName, wait, 1, function()
				if (!IsValid(client)) then
					return
				end

				local pending = client.ixHavenInvHealPending
				client.ixHavenInvHealPending = nil

				if (!istable(pending)) then
					return
				end

				local ids = {}

				for invID in pairs(pending) do
					ids[#ids + 1] = invID
				end

				table.sort(ids)
				applyInvHeal(client, ids)
			end)
		end

		net.Receive("ixHavenInvHeal", function(_, client)
			if (!IsValid(client)) then return end

			local character = client:GetCharacter()
			if (!character) then return end

			local count = math.min(net.ReadUInt(4), MAX_HEAL_INVENTORIES)
			local requested = {}

			for _ = 1, count do
				requested[#requested + 1] = net.ReadUInt(32)
			end

			if ((client.ixHavenInvHealNext or 0) > CurTime()) then
				queueInvHeal(client, requested)
				return
			end

			applyInvHeal(client, requested)
		end)

		return
	end

	-- CLIENT -------------------------------------------------------------------------------------------

	local healAttempts = {}

	local function clientInventoryRows(inventory)
		local rows = {}

		for id, item in pairs(inventory:GetItems(true)) do
			rows[id] = manifestRow(item)
		end

		return rows
	end

	local function rowsDiffer(serverRows, clientRows)
		for id, row in pairs(serverRows) do
			if (clientRows[id] != row) then
				return true
			end
		end

		for id in pairs(clientRows) do
			if (serverRows[id] == nil) then
				return true
			end
		end

		return false
	end

	local function checkManifest(manifest)
		local client = LocalPlayer()
		if (!IsValid(client)) then return end

		local character = client:GetCharacter()
		if (!character) then return end

		local now = CurTime()
		local needHeal = {}

		for invID, serverRows in pairs(manifest) do
			local inventory = ix.item.inventories[invID]
			local bad = false

			if (!inventory or !inventory.slots or !inventory.GetItems) then
				bad = true
			else
				-- Sets land on ix.item.inventories[id]; the UI reads character.vars.inv. Keep them one object.
				if (character.vars and istable(character.vars.inv)) then
					for index, listed in ipairs(character.vars.inv) do
						if (istable(listed) and listed.GetID and listed:GetID() == invID and listed != inventory) then
							character.vars.inv[index] = inventory
						end
					end
				end

				bad = rowsDiffer(serverRows, clientInventoryRows(inventory))
			end

			if (bad) then
				local state = healAttempts[invID]

				if (!state or now - state.start > CLIENT_HEAL_WINDOW) then
					state = {start = now, count = 0}
					healAttempts[invID] = state
				end

				if (state.count < CLIENT_HEAL_ATTEMPTS) then
					state.count = state.count + 1
					needHeal[#needHeal + 1] = invID
				end
			else
				healAttempts[invID] = nil
			end
		end

		if (#needHeal == 0) then return end

		table.sort(needHeal)

		net.Start("ixHavenInvHeal")
			net.WriteUInt(math.min(#needHeal, MAX_HEAL_INVENTORIES), 4)

			for i = 1, math.min(#needHeal, MAX_HEAL_INVENTORIES) do
				net.WriteUInt(needHeal[i], 32)
			end
		net.SendToServer()
	end

	net.Receive("ixHavenInvManifest", function()
		local manifest = net.ReadTable()

		-- Wait out in-flight Set messages, retry timers and deferred forge slots before judging.
		timer.Create("ixHavenInvManifestCheck", CLIENT_CHECK_DELAY, 1, function()
			checkManifest(manifest)
		end)
	end)

	-- Panel reconcile ----------------------------------------------------------------------------------
	-- Data can be right while an inventory window is missing an icon (or keeps a stale one). Same idea as
	-- charsearch.lua's reconcileSearchGrid, applied to the player's own inventory / bag windows.

	local PANEL_REPAIR_ATTEMPTS = 3
	local PANEL_REPAIR_WINDOW   = 30

	local function reconcilePanel(panel)
		local inventory = ix.item.inventories[panel.invID]

		if (!inventory or !inventory.slots or !inventory.GetItems) then
			return
		end

		local present = {}

		for id, item in pairs(inventory:GetItems(true)) do
			-- No instance means Helix's SetInventory can never build an icon for it; don't fight that.
			if (ix.item.instances[id]) then
				present[id] = item
			end
		end

		local bad = false

		for id, item in pairs(present) do
			local icon = panel.panels[id]
			local shown = ix.haven.IconIsShown and ix.haven.IconIsShown(panel, icon)

			if (!IsValid(icon) or shown == false) then
				bad = true
				break
			end

			if (item and item.gridX and item.gridY and icon.gridX and icon.gridY
				and (icon.gridX != item.gridX or icon.gridY != item.gridY)) then
				bad = true
				break
			end
		end

		if (!bad) then
			for id, icon in pairs(panel.panels) do
				if (IsValid(icon) and icon:GetParent() == panel and !present[id]) then
					bad = true
					break
				end
			end
		end

		if (!bad) then
			panel._ixHavenStrikes = 0
			panel._ixHavenRepairs = nil
			return
		end

		panel._ixHavenStrikes = (panel._ixHavenStrikes or 0) + 1

		-- Only act on a mismatch that persists across two checks so in-flight moves are left alone.
		if (panel._ixHavenStrikes < 2 or dragndrop.IsDragging()) then
			return
		end

		panel._ixHavenStrikes = 0

		local now = CurTime()
		local repairs = panel._ixHavenRepairs

		if (!repairs or now - repairs.start > PANEL_REPAIR_WINDOW) then
			repairs = {start = now, count = 0}
			panel._ixHavenRepairs = repairs
		end

		if (repairs.count >= PANEL_REPAIR_ATTEMPTS) then
			return
		end

		repairs.count = repairs.count + 1

		if (ix.haven.ForceInventoryIcons) then
			ix.haven.ForceInventoryIcons(panel)
			return
		end

		for id, icon in pairs(panel.panels) do
			if (!IsValid(icon)) then
				panel.panels[id] = nil
			elseif (icon:GetParent() == panel and !present[id]) then
				for _, slot in ipairs(icon.slots or {}) do
					if (IsValid(slot) and slot.item == icon) then
						slot.item = nil
					end
				end

				icon:Remove()
				panel.panels[id] = nil
			end
		end

		-- Adds an icon for every item that does not have one.
		panel:SetInventory(inventory)
	end

	local nextPanelCheck = 0

	hook.Add("Think", "ixHavenInvPanelReconcile", function()
		local now = CurTime()

		if (now < nextPanelCheck) then return end

		nextPanelCheck = now + 0.5

		if (!IsValid(LocalPlayer()) or !LocalPlayer():GetCharacter() or !istable(ix.gui)) then
			return
		end

		local done = {}

		for key, panel in pairs(ix.gui) do
			if (isstring(key) and string.sub(key, 1, 3) == "inv" and IsValid(panel) and !done[panel]) then
				done[panel] = true

				if (istable(panel.panels) and panel.invID and !panel.bCharSearchPanel
				and !panel._havenBagPendingLayout and panel:IsVisible()) then
					reconcilePanel(panel)
				end
			end
		end
	end)
end)()