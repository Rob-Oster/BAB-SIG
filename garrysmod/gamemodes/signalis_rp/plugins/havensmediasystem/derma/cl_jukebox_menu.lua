if not CLIENT then return end

local PANEL = {}

function PANEL:Init()
	self:SetSize(520, 560)
	self:Center()
	self:SetTitle("Jukebox")
	self:MakePopup()
	self:ShowCloseButton(true)

	self.ent = nil
	self.session = {}

	self.status = self:Add("DLabel")
	self.status:Dock(TOP)
	self.status:DockMargin(10, 8, 10, 0)
	self.status:SetTall(22)
	self.status:SetText("Idle")
	self.status:SetTextColor(Color(230, 235, 245))

	self.meta = self:Add("DLabel")
	self.meta:Dock(TOP)
	self.meta:DockMargin(10, 2, 10, 0)
	self.meta:SetTall(18)
	self.meta:SetText("")
	self.meta:SetTextColor(Color(160, 170, 190))

	local row = self:Add("DPanel")
	row:Dock(TOP)
	row:SetTall(36)
	row:DockMargin(6, 8, 6, 0)
	row.Paint = nil

	local function btn(text, w, fn)
		local b = row:Add("DButton")
		b:Dock(LEFT)
		b:SetWide(w)
		b:DockMargin(4, 2, 0, 2)
		b:SetText(text)
		b.DoClick = fn
		return b
	end

	btn("Play URL", 80, function()
		Derma_StringRequest("Jukebox Play", "YouTube / URL / sound/path", "", function(url)
			Derma_StringRequest("Title", "Title", "Untitled", function(title)
				self:Send("jukeboxPlay", {url = url, title = title})
			end)
		end)
	end)

	btn("Queue", 70, function()
		Derma_StringRequest("Queue on Jukebox", "YouTube / URL / sound/path", "", function(url)
			Derma_StringRequest("Title", "Title", "Untitled", function(title)
				self:Send("jukeboxQueueAdd", {url = url, title = title})
			end)
		end)
	end)

	btn("Pause", 60, function() self:Send("jukeboxPause", {}) end)
	btn("Resume", 70, function() self:Send("jukeboxResume", {}) end)
	btn("Skip", 55, function() self:Send("jukeboxSkip", {}) end)
	btn("Stop", 55, function() self:Send("jukeboxStop", {}) end)

	local volRow = self:Add("DPanel")
	volRow:Dock(TOP)
	volRow:SetTall(48)
	volRow:DockMargin(10, 10, 10, 0)
	volRow.Paint = nil

	local volLabel = volRow:Add("DLabel")
	volLabel:Dock(TOP)
	volLabel:SetText("Volume")
	volLabel:SetTextColor(Color(200, 210, 230))

	self.volSlider = volRow:Add("DNumSlider")
	self.volSlider:Dock(TOP)
	self.volSlider:SetText("")
	self.volSlider:SetMin(0.05)
	self.volSlider:SetMax(2)
	self.volSlider:SetDecimals(2)
	self.volSlider:SetValue(0.7)
	self.volSlider.OnValueChanged = function(_, val)
		self._pendingVol = val
		self._volDirtyAt = CurTime() + 0.35
	end

	local rangeRow = self:Add("DPanel")
	rangeRow:Dock(TOP)
	rangeRow:SetTall(48)
	rangeRow:DockMargin(10, 4, 10, 0)
	rangeRow.Paint = nil

	local rangeLabel = rangeRow:Add("DLabel")
	rangeLabel:Dock(TOP)
	rangeLabel:SetText("Hearing range (staff)")
	rangeLabel:SetTextColor(Color(200, 210, 230))

	self.rangeSlider = rangeRow:Add("DNumSlider")
	self.rangeSlider:Dock(TOP)
	self.rangeSlider:SetText("")
	self.rangeSlider:SetMin(128)
	self.rangeSlider:SetMax(4000)
	self.rangeSlider:SetDecimals(0)
	self.rangeSlider:SetValue(700)
	self.rangeSlider.OnValueChanged = function(_, val)
		self._pendingRange = val
		self._rangeDirtyAt = CurTime() + 0.35
	end

	local lockRow = self:Add("DPanel")
	lockRow:Dock(TOP)
	lockRow:SetTall(34)
	lockRow:DockMargin(10, 6, 10, 0)
	lockRow.Paint = nil

	self.lockBtn = lockRow:Add("DButton")
	self.lockBtn:Dock(LEFT)
	self.lockBtn:SetWide(120)
	self.lockBtn:SetText("Toggle Lock")
	self.lockBtn.DoClick = function()
		local locked = self.session and self.session.locked
		self:Send("jukeboxSetLocked", {locked = not locked})
	end

	local clearBtn = lockRow:Add("DButton")
	clearBtn:Dock(LEFT)
	clearBtn:SetWide(120)
	clearBtn:DockMargin(8, 0, 0, 0)
	clearBtn:SetText("Clear Queue")
	clearBtn.DoClick = function()
		self:Send("jukeboxClearQueue", {})
	end

	self.queueList = self:Add("DListView")
	self.queueList:Dock(FILL)
	self.queueList:DockMargin(10, 10, 10, 10)
	self.queueList:AddColumn("Queued tracks")
	self.queueList:AddColumn("Provider")
	self.queueList.OnRowRightClick = function(_, lineID)
		local menu = DermaMenu()
		menu:AddOption("Remove", function()
			self:Send("jukeboxRemoveQueueIndex", {index = lineID})
		end)
		menu:Open()
	end
end

function PANEL:Think()
	if self._volDirtyAt and CurTime() >= self._volDirtyAt then
		self._volDirtyAt = nil
		if self._pendingVol then
			self:Send("jukeboxSetVolume", {volume = self._pendingVol})
		end
	end

	if self._rangeDirtyAt and CurTime() >= self._rangeDirtyAt then
		self._rangeDirtyAt = nil
		if self._pendingRange then
			self:Send("jukeboxSetRange", {range = self._pendingRange})
		end
	end
end

function PANEL:Send(action, payload)
	if not IsValid(self.ent) then return end
	payload = payload or {}
	payload.entIndex = self.ent:EntIndex()
	ix.havenMedia.SendAction(action, payload)
end

function PANEL:SetJukebox(ent, session)
	self.ent = ent
	self:ApplySession(session)
end

function PANEL:ApplySession(session)
	self.session = session or {}

	if self.session.active and self.session.current then
		local prefix = self.session.paused and "[PAUSED] " or "Playing: "
		self.status:SetText(prefix .. (self.session.current.title or "Untitled"))
		self.meta:SetText(string.format("%s  |  %ds  |  queue %d",
			tostring(self.session.current.provider or "?"),
			math.floor(tonumber(self.session.playbackOffset) or 0),
			#(self.session.queue or {})))
	else
		self.status:SetText("Idle")
		self.meta:SetText("Queue " .. tostring(#(self.session.queue or {})))
	end

	if IsValid(self.volSlider) and not self._volDirtyAt then
		self.volSlider:SetValue(tonumber(self.session.volume) or 0.7)
	end

	if IsValid(self.rangeSlider) and not self._rangeDirtyAt then
		self.rangeSlider:SetValue(tonumber(self.session.range) or 700)
	end

	if IsValid(self.queueList) then
		self.queueList:Clear()
		for _, track in ipairs(self.session.queue or {}) do
			self.queueList:AddLine(track.title or "Untitled", track.provider or "?")
		end
	end
end

function PANEL:OnJukeboxSync(ent, session)
	if IsValid(ent) and IsValid(self.ent) and ent == self.ent then
		self:ApplySession(session)
	end
end

vgui.Register("ixHavenJukeboxFrame", PANEL, "DFrame")
