if not CLIENT then return end

local PANEL = {}

local tabOrder = {
	"Now Playing",
	"Queue",
	"Permissions",
	"Diagnostics"
}

local function addButton(parent, text, dockTop, click)
	local btn = parent:Add("DButton")
	btn:Dock(TOP)
	btn:SetTall(34)
	btn:DockMargin(12, dockTop or 8, 12, 0)
	btn:SetText(text)
	btn.DoClick = click
	return btn
end

function PANEL:Init()
	self:SetSize(math.min(ScrW() * 0.72, 980), math.min(ScrH() * 0.78, 720))
	self:Center()
	self:SetTitle("")
	self:MakePopup()
	self:ShowCloseButton(true)
	self:SetDraggable(true)

	self.theme = ix.havenMedia.GetTheme()
	self.activeTab = "Now Playing"
	self.tabButtons = {}
	self.tabPanels = {}

	self.nav = self:Add("DPanel")
	self.nav:Dock(LEFT)
	self.nav:SetWide(200)
	self.nav.Paint = function(_, w, h)
		draw.RoundedBox(10, 0, 0, w, h, self.theme.sidebarBg or Color(22, 24, 30))
	end

	self.content = self:Add("DPanel")
	self.content:Dock(FILL)
	self.content:DockMargin(8, 0, 0, 0)
	self.content.Paint = function(_, w, h)
		draw.RoundedBox(10, 0, 0, w, h, self.theme.contentBg or Color(32, 35, 42))
	end

	for _, tabName in ipairs(tabOrder) do
		local btn = self.nav:Add("DButton")
		btn:Dock(TOP)
		btn:SetTall(40)
		btn:DockMargin(8, 8, 8, 0)
		btn:SetText("")
		btn.Paint = function(s, w, h)
			local isActive = (self.activeTab == tabName)
			local bg = Color(48, 53, 82, 80)
			if s:IsHovered() then bg = Color(62, 68, 100, 120) end
			if isActive then
				bg = self.theme.tabActive or Color(42, 100, 180, 220)
				draw.RoundedBox(6, 0, 0, 3, h, Color(255, 44, 122, 255))
			end
			draw.RoundedBox(8, 0, 0, w, h, bg)
			draw.SimpleText(tabName, "DermaDefaultBold", 12, h / 2, Color(236, 241, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		btn.DoClick = function()
			self:SetActiveTab(tabName)
		end
		self.tabButtons[tabName] = btn
	end

	self:BuildPanels()
	self:SetActiveTab("Now Playing")
	self:RefreshFromState(ix.havenMedia.clientState)
end

function PANEL:Paint(w, h)
	draw.RoundedBox(12, 0, 0, w, h, self.theme.frameBg or Color(28, 30, 36, 250))
	draw.SimpleText("Haven Media — Global", "DermaLarge", 16, 10, self.theme.frameTitle or Color(240, 242, 248))
end

function PANEL:BuildPanels()
	-- Now Playing
	local now = self.content:Add("DPanel")
	now:Dock(FILL)
	now.Paint = nil
	self.tabPanels["Now Playing"] = now

	self.nowLabel = now:Add("DLabel")
	self.nowLabel:Dock(TOP)
	self.nowLabel:DockMargin(16, 16, 16, 0)
	self.nowLabel:SetTall(28)
	self.nowLabel:SetFont("DermaLarge")
	self.nowLabel:SetText("Nothing playing")
	self.nowLabel:SetTextColor(Color(240, 245, 255))

	self.nowMeta = now:Add("DLabel")
	self.nowMeta:Dock(TOP)
	self.nowMeta:DockMargin(16, 6, 16, 0)
	self.nowMeta:SetTall(22)
	self.nowMeta:SetText("")
	self.nowMeta:SetTextColor(Color(170, 178, 196))

	local controls = now:Add("DPanel")
	controls:Dock(TOP)
	controls:SetTall(42)
	controls:DockMargin(8, 12, 8, 0)
	controls.Paint = nil

	local function ctrl(text, fn)
		local b = controls:Add("DButton")
		b:Dock(LEFT)
		b:SetWide(110)
		b:DockMargin(8, 4, 0, 4)
		b:SetText(text)
		b.DoClick = fn
		return b
	end

	ctrl("Play URL", function()
		Derma_StringRequest("Play Now", "YouTube URL, direct media URL, or sound/path", "", function(url)
			Derma_StringRequest("Title", "Optional title", "Untitled", function(title)
				ix.havenMedia.SendAction("startServerwide", {url = url, title = title})
			end)
		end)
	end)

	ctrl("Pause", function()
		ix.havenMedia.SendAction("pauseServerwide", {pause = true})
	end)

	ctrl("Resume", function()
		ix.havenMedia.SendAction("resumeServerwide", {})
	end)

	ctrl("Skip", function()
		ix.havenMedia.SendAction("skipServerwide", {})
	end)

	ctrl("Stop", function()
		ix.havenMedia.SendAction("stopServerwide", {})
	end)

	-- Queue
	local queue = self.content:Add("DPanel")
	queue:Dock(FILL)
	queue:SetVisible(false)
	queue.Paint = nil
	self.tabPanels["Queue"] = queue

	addButton(queue, "Add to Queue", 16, function()
		Derma_StringRequest("Queue Track", "YouTube URL, direct media URL, or sound/path", "", function(url)
			Derma_StringRequest("Title", "Optional title", "Untitled", function(title)
				ix.havenMedia.SendAction("queueAdd", {url = url, title = title})
			end)
		end)
	end)

	addButton(queue, "Clear Queue", 6, function()
		ix.havenMedia.SendAction("clearQueue", {})
	end)

	self.queueList = queue:Add("DListView")
	self.queueList:Dock(FILL)
	self.queueList:DockMargin(12, 10, 12, 12)
	self.queueList:AddColumn("Title")
	self.queueList:AddColumn("Provider")
	self.queueList:AddColumn("Queued by")
	self.queueList:SetMultiSelect(false)

	self.queueList.OnRowRightClick = function(_, lineID)
		local menu = DermaMenu()
		menu:AddOption("Remove", function()
			ix.havenMedia.SendAction("removeQueueIndex", {index = lineID})
		end)
		menu:Open()
	end

	-- Permissions
	local perms = self.content:Add("DPanel")
	perms:Dock(FILL)
	perms:SetVisible(false)
	perms.Paint = function(_, w, h)
		draw.SimpleText("Grant media permissions to online players", "DermaDefault", 16, 16, Color(220, 225, 240))
	end
	self.tabPanels["Permissions"] = perms

	self.permList = perms:Add("DListView")
	self.permList:Dock(FILL)
	self.permList:DockMargin(12, 40, 12, 12)
	self.permList:AddColumn("Player")
	self.permList:AddColumn("SteamID")

	self.permList.OnRowSelected = function(_, _, line)
		local sid = line:GetColumnText(2)
		local menu = DermaMenu()
		for _, action in ipairs(ix.havenMedia.permissionActions or {}) do
			menu:AddOption("Grant " .. action, function()
				ix.havenMedia.SendAction("setPermission", {
					targetSteamID = sid,
					action = action,
					value = true
				})
			end)
			menu:AddOption("Revoke " .. action, function()
				ix.havenMedia.SendAction("setPermission", {
					targetSteamID = sid,
					action = action,
					value = false
				})
			end)
		end
		menu:Open()
	end

	-- Diagnostics
	local diag = self.content:Add("DPanel")
	diag:Dock(FILL)
	diag:SetVisible(false)
	self.tabPanels["Diagnostics"] = diag

	self.diagLabel = diag:Add("DLabel")
	self.diagLabel:Dock(FILL)
	self.diagLabel:DockMargin(16, 16, 16, 16)
	self.diagLabel:SetContentAlignment(7)
	self.diagLabel:SetWrap(true)
	self.diagLabel:SetTextColor(Color(200, 210, 230))
	self.diagLabel:SetText("Diagnostics")
end

function PANEL:SetActiveTab(tabName)
	self.activeTab = tabName
	for name, panel in pairs(self.tabPanels) do
		panel:SetVisible(name == tabName)
	end

	if tabName == "Permissions" then
		self:RebuildPermissions()
	end
end

function PANEL:RebuildPermissions()
	if not IsValid(self.permList) then return end
	self.permList:Clear()

	for _, ply in ipairs(player.GetAll()) do
		self.permList:AddLine(ply:Name(), ply:SteamID())
	end
end

function PANEL:RefreshFromState(payload)
	payload = payload or {}
	local sw = payload.sessions and payload.sessions.serverwide or {}

	if IsValid(self.nowLabel) then
		if sw.active and sw.current then
			local title = sw.current.title or "Untitled"
			if sw.paused then
				title = "[PAUSED] " .. title
			end
			self.nowLabel:SetText(title)
		else
			self.nowLabel:SetText("Nothing playing")
		end
	end

	if IsValid(self.nowMeta) then
		if sw.active and sw.current then
			local offset = tonumber(sw.playbackOffset) or 0
			self.nowMeta:SetText(string.format("Provider: %s   Offset: %ds   Queue: %d",
				tostring(sw.current.provider or "?"),
				math.floor(offset),
				#(sw.queue or {})))
		else
			self.nowMeta:SetText("Queue length: " .. tostring(#(sw.queue or {})))
		end
	end

	if IsValid(self.queueList) then
		self.queueList:Clear()
		for _, track in ipairs(sw.queue or {}) do
			self.queueList:AddLine(
				track.title or "Untitled",
				track.provider or "?",
				track.queuedBySteamName or "?"
			)
		end
	end

	if IsValid(self.diagLabel) then
		local bass = 0
		for _, ch in pairs(ix.havenMedia.audioChannels.jukebox or {}) do
			if IsValid(ch) then bass = bass + 1 end
		end

		self.diagLabel:SetText(string.format(
			"State version: %s\nSynced at: %.1f\nNearby jukebox BASS streams: %d\nYouTube panels: %d\nLast error: %s\n\nTips:\n- Direct .mp3/.ogg URLs and sound/ paths use 3D BASS with seek sync.\n- YouTube uses a hidden HTML player (distance volume on jukeboxes).\n- Clients only open streams for nearby jukeboxes (budgeted).",
			tostring(payload.version or 0),
			tonumber(payload.syncedAt) or 0,
			bass,
			ix.havenMedia.youtube and ix.havenMedia.youtube.Count() or 0,
			tostring(sw.lastError or "none")
		))
	end
end

function PANEL:OnStateSync(payload)
	self:RefreshFromState(payload)
end

vgui.Register("ixHavenMediaFrame", PANEL, "DFrame")
