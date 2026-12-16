if (!CLIENT) then return end

-- /respec: the SF2e character builder. Steps down the top rail, selection cards
-- on the left, a live sheet preview on the right, and a spend budget along the bottom.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI.colors

local STEPS = {"Origin", "Background", "Class", "Attributes", "Skills", "Feats", "Lore", "Languages", "Review"}

local STEP_HINTS = {
	"Your origin essentially describes your most dominant biology and the major organization that informed and indoctrinated your upbringing. It is the most basic information about your character.",
	"Your background determines, in your opinion, the most defining trait of your early days, months, or years (depending on your ancestry.) Perhaps this means that the most interesting part of your history is that you have no history, and thus you are a Fresh Manufacture. Perhaps a piece of something from your past or your template leans you in another direction... simply bear in mind that your choice of background will affect your available lore selection later.",
	"Your class and subclass. The most important function of a class is to determine your capabilities in combat to the fairest degree possible, partially based on your level. All organics begin at level one, while inorganics are allowed to level up to three at the start. Civilians are squishy and ill-suited for purpose-built fighters, while Envoys and Operatives stand somewhere in the middle. Soldiers have generally devoted themselves to warfighting or combat to some degree, and Resonants have devoted themselves to the study of the strange nature of the cosmos and the song of everything. To be fully devoted to resonance, one must be attuned to bioresonance.",
	"Here, you must allocate boosts to represent the raw characteristics that you shine at. Some bonuses are granted by your origin or other sources, but most individuals are free to place several in whatever they wish within limits. Intelligence grants extra trained skills (+1 per boost, −1 if net INT is negative) and +25 language points per boost. Wisdom grants +1 lore pick and +25 language points per boost. Charisma grants +50 language points per boost. Choose wisely.",
	"Your skills determine your worth outside battle. The maximum level of training is determined by your level, so do not be alarmed if you are limited at the start. New maximums for training levels unlock at levels 2, 7, and 15. Training levels are Untrained, Trained, Expert, Master, and Legendary. Intelligence boosts expand how many skills you can train.",
	"Feats shape details about your capabilities and the focus of your life. There are several categories of feats, and most crafting related feats are listed under skill feats. Crafting feats, as well as certain other feats that can be taken multiple times, are listed as Basic, Advanced, and Master. In order to take an Advanced or Master feat, you must first take the Basic or Advanced tier, respectively. Archetypes are how multiclassing is accomplished, as you may sacrifice feats to unlock abilities and bonuses from classes other than your own.",
	"Lores represent areas of narrow and niche expertise that may be sparsely represented in general. Astronavigation is one such example, as while piloting and driving is not the rarest skill, being able to navigate a vessel through the stars is not something that is commonly taught by any academy without specialized training. Backgrounds are prerequisites to certain lores, of which there are three categories: Common, Scholastic, and Forbidden. Wisdom boosts grant additional lore picks.",
	"Spend your language point pool across the tongues you know. Linguist feats, Intelligence (+25 per boost), Wisdom (+25 per boost), and Charisma (+50 per boost) increase the pool. You do not have to spend every point now.",
	"This is the final page before you finalize this version of your character. Please bear in mind that if you selected a custom background or custom lore, it is best practice to ask for an admin to look over your choices and confer with you—in the latter case, it is required. Since you do not have to build your sheet or respec your character before you can passive roleplay, it is requested that you open a lore ticket on the discord to discuss custom lores and backgrounds. If you made a small mistake or require an adjustment, staff can permit a respec or change small details about your character within reason."
}

--- Registry as a name-sorted array of `{id, def}` pairs.
--- `aliasMap` (optional) skips legacy alias keys so renamed entries aren't listed twice.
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

local PANEL = {}

function PANEL:Init()
	self:SetSize(math.min(ScrW() * 0.86, 1480), math.min(ScrH() * 0.9, 940))
	self:Center()
	self:MakePopup()

	UI.SkinFrame(self, "Character Builder", "A Starfinder 2e inspired system; created by Haven.")

	self.step = 1
	self.draft = {
		ancestry = nil,
		heritage = nil,
		background = nil,
		customBackground = {
			name = "",
			description = "",
			boosts = {},
			skills = {}
		},
		class = nil,
		subclass = nil,
		level = 1,
		boosts = {},
		skillRanks = {},
		lore = {},
		feats = {},
		languages = {}
	}
	self.featFilter = "class"

	self.rail = UI.StepRail(self, STEPS)
	self.rail:Dock(TOP)
	self.rail:DockMargin(18, 70, 18, 6)

	self.body = self:Add("DPanel")
	self.body:Dock(FILL)
	self.body:DockMargin(18, 0, 18, 0)
	self.body.Paint = function() end

	self.summary = self.body:Add("DPanel")
	self.summary:Dock(RIGHT)
	self.summary:SetWide(340)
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
	self.hint:SetTall(20)
	self.hint:SetFont("ixSf2eSmall")
	self.hint:SetTextColor(C.textDim)
	self.hint:SetWrap(true)
	self.hint:SetAutoStretchVertical(true)
	self.hint:SetContentAlignment(7)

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

--- Feed the server catalog in. Locks and level come from here; every definition
--- registry is already shared, so the wizard reads those directly.
function PANEL:SetCatalog(catalog)
	self.catalog = catalog or {}
	self.draft.level = math.Clamp(math.floor(tonumber(self.catalog.level) or 1), 1, 20)

	local current = self.catalog.currentBuild

	if (istable(current)) then
		self.draft.ancestry = current.ancestry
		self.draft.heritage = current.heritage
		self.draft.background = current.background
		self.draft.class = current.class
		self.draft.subclass = isstring(current.subclass) and current.subclass != "" and current.subclass or nil
		self.draft.boosts = table.Copy(istable(current.boosts) and current.boosts or {})
		self.draft.skillRanks = table.Copy(istable(current.skillRanks) and current.skillRanks or {})
		self.draft.lore = table.Copy(istable(current.lore) and current.lore or {})
		self.draft.feats = table.Copy(istable(current.feats) and current.feats or {})

		-- Prefer the stored build level so skill caps match (Legendary at 15+) during force respec.
		if (tonumber(current.level)) then
			self.draft.level = math.max(self.draft.level,
				math.Clamp(math.floor(tonumber(current.level) or 1), 1, 20))
		end
	end

	if (self.catalog.ancestryLock) then
		if (self.draft.ancestry != self.catalog.ancestryLock) then
			self.draft.heritage = nil
		end

		self.draft.ancestry = self.catalog.ancestryLock
	end

	if (self.catalog.heritageLock and !self.catalog.heritageUnlock) then
		self.draft.heritage = self.catalog.heritageLock
	end

	if (istable(self.catalog.customBackground)) then
		self.draft.customBackground = rpg.SanitizeCustomBackground(self.catalog.customBackground)
	end

	local character = LocalPlayer():GetCharacter()

	if (character and character.GetLanguageFluencyMap) then
		self.draft.languages = table.Copy(character:GetLanguageFluencyMap() or {})
	else
		self.draft.languages = {}
	end

	-- Clamp languages to admin floors so cost calculation is correct.
	if (rpg and rpg.ClampLanguageAllocToAdminFloors) then
		self.draft.languages = rpg.ClampLanguageAllocToAdminFloors(self.draft.languages, self:GetLanguageAdminFloors())
	end

	self:Rebuild()
end

function PANEL:GetBudget()
	local budget = rpg.GetBuildBudget(
		self.draft.level,
		self.draft.class,
		self.draft.background,
		self.draft.ancestry,
		self.draft.customBackground
	)

	if (rpg.ApplyAttributeChoiceBonusesToBudget) then
		rpg.ApplyAttributeChoiceBonusesToBudget(budget, self.draft)
	end

	return budget
end

function PANEL:Advance(delta)
	if (delta > 0 and self.step >= #STEPS) then
		self:Submit()
		return
	end

	local nextStep = math.Clamp(self.step + delta, 1, #STEPS)

	if (nextStep != self.step) then
		self:ClearListSearch()
	end

	self.step = nextStep
	self:Rebuild()
end

function PANEL:Submit()
	local ok, err = rpg.ValidateSf2eBuild(LocalPlayer():GetCharacter(), self.draft)

	if (!ok) then
		Derma_Message(tostring(err or "Build is incomplete."), "Cannot Confirm", "Close")
		return
	end

	net.Start("ixRpgRespecApply")
	net.WriteBool(false)
	net.WriteTable({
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
		feats = self.draft.feats,
		languages = self.draft.languages or {}
	})
	net.SendToServer()

	self:Remove()
end

function PANEL:Rebuild()
	self.rail.sf2eCurrent = self.step

	local hintText = STEP_HINTS[self.step] or ""

	if (hintText != "") then
		self.hint:SetText(hintText)
		self.hint:SetWrap(true)
		self.hint:SetAutoStretchVertical(true)
		self.hint:DockMargin(14, 12, 14, 4)
		self.hint:SetVisible(true)

		-- Size after text so long hints wrap instead of truncating with "...".
		local hintWidth = math.max(120, self.main:GetWide() - 28)

		if (hintWidth < 200) then
			hintWidth = math.max(200, math.min(ScrW() * 0.86, 1480) - 18 - 340 - 12 - 28)
		end

		surface.SetFont("ixSf2eSmall")
		local _, lineH = surface.GetTextSize("Ay")
		local lines = UI.WrapText(hintText, "ixSf2eSmall", hintWidth)
		local lineCount = math.max(1, #lines)

		self.hint:SetTall(math.max(lineH + 2, lineCount * lineH + 6))
	else
		self.hint:SetText("")
		self.hint:SetTall(0)
		self.hint:DockMargin(0, 0, 0, 0)
		self.hint:SetVisible(false)
	end

	self.scroll:Clear()
	self.chips:Clear()
	self.summaryScroll:Clear()
	self.filters:Clear()
	self.filters:SetVisible(false)
	self:UseListSearch(false)

	self.nextButton.sf2eText = self.step >= #STEPS and "Confirm Sheet" or "Next"
	self.nextButton.sf2eStyle = self.step >= #STEPS and "danger" or "primary"
	self.backButton:SetEnabled(self.step > 1)

	local builders = {
		self.BuildOriginStep,
		self.BuildBackgroundStep,
		self.BuildClassStep,
		self.BuildAttributeStep,
		self.BuildSkillStep,
		self.BuildFeatStep,
		self.BuildLoreStep,
		self.BuildLanguageStep,
		self.BuildReviewStep
	}

	builders[self.step](self)
	self:BuildBudgetChips()
	self:BuildSummary()
end

--- Section heading inside the left scroll.
function PANEL:AddHeader(label, accent)
	local header = self.scroll:Add("DPanel")

	header:Dock(TOP)
	header:SetTall(30)
	header:DockMargin(0, 8, 6, 6)
	header.Paint = function(_, w, h)
		UI.PaintSectionHeader(w, h, label, accent)
	end

	return header
end

function PANEL:AddCard(data)
	local card = UI.Card(self.scroll, data)

	card:Dock(TOP)
	card:DockMargin(0, 0, 6, 4)

	return card
end

-- Step 1: ancestry and heritage --------------------------------------------------

function PANEL:BuildOriginStep()
	self:UseListSearch(true)
	self:AddHeader("Ancestry", C.brass)

	local locked = self.catalog.ancestryLock
	local rows = {}

	for _, entry in ipairs(sortedList(rpg.ancestries.list)) do
		local picked = entry
		local isLocked = locked != nil and locked != picked.id
		local selected = self.draft.ancestry == picked.id
		local subtitle = string.format("%d HP  |  Speed %d ft  |  %s",
			tonumber(picked.def.hitPoints) or 8,
			tonumber(picked.def.speed) or 25,
			string.upper(picked.def.size or "medium"))

		rows[#rows + 1] = {
			id = picked.id,
			title = picked.def.name,
			subtitle = subtitle,
			body = picked.def.description,
			taken = selected,
			canTake = !isLocked and !selected,
			draw = function()
				local card = self:AddCard({
					title = picked.def.name,
					subtitle = subtitle,
					body = picked.def.description,
					accent = C.brass,
					locked = isLocked,
					onClick = function()
						if (isLocked) then
							return
						end

						self.draft.ancestry = picked.id
						self.draft.heritage = nil

						if (self.draft.background and rpg.IsBackgroundAllowedForOrigin
							and !rpg.IsBackgroundAllowedForOrigin(
								self.draft.background, self.draft.ancestry, self.draft.heritage,
								self.draft.customBackground, tonumber(self.catalog.bioTier) or 0,
								self.catalog.bioAttuned == true)) then
							self.draft.background = nil
						end

						self:Rebuild()
					end
				})

				card.sf2eSelected = selected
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

	if (!self.draft.ancestry) then
		if (self.catalog.ancestryLock == nil and self.catalog.helixClass) then
			self:AddNotice("Could not lock ancestry from Helix class '" .. tostring(self.catalog.helixClass) .. "'. Contact staff.")
		end

		return
	end

	self:AddHeader("Heritage", C.verdigris)

	local heritageLock = (!self.catalog.heritageUnlock) and self.catalog.heritageLock or nil
	local heritageRows = {}

	for _, entry in ipairs(sortedList(rpg.heritages.list)) do
		if (entry.def.ancestry == nil or entry.def.ancestry == self.draft.ancestry) then
			local picked = entry
			local isLocked = heritageLock != nil and heritageLock != picked.id
			local selected = self.draft.heritage == picked.id
			local subtitle = picked.def.speed and string.format("Speed %d ft", picked.def.speed)
				or (picked.def.hitPointsBonus and string.format("%+d HP", picked.def.hitPointsBonus) or nil)

			heritageRows[#heritageRows + 1] = {
				id = picked.id,
				title = picked.def.name,
				subtitle = subtitle,
				body = picked.def.description,
				taken = selected,
				canTake = !isLocked and !selected,
				draw = function()
					local card = self:AddCard({
						title = picked.def.name,
						subtitle = subtitle,
						body = picked.def.description,
						accent = C.verdigris,
						locked = isLocked,
						onClick = function()
							if (isLocked) then
								return
							end

							self.draft.heritage = picked.id

							if (self.draft.class and rpg.IsClassAllowedForHeritage
								and !rpg.IsClassAllowedForHeritage(self.draft.heritage, self.draft.class)) then
								self.draft.class = nil
								self.draft.subclass = nil
							end

							if (self.draft.background and rpg.IsBackgroundAllowedForOrigin
								and !rpg.IsBackgroundAllowedForOrigin(
									self.draft.background, self.draft.ancestry, self.draft.heritage,
									self.draft.customBackground, tonumber(self.catalog.bioTier) or 0,
									self.catalog.bioAttuned == true)) then
								self.draft.background = nil
							end

							self:Rebuild()
						end
					})

					card.sf2eSelected = selected
				end
			}
		end
	end

	local orderedHeritages = UI.OrderedPicks(self.listQuery, heritageRows)

	if (#heritageRows == 0) then
		self:AddNotice("No heritages are registered for this ancestry.")
	elseif (#orderedHeritages == 0) then
		self:AddNotice("No matches.")
	end

	for _, row in ipairs(orderedHeritages) do
		row.draw()
	end
end

function PANEL:AddNotice(text)
	local notice = self.scroll:Add("DPanel")

	notice:Dock(TOP)
	notice:SetTall(36)
	notice:DockMargin(0, 4, 6, 4)
	notice.Paint = function(_, w, h)
		UI.PaintInset(w, h)
		draw.SimpleText(text, "ixSf2eSmall", 12, h * 0.5, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	return notice
end

-- Step 2: background -------------------------------------------------------------

local function comboOptionLabel(value, kind)
	if (kind == "attr") then
		local def = ix.attributes.list[value]

		return def and def.name or string.upper(value or "")
	end

	local def = rpg.skills.list[value]

	return def and def.name or tostring(value or "")
end

function PANEL:BuildCustomBackgroundEditor()
	self.draft.customBackground = rpg.SanitizeCustomBackground(self.draft.customBackground)

	local box = self.scroll:Add("DPanel")
	box:Dock(TOP)
	box:SetTall(320)
	box:DockMargin(0, 4, 6, 10)
	box.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel, corners = 12})
	end

	local pad = box:Add("DPanel")
	pad:Dock(FILL)
	pad:DockMargin(12, 10, 12, 10)
	pad.Paint = function() end

	local function addLabeledEntry(label, tall, multiline)
		local row = pad:Add("DPanel")
		row:Dock(TOP)
		row:SetTall(tall)
		row:DockMargin(0, 0, 0, 6)
		row.Paint = function() end

		local caption = row:Add("DLabel")
		caption:Dock(TOP)
		caption:SetTall(16)
		caption:SetFont("ixSf2eSmall")
		caption:SetTextColor(C.textDim)
		caption:SetText(label)

		local entry = row:Add(multiline and "DTextEntry" or "DTextEntry")
		entry:Dock(FILL)
		entry:SetFont("ixSf2eSmall")
		entry:SetUpdateOnType(true)

		if (multiline) then
			entry:SetMultiline(true)
		end

		return entry
	end

	local nameEntry = addLabeledEntry("Name", 44, false)
	nameEntry:SetText(self.draft.customBackground.name or "")
	nameEntry.OnValueChange = function(_, value)
		self.draft.customBackground.name = tostring(value or "")
	end

	local descEntry = addLabeledEntry("Description", 88, true)
	descEntry:SetText(self.draft.customBackground.description or "")
	descEntry.OnValueChange = function(_, value)
		self.draft.customBackground.description = tostring(value or "")
	end

	local picks = pad:Add("DPanel")
	picks:Dock(TOP)
	picks:SetTall(120)
	picks.Paint = function() end

	local function addCombo(parent, label, choices, current, onPick)
		local col = parent:Add("DPanel")
		col:Dock(LEFT)
		col:SetWide(150)
		col:DockMargin(0, 0, 8, 0)
		col.Paint = function() end

		local caption = col:Add("DLabel")
		caption:Dock(TOP)
		caption:SetTall(16)
		caption:SetFont("ixSf2eSmall")
		caption:SetTextColor(C.textDim)
		caption:SetText(label)

		local combo = col:Add("DComboBox")
		combo:Dock(TOP)
		combo:SetTall(28)
		combo:SetValue(current != "" and comboOptionLabel(current, choices.kind) or "Choose…")

		for _, option in ipairs(choices.values) do
			combo:AddChoice(comboOptionLabel(option, choices.kind), option, option == current)
		end

		combo.OnSelect = function(_, _, _, data)
			onPick(data)
		end
	end

	local attrChoices = {kind = "attr", values = table.Copy(rpg.ATTR_KEYS)}
	local skillIds = {}

	for skillId in pairs(rpg.skills.list or {}) do
		skillIds[#skillIds + 1] = skillId
	end

	table.sort(skillIds, function(a, b)
		return comboOptionLabel(a, "skill") < comboOptionLabel(b, "skill")
	end)

	local skillChoices = {kind = "skill", values = skillIds}
	local custom = self.draft.customBackground

	addCombo(picks, "Boost 1", attrChoices, custom.boosts[1] or "", function(value)
		custom.boosts[1] = value
	end)
	addCombo(picks, "Boost 2", attrChoices, custom.boosts[2] or "", function(value)
		custom.boosts[2] = value
	end)
	addCombo(picks, "Skill 1", skillChoices, custom.skills[1] or "", function(value)
		custom.skills[1] = value
	end)
	addCombo(picks, "Skill 2", skillChoices, custom.skills[2] or "", function(value)
		custom.skills[2] = value
	end)
end

function PANEL:BuildBackgroundStep()
	self:UseListSearch(true)
	self:AddHeader("Background", C.azure)

	local bioTier = tonumber(self.catalog.bioTier) or 0
	local bioAttuned = self.catalog.bioAttuned == true
	local rows = {}

	for _, entry in ipairs(sortedList(rpg.backgrounds.list, rpg.BACKGROUND_ID_ALIASES)) do
		local resolved = rpg.ResolveBackgroundDef(entry.id, self.draft.customBackground) or entry.def
		local originOk, originReason = true, nil

		if (rpg.IsBackgroundAllowedForOrigin) then
			originOk, originReason = rpg.IsBackgroundAllowedForOrigin(
				entry.id, self.draft.ancestry, self.draft.heritage, self.draft.customBackground, bioTier, bioAttuned)
		end

		local skills = {}

		for _, skillId in ipairs(resolved.skills or {}) do
			if (skillId == "free") then
				skills[#skills + 1] = "Free choice"
			else
				skills[#skills + 1] = (rpg.skills.list[skillId] or {}).name or skillId
			end
		end

		local boosts = {}

		for _, key in ipairs(resolved.boosts or {}) do
			boosts[#boosts + 1] = "+1 " .. string.upper(key)
		end

		local parts = {}

		if (#boosts > 0) then
			parts[#parts + 1] = table.concat(boosts, " ")
		end

		if (#skills > 0) then
			parts[#parts + 1] = "Trained: " .. table.concat(skills, ", ")
		end

		if (entry.def.requiresBioresonance) then
			parts[#parts + 1] = "Requires bioresonance"
		end

		local body = entry.def.description

		if (!originOk and originReason) then
			body = tostring(originReason) .. (body and body != "" and ("\n\n" .. body) or "")
		end

		local pickedId = entry.id
		local title = entry.def.isCustom and "Custom Background" or entry.def.name
		local subtitle = #parts > 0 and table.concat(parts, "  |  ") or (entry.def.isCustom and "Fill the form below" or nil)
		local selected = self.draft.background == pickedId
		local allowed = originOk

		rows[#rows + 1] = {
			id = pickedId,
			title = title,
			subtitle = subtitle,
			body = body,
			taken = selected,
			canTake = allowed and !selected,
			draw = function()
				local card = self:AddCard({
					title = title,
					subtitle = subtitle,
					body = body,
					accent = C.azure,
					locked = !allowed,
					onClick = function()
						if (!allowed) then
							return
						end

						self.draft.background = pickedId
						self:Rebuild()
					end
				})

				card.sf2eSelected = selected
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

	if (self.draft.background == "custom_background") then
		self:AddHeader("Custom Details", C.azure)
		self:BuildCustomBackgroundEditor()
	end
end

-- Step 3: class and subclass -----------------------------------------------------

function PANEL:BuildClassStep()
	self:UseListSearch(true)
	self:AddHeader("Class", C.crimson)

	local bioAttuned = self.catalog.bioAttuned == true
	local rows = {}

	for _, entry in ipairs(sortedList(rpg.classes.list, rpg.CLASS_ID_ALIASES)) do
		local bioLocked = entry.def.requiresBioresonance and !bioAttuned
		local heritageOk, heritageReason = true, nil

		if (self.draft.heritage and rpg.IsClassAllowedForHeritage) then
			heritageOk, heritageReason = rpg.IsClassAllowedForHeritage(self.draft.heritage, entry.id)
		end

		local isLocked = bioLocked or !heritageOk
		local lockReason = bioLocked
			and ("Requires a bioresonance tier. " .. tostring(entry.def.description or ""))
			or (heritageReason and (heritageReason .. " " .. tostring(entry.def.description or ""))
				or entry.def.description)

		local pickedId = entry.id
		local classId = rpg.NormalizeClassId(pickedId) or pickedId
		local title = entry.def.name
		local subtitle = string.format("%d HP/level  |  Key %s  |  %d skills",
			tonumber(entry.def.hpPerLevel) or 8,
			string.upper(entry.def.keyAttribute or "str"),
			tonumber(entry.def.skillCount) or 3)
		local cardBody = isLocked and lockReason or entry.def.description
		local selected = rpg.NormalizeClassId(self.draft.class) == pickedId
		local lockedCard = isLocked

		rows[#rows + 1] = {
			id = pickedId,
			title = title,
			subtitle = subtitle,
			body = cardBody,
			taken = selected,
			canTake = !lockedCard and !selected,
			draw = function()
				local card = self:AddCard({
					title = title,
					subtitle = subtitle,
					body = cardBody,
					accent = C.crimson,
					locked = lockedCard,
					tall = 82,
					onClick = function()
						if (lockedCard) then
							return
						end

						self.draft.class = classId
						self.draft.subclass = nil
						self:Rebuild()
					end
				})

				card.sf2eSelected = selected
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

	local classDef = self.draft.class and (rpg.ResolveClassDef and rpg.ResolveClassDef(self.draft.class) or rpg.classes.list[self.draft.class])

	if (!classDef or !istable(classDef.subclasses) or #classDef.subclasses == 0) then
		return
	end

	self:AddHeader("Specialisation", C.gold)

	local subRows = {}

	for _, sub in ipairs(classDef.subclasses) do
		local picked = sub
		local selected = self.draft.subclass == picked.id
		local keySubtitle = isstring(picked.keyAttribute) and picked.keyAttribute != ""
			and ("Class DC key: " .. rpg.GetKeyAttributeLabel(string.lower(picked.keyAttribute))) or nil

		subRows[#subRows + 1] = {
			id = picked.id,
			title = picked.name or picked.id,
			body = picked.description,
			taken = selected,
			canTake = !selected,
			draw = function()
				local card = self:AddCard({
					title = picked.name or picked.id,
					subtitle = keySubtitle,
					body = picked.description,
					accent = C.gold,
					tall = 64,
					onClick = function()
						self.draft.subclass = picked.id
						self:Rebuild()
					end
				})

				card.sf2eSelected = selected
			end
		}
	end

	local orderedSubs = UI.OrderedPicks(self.listQuery, subRows)

	if (#subRows > 0 and #orderedSubs == 0) then
		self:AddNotice("No matches.")
	end

	for _, row in ipairs(orderedSubs) do
		row.draw()
	end
end

-- Step 4: attribute boosts -------------------------------------------------------

function PANEL:BuildAttributeStep()
	local budget = self:GetBudget()
	local resolved, auto = rpg.ResolveDraftAttributes(self.draft, budget)

	self:AddHeader(string.format("Attribute Boosts  (%d free to place, cap +%d)",
		budget.boosts, budget.attributeCap), C.brass)

	local grid = self.scroll:Add("DPanel")

	grid:Dock(TOP)
	grid:SetTall(120)
	grid:DockMargin(0, 4, 6, 10)
	grid.Paint = function(me, w, h)
		local count = #rpg.ATTR_KEYS
		local cellW = w / count

		for i, key in ipairs(rpg.ATTR_KEYS) do
			local x = (i - 1) * cellW

			UI.PaintAttributeBadge(x + 4, 0, cellW - 8, 96, key, resolved[key], C.brass, false)

			local granted = auto[key] or 0

			if (granted ~= 0) then
				draw.SimpleText(string.format("origin %+d", granted), "ixSf2eTiny",
					x + cellW * 0.5, 106, C.textFaint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end

	for _, key in ipairs(rpg.ATTR_KEYS) do
		local row = self.scroll:Add("DPanel")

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

			-- Modifier left of the boost count so they never sit on the same pixel.
			draw.SimpleText(string.format("%d boosts", spent), "ixSf2eTiny", w - 88, h * 0.5,
				C.textFaint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(string.format("%+d", resolved[key]), "ixSf2eBodyBold", w - 160, h * 0.5,
				C.gold, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		local plus = UI.Button(row, "+", "primary", function()
			local totalSpent = 0

			for _, k in ipairs(rpg.ATTR_KEYS) do
				totalSpent = totalSpent + math.max(0, math.floor(tonumber(self.draft.boosts[k]) or 0))
			end

			if (totalSpent >= budget.boosts) then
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

			if (current <= 0) then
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

-- Step 5: skills -----------------------------------------------------------------

function PANEL:BuildSkillStep()
	local budget = self:GetBudget()
	local auto = rpg.GetAutomaticSkills(self.draft)
	local resolved = rpg.ResolveDraftSkills(self.draft)

	self:AddHeader(string.format("Skills  (rank cap %s)", rpg.RANK_NAMES[budget.maxSkillRank]), C.azure)

	for _, entry in ipairs(sortedList(rpg.skills.list)) do
		local skillId = entry.id
		local granted = auto[skillId] or 0
		local rank = resolved[skillId] or 0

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

			local name = entry.def.name or skillId

			draw.SimpleText(name, "ixSf2eBody", 58, h * 0.5,
				C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

			surface.SetFont("ixSf2eBody")

			local nameW = select(1, surface.GetTextSize(name))

			draw.SimpleText(string.upper(entry.def.attribute or "int"), "ixSf2eTiny",
				58 + nameW + 10, h * 0.5, C.textFaint, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

			draw.SimpleText(rpg.RANK_NAMES[rank], "ixSf2eSmallBold", w - 92, h * 0.5,
				UI.rankColors[rank] or C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

			if (granted > 0) then
				draw.SimpleText("free", "ixSf2eTiny", w - 160, h * 0.5,
					C.verdigris, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
		end

		UI.SetTooltip(row, entry.def.description)

		local plus = UI.Button(row, "+", "primary", function()
			if (rank >= budget.maxSkillRank) then
				return
			end

			local previous = self.draft.skillRanks[skillId]

			self.draft.skillRanks[skillId] = rank + 1

			local _, increases = self:CountSkillSpend()

			if (increases > budget.skillIncreases) then
				self.draft.skillRanks[skillId] = previous
				return
			end

			self:Rebuild()
		end)

		plus:Dock(RIGHT)
		plus:SetWide(34)
		plus:DockMargin(2, 4, 8, 4)

		local minus = UI.Button(row, "-", "ghost", function()
			local picked = math.floor(tonumber(self.draft.skillRanks[skillId]) or 0)

			if (picked <= granted) then
				self.draft.skillRanks[skillId] = nil
			else
				self.draft.skillRanks[skillId] = picked - 1
			end

			self:Rebuild()
		end)

		minus:Dock(RIGHT)
		minus:SetWide(34)
		minus:DockMargin(2, 4, 0, 4)
	end
end

--- Skill spend for the current draft, matching rpg.ValidateSf2eBuild: free trainings
--- cover the first step of newly trained skills, every other step costs an increase.
--- Returns newly trained count, paid increases, and total rank steps taken.
function PANEL:CountSkillSpend()
	local auto = rpg.GetAutomaticSkills(self.draft)
	local resolved = rpg.ResolveDraftSkills(self.draft)
	local newlyTrained, increases, totalSteps = 0, 0, 0
	local freeTrainings = math.max(0, math.floor(tonumber(self:GetBudget().trainedSkills) or 0))

	for skillId, rank in pairs(resolved) do
		local base = auto[skillId] or 0

		if (base == 0 and rank >= rpg.RANK_TRAINED) then
			newlyTrained = newlyTrained + 1
		end

		if (rank > base) then
			local steps = rank - base

			totalSteps = totalSteps + steps

			if (base == 0 and freeTrainings > 0) then
				freeTrainings = freeTrainings - 1
				steps = steps - 1
			end

			increases = increases + steps
		end
	end

	return newlyTrained, increases, totalSteps
end

-- Step 6: feats ------------------------------------------------------------------

local FEAT_KINDS = {
	{id = "class", label = "Class", accent = Color(150, 46, 48)},
	{id = "skill", label = "Skill", accent = Color(104, 146, 186)},
	{id = "general", label = "General", accent = Color(186, 150, 88)},
	{id = "ancestry", label = "Ancestry", accent = Color(96, 148, 132)},
	{id = "archetype", label = "Archetype", accent = Color(146, 112, 178)}
}

function PANEL:BuildFeatStep()
	self:UseListSearch(true)

	local budget = self:GetBudget()
	local limits = {
		class = budget.classFeats,
		skill = budget.skillFeats,
		general = budget.generalFeats,
		ancestry = budget.ancestryFeats,
		archetype = budget.classFeats
	}
	local counts = rpg.CountDraftFeats(self.draft)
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
				ok = ok,
				reason = reason,
				canTake = ok and (repeatable or !taken),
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
	local archetypeHint = freeArchetypes
		and "Free archetype slots (do not spend class feats)."
		or "Multiclass dedications and archetype feats spend class feat slots."

	self:AddHeader(string.format("%s Feats  (%d of %d taken)",
		kindLabel,
		self.featFilter == "archetype" and (freeArchetypes and (counts.archetype or 0) or (counts.class or 0))
			or (counts[self.featFilter] or 0),
		limits[self.featFilter] or 0), C.violet)

	if (self.featFilter == "archetype") then
		self:AddNotice(archetypeHint .. " Class dedications (Soldier, Operative, Envoy, Civilian, Resonant) are available from level 2.")
	end

	local rows = {}

	for _, row in ipairs(allRows) do
		if (row.kind == self.featFilter) then
			row.subtitle = string.format("Level %d%s", tonumber(row.feat.level) or 1,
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
		local ok = row.ok
		local reason = row.reason
		local card = self:AddCard({
			title = feat.name,
			subtitle = string.format("Level %d%s", tonumber(feat.level) or 1,
				(!ok and !taken) and ("  |  " .. tostring(reason)) or ""),
			body = feat.description,
			accent = C.violet,
			locked = !ok and !taken,
			tall = 82,
			onClick = function()
				local repeatable = rpg.IsRepeatableProfFeat and rpg.IsRepeatableProfFeat(feat) or false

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

				-- Repeatable feats: clicking while at the kind cap drops one copy
				-- instead of adding, so stacked picks stay removable.
				if (atCap) then
					if (repeatable and taken) then
						table.RemoveByValue(self.draft.feats, entry.id)
						self:Rebuild()
					end

					return
				end

				self.draft.feats[#self.draft.feats + 1] = entry.id
				self:Rebuild()
			end
		})

		card.sf2eSelected = taken
	end
end

-- Step 7: lore -------------------------------------------------------------------

function PANEL:BuildLoreStep()
	local budget = self:GetBudget()
	local taken = 0

	for _, rank in pairs(self.draft.lore) do
		if ((tonumber(rank) or 0) > 0) then
			taken = taken + 1
		end
	end

	self:AddHeader(string.format("Lore  (%d of %d)", taken, budget.lores), C.violet)

	if (budget.lores == 0) then
		self:AddNotice("Pick a background first. Backgrounds grant your lore training.")
		return
	end

	self:UseListSearch(true)

	local byCategory = {}

	for _, entry in ipairs(sortedList(rpg.lores.list)) do
		if (rpg.IsPlayerSelectableLore and !rpg.IsPlayerSelectableLore(entry.id)) then
			continue
		end

		local category = entry.def.category or "trade"

		byCategory[category] = byCategory[category] or {}
		byCategory[category][#byCategory[category] + 1] = entry
	end

	local categories = {}

	for category in pairs(byCategory) do
		categories[#categories + 1] = category
	end

	table.sort(categories)

	local anyShown = false
	local anyCandidate = false

	for _, category in ipairs(categories) do
		local rows = {}

		for _, entry in ipairs(byCategory[category]) do
			local picked = entry
			local isTaken = (tonumber(self.draft.lore[picked.id]) or 0) > 0
			local originOk, originReason = true, nil

			if (rpg.IsLoreAllowedForOrigin) then
				local bioTier = tonumber(self.catalog.bioTier) or 0

				originOk, originReason = rpg.IsLoreAllowedForOrigin(
					picked.id, self.draft.ancestry, self.draft.heritage, self.draft.background, bioTier,
					self.catalog.bioAttuned == true)
			end

			local body = picked.def.description

			if (!originOk and originReason) then
				body = tostring(originReason) .. (body and body != "" and ("\n\n" .. body) or "")
			end

			local allowed = originOk
			local title = picked.def.name

			rows[#rows + 1] = {
				id = picked.id,
				title = title,
				body = body,
				taken = isTaken,
				canTake = allowed and !isTaken,
				draw = function()
					local card = self:AddCard({
						title = title,
						body = body,
						accent = C.violet,
						locked = !allowed,
						tall = 62,
						onClick = function()
							if (!allowed) then
								return
							end

							if (isTaken) then
								self.draft.lore[picked.id] = nil
							elseif (taken < budget.lores) then
								self.draft.lore[picked.id] = rpg.RANK_TRAINED
							end

							self:Rebuild()
						end
					})

					card.sf2eSelected = isTaken
				end
			}
		end

		local ordered = UI.OrderedPicks(self.listQuery, rows)

		if (#rows > 0) then
			anyCandidate = true
		end

		if (#ordered > 0) then
			anyShown = true
			self:AddHeader(rpg.LORE_CATEGORY_LABELS[category] or category, C.brassDim)

			for _, row in ipairs(ordered) do
				row.draw()
			end
		end
	end

	if (anyCandidate and !anyShown) then
		self:AddNotice("No matches.")
	end
end

-- Step 8: languages --------------------------------------------------------------

function PANEL:GetLanguagePool()
	local character = LocalPlayer():GetCharacter()

	if (rpg.GetLanguagePointPoolForDraft) then
		return rpg.GetLanguagePointPoolForDraft(character, self.draft.feats, self.draft)
	end

	local pool = rpg.GetLanguagePointPoolForFeatIds and rpg.GetLanguagePointPoolForFeatIds(self.draft.feats)
		or math.max(0, math.floor(tonumber(ix.config.Get("havenRpgCreationPointsLanguage", 300)) or 300))

	if (rpg.GetAttributeChoiceBonusesFromDraft) then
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
		and rpg.LanguagePoolCostTotal(self.draft.languages or {}, self:GetLanguageAdminFloors())
		or 0)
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
				self:BuildBudgetChips()
			end
		end
	})
end

-- Step 9: review -----------------------------------------------------------------

function PANEL:BuildReviewStep()
	local ok, err = rpg.ValidateSf2eBuild(LocalPlayer():GetCharacter(), self.draft)

	local banner = self.scroll:Add("DPanel")

	banner:Dock(TOP)
	banner:SetTall(52)
	banner:DockMargin(0, 6, 6, 10)
	banner.Paint = function(_, w, h)
		local accent = ok and C.success or C.danger

		surface.SetDrawColor(accent.r, accent.g, accent.b, 30)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(accent)
		surface.DrawOutlinedRect(0, 0, w, h)
		surface.DrawRect(0, 0, 3, h)

		draw.SimpleText(ok and "Sheet is valid." or "Sheet is not ready.", "ixSf2eSubheader",
			14, 17, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(ok and "Confirming overwrites your current stats." or tostring(err),
			"ixSf2eSmall", 14, 36, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	self:AddHeader("Chosen Feats", C.violet)

	if (#self.draft.feats == 0) then
		self:AddNotice("No feats selected.")
	end

	for _, featId in ipairs(self.draft.feats) do
		local feat = rpg.feats.list[featId]

		if (feat) then
			local card = self:AddCard({
				title = feat.name,
				subtitle = string.format("%s feat, level %d", feat.kind or "general", tonumber(feat.level) or 1),
				body = feat.description,
				accent = C.violet,
				tall = 76,
				onClick = function()
					table.RemoveByValue(self.draft.feats, featId)
					self:Rebuild()
				end
			})

			card.sf2eSelected = true
		end
	end
end

-- Footer budget chips ------------------------------------------------------------

function PANEL:BuildBudgetChips()
	local budget = self:GetBudget()
	local counts = rpg.CountDraftFeats(self.draft)
	local _, _, skillSteps = self:CountSkillSpend()

	local spentBoosts = 0

	for _, key in ipairs(rpg.ATTR_KEYS) do
		spentBoosts = spentBoosts + math.max(0, math.floor(tonumber(self.draft.boosts[key]) or 0))
	end

	local loreCount = 0

	for _, rank in pairs(self.draft.lore) do
		if ((tonumber(rank) or 0) > 0) then
			loreCount = loreCount + 1
		end
	end

	local langPool = self:GetLanguagePool()
	local langSpent = self:GetLanguageSpent()

	local entries = {
		{"boosts", spentBoosts, budget.boosts},
		{"skills", skillSteps, budget.skillIncreases + budget.trainedSkills},
		{"class", counts.class or 0, budget.classFeats},
		{"skill", counts.skill or 0, budget.skillFeats},
		{"general", counts.general or 0, budget.generalFeats},
		{"ancestry", counts.ancestry or 0, budget.ancestryFeats},
		{"lore", loreCount, budget.lores},
		{"languages", langSpent, langPool}
	}

	for _, entry in ipairs(entries) do
		local chip = UI.BudgetChip(self.chips, entry[1], entry[2], entry[3])

		chip:Dock(LEFT)
		chip:SetWide(entry[1] == "languages" and 148 or 118)
		chip:DockMargin(0, 19, 5, 19)
	end
end

-- Live sheet preview -------------------------------------------------------------

function PANEL:AddSummaryLine(label, value, accent)
	local row = self.summaryScroll:Add("DPanel")

	row:Dock(TOP)
	row:SetTall(24)
	row:DockMargin(0, 0, 4, 2)
	row.Paint = function(_, w, h)
		draw.SimpleText(label, "ixSf2eSmall", 4, h * 0.5, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(tostring(value), "ixSf2eSmallBold", w - 4, h * 0.5,
			accent or C.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	return row
end

function PANEL:AddSummaryHeader(label)
	local header = self.summaryScroll:Add("DPanel")

	header:Dock(TOP)
	header:SetTall(26)
	header:DockMargin(0, 8, 4, 4)
	header.Paint = function(_, w, h)
		UI.PaintSectionHeader(w, h, label, C.brass)
	end

	return header
end

function PANEL:BuildSummary()
	local budget = self:GetBudget()
	local attributes = rpg.ResolveDraftAttributes(self.draft, budget)
	local skills = rpg.ResolveDraftSkills(self.draft)

	local ancestry = rpg.ancestries.list[self.draft.ancestry]
	local heritage = rpg.heritages.list[self.draft.heritage]
	local classDef = rpg.classes.list[self.draft.class]
	local background = rpg.ResolveBackgroundDef(self.draft.background, self.draft.customBackground)

	self:AddSummaryHeader("Identity")
	self:AddSummaryLine("Level", budget.level, C.gold)
	self:AddSummaryLine("Ancestry", ancestry and ancestry.name or "-")
	self:AddSummaryLine("Heritage", heritage and heritage.name or "-")
	self:AddSummaryLine("Background", background and background.name or "-")
	self:AddSummaryLine("Class", classDef and classDef.name or "-")

	if (classDef and istable(classDef.subclasses)) then
		local subName = "-"

		for _, sub in ipairs(classDef.subclasses) do
			if (sub.id == self.draft.subclass) then
				subName = sub.name or sub.id
			end
		end

		self:AddSummaryLine("Specialisation", subName)
	end

	-- Derived numbers, computed the same way the live sheet does.
	self:AddSummaryHeader("Derived")

	local ancestryHp = (ancestry and tonumber(ancestry.hitPoints) or 8)
		+ (heritage and tonumber(heritage.hitPointsBonus) or 0)
	local classHp = classDef and tonumber(classDef.hpPerLevel) or 8
	local hp = ancestryHp + (classHp + attributes.con) * budget.level

	for _, featId in ipairs(self.draft.feats) do
		local feat = rpg.feats.list[featId]

		if (feat) then
			hp = hp + (tonumber(feat.hitPointsBonus) or 0)
				+ (tonumber(feat.hitPointsPerLevel) or 0) * budget.level
		end
	end

	local speed = (ancestry and tonumber(ancestry.speed) or 25)
		+ (heritage and tonumber(heritage.speedBonus) or 0)

	if (heritage and heritage.speed) then
		speed = tonumber(heritage.speed) or speed
	end

	self:AddSummaryLine("Hit Points", math.max(1, math.floor(hp)), C.crimsonBright)
	self:AddSummaryLine("Speed", speed .. " ft")
	self:AddSummaryLine("Bulk Limit", 5 + attributes.str)
	self:AddSummaryLine("Perception", string.format("%+d",
		attributes.wis + rpg.ProficiencyBonus(budget.level, classDef and classDef.perception or rpg.RANK_TRAINED)))

	if (classDef and istable(classDef.saves)) then
		for _, save in ipairs({{"fort", "con", "Fortitude"}, {"ref", "dex", "Reflex"}, {"will", "wis", "Will"}}) do
			self:AddSummaryLine(save[3], string.format("%+d",
				attributes[save[2]] + rpg.ProficiencyBonus(budget.level, classDef.saves[save[1]] or 1)))
		end
	end

	self:AddSummaryHeader("Attributes")

	for _, key in ipairs(rpg.ATTR_KEYS) do
		self:AddSummaryLine(attributeName(key), string.format("%+d", attributes[key]), C.gold)
	end

	self:AddSummaryHeader("Trained Skills")

	local trained = {}

	for skillId, rank in pairs(skills) do
		if (rank > 0) then
			trained[#trained + 1] = {id = skillId, rank = rank}
		end
	end

	table.sort(trained, function(a, b)
		return ((rpg.skills.list[a.id] or {}).name or a.id) < ((rpg.skills.list[b.id] or {}).name or b.id)
	end)

	if (#trained == 0) then
		self:AddSummaryLine("None", "-")
	end

	for _, entry in ipairs(trained) do
		local def = rpg.skills.list[entry.id] or {}
		local modifier = attributes[def.attribute or "int"] + rpg.ProficiencyBonus(budget.level, entry.rank)

		self:AddSummaryLine(def.name or entry.id, string.format("%s %+d",
			rpg.RANK_NAMES[entry.rank], modifier), UI.rankColors[entry.rank])
	end

	self:AddSummaryHeader("Languages")
	self:AddSummaryLine("Pool", string.format("%d / %d", self:GetLanguageSpent(), self:GetLanguagePool()), C.azure)

	local spoken = 0

	for _, pct in pairs(self.draft.languages or {}) do
		if ((tonumber(pct) or 0) > 0) then
			spoken = spoken + 1
		end
	end

	self:AddSummaryLine("Spoken", spoken)
end

vgui.Register("ixSf2eRespecMenu", PANEL, "DFrame")

-- Language respec ----------------------------------------------------------------

local LANG = {}

function LANG:Init()
	self:SetSize(math.min(ScrW() * 0.6, 900), math.min(ScrH() * 0.8, 780))
	self:Center()
	self:MakePopup()

	UI.SkinFrame(self, "Languages", "Spend your language pool")

	self.allocation = {}
	self.pool = 0

	self.scroll = UI.Scroll(self)
	self.scroll:Dock(FILL)
	self.scroll:DockMargin(18, 70, 12, 8)

	self.footer = self:Add("DPanel")
	self.footer:Dock(BOTTOM)
	self.footer:SetTall(60)
	self.footer:DockMargin(18, 6, 18, 14)
	self.footer.Paint = function(me, w, h)
		UI.PaintInset(w, h)

		draw.SimpleText(string.format("%d / %d POINTS SPENT", self:GetSpent(), self.pool),
			"ixSf2eSmallBold", 14, h * 0.5,
			self:GetSpent() > self.pool and C.danger or C.gold,
			TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	self.confirm = UI.Button(self.footer, "Confirm", "primary", function()
		if (self:GetSpent() > self.pool) then
			Derma_Message("You have spent more points than your pool allows.", "Cannot Confirm", "Close")
			return
		end

		net.Start("ixRpgRespecApply")
		net.WriteBool(true)
		net.WriteTable({languages = self.allocation})
		net.SendToServer()

		self:Remove()
	end)

	self.confirm:Dock(RIGHT)
	self.confirm:SetWide(160)
	self.confirm:DockMargin(6, 11, 10, 11)
end

function LANG:GetSpent()
	return math.floor(rpg.LanguagePoolCostTotal
		and rpg.LanguagePoolCostTotal(self.allocation, self.adminFloors or {})
		or 0)
end

function LANG:SetSnapshot(snapshot)
	self.pool = math.max(0, math.floor(tonumber(snapshot.pool) or 0))
	self.allocation = table.Copy(snapshot.current or {})
	self.adminFloors = table.Copy(snapshot.adminFloors or {})

	-- Clamp allocation to admin floors immediately so cost calculation is correct.
	if (rpg and rpg.ClampLanguageAllocToAdminFloors) then
		self.allocation = rpg.ClampLanguageAllocToAdminFloors(self.allocation, self.adminFloors)
	end

	self:Rebuild()
end

function LANG:Rebuild()
	self.scroll:Clear()

	UI.PopulateLanguageSpendList(self.scroll, self.allocation, {
		adminFloors = self.adminFloors or {},
		onChanged = function()
			if (IsValid(self.footer)) then
				self.footer:InvalidateLayout(true)
			end
		end
	})
end

vgui.Register("ixSf2eLangRespecMenu", LANG, "DFrame")

-- Net ----------------------------------------------------------------------------

net.Receive("ixRpgRespecOpen", function()
	local languages = net.ReadBool()
	local snapshot = net.ReadTable()

	if (IsValid(rpg._respecMenu)) then
		rpg._respecMenu:Remove()
	end

	if (languages) then
		rpg._respecMenu = vgui.Create("ixSf2eLangRespecMenu")
		rpg._respecMenu:SetSnapshot(snapshot)
	else
		rpg._respecMenu = vgui.Create("ixSf2eRespecMenu")
		rpg._respecMenu:SetCatalog(snapshot)
	end
end)

net.Receive("ixRpgRespecState", function()
	rpg._respecState = net.ReadTable()
end)

-- Debug command to check language floors and cost calculation
concommand.Add("ix_lang_debug", function()
	local character = LocalPlayer():GetCharacter()
	if (!character) then
		print("No character loaded.")
		return
	end

	print("=== Language Debug ===")
	local floors = rpg.GetLanguageAdminFloorMap and rpg.GetLanguageAdminFloorMap(character) or {}
	local fluency = character.GetLanguageFluencyMap and character:GetLanguageFluencyMap() or {}

	print("=== Admin Floors ===")
	for uid, floorPct in pairs(floors) do
		print(string.format("  %s: %d%%", uid, floorPct))
	end

	print("=== Current Fluency ===")
	for uid, pct in pairs(fluency) do
		local floor = floors[uid] or 0
		local cost = rpg.LanguagePoolCostAboveFloor and rpg.LanguagePoolCostAboveFloor(pct, floor) or 0
		print(string.format("  %s: %d%% (floor: %d%%, cost: %d)", uid, pct, floor, cost))
	end

	local totalCost = rpg.LanguagePoolCostTotal and rpg.LanguagePoolCostTotal(fluency, floors) or 0
	print("=== Total Cost: " .. totalCost .. " ===")
end)
