if (!CLIENT) then return end

-- Dedicated Level Up wizard: spend only the choices unlocked by the next level.
-- Origin/class stay locked; prior boosts, skills, and feats cannot be removed.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI.colors

local FEAT_KINDS = {
	{id = "class", label = "Class", accent = Color(150, 46, 48)},
	{id = "skill", label = "Skill", accent = Color(104, 146, 186)},
	{id = "general", label = "General", accent = Color(186, 150, 88)},
	{id = "ancestry", label = "Ancestry", accent = Color(96, 148, 132)},
	{id = "archetype", label = "Archetype", accent = Color(146, 112, 178)}
}

local function sortedList(registry, aliasMap)
	local out = {}

	for id, def in pairs(registry or {}) do
		if (!(aliasMap and aliasMap[id])) then
			out[#out + 1] = {id = id, def = def}
		end
	end

	table.sort(out, function(a, b)
		return (a.def.name or a.id) < (b.def.name or b.id)
	end)

	return out
end

local function attributeName(key)
	local def = ix.attributes.list[key]

	return def and def.name or string.upper(key)
end

local function copyDraft(base)
	local feats = {}

	for _, featId in ipairs(istable(base.feats) and base.feats or {}) do
		feats[#feats + 1] = featId
	end

	local languages = {}

	if (istable(base.languages)) then
		languages = rpg.CopyTable(base.languages, {})
	else
		local character = LocalPlayer():GetCharacter()

		if (character and character.GetLanguageFluencyMap) then
			languages = table.Copy(character:GetLanguageFluencyMap() or {})
		end
	end

	return {
		ancestry = base.ancestry,
		heritage = base.heritage,
		background = base.background,
		customBackground = rpg.SanitizeCustomBackground(base.customBackground),
		class = base.class,
		subclass = base.subclass,
		level = base.level,
		boosts = rpg.CopyTable(base.boosts, {}),
		skillRanks = rpg.NormalizeSkillRankMap(base.skillRanks),
		lore = rpg.CopyTable(base.lore, {}),
		feats = feats,
		languages = languages
	}
end

local PANEL = {}

function PANEL:Init()
	self:SetSize(math.min(ScrW() * 0.78, 1280), math.min(ScrH() * 0.86, 860))
	self:Center()
	self:MakePopup()

	UI.SkinFrame(self, "Level Up", "Spend this level's choices")

	self.step = 1
	self.steps = {}
	self.featFilter = "class"
	self.lockedFeats = {}
	self.baseBoosts = {}
	self.baseSkills = {}

	self.body = self:Add("DPanel")
	self.body:Dock(FILL)
	self.body:DockMargin(18, 70, 18, 0)
	self.body.Paint = function() end

	self.summary = self.body:Add("DPanel")
	self.summary:Dock(RIGHT)
	self.summary:SetWide(300)
	self.summary:DockMargin(12, 0, 0, 0)
	self.summary.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel, corners = 16})
	end

	self.summaryScroll = UI.Scroll(self.summary)
	self.summaryScroll:Dock(FILL)
	self.summaryScroll:DockMargin(10, 10, 6, 10)

	self.main = self.body:Add("DPanel")
	self.main:Dock(FILL)
	self.main.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panelDark, corners = 16})
	end

	self.hint = self.main:Add("DLabel")
	self.hint:Dock(TOP)
	self.hint:DockMargin(14, 12, 14, 4)
	self.hint:SetTall(36)
	self.hint:SetWrap(true)
	self.hint:SetFont("ixSf2eSmall")
	self.hint:SetTextColor(C.textDim)

	self.filters = self.main:Add("DPanel")
	self.filters:Dock(TOP)
	self.filters:DockMargin(14, 0, 14, 6)
	self.filters:SetTall(30)
	self.filters:SetVisible(false)
	self.filters.Paint = function() end

	UI.InstallSearchBar(self, self.main)

	self.scroll = UI.Scroll(self.main)
	self.scroll:Dock(FILL)
	self.scroll:DockMargin(14, 4, 8, 12)

	self.footer = self:Add("DPanel")
	self.footer:Dock(BOTTOM)
	self.footer:SetTall(64)
	self.footer:DockMargin(18, 8, 18, 14)
	self.footer.Paint = function(_, w, h)
		UI.PaintInset(w, h)
	end

	self.chips = self.footer:Add("DPanel")
	self.chips:Dock(FILL)
	self.chips:DockMargin(10, 0, 10, 0)
	self.chips.Paint = function() end

	self.nextButton = UI.Button(self.footer, "Next", "primary", function()
		self:Advance(1)
	end)
	self.nextButton:Dock(RIGHT)
	self.nextButton:SetWide(150)
	self.nextButton:DockMargin(6, 13, 10, 13)

	self.backButton = UI.Button(self.footer, "Back", "ghost", function()
		self:Advance(-1)
	end)
	self.backButton:Dock(RIGHT)
	self.backButton:SetWide(110)
	self.backButton:DockMargin(6, 13, 0, 13)
end

function PANEL:SetCatalog(catalog)
	self.catalog = catalog or {}
	self.delta = self.catalog.delta or {}
	self.draft = copyDraft(self.catalog.base or {})
	self.draft.level = math.Clamp(math.floor(tonumber(self.catalog.toLevel) or (self.draft.level + 1)), 1, 20)

	self.baseBoosts = rpg.CopyTable((self.catalog.base or {}).boosts, {})
	self.baseSkills = rpg.NormalizeSkillRankMap((self.catalog.base or {}).skillRanks)
	self.lockedFeats = {}
	self.baseFeatCounts = {}

	for _, featId in ipairs(istable((self.catalog.base or {}).feats) and self.catalog.base.feats or {}) do
		self.lockedFeats[featId] = true
		self.baseFeatCounts[featId] = (self.baseFeatCounts[featId] or 0) + 1
	end

	-- Clamp languages to admin floors so cost calculation is correct.
	if (rpg and rpg.ClampLanguageAllocToAdminFloors and self.draft.languages) then
		self.draft.languages = rpg.ClampLanguageAllocToAdminFloors(self.draft.languages, self:GetLanguageAdminFloors())
	end

	self._languagesOffered = false
	self.steps = self:BuildStepList()
	self.step = 1
	self:Rebuild()
end

function PANEL:GetLanguagePool()
	local character = LocalPlayer():GetCharacter()

	if (rpg.GetLanguagePointPoolForDraft) then
		return rpg.GetLanguagePointPoolForDraft(character, self.draft and self.draft.feats, self.draft)
	end

	local pool = rpg.GetLanguagePointPoolForFeatIds and rpg.GetLanguagePointPoolForFeatIds(self.draft and self.draft.feats)
		or math.max(0, math.floor(tonumber(ix.config.Get("havenRpgCreationPointsLanguage", 300)) or 300))

	if (rpg.GetAttributeChoiceBonusesFromDraft and self.draft) then
		pool = pool + (rpg.GetAttributeChoiceBonusesFromDraft(self.draft).languagePoints or 0)
	end

	return math.max(0, math.floor(pool))
end

function PANEL:GetLanguageAdminFloors()
	local character = LocalPlayer():GetCharacter()

	return rpg.GetLanguageAdminFloorMap and rpg.GetLanguageAdminFloorMap(character) or {}
end

function PANEL:GetLanguageSpent()
	return math.floor(rpg.LanguagePoolCostTotal
		and rpg.LanguagePoolCostTotal(self.draft and self.draft.languages or {}, self:GetLanguageAdminFloors())
		or 0)
end

function PANEL:ShouldOfferLanguages()
	return self:GetLanguagePool() > self:GetLanguageSpent()
end

function PANEL:BuildStepList()
	local delta = self.delta or {}
	local steps = {}

	if ((delta.boosts or 0) > 0) then
		steps[#steps + 1] = {id = "attributes", label = "Attributes", hint = "Spend the boosts this level grants. INT trains skills, WIS adds lores, INT/WIS/CHA add language points."}
	end

	-- Skills when the level grants raises, or boosts can raise INT for more trains.
	if ((delta.skillIncreases or 0) > 0 or (delta.trainedSkills or 0) > 0 or (delta.boosts or 0) > 0) then
		steps[#steps + 1] = {id = "skills", label = "Skills", hint = "Raise ranks or train a new skill (INT boosts grant extra trains)."}
	end

	if ((delta.classFeats or 0) > 0 or (delta.skillFeats or 0) > 0
		or (delta.generalFeats or 0) > 0 or (delta.ancestryFeats or 0) > 0) then
		steps[#steps + 1] = {id = "feats", label = "Feats", hint = "Pick the feats unlocked at this level. Prior feats stay locked."}
	end

	if ((delta.lores or 0) > 0 or (delta.boosts or 0) > 0) then
		steps[#steps + 1] = {id = "lore", label = "Lore", hint = "Add a new lore specialty (WIS boosts grant extra picks)."}
	end

	-- Keep the step once offered so spending the pool to exactly full doesn't yank it mid-wizard.
	if (self:ShouldOfferLanguages() or self._languagesOffered or (delta.boosts or 0) > 0) then
		self._languagesOffered = true

		steps[#steps + 1] = {
			id = "languages",
			label = "Languages",
			hint = "Allocate language points (linguist feats, INT/WIS +25/boost, CHA +50/boost)."
		}
	end

	steps[#steps + 1] = {id = "review", label = "Review", hint = "Confirm these choices. This spends one Level Up."}

	return steps
end

function PANEL:SyncStepsToDraft()
	local previousId = (self.steps[self.step] or {}).id

	self.steps = self:BuildStepList()
	self.step = 1

	for i, step in ipairs(self.steps) do
		if (step.id == previousId) then
			self.step = i
			break
		end
	end
end

function PANEL:GetDelta()
	return self.delta or {}
end

--- Skill ranks you may raise this level-up (level grants + INT trains gained from new boosts).
function PANEL:GetSkillIncreaseAllowance()
	local delta = self:GetDelta()
	local baseDraft = self.catalog and self.catalog.base or {}
	local before = rpg.GetAttributeChoiceBonusesFromDraft and rpg.GetAttributeChoiceBonusesFromDraft(baseDraft) or {}
	local after = rpg.GetAttributeChoiceBonusesFromDraft and rpg.GetAttributeChoiceBonusesFromDraft(self.draft) or {}
	local intGain = math.max(0, (after.trainedSkills or 0) - (before.trainedSkills or 0))

	return (delta.skillIncreases or 0) + (delta.trainedSkills or 0) + intGain
end

--- New lore picks allowed this level-up (level grants + WIS lores from new boosts).
function PANEL:GetLoreAllowance()
	local delta = self:GetDelta()
	local baseDraft = self.catalog and self.catalog.base or {}
	local before = rpg.GetAttributeChoiceBonusesFromDraft and rpg.GetAttributeChoiceBonusesFromDraft(baseDraft) or {}
	local after = rpg.GetAttributeChoiceBonusesFromDraft and rpg.GetAttributeChoiceBonusesFromDraft(self.draft) or {}
	local wisGain = math.max(0, (after.lores or 0) - (before.lores or 0))

	return (delta.lores or 0) + wisGain
end

function PANEL:Advance(delta)
	if (delta > 0 and self.step >= #self.steps) then
		self:Submit()
		return
	end

	local nextStep = math.Clamp(self.step + delta, 1, #self.steps)

	if (nextStep != self.step) then
		self:ClearListSearch()
	end

	self.step = nextStep
	self:Rebuild()
end

function PANEL:Submit()
	local character = LocalPlayer():GetCharacter()
	local payload = {
		ancestry = self.draft.ancestry,
		heritage = self.draft.heritage,
		background = self.draft.background,
		customBackground = self.draft.customBackground,
		class = self.draft.class,
		subclass = self.draft.subclass,
		level = self.draft.level,
		boosts = self.draft.boosts,
		skillRanks = self.draft.skillRanks,
		lore = self.draft.lore,
		feats = self.draft.feats
	}

	-- Only write languages when this level-up offered a language step (unspent pool / new linguist).
	if (self._languagesOffered) then
		payload.languages = self.draft.languages or {}
	end

	local ok, err = rpg.ValidateLevelUpBuild(character, payload)

	if (!ok) then
		Derma_Message(tostring(err or "Level-up is incomplete."), "Cannot Confirm", "Close")
		return
	end

	net.Start("ixRpgLevelUpApply")
	net.WriteTable(payload)
	net.SendToServer()

	self:Remove()
end

function PANEL:AddHeader(label, accent)
	local header = self.scroll:Add("DPanel")

	header:Dock(TOP)
	header:SetTall(28)
	header:DockMargin(0, 4, 6, 6)
	header.Paint = function(_, w, h)
		UI.PaintSectionHeader(w, h, label, accent or C.brass)
	end
end

function PANEL:CountNewBoosts()
	local spent = 0

	for _, key in ipairs(rpg.ATTR_KEYS) do
		local before = math.max(0, math.floor(tonumber(self.baseBoosts[key]) or 0))
		local after = math.max(0, math.floor(tonumber(self.draft.boosts[key]) or 0))

		spent = spent + math.max(0, after - before)
	end

	return spent
end

function PANEL:CountNewSkillSpend()
	local resolved = rpg.ResolveDraftSkills(self.draft)
	local newlyTrained, increases = 0, 0

	for skillId, rank in pairs(resolved) do
		local before = math.max(0, math.floor(tonumber(self.baseSkills[skillId]) or 0))

		if (before <= 0 and rank >= rpg.RANK_TRAINED) then
			newlyTrained = newlyTrained + 1
		end

		increases = increases + math.max(0, rank - before)
	end

	return newlyTrained, increases
end

function PANEL:CountNewFeats()
	local remaining = table.Copy(self.baseFeatCounts or {})
	local fresh = {}

	for _, featId in ipairs(self.draft.feats or {}) do
		local baseCount = remaining[featId] or 0

		if (baseCount > 0) then
			remaining[featId] = baseCount - 1
		else
			fresh[#fresh + 1] = featId
		end
	end

	return rpg.CountDraftFeats({feats = fresh})
end

function PANEL:Rebuild()
	self:SyncStepsToDraft()

	local step = self.steps[self.step] or {id = "review", label = "Review", hint = ""}

	self.hint:SetText(string.format("Level %d → %d  |  %s",
		tonumber(self.catalog.fromLevel) or 1,
		tonumber(self.catalog.toLevel) or 2,
		step.hint or ""))
	self.scroll:Clear()
	self.chips:Clear()
	self.summaryScroll:Clear()
	self.filters:Clear()
	self.filters:SetVisible(false)
	self:UseListSearch(false)

	self.nextButton.sf2eText = self.step >= #self.steps and "Confirm Level Up" or "Next"
	self.nextButton.sf2eStyle = self.step >= #self.steps and "danger" or "primary"
	self.backButton:SetEnabled(self.step > 1)

	if (step.id == "attributes") then
		self:BuildAttributeStep()
	elseif (step.id == "skills") then
		self:BuildSkillStep()
	elseif (step.id == "feats") then
		self:BuildFeatStep()
	elseif (step.id == "lore") then
		self:BuildLoreStep()
	elseif (step.id == "languages") then
		self:BuildLanguageStep()
	else
		self:BuildReviewStep()
	end

	self:BuildSummary()
	self:BuildChips()
end

function PANEL:BuildChips()
	local delta = self:GetDelta()
	local bits = {
		{text = string.format("Level %d", self.draft.level), wide = 100},
		{text = string.format("%d pending", tonumber(self.catalog.pending) or 0), wide = 120}
	}

	if ((delta.boosts or 0) > 0) then
		bits[#bits + 1] = {
			text = string.format("Boosts %d/%d", self:CountNewBoosts(), delta.boosts),
			wide = 120
		}
	end

	if ((delta.skillIncreases or 0) > 0 or (delta.trainedSkills or 0) > 0 or (delta.boosts or 0) > 0) then
		local _, increases = self:CountNewSkillSpend()

		bits[#bits + 1] = {
			text = string.format("Skills %d/%d", increases, self:GetSkillIncreaseAllowance()),
			wide = 120
		}
	end

	local newFeats = self:CountNewFeats()
	local featTotal = (delta.classFeats or 0) + (delta.skillFeats or 0)
		+ (delta.generalFeats or 0) + (delta.ancestryFeats or 0)

	if (featTotal > 0) then
		local taken = (newFeats.class or 0) + (newFeats.skill or 0)
			+ (newFeats.general or 0) + (newFeats.ancestry or 0)

		bits[#bits + 1] = {
			text = string.format("Feats %d/%d", taken, featTotal),
			wide = 110
		}
	end

	if (self._languagesOffered) then
		bits[#bits + 1] = {
			text = string.format("Languages %d/%d", self:GetLanguageSpent(), self:GetLanguagePool()),
			wide = 150
		}
	end

	for _, bit in ipairs(bits) do
		local chip = self.chips:Add("DPanel")

		chip:Dock(LEFT)
		chip:SetWide(bit.wide or 120)
		chip:DockMargin(0, 16, 8, 16)
		chip.Paint = function(_, w, h)
			surface.SetDrawColor(C.panel)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.brassDim)
			surface.DrawOutlinedRect(0, 0, w, h)
			draw.SimpleText(bit.text, "ixSf2eTiny", w * 0.5, h * 0.5,
				C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end

function PANEL:BuildSummary()
	local classDef = rpg.ResolveClassDef and rpg.ResolveClassDef(self.draft.class) or rpg.classes.list[self.draft.class]
	local delta = self:GetDelta()

	local function line(label, value, accent)
		local row = self.summaryScroll:Add("DPanel")

		row:Dock(TOP)
		row:SetTall(22)
		row:DockMargin(0, 0, 4, 1)
		row.Paint = function(_, w, h)
			draw.SimpleText(label, "ixSf2eSmall", 4, h * 0.5, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(tostring(value), "ixSf2eSmallBold", w - 4, h * 0.5,
				accent or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	local head = self.summaryScroll:Add("DPanel")

	head:Dock(TOP)
	head:SetTall(28)
	head:DockMargin(0, 0, 4, 6)
	head.Paint = function(_, w, h)
		UI.PaintSectionHeader(w, h, "This Level", C.gold)
	end

	line("Advancing to", "Level " .. tostring(self.draft.level), C.gold)
	line("Class", classDef and classDef.name or self.draft.class or "?")
	line("New boosts", string.format("%d / %d", self:CountNewBoosts(), delta.boosts or 0))

	local _, increases = self:CountNewSkillSpend()

	line("Skill raises", tostring(increases))

	local newFeats = self:CountNewFeats()

	line("Class feats", string.format("%d / %d", newFeats.class or 0, delta.classFeats or 0))
	line("Skill feats", string.format("%d / %d", newFeats.skill or 0, delta.skillFeats or 0))
	line("General feats", string.format("%d / %d", newFeats.general or 0, delta.generalFeats or 0))
	line("Ancestry feats", string.format("%d / %d", newFeats.ancestry or 0, delta.ancestryFeats or 0))
end

function PANEL:BuildAttributeStep()
	local delta = self:GetDelta()
	local budget = rpg.GetBuildBudget(
		self.draft.level,
		self.draft.class,
		self.draft.background,
		self.draft.ancestry,
		self.draft.customBackground
	)
	local resolved = rpg.ResolveDraftAttributes(self.draft, budget)

	self:AddHeader(string.format("New Attribute Boosts  (%d available, cap +%d)",
		delta.boosts or 0, budget.attributeCap), C.brass)

	for _, key in ipairs(rpg.ATTR_KEYS) do
		local row = self.scroll:Add("DPanel")
		local locked = math.max(0, math.floor(tonumber(self.baseBoosts[key]) or 0))

		row:Dock(TOP)
		row:SetTall(34)
		row:DockMargin(0, 0, 6, 3)
		row.Paint = function(me, w, h)
			surface.SetDrawColor(me:IsHovered() and C.panelLight or C.panel)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.brassDim.r, C.brassDim.g, C.brassDim.b, 90)
			surface.DrawOutlinedRect(0, 0, w, h)

			draw.SimpleText(attributeName(key), "ixSf2eBody", 12, h * 0.5,
				C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

			local spent = math.max(0, math.floor(tonumber(self.draft.boosts[key]) or 0))

			draw.SimpleText(string.format("%d boosts", spent), "ixSf2eTiny", w - 88, h * 0.5,
				C.textFaint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(string.format("%+d", resolved[key]), "ixSf2eBodyBold", w - 160, h * 0.5,
				C.gold, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		local plus = UI.Button(row, "+", "primary", function()
			if (self:CountNewBoosts() >= (delta.boosts or 0)) then
				return
			end

			if (resolved[key] >= budget.attributeCap) then
				return
			end

			self.draft.boosts[key] = (tonumber(self.draft.boosts[key]) or 0) + 1
			self:Rebuild()
		end)

		plus:Dock(RIGHT)
		plus:SetWide(34)
		plus:DockMargin(2, 4, 8, 4)

		local minus = UI.Button(row, "-", "ghost", function()
			local current = math.floor(tonumber(self.draft.boosts[key]) or 0)

			if (current <= locked) then
				return
			end

			self.draft.boosts[key] = current - 1
			self:Rebuild()
		end)

		minus:Dock(RIGHT)
		minus:SetWide(34)
		minus:DockMargin(2, 4, 0, 4)
	end
end

function PANEL:BuildSkillStep()
	local delta = self:GetDelta()
	local resolved = rpg.ResolveDraftSkills(self.draft)

	local _, increases = self:CountNewSkillSpend()

	self:AddHeader(string.format("Skills  (%d/%d raises, cap %s)",
		increases, self:GetSkillIncreaseAllowance(), rpg.RANK_NAMES[delta.maxSkillRank or 1]), C.azure)

	for _, entry in ipairs(sortedList(rpg.skills.list)) do
		local skillId = entry.id
		local rank = resolved[skillId] or 0
		local locked = math.max(0, math.floor(tonumber(self.baseSkills[skillId]) or 0))

		local row = self.scroll:Add("DPanel")

		row:Dock(TOP)
		row:SetTall(34)
		row:DockMargin(0, 0, 6, 3)
		row.Paint = function(me, w, h)
			surface.SetDrawColor(me:IsHovered() and C.panelLight or C.panel)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.brassDim.r, C.brassDim.g, C.brassDim.b, 90)
			surface.DrawOutlinedRect(0, 0, w, h)

			UI.PaintRankPips(10, (h - 7) * 0.5, rank)

			draw.SimpleText(entry.def.name or skillId, "ixSf2eBody", 58, h * 0.5,
				C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(rpg.RANK_NAMES[rank], "ixSf2eSmallBold", w - 92, h * 0.5,
				UI.rankColors[rank] or C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		UI.SetTooltip(row, entry.def.description)

		local plus = UI.Button(row, "+", "primary", function()
			if (rank >= (delta.maxSkillRank or rpg.RANK_TRAINED)) then
				return
			end

			local _, increases = self:CountNewSkillSpend()

			if (increases >= self:GetSkillIncreaseAllowance()) then
				return
			end

			self.draft.skillRanks[skillId] = rank + 1
			self:Rebuild()
		end)

		plus:Dock(RIGHT)
		plus:SetWide(34)
		plus:DockMargin(2, 4, 8, 4)

		local minus = UI.Button(row, "-", "ghost", function()
			local current = math.floor(tonumber(self.draft.skillRanks[skillId]) or rank or 0)

			if (current <= locked) then
				return
			end

			if (current - 1 <= locked) then
				self.draft.skillRanks[skillId] = locked > 0 and locked or nil
			else
				self.draft.skillRanks[skillId] = current - 1
			end

			self:Rebuild()
		end)

		minus:Dock(RIGHT)
		minus:SetWide(34)
		minus:DockMargin(2, 4, 0, 4)
	end
end

function PANEL:AddNotice(text)
	local notice = self.scroll:Add("DLabel")

	notice:Dock(TOP)
	notice:SetTall(28)
	notice:DockMargin(0, 4, 6, 4)
	notice:SetFont("ixSf2eSmall")
	notice:SetTextColor(C.textDim)
	notice:SetText(text)

	return notice
end

function PANEL:BuildFeatStep()
	self:UseListSearch(true)

	local delta = self:GetDelta()
	local limits = {
		class = delta.classFeats or 0,
		skill = delta.skillFeats or 0,
		general = delta.generalFeats or 0,
		ancestry = delta.ancestryFeats or 0,
		archetype = delta.classFeats or 0
	}
	local counts = self:CountNewFeats()
	local freeArchetypes = ix.config.Get("havenRpgFreeArchetypes", false)
	local resolvedSkills = rpg.ResolveDraftSkills(self.draft)
	local character = LocalPlayer():GetCharacter()
	local draftFeats = table.Copy(self.draft.feats)

	draftFeats.level = self.draft.level
	draftFeats.ancestry = self.draft.ancestry

	local allRows = {}

	for _, entry in ipairs(sortedList(rpg.feats.list, rpg.FEAT_ID_ALIASES)) do
		local feat = entry.def

		if ((tonumber(feat.level) or 1) <= self.draft.level) then
			local taken = table.HasValue(self.draft.feats, entry.id)
			local locked = self.lockedFeats[entry.id] == true
			local ok, reason = rpg.CheckFeatPrereqs(character, entry.id, draftFeats, resolvedSkills, self.draft.class)
			local repeatable = rpg.IsRepeatableProfFeat and rpg.IsRepeatableProfFeat(feat) or false

			allRows[#allRows + 1] = {
				id = entry.id,
				entry = entry,
				feat = feat,
				kind = feat.kind or "general",
				title = feat.name,
				body = feat.description,
				taken = taken,
				locked = locked,
				ok = ok,
				reason = reason,
				canTake = ok and (repeatable or (!taken and !locked)),
				repeatable = repeatable,
				craft = UI.IsCraftLadderFeat(entry.id, feat)
			}
		end
	end

	local function attentionCount(kindId)
		local spent

		if (kindId == "archetype") then
			spent = freeArchetypes and (counts.archetype or 0) or (counts.class or 0)
		else
			spent = counts[kindId] or 0
		end

		local open = math.max(0, (limits[kindId] or 0) - spent)

		if (open < 1) then
			return 0
		end

		local available = 0

		for _, row in ipairs(allRows) do
			if (row.kind == kindId and row.canTake) then
				available = available + 1
			end
		end

		return math.min(open, available)
	end

	self.filters:SetVisible(true)
	self.filters:SetTall(32)

	for _, kind in ipairs(FEAT_KINDS) do
		local button = UI.Button(self.filters, kind.label, self.featFilter == kind.id and "primary" or "ghost", function()
			self.featFilter = kind.id
			self:Rebuild()
		end)

		button:Dock(LEFT)
		button:SetWide(132)
		button:SetTall(28)
		button:DockMargin(0, 2, 6, 0)
		UI.AttachAttention(button, attentionCount(kind.id))
	end

	local kindLabel = self.featFilter:sub(1, 1):upper() .. self.featFilter:sub(2)
	local spentForHeader = self.featFilter == "archetype"
		and (freeArchetypes and (counts.archetype or 0) or (counts.class or 0))
		or (counts[self.featFilter] or 0)

	self:AddHeader(string.format("%s Feats  (%d of %d new)",
		kindLabel, spentForHeader, limits[self.featFilter] or 0), C.violet)

	if (self.featFilter == "archetype") then
		local notice = self.scroll:Add("DLabel")

		notice:Dock(TOP)
		notice:SetTall(36)
		notice:DockMargin(0, 0, 6, 6)
		notice:SetWrap(true)
		notice:SetText(freeArchetypes
			and "Free archetype slots. Class dedications (Soldier, Operative, Envoy, Civilian, Resonant) unlock multiclass options."
			or "Multiclass: dedications spend this level's class feat slots. Available from level 2.")
		notice:SetTextColor(Color(200, 190, 170))
		notice:SetFont("ixSmallFont")
	end

	local rows = {}

	for _, row in ipairs(allRows) do
		if (row.kind == self.featFilter) then
			row.subtitle = string.format("Level %d%s%s", tonumber(row.feat.level) or 1,
				row.locked and "  |  owned" or "",
				(!row.ok and !row.taken) and ("  |  " .. tostring(row.reason)) or "")
			rows[#rows + 1] = row
		end
	end

	local ordered = UI.OrderedPicks(self.listQuery, rows)

	if (#rows == 0) then
		self:AddNotice("No feats of this kind are available at your level yet.")
	elseif (#ordered == 0) then
		self:AddNotice("No matches.")
	end

	for _, row in ipairs(ordered) do
		local entry = row.entry
		local feat = row.feat
		local taken = row.taken
		local locked = row.locked
		local ok = row.ok
		local reason = row.reason

		local card = UI.Card(self.scroll, {
			title = feat.name,
			subtitle = string.format("Level %d%s%s", tonumber(feat.level) or 1,
				locked and "  |  owned" or "",
				(!ok and !taken) and ("  |  " .. tostring(reason)) or ""),
			body = feat.description,
			accent = C.violet,
			locked = locked or (!ok and !taken),
			tall = 82,
			onClick = function()
				local repeatable = rpg.IsRepeatableProfFeat and rpg.IsRepeatableProfFeat(feat) or false

				if (locked and !repeatable) then
					return
				end

				if (taken and !repeatable) then
					table.RemoveByValue(self.draft.feats, entry.id)
					self:Rebuild()
					return
				end

				if (!ok) then
					return
				end

				local atCap = false

				if (self.featFilter == "archetype") then
					atCap = !rpg.CanSpendArchetypeFeatSlot(counts, limits.class)
				else
					atCap = (counts[self.featFilter] or 0) >= (limits[self.featFilter] or 0)
				end

				-- Repeatable feats: extra copies beyond the base build are
				-- draft picks, so clicking removes one instead of stacking.
				if (repeatable) then
					local draftCount = 0

					for _, fid in ipairs(self.draft.feats or {}) do
						if (fid == entry.id) then
							draftCount = draftCount + 1
						end
					end

					local baseCount = (self.baseFeatCounts or {})[entry.id] or 0

					if (draftCount > baseCount) then
						table.RemoveByValue(self.draft.feats, entry.id)
						self:Rebuild()
						return
					end
				end

				if (atCap) then
					return
				end

				self.draft.feats[#self.draft.feats + 1] = entry.id
				self:Rebuild()
			end
		})

		card:Dock(TOP)
		card:DockMargin(0, 0, 6, 4)
		card.sf2eSelected = taken
	end
end

function PANEL:BuildLoreStep()
	self:UseListSearch(true)

	local delta = self:GetDelta()

	self:AddHeader(string.format("Lore  (%d new allowed)", self:GetLoreAllowance()), C.verdigris)

	local rows = {}

	for _, entry in ipairs(sortedList(rpg.lores.list)) do
		local loreId = entry.id

		if (rpg.IsPlayerSelectableLore and !rpg.IsPlayerSelectableLore(loreId)) then
			continue
		end

		local owned = math.max(0, math.floor(tonumber((self.draft.lore or {})[loreId]) or 0)) > 0
		local baseOwned = math.max(0, math.floor(tonumber(((self.catalog.base or {}).lore or {})[loreId]) or 0)) > 0
		local originOk, originReason = true, nil

		if (rpg.IsLoreAllowedForOrigin) then
			local bioTier = tonumber(self.catalog.bioTier) or 0

			originOk, originReason = rpg.IsLoreAllowedForOrigin(
				loreId, self.draft.ancestry, self.draft.heritage, self.draft.background, bioTier,
				self.catalog.bioAttuned == true)
		end

		local body = entry.def.description

		if (!originOk and originReason) then
			body = tostring(originReason) .. (body and body != "" and ("\n\n" .. body) or "")
		end

		local isLocked = baseOwned or (!originOk and !owned)
		local title = entry.def.name or loreId
		local subtitle = baseOwned and "Owned" or (owned and "Selected" or (!originOk and "Locked" or "Available"))
		local pickedId = loreId
		local wasOwned = owned
		local wasBase = baseOwned
		local allowed = originOk

		rows[#rows + 1] = {
			id = pickedId,
			title = title,
			subtitle = subtitle,
			body = body,
			taken = wasOwned or wasBase,
			canTake = !isLocked and !wasOwned,
			draw = function()
				local card = UI.Card(self.scroll, {
					title = title,
					subtitle = subtitle,
					body = body,
					accent = C.verdigris,
					locked = isLocked,
					tall = 64,
					onClick = function()
						if (wasBase or !allowed) then
							return
						end

						if (wasOwned) then
							self.draft.lore[pickedId] = nil
							self:Rebuild()
							return
						end

						local count = 0

						for id, rank in pairs(self.draft.lore or {}) do
							local before = math.max(0, math.floor(tonumber(((self.catalog.base or {}).lore or {})[id]) or 0))

							if (before <= 0 and (tonumber(rank) or 0) > 0) then
								count = count + 1
							end
						end

						if (count >= self:GetLoreAllowance()) then
							return
						end

						self.draft.lore[pickedId] = rpg.RANK_TRAINED
						self:Rebuild()
					end
				})

				card:Dock(TOP)
				card:DockMargin(0, 0, 6, 3)
				card.sf2eSelected = wasOwned
			end
		}
	end

	local ordered = UI.OrderedPicks(self.listQuery, rows)

	if (#rows > 0 and #ordered == 0) then
		self:AddNotice("No matches.")
	end

	for _, row in ipairs(ordered) do
		row.draw()
	end
end

function PANEL:BuildLanguageStep()
	self.draft.languages = istable(self.draft.languages) and self.draft.languages or {}

	local pool = self:GetLanguagePool()
	local spent = self:GetLanguageSpent()

	self:AddHeader(string.format("Languages  (%d / %d points)", spent, pool), C.azure)

	UI.PopulateLanguageSpendList(self.scroll, self.draft.languages, {
		adminFloors = self:GetLanguageAdminFloors(),
		onChanged = function()
			if (IsValid(self.chips)) then
				self.chips:Clear()
				self:BuildChips()
			end
		end
	})
end

function PANEL:BuildReviewStep()
	self:AddHeader("Confirm Level Up", C.gold)

	local lockNote = "Your choices such as origin and other previous picks will be locked on further level ups. You will require a respec to change them; please choose wisely, my Babylonian friend."
	local note = self.scroll:Add("DPanel")

	note:Dock(TOP)
	note:SetTall(118)
	note:DockMargin(0, 4, 6, 8)
	note.Paint = function(_, w, h)
		surface.SetDrawColor(C.panel)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.brassDim)
		surface.DrawOutlinedRect(0, 0, w, h)

		draw.SimpleText(string.format("Apply choices for level %d.", self.draft.level),
			"ixSf2eBody", 14, 22, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local lines = UI.WrapText(lockNote, "ixSf2eSmall", math.max(40, w - 28))
		local y = 46

		for i = 1, #lines do
			draw.SimpleText(lines[i], "ixSf2eSmall", 14, y, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			y = y + 16
		end
	end

	if (self._languagesOffered) then
		self:AddHeader(string.format("Languages  %d / %d", self:GetLanguageSpent(), self:GetLanguagePool()), C.azure)
	end
end

vgui.Register("ixSf2eLevelUpMenu", PANEL, "DFrame")

net.Receive("ixRpgLevelUpOpen", function()
	local snapshot = net.ReadTable()

	if (IsValid(rpg._levelUpMenu)) then
		rpg._levelUpMenu:Remove()
	end

	rpg._levelUpMenu = vgui.Create("ixSf2eLevelUpMenu")
	rpg._levelUpMenu:SetCatalog(snapshot)
end)
