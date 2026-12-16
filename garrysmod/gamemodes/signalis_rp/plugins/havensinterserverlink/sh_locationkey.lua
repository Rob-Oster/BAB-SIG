--[[
	Character locationKey — which ISL node a character "belongs" to right now.
	Empty key → may load anywhere; on successful load it is stamped to this node's tag.
	Mismatched key → load blocked until cleared/set by admin or inter-server travel.
	Unsorted / Gamemaster are exempt from the mismatch block (always loadable).
]]

local PLUGIN = PLUGIN

ix.config.Add("islKnownNodeTags", "BSIG-N1,BSIG-N2,BSIG-DEV", "Comma-separated ISL tags offered by /charsetlocationkey (typo-safe buttons).", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islConnectHost", "", "THIS node's public IP/hostname for teledoor travel (what clients use to connect here). Prefer leaving auto-fill on, or set manually.", nil, {
	category = "Inter-Server Link"
})

ix.config.Add("islConnectPort", 27015, "THIS node's public game port for teledoor travel (pairs with islConnectHost).", nil, {
	data = {min = 1, max = 65535},
	category = "Inter-Server Link"
})

ix.config.Add("islConnectAuto", true, "On boot, set islConnectHost/Port from the same public address status/game.GetIPAddress reports. Disable to lock a manual host/port.", nil, {
	category = "Inter-Server Link"
})

function PLUGIN:NormalizeLocationKey(tag)
	return self:NormalizeTag(tag)
end

function PLUGIN:GetLocalLocationKey()
	return self:GetLocalTag()
end

function PLUGIN:GetKnownNodeTags()
	local out, seen = {}, {}

	local function add(tag)
		tag = self:NormalizeLocationKey(tag)
		if (tag == "" or seen[tag]) then return end
		seen[tag] = true
		out[#out + 1] = tag
	end

	local localTag = self:GetLocalLocationKey()
	if (localTag ~= "") then
		add(localTag)
	end

	for tag in string.gmatch(tostring(ix.config.Get("islKnownNodeTags", "") or ""), "[^,]+") do
		add(string.Trim(tag))
	end

	if (SERVER and istable(self.remoteByTag)) then
		for tag in pairs(self.remoteByTag) do
			add(tag)
		end
	elseif (CLIENT and istable(ix.islRemoteRoster)) then
		for tag in pairs(ix.islRemoteRoster) do
			add(tag)
		end
	end

	table.sort(out)
	return out
end

function PLUGIN:GetCharacterLocationKey(character)
	if (!character or !character.GetData) then
		return ""
	end

	return self:NormalizeLocationKey(character:GetData("locationKey", ""))
end

function PLUGIN:SetCharacterLocationKey(character, tag, bNoReplication)
	if (!character or !character.SetData) then
		return false
	end

	tag = self:NormalizeLocationKey(tag)

	if (tag == "") then
		character:SetData("locationKey", nil, bNoReplication)
	else
		character:SetData("locationKey", tag, bNoReplication)
	end

	return true
end

--- Staff / staging factions can load on any node regardless of locationKey.
function PLUGIN:IsLocationKeyExemptFaction(character)
	if (!character or !character.GetFaction) then
		return false
	end

	local faction = character:GetFaction()

	if (FACTION_UNSORTED != nil and faction == FACTION_UNSORTED) then
		return true
	end

	if (FACTION_GAMEMASTER != nil and faction == FACTION_GAMEMASTER) then
		return true
	end

	local fac = ix.faction.Get and ix.faction.Get(faction) or ix.faction.indices[faction]

	if (istable(fac)) then
		local uniqueID = string.lower(tostring(fac.uniqueID or ""))
		local name = string.lower(tostring(fac.name or ""))

		if (uniqueID == "unsorted" or uniqueID == "gamemaster") then
			return true
		end

		if (name == "unsorted" or name == "gamemaster") then
			return true
		end
	end

	return false
end

function PLUGIN:CanPlayerUseCharacter(client, character)
	local localTag = self:GetLocalLocationKey()

	-- No ISL tag configured on this node → do not gate by locationKey.
	if (localTag == "") then
		return
	end

	-- Unsorted / Gamemaster: always loadable even if locationKey points elsewhere.
	if (self:IsLocationKeyExemptFaction(character)) then
		return
	end

	local key = self:GetCharacterLocationKey(character)

	if (key == "") then
		return
	end

	if (key ~= localTag) then
		return false, "This character is currently on " .. key .. ". Load them there, or ask an admin to clear/set their location key."
	end
end

if (SERVER) then
	util.AddNetworkString("ixISLLocationKeyPrompt")
	util.AddNetworkString("ixISLLocationKeySet")

	function PLUGIN:PlayerLoadedCharacter(client, character, lastCharacter)
		if (!IsValid(client) or !character) then
			return
		end

		local localTag = self:GetLocalLocationKey()
		if (localTag == "") then
			return
		end

		if (self:GetCharacterLocationKey(character) == "") then
			self:SetCharacterLocationKey(character, localTag, true)
		end
	end

	local function writeLocationKeyToDataJSON(characterID, tag, knownName, callback)
		local query = mysql:Select("ix_characters")
			query:Select("id")
			query:Select("name")
			query:Select("data")
			query:Where("schema", Schema.folder)
			query:Where("id", characterID)
			query:Limit(1)
			query:Callback(function(result)
				if (!istable(result) or #result == 0) then
					if (callback) then callback(false, "not_found") end
					return
				end

				local name = knownName or result[1].name
				local data = util.JSONToTable(result[1].data or "[]") or {}

				if (tag == "") then
					data.locationKey = nil
				else
					data.locationKey = tag
				end

				local updateQuery = mysql:Update("ix_characters")
					updateQuery:Update("data", util.TableToJSON(data))
					updateQuery:Where("id", characterID)
					updateQuery:Callback(function()
						if (callback) then callback(true, name, tag) end
					end)
				updateQuery:Execute()
			end)
		query:Execute()
	end

	--- Update locationKey in the character `data` JSON (CharUnban-style). Never full-saves an offline char.
	function PLUGIN:UpdateOfflineLocationKey(characterID, tag, callback)
		characterID = tonumber(characterID) or 0
		tag = self:NormalizeLocationKey(tag)

		if (characterID <= 0) then
			if (callback) then callback(false, "invalid_id") end
			return
		end

		local loaded = ix.char.loaded[characterID]
		if (loaded) then
			self:SetCharacterLocationKey(loaded, tag != "" and tag or nil)

			-- Full Save() runs CharacterPreSave and expects a valid owning player — unsafe offline.
			if (IsValid(loaded:GetPlayer())) then
				loaded:Save()
				if (callback) then callback(true, loaded:GetName(), tag) end
				return
			end

			writeLocationKeyToDataJSON(characterID, tag, loaded:GetName(), callback)
			return
		end

		writeLocationKeyToDataJSON(characterID, tag, nil, callback)
	end

	--- Resolve by name like /CharUnban: loaded characters first, then DB name search.
	function PLUGIN:FindCharacterForLocationKey(name, callback)
		name = string.Trim(tostring(name or ""))
		if (name == "") then
			if (callback) then callback(nil) end
			return
		end

		for _, character in pairs(ix.char.loaded) do
			if (ix.util.StringMatches(character:GetName(), name)) then
				if (callback) then
					callback(character:GetID(), character:GetName(), character)
				end
				return
			end
		end

		local query = mysql:Select("ix_characters")
			query:Select("id")
			query:Select("name")
			query:Select("data")
			query:Where("schema", Schema.folder)
			query:WhereLike("name", name)
			query:Limit(1)
			query:Callback(function(result)
				if (istable(result) and #result > 0) then
					if (callback) then
						callback(tonumber(result[1].id), result[1].name, nil)
					end
				elseif (callback) then
					callback(nil)
				end
			end)
		query:Execute()
	end

	net.Receive("ixISLLocationKeySet", function(_, client)
		if (!IsValid(client) or !client:IsAdmin()) then
			return
		end

		local charID = net.ReadUInt(32)
		local tag = PLUGIN:NormalizeLocationKey(net.ReadString())

		if (tag == "") then
			client:Notify("Invalid node tag.")
			return
		end

		PLUGIN:UpdateOfflineLocationKey(charID, tag, function(ok, nameOrReason, setTag)
			if (!IsValid(client)) then return end

			if (!ok) then
				client:Notify("Could not set locationKey (" .. tostring(nameOrReason) .. ").")
				return
			end

			client:Notify("Set " .. tostring(nameOrReason) .. " locationKey to " .. tostring(setTag) .. ".")
		end)
	end)
end

if (CLIENT) then
	-- Belt-and-suspenders with Helix CharacterLoaded: travel auto-load never opens the char menu.
	hook.Add("CharacterLoaded", "ixISLClearLoadingScreen", function()
		if (IsValid(ix.gui.loading)) then
			ix.gui.loading:Remove()
			ix.gui.loading = nil
		end
	end)

	net.Receive("ixISLTravelConnect", function()
		local address = net.ReadString()
		local password = net.ReadString()
		if (!isstring(address) or address == "") then return end

		-- Brief delay so any final net/UI cleanup can finish before the client leaves.
		-- password must be set in a separate console call before connect (GMod requirement).
		timer.Simple(0.35, function()
			if (isstring(password) and password != "") then
				RunConsoleCommand("password", password)
			end

			timer.Simple(0.05, function()
				RunConsoleCommand("connect", address)
			end)
		end)
	end)

	net.Receive("ixISLLocationKeyPrompt", function()
		local charID = net.ReadUInt(32)
		local charName = net.ReadString()
		local tags = net.ReadTable() or {}

		if (#tags == 0) then
			LocalPlayer():Notify("No known ISL node tags configured.")
			return
		end

		local frame = vgui.Create("DFrame")
		frame:SetTitle("Set locationKey — " .. tostring(charName))
		frame:SetSize(360, 120 + (#tags * 32))
		frame:Center()
		frame:MakePopup()

		local label = frame:Add("DLabel")
		label:Dock(TOP)
		label:DockMargin(8, 8, 8, 4)
		label:SetText("Choose the node this character should next load on:")
		label:SetWrap(true)
		label:SetAutoStretchVertical(true)

		for _, tag in ipairs(tags) do
			local btn = frame:Add("DButton")
			btn:Dock(TOP)
			btn:DockMargin(8, 2, 8, 2)
			btn:SetTall(28)
			btn:SetText(tag)
			btn.DoClick = function()
				net.Start("ixISLLocationKeySet")
					net.WriteUInt(charID, 32)
					net.WriteString(tag)
				net.SendToServer()
				frame:Close()
			end
		end
	end)
end

ix.command.Add("CharClearLocationKey", {
	description = "Clear a character's locationKey (online or offline by name, like /CharUnban) so they can load on any node.",
	adminOnly = true,
	arguments = ix.type.text,
	OnRun = function(self, client, name)
		if (!SERVER) then
			return
		end

		local isl = ix.plugin.Get("havensinterserverlink")
		if (!isl or !isl.FindCharacterForLocationKey) then
			return "Inter-server link is unavailable."
		end

		if ((client.ixNextISLLocSearch or 0) >= CurTime()) then
			return "Please wait before searching again."
		end

		client.ixNextISLLocSearch = CurTime() + 3

		isl:FindCharacterForLocationKey(name, function(charID, charName)
			client.ixNextISLLocSearch = 0

			if (!charID) then
				if (IsValid(client)) then
					client:Notify("No character found matching \"" .. tostring(name) .. "\".")
				end
				return
			end

			isl:UpdateOfflineLocationKey(charID, "", function(ok, resultName)
				if (!IsValid(client)) then return end

				if (!ok) then
					client:Notify("Failed to clear locationKey.")
					return
				end

				client:Notify("Cleared locationKey for " .. tostring(resultName or charName) .. ".")
			end)
		end)
	end
})

ix.command.Add("CharSetLocationKey", {
	description = "Set a character's locationKey. Online: optional picker. Offline/by name: /CharSetLocationKey \"Name\" TAG",
	adminOnly = true,
	-- Helix forbids ix.type.text unless it is the final argument; use string (quoted names OK).
	arguments = {
		ix.type.string,
		bit.bor(ix.type.string, ix.type.optional)
	},
	OnRun = function(self, client, name, tag)
		if (!SERVER) then
			return
		end

		local isl = ix.plugin.Get("havensinterserverlink")
		if (!isl or !isl.FindCharacterForLocationKey) then
			return "Inter-server link is unavailable."
		end

		tag = isl:NormalizeLocationKey(tag or "")

		if ((client.ixNextISLLocSearch or 0) >= CurTime()) then
			return "Please wait before searching again."
		end

		client.ixNextISLLocSearch = CurTime() + 3

		isl:FindCharacterForLocationKey(name, function(charID, charName, loadedCharacter)
			client.ixNextISLLocSearch = 0
			if (!IsValid(client)) then return end

			if (!charID) then
				client:Notify("No character found matching \"" .. tostring(name) .. "\".")
				return
			end

			-- Explicit tag: set immediately (works online or offline).
			if (tag != "") then
				isl:UpdateOfflineLocationKey(charID, tag, function(ok, resultName, setTag)
					if (!IsValid(client)) then return end

					if (!ok) then
						client:Notify("Failed to set locationKey.")
						return
					end

					client:Notify("Set " .. tostring(resultName or charName) .. " locationKey to " .. tostring(setTag) .. ".")
				end)
				return
			end

			-- No tag: picker only when we can show UI (character must be known).
			local tags = isl:GetKnownNodeTags()
			if (#tags == 0) then
				client:Notify("No known node tags. Set islKnownNodeTags / islServerTag, or pass a tag argument.")
				return
			end

			net.Start("ixISLLocationKeyPrompt")
				net.WriteUInt(charID, 32)
				net.WriteString(tostring(charName or name))
				net.WriteTable(tags)
			net.Send(client)

			client:Notify("Pick a node for " .. tostring(charName or name) .. ".")
		end)
	end
})
