-- Client editor for Admin Personalization Tool instance edits.

ix.itemforge = ix.itemforge or {}

if CLIENT then
	net.Receive("ixItemForgePersonalizeIconRefresh", function()
		local itemID = net.ReadUInt(32)
		local item = ix.item.instances and ix.item.instances[itemID]
		if not item then return end

		-- Force rebake when model / iconCam / exRender changed on this instance.
		if ix.itemforge.GetOrBakeInstanceIcon then
			ix.itemforge.GetOrBakeInstanceIcon(item, true)
		end

		if ix.itemforge.RefreshItemIconEverywhere then
			ix.itemforge.RefreshItemIconEverywhere(itemID)
		elseif ix.itemforge.SyncInventoryIcon and ix.itemforge.RefreshAllIconsInPanel then
			timer.Simple(0.15, function()
				if IsValid(ix.gui.inv1) then
					ix.itemforge.RefreshAllIconsInPanel(ix.gui.inv1)
				end
			end)
		end
	end)
end

local function addLabeledEntry(parent, label, multiline, tall)
	local wrap = parent:Add("DPanel")
	wrap:Dock(TOP)
	wrap:SetTall(tall or (multiline and 90 or 48))
	wrap:DockMargin(0, 0, 0, 6)
	wrap.Paint = function() end

	local lbl = wrap:Add("DLabel")
	lbl:Dock(TOP)
	lbl:SetTall(16)
	lbl:SetText(label)
	lbl:SetTextColor(Color(220, 224, 232))

	local entry = wrap:Add("DTextEntry")
	entry:Dock(FILL)
	entry:SetMultiline(multiline == true)
	if multiline then
		entry:SetContentAlignment(7)
	end

	return entry
end

local function traitsToText(traits)
	if istable(traits) then
		return table.concat(traits, ", ")
	end
	return tostring(traits or "")
end

function ix.itemforge.OpenPersonalizeEditor(item)
	if not istable(item) or not item.id then return end
	if IsValid(ix.itemforge._personalizeFrame) then
		ix.itemforge._personalizeFrame:Remove()
	end

	local snap = ix.itemforge.GetInstancePersonalizeSnapshot(item)
	local hasSf = istable(snap.sf) and next(snap.sf) ~= nil

	local frame = vgui.Create("DFrame")
	ix.itemforge._personalizeFrame = frame
	frame:SetTitle("Personalize Instance — " .. tostring(item.uniqueID or "?"))
	frame:SetSize(math.min(520, ScrW() * 0.9), math.min(hasSf and 820 or 680, ScrH() * 0.92))
	frame:Center()
	frame:MakePopup()
	frame:SetDeleteOnClose(true)

	local scroll = frame:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(8, 4, 8, 4)

	local nameEntry = addLabeledEntry(scroll, "Name (instance)", false, 48)
	nameEntry:SetValue(tostring(snap.customName or ""))
	nameEntry:SetPlaceholderText("Leave blank to use definition name")

	local definition = item.uniqueID and ix.item.list[item.uniqueID]
	local defW = (definition and definition.width) or 1
	local defH = (definition and definition.height) or 1

	local widthEntry = addLabeledEntry(scroll, "Grid width (instance)", false, 48)
	widthEntry:SetValue(snap.gridW ~= nil and snap.gridW ~= "" and tostring(snap.gridW) or "")
	widthEntry:SetPlaceholderText("Blank uses definition (" .. tostring(defW) .. ")")
	widthEntry:SetNumeric(true)

	local heightEntry = addLabeledEntry(scroll, "Grid height (instance)", false, 48)
	heightEntry:SetValue(snap.gridH ~= nil and snap.gridH ~= "" and tostring(snap.gridH) or "")
	heightEntry:SetPlaceholderText("Blank uses definition (" .. tostring(defH) .. ")")
	heightEntry:SetNumeric(true)

	local qualityWrap = scroll:Add("DPanel")
	qualityWrap:Dock(TOP)
	qualityWrap:SetTall(48)
	qualityWrap:DockMargin(0, 0, 0, 6)
	qualityWrap.Paint = function() end

	local qualityLbl = qualityWrap:Add("DLabel")
	qualityLbl:Dock(TOP)
	qualityLbl:SetTall(16)
	qualityLbl:SetText("Quality")
	qualityLbl:SetTextColor(Color(220, 224, 232))

	local qualityCombo = qualityWrap:Add("DComboBox")
	qualityCombo:Dock(FILL)
	qualityCombo:AddChoice("(definition default)", "", snap.quality == nil or snap.quality == "")
	local qualities = ix.itemforge.qualities or {}
	local qIds = {}
	for id in pairs(qualities) do
		qIds[#qIds + 1] = tostring(id)
	end
	table.sort(qIds)
	for _, id in ipairs(qIds) do
		local q = qualities[id]
		local label = (q and q.name and (tostring(q.name) .. " [" .. id .. "]")) or id
		qualityCombo:AddChoice(label, id, tostring(snap.quality) == id)
	end
	if snap.quality and snap.quality ~= "" and not qualities[tostring(snap.quality)] then
		qualityCombo:AddChoice(tostring(snap.quality) .. " (current)", tostring(snap.quality), true)
	end

	local modelEntry = addLabeledEntry(scroll, "Model", false, 48)
	modelEntry:SetValue(tostring(snap.model or ""))
	modelEntry:SetPlaceholderText("Leave blank to use definition model")

	-- Skin dropdown. Choices are built from the model's real skin count (re-built when the model field changes).
	local skinWrap = scroll:Add("DPanel")
	skinWrap:Dock(TOP)
	skinWrap:SetTall(48)
	skinWrap:DockMargin(0, 0, 0, 6)
	skinWrap.Paint = function() end

	local skinLbl = skinWrap:Add("DLabel")
	skinLbl:Dock(TOP)
	skinLbl:SetTall(16)
	skinLbl:SetText("Skin")
	skinLbl:SetTextColor(Color(220, 224, 232))

	local skinCombo = skinWrap:Add("DComboBox")
	skinCombo:Dock(FILL)

	local function currentModelPath()
		local mdl = string.Trim(modelEntry:GetValue() or "")
		if mdl == "" then
			mdl = (isfunction(item.GetModel) and item:GetModel()) or (definition and definition.model) or item.model or ""
		end
		return tostring(mdl or "")
	end

	local function modelSkinCount(mdl)
		if mdl == "" or not util.IsValidModel(mdl) then return 1 end

		local probe = ClientsideModel(mdl, RENDERGROUP_OTHER)
		if not IsValid(probe) then return 1 end

		local count = probe:SkinCount() or 1
		probe:Remove()

		return math.max(1, count)
	end

	local function rebuildSkinChoices(selected)
		skinCombo:Clear()

		local picked = tonumber(selected)
		skinCombo:AddChoice("(definition default)", "", picked == nil)

		local count = modelSkinCount(currentModelPath())
		-- Keep a saved skin visible even if the model reports fewer skins than it.
		if picked and picked + 1 > count then
			count = picked + 1
		end

		for i = 0, count - 1 do
			skinCombo:AddChoice("Skin " .. i, i, picked == i)
		end
	end

	rebuildSkinChoices(snap.skin)

	local baseModelLoseFocus = modelEntry.OnLoseFocus
	modelEntry.OnLoseFocus = function(this, ...)
		if IsValid(skinCombo) then
			local _, currentSkin = skinCombo:GetSelected()
			rebuildSkinChoices(currentSkin)
		end

		if isfunction(baseModelLoseFocus) then
			return baseModelLoseFocus(this, ...)
		end
	end

	local bgEntry = addLabeledEntry(scroll, "Bodygroups (one per line: index=value)", true, 90)
	bgEntry:SetValue(ix.itemforge.KeyedMapToText(snap.bodygroup))

	local smEntry = addLabeledEntry(scroll, "Submaterials (one per line: index=path)", true, 90)
	smEntry:SetValue(ix.itemforge.KeyedMapToText(snap.submaterial))

	local descEntry = addLabeledEntry(scroll, "Description (instance)", true, 110)
	descEntry:SetValue(tostring(snap.customDescription or ""))
	descEntry:SetPlaceholderText("Leave blank to use definition description")

	local notesEntry = addLabeledEntry(scroll, "Notes", true, 90)
	notesEntry:SetValue(tostring(snap.notes or ""))

	local weightEntry = addLabeledEntry(scroll, "Weight (kg, instance)", false, 48)
	weightEntry:SetValue(snap.weight ~= nil and snap.weight ~= "" and tostring(snap.weight) or "")
	weightEntry:SetPlaceholderText("Leave blank to use definition weight")
	weightEntry:SetNumeric(true)

	local exWrap = scroll:Add("DPanel")
	exWrap:Dock(TOP)
	exWrap:SetTall(48)
	exWrap:DockMargin(0, 0, 0, 6)
	exWrap.Paint = function() end

	local exLbl = exWrap:Add("DLabel")
	exLbl:Dock(TOP)
	exLbl:SetTall(16)
	exLbl:SetText("exRender (instance only)")
	exLbl:SetTextColor(Color(220, 224, 232))

	local exCombo = exWrap:Add("DComboBox")
	exCombo:Dock(FILL)
	local defEx = definition and definition.exRender == true
	exCombo:AddChoice("(definition default" .. (defEx and ": true)" or ": false/off)"), "", snap.exRender == nil)
	exCombo:AddChoice("true (force ikon bake)", true, snap.exRender == true)
	exCombo:AddChoice("false (force SpawnIcon)", false, snap.exRender == false)

	local iconCamEntry = addLabeledEntry(scroll, "Icon Forge clipboard (instance iconCam)", true, 110)
	iconCamEntry:SetValue(ix.itemforge.FormatIconCamClipboard and ix.itemforge.FormatIconCamClipboard(snap.iconCam) or "")
	iconCamEntry:SetPlaceholderText("Paste ITEM.iconCam = { pos = Vector(...), ang = Angle(...), fov = ... } — blank clears")

	local sfEntries = {}
	if hasSf then
		local sfHeader = scroll:Add("DLabel")
		sfHeader:Dock(TOP)
		sfHeader:SetTall(22)
		sfHeader:DockMargin(0, 8, 0, 4)
		sfHeader:SetText("SF2e stats (this definition has combat fields)")
		sfHeader:SetTextColor(Color(180, 200, 255))
		sfHeader:SetFont("ixSmallFont")

		for _, key in ipairs(ix.itemforge.PERSONALIZE_SF_KEYS) do
			local val = snap.sf[key]
			local label = key
			local multiline = false
			local text = ""

			if key == "sfTraits" then
				text = traitsToText(val)
				label = "sfTraits (comma-separated)"
			elseif val == nil then
				text = ""
			elseif isbool(val) then
				text = val and "1" or "0"
			else
				text = tostring(val)
			end

			local entry = addLabeledEntry(scroll, label, multiline, 44)
			entry:SetValue(text)
			sfEntries[key] = entry
		end
	end

	local btnRow = frame:Add("DPanel")
	btnRow:Dock(BOTTOM)
	btnRow:SetTall(36)
	btnRow:DockMargin(8, 4, 8, 8)
	btnRow.Paint = function() end

	local saveBtn = btnRow:Add("DButton")
	saveBtn:Dock(RIGHT)
	saveBtn:SetWide(120)
	saveBtn:SetText("Apply")
	saveBtn.DoClick = function()
		local _, qualityId = qualityCombo:GetSelected()
		qualityId = qualityId or ""

		local _, skinId = skinCombo:GetSelected()
		if skinId == nil then skinId = "" end

		local _, exId = exCombo:GetSelected()
		if exId == nil then exId = "" end

		local payload = {
			skin = skinId,
			customName = nameEntry:GetValue() or "",
			gridW = widthEntry:GetValue() or "",
			gridH = heightEntry:GetValue() or "",
			quality = qualityId,
			model = modelEntry:GetValue() or "",
			bodygroup = bgEntry:GetValue() or "",
			submaterial = smEntry:GetValue() or "",
			customDescription = descEntry:GetValue() or "",
			notes = notesEntry:GetValue() or "",
			weight = weightEntry:GetValue() or "",
			exRender = exId,
			iconCamRaw = iconCamEntry:GetValue() or "",
		}

		if hasSf then
			payload.sf = {}
			for key, entry in pairs(sfEntries) do
				if IsValid(entry) then
					payload.sf[key] = entry:GetValue() or ""
				end
			end
		end

		net.Start("ixItemForgePersonalizeApply")
			net.WriteUInt(item.id, 32)
			net.WriteTable(payload)
		net.SendToServer()

		frame:Close()
	end

	local cancelBtn = btnRow:Add("DButton")
	cancelBtn:Dock(RIGHT)
	cancelBtn:SetWide(100)
	cancelBtn:DockMargin(0, 0, 8, 0)
	cancelBtn:SetText("Cancel")
	cancelBtn.DoClick = function()
		frame:Close()
	end
end
