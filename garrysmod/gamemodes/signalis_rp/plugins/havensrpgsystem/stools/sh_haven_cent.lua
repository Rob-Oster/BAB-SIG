TOOL.Tab = "Main"
TOOL.Category = "Haven's Tools"
TOOL.Name = "#tool.haven_cent.name"
TOOL.Command = "gmod_tool haven_cent"
TOOL.ConfigName = "haven_cent"
TOOL.AddToMenu = false

TOOL.ClientConVar = {
	preset = "protektor_grunt"
}

TOOL.Information = {
	{name = "left"},
	{name = "right"},
	{name = "reload"}
}

local function isAdmin(ply)
	return IsValid(ply) and ply:IsAdmin()
end

function TOOL:LeftClick(trace)
	if (!trace or !trace.Hit) then
		return false
	end

	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	-- Click begins a drag; spawn happens on release (client Think → net).
	if (CLIENT) then
		if (!IsValid(trace.Entity) or trace.Entity:IsWorld()) then
			self.DragOrigin = trace.HitPos
			self.DragYaw = owner:EyeAngles().y
			self.DragTip = trace.HitPos
		end
	end

	return true
end

function TOOL:RightClick(trace)
	if (CLIENT) then
		net.Start("ixSf2eCentEditorRequest")
			net.WriteUInt(IsValid(trace.Entity) and trace.Entity:EntIndex() or 0, 16)
		net.SendToServer()
	end

	return true
end

function TOOL:Reload(trace)
	if (CLIENT) then
		if (ix.haven and ix.haven.rpg and ix.haven.rpg.RequestCentPresetCatalog) then
			ix.haven.rpg.RequestCentPresetCatalog()
		else
			net.Start("ixSf2eCentPresetCatalog")
			net.SendToServer()
		end

		notification.AddLegacy("Refreshing CENT preset list…", NOTIFY_GENERIC, 2)
	end

	return true
end

function TOOL:Deploy()
	if (CLIENT) then
		if (ix.haven and ix.haven.rpg and ix.haven.rpg.RequestCentPresetCatalog) then
			ix.haven.rpg.RequestCentPresetCatalog()
		else
			net.Start("ixSf2eCentPresetCatalog")
			net.SendToServer()
		end
	end
end

function TOOL:Think()
	if (!CLIENT) then
		return
	end

	local owner = self:GetOwner()

	if (!IsValid(owner) or owner != LocalPlayer()) then
		return
	end

	if (owner:KeyDown(IN_ATTACK) and self.DragOrigin) then
		local tr = owner:GetEyeTrace()
		local tip = tr.HitPos
		self.DragTip = tip

		if (tip:DistToSqr(self.DragOrigin) > 36) then
			local dir = tip - self.DragOrigin
			dir.z = 0

			if (dir:LengthSqr() > 1) then
				self.DragYaw = dir:Angle().y
			end
		end
	elseif (self.DragOrigin) then
		if (IsFirstTimePredicted()) then
			local preset = self:GetClientInfo("preset")

			if (!isstring(preset) or preset == "") then
				preset = "protektor_grunt"
			end

			net.Start("ixSf2eCentSpawnDrag")
				net.WriteString(preset)
				net.WriteVector(self.DragOrigin)
				net.WriteFloat(self.DragYaw or owner:EyeAngles().y)
			net.SendToServer()
		end

		self.DragOrigin = nil
		self.DragTip = nil
		self.DragYaw = nil
	end
end

function TOOL:DrawHUD()
	if (!self.DragOrigin) then
		return
	end

	local origin = self.DragOrigin:ToScreen()
	local yaw = self.DragYaw or 0
	local tipWorld = self.DragOrigin + Angle(0, yaw, 0):Forward() * 64
	local tip = tipWorld:ToScreen()

	surface.SetDrawColor(220, 64, 70, 220)
	surface.DrawLine(origin.x, origin.y, tip.x, tip.y)
	draw.SimpleText("●", "DermaDefaultBold", origin.x, origin.y, Color(220, 64, 70), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(string.format("Facing %d°", math.floor(yaw)), "DermaDefault", tip.x, tip.y - 14, Color(220, 64, 70), TEXT_ALIGN_CENTER)
end

if (CLIENT) then
	language.Add("tool.haven_cent.name", "CENT Spawner")
	language.Add("tool.haven_cent.desc", "Spawn Haven CENT presets. Click and drag to set facing.")
	language.Add("tool.haven_cent.left", "Click-drag on the world: place + face direction")
	language.Add("tool.haven_cent.right", "Open CENT creator (aimed CENT if any)")
	language.Add("tool.haven_cent.reload", "Refresh preset list")

	local archiveFrame

	local function allRows()
		local havenRpg = ix.haven and ix.haven.rpg

		return (havenRpg and havenRpg._centCatalogRows) or {}
	end

	local function activeRows()
		local list = {}

		for _, row in ipairs(allRows()) do
			if (!row.archived) then
				list[#list + 1] = row
			end
		end

		return list
	end

	local function openArchiveBrowser()
		if (IsValid(archiveFrame)) then
			archiveFrame:Remove()
		end

		local UI = ix.haven and ix.haven.sf2eUI
		local C = UI and UI.colors or {}

		archiveFrame = vgui.Create("DFrame")
		archiveFrame:SetSize(math.min(720, ScrW() * 0.7), math.min(520, ScrH() * 0.7))
		archiveFrame:Center()
		archiveFrame:SetTitle("")
		archiveFrame:MakePopup()

		if (UI and UI.SkinFrame) then
			UI.SkinFrame(archiveFrame, "CENT Archive / Search", "All presets including archived")
		else
			archiveFrame:SetTitle("CENT Archive / Search")
		end

		local filterFolder = ""
		local searchText = ""
		local showArchivedOnly = false

		local top = archiveFrame:Add("DPanel")
		top:Dock(TOP)
		top:SetTall(64)
		top:DockMargin(10, 48, 10, 4)
		top.Paint = function() end

		local search = top:Add("DTextEntry")
		search:Dock(TOP)
		search:SetTall(24)
		search:SetPlaceholderText("Search name / id / faction / party / folder…")

		local folderRow = top:Add("DPanel")
		folderRow:Dock(TOP)
		folderRow:SetTall(28)
		folderRow:DockMargin(0, 4, 0, 0)
		folderRow.Paint = function() end

		local folderCombo = folderRow:Add("DComboBox")
		folderCombo:Dock(LEFT)
		folderCombo:SetWide(220)
		folderCombo:SetValue("All folders")

		local archivedCheck = folderRow:Add("DCheckBoxLabel")
		archivedCheck:Dock(LEFT)
		archivedCheck:DockMargin(12, 4, 0, 0)
		archivedCheck:SetText("Archived only")
		archivedCheck:SetTextColor(C.text or color_white)
		archivedCheck:SetValue(false)

		local list = archiveFrame:Add("DListView")
		list:Dock(FILL)
		list:DockMargin(10, 4, 10, 10)
		list:AddColumn("Folder")
		list:AddColumn("Faction")
		list:AddColumn("Name")
		list:AddColumn("Party")
		list:AddColumn("ID")
		list:AddColumn("Arch")

		local function refillFolders()
			folderCombo:Clear()
			folderCombo:AddChoice("All folders", "")
			folderCombo:AddChoice("(no folder)", "__none__")

			local folders = (ix.haven.rpg and ix.haven.rpg._centCatalogFolders)
				or (ix.haven.rpg and ix.haven.rpg.GetCentPresetFolders and ix.haven.rpg.GetCentPresetFolders(ix.haven.rpg._centPresetMap))
				or {}

			for _, folder in ipairs(folders) do
				if (folder != "") then
					folderCombo:AddChoice(folder, folder)
				end
			end
		end

		local function matches(row)
			if (showArchivedOnly and !row.archived) then
				return false
			end

			if (filterFolder == "__none__" and (row.folder or "") != "") then
				return false
			end

			if (filterFolder != "" and filterFolder != "__none__" and (row.folder or "") != filterFolder) then
				return false
			end

			if (searchText == "") then
				return true
			end

			local hay = string.lower(table.concat({
				tostring(row.name or ""),
				tostring(row.id or ""),
				tostring(row.faction or ""),
				tostring(row.partyId or ""),
				tostring(row.folder or ""),
				tostring(row.allegiance or "")
			}, " "))

			return string.find(hay, searchText, 1, true) != nil
		end

		local function refill()
			list:Clear()

			for _, row in ipairs(allRows()) do
				if (matches(row)) then
					list:AddLine(
						row.folder != "" and row.folder or "—",
						row.faction or "Unsorted",
						row.name or row.id,
						row.partyId != "" and row.partyId or "—",
						row.id,
						row.archived and "Y" or ""
					)
				end
			end
		end

		search.OnChange = function(me)
			searchText = string.lower(string.Trim(me:GetText() or ""))
			refill()
		end

		folderCombo.OnSelect = function(_, _, _, data)
			filterFolder = data or ""
			refill()
		end

		archivedCheck.OnChange = function(_, val)
			showArchivedOnly = val == true
			refill()
		end

		list.OnRowSelected = function(_, _, line)
			local id = line:GetColumnText(5)

			RunConsoleCommand("haven_cent_preset", id)
			notification.AddLegacy("Selected preset: " .. id, NOTIFY_GENERIC, 2)
		end

		refillFolders()
		refill()
	end

	function TOOL.BuildCPanel(panel)
		panel:Help("Haven CENT Spawner")
		panel:Help("Equip the Tool Gun, pick a preset below, then click-drag on the floor to spawn facing that direction. Archived presets live in Archive / Search.")

		local selected = GetConVar("haven_cent_preset")
		local label = panel:Help("Preset: " .. (selected and selected:GetString() or "protektor_grunt"))

		local list = vgui.Create("DListView")
		list:SetTall(240)
		list:AddColumn("Folder")
		list:AddColumn("Faction")
		list:AddColumn("Name")
		list:AddColumn("ID")

		local function refill()
			list:Clear()

			for _, row in ipairs(activeRows()) do
				list:AddLine(
					(row.folder and row.folder != "") and row.folder or "—",
					row.faction or "Unsorted",
					row.name or row.id,
					row.id
				)
			end
		end

		refill()

		list.OnRowSelected = function(_, _, line)
			local id = line:GetColumnText(4)

			RunConsoleCommand("haven_cent_preset", id)
			label:SetText("Preset: " .. id)
		end

		panel:AddItem(list)

		local refresh = panel:Button("Refresh presets")
		refresh.DoClick = function()
			if (ix.haven and ix.haven.rpg and ix.haven.rpg.RequestCentPresetCatalog) then
				ix.haven.rpg.RequestCentPresetCatalog()
			else
				net.Start("ixSf2eCentPresetCatalog")
				net.SendToServer()
			end

			timer.Simple(0.35, refill)
		end

		local editor = panel:Button("Open CENT Creator")
		editor.DoClick = function()
			net.Start("ixSf2eCentEditorRequest")
				net.WriteUInt(0, 16)
			net.SendToServer()
		end

		local archive = panel:Button("Archive / Search (all CENTs)")
		archive.DoClick = function()
			openArchiveBrowser()
		end

		hook.Add("ixSf2eCentCatalogUpdated", "ixSf2eCentToolPanel", function()
			if (IsValid(list)) then
				refill()
			end
		end)
	end
end
