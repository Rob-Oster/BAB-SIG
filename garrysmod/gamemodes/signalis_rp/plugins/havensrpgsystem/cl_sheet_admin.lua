if (!CLIENT) then return end

-- /rpgmenu: staff-facing SF2e sheet inspector. Read-only on the left, actions on the right.
-- Every action is re-authorised server-side in sv_sheet.lua.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI.colors

local XP_RANK_ORDER = {"trivial", "low", "moderate", "severe", "extreme", "legendary"}

local PANEL = {}

function PANEL:Init()
	self:SetSize(math.min(ScrW() * 0.7, 1120), math.min(ScrH() * 0.85, 860))
	self:Center()
	self:MakePopup()

	UI.SkinFrame(self, "Sheet Inspector", "Staff tools")

	self.body = self:Add("DPanel")
	self.body:Dock(FILL)
	self.body:DockMargin(18, 70, 18, 16)
	self.body.Paint = function() end

	self.actions = self.body:Add("DPanel")
	self.actions:Dock(RIGHT)
	self.actions:SetWide(300)
	self.actions:DockMargin(12, 0, 0, 0)
	self.actions.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel, corners = 14})
	end

	self.actionScroll = UI.Scroll(self.actions)
	self.actionScroll:Dock(FILL)
	self.actionScroll:DockMargin(10, 10, 6, 10)

	self.info = self.body:Add("DPanel")
	self.info:Dock(FILL)
	self.info.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panelDark, corners = 14})
	end

	self.infoScroll = UI.Scroll(self.info)
	self.infoScroll:Dock(FILL)
	self.infoScroll:DockMargin(12, 12, 8, 12)
end

function PANEL:Send(actionId, value)
	if (!self.payload) then
		return
	end

	net.Start("ixSf2eSheetAction")
	net.WriteString(actionId)
	net.WriteEntity(Entity(self.payload.entIndex))
	net.WriteType(value)
	net.SendToServer()
end

function PANEL:AddHeader(parent, label, accent)
	local header = parent:Add("DPanel")

	header:Dock(TOP)
	header:SetTall(28)
	header:DockMargin(0, 8, 4, 4)
	header.Paint = function(_, w, h)
		UI.PaintSectionHeader(w, h, label, accent or C.brass)
	end

	return header
end

function PANEL:AddLine(parent, label, value, accent)
	local row = parent:Add("DPanel")

	row:Dock(TOP)
	row:SetTall(24)
	row:DockMargin(0, 0, 4, 1)
	row.Paint = function(me, w, h)
		if (me:IsHovered()) then
			surface.SetDrawColor(255, 255, 255, 8)
			surface.DrawRect(0, 0, w, h)
		end

		draw.SimpleText(label, "ixSf2eSmall", 6, h * 0.5, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(tostring(value), "ixSf2eSmallBold", w - 6, h * 0.5,
			accent or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	return row
end

function PANEL:AddAction(label, style, onClick, tooltip)
	local button = UI.Button(self.actionScroll, label, style or "ghost", onClick)

	button:Dock(TOP)
	button:SetTall(34)
	button:DockMargin(0, 0, 4, 4)

	if (tooltip) then
		UI.SetTooltip(button, tooltip)
	end

	return button
end

function PANEL:SetPayload(payload)
	self.payload = payload

	self.sf2eTitle = payload.name or "Unknown"
	self.sf2eSubtitle = string.format("%s  |  level %d  |  %s",
		payload.steamName or "?", payload.level or 1,
		payload.complete and "sheet complete" or "NO SHEET")

	self:BuildInfo()
	self:BuildActions()
end

function PANEL:BuildInfo()
	local payload = self.payload

	self.infoScroll:Clear()

	self:AddHeader(self.infoScroll, "Identity")
	self:AddLine(self.infoScroll, "Character", payload.name or "?")
	self:AddLine(self.infoScroll, "Steam name", payload.steamName or "?")
	self:AddLine(self.infoScroll, "Ancestry", payload.ancestry or "-")
	self:AddLine(self.infoScroll, "Heritage", payload.heritage or "-")
	self:AddLine(self.infoScroll, "Background", payload.background or "-")
	self:AddLine(self.infoScroll, "Class", payload.class or "-")
	self:AddLine(self.infoScroll, "Specialisation", payload.subclass != "" and payload.subclass or "-")
	self:AddLine(self.infoScroll, "Allegiance", payload.allegiance or "-", C.crimsonBright)
	self:AddLine(self.infoScroll, "Bioresonance tier",
		(rpg.FormatBioresonanceTier and rpg.FormatBioresonanceTier(payload.bioTier or 0))
			or string.format("%d, %s.", payload.bioTier or 0, (payload.bioTier or 0) > 0 and (rpg.BioresonanceTierLabel and rpg.BioresonanceTierLabel(payload.bioTier) or "?") or "Muffled"))

	self:AddHeader(self.infoScroll, "Progression", C.gold)
	self:AddLine(self.infoScroll, "Level", payload.level or 1, C.gold)
	self:AddLine(self.infoScroll, "XP", string.format("%d / %d", payload.xp or 0, payload.xpNext or 0))
	self:AddLine(self.infoScroll, "Hero points", payload.heroPoints or 0, C.gold)
	self:AddLine(self.infoScroll, "Last respec", rpg.FormatRespecTimeAgo(payload.lastRespec))
	self:AddLine(self.infoScroll, "Forced respec", payload.forceRespec and "YES" or "no",
		payload.forceRespec and C.danger or C.textDim)
	self:AddLine(self.infoScroll, "Respec granted", payload.allowRespec and "YES" or "no",
		payload.allowRespec and C.success or C.textDim)
	self:AddLine(self.infoScroll, "Pending level-ups", payload.pendingLevels or 0,
		(payload.pendingLevels or 0) > 0 and C.gold or C.textDim)
	self:AddLine(self.infoScroll, "Heritage unlocked", payload.heritageUnlock and "YES" or "no")

	self:AddHeader(self.infoScroll, "Vitals", C.crimson)
	self:AddLine(self.infoScroll, "Hit points", string.format("%d / %d", payload.hp or 0, payload.maxHp or 1), C.crimsonBright)
	self:AddLine(self.infoScroll, "Armour Class", payload.ac or 10, C.azure)
	self:AddLine(self.infoScroll, "Hardness", payload.hardness or 0,
		(payload.hardness or 0) > 0 and C.success or C.textDim)
	self:AddLine(self.infoScroll, "Speed", (payload.speed or 25) .. " ft", C.verdigris)
	self:AddLine(self.infoScroll, "Perception", string.format("%+d", payload.perception or 0))

	if ((payload.focusMax or 0) > 0) then
		self:AddLine(self.infoScroll, "Focus", string.format("%d / %d", payload.focus or 0, payload.focusMax), C.violet)
	end

	self:AddHeader(self.infoScroll, "Attributes", C.brass)

	for _, key in ipairs(rpg.ATTR_KEYS) do
		local def = ix.attributes.list[key]

		self:AddLine(self.infoScroll, def and def.name or string.upper(key),
			string.format("%+d", (payload.attributes or {})[key] or 0), C.gold)
	end

	self:AddHeader(self.infoScroll, "Saving Throws", C.brass)

	for _, save in ipairs({{"fort", "Fortitude"}, {"ref", "Reflex"}, {"will", "Will"}}) do
		local entry = (payload.saves or {})[save[1]] or {}

		self:AddLine(self.infoScroll, save[2],
			string.format("%s  %+d", rpg.RANK_NAMES[entry.rank or 0], entry.modifier or 0),
			UI.rankColors[entry.rank or 0])
	end

	self:AddHeader(self.infoScroll, "Trained Skills", C.azure)

	local skills = {}

	for skillId, entry in pairs(payload.skills or {}) do
		skills[#skills + 1] = {id = skillId, entry = entry}
	end

	table.sort(skills, function(a, b)
		return ((rpg.skills.list[a.id] or {}).name or a.id) < ((rpg.skills.list[b.id] or {}).name or b.id)
	end)

	if (#skills == 0) then
		self:AddLine(self.infoScroll, "None", "-")
	end

	for _, entry in ipairs(skills) do
		self:AddLine(self.infoScroll, (rpg.skills.list[entry.id] or {}).name or entry.id,
			string.format("%s  %+d", rpg.RANK_NAMES[entry.entry.rank or 0], entry.entry.modifier or 0),
			UI.rankColors[entry.entry.rank or 0])
	end

	if (#(payload.lores or {}) > 0) then
		self:AddHeader(self.infoScroll, "Lore", C.violet)

		for _, lore in ipairs(payload.lores) do
			local label = lore.name or lore.id

			if (lore.adminGranted) then
				label = label .. (lore.isCustom and " (custom)" or " (staff)")
			end

			self:AddLine(self.infoScroll, label,
				string.format("%s  %+d", rpg.RANK_NAMES[lore.rank or 0], lore.modifier or 0))
		end
	end

	self:AddHeader(self.infoScroll, string.format("Feats (%d)", #(payload.feats or {})), C.violet)

	if (#(payload.feats or {}) == 0) then
		self:AddLine(self.infoScroll, "None", "-")
	end

	for _, feat in ipairs(payload.feats or {}) do
		local label = feat.name or feat.id

		if (feat.adminGranted) then
			label = label .. " (staff)"
		end

		self:AddLine(self.infoScroll, label,
			string.format("%s L%d", feat.kind or "general", feat.level or 1))
	end

	local awards = istable(payload.adminAwards) and payload.adminAwards or nil

	if (awards) then
		self:AddHeader(self.infoScroll, "Force Awards", C.gold)
		self:AddLine(self.infoScroll, "Bonus max HP",
			(awards.maxHp or 0) > 0 and ("+" .. awards.maxHp) or "0",
			(awards.maxHp or 0) > 0 and C.success or C.textDim)
		self:AddLine(self.infoScroll, "Bonus AC",
			string.format("%+d", awards.ac or 0),
			(awards.ac or 0) != 0 and C.azure or C.textDim)
		self:AddLine(self.infoScroll, "Hardness",
			tostring(awards.hardness or 0),
			(awards.hardness or 0) > 0 and C.success or C.textDim)

		for _, feat in ipairs(awards.feats or {}) do
			self:AddLine(self.infoScroll, "Feat", feat.name or feat.id, C.violet)
		end

		for _, skill in ipairs(awards.skills or {}) do
			self:AddLine(self.infoScroll, skill.name or skill.id,
				rpg.RANK_NAMES[skill.rank or 0] or tostring(skill.rank), UI.rankColors[skill.rank or 0])
		end

		for _, entry in ipairs(awards.weaponProf or {}) do
			self:AddLine(self.infoScroll, "Weapon: " .. entry.id,
				rpg.RANK_NAMES[entry.rank or 0] or tostring(entry.rank))
		end

		for _, entry in ipairs(awards.armorProf or {}) do
			self:AddLine(self.infoScroll, "Armor: " .. entry.id,
				rpg.RANK_NAMES[entry.rank or 0] or tostring(entry.rank))
		end

		for _, prof in ipairs(awards.proficiencies or {}) do
			self:AddLine(self.infoScroll, "Proficiency", prof.name or prof.id)
		end
	end
end

function PANEL:BuildActions()
	self.actionScroll:Clear()

	self:AddHeader(self.actionScroll, "Level")

	local levelEntry = self.actionScroll:Add("DNumberWang")

	levelEntry:Dock(TOP)
	levelEntry:SetTall(28)
	levelEntry:DockMargin(0, 0, 4, 4)
	levelEntry:SetMin(1)
	levelEntry:SetMax(20)
	levelEntry:SetDecimals(0)
	levelEntry:SetValue(self.payload.level or 1)

	self:AddAction("Set Level", "primary", function()
		self:Send("setLevel", math.Clamp(math.floor(levelEntry:GetValue()), 1, 20))
	end, "Sets level directly. If the sheet is complete, grants Level Up clicks for the gap from their applied build.")

	self:AddHeader(self.actionScroll, "Bioresonance", C.violet)

	local bioEntry = self.actionScroll:Add("DNumberWang")

	bioEntry:Dock(TOP)
	bioEntry:SetTall(28)
	bioEntry:DockMargin(0, 0, 4, 4)
	bioEntry:SetMin(0)
	bioEntry:SetMax(10)
	bioEntry:SetDecimals(0)
	bioEntry:SetValue(self.payload.bioTier or 0)

	self:AddAction("Set Bioresonance Tier", "primary", function()
		self:Send("setBioTier", math.Clamp(math.floor(bioEntry:GetValue()), 0, 10))
	end, "0 clears to 0, Muffled. 1-10 grants Gedämpft through Gott/Gottin (cumulative).")

	self:AddHeader(self.actionScroll, "Award XP", C.gold)

	for _, rankId in ipairs(XP_RANK_ORDER) do
		local rank = rpg.XP_RANKS[rankId]

		if (rank) then
			self:AddAction(string.format("%s  (+%d)", rank.label, rank.xp), "ghost", function()
				self:Send("awardXpRank", rankId)
			end)
		end
	end

	self:AddHeader(self.actionScroll, "Modify XP", C.gold)

	local xpAmountEntry = self.actionScroll:Add("DTextEntry")

	xpAmountEntry:Dock(TOP)
	xpAmountEntry:SetTall(28)
	xpAmountEntry:DockMargin(0, 0, 4, 4)
	xpAmountEntry:SetNumeric(false)
	xpAmountEntry:SetPlaceholderText("Positive adds XP; negative removes XP")
	xpAmountEntry:SetUpdateOnType(true)

	local xpAmountBtn = self:AddAction("Add XP", "primary", function()
		local raw = string.Trim(tostring(xpAmountEntry:GetValue() or ""))
		local amount = math.floor(tonumber(raw) or 0)

		if (amount == 0) then
			LocalPlayer():Notify("Enter a non-zero XP amount.")
			return
		end

		self:Send("awardXpAmount", amount)
	end, "Positive awards XP. Negative removes XP (won't go below 0).")

	local function refreshModifyXpLabel()
		local amount = tonumber(string.Trim(tostring(xpAmountEntry:GetValue() or ""))) or 0
		local label = amount < 0 and "Remove XP" or "Add XP"

		xpAmountBtn:SetText("")
		xpAmountBtn.sf2eText = label
	end

	xpAmountEntry.OnValueChange = function()
		refreshModifyXpLabel()
	end
	xpAmountEntry.OnChange = function()
		refreshModifyXpLabel()
	end

	self:AddHeader(self.actionScroll, "Respec", C.azure)
	self:AddAction("Grant Respec", "ghost", function()
		self:Send("allowRespec")
	end, "Lets the player rebuild their sheet without wiping it first.")

	self:AddAction("Grant Language Respec", "ghost", function()
		self:Send("allowRespecLanguages")
	end)

	self:AddAction("Toggle Heritage Unlock", "ghost", function()
		self:Send("toggleHeritageUnlock")
	end, "Allows any heritage regardless of the character's Helix unit type.")

	self:AddAction("Wipe Sheet + Force Respec", "danger", function()
		Derma_Query(
			string.format("Wipe %s's SF2e sheet? Languages and bioresonance tiers are kept.", self.payload.name),
			"Confirm Wipe",
			"Wipe", function()
				self:Send("forceRespec")
			end,
			"Cancel", function() end
		)
	end, "Clears attributes, skills, feats, level. Languages and bioresonance survive.")

	self:AddHeader(self.actionScroll, "Allegiance", C.crimson)

	local allegianceEntry = self.actionScroll:Add("DTextEntry")

	allegianceEntry:Dock(TOP)
	allegianceEntry:SetTall(28)
	allegianceEntry:DockMargin(0, 0, 4, 4)
	allegianceEntry:SetValue(self.payload.allegiance or "")

	self:AddAction("Set Allegiance", "ghost", function()
		self:Send("setAllegiance", allegianceEntry:GetValue())
	end)

	self:AddHeader(self.actionScroll, "Lore", C.violet)

	local loreChoices = {}

	for loreId, def in pairs(rpg.lores.list or {}) do
		if (def and !def.isCustom and !def.adminOnly and loreId != rpg.CUSTOM_LORE_ID) then
			loreChoices[#loreChoices + 1] = {id = loreId, name = def.name or loreId}
		end
	end

	table.sort(loreChoices, function(a, b)
		return a.name < b.name
	end)

	local loreCombo = self.actionScroll:Add("DComboBox")

	loreCombo:Dock(TOP)
	loreCombo:SetTall(28)
	loreCombo:DockMargin(0, 0, 4, 4)
	loreCombo:SetValue("Existing lore…")

	for _, entry in ipairs(loreChoices) do
		loreCombo:AddChoice(entry.name, entry.id)
	end

	self:AddAction("Grant Existing Lore", "ghost", function()
		local _, loreId = loreCombo:GetSelected()

		if (!isstring(loreId) or loreId == "") then
			LocalPlayer():Notify("Pick a lore from the list.")
			return
		end

		self:Send("grantAdminLore", loreId)
	end, "Ignores ancestry / heritage / background / bioresonance gates. Survives player respec.")

	local custom = istable(self.payload.customLore) and self.payload.customLore or {}
	local customName = self.actionScroll:Add("DTextEntry")

	customName:Dock(TOP)
	customName:SetTall(28)
	customName:DockMargin(0, 6, 4, 4)
	customName:SetPlaceholderText("Custom lore name")
	customName:SetValue(custom.name or "")

	local customDesc = self.actionScroll:Add("DTextEntry")

	customDesc:Dock(TOP)
	customDesc:SetTall(56)
	customDesc:DockMargin(0, 0, 4, 4)
	customDesc:SetMultiline(true)
	customDesc:SetPlaceholderText("Custom lore description")
	customDesc:SetValue(custom.description or "")

	local categoryCombo = self.actionScroll:Add("DComboBox")

	categoryCombo:Dock(TOP)
	categoryCombo:SetTall(28)
	categoryCombo:DockMargin(0, 0, 4, 4)

	local categories = istable(self.payload.loreCategories) and self.payload.loreCategories or {}

	if (#categories == 0 and rpg.GetLoreCategoryIds) then
		categories = rpg.GetLoreCategoryIds()
	end

	local chosenCategory = custom.category or ""

	categoryCombo:SetValue("Category…")

	for index, categoryId in ipairs(categories) do
		categoryCombo:AddChoice(rpg.LORE_CATEGORY_LABELS[categoryId] or categoryId, categoryId)

		if (categoryId == chosenCategory) then
			categoryCombo:ChooseOptionID(index)
		end
	end

	categoryCombo.OnSelect = function(_, _, _, data)
		if (isstring(data) and data != "") then
			chosenCategory = data
		end
	end

	self:AddAction("Set Custom Lore", "primary", function()
		local _, categoryId = categoryCombo:GetSelected()

		if (!isstring(categoryId) or categoryId == "") then
			categoryId = chosenCategory
		end

		self:Send("setCustomLore", {
			name = customName:GetValue(),
			description = customDesc:GetValue(),
			category = categoryId
		})
	end, "Character-specific only. Not available in /respec. Category must already exist on some lore.")

	local adminLores = istable(self.payload.adminLores) and self.payload.adminLores or {}
	local hasAdminLore = false

	for loreId, rank in pairs(adminLores) do
		if ((tonumber(rank) or 0) > 0) then
			hasAdminLore = true
			local def = rpg.ResolveLoreDef and rpg.ResolveLoreDef(loreId, custom) or rpg.lores.list[loreId]
			local label = "Remove: " .. ((def and def.name) or loreId)

			self:AddAction(label, "danger", function()
				self:Send("removeAdminLore", loreId)
			end)
		end
	end

	if (!hasAdminLore) then
		self:AddLine(self.actionScroll, "Staff lores", "none", C.textDim)
	end

	self:AddHeader(self.actionScroll, "Force Award", C.gold)

	local forceTip = "Survives respec. Does not spend build budget or count against the sheet."

	-- Feat
	local featChoices = {}

	for featId, def in pairs(rpg.feats.list or {}) do
		if (def) then
			featChoices[#featChoices + 1] = {
				id = featId,
				name = string.format("%s (%s L%d)", def.name or featId, def.kind or "general", tonumber(def.level) or 1)
			}
		end
	end

	table.sort(featChoices, function(a, b)
		return a.name < b.name
	end)

	local featCombo = self.actionScroll:Add("DComboBox")

	featCombo:Dock(TOP)
	featCombo:SetTall(28)
	featCombo:DockMargin(0, 0, 4, 4)
	featCombo:SetValue("Feat…")

	for _, entry in ipairs(featChoices) do
		featCombo:AddChoice(entry.name, entry.id)
	end

	self:AddAction("Force Award Feat", "primary", function()
		local _, featId = featCombo:GetSelected()

		if (!isstring(featId) or featId == "") then
			LocalPlayer():Notify("Pick a feat.")
			return
		end

		self:Send("forceAwardFeat", featId)
	end, forceTip)

	-- Skill rank
	local skillChoices = {}

	for skillId, def in pairs(rpg.skills.list or {}) do
		if (def) then
			skillChoices[#skillChoices + 1] = {id = skillId, name = def.name or skillId}
		end
	end

	table.sort(skillChoices, function(a, b)
		return a.name < b.name
	end)

	local skillCombo = self.actionScroll:Add("DComboBox")

	skillCombo:Dock(TOP)
	skillCombo:SetTall(28)
	skillCombo:DockMargin(0, 6, 4, 4)
	skillCombo:SetValue("Skill…")

	for _, entry in ipairs(skillChoices) do
		skillCombo:AddChoice(entry.name, entry.id)
	end

	local skillRankCombo = self.actionScroll:Add("DComboBox")

	skillRankCombo:Dock(TOP)
	skillRankCombo:SetTall(28)
	skillRankCombo:DockMargin(0, 0, 4, 4)
	skillRankCombo:SetValue("Rank…")

	for rank = 0, 4 do
		skillRankCombo:AddChoice((rpg.RANK_NAMES[rank] or tostring(rank)) .. (rank == 0 and " (clear)" or ""), rank)
	end

	self:AddAction("Force Award Skill", "primary", function()
		local _, skillId = skillCombo:GetSelected()
		local _, rank = skillRankCombo:GetSelected()

		if (!isstring(skillId) or skillId == "") then
			LocalPlayer():Notify("Pick a skill.")
			return
		end

		self:Send("forceAwardSkill", {id = skillId, rank = tonumber(rank) or 0})
	end, forceTip)

	-- Weapon proficiency rank
	local weaponProfCombo = self.actionScroll:Add("DComboBox")

	weaponProfCombo:Dock(TOP)
	weaponProfCombo:SetTall(28)
	weaponProfCombo:DockMargin(0, 6, 4, 4)
	weaponProfCombo:SetValue("Weapon category…")

	for _, category in ipairs(rpg.ADMIN_WEAPON_PROF_CATEGORIES or {"unarmed", "simple", "martial", "advanced"}) do
		weaponProfCombo:AddChoice(category, category)
	end

	local weaponRankCombo = self.actionScroll:Add("DComboBox")

	weaponRankCombo:Dock(TOP)
	weaponRankCombo:SetTall(28)
	weaponRankCombo:DockMargin(0, 0, 4, 4)
	weaponRankCombo:SetValue("Rank…")

	for rank = 0, 4 do
		weaponRankCombo:AddChoice((rpg.RANK_NAMES[rank] or tostring(rank)) .. (rank == 0 and " (clear)" or ""), rank)
	end

	self:AddAction("Force Award Weapon Prof", "primary", function()
		local _, category = weaponProfCombo:GetSelected()
		local _, rank = weaponRankCombo:GetSelected()

		if (!isstring(category) or category == "") then
			LocalPlayer():Notify("Pick a weapon category.")
			return
		end

		self:Send("forceAwardWeaponProf", {id = category, rank = tonumber(rank) or 0})
	end, forceTip)

	-- Armor proficiency rank
	local armorProfCombo = self.actionScroll:Add("DComboBox")

	armorProfCombo:Dock(TOP)
	armorProfCombo:SetTall(28)
	armorProfCombo:DockMargin(0, 6, 4, 4)
	armorProfCombo:SetValue("Armor category…")

	for _, category in ipairs(rpg.ADMIN_ARMOR_PROF_CATEGORIES or {"unarmored", "light", "medium", "heavy"}) do
		armorProfCombo:AddChoice(category, category)
	end

	local armorRankCombo = self.actionScroll:Add("DComboBox")

	armorRankCombo:Dock(TOP)
	armorRankCombo:SetTall(28)
	armorRankCombo:DockMargin(0, 0, 4, 4)
	armorRankCombo:SetValue("Rank…")

	for rank = 0, 4 do
		armorRankCombo:AddChoice((rpg.RANK_NAMES[rank] or tostring(rank)) .. (rank == 0 and " (clear)" or ""), rank)
	end

	self:AddAction("Force Award Armor Prof", "primary", function()
		local _, category = armorProfCombo:GetSelected()
		local _, rank = armorRankCombo:GetSelected()

		if (!isstring(category) or category == "") then
			LocalPlayer():Notify("Pick an armor category.")
			return
		end

		self:Send("forceAwardArmorProf", {id = category, rank = tonumber(rank) or 0})
	end, forceTip)

	-- Catalog proficiency (pistols, shotguns, etc.)
	local profChoices = {}

	for profId, def in pairs(rpg.proficiencies.list or {}) do
		if (def and !rpg.IsBioresonanceProficiency(profId)) then
			profChoices[#profChoices + 1] = {
				id = profId,
				name = string.format("%s (%s)", def.name or profId, def.category or "?")
			}
		end
	end

	table.sort(profChoices, function(a, b)
		return a.name < b.name
	end)

	local profCombo = self.actionScroll:Add("DComboBox")

	profCombo:Dock(TOP)
	profCombo:SetTall(28)
	profCombo:DockMargin(0, 6, 4, 4)
	profCombo:SetValue("Proficiency…")

	for _, entry in ipairs(profChoices) do
		profCombo:AddChoice(entry.name, entry.id)
	end

	self:AddAction("Force Award Proficiency", "primary", function()
		local _, profId = profCombo:GetSelected()

		if (!isstring(profId) or profId == "") then
			LocalPlayer():Notify("Pick a proficiency.")
			return
		end

		self:Send("forceAwardProficiency", profId)
	end, forceTip)

	-- Flat bonuses
	local maxHpEntry = self.actionScroll:Add("DNumberWang")

	maxHpEntry:Dock(TOP)
	maxHpEntry:SetTall(28)
	maxHpEntry:DockMargin(0, 6, 4, 4)
	maxHpEntry:SetMin(0)
	maxHpEntry:SetMax(9999)
	maxHpEntry:SetDecimals(0)
	maxHpEntry:SetValue((istable(self.payload.adminAwards) and self.payload.adminAwards.maxHp) or 0)

	self:AddAction("Set Bonus Max HP", "ghost", function()
		self:Send("forceAwardMaxHp", math.max(0, math.floor(maxHpEntry:GetValue())))
	end, forceTip .. " Adds to max Hit Points.")

	local acEntry = self.actionScroll:Add("DNumberWang")

	acEntry:Dock(TOP)
	acEntry:SetTall(28)
	acEntry:DockMargin(0, 4, 4, 4)
	acEntry:SetMin(-20)
	acEntry:SetMax(20)
	acEntry:SetDecimals(0)
	acEntry:SetValue((istable(self.payload.adminAwards) and self.payload.adminAwards.ac) or 0)

	self:AddAction("Set Bonus AC", "ghost", function()
		self:Send("forceAwardAc", math.floor(acEntry:GetValue()))
	end, forceTip .. " Adds to Armour Class.")

	local hardnessEntry = self.actionScroll:Add("DNumberWang")

	hardnessEntry:Dock(TOP)
	hardnessEntry:SetTall(28)
	hardnessEntry:DockMargin(0, 4, 4, 4)
	hardnessEntry:SetMin(0)
	hardnessEntry:SetMax(100)
	hardnessEntry:SetDecimals(0)
	hardnessEntry:SetValue((istable(self.payload.adminAwards) and self.payload.adminAwards.hardness) or 0)

	self:AddAction("Set Hardness", "ghost", function()
		self:Send("forceAwardHardness", math.max(0, math.floor(hardnessEntry:GetValue())))
	end, forceTip .. " Flat damage reduction on hits.")

	-- Removal buttons for current awards
	local awards = istable(self.payload.adminAwards) and self.payload.adminAwards or {}

	for _, feat in ipairs(awards.feats or {}) do
		self:AddAction("Remove Feat: " .. (feat.name or feat.id), "danger", function()
			self:Send("removeForceAwardFeat", feat.id)
		end)
	end

	for _, skill in ipairs(awards.skills or {}) do
		self:AddAction("Clear Skill: " .. (skill.name or skill.id), "danger", function()
			self:Send("forceAwardSkill", {id = skill.id, rank = 0})
		end)
	end

	for _, entry in ipairs(awards.weaponProf or {}) do
		self:AddAction("Clear Weapon: " .. entry.id, "danger", function()
			self:Send("forceAwardWeaponProf", {id = entry.id, rank = 0})
		end)
	end

	for _, entry in ipairs(awards.armorProf or {}) do
		self:AddAction("Clear Armor: " .. entry.id, "danger", function()
			self:Send("forceAwardArmorProf", {id = entry.id, rank = 0})
		end)
	end

	for _, prof in ipairs(awards.proficiencies or {}) do
		self:AddAction("Remove Prof: " .. (prof.name or prof.id), "danger", function()
			self:Send("removeForceAwardProficiency", prof.id)
		end)
	end

	self:AddHeader(self.actionScroll, "Recovery", C.success)
	self:AddAction("Grant Hero Point", "ghost", function()
		self:Send("grantHeroPoint")
	end)

	self:AddAction("Full Heal", "ghost", function()
		self:Send("heal")
	end, "Restores HP. Clears dying, wounded, conditions.")
end

vgui.Register("ixSf2eSheetInspector", PANEL, "DFrame")

net.Receive("ixSf2eSheetInspect", function()
	local payload = net.ReadTable()

	if (!istable(payload)) then
		return
	end

	if (IsValid(rpg._sheetInspector)) then
		rpg._sheetInspector:Remove()
	end

	rpg._sheetInspector = vgui.Create("ixSf2eSheetInspector")
	rpg._sheetInspector:SetPayload(payload)
end)

-- C-menu (properties) entry — same path as the scoreboard "RPG Menu" option.
properties.Add("ixhaven_rpgmenu", {
	MenuLabel = "RPG Menu",
	Order = 42,
	MenuIcon = "icon16/chart_bar.png",
	Filter = function(self, ent, client)
		return IsValid(ent)
			and ent:IsPlayer()
			and IsValid(client)
			and client:IsAdmin()
			and ent:GetCharacter() != nil
	end,
	Action = function(self, ent)
		net.Start("ixRpgMenuRequestOpen")
			net.WriteEntity(ent)
		net.SendToServer()
	end
})
