if not CLIENT then return end

local PANEL = {}

function PANEL:Init()
	self:SetSize(520, 480)
	self:Center()
	self:SetTitle("Edit Cassette")
	self:MakePopup()

	self.itemID = nil
	self.entries = {}

	self.list = self:Add("DListView")
	self.list:Dock(FILL)
	self.list:DockMargin(8, 8, 8, 8)
	self.list:AddColumn("Title")
	self.list:AddColumn("Source")
	self.list:AddColumn("Provider")

	self.list.OnRowRightClick = function(_, lineID)
		local menu = DermaMenu()
		menu:AddOption("Remove", function()
			table.remove(self.entries, lineID)
			self:Rebuild()
		end)
		menu:Open()
	end

	local bottom = self:Add("DPanel")
	bottom:Dock(BOTTOM)
	bottom:SetTall(40)
	bottom:DockMargin(8, 0, 8, 8)
	bottom.Paint = nil

	local addBtn = bottom:Add("DButton")
	addBtn:Dock(LEFT)
	addBtn:SetWide(120)
	addBtn:SetText("Add Track")
	addBtn.DoClick = function()
		Derma_StringRequest("Track Source", "YouTube URL, direct URL, or sound/path", "", function(url)
			Derma_StringRequest("Title", "Title", "Untitled", function(title)
				local track = {
					title = title,
					url = url
				}
				-- provider resolved server-side; show tentative
				local _, provider = ix.havenMedia.ResolveProvider(url)
				track.provider = provider and (select(1, ix.havenMedia.ResolveProvider(url))) or "?"
				self.entries[#self.entries + 1] = track
				self:Rebuild()
			end)
		end)
	end

	local saveBtn = bottom:Add("DButton")
	saveBtn:Dock(RIGHT)
	saveBtn:SetWide(120)
	saveBtn:SetText("Save")
	saveBtn.DoClick = function()
		ix.havenMedia.SendAction("cassetteSetEntries", {
			itemID = self.itemID,
			entries = self.entries
		})
		self:Close()
	end
end

function PANEL:Rebuild()
	self.list:Clear()
	for _, entry in ipairs(self.entries) do
		local provider = entry.provider
		if not provider then
			provider = select(1, ix.havenMedia.ResolveProvider(entry.url or ""))
		end
		self.list:AddLine(entry.title or "Untitled", entry.url or "", provider or "?")
	end
end

function PANEL:SetCassette(itemID, entries)
	self.itemID = itemID
	self.entries = {}

	for _, entry in ipairs(entries or {}) do
		self.entries[#self.entries + 1] = {
			title = entry.title,
			url = entry.url,
			provider = entry.provider,
			youtubeID = entry.youtubeID,
			duration = entry.duration
		}
	end

	self:Rebuild()
end

vgui.Register("ixHavenCassetteEditor", PANEL, "DFrame")

net.Receive("ixHavenMediaCassetteEditor", function()
	local itemID = net.ReadUInt(32)
	local entries = net.ReadTable() or {}

	if IsValid(ix.gui.havenCassetteEditor) then
		ix.gui.havenCassetteEditor:Remove()
	end

	ix.gui.havenCassetteEditor = vgui.Create("ixHavenCassetteEditor")
	ix.gui.havenCassetteEditor:SetCassette(itemID, entries)
end)
