local PLUGIN = PLUGIN

local PANEL = {}

function PANEL:Init()
	ix.gui.chatSettings = self

	self:SetTitle(L("chatSettings") or "Chat Settings")
	self:SetSize(ScrW() * 0.35, ScrH() * 0.55)
	self:SetSizable(true)
	self:Center()
	self:MakePopup()
	self:SetBackgroundBlur(true)

	self.sheet = self:Add("DPropertySheet")
	self.sheet:Dock(FILL)

	self:BuildGeneralTab()
	self:BuildTabsTab()
	self:BuildFormatTab()
	self:BuildBackgroundTab()
end

function PANEL:BuildGeneralTab()
	local page = vgui.Create("DScrollPanel", self.sheet)
	self.sheet:AddSheet(L("chatSettingsGeneral") or "General", page)

	local function addButton(text, callback)
		local btn = page:Add("DButton")
		btn:Dock(TOP)
		btn:DockMargin(8, 8, 8, 0)
		btn:SetTall(28)
		btn:SetText(text)
		btn.DoClick = callback
		return btn
	end

	addButton(L("chatMarkRead"), function()
		if (IsValid(ix.gui.chat)) then
			for _, v in pairs(ix.gui.chat.tabs:GetTabs()) do
				v:GetButton():SetUnread(false)
			end
		end
	end)

	addButton(L("chatReset"), function()
		if (!IsValid(ix.gui.chat)) then
			return
		end

		local x, y = ix.gui.chat:GetDefaultPosition()
		local width, height = ix.gui.chat:GetDefaultSize()

		ix.gui.chat:SetSize(width, height)
		ix.gui.chat:SetPos(x, y)

		ix.option.Set("chatPosition", "")
		hook.Run("ChatboxPositionChanged", x, y, width, height)
		PLUGIN:SavePosition()
	end)

	addButton(L("chatResetTabs"), function()
		if (!IsValid(ix.gui.chat)) then
			return
		end

		for id, _ in pairs(ix.gui.chat.tabs:GetTabs()) do
			ix.gui.chat.tabs:RemoveTab(id)
		end

		ix.option.Set("chatTabs", "")
	end)
end

function PANEL:BuildTabsTab()
	local page = vgui.Create("DPanel", self.sheet)
	page:DockPadding(8, 8, 8, 8)
	self.sheet:AddSheet(L("chatSettingsTabs") or "Tabs", page)

	local list = page:Add("DListView")
	list:Dock(FILL)
	list:AddColumn(L("chatTabName") or "Tab")
	list:SetMultiSelect(false)
	self.tabList = list

	local controls = page:Add("Panel")
	controls:Dock(BOTTOM)
	controls:SetTall(28)
	controls:DockMargin(0, 8, 0, 0)

	local function refresh()
		list:Clear()

		if (!IsValid(ix.gui.chat)) then
			return
		end

		for id, _ in pairs(ix.gui.chat.tabs:GetTabs()) do
			list:AddLine(id)
		end
	end

	refresh()
	self.RefreshTabs = refresh

	local newBtn = controls:Add("DButton")
	newBtn:Dock(LEFT)
	newBtn:SetWide(100)
	newBtn:SetText(L("chatNewTab"))
	newBtn.DoClick = function()
		if (IsValid(ix.gui.chatTabCustomize)) then
			ix.gui.chatTabCustomize:Remove()
		end

		local panel = vgui.Create("ixChatboxTabCustomize")
		panel.OnTabCreated = function(_, id, filter)
			if (IsValid(ix.gui.chat)) then
				ix.gui.chat:OnTabCreated(id, filter)
				refresh()
			end
		end
	end

	local customizeBtn = controls:Add("DButton")
	customizeBtn:Dock(LEFT)
	customizeBtn:DockMargin(4, 0, 0, 0)
	customizeBtn:SetWide(100)
	customizeBtn:SetText(L("chatCustomize"))
	customizeBtn.DoClick = function()
		local _, line = list:GetSelectedLine()

		if (!line or !IsValid(ix.gui.chat)) then
			return
		end

		local id = line:GetValue(1)
		local tab = ix.gui.chat.tabs:GetTabs()[id]

		if (!tab) then
			return
		end

		if (IsValid(ix.gui.chatTabCustomize)) then
			ix.gui.chatTabCustomize:Remove()
		end

		local panel = vgui.Create("ixChatboxTabCustomize")
		panel:PopulateFromTab(id, tab:GetFilter())
		panel.OnTabUpdated = function(_, tabID, filter, newID)
			if (IsValid(ix.gui.chat)) then
				ix.gui.chat:OnTabUpdated(tabID, filter, newID)
				refresh()
			end
		end
	end

	local closeBtn = controls:Add("DButton")
	closeBtn:Dock(LEFT)
	closeBtn:DockMargin(4, 0, 0, 0)
	closeBtn:SetWide(100)
	closeBtn:SetText(L("chatCloseTab"))
	closeBtn.DoClick = function()
		local _, line = list:GetSelectedLine()

		if (!line or !IsValid(ix.gui.chat)) then
			return
		end

		ix.gui.chat.tabs:RemoveTab(line:GetValue(1))
		PLUGIN:SaveTabs()
		refresh()
	end
end

function PANEL:BuildFormatTab()
	local page = vgui.Create("DPanel", self.sheet)
	page:DockPadding(8, 8, 8, 8)
	self.sheet:AddSheet(L("chatSettingsFormat") or "Format Bar", page)

	local hint = page:Add("DLabel")
	hint:Dock(TOP)
	hint:SetTall(32)
	hint:SetWrap(true)
	hint:SetText(L("chatSettingsFormatHint") or "Enable and reorder the formatting buttons shown under the chat input.")
	hint:SetTextColor(color_white)

	local list = page:Add("DListView")
	list:Dock(FILL)
	list:DockMargin(0, 8, 0, 8)
	list:AddColumn(L("chatFormatEnabled") or "On")
	list:AddColumn(L("chatFormatButton") or "Button")
	list:SetMultiSelect(false)
	self.formatList = list

	local saved = util.JSONToTable(ix.option.Get("chatFormatButtons", "") or "") or {}
	local savedMap = {}

	for i, entry in ipairs(saved) do
		local id = istable(entry) and entry.id or entry
		savedMap[id] = {
			id = id,
			enabled = istable(entry) and entry.enabled != false or true,
			order = i
		}
	end

	local rows = {}

	for i, def in ipairs(ix.chat.format.buttons) do
		local enabled = true

		if (savedMap[def.id] and savedMap[def.id].enabled == false) then
			enabled = false
		end

		rows[#rows + 1] = {
			id = def.id,
			label = def.tip or def.label,
			enabled = enabled,
			order = savedMap[def.id] and savedMap[def.id].order or (100 + i)
		}
	end

	table.sort(rows, function(a, b)
		return a.order < b.order
	end)

	local function rebuild()
		list:Clear()

		for _, row in ipairs(rows) do
			local line = list:AddLine(row.enabled and "Yes" or "No", row.label)
			line.row = row
		end
	end

	rebuild()

	local controls = page:Add("Panel")
	controls:Dock(BOTTOM)
	controls:SetTall(28)

	local function selectedRow()
		local _, line = list:GetSelectedLine()
		return line and line.row, line
	end

	local toggle = controls:Add("DButton")
	toggle:Dock(LEFT)
	toggle:SetWide(90)
	toggle:SetText(L("chatFormatToggle") or "Toggle")
	toggle.DoClick = function()
		local row = selectedRow()

		if (!row) then
			return
		end

		row.enabled = !row.enabled
		rebuild()
	end

	local up = controls:Add("DButton")
	up:Dock(LEFT)
	up:DockMargin(4, 0, 0, 0)
	up:SetWide(70)
	up:SetText("▲")
	up.DoClick = function()
		local row = selectedRow()
		if (!row) then return end

		for i, v in ipairs(rows) do
			if (v == row and i > 1) then
				rows[i], rows[i - 1] = rows[i - 1], rows[i]
				break
			end
		end

		rebuild()
	end

	local down = controls:Add("DButton")
	down:Dock(LEFT)
	down:DockMargin(4, 0, 0, 0)
	down:SetWide(70)
	down:SetText("▼")
	down.DoClick = function()
		local row = selectedRow()
		if (!row) then return end

		for i, v in ipairs(rows) do
			if (v == row and i < #rows) then
				rows[i], rows[i + 1] = rows[i + 1], rows[i]
				break
			end
		end

		rebuild()
	end

	local save = controls:Add("DButton")
	save:Dock(RIGHT)
	save:SetWide(100)
	save:SetText(L("save") or "Save")
	save.DoClick = function()
		local out = {}

		for _, row in ipairs(rows) do
			out[#out + 1] = {id = row.id, enabled = row.enabled}
		end

		ix.chat.format.SaveToolbarButtons(out)

		if (IsValid(ix.gui.chat) and ix.gui.chat.RebuildFormatToolbar) then
			ix.gui.chat:RebuildFormatToolbar()
		end

		self:Remove()
	end
end

function PANEL:BuildBackgroundTab()
	local page = vgui.Create("DPanel", self.sheet)
	page:DockPadding(8, 8, 8, 8)
	self.sheet:AddSheet(L("chatSettingsBackground") or "Background", page)

	local hint = page:Add("DLabel")
	hint:Dock(TOP)
	hint:SetTall(52)
	hint:SetWrap(true)
	hint:SetText(L("chatSettingsBackgroundHint") or "Pick a preset backdrop, None for a solid panel, or paste a custom https URL / local data path below.")
	hint:SetTextColor(color_white)

	local combo = page:Add("DComboBox")
	combo:Dock(TOP)
	combo:DockMargin(0, 8, 0, 0)
	combo:SetTall(28)

	local plugin = ix.plugin.Get("chatbox")
	local defaultID = (plugin and plugin.defaultBackgroundID) or "penrose_512"
	local current = ix.option.Get("chatBackground", defaultID)
	local selectedID = 1
	local optionIndex = 0

	local function addChoice(label, data)
		optionIndex = optionIndex + 1
		combo:AddChoice(label, data, current == data)

		if (current == data) then
			selectedID = optionIndex
		end
	end

	addChoice(L("chatBackgroundNone") or "None (solid)", "none")

	if (plugin and plugin.GetBackgroundPresets) then
		for _, preset in ipairs(plugin:GetBackgroundPresets()) do
			addChoice(preset.name, preset.id)
		end
	else
		addChoice("Penrose 512", defaultID)
	end

	addChoice(L("chatBackgroundCustom") or "Custom (URL / file)", "custom")

	hook.Run("PopulateChatboxBackgroundOptions", combo, current)
	combo:ChooseOptionID(selectedID)

	local function refreshBackground()
		local chatPlugin = ix.plugin.Get("chatbox")

		if (chatPlugin and chatPlugin.InvalidateBackgroundMaterial) then
			chatPlugin:InvalidateBackgroundMaterial()
			chatPlugin:EnsureBackgroundMaterial()
		end
	end

	combo.OnSelect = function(_, _, _, data)
		ix.option.Set("chatBackground", data or defaultID)
		refreshBackground()
	end

	local pathLabel = page:Add("DLabel")
	pathLabel:Dock(TOP)
	pathLabel:DockMargin(0, 12, 0, 0)
	pathLabel:SetText(L("chatBackgroundImage") or "Custom image URL or local file")
	pathLabel:SetTextColor(Color(200, 200, 200))
	pathLabel:SizeToContents()

	local pathEntry = page:Add("DTextEntry")
	pathEntry:Dock(TOP)
	pathEntry:DockMargin(0, 4, 0, 0)
	pathEntry:SetTall(28)
	pathEntry:SetPlaceholderText("https://…  or  helix/chatbox/mybg.jpg")
	pathEntry:SetText(ix.option.Get("chatBackgroundImage", "") or "")

	local row = page:Add("Panel")
	row:Dock(TOP)
	row:DockMargin(0, 8, 0, 0)
	row:SetTall(28)

	local apply = row:Add("DButton")
	apply:Dock(LEFT)
	apply:SetWide(120)
	apply:SetText(L("chatBackgroundApply") or "Apply image")
	apply.DoClick = function()
		local value = string.Trim(pathEntry:GetText() or "")
		ix.option.Set("chatBackgroundImage", value)
		ix.option.Set("chatBackground", "custom")
		combo:SetValue(L("chatBackgroundCustom") or "Custom (URL / file)")
		refreshBackground()
	end

	local reset = row:Add("DButton")
	reset:Dock(LEFT)
	reset:DockMargin(8, 0, 0, 0)
	reset:SetWide(140)
	reset:SetText(L("chatBackgroundReset") or "Reset to default")

	local vignette = page:Add("DCheckBoxLabel")
	vignette:Dock(TOP)
	vignette:DockMargin(0, 16, 0, 0)
	vignette:SetText(L("optChatBackgroundVignette") or "Chat background vignette")
	vignette:SetTextColor(color_white)
	vignette:SetValue(ix.option.Get("chatBackgroundVignette", true) and 1 or 0)
	vignette:SizeToContents()
	vignette.OnChange = function(_, checked)
		ix.option.Set("chatBackgroundVignette", tobool(checked))
	end

	local opacityLabel = page:Add("DLabel")
	opacityLabel:Dock(TOP)
	opacityLabel:DockMargin(0, 12, 0, 0)
	opacityLabel:SetText(L("optChatBackgroundOpacity") or "Chat background opacity")
	opacityLabel:SetTextColor(Color(200, 200, 200))
	opacityLabel:SizeToContents()

	local opacity = page:Add("DNumSlider")
	opacity:Dock(TOP)
	opacity:DockMargin(0, 0, 0, 0)
	opacity:SetTall(32)
	opacity:SetMin(0)
	opacity:SetMax(255)
	opacity:SetDecimals(0)
	opacity:SetValue(ix.option.Get("chatBackgroundOpacity", 30) or 30)
	opacity:SetText("")
	opacity.Label:SetVisible(false)
	opacity.OnValueChanged = function(_, value)
		ix.option.Set("chatBackgroundOpacity", math.Clamp(math.floor(value + 0.5), 0, 255))
	end

	reset.DoClick = function()
		pathEntry:SetText("")
		ix.option.Set("chatBackgroundImage", "")
		ix.option.Set("chatBackground", defaultID)
		ix.option.Set("chatBackgroundOpacity", 30)
		ix.option.Set("chatBackgroundVignette", true)
		combo:SetValue("Penrose 512")
		vignette:SetValue(1)
		opacity:SetValue(30)
		refreshBackground()
	end
end

vgui.Register("ixChatboxSettings", PANEL, "DFrame")
