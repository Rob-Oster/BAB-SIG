if (!CLIENT) then return end

-- The SF2e character sheet on the F1 Character tab: vitals plaques, hex attribute badges,
-- XP progress, proficiency-pipped skill and save rows, feats, lore, and proficiency ranks.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI.colors

--- Helix's own attribute bars measure 0-100 point-buy values, which is meaningless
--- for SF2e modifiers. Suppress them; the hex badges below replace them.
hook.Add("CanCreateCharacterInfo", "ixSf2eSuppressAttributeBars", function(suppress)
	suppress.attributes = true
end)

local SHEET = {}

local function fitHeaderActionButton(button, fallback)
	if (!IsValid(button)) then
		return
	end

	surface.SetFont("ixSf2eSmallBold")

	local tw = surface.GetTextSize(button.sf2eText or fallback or "Action")

	button:SetWide(math.Clamp(tw + 32, 118, 240))
end

local function fitLevelUpButton(button)
	fitHeaderActionButton(button, "Level Up")
end

local function sheetWatchKey(character)
	if (!character) then
		return "0:0:0"
	end

	local pending = rpg.GetPendingLevels and rpg.GetPendingLevels(character) or 0
	local level = rpg.GetLevel(character) or 0
	local unspentLang = rpg.GetUnspentLanguagePoints and rpg.GetUnspentLanguagePoints(character) or 0
	local canLang = rpg.CanPlayerOpenLanguageSpend and rpg.CanPlayerOpenLanguageSpend(character)
	local defLang = character.GetDefaultSpeakLanguage and tostring(character:GetDefaultSpeakLanguage() or "") or ""

	return table.concat({
		tostring(pending),
		tostring(level),
		tostring(character:GetID() or 0),
		tostring(unspentLang),
		canLang and "1" or "0",
		defLang
	}, ":")
end

local function sheetWatchKeysDifferOnlyDefault(prevKey, nextKey)
	if (!isstring(prevKey) or prevKey == "" or !isstring(nextKey) or prevKey == nextKey) then
		return false
	end

	local prev = string.Explode(":", prevKey)
	local next = string.Explode(":", nextKey)

	if (#prev != #next or #prev < 2) then
		return false
	end

	for i = 1, #prev - 1 do
		if (prev[i] != next[i]) then
			return false
		end
	end

	return prev[#prev] != next[#next]
end

--- Sum of docked children. SizeToChildren only keeps the tallest child when they still share Y, which left one row visible.
local function dockStackHeight(panel)
	local height = 0

	if (!IsValid(panel)) then
		return height
	end

	for _, child in ipairs(panel:GetChildren()) do
		if (IsValid(child) and child:IsVisible()) then
			local _, top, _, bottom = child:GetDockMargin()

			height = height + child:GetTall() + (top or 0) + (bottom or 0)
		end
	end

	return height
end

function SHEET:Init()
	self.sections = {}

	self.header = self:Add("DPanel")
	self.header:Dock(TOP)
	self.header:SetTall(310)
	self.header:DockMargin(0, 0, 0, 8)
	self.header.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
	end

	self.title = self.header:Add("DPanel")
	self.title:Dock(TOP)
	self.title:SetTall(56)
	self.title:DockMargin(14, 12, 14, 0)
	self.title.Paint = function(me, w, h)
		draw.SimpleText(me.sheetTitle or "", "ixSf2eHeader", 0, 18,
			C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(me.sheetSubtitle or "", "ixSf2eSmall", 0, 42,
			C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		if (me.sheetLevel) then
			local badgeW = 62

			surface.SetDrawColor(C.panelDark)
			surface.DrawRect(w - badgeW, 4, badgeW, 48)
			surface.SetDrawColor(C.brass)
			surface.DrawOutlinedRect(w - badgeW, 4, badgeW, 48)

			draw.SimpleText("LVL", "ixSf2eTiny", w - badgeW * 0.5, 16,
				C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(me.sheetLevel, "ixSf2eNumberSmall", w - badgeW * 0.5, 36,
				C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	local function paintHeaderAction(me, w, h)
		local enabled = me:IsEnabled()
		local hovered = me:IsHovered() and enabled
		local fill = enabled and (hovered and C.crimson or C.panelDark) or C.panel
		local border = enabled and C.crimson or C.brassDim
		local textColor = enabled and C.text or C.textDim

		surface.SetDrawColor(fill)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(0, 0, w, h)

		draw.SimpleText(me.sf2eText or "Action", "ixSf2eSmallBold", w * 0.5, h * 0.5,
			textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	self.levelUp = self.title:Add("DButton")
	self.levelUp:SetText("")
	self.levelUp:SetWide(118)
	self.levelUp:SetTall(40)
	self.levelUp:SetVisible(false)
	self.levelUp.sf2eText = "Level Up"
	self.levelUp.Paint = paintHeaderAction
	self.levelUp.DoClick = function()
		local character = LocalPlayer():GetCharacter()

		if (!character) then
			return
		end

		if (rpg.CanPlayerLevelUp and rpg.CanPlayerLevelUp(character)) then
			net.Start("ixRpgLevelUpRequestOpen")
			net.SendToServer()
			return
		end

		if (rpg.CanPlayerRespec(character)) then
			net.Start("ixRpgRespecRequestOpen")
			net.WriteBool(false)
			net.SendToServer()
			return
		end

		LocalPlayer():Notify("Level up is not available right now.")
	end

	self.langSpend = self.title:Add("DButton")
	self.langSpend:SetText("")
	self.langSpend:SetWide(140)
	self.langSpend:SetTall(40)
	self.langSpend:SetVisible(false)
	self.langSpend.sf2eText = "Languages"
	self.langSpend.Paint = paintHeaderAction
	self.langSpend.DoClick = function()
		local character = LocalPlayer():GetCharacter()

		if (!character) then
			return
		end

		if (!(rpg.CanPlayerOpenLanguageSpend and rpg.CanPlayerOpenLanguageSpend(character))
			and !(rpg.CanPlayerRespecLanguages and rpg.CanPlayerRespecLanguages(character))) then
			LocalPlayer():Notify("Language spend is not available right now.")
			return
		end

		net.Start("ixRpgRespecRequestOpen")
		net.WriteBool(true)
		net.SendToServer()
	end

	self.title.levelUp = self.levelUp
	self.title.langSpend = self.langSpend
	self.title.PerformLayout = function(me, w, h)
		local badgeW = 62
		local gap = 8
		local x = w - badgeW - gap
		local y = math.floor((h - 40) * 0.5)

		if (IsValid(me.levelUp) and me.levelUp:IsVisible()) then
			x = x - me.levelUp:GetWide()
			me.levelUp:SetPos(x, y)
			x = x - gap
		end

		if (IsValid(me.langSpend) and me.langSpend:IsVisible()) then
			x = x - me.langSpend:GetWide()
			me.langSpend:SetPos(x, y)
		end
	end

	self.plaques = self.header:Add("DPanel")
	self.plaques:Dock(TOP)
	self.plaques:SetTall(58)
	self.plaques:DockMargin(14, 10, 14, 0)
	self.plaques.Paint = function() end
	self.plaques.PerformLayout = function(me, w)
		local kids = me:GetChildren()
		local count = #kids

		if (count < 1 or w < 1) then
			return
		end

		local gap = 4
		local wide = math.max(52, math.floor((w - gap * math.max(0, count - 1)) / count))

		for _, child in ipairs(kids) do
			child:SetWide(wide)
		end
	end

	self.badges = self.header:Add("DPanel")
	self.badges:Dock(TOP)
	self.badges:SetTall(78)
	self.badges:DockMargin(14, 12, 14, 4)
	self.badges.Paint = function(me, w, h)
		local character = LocalPlayer():GetCharacter()

		if (!character) then
			return
		end

		local count = #rpg.ATTR_KEYS
		local cellW = w / count

		for i, key in ipairs(rpg.ATTR_KEYS) do
			UI.PaintAttributeBadge((i - 1) * cellW + 3, 0, cellW - 6, math.min(h, 72),
				key, rpg.GetAttributeModifier(character, key), C.brass, false)
		end
	end

	self.xpBar = self.header:Add("DPanel")
	self.xpBar:Dock(TOP)
	self.xpBar:SetTall(26)
	self.xpBar:DockMargin(14, 0, 14, 12)
	self.xpBar.Paint = function(me, w, h)
		local character = LocalPlayer():GetCharacter()

		if (!character or !rpg.IsSheetComplete(character)) then
			return
		end

		local level = rpg.GetLevel(character)
		local xp = rpg.GetXp(character)
		local need = rpg.XpToNextLevel(level)
		local frac = (need > 0) and math.Clamp(xp / need, 0, 1) or 1
		local label = (need > 0)
			and string.format("XP  %d / %d", xp, need)
			or string.format("XP  %d  (max level)", xp)

		surface.SetDrawColor(C.panelDark)
		surface.DrawRect(0, 0, w, h)

		if (frac > 0) then
			surface.SetDrawColor(C.gold.r, C.gold.g, C.gold.b, 200)
			surface.DrawRect(1, 1, math.max(0, math.floor((w - 2) * frac)), h - 2)
		end

		surface.SetDrawColor(C.brassDim)
		surface.DrawOutlinedRect(0, 0, w, h)

		draw.SimpleText(label, "ixSf2eTiny", w * 0.5, h * 0.5,
			C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	self.body = self:Add("DPanel")
	self.body:Dock(TOP)
	self.body.Paint = function() end
end

--- Docked section with a brass header; returns the content panel to fill.
function SHEET:AddSection(label, accent)
	local wrapper = self.body:Add("DPanel")

	wrapper:Dock(TOP)
	wrapper:DockMargin(0, 0, 0, 8)
	wrapper.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel})
	end

	local header = wrapper:Add("DPanel")

	header:Dock(TOP)
	header:SetTall(36)
	header.Paint = function(_, w, h)
		UI.PaintSectionHeader(w, h, label, accent or C.brass)
	end

	local content = wrapper:Add("DPanel")

	content:Dock(TOP)
	content:DockMargin(8, 6, 8, 8)
	content.Paint = function() end

	wrapper.content = content
	self.sections[#self.sections + 1] = wrapper

	return content, wrapper
end

function SHEET:Reflow()
	if (self._reflowing) then
		return
	end

	self._reflowing = true

	for _, wrapper in ipairs(self.sections or {}) do
		if (IsValid(wrapper)) then
			if (IsValid(wrapper.content)) then
				wrapper.content:SetTall(dockStackHeight(wrapper.content))
			end

			wrapper:SetTall(dockStackHeight(wrapper))
		end
	end

	if (IsValid(self.body)) then
		self.body:SetTall(dockStackHeight(self.body))
	end

	self:SetTall(dockStackHeight(self))

	local canvas = self:GetParent()

	if (IsValid(canvas)) then
		-- Keep the character-info scroller tall enough for every row. SizeToChildren never shrinks.
		canvas:SetTall(dockStackHeight(canvas))

		local scroll = canvas:GetParent()

		if (IsValid(scroll)) then
			scroll:InvalidateLayout(true)
		end
	end

	self._reflowing = false
end

function SHEET:CaptureCharacterInfoScroll()
	self._savedInfoScrollPanel = nil
	self._savedInfoScroll = nil

	local panel = self

	while (IsValid(panel)) do
		if (panel.ClassName == "ixCharacterInfo" and panel.GetVBar) then
			local bar = panel:GetVBar()

			if (IsValid(bar)) then
				self._savedInfoScrollPanel = panel
				self._savedInfoScroll = bar:GetScroll()
			end

			return
		end

		panel = panel:GetParent()
	end
end

function SHEET:RestoreCharacterInfoScroll()
	if (!self._savedInfoScroll or !IsValid(self._savedInfoScrollPanel)) then
		return
	end

	local bar = self._savedInfoScrollPanel:GetVBar()

	if (IsValid(bar)) then
		local maxScroll = bar.CanvasSize or self._savedInfoScroll

		bar:SetScroll(math.min(self._savedInfoScroll, maxScroll))
	end
end

--- Default speech changed only: update language rows without rebuilding the sheet (keeps scroll position).
function SHEET:RefreshLanguageDefaultPresentation(character)
	character = character or LocalPlayer():GetCharacter()

	if (!character) then
		return false
	end

	if (!istable(self._langRows) or !next(self._langRows)) then
		return false
	end

	local defaultUid = character.GetDefaultSpeakLanguage and tostring(character:GetDefaultSpeakLanguage() or "") or ""
	local gold = C.gold or C.brass
	local azure = C.azure or Color(90, 140, 180)

	if (IsValid(self._langClearBtn)) then
		self._langClearBtn:SetEnabled(defaultUid != "")
	end

	for uid, row in pairs(self._langRows) do
		if (IsValid(row)) then
			local isDefault = defaultUid != "" and tostring(uid) == defaultUid

			row.isDefault = isDefault
			row.barAccent = isDefault and gold or azure

			local base = tostring(row.baseDetail or "")

			row.detail = isDefault and ("DEFAULT  ·  " .. base) or base
		end
	end

	return true
end

function SHEET:ApplyWatchKey(character)
	character = character or LocalPlayer():GetCharacter()
	local newKey = sheetWatchKey(character)

	if (self._watchKey == newKey) then
		return
	end

	if (sheetWatchKeysDifferOnlyDefault(self._watchKey, newKey)
		and self:RefreshLanguageDefaultPresentation(character)) then
		self._watchKey = newKey
		return
	end

	self:Refresh(character)
end

function SHEET:AddRow(parent, data)
	local row = UI.StatRow(parent, data)

	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 1)

	return row
end

--- Two-column note row used for feats and conditions.
function SHEET:AddNote(parent, title, body, accent)
	local note = parent:Add("DPanel")

	note.sheetLines = {body or ""}
	note:Dock(TOP)
	note:DockMargin(0, 0, 0, 3)
	note:SetTall(44)

	note.PerformLayout = function(me, w)
		local wrapW = math.max(80, (w or me:GetWide()) - 20)
		local lines = UI.WrapText(body or "", "ixSf2eSmall", wrapW)

		me.sheetLines = lines

		local tall = 32 + math.max(1, #lines) * 20

		if (me:GetTall() != tall) then
			me:SetTall(tall)

			if (IsValid(self)) then
				self:Reflow()
			end
		end
	end

	note.Paint = function(me, w, h)
		surface.SetDrawColor(C.panelDark)
		surface.DrawRect(0, 0, w, h)

		surface.SetDrawColor(accent or C.brassDim)
		surface.DrawRect(0, 0, 2, h)

		draw.SimpleText(title, "ixSf2eSmallBold", 10, 13, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local y = 34

		for _, line in ipairs(me.sheetLines or {}) do
			draw.SimpleText(line, "ixSf2eSmall", 10, y, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			y = y + 20
		end
	end

	return note
end

function SHEET:Think()
	self:ApplyWatchKey(LocalPlayer():GetCharacter())
end

function SHEET:Refresh(character)
	character = character or LocalPlayer():GetCharacter()
	self._watchKey = sheetWatchKey(character)

	self:CaptureCharacterInfoScroll()
	self._langClearBtn = nil
	self._langRows = {}

	self.body:Clear()
	self.plaques:Clear()
	self.sections = {}

	if (!character) then
		if (IsValid(self.levelUp)) then
			self.levelUp:SetVisible(false)
		end

		if (IsValid(self.langSpend)) then
			self.langSpend:SetVisible(false)
		end

		return
	end

	local function refreshLangSpendButton()
		if (!IsValid(self.langSpend)) then
			return
		end

		local canLang = rpg.CanPlayerOpenLanguageSpend and rpg.CanPlayerOpenLanguageSpend(character)
		local unspent = rpg.GetUnspentLanguagePoints and rpg.GetUnspentLanguagePoints(character) or 0
		local forceOrAllow = rpg.CanPlayerRespecLanguages and rpg.CanPlayerRespecLanguages(character)

		self.langSpend:SetVisible(canLang == true)
		self.langSpend:SetEnabled(canLang == true)

		if (forceOrAllow) then
			self.langSpend.sf2eText = "Respec Languages"
			UI.SetTooltip(self.langSpend, "Rebuild your language allocation from the full point pool.")
		elseif (unspent > 0) then
			self.langSpend.sf2eText = string.format("Spend Languages (%d)", unspent)
			UI.SetTooltip(self.langSpend, "Allocate newly granted language points (feats / pool growth).")
		else
			self.langSpend.sf2eText = "Languages"
			UI.SetTooltip(self.langSpend, "Open the language spend menu.")
		end

		fitHeaderActionButton(self.langSpend, "Languages")
	end

	-- Forced respec: hide numbers entirely rather than showing a half-wiped sheet.
	if (!rpg.IsSheetComplete(character)) then
		self.title.sheetTitle = "No Sheet"
		self.title.sheetSubtitle = "Run /respec to build your character."
		self.title.sheetLevel = nil

		if (IsValid(self.levelUp)) then
			local canRespec = rpg.CanPlayerRespec(character)

			self.levelUp:SetVisible(canRespec)
			self.levelUp:SetEnabled(canRespec)
			self.levelUp.sf2eText = "Build Sheet"
			fitLevelUpButton(self.levelUp)
		end

		refreshLangSpendButton()
		self.title:InvalidateLayout(true)

		local content = self:AddSection("Character Sheet", C.crimson)

		self:AddNote(content, "Sheet not built",
			"Your stats are blank until you finish the builder. Type /respec in chat to open it.", C.crimson)

		self:Reflow()

		return
	end

	local classDef = rpg.GetClassDef(character)
	local ancestry = rpg.GetAncestryDef(character)
	local heritage = rpg.GetHeritageDef(character)
	local background = rpg.GetBackgroundDef(character)
	local level = rpg.GetLevel(character)

	local subclassName

	if (classDef and istable(classDef.subclasses)) then
		local subclassId = rpg.NormalizeSubclassId(character:GetData(rpg.DATA_SUBCLASS))

		for _, sub in ipairs(classDef.subclasses) do
			if (sub.id == subclassId) then
				subclassName = sub.name or sub.id
			end
		end
	end

	self.title.sheetTitle = classDef and classDef.name or "Unclassed"
	self.title.sheetLevel = tostring(level)
	self.title.sheetSubtitle = table.concat({
		heritage and heritage.name or "?",
		ancestry and ancestry.name or "?",
		background and background.name or "?",
		subclassName
	}, "  |  ")

	if (IsValid(self.levelUp)) then
		local canLevel = rpg.CanPlayerLevelUp and rpg.CanPlayerLevelUp(character)
		local canRespec = rpg.CanPlayerRespec(character)
		local pending = rpg.GetPendingLevels and rpg.GetPendingLevels(character) or 0

		self.levelUp:SetVisible(true)
		self.levelUp:SetEnabled(canLevel or canRespec)

		if (canLevel) then
			self.levelUp.sf2eText = string.format("Level Up (%d)", math.max(1, pending))
			UI.SetTooltip(self.levelUp, "Open the level-up menu to spend this level's new choices.")
		elseif (canRespec) then
			self.levelUp.sf2eText = "Rebuild"
			UI.SetTooltip(self.levelUp, "Open the full character builder.")
		else
			self.levelUp.sf2eText = "Level Up"
			UI.SetTooltip(self.levelUp, "Available when you gain a level or finish chargen with pending Level Ups.")
		end

		fitLevelUpButton(self.levelUp)
	end

	refreshLangSpendButton()
	self.title:InvalidateLayout(true)

	-- Vitals plaques.
	local client = LocalPlayer()
	local maxHp = rpg.GetMaxHitPoints(character)
	local tempHp = rpg.GetTempHp and rpg.GetTempHp(character) or 0
	local hpText = string.format("%d/%d", math.max(0, client:Health()), maxHp)

	if (tempHp > 0) then
		hpText = string.format("%s +%d", hpText, tempHp)
	end

	local vitals = {
		{"HP", hpText, C.crimson},
		{"AC", rpg.GetArmorClass(character), C.azure},
		{"Speed", rpg.GetSpeedFeet(character) .. "ft", C.verdigris},
		{"Perception", string.format("%+d", rpg.GetPerceptionModifier(character)), C.brass},
		{"Hero", character:GetData(rpg.DATA_HERO_POINTS, 0), C.gold},
		{"Class DC", rpg.GetClassDC(character), C.violet}
	}

	local focusMax = rpg.GetFocusMax(character)

	if (focusMax > 0) then
		vitals[#vitals + 1] = {"Focus", string.format("%d/%d", rpg.GetFocusPoints(character), focusMax), C.violet}
	end

	local slots = rpg.GetSpellSlots(character)
	local slotBits = {}

	for rank = 1, 10 do
		local n = tonumber(slots[rank] or slots[tostring(rank)]) or 0

		if (n > 0) then
			slotBits[#slotBits + 1] = string.format("R%d×%d", rank, n)
		end
	end

	if (#slotBits > 0) then
		vitals[#vitals + 1] = {"Slots", table.concat(slotBits, " "), C.gold}
	end

	for _, vital in ipairs(vitals) do
		local plaque = UI.Plaque(self.plaques, vital[1], vital[2], vital[3])

		plaque:Dock(LEFT)
		plaque:DockMargin(0, 0, 4, 0)
		-- Width is set in plaques.PerformLayout once the row has a real size.
		plaque:SetWide(72)

		if (vital[1] == "Perception") then
			plaque:SetMouseInputEnabled(true)
			plaque:SetCursor("hand")
			plaque.OnMousePressed = function(_, code)
				if (code == MOUSE_LEFT) then
					rpg.PromptCheckRoll({tier = "perception", key = "perception", label = "Perception"})
				end
			end
		end
	end

	self.plaques:InvalidateLayout(true)

	-- Saves.
	local saves = self:AddSection("Saving Throws", C.brass)

	for _, save in ipairs({{"fort", "Fortitude"}, {"ref", "Reflex"}, {"will", "Will"}}) do
		local rank = rpg.GetSaveRank(character, save[1])

		self:AddRow(saves, {
			label = save[2],
			rank = rank,
			modifier = rpg.GetSaveModifier(character, save[1]),
			note = rpg.RANK_NAMES[rank],
			onClick = function()
				rpg.PromptCheckRoll({tier = "save", key = save[1], label = save[2]})
			end
		})
	end

	saves:SetTall(dockStackHeight(saves))

	-- Skills.
	local skills = self:AddSection(ix.config.Get("havenRpgSectionSkill", "Skills"), C.azure)
	local skillList = {}

	for id, def in pairs(rpg.skills.list) do
		skillList[#skillList + 1] = {id = id, def = def}
	end

	table.sort(skillList, function(a, b)
		return (a.def.name or a.id) < (b.def.name or b.id)
	end)

	for _, entry in ipairs(skillList) do
		local rank = rpg.GetSkillRank(character, entry.id)

		self:AddRow(skills, {
			label = entry.def.name,
			rank = rank,
			modifier = rpg.GetSkillModifier(character, entry.id),
			note = string.upper(entry.def.attribute or "int") .. "  " .. rpg.RANK_NAMES[rank],
			tooltip = entry.def.description,
			onClick = function()
				rpg.PromptCheckRoll({tier = "skill", key = entry.id, label = entry.def.name})
			end
		})
	end

	skills:SetTall(dockStackHeight(skills))

	-- Lore.
	local loreList = rpg.GetLoreList(character)

	if (#loreList > 0) then
		local lore = self:AddSection(ix.config.Get("havenRpgSectionLore", "Lore"), C.violet)

		for _, entry in ipairs(loreList) do
			self:AddRow(lore, {
				label = entry.name,
				rank = entry.rank,
				modifier = entry.modifier,
				note = rpg.RANK_NAMES[entry.rank],
				onClick = function()
					rpg.PromptCheckRoll({tier = "lore", key = entry.id, label = entry.name})
				end
			})
		end

		lore:SetTall(dockStackHeight(lore))
	end

	-- Proficiencies.
	local profs = self:AddSection(ix.config.Get("havenRpgSectionProficiency", "Proficiencies"), C.gold)
	local weaponProfs = character:GetData(rpg.DATA_WEAPON_PROF, {})
	local armorProfs = {}

	for _, category in ipairs({"unarmored", "light", "medium", "heavy"}) do
		local rank = rpg.GetArmorProfRank(character, category)

		if (rank > 0) then
			armorProfs[category] = rank
		end
	end

	local function addProfGroup(label, stored)
		local keys = {}

		for key, rank in pairs(istable(stored) and stored or {}) do
			if ((tonumber(rank) or 0) > 0) then
				keys[#keys + 1] = key
			end
		end

		table.sort(keys)

		for _, key in ipairs(keys) do
			local rank = math.floor(tonumber(stored[key]) or 0)

			self:AddRow(profs, {
				label = label .. ": " .. key:sub(1, 1):upper() .. key:sub(2),
				rank = rank,
				note = rpg.RANK_NAMES[rank]
			})
		end
	end

	addProfGroup("Weapon", weaponProfs)
	addProfGroup("Armor", armorProfs)

	profs:SetTall(dockStackHeight(profs))

	-- Class features granted by level.
	if (classDef and istable(classDef.features)) then
		local featureSection = self:AddSection("Class Features", C.crimson)

		for _, feature in ipairs(classDef.features) do
			if ((tonumber(feature.level) or 1) <= level) then
				self:AddNote(featureSection,
					string.format("%s  (level %d)", feature.name or "Feature", tonumber(feature.level) or 1),
					feature.description or "", C.crimson)
			end
		end

		featureSection:SetTall(dockStackHeight(featureSection))
	end

	-- Known bioresonance spells.
	local knownSpells = rpg.GetKnownSpells(character)

	if (#knownSpells > 0) then
		local spellSection = self:AddSection("Spells", C.violet)

		for _, spell in ipairs(knownSpells) do
			local rankLabel = spell.cantrip and "Cantrip" or (spell.focus and "Focus" or ("Rank " .. spell.rank))

			self:AddNote(spellSection,
				string.format("%s  (%s)", spell.name, rankLabel),
				spell.description, C.violet)
		end

		spellSection:SetTall(dockStackHeight(spellSection))
	end

	-- Feats, grouped by kind.
	local featIds = rpg.GetFeatList(character)

	if (#featIds > 0) then
		local grouped = {}

		for _, featId in ipairs(featIds) do
			local feat = rpg.feats.list[featId]

			if (feat) then
				local kind = feat.kind or "general"

				grouped[kind] = grouped[kind] or {}
				grouped[kind][#grouped[kind] + 1] = feat
			end
		end

		local kindOrder = {"class", "skill", "general", "ancestry", "archetype"}
		local kindAccents = {
			class = C.crimson,
			skill = C.azure,
			general = C.brass,
			ancestry = C.verdigris,
			archetype = C.violet
		}

		for _, kind in ipairs(kindOrder) do
			local list = grouped[kind]

			if (list) then
				table.sort(list, function(a, b)
					return (tonumber(a.level) or 1) < (tonumber(b.level) or 1)
				end)

				local section = self:AddSection(kind:sub(1, 1):upper() .. kind:sub(2) .. " Feats", kindAccents[kind])

				for _, feat in ipairs(list) do
					self:AddNote(section,
						string.format("%s  (level %d)", feat.name, tonumber(feat.level) or 1),
						feat.description, kindAccents[kind])
				end

				section:SetTall(dockStackHeight(section))
			end
		end
	end

	-- Conditions.
	local conditions = character:GetData(rpg.DATA_CONDITIONS, {})
	local dying = math.floor(tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0)
	local wounded = math.floor(tonumber(character:GetData(rpg.DATA_WOUNDED, 0)) or 0)
	local activeConditions = {}

	if (dying > 0) then
		activeConditions[#activeConditions + 1] = {"Dying " .. dying, "You are unconscious and near death."}
	end

	if (wounded > 0) then
		activeConditions[#activeConditions + 1] = {"Wounded " .. wounded, "Future dying values start higher."}
	end

	for id, value in pairs(istable(conditions) and conditions or {}) do
		local def = rpg.conditions.list[id]

		if (def and value) then
			activeConditions[#activeConditions + 1] = {
				def.name .. (isnumber(value) and value > 1 and (" " .. value) or ""),
				def.description
			}
		end
	end

	if (#activeConditions > 0) then
		local section = self:AddSection("Conditions", C.crimson)

		for _, condition in ipairs(activeConditions) do
			self:AddNote(section, condition[1], condition[2], C.crimson)
		end

		section:SetTall(dockStackHeight(section))
	end

	-- Languages: known list with click-to-set default (Help → Languages also has this).
	do
		local map = character.GetLanguageFluencyMap and character:GetLanguageFluencyMap() or {}
		local defaultUid = character.GetDefaultSpeakLanguage and tostring(character:GetDefaultSpeakLanguage() or "") or ""
		local known = {}
		local th = {
			cardBg = C.panelDark or Color(28, 30, 36),
			cardRadius = 4,
			listText = C.text or color_white
		}

		if (istable(map)) then
			for uid, pct in pairs(map) do
				local eff = character.GetEffectiveLanguageFluency
					and character:GetEffectiveLanguageFluency(uid)
					or tonumber(pct)

				if (eff != nil) then
					known[#known + 1] = {
						uid = tostring(uid),
						pct = math.Clamp(math.floor(tonumber(eff) or 0), 0, 100)
					}
				end
			end
		end

		table.sort(known, function(a, b)
			local da = rpg.ResolveLanguageDef and rpg.ResolveLanguageDef(a.uid) or nil
			local db = rpg.ResolveLanguageDef and rpg.ResolveLanguageDef(b.uid) or nil
			local na = string.lower(tostring((da and da.name) or a.uid))
			local nb = string.lower(tostring((db and db.name) or b.uid))

			return na < nb
		end)

		local section = self:AddSection(L("havenRpgCharLanguages") or "Languages", C.azure)
		local pool = rpg.GetLanguagePointPool and rpg.GetLanguagePointPool(character) or 0
		local spent = rpg.GetLanguagePointsSpent and rpg.GetLanguagePointsSpent(character) or 0

		self:AddNote(section, string.format("Pool %d / %d spent", spent, pool),
			"If you click on a language below, any communicative IC messages you send will be in that language. Clear default does as described.",
			C.textDim)

		local clearBtn = UI.Button(section, "Clear Default", "ghost", function()
			net.Start("ixLangHelpClearDefault")
			net.SendToServer()
		end)

		clearBtn:Dock(TOP)
		clearBtn:SetTall(30)
		clearBtn:DockMargin(14, 4, 14, 8)
		clearBtn:SetEnabled(defaultUid != "")
		UI.SetTooltip(clearBtn, "Clear your default speech language (you can still speak languages you know).")
		self._langClearBtn = clearBtn
		self._langRows = {}

		if (#known == 0) then
			self:AddNote(section, "No languages allocated",
				"Use Spend Languages / Respec Languages when you have points available.", C.textDim)
		else
			local adminFloors = rpg.GetLanguageAdminFloorMap and rpg.GetLanguageAdminFloorMap(character) or {}

			for _, entry in ipairs(known) do
				local def = rpg.ResolveLanguageDef and rpg.ResolveLanguageDef(entry.uid) or nil
				local name = (def and def.name) or entry.uid
				local label = ix.languages and ix.languages.GetFluencyLabel
					and ix.languages.GetFluencyLabel(def, entry.pct)
					or (entry.pct .. "%")
				local canSpeak = entry.pct >= 1
				local isDefault = defaultUid != "" and defaultUid == entry.uid
				local adminFloor = math.Clamp(math.floor(tonumber(adminFloors[entry.uid]) or 0), 0, 100)

				if (adminFloor > 0) then
					label = string.format("%s  ·  Forced Allocation: %d%%", label, adminFloor)
				end

				local gold = C.gold or C.brass
				local azure = C.azure or Color(90, 140, 180)
				local rowAccent = isDefault and gold or azure

				local row = UI.AddInteractiveLanguageRow(section, name, entry.pct, 100,
					isDefault and ("DEFAULT  ·  " .. label) or label,
					rowAccent,
					th, {
						isDefault = isDefault,
						clickable = canSpeak,
						adminFloor = adminFloor,
						onClick = function()
							if (!canSpeak) then
								return
							end

							net.Start("ixLangHelpSetDefault")
							net.WriteString(entry.uid)
							net.SendToServer()
						end
					})

				row.langUid = entry.uid
				row.baseDetail = label
				row.barAccent = rowAccent
				self._langRows[entry.uid] = row
			end
		end

		section:SetTall(dockStackHeight(section))
	end

	self:Reflow()
	self:RestoreCharacterInfoScroll()

	-- Notes wrap after the first real width pass; reflow once so the Character tab scroll
	-- height includes every row and the full class-feature and feat text.
	timer.Simple(0, function()
		if (!IsValid(self)) then
			return
		end

		for _, wrapper in ipairs(self.sections or {}) do
			if (IsValid(wrapper) and IsValid(wrapper.content)) then
				for _, child in ipairs(wrapper.content:GetChildren()) do
					if (IsValid(child)) then
						child:InvalidateLayout(true)
					end
				end
			end
		end

		self:Reflow()
		self:RestoreCharacterInfoScroll()
	end)
end

local rollFrame

function rpg.PromptCheckRoll(opts)
	opts = opts or {}

	if (IsValid(rollFrame)) then
		rollFrame:Remove()
	end

	local mode = "normal"
	local visMode = "public"
	local useDc = true

	rollFrame = vgui.Create("DFrame")
	UI.SkinFrame(rollFrame, "Roll type?", opts.label or "Check")
	rollFrame:SetSize(560, 460)
	rollFrame:Center()
	rollFrame:MakePopup()

	local function styleChoice(button, id)
		button.Think = function(me)
			me.sf2eStyle = (mode == id) and "primary" or "ghost"
		end
	end

	local choices = rollFrame:Add("DPanel")
	choices:Dock(TOP)
	choices:DockMargin(16, 64, 16, 0)
	choices:SetTall(42)
	choices.Paint = function() end

	local disadvantage = UI.Button(choices, "Disadvantage", "ghost", function()
		mode = "disadvantage"
	end)
	disadvantage:Dock(LEFT)
	disadvantage:SetWide(144)
	styleChoice(disadvantage, "disadvantage")

	local normal = UI.Button(choices, "Normal", "primary", function()
		mode = "normal"
	end)
	normal:Dock(LEFT)
	normal:DockMargin(8, 0, 0, 0)
	normal:SetWide(144)
	styleChoice(normal, "normal")

	local advantage = UI.Button(choices, "Advantage", "ghost", function()
		mode = "advantage"
	end)
	advantage:Dock(LEFT)
	advantage:DockMargin(8, 0, 0, 0)
	advantage:SetWide(144)
	styleChoice(advantage, "advantage")

	-- Roll visibility row: who is allowed to see the result.
	local visLabel = rollFrame:Add("DLabel")
	visLabel:Dock(TOP)
	visLabel:DockMargin(16, 10, 16, 2)
	visLabel:SetTall(18)
	visLabel:SetFont("ixSf2eBody")
	visLabel:SetTextColor(C.textDim or color_white)
	visLabel:SetText("Roll visibility")

	local visChoices = rollFrame:Add("DPanel")
	visChoices:Dock(TOP)
	visChoices:DockMargin(16, 0, 16, 0)
	visChoices:SetTall(38)
	visChoices.Paint = function() end

	local visDefs = {
		{"public", "Public"},
		{"private_gm", "Private GM"},
		{"blind_gm", "Blind GM"},
		{"self", "Self"},
	}

	for i, def in ipairs(visDefs) do
		local id, text = def[1], def[2]
		local btn = UI.Button(visChoices, text, "ghost", function()
			visMode = id
		end)
		btn:Dock(LEFT)

		if (i > 1) then
			btn:DockMargin(6, 0, 0, 0)
		end

		btn:SetWide(118)

		btn.Think = function(me)
			me.sf2eStyle = (visMode == id) and "primary" or "ghost"
		end
	end

	local dcLabel = rollFrame:Add("DLabel")
	dcLabel:Dock(TOP)
	dcLabel:DockMargin(16, 16, 16, 4)
	dcLabel:SetTall(22)
	dcLabel:SetFont("ixSf2eBody")
	dcLabel:SetTextColor(C.text)
	dcLabel:SetText("DC")

	local dcEntry = rollFrame:Add("DTextEntry")
	dcEntry:Dock(TOP)
	dcEntry:DockMargin(16, 0, 16, 0)
	dcEntry:SetTall(32)
	dcEntry:SetFont("ixSf2eBody")
	dcEntry:SetNumeric(true)
	dcEntry:SetText("15")

	-- DC toggle: unchecked rolls without a target, so no pass/fail is reported.
	local dcCheck = rollFrame:Add("DCheckBoxLabel")
	dcCheck:Dock(TOP)
	dcCheck:DockMargin(16, 10, 16, 0)
	dcCheck:SetTall(22)
	dcCheck:SetFont("ixSf2eBody")
	dcCheck:SetTextColor(C.text)
	dcCheck:SetText("Roll against DC")
	dcCheck:SetChecked(true)

	dcCheck.OnChange = function(_, checked)
		useDc = checked
		dcEntry:SetEnabled(checked)
	end

	local roll = UI.Button(rollFrame, "Roll", "primary", function()
		local dc = useDc and math.Clamp(math.floor(tonumber(dcEntry:GetValue()) or 15), 1, 99) or 0

		net.Start("ixRpgSheetRoll")
		net.WriteString(tostring(opts.tier or ""))
		net.WriteString(tostring(opts.key or ""))
		net.WriteString(mode)
		net.WriteUInt(dc, 8)
		net.WriteString(visMode)
		net.SendToServer()

		if (IsValid(rollFrame)) then
			rollFrame:Remove()
		end
	end)
	roll:Dock(BOTTOM)
	roll:DockMargin(16, 8, 16, 16)
	roll:SetTall(40)
end

vgui.Register("ixSf2eCharacterSheet", SHEET, "DPanel")

hook.Add("CreateCharacterInfoCategory", "ixSf2eSheet", function(panel)
	panel.sf2eSheet = panel:Add("ixSf2eCharacterSheet")
	panel.sf2eSheet:Dock(TOP)
	panel.sf2eSheet:DockMargin(0, 8, 0, 8)
	panel.sf2eSheet:Refresh()
end)

hook.Add("UpdateCharacterInfoCategory", "ixSf2eSheet", function(panel, character)
	if (IsValid(panel.sf2eSheet)) then
		panel.sf2eSheet:ApplyWatchKey(character)
	end
end)
