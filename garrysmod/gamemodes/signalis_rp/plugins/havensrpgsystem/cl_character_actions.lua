if (!CLIENT) then
	return
end

local rpg = ix.haven.rpg
local UI = ix.haven.rpgUI

local HEADER_TALL = 40
local ANIM_SPEED = 12
local ROW_TALL = 36
local CAT_BAR_TALL = 32
local ROW_GAP = 4
local CAT_GAP = 4

--- Finds the open YOU-tab ixCharacterInfo panel and refreshes it in place.
-- @realm client
function rpg.RefreshYouTabCharacterInfo()
	local char = LocalPlayer():GetCharacter()

	if (!char) then
		return
	end

	local function findInfo(panel, depth)
		if (!IsValid(panel) or (depth or 0) > 18) then
			return nil
		end

		if (panel.ClassName == "ixCharacterInfo") then
			return panel
		end

		if (IsValid(panel.havenDescCollapsible) or IsValid(panel.havenActionsCollapsible)) then
			return panel
		end

		if (panel.GetCanvas) then
			local canvas = panel:GetCanvas()

			if (IsValid(canvas)) then
				local found = findInfo(canvas, (depth or 0) + 1)

				if (IsValid(found)) then
					return found
				end
			end
		end

		for _, child in ipairs(panel:GetChildren()) do
			local found = findInfo(child, (depth or 0) + 1)

			if (IsValid(found)) then
				return found
			end
		end
	end

	local info = IsValid(ix.gui.characterInfo) and ix.gui.characterInfo or nil

	if (!IsValid(info) and IsValid(ix.gui.menu)) then
		info = findInfo(ix.gui.menu, 0)
	end

	if (!IsValid(info)) then
		return
	end

	ix.gui.characterInfo = info

	if (isfunction(info.Update)) then
		info:Update(char)
	else
		hook.Run("UpdateCharacterInfoCategory", info, char)
	end
end

--- Immediate refresh plus delayed retries for character-data replication latency.
-- @realm client
function rpg.ScheduleYouTabRefresh()
	if (rpg.RefreshYouTabCharacterInfo) then
		rpg.RefreshYouTabCharacterInfo()
	end

	timer.Simple(0.2, function()
		if (rpg.RefreshYouTabCharacterInfo) then
			rpg.RefreshYouTabCharacterInfo()
		end
	end)

	timer.Simple(0.55, function()
		if (rpg.RefreshYouTabCharacterInfo) then
			rpg.RefreshYouTabCharacterInfo()
		end
	end)
end

--- Mirrors HavenRpgSetActionPrompt on the client so YOU-tab UI can update before net data arrives.
-- @realm client
function rpg.ApplyLocalActionPrompt(character, dataKey, text)
	if (!character or !isstring(dataKey)) then
		return
	end

	text = isstring(text) and text:gsub("#", "#​") or ""
	text = text:gsub("^%s+", ""):gsub("%s+$", "")

	if (text.utf8len and rpg.ACTION_PROMPT_MAX and text:utf8len() > rpg.ACTION_PROMPT_MAX) then
		text = text:utf8sub(1, rpg.ACTION_PROMPT_MAX)
	end

	character.vars = character.vars or {}
	character.vars.data = character.vars.data or {}
	character.vars.data[dataKey] = text
end

--- Opens the persistent/emergent prompt editor and refreshes YOU-tab after confirm.
-- @realm client
-- @string actionId
function rpg.OpenActionPrompt(actionId)
	local def = rpg.actions and rpg.actions.list and rpg.actions.list[actionId]
	local character = LocalPlayer():GetCharacter()

	if (!def or def.type != "prompt" or !character or !isstring(def.dataKey)) then
		return
	end

	local current = rpg.GetActionPromptText(character, def.dataKey)
	local title = L(def.promptTitle or "havenRpgActionPersistentTitle")
	local body = L(def.promptBody or "havenRpgActionPersistentPrompt")

	local function sendPrompt(text)
		text = tostring(text or "")

		net.Start("ixHavenRpgActionPrompt")
		net.WriteString(def.id)
		net.WriteString(text)
		net.SendToServer()

		rpg.ApplyLocalActionPrompt(character, def.dataKey, text)
		rpg.ScheduleYouTabRefresh()
	end

	if (isfunction(LocalPlayer().RequestString)) then
		LocalPlayer():RequestString(title, body, sendPrompt, current)
		return
	end

	Derma_StringRequest(title, body, current, sendPrompt)
end

--- Opens physical description editor without closing the tab menu, then refreshes.
-- @realm client
function rpg.OpenPhysicalDescriptionPrompt()
	local character = LocalPlayer():GetCharacter()

	if (!character or !IsValid(LocalPlayer())) then
		return
	end

	local title = L("cmdCharDescTitle")
	local body = L("cmdCharDescDescription")
	local current = character:GetDescription() or ""

	local function apply(text)
		text = tostring(text or "")
		ix.command.Send("CharDesc", text)

		character.vars = character.vars or {}
		character.vars.description = text

		rpg.ScheduleYouTabRefresh()
	end

	if (isfunction(LocalPlayer().RequestString)) then
		LocalPlayer():RequestString(title, body, apply, current)
		return
	end

	Derma_StringRequest(title, body, current, apply)
end

local function searchFieldTheme()
	local inpTh = {
		radius = 6,
	}

	if (ix.itemforge and ix.itemforge.themes and ix.itemforge.themes.default) then
		local tDef = ix.itemforge.themes.default

		return inpTh, tDef.contentBg or Color(32, 35, 42, 255)
	end

	return inpTh, Color(32, 35, 42, 255)
end

local MAX_BODY_TALL = 720

local function measureDockedChildren(panel, measureNested)
	if (!IsValid(panel)) then
		return 0
	end

	local height = 0

	for _, child in ipairs(panel:GetChildren()) do
		if (IsValid(child) and child:IsVisible()) then
			local _, top, _, bottom = child:GetDockMargin()
			local childH = child:GetTall()

			if (measureNested and childH < 1 and child.GetChildren) then
				childH = measureDockedChildren(child, false)
			end

			height = height + childH + top + bottom
		end
	end

	return height
end

local function syncCategoryBodies(body)
	if (!IsValid(body)) then
		return
	end

	for _, group in ipairs(body._havenFilterGroups or {}) do
		if (!IsValid(group.catBody)) then
			continue
		end

		if (group.catBody:IsVisible()) then
			group.catBody:SetTall(measureDockedChildren(group.catBody, false))
		else
			group.catBody:SetTall(0)
		end
	end
end

local function syncActionsBodyHeight(wrap)
	if (!IsValid(wrap) or wrap._havenSyncingLayout or !wrap.expanded or !IsValid(wrap.body)) then
		return
	end

	wrap._havenSyncingLayout = true

	local body = wrap.body
	local content = body._havenActionsContent

	syncCategoryBodies(body)

	if (IsValid(content)) then
		content:SetTall(measureDockedChildren(content, false))
	end

	wrap.bodyTall = math.min(measureDockedChildren(body, false), MAX_BODY_TALL)
	wrap.targetTall = HEADER_TALL + wrap.bodyTall
	body:SetTall(wrap.bodyTall)

	wrap._havenSyncingLayout = false
end

local function setActionsExpanded(wrap, expanded)
	if (!IsValid(wrap)) then
		return
	end

	wrap.expanded = expanded and true or false

	if (wrap.expanded) then
		syncActionsBodyHeight(wrap)
	else
		wrap.bodyTall = 0
	end

	wrap.targetTall = HEADER_TALL + wrap.bodyTall

	if (IsValid(wrap.body)) then
		wrap.body:SetVisible(wrap.expanded)
	end
end

local function sendActionToggle(actionId, enabled)
	net.Start("ixHavenRpgActionToggle")
	net.WriteString(actionId)
	net.WriteBool(enabled and true or false)
	net.SendToServer()
end

local function actionEnabledForCharacter(character, def)
	if (!character or !def) then
		return true
	end

	if (isfunction(def.getEnabled)) then
		return def.getEnabled(character) and true or false
	end

	return true
end

local function buildSearchShell(parent, onFilter)
	local _, searchFieldBg = searchFieldTheme()
	local accent = UI.Accent()
	local cornerR = 6

	local searchShell = parent:Add("Panel")
	searchShell:Dock(TOP)
	searchShell:DockMargin(0, 0, 0, 8)
	searchShell:SetTall(38)
	searchShell.Paint = function(me, w, h)
		draw.RoundedBox(cornerR, 0, 0, w, h, accent)
		draw.RoundedBox(math.max(2, cornerR - 1), 1, 1, w - 2, h - 2, searchFieldBg)
	end

	local search = searchShell:Add("DTextEntry")
	search:Dock(FILL)
	search:DockMargin(10, 6, 10, 6)
	search:SetFont("ixSf2eBody")
	search:SetDrawLanguageID(false)
	search:SetPaintBackground(false)
	search:SetTextColor(Color(236, 238, 245))
	search:SetCursorColor(Color(236, 238, 245))
	search:SetHighlightColor(Color(60, 110, 200, 90))
	search:SetUpdateOnType(true)

	function search:Paint(w, h)
		draw.RoundedBox(math.max(2, cornerR - 2), 0, 0, w, h, searchFieldBg)
		self:DrawTextEntryText(self:GetTextColor(), self:GetHighlightColor(), self:GetCursorColor())
	end

	local searchPh = L("havenRpgActionsSearch")

	function search:PaintOver(w, h)
		if (tostring(self:GetValue() or "") != "" or self:HasFocus()) then
			return
		end

		draw.SimpleText(
			searchPh,
			self:GetFont() or "ixSf2eBody",
			2,
			h * 0.5,
			Color(120, 128, 145),
			TEXT_ALIGN_LEFT,
			TEXT_ALIGN_CENTER
		)
	end

	function search:OnValueChange(val)
		if (isfunction(onFilter)) then
			onFilter(val)
		end
	end

	return searchShell, search
end

local refreshActionStates

local function matchesActionFilter(def, catName, ql)
	if (ql == "") then
		return true
	end

	local title = string.lower(def.title or def.id or "")
	local desc = string.lower(def.description or "")
	local cat = string.lower(catName or "")

	if (title:find(ql, 1, true) or desc:find(ql, 1, true) or cat:find(ql, 1, true)) then
		return true
	end

	for _, kw in ipairs(def.keywords or {}) do
		if (isstring(kw) and string.lower(kw):find(ql, 1, true)) then
			return true
		end
	end

	return false
end

local function attachActionTooltip(panel, def)
	if (!panel or !panel.SetHelixTooltip or !def) then
		return
	end

	panel:SetHelixTooltip(function(tooltip)
		if (UI and UI.StyleHelixTooltip) then
			UI.StyleHelixTooltip(tooltip)
		elseif (tooltip.SetBackgroundColor) then
			tooltip:SetBackgroundColor(Color(18, 22, 30, 252))
		end

		local maxWidth = math.min(320, math.max(220, math.floor(ScrW() * 0.18)))

		local row = tooltip:AddRow("title")
		row:SetFont("ixSf2eSmall")
		row:SetText(def.title or def.id or "Action")
		row:SetMaxWidth(maxWidth)
		row:SizeToContents()

		if (def.description and def.description != "") then
			local body = tooltip:AddRow("desc")
			body:SetFont("ixSf2eSmall")
			body:SetText(def.description)
			body:SetMaxWidth(maxWidth)
			body:SizeToContents()
		end
	end)
end

local function promptAction(def, character)
	if (!def or !character) then
		return
	end

	rpg.OpenActionPrompt(def.id)
end

local function createActionRow(parent, def, character, accent)
	local row = parent:Add("DButton")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, ROW_GAP)
	row:SetTall(ROW_TALL)
	row:SetText("")
	row:SetCursor("hand")
	row.actionId = def.id
	row._ixBaseTall = ROW_TALL
	row._ixRowGap = ROW_GAP

	local enabled = actionEnabledForCharacter(character, def)

	function row:SetEnabledState(on)
		enabled = on and true or false
	end

	row.Paint = function(me, w, h)
		surface.SetDrawColor(28, 32, 42, 245)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 90)
		surface.DrawRect(0, 0, 2, h)

		if (me:IsHovered()) then
			surface.SetDrawColor(255, 255, 255, 10)
			surface.DrawRect(0, 0, w, h)
		end

		surface.SetDrawColor(0, 0, 0, 50)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		local title = def.title or def.id or "Action"
		draw.SimpleText(title, "ixSf2eSmall", 10, h * 0.5, Color(228, 232, 240), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local stateLabel, stateCol

		if (def.type == "prompt" or def.type == "click") then
			stateLabel = enabled and L("havenRpgActionSet") or L("havenRpgActionUnset")

			if (def.id == "set_emergent_action" and enabled) then
				stateCol = Color(255, 0, 0)
			elseif (def.id == "set_persistent_action" and enabled) then
				stateCol = Color(255, 140, 0)
			elseif (def.id == "set_detailed_description" and enabled) then
				stateCol = Color(255, 255, 255)
			else
				stateCol = enabled and Color(255, 140, 0) or Color(150, 156, 168)
			end
		else
			stateLabel = enabled and L("havenRpgActionOn") or L("havenRpgActionOff")
			stateCol = enabled and Color(96, 196, 120) or Color(170, 120, 120)
		end

		draw.SimpleText(stateLabel, "ixSf2eSmall", w - 10, h * 0.5, stateCol, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	row.DoClick = function()
		local char = LocalPlayer():GetCharacter()

		if (def.type == "prompt") then
			promptAction(def, char)
			return
		end

		if (def.type != "toggle") then
			if (isfunction(def.onClick)) then
				def.onClick(char)
			end

			return
		end

		local nextOn = !enabled

		if (isfunction(def.canEnable) and char and !def.canEnable(char, nextOn)) then
			LocalPlayer():NotifyLocalized("havenRpgActionTuneOutNeedShield")
			return
		end

		enabled = nextOn
		row:SetEnabledState(enabled)
		sendActionToggle(def.id, enabled)

		timer.Simple(0.15, function()
			local char = LocalPlayer():GetCharacter()
			local p = row

			while (IsValid(p) and p.body == nil) do
				p = p:GetParent()
			end

			if (char and IsValid(p)) then
				refreshActionStates(char, p)
			end
		end)
	end

	attachActionTooltip(row, def)

	return row
end

local function populateActionsBody(body, character, wrap)
	body:Clear()
	body._havenActionRows = {}
	body._havenFilterGroups = {}

	local accent = UI.Accent()
	local searchShell, search = buildSearchShell(body, nil)
	local content = body:Add("Panel")
	content:Dock(TOP)
	content:SetTall(0)
	body._havenActionsContent = content
	local filterGroups = {}

	local function applyFilter(raw)
		local s = string.lower(tostring(raw or ""))
		local ql = (s:gsub("^%s+", ""):gsub("%s+$", ""))

		for _, g in ipairs(filterGroups) do
			local any = false

			for i, def in ipairs(g.actions) do
				local vis = matchesActionFilter(def, g.catName, ql)
				local row = g.rows[i]

				if (IsValid(row)) then
					if (vis) then
						row:SetVisible(true)
						row:SetTall(row._ixBaseTall or ROW_TALL)
						row:DockMargin(0, 0, 0, row._ixRowGap or ROW_GAP)
					else
						row:SetVisible(false)
						row:SetTall(0)
						row:DockMargin(0, 0, 0, 0)
					end
				end

				if (vis) then
					any = true
				end
			end

			if (IsValid(g.catBar)) then
				if (any) then
					g.catBar:SetVisible(true)
					g.catBar:SetTall(g.catBar._ixBaseTall or CAT_BAR_TALL)
					g.catBar:DockMargin(0, g.catBar._ixDMt or CAT_GAP, 0, g.catBar._ixDMb or CAT_GAP)
				else
					g.catBar:SetVisible(false)
					g.catBar:SetTall(0)
					g.catBar:DockMargin(0, 0, 0, 0)
				end
			end

			if (IsValid(g.catBody)) then
				local showCat = any and g.expanded

				g.catBody:SetVisible(showCat)

				if (showCat) then
					g.catBody:SetTall(measureDockedChildren(g.catBody, false))
				else
					g.catBody:SetTall(0)
				end
			end
		end

		if (IsValid(wrap) and wrap.expanded) then
			syncActionsBodyHeight(wrap)
		end
	end

	function search:OnValueChange(val)
		applyFilter(val)
	end

	if (!rpg.actions.list or !next(rpg.actions.list)) then
		if (isfunction(ix.haven.rpg.RegisterActionCategory)) then
			-- Populate may run before Initialize on first menu open.
			hook.Run("HavenRpgRegisterDefaultActions")
		end
	end

	local catalog = rpg.GetActionCatalog()

	for _, cat in ipairs(catalog) do
		local visible = {}

		for _, actionId in ipairs(cat.actions) do
			local def = rpg.actions.list[actionId]

			if (def and (!isfunction(def.shouldShow) or def.shouldShow(character))) then
				visible[#visible + 1] = def
			end
		end

		if (#visible < 1) then
			continue
		end

		local catName = cat.name or cat.id or ""
		local group = {
			catName = catName,
			actions = {},
			rows = {},
			expanded = cat.defaultExpanded != false,
		}

		local catBar = content:Add("DButton")
		catBar:Dock(TOP)
		catBar:DockMargin(0, CAT_GAP, 0, CAT_GAP)
		catBar:SetTall(CAT_BAR_TALL)
		catBar:SetText("")
		catBar:SetCursor("hand")
		catBar._ixBaseTall = CAT_BAR_TALL
		catBar._ixDMt = CAT_GAP
		catBar._ixDMb = CAT_GAP

		catBar.Paint = function(me, w, h)
			surface.SetDrawColor(36, 38, 48, 252)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 100)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
			surface.DrawRect(0, 0, 4, h)
			surface.SetDrawColor(0, 0, 0, 72)
			surface.DrawOutlinedRect(0, 0, w, h, 1)

			local arrow = group.expanded and "▼" or "▶"
			draw.SimpleText(arrow, "ixSf2eSmall", 10, h * 0.5, Color(220, 224, 232), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(catName, "ixSf2eBody", 26, h * 0.5, Color(248, 250, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local catBody = content:Add("Panel")
		catBody:Dock(TOP)
		catBody:DockMargin(8, 0, 0, 0)
		catBody:SetVisible(group.expanded)
		group.catBar = catBar
		group.catBody = catBody

		catBar.DoClick = function()
			group.expanded = !group.expanded
			catBody:SetVisible(group.expanded and #group.rows > 0)

			if (group.expanded and #group.rows > 0) then
				catBody:SetTall(measureDockedChildren(catBody, false))
			else
				catBody:SetTall(0)
			end

			syncActionsBodyHeight(wrap)
		end

		for _, def in ipairs(visible) do
			group.actions[#group.actions + 1] = def

			local row = createActionRow(catBody, def, character, accent)
			group.rows[#group.rows + 1] = row
			body._havenActionRows[#body._havenActionRows + 1] = row
		end

		if (group.expanded and #group.rows > 0) then
			catBody:SetTall(measureDockedChildren(catBody, false))
		end

		filterGroups[#filterGroups + 1] = group
	end

	body._havenFilterGroups = filterGroups

	if (#filterGroups < 1 and isfunction(rpg.RegisterActionCategory)) then
		local hint = content:Add("DLabel")
		hint:Dock(TOP)
		hint:DockMargin(4, 4, 4, 8)
		hint:SetFont("ixSf2eSmall")
		hint:SetTextColor(Color(150, 156, 168))
		hint:SetText("No actions registered.")
		hint:SetWrap(true)
		hint:SetAutoStretchVertical(true)
		hint:SizeToContentsY()
	end

	applyFilter("")

	if (IsValid(wrap) and wrap.expanded) then
		syncActionsBodyHeight(wrap)
	end
end

refreshActionStates = function(character, wrap)
	if (!IsValid(wrap) or !IsValid(wrap.body) or !character) then
		return
	end

	for _, row in ipairs(wrap.body._havenActionRows or {}) do
		if (IsValid(row) and row.actionId) then
			local def = rpg.actions.list[row.actionId]

			if (def and row.SetEnabledState) then
				row:SetEnabledState(actionEnabledForCharacter(character, def))
			end
		end
	end
end

local function setupCollapsibleActions(panel)
	if (!IsValid(panel) or IsValid(panel.havenActionsCollapsible)) then
		return
	end

	local accent = UI.Accent()
	local character = LocalPlayer():GetCharacter()
	local toRedock = {}
	for _, child in ipairs(panel:GetChildren()) do
		if (child == panel.time or child == panel.name or child == panel.description or child == panel.havenDescCollapsible) then
			continue
		end

		if (child:GetDock() == TOP) then
			toRedock[#toRedock + 1] = child
			child:Dock(NODOCK)
		end
	end

	local wrap = panel:Add("EditablePanel")
	wrap:Dock(TOP)
	wrap:DockMargin(0, 0, 0, 8)
	wrap:SetTall(HEADER_TALL)
	wrap.expanded = false
	wrap.targetTall = HEADER_TALL
	wrap.bodyTall = 0
	panel.havenActionsCollapsible = wrap

	local header = wrap:Add("DButton")
	header:Dock(TOP)
	header:SetTall(HEADER_TALL)
	header:SetText("")
	header:SetCursor("hand")

	local headerLabel = L("havenRpgActions") or "Actions and Toggles"

	header.Paint = function(me, w, h)
		draw.RoundedBox(4, 0, 0, w, h, Color(24, 28, 36, 240))
		surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
		surface.DrawRect(0, 0, 4, h)

		local arrow = wrap.expanded and "▼" or "▶"
		draw.SimpleText(arrow, "ixSf2eSubheader", 12, h * 0.5, Color(232, 228, 224), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(headerLabel, "ixSf2eSubheader", 32, h * 0.5, Color(236, 232, 228), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	header.DoClick = function()
		setActionsExpanded(wrap, !wrap.expanded)
		wrap._havenNeedsParentLayout = true

		if (wrap.expanded) then
			syncActionsBodyHeight(wrap)
		end
	end

	local body = wrap:Add("Panel")
	body:Dock(TOP)
	body:SetTall(0)
	body:SetVisible(false)
	wrap.body = body

	populateActionsBody(body, character, wrap)

	for _, child in ipairs(toRedock) do
		if (IsValid(child)) then
			child:Dock(TOP)
		end
	end

	function wrap:Think()
		local target = self.targetTall or HEADER_TALL
		local cur = self:GetTall()

		if (math.abs(cur - target) > 0.5) then
			self:SetTall(Lerp(FrameTime() * ANIM_SPEED, cur, target))
		elseif (cur != target) then
			self:SetTall(target)
		end

		if (math.abs(self:GetTall() - target) < 1 and self._havenNeedsParentLayout and IsValid(self:GetParent())) then
			self._havenNeedsParentLayout = false
			self:GetParent():InvalidateLayout(true)
		end

		if (IsValid(self.body)) then
			local showBody = self.expanded or cur > HEADER_TALL + 1

			self.body:SetVisible(showBody)

			if (showBody) then
				local animH = math.max(0, cur - HEADER_TALL)
				local settled = math.abs(cur - target) < 1

				self.body:SetTall(settled and (self.bodyTall or animH) or animH)
			else
				self.body:SetTall(0)
			end
		end
	end

	setActionsExpanded(wrap, false)
end

hook.Add("CreateCharacterInfoCategory", "ixHavenRpgCharacterActions", function(panel)
	ix.gui.characterInfo = panel
	setupCollapsibleActions(panel)
end, -45)

hook.Add("CharacterVarChanged", "ixHavenRpgRefreshYouTabDescription", function(character, key)
	if (key != "description") then
		return
	end

	local localChar = IsValid(LocalPlayer()) and LocalPlayer():GetCharacter() or nil

	if (!localChar or !character or character:GetID() != localChar:GetID()) then
		return
	end

	rpg.ScheduleYouTabRefresh()
end)

hook.Add("UpdateCharacterInfoCategory", "ixHavenRpgCharacterActions", function(panel, character)
	if (!IsValid(panel) or !IsValid(panel.havenActionsCollapsible)) then
		return
	end

	refreshActionStates(character, panel.havenActionsCollapsible)

	if (panel.havenActionsCollapsible.expanded) then
		syncActionsBodyHeight(panel.havenActionsCollapsible)
	end
end)

local PERSISTENT_ACTION_COLOR = Color(255, 140, 0)
local EMERGENT_ACTION_COLOR = Color(255, 0, 0)

local function styleActionTooltipRow(row, tooltip, color)
	if (!IsValid(row)) then
		return
	end

	row:SetTextColor(color)

	-- ixTooltipMinimalRow maps background color → text color; Color(0,0,0,0) becomes black.
	if (!(tooltip.IsMinimal and tooltip:IsMinimal())) then
		row:SetBackgroundColor(Color(0, 0, 0, 0))
	end
end

local function addActionAppearanceRows(tooltip, persistentText, emergentText)
	if (!tooltip or !tooltip.AddRowAfter) then
		return
	end

	local anchor = "name"
	local statusRows = {
		"injureText",
		"charsearchPending",
		"charsearchActive",
		"chemlight",
		"ziptie",
		"mnhrServoshell",
	}

	for _, rowID in ipairs(statusRows) do
		if (IsValid(tooltip:GetRow(rowID))) then
			anchor = rowID
		end
	end

	local maxWidth = math.floor(ScrW() * 0.25)

	local function addColoredRow(id, text, color)
		if (!isstring(text) or text == "") then
			return
		end

		local row = tooltip:AddRowAfter(anchor, id)

		if (!IsValid(row)) then
			return
		end

		row:SetText(text)
		styleActionTooltipRow(row, tooltip, color)
		row:SetMaxWidth(maxWidth)
		row:SizeToContents()
		anchor = id
	end

	-- Emergent above persistent, both above the description row added afterward.
	addColoredRow("havenEmergentAction", emergentText, EMERGENT_ACTION_COLOR)
	addColoredRow("havenPersistentAction", persistentText, PERSISTENT_ACTION_COLOR)
end

-- Must be PLUGIN: (HOOKS_CACHE). Schema:PopulateCharacterInfo returns true, so hook.Add never runs.
function PLUGIN:PopulateCharacterLookInfo(client, character, tooltip)
	if (!IsValid(client) or !tooltip) then
		return
	end

	local persistentText = client:GetNetVar("havenPersistentAction") or client:GetNetVar("havenStaticAction")
	local emergentText = client:GetNetVar("havenEmergentAction")

	if ((!isstring(persistentText) or persistentText == "") and character and rpg.GetActionPromptText) then
		persistentText = rpg.GetActionPromptText(character, rpg.DATA_PERSISTENT_ACTION)
	end

	if ((!isstring(emergentText) or emergentText == "") and character and rpg.GetActionPromptText) then
		emergentText = rpg.GetActionPromptText(character, rpg.DATA_EMERGENT_ACTION)
	end

	addActionAppearanceRows(tooltip, persistentText, emergentText)
end

