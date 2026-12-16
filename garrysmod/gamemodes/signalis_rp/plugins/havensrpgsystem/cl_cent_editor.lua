if (!CLIENT) then return end

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI and UI.colors or {}

local editorFrame
local draft = {}
local catalog = {presets = {}, catalog = {}}
local factionChoices = {"Unsorted", "Gestalt", "Replika", "Eusan Empire"}
local sequenceCache = {}
local sequenceCallbacks = {}

hook.Add("ixSf2eCentCatalogUpdated", "ixSf2eCentEditorCatalog", function(payload)
	catalog = {
		catalog = (payload and payload.catalog) or (rpg and rpg._centCatalogRows) or {},
		presets = (payload and payload.presets) or (rpg and rpg._centPresetMap) or {}
	}
end)

net.Receive("ixSf2eCentSequences", function()
	local model = net.ReadString()
	local count = net.ReadUInt(16)
	local list = {}

	for i = 1, count do
		list[i] = net.ReadString()
	end

	sequenceCache[model] = list

	local cb = sequenceCallbacks[model]

	if (isfunction(cb)) then
		cb(list)
		sequenceCallbacks[model] = nil
	end
end)

local function requestSequences(model, cb)
	model = tostring(model or "")

	if (sequenceCache[model]) then
		if (isfunction(cb)) then
			cb(sequenceCache[model])
		end

		return
	end

	sequenceCallbacks[model] = cb
	net.Start("ixSf2eCentSequences")
		net.WriteString(model)
	net.SendToServer()
end

local function addLabeledEntry(parent, label, value, onChange)
	local row = parent:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 4)
	row:SetTall(28)
	row.Paint = function() end

	local lbl = row:Add("DLabel")
	lbl:Dock(LEFT)
	lbl:SetWide(150)
	lbl:SetText(label)
	lbl:SetTextColor(C.text or color_white)
	lbl:SetFont("ixSf2eSmall")

	local entry = row:Add("DTextEntry")
	entry:Dock(FILL)
	entry:SetText(tostring(value or ""))
	entry.OnChange = function(me)
		if (onChange) then
			onChange(me:GetText())
		end
	end

	return entry
end

local function addCheckbox(parent, label, value, onChange)
	local box = parent:Add("DCheckBoxLabel")
	box:Dock(TOP)
	box:DockMargin(0, 0, 0, 4)
	box:SetText(label)
	box:SetTextColor(C.text or color_white)
	box:SetValue(value and 1 or 0)
	box.OnChange = function(_, val)
		if (onChange) then
			onChange(val)
		end
	end

	return box
end

local function addCombo(parent, label, choices, selected, onChange)
	local row = parent:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 4)
	row:SetTall(28)
	row.Paint = function() end

	local lbl = row:Add("DLabel")
	lbl:Dock(LEFT)
	lbl:SetWide(150)
	lbl:SetText(label)
	lbl:SetTextColor(C.text or color_white)
	lbl:SetFont("ixSf2eSmall")

	local combo = row:Add("DComboBox")
	combo:Dock(FILL)
	combo:SetValue(tostring(selected or ""))

	for _, choice in ipairs(choices or {}) do
		combo:AddChoice(choice)
	end

	combo.OnSelect = function(_, _, value)
		if (onChange) then
			onChange(value)
		end
	end

	return combo
end

--- PAC3-style searchable enum popup (see CapsAdmin/pac3 pace.CreateSearchList).
--- Avoids laggy DComboBox when a model has hundreds of sequences.
local activeSearchList

local function closeActiveSearchList()
	if (IsValid(activeSearchList)) then
		activeSearchList:Remove()
	end

	activeSearchList = nil
end

local function openSearchableList(title, items, current, onSelect)
	closeActiveSearchList()

	local frame = vgui.Create("DFrame")
	frame:SetTitle(tostring(title or "Select"))
	frame:SetSize(340, 380)
	frame:Center()
	frame:SetSizable(true)
	frame:MakePopup()
	frame:MoveToFront()
	frame:RequestFocus()
	activeSearchList = frame

	local hookId = "ixSf2eCentSearchList_" .. tostring(frame)
	-- Ignore SelectItem() during rebuild — it fires OnRowSelected and was closing the popup instantly.
	local suppressSelect = false

	frame.OnRemove = function()
		hook.Remove("GUIMousePressed", hookId)

		if (activeSearchList == frame) then
			activeSearchList = nil
		end
	end

	local list = vgui.Create("DListView", frame)
	list:Dock(FILL)
	list:SetMultiSelect(false)
	list:AddColumn("enum")

	local sorted = {}

	for _, item in ipairs(items or {}) do
		sorted[#sorted + 1] = tostring(item)
	end

	table.sort(sorted, function(a, b)
		return string.lower(a) < string.lower(b)
	end)

	local function applySelection(line)
		if (suppressSelect or !IsValid(line)) then
			return
		end

		local value = line:GetColumnText(1)

		if (onSelect) then
			onSelect(value)
		end

		frame:Remove()
	end

	local function rebuild(pattern)
		suppressSelect = true
		list:Clear()
		pattern = string.lower(tostring(pattern or ""))

		local firstLine

		for _, name in ipairs(sorted) do
			if (pattern == "" or string.find(string.lower(name), pattern, 1, true)) then
				local line = list:AddLine(name)

				if (!IsValid(firstLine)) then
					firstLine = line
				end

				if (current != nil and tostring(current) == name) then
					list:SelectItem(line)
				end
			end
		end

		suppressSelect = false

		return firstLine
	end

	list.OnRowSelected = function(_, _, line)
		applySelection(line)
	end

	local search = vgui.Create("DTextEntry", frame)
	search:Dock(BOTTOM)
	search:SetUpdateOnType(true)
	search.OnValueChange = function(_, text)
		rebuild(text)
	end
	search.OnEnter = function(me)
		local first = rebuild(me:GetValue())

		if (IsValid(first)) then
			applySelection(first)
		end
	end
	search:RequestFocus()

	rebuild("")

	-- Delay click-outside so the opening click cannot instantly dismiss the panel.
	timer.Simple(0, function()
		if (!IsValid(frame)) then
			return
		end

		hook.Add("GUIMousePressed", hookId, function()
			if (!IsValid(frame)) then
				hook.Remove("GUIMousePressed", hookId)
				return
			end

			local mx, my = input.GetCursorPos()
			local x, y = frame:GetPos()

			if (mx < x or my < y or mx > x + frame:GetWide() or my > y + frame:GetTall()) then
				frame:Remove()
			end
		end)
	end)

	return frame
end

local function addSearchableSelect(parent, label, choices, selected, onChange)
	local row = parent:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 4)
	row:SetTall(28)
	row.Paint = function() end

	local lbl = row:Add("DLabel")
	lbl:Dock(LEFT)
	lbl:SetWide(150)
	lbl:SetText(label)
	lbl:SetTextColor(C.text or color_white)
	lbl:SetFont("ixSf2eSmall")

	local btn = row:Add("DButton")
	btn:Dock(FILL)
	btn:SetText(tostring(selected or "") != "" and tostring(selected) or "(none)")
	btn:SetContentAlignment(4)
	btn.DoClick = function()
		openSearchableList(label, choices, selected, function(value)
			selected = value
			btn:SetText(value != "" and value or "(none)")

			if (onChange) then
				onChange(value)
			end
		end)
	end

	return btn
end

local function clearPanel(host)
	if (!IsValid(host)) then
		return
	end

	for _, child in ipairs(host:GetChildren()) do
		if (IsValid(child)) then
			child:Remove()
		end
	end
end

local function languageDisplayName(uid, def)
	if (istable(def) and isstring(def.name) and def.name != "") then
		return def.name
	end

	return tostring(uid or "")
end

--- Query bodygroups for a model via a temporary clientside entity.
local function modelBodygroups(modelPath)
	modelPath = tostring(modelPath or "")

	if (modelPath == "") then
		return {}
	end

	local ent = ClientsideModel(modelPath)

	if (!IsValid(ent)) then
		return {}
	end

	ent:SetNoDraw(true)

	local out = {}

	for _, group in ipairs(ent:GetBodyGroups() or {}) do
		out[#out + 1] = {
			id = group.id,
			name = group.name or tostring(group.id),
			num = group.num or 0,
		}
	end

	ent:Remove()

	return out
end

local function rebuildBodygroupPanel(host)
	if (!IsValid(host)) then
		return
	end

	if (host.Clear) then
		host:Clear()
	else
		clearPanel(host)
	end

	draft.bodygroups = istable(draft.bodygroups) and draft.bodygroups or {}

	local header = host:Add("DLabel")
	header:Dock(TOP)
	header:SetTall(22)
	header:SetText("Bodygroups")
	header:SetFont("ixSf2eSmallBold")
	header:SetTextColor(C.brassBright or color_white)

	local groups = modelBodygroups(draft.model)

	if (#groups == 0) then
		local empty = host:Add("DLabel")
		empty:Dock(TOP)
		empty:SetTall(20)
		empty:SetText("No bodygroups on this model (set Model first).")
		empty:SetFont("ixSf2eTiny")
		empty:SetTextColor(C.textDim or Color(180, 180, 180))

		return
	end

	-- Prefer numeric ids in draft; also accept name keys from older presets.
	local function readGroupValue(group)
		local byId = draft.bodygroups[group.id]

		if (byId != nil) then
			return tonumber(byId) or 0
		end

		local byName = draft.bodygroups[group.name]

		if (byName != nil) then
			return tonumber(byName) or 0
		end

		return 0
	end

	for _, group in ipairs(groups) do
		local row = host:Add("DPanel")
		row:Dock(TOP)
		row:SetTall(26)
		row:DockMargin(0, 0, 0, 2)
		row.Paint = function() end

		local lbl = row:Add("DLabel")
		lbl:Dock(LEFT)
		lbl:SetWide(180)
		lbl:SetText(string.format("%s [%d]", group.name, group.id))
		lbl:SetTextColor(C.text or color_white)
		lbl:SetFont("ixSf2eTiny")

		local maxVal = math.max(0, (group.num or 1) - 1)
		local wang = row:Add("DNumberWang")
		wang:Dock(RIGHT)
		wang:SetWide(64)
		wang:SetMin(0)
		wang:SetMax(maxVal)
		wang:SetValue(math.Clamp(readGroupValue(group), 0, maxVal))
		wang.OnValueChanged = function(_, val)
			val = math.Clamp(math.floor(tonumber(val) or 0), 0, maxVal)
			-- Keep explicit 0 so Apply can clear a previously non-zero bodygroup.
			draft.bodygroups[group.name] = nil
			draft.bodygroups[group.id] = val
		end
	end
end

local function rebuildLanguagePanel(host)
	if (host.Clear) then
		host:Clear()
	else
		clearPanel(host)
	end

	draft.languages = rpg.NormalizeCentLanguages(draft.languages)

	-- Same category rails / sort order as Haven's Languages help + lang menu.
	local groups = {}

	if (rpg.BuildLanguageCategoryGroups) then
		groups = rpg.BuildLanguageCategoryGroups({includeHidden = true}) or {}
	end

	if (#groups == 0 and ix.languages and ix.languages.GetAll) then
		local flat = {}

		for uid, def in pairs(ix.languages:GetAll() or {}) do
			flat[#flat + 1] = {uid = uid, def = def, langDef = def}
		end

		table.sort(flat, function(a, b)
			return string.lower(languageDisplayName(a.uid, a.def)) < string.lower(languageDisplayName(b.uid, b.def))
		end)

		groups = {{ck = "", name = "Languages", entries = flat}}
	end

	local nameByUid = {}

	for _, group in ipairs(groups) do
		if (isstring(group.name) and group.name != "" and group.ck != "") then
			local catHdr = host:Add("DLabel")
			catHdr:Dock(TOP)
			catHdr:SetTall(20)
			catHdr:DockMargin(0, 8, 0, 2)
			catHdr:SetFont("ixSf2eSmallBold")
			catHdr:SetTextColor(C.brassBright or C.brass or color_white)
			catHdr:SetText(string.upper(group.name))
		end

		for _, entry in ipairs(group.entries or {}) do
			local uid = entry.uid
			local def = entry.def or entry.langDef
			local display = languageDisplayName(uid, def)
			nameByUid[uid] = display

			local row = host:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(24)
			row:DockMargin(0, 0, 0, 2)
			row.Paint = function() end

			local lbl = row:Add("DLabel")
			lbl:Dock(LEFT)
			lbl:SetWide(220)
			lbl:SetText(display)
			lbl:SetTextColor(C.text or color_white)
			lbl:SetFont("ixSf2eTiny")

			local wang = row:Add("DNumberWang")
			wang:Dock(RIGHT)
			wang:SetWide(64)
			wang:SetMin(0)
			wang:SetMax(100)
			wang:SetValue(draft.languages[uid] or 0)
			wang.OnValueChanged = function(_, val)
				val = math.Clamp(math.floor(tonumber(val) or 0), 0, 100)

				if (val <= 0) then
					draft.languages[uid] = nil
				else
					draft.languages[uid] = val
				end
			end
		end
	end

	local defChoices = {""}
	local defLabels = {[""] = ""}
	local selectedLabel = ""

	for uid in pairs(draft.languages or {}) do
		local label = nameByUid[uid] or uid
		defChoices[#defChoices + 1] = label
		defLabels[label] = uid

		if (uid == (draft.defaultSpeakLanguage or "")) then
			selectedLabel = label
		end
	end

	table.sort(defChoices, function(a, b)
		if (a == "") then
			return true
		end

		if (b == "") then
			return false
		end

		return string.lower(a) < string.lower(b)
	end)

	addCombo(host, "Default speak", defChoices, selectedLabel, function(v)
		draft.defaultSpeakLanguage = defLabels[v] or ""
	end)
end

local function rebuildAnimCombos(host, sequences)
	clearPanel(host)

	local header = host:Add("DLabel")
	header:Dock(TOP)
	header:SetTall(22)
	header:SetText("Idle Animations")
	header:SetFont("ixSf2eSmallBold")
	header:SetTextColor(C.brassBright or color_white)

	draft.anims = draft.anims or {}
	sequences = sequences or {""}

	local choices = {""}

	for _, name in ipairs(sequences) do
		choices[#choices + 1] = name
	end

	for _, slot in ipairs(rpg.CENT_ANIM_SLOTS or {}) do
		-- Searchable popup instead of DComboBox — model sequence lists are huge.
		addSearchableSelect(host, slot.label, choices, draft.anims[slot.id] or "", function(v)
			draft.anims[slot.id] = v
		end)
	end
end

function rpg.OpenCentEditorPanel(payload)
	payload = payload or {}
	draft = rpg.BuildCentPresetFromState(payload.draft or {})
	catalog = payload.catalog or catalog
	factionChoices = payload.factions or factionChoices

	if (istable(catalog)) then
		rpg._centCatalogRows = catalog.catalog or rpg._centCatalogRows or {}
		rpg._centPresetMap = catalog.presets or rpg._centPresetMap or {}
	end

	if (IsValid(editorFrame)) then
		editorFrame:Remove()
	end

	local frame = vgui.Create("DFrame")
	frame:SetSize(math.min(920, ScrW() * 0.9), math.min(720, ScrH() * 0.9))
	frame:Center()
	frame:MakePopup()

	if (UI and UI.SkinFrame) then
		UI.SkinFrame(frame, "CENT Creator", "Using the editor, you can make presets, load existing presets other staff have made as baselines, and even modify existing CENTs.")
	else
		frame:SetTitle("CENT Creator")
	end

	editorFrame = frame

	local body = frame:Add("DPanel")
	body:Dock(FILL)
	body:DockMargin(12, 40, 12, 12)
	body.Paint = function(_, w, h)
		if (UI and UI.PaintWell) then
			UI.PaintWell(w, h)
		else
			surface.SetDrawColor(20, 16, 18)
			surface.DrawRect(0, 0, w, h)
		end
	end

	local left = body:Add("DScrollPanel")
	left:Dock(LEFT)
	left:SetWide(430)
	left:DockMargin(8, 8, 4, 8)

	local right = body:Add("DPanel")
	right:Dock(FILL)
	right:DockMargin(4, 8, 8, 8)
	right.Paint = function() end

	-- Preset baseline (active + archived; archived tagged in the label)
	local presetIds = {""}

	for _, row in ipairs((catalog and catalog.catalog) or {}) do
		local tag = row.archived and "[A] " or ""
		local fold = (row.folder and row.folder != "") and (row.folder .. " / ") or ""
		presetIds[#presetIds + 1] = string.format("%s%s%s / %s (%s)", tag, fold, row.faction, row.name, row.id)
	end

	local loadCombo = addCombo(left, "Load preset", presetIds, "", function(value)
		local id = string.match(value or "", "%(([^%)]+)%)$")

		if (!id or !catalog.presets or !catalog.presets[id]) then
			return
		end

		local keepEdit = draft._editEntIndex
		draft = rpg.BuildCentPresetFromState(table.Copy(catalog.presets[id]))
		draft._editEntIndex = keepEdit
		draft._presetId = id
		rpg.OpenCentEditorPanel({draft = draft, catalog = catalog, factions = factionChoices})
	end)

	addLabeledEntry(left, "Preset id", draft._presetId or "", function(v)
		draft._presetId = v
	end)

	addLabeledEntry(left, "True name", draft.name, function(v) draft.name = v end)
	addLabeledEntry(left, "Unrecognized", draft.unrecognizedName, function(v) draft.unrecognizedName = v end)
	addLabeledEntry(left, "Description", draft.description, function(v) draft.description = v end)
	addLabeledEntry(left, "Custom info", draft.customInfo, function(v) draft.customInfo = v end)
	addLabeledEntry(left, "Persistent action", draft.persistentAction, function(v) draft.persistentAction = v end)
	addLabeledEntry(left, "Emergent action", draft.emergentAction, function(v) draft.emergentAction = v end)
	addLabeledEntry(left, "Allegiance", draft.allegiance or "Hostiles", function(v) draft.allegiance = v end)
	addLabeledEntry(left, "Party id", draft.partyId or "", function(v) draft.partyId = v end)
	addLabeledEntry(left, "Folder", draft.folder or "", function(v) draft.folder = v end)

	addCombo(left, "Faction (organize)", factionChoices, draft.faction or "Unsorted", function(v)
		draft.faction = v
	end)

	addCheckbox(left, "Archived (hide from main spawner)", draft.archived == true, function(v)
		draft.archived = v
	end)

	local bodygroupHost
	local animHost

	addLabeledEntry(left, "Model", draft.model, function(v)
		draft.model = v
		-- Model swap invalidates prior bodygroup ids/names.
		draft.bodygroups = {}
		requestSequences(v, function(list)
			if (IsValid(animHost)) then
				rebuildAnimCombos(animHost, list)
			end
		end)

		if (IsValid(bodygroupHost)) then
			rebuildBodygroupPanel(bodygroupHost)
		end
	end)

	addLabeledEntry(left, "Weapon class", draft.weaponClass or "", function(v) draft.weaponClass = v end)
	addLabeledEntry(left, "Level", draft.level, function(v) draft.level = tonumber(v) or draft.level end)
	addLabeledEntry(left, "AC", draft.ac, function(v) draft.ac = tonumber(v) or draft.ac end)
	addLabeledEntry(left, "Max HP", draft.maxHp, function(v) draft.maxHp = tonumber(v) or draft.maxHp end)
	addLabeledEntry(left, "Speed", draft.speed, function(v) draft.speed = tonumber(v) or draft.speed end)
	addLabeledEntry(left, "Flying Speed", draft.flyingSpeed or 0, function(v) draft.flyingSpeed = tonumber(v) or 0 end)
	addLabeledEntry(left, "Perception", draft.perception, function(v) draft.perception = tonumber(v) or draft.perception end)
	addLabeledEntry(left, "Attack mod", draft.attackMod, function(v) draft.attackMod = tonumber(v) or draft.attackMod end)
	addLabeledEntry(left, "Skin", draft.skin or 0, function(v) draft.skin = tonumber(v) or 0 end)
	addLabeledEntry(left, "Material", draft.material or "", function(v) draft.material = v end)
	addLabeledEntry(left, "Color R G B", draft.color and string.format("%d %d %d", draft.color.r or 255, draft.color.g or 255, draft.color.b or 255) or "255 255 255", function(v)
		local r, g, b = string.match(v or "", "(%d+)%s+(%d+)%s+(%d+)")

		if (r) then
			draft.color = {r = tonumber(r), g = tonumber(g), b = tonumber(b), a = 255}
		end
	end)

	addCheckbox(left, "Allow inspect", draft.allowInspect, function(v) draft.allowInspect = v end)
	addCheckbox(left, "Known publicly", draft.knownPublicly, function(v) draft.knownPublicly = v end)
	addCheckbox(left, "Rotate Whole Model Pitch When Flying?", draft.rotateWholeModelPitchWhenFlying != false, function(v)
		draft.rotateWholeModelPitchWhenFlying = v
		draft.rotateWholeModelYawWhenFlying = v -- legacy alias
	end)

	animHost = right:Add("DPanel")
	animHost:Dock(TOP)
	animHost:SetTall(180)
	animHost:DockMargin(0, 0, 0, 8)
	animHost.Paint = function(_, w, h)
		surface.SetDrawColor(10, 8, 9, 180)
		surface.DrawRect(0, 0, w, h)
	end

	bodygroupHost = right:Add("DScrollPanel")
	bodygroupHost:Dock(TOP)
	bodygroupHost:SetTall(150)
	bodygroupHost:DockMargin(0, 0, 0, 8)

	local langHost = right:Add("DScrollPanel")
	langHost:Dock(FILL)
	langHost:DockMargin(0, 0, 0, 0)

	local function refreshAnims(list)
		rebuildAnimCombos(animHost, list)
	end

	requestSequences(draft.model or "", refreshAnims)
	rebuildBodygroupPanel(bodygroupHost)
	rebuildLanguagePanel(langHost)

	local footer = frame:Add("DPanel")
	footer:Dock(BOTTOM)
	footer:SetTall(48)
	footer:DockMargin(12, 0, 12, 10)
	footer.Paint = function() end

	local function footerBtn(text, click)
		local b = footer:Add("DButton")
		b:Dock(LEFT)
		b:DockMargin(0, 4, 8, 4)
		b:SetWide(150)
		b:SetText(text)
		b.DoClick = click

		return b
	end

	footerBtn("Save Preset", function()
		local id = string.Trim(draft._presetId or "")

		if (id == "") then
			id = string.gsub(string.lower(tostring(draft.name or "cent")), "%s+", "_")
		end

		net.Start("ixSf2eCentEditorSave")
			net.WriteString(id)
			net.WriteTable(draft)
		net.SendToServer()
	end)

	footerBtn("Apply to CENT", function()
		net.Start("ixSf2eCentEditorApply")
			net.WriteString("aimed")
			net.WriteTable(draft)
		net.SendToServer()
	end)

	footerBtn("Spawn Draft", function()
		net.Start("ixSf2eCentEditorApply")
			net.WriteString("spawn")
			net.WriteTable(draft)
		net.SendToServer()
	end)

	footerBtn("Reload Anims", function()
		sequenceCache[draft.model or ""] = nil
		requestSequences(draft.model or "", refreshAnims)
	end)

	footerBtn("Reload Bodygroups", function()
		rebuildBodygroupPanel(bodygroupHost)
	end)
end

net.Receive("ixSf2eCentEditorOpen", function()
	local payload = net.ReadTable() or {}
	rpg.OpenCentEditorPanel(payload)
end)
