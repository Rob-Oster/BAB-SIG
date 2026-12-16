--[[
	Inter-server scoreboard.
	Local node first, then remote ISL tags. Schema-color headers + gradient rules.

	Scoreboard deliberately ignores islIncludeDevMesh — ops still need to see live
	node players from a -DEV tag (and vice versa). Chat/PM keep the mesh filter.
	Remote nodes do not need this file; old ISL presence_sync is enough.
]]

local PLUGIN = PLUGIN

ix.config.Add("islScoreboardRemotes", true, "Show players from other linked game nodes on the scoreboard?", nil, {
	category = "Inter-Server Link"
})

-- Scoreboard visibility: any other authenticated tag, regardless of live/dev mesh.
function PLUGIN:ShouldShowRemoteOnScoreboard(sourceTag)
	if (!ix.config.Get("islScoreboardRemotes", true)) then
		return false
	end

	sourceTag = self:NormalizeTag(sourceTag)
	local localTag = self:GetLocalTag()

	return sourceTag != "" and localTag != "" and sourceTag != localTag
end

if (SERVER) then
	util.AddNetworkString("ixISLRosterSync")
	util.AddNetworkString("ixISLRosterRefresh")

	PLUGIN.remoteByTag = PLUGIN.remoteByTag or {}

	local function LocalSteamSet()
		local set = {}

		for _, client in player.Iterator() do
			if (IsValid(client)) then
				set[client:SteamID64()] = true
			end
		end

		return set
	end

	function PLUGIN:BuildClientRosterPayload()
		local localTag = self:GetLocalTag()
		local online = LocalSteamSet()
		local out = {}

		for tag, players in pairs(self.remoteByTag or {}) do
			if (tag == "" or tag == localTag or !self:ShouldShowRemoteOnScoreboard(tag)) then
				continue
			end

			local list = {}

			for steamid64, entry in pairs(players) do
				if (online[steamid64]) then
					continue
				end

				list[#list + 1] = {
					steamid64 = entry.steamid64,
					steamName = entry.steamName,
					charName = entry.charName,
					faction = entry.faction,
					description = entry.description,
					model = entry.model,
					skin = entry.skin,
					icon = entry.icon,
					tag = tag,
				}
			end

			if (#list > 0) then
				table.sort(list, function(a, b)
					return tostring(a.charName or "") < tostring(b.charName or "")
				end)

				out[tag] = list
			end
		end

		return out
	end

	function PLUGIN:BroadcastRosterToClients(target)
		local payload = self:BuildClientRosterPayload()

		net.Start("ixISLRosterSync")
			net.WriteTable(payload)
		if (IsValid(target)) then
			net.Send(target)
		else
			net.Broadcast()
		end
	end

	function PLUGIN:UpsertRemotePlayer(entry)
		if (!istable(entry)) then
			return
		end

		local tag = self:NormalizeTag(entry.tag)
		local steamid64 = tostring(entry.steamid64 or "")

		if (tag == "" or steamid64 == "" or tag == self:GetLocalTag()) then
			return
		end

		-- Store all remote tags; client payload filters with ShouldShowRemoteOnScoreboard.
		local faction = tostring(entry.faction or "")
		-- Still joining / no character loaded yet — never show as "Unknown faction".
		if (faction == "" or faction == "unknown") then
			faction = "unsorted"
		end

		self.remoteByTag[tag] = self.remoteByTag[tag] or {}
		self.remoteByTag[tag][steamid64] = {
			steamid64 = steamid64,
			steamName = tostring(entry.steamName or ""),
			charName = tostring(entry.charName or entry.steamName or "Unknown"),
			faction = faction,
			description = tostring(entry.description or ""),
			model = tostring(entry.model or ""),
			skin = tonumber(entry.skin) or 0,
			icon = tostring(entry.icon or ""),
			tag = tag,
		}
	end

	function PLUGIN:RemoveRemotePlayer(steamid64, tag)
		steamid64 = tostring(steamid64 or "")

		if (steamid64 == "") then
			return
		end

		tag = self:NormalizeTag(tag)

		if (tag != "" and self.remoteByTag[tag]) then
			self.remoteByTag[tag][steamid64] = nil

			if (table.IsEmpty(self.remoteByTag[tag])) then
				self.remoteByTag[tag] = nil
			end

			return
		end

		for remoteTag, players in pairs(self.remoteByTag) do
			if (players[steamid64]) then
				players[steamid64] = nil

				if (table.IsEmpty(players)) then
					self.remoteByTag[remoteTag] = nil
				end
			end
		end
	end

	function PLUGIN:ReplaceRemoteTag(tag, list)
		tag = self:NormalizeTag(tag)

		if (tag == "" or tag == self:GetLocalTag()) then
			return
		end

		self.remoteByTag[tag] = {}

		if (!istable(list)) then
			return
		end

		for _, entry in pairs(list) do
			if (istable(entry)) then
				entry.tag = tag
				self:UpsertRemotePlayer(entry)
			end
		end
	end

	function PLUGIN:HandlePresenceMessage(data)
		if (!istable(data) or !isstring(data.command)) then
			return
		end

		local cmd = data.command

		if (cmd == "roster_snapshot") then
			self.remoteByTag = {}

			if (istable(data.players)) then
				for _, entry in pairs(data.players) do
					self:UpsertRemotePlayer(entry)
				end
			end

			self:BroadcastRosterToClients()
			return
		end

		local tag = self:NormalizeTag(data.tag)

		if (tag == "" or tag == self:GetLocalTag()) then
			return
		end

		if (cmd == "presence_sync") then
			self:ReplaceRemoteTag(tag, data.players)
		elseif (cmd == "presence_leave") then
			self:RemoveRemotePlayer(data.steamid64, tag)
		elseif (cmd == "presence_join" or cmd == "presence_update") then
			self:UpsertRemotePlayer(data)
		else
			return
		end

		self:BroadcastRosterToClients()
	end

	hook.Add("PlayerInitialSpawn", "ixISLScoreboardRoster", function(client)
		local function push()
			timer.Simple(3, function()
				if (IsValid(client) and PLUGIN.BroadcastRosterToClients) then
					PLUGIN:BroadcastRosterToClients(client)
				end
			end)
		end

		if (ix.joinGate and ix.joinGate.WhenReady) then
			ix.joinGate.WhenReady(client, push)
		else
			push()
		end
	end)

	net.Receive("ixISLRosterRefresh", function(_, client)
		if (!IsValid(client)) then
			return
		end

		if (PLUGIN.RequestHubRosterSnapshot) then
			PLUGIN:RequestHubRosterSnapshot()
		end

		PLUGIN:BroadcastRosterToClients(client)
	end)
end

if (CLIENT) then
	ix.islRemoteRoster = ix.islRemoteRoster or {}

	net.Receive("ixISLRosterSync", function()
		ix.islRemoteRoster = net.ReadTable() or {}

		-- Update remotes in place — a full RebuildServers reflows the local block and causes a one-frame overlap.
		if (IsValid(ix.gui.scoreboard) and ix.gui.scoreboard.ApplyRemoteRoster) then
			ix.gui.scoreboard:ApplyRemoteRoster()
		end
	end)

	local rowPaintFunctions = {
		function()
		end,
		function(width, height)
			surface.SetDrawColor(30, 30, 30, 25)
			surface.DrawRect(0, 0, width, height)
		end
	}

	local function SchemaColor()
		return ix.config.Get("color") or Color(200, 16, 16)
	end

	local function DrawCenteredSchemaGradient(y, width, thickness)
		thickness = thickness or 2

		local color = SchemaColor()
		local mat = Material("vgui/gradient-l")
		local half = math.floor(width * 0.5)

		surface.SetMaterial(mat)
		surface.SetDrawColor(color.r, color.g, color.b, 255)
		surface.DrawTexturedRectUV(0, y, half, thickness, 1, 0, 0, 1)
		surface.DrawTexturedRect(half, y, width - half, thickness)
	end

	-- Remote player row (no Player entity).
	local PANEL = {}

	AccessorFunc(PANEL, "paintFunction", "BackgroundPaintFunction")

	function PANEL:Init()
		self:SetTall(64)

		self.icon = self:Add("ixScoreboardIcon")
		self.icon:Dock(LEFT)

		self.icon.DoRightClick = function()
			local entry = self.entry

			if (!istable(entry)) then
				return
			end

			local steamid64 = tostring(entry.steamid64 or "")
			local steamid = (steamid64 != "" and util.SteamIDFrom64(steamid64)) or ""
			local charName = tostring(entry.charName or ""):gsub("\"", "")

			local menu = DermaMenu()

			menu:AddOption(L("viewProfile"), function()
				if (steamid64 != "") then
					gui.OpenURL("https://steamcommunity.com/profiles/" .. steamid64)
				end
			end)

			menu:AddOption(L("copySteamID"), function()
				SetClipboardText(steamid != "" and steamid or steamid64)
			end)

			if (charName != "" and steamid64 != LocalPlayer():SteamID64()) then
				menu:AddOption("PM User", function()
					if (IsValid(ix.gui.menu)) then
						ix.gui.menu:Remove()
					end

					if (!IsValid(ix.gui.chat)) then
						return
					end

					local text = string.format("/pm \"%s\" ", charName)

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
				end):SetIcon("icon16/email.png")
			end

			menu:AddOption("Copy character name", function()
				SetClipboardText(entry.charName or "")
			end)

			menu:Open()
		end

		self.icon:SetHelixTooltip(function(tooltip)
			local entry = self.entry

			if (!istable(entry)) then
				return
			end

			local name = tooltip:AddRow("name")
			name:SetImportant()
			name:SetText(entry.charName or "Unknown")
			name:SizeToContents()

			if (entry.description and entry.description != "") then
				local desc = tooltip:AddRow("description")
				desc:SetText(entry.description)
				desc:SizeToContents()
			end

			local server = tooltip:AddRow("server")
			server:SetText(entry.tag or "")
			server:SetBackgroundColor(SchemaColor())
			server:SizeToContents()
		end)

		self.name = self:Add("DLabel")
		self.name:DockMargin(4, 4, 0, 0)
		self.name:Dock(TOP)
		self.name:SetTextColor(color_white)
		self.name:SetFont("ixGenericFont")

		self.description = self:Add("DLabel")
		self.description:DockMargin(5, 0, 0, 0)
		self.description:Dock(TOP)
		self.description:SetTextColor(color_white)
		self.description:SetFont("ixSmallFont")

		self.paintFunction = rowPaintFunctions[1]
	end

	function PANEL:SetRemoteEntry(entry, paintId)
		self.entry = entry
		self:SetBackgroundPaintFunction(rowPaintFunctions[paintId or 1])

		local model = entry.model

		if (!isstring(model) or model == "") then
			model = "models/error.mdl"
		end

		self.icon:SetHidden(false)
		self.icon:SetModel(model, tonumber(entry.skin) or 0)

		self.name:SetText(entry.charName or "Unknown")
		self.name:SizeToContents()

		self.description:SetText(entry.description or "")
		self.description:SizeToContents()
	end

	function PANEL:Paint(width, height)
		self.paintFunction(width, height)
	end

	vgui.Register("ixISLScoreboardRemoteRow", PANEL, "EditablePanel")

	-- Server block: header + gradient + faction groups (local) or remote rows.
	PANEL = {}

	function PANEL:Init()
		self:Dock(TOP)
		self:DockMargin(0, 0, 0, 18)
		self:DockPadding(0, 0, 0, 0)

		self.header = self:Add("DLabel")
		self.header:Dock(TOP)
		self.header:DockMargin(4, 0, 4, 4)
		self.header:SetFont("ixBigFont")
		self.header:SetTextColor(color_white)
		self.header:SetContentAlignment(4)
		self.header:SetText("")
		self.header:SizeToContents()

		self.rule = self:Add("Panel")
		self.rule:Dock(TOP)
		self.rule:SetTall(6)
		self.rule:DockMargin(0, 0, 0, 8)
		self.rule.Paint = function(_, width, height)
			DrawCenteredSchemaGradient(math.floor((height - 2) * 0.5), width, 2)
		end

		self.body = self:Add("Panel")
		self.body:Dock(TOP)
		self.body:SetTall(0)

		self.factionPanels = {}
		self.remoteRows = {}
		self.bLocal = false
		self.serverTag = ""
	end

	function PANEL:SetServer(tag, displayName, bLocal)
		self.serverTag = tag or ""
		self.bLocal = bLocal and true or false

		self.header:SetText(displayName or tag or "")
		self.header:SetTextColor(color_white)
		self.header:SizeToContents()
	end

	function PANEL:ClearBody()
		self.body:Clear()
		self.factionPanels = {}
		self.remoteRows = {}
		self.body:SetTall(0)
	end

	function PANEL:NotifyCanvasLayout()
		local parent = self:GetParent()

		if (IsValid(parent)) then
			parent:InvalidateLayout(true)

			-- DScrollPanel canvas → scroll panel
			local scroll = parent:GetParent()

			if (IsValid(scroll) and scroll.InvalidateLayout) then
				scroll:InvalidateLayout(true)
			end
		end
	end

	function PANEL:SizeBodyToContents()
		local bodyHeight = 0

		for _, child in ipairs(self.body:GetChildren()) do
			if (IsValid(child) and child:IsVisible()) then
				if (child.SizeToContents) then
					child:SizeToContents()
				end

				local _, top, _, bottom = child:GetDockMargin()
				bodyHeight = bodyHeight + child:GetTall() + top + bottom
			end
		end

		self.body:SetTall(bodyHeight)

		-- Explicit tall beats SizeToChildren with docked siblings still laying out.
		local total = 0

		for _, child in ipairs(self:GetChildren()) do
			if (IsValid(child) and child:IsVisible()) then
				local _, top, _, bottom = child:GetDockMargin()
				total = total + child:GetTall() + top + bottom
			end
		end

		self:SetTall(total)
		self:NotifyCanvasLayout()
	end

	function PANEL:EnsureLocalFactions()
		if (!self.bLocal or !table.IsEmpty(self.factionPanels)) then
			return
		end

		for i = 1, #ix.faction.indices do
			local faction = ix.faction.indices[i]
			local panel = self.body:Add("ixScoreboardFaction")
			panel:SetFaction(faction)
			panel:Dock(TOP)
			self.factionPanels[i] = panel
		end
	end

	function PANEL:UpdateLocal()
		self:EnsureLocalFactions()

		for i = 1, #self.factionPanels do
			self.factionPanels[i]:Update()
		end

		self:SetVisible(true)
		self:SizeBodyToContents()
	end

	function PANEL:UpdateRemote(entries)
		self:ClearBody()

		if (!istable(entries) or #entries == 0) then
			self:SetVisible(false)
			self:NotifyCanvasLayout()
			return
		end

		self:SetVisible(true)

		-- Group remotes by faction uniqueID when possible.
		local groups = {}
		local order = {}

		for _, entry in ipairs(entries) do
			local key = entry.faction

			if (!isstring(key) or key == "" or key == "unknown") then
				key = "unsorted"
			end

			if (!groups[key]) then
				groups[key] = {}
				order[#order + 1] = key
			end

			groups[key][#groups[key] + 1] = entry
		end

		table.sort(order, function(a, b)
			return a < b
		end)

		local paintIndex = 0

		for _, key in ipairs(order) do
			local faction = ix.faction.Get(key)
			local color = (PLUGIN.GetFactionColor and PLUGIN:GetFactionColor(key, Color(127, 0, 255)))
				or Color(127, 0, 255)
			local label = (istable(faction) and L(faction.name))
				or (key == "unsorted" and "Unsorted")
				or key

			local category = self.body:Add("ixCategoryPanel")
			category:SetText(label)
			category:SetColor(color)
			category:Dock(TOP)
			category:DockMargin(0, 0, 0, 16)

			for _, entry in ipairs(groups[key]) do
				paintIndex = paintIndex + 1
				local row = category:Add("ixISLScoreboardRemoteRow")
				row:Dock(TOP)
				row:SetRemoteEntry(entry, (paintIndex % 2 == 0) and 1 or 2)
			end

			category:SizeToContents()
		end

		self:SizeBodyToContents()
	end

	vgui.Register("ixISLScoreboardServer", PANEL, "EditablePanel")

	-- Main scoreboard: local server block, then remotes.
	PANEL = {}

	function PANEL:Init()
		if (IsValid(ix.gui.scoreboard)) then
			ix.gui.scoreboard:Remove()
		end

		self:Dock(FILL)
		self.nextThink = 0
		self.nextRefresh = 0
		self.serverPanels = {}
		self.remotePanels = {}
		self.waitingLabel = nil

		self:RebuildServers()
		self:RequestRefresh()
		ix.gui.scoreboard = self
	end

	function PANEL:RequestRefresh()
		if (CurTime() < (self.nextRefresh or 0)) then
			return
		end

		self.nextRefresh = CurTime() + 5
		net.Start("ixISLRosterRefresh")
		net.SendToServer()
	end

	function PANEL:GetLocalDisplayName()
		local tag = ""

		if (PLUGIN.GetLocalTag) then
			tag = PLUGIN:GetLocalTag()
		end

		if (tag != "") then
			return tag
		end

		return GetHostName()
	end

	function PANEL:ClearRemotePanels()
		if (IsValid(self.waitingLabel)) then
			self.waitingLabel:Remove()
			self.waitingLabel = nil
		end

		for _, panel in ipairs(self.remotePanels or {}) do
			if (IsValid(panel)) then
				panel:Remove()
			end
		end

		self.remotePanels = {}

		-- Drop remotes from serverPanels; keep local.
		local kept = {}

		for _, panel in ipairs(self.serverPanels or {}) do
			if (IsValid(panel) and panel.bLocal) then
				kept[#kept + 1] = panel
			end
		end

		self.serverPanels = kept
	end

	function PANEL:BuildRemotePanels()
		if (!ix.config.Get("islScoreboardRemotes", true)) then
			return
		end

		local tags = {}

		for tag in pairs(ix.islRemoteRoster or {}) do
			tags[#tags + 1] = tag
		end

		table.sort(tags)

		if (#tags == 0) then
			local waiting = self:Add("DLabel")
			waiting:Dock(TOP)
			waiting:DockMargin(4, 8, 4, 8)
			waiting:SetFont("ixSmallFont")
			waiting:SetTextColor(Color(180, 180, 180))
			waiting:SetWrap(true)
			waiting:SetAutoStretchVertical(true)
			waiting:SetText("No other linked nodes reporting players yet. Waiting on hub presence from remote servers…")
			waiting:SizeToContents()
			self.waitingLabel = waiting
			return
		end

		for _, tag in ipairs(tags) do
			local panel = self:Add("ixISLScoreboardServer")
			panel:SetServer(tag, tag, false)
			panel:UpdateRemote(ix.islRemoteRoster[tag])
			self.remotePanels[#self.remotePanels + 1] = panel
			self.serverPanels[#self.serverPanels + 1] = panel
		end
	end

	function PANEL:ApplyRemoteRoster()
		self:ClearRemotePanels()
		self:BuildRemotePanels()

		if (IsValid(self.localPanel)) then
			self.localPanel:SizeBodyToContents()
		end

		self:InvalidateLayout(true)
	end

	function PANEL:RebuildServers()
		self:Clear()
		self.serverPanels = {}
		self.remotePanels = {}
		self.waitingLabel = nil

		local localPanel = self:Add("ixISLScoreboardServer")
		localPanel:SetServer(PLUGIN.GetLocalTag and PLUGIN:GetLocalTag() or "LOCAL", self:GetLocalDisplayName(), true)
		self.localPanel = localPanel
		self.serverPanels[#self.serverPanels + 1] = localPanel

		-- Size local first so remotes dock below the real height, not a stub.
		localPanel:UpdateLocal()
		self:BuildRemotePanels()
		self:InvalidateLayout(true)
	end

	function PANEL:Think()
		if (CurTime() < self.nextThink) then
			return
		end

		self.nextThink = CurTime() + 0.5

		if (IsValid(self.localPanel)) then
			self.localPanel:UpdateLocal()
		end
	end

	vgui.Register("ixISLScoreboard", PANEL, "DScrollPanel")

	-- Beat Helix's default scoreboard hook (it registers earlier and would overwrite PLUGIN hooks).
	hook.Remove("CreateMenuButtons", "ixScoreboard")
	hook.Add("CreateMenuButtons", "ixISLScoreboard", function(tabs)
		tabs["scoreboard"] = function(container)
			container:Add("ixISLScoreboard")
		end
	end)

	function PLUGIN:CreateMenuButtons(tabs)
		tabs["scoreboard"] = function(container)
			container:Add("ixISLScoreboard")
		end
	end
end
