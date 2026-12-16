-- SF2e character meta: proficiency flags, level and XP progression, language respec.

local rpg = ix.haven.rpg
local charMeta = ix.meta.character

--- Stored (chargen / set) proficiency ids only — excludes Force Awards.
-- @realm shared
function rpg.GetStoredProficiencyList(character)
	local out = {}

	if (!character) then
		return out
	end

	local stored = character:GetData(rpg.DATA_PROFICIENCIES, {})

	if (!istable(stored)) then
		return out
	end

	if (stored[1]) then
		for _, id in ipairs(stored) do
			if (isstring(id)) then
				out[#out + 1] = id
			end
		end
	else
		for id, enabled in pairs(stored) do
			if (enabled and isstring(id)) then
				out[#out + 1] = id
			end
		end
	end

	table.sort(out)

	return out
end

--- Bioresonance / weapon / armor / vehicle proficiency ids, including Force Awards.
-- @realm shared
function rpg.GetProficiencyList(character)
	local out = {}
	local seen = {}

	for _, id in ipairs(rpg.GetStoredProficiencyList(character)) do
		if (!seen[id]) then
			seen[id] = true
			out[#out + 1] = id
		end
	end

	local awards = rpg.GetAdminAwards and rpg.GetAdminAwards(character) or nil

	if (istable(awards) and istable(awards.proficiencies)) then
		for id, on in pairs(awards.proficiencies) do
			if (on and isstring(id) and !seen[id]) then
				seen[id] = true
				out[#out + 1] = id
			end
		end
	end

	table.sort(out)

	return out
end

--- @realm shared
function rpg.HasProficiency(character, id)
	if (!character or !isstring(id)) then
		return false
	end

	if (rpg.HasAdminProficiency and rpg.HasAdminProficiency(character, id)) then
		return true
	end

	for _, owned in ipairs(rpg.GetStoredProficiencyList(character)) do
		if (owned == id) then
			return true
		end
	end

	return false
end

--- @realm server
function rpg.SetProficiency(character, id, enabled)
	if (!SERVER or !character or !isstring(id) or id == "") then
		return false
	end

	local kept = {}

	for _, owned in ipairs(rpg.GetStoredProficiencyList(character)) do
		if (owned != id) then
			kept[#kept + 1] = owned
		end
	end

	if (enabled) then
		kept[#kept + 1] = id
	end

	table.sort(kept)
	character:SetData(rpg.DATA_PROFICIENCIES, kept)

	return true
end

--- Total XP needed to advance from `level` to the next one.
-- @realm shared
function rpg.GetXp(character)
	if (!character) then
		return 0
	end

	return math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_XP, 0)) or 0))
end

--- Adds XP and levels the character up as many times as the total allows.
--- Returns the new level and how many levels were gained.
-- @realm server
function rpg.AwardXp(character, amount)
	if (!SERVER or !character) then
		return 1, 0
	end

	amount = math.floor(tonumber(amount) or 0)

	if (amount == 0) then
		return rpg.GetLevel(character), 0
	end

	local level = rpg.GetLevel(character)
	local xp = math.max(0, rpg.GetXp(character) + amount)
	local gained = 0

	while (level < 20) do
		local needed = rpg.XpToNextLevel(level)

		if (needed <= 0 or xp < needed) then
			break
		end

		xp = xp - needed
		level = level + 1
		gained = gained + 1
	end

	character:SetData(rpg.DATA_XP, xp)

	if (gained > 0) then
		character:SetData(rpg.DATA_LEVEL, level)
		rpg.AddPendingLevels(character, gained)

		local client = character:GetPlayer()

		if (IsValid(client)) then
			client:Notify(string.format("Level %d. Use Level Up on your Character panel to spend your new choices.", level))
		end

		hook.Run("HavenRpgSheetUpdated", client, character)
	end

	rpg.RefreshPhysicalStats(character)

	return level, gained
end

--- Sets level directly (admin path). Pending level-ups cover the gap from the applied build.
-- @realm server
function rpg.SetLevel(character, level)
	if (!SERVER or !character) then
			return false
		end

	level = math.Clamp(math.floor(tonumber(level) or 1), 1, 20)

	local applied = rpg.GetAppliedBuildLevel and rpg.GetAppliedBuildLevel(character) or level

	character:SetData(rpg.DATA_LEVEL, level)
	character:SetData(rpg.DATA_XP, 0)

	if (level > applied and rpg.IsSheetComplete and rpg.IsSheetComplete(character)) then
		rpg.SetPendingLevels(character, level - applied)
	elseif (level < applied) then
		character:SetData(rpg.DATA_ALLOW_RESPEC, true)
	end

	local client = character:GetPlayer()

	rpg.RefreshPhysicalStats(character)
	hook.Run("HavenRpgSheetUpdated", client, character)

		return true
	end

--- Count `"free"` tokens in an ancestry/background boost or skill list (player-assigned).
-- @realm shared
function rpg.CountFreeBoostTokens(list)
	local count = 0

	for _, key in ipairs(istable(list) and list or {}) do
		if (key == "free") then
			count = count + 1
		end
	end

	return count
end

rpg.CountFreeSkillTokens = rpg.CountFreeBoostTokens

--- Free boosts the player must place from ancestry + background (not class key / fixed origins).
-- @realm shared
function rpg.GetOriginFreeBoostCount(ancestryId, backgroundId, customBackground)
	local count = 0
	local ancestry = ancestryId and rpg.ancestries.list[ancestryId]

	if (ancestry) then
		count = count + rpg.CountFreeBoostTokens(ancestry.boosts)
	end

	local background = rpg.ResolveBackgroundDef
		and rpg.ResolveBackgroundDef(backgroundId, customBackground)
		or (backgroundId and rpg.backgrounds.list[backgroundId])

	if (background) then
		count = count + rpg.CountFreeBoostTokens(background.boosts)
	end

	return count
end

--- Free trained-skill picks granted by `"free"` entries in BACKGROUND.skills.
-- @realm shared
function rpg.GetOriginFreeSkillCount(backgroundId, customBackground)
	local background = rpg.ResolveBackgroundDef
		and rpg.ResolveBackgroundDef(backgroundId, customBackground)
		or (backgroundId and rpg.backgrounds.list[backgroundId])

	if (!background or background.isCustom) then
		return 0
	end

	return rpg.CountFreeSkillTokens(background.skills)
end

--- How many of each choice a level-`level` character of `classId` is owed.
--- Drives both the /respec wizard budget and server-side validation.
--- `ancestryId` / `customBackground` are optional but needed so `"free"` boosts count.
-- @realm shared
function rpg.GetBuildBudget(level, classId, backgroundId, ancestryId, customBackground)
	level = math.Clamp(math.floor(tonumber(level) or 1), 1, 20)

	local classDef = classId and rpg.classes.list[classId]
	local backgroundDef = backgroundId and rpg.backgrounds.list[backgroundId]
	local freeBoosts = rpg.GetOriginFreeBoostCount(ancestryId, backgroundId, customBackground)
	local freeSkills = rpg.GetOriginFreeSkillCount(backgroundId, customBackground)

	local budget = {
		level = level,
		-- SF2e Step 6: four free boosts after ancestry/background/class,
		-- plus each ancestry/background "free" token, plus four more at 5/10/15/20.
		boosts = freeBoosts + 4 + 4 * math.floor(level / 5),
		classFeats = 0,
		skillFeats = 0,
		generalFeats = 0,
		ancestryFeats = 1,
		skillIncreases = 0,
		trainedSkills = freeSkills,
		lores = backgroundDef and 1 or 0
	}

	-- Class feats at 1 and every even level (11 by level 20).
	budget.classFeats = 1

	for l = 2, level, 2 do
		budget.classFeats = budget.classFeats + 1
	end

	-- Skill feats at every even level; Civilian (extraSkillFeats = true) replaces this below.
	for l = 2, level, 2 do
		budget.skillFeats = budget.skillFeats + 1
	end

	-- General feats at every odd level from 3.
	for l = 3, level, 4 do
		budget.generalFeats = budget.generalFeats + 1
	end

	-- Ancestry feats at 1, 5, 9, 13, 17.
	for l = 5, level, 4 do
		budget.ancestryFeats = budget.ancestryFeats + 1
	end

	-- Skill increases at 3, 5, 7, ... (odd levels from 3).
	for l = 3, level, 2 do
		budget.skillIncreases = budget.skillIncreases + 1
	end

	if (classDef) then
		budget.trainedSkills = budget.trainedSkills
			+ math.max(0, math.floor(tonumber(classDef.skillCount) or 3))
			+ rpg.GetAttributeModifierFromBudget(classDef)

		if (classDef.extraSkillFeats) then
			local extra = tonumber(classDef.extraSkillFeats)

			if (extra) then
				budget.skillFeats = budget.skillFeats + math.max(0, math.floor(extra))
			else
				-- Boolean true (Civilian): exactly one skill feat every level — not even-only + extras.
				budget.skillFeats = level
			end
		end
	end

	-- Highest rank allowed at this level: Expert at 3, Master at 7, Legendary at 15.
	budget.maxSkillRank = level >= 15 and rpg.RANK_LEGENDARY
		or level >= 7 and rpg.RANK_MASTER
		or level >= 3 and rpg.RANK_EXPERT
		or rpg.RANK_TRAINED

	budget.attributeCap = math.min(
		math.floor(tonumber(ix.config.Get("havenRpgAttributeCap", 7)) or 7),
		level >= 20 and 7 or level >= 15 and 6 or level >= 10 and 5 or level >= 5 and 5 or 4
	)

	return budget
end

--- Classes may list a bonus skill count keyed off their key attribute.
-- @realm shared
function rpg.GetAttributeModifierFromBudget(classDef)
	return math.max(0, math.floor(tonumber(classDef and classDef.bonusSkills) or 0))
end

rpg.INT_LANGUAGE_POINTS_PER_BOOST = 25
rpg.WIS_LANGUAGE_POINTS_PER_BOOST = 25
rpg.CHA_LANGUAGE_POINTS_PER_BOOST = 50

--- Raw boost/flaw net for one attribute before the +4 soft-cap half-accrual.
--- Automatic ancestry/background/class boosts and flaws plus player allocations.
-- @realm shared
function rpg.GetDraftAttributeBoostNet(draft, key)
	if (!istable(draft) or !isstring(key)) then
		return 0
	end

	local auto = rpg.GetAutomaticBoosts and rpg.GetAutomaticBoosts(draft) or {}
	local allocated = istable(draft.boosts) and draft.boosts or {}

	return math.floor(tonumber(auto[key]) or 0)
		+ math.max(0, math.floor(tonumber(allocated[key]) or 0))
end

--- INT / WIS / CHA choice bonuses from a build draft.
--- INT: +1 trained skill per boost (−1 if net INT is negative); +25 language points per positive boost.
--- WIS: +1 lore pick per positive boost; +25 language points per positive boost.
--- CHA: +50 language points per positive boost.
-- @realm shared
function rpg.GetAttributeChoiceBonusesFromDraft(draft)
	local intNet = rpg.GetDraftAttributeBoostNet(draft, "int")
	local wisNet = rpg.GetDraftAttributeBoostNet(draft, "wis")
	local chaNet = rpg.GetDraftAttributeBoostNet(draft, "cha")

	return {
		trainedSkills = intNet,
		lores = math.max(0, wisNet),
		languagePoints = math.max(0, intNet) * (rpg.INT_LANGUAGE_POINTS_PER_BOOST or 25)
			+ math.max(0, wisNet) * (rpg.WIS_LANGUAGE_POINTS_PER_BOOST or 25)
			+ math.max(0, chaNet) * (rpg.CHA_LANGUAGE_POINTS_PER_BOOST or 50),
		intNet = intNet,
		wisNet = wisNet,
		chaNet = chaNet,
	}
end

--- Mutate a build budget with INT/WIS skill & lore bonuses from the draft.
-- @realm shared
function rpg.ApplyAttributeChoiceBonusesToBudget(budget, draft)
	if (!istable(budget)) then
		return budget
	end

	local bonus = rpg.GetAttributeChoiceBonusesFromDraft(draft)

	budget.trainedSkills = math.max(0,
		math.floor(tonumber(budget.trainedSkills) or 0) + (bonus.trainedSkills or 0))
	budget.lores = math.max(0,
		math.floor(tonumber(budget.lores) or 0) + (bonus.lores or 0))
	budget.languagePointsBonus = math.max(0,
		math.floor(tonumber(budget.languagePointsBonus) or 0) + (bonus.languagePoints or 0))
	budget._attrChoiceBonus = bonus

	return budget, bonus
end

--- Validate and store a language fluency map against the language pool budget.
-- Admin floors are free and cannot be lowered here.
-- @realm server
function rpg.ApplyLanguageRespec(character, allocation)
	if (!SERVER or !character) then
		return false, "No character."
	end

	if (!character.SetLanguageFluencyMap) then
		return false, "Haven's Languages plugin is not loaded."
	end

	local floors = rpg.GetLanguageAdminFloorMap and rpg.GetLanguageAdminFloorMap(character) or {}
	local clean = rpg.SanitizeLanguageAllocMap(allocation)
	clean = rpg.ClampLanguageAllocToAdminFloors and rpg.ClampLanguageAllocToAdminFloors(clean, floors) or clean

	local pool = rpg.GetLanguagePointPool and rpg.GetLanguagePointPool(character)
		or math.max(0, math.floor(tonumber(ix.config.Get("havenRpgCreationPointsLanguage", 300)) or 300))
	local spent = rpg.LanguagePoolCostTotal and rpg.LanguagePoolCostTotal(clean, floors) or 0

	if (spent > pool) then
		return false, string.format("Spent %d of %d language points.", spent, pool)
	end

	character:SetLanguageFluencyMap(clean)
	character:SetData(rpg.DATA_FORCE_RESPEC_LANG, false)
	character:SetData(rpg.DATA_ALLOW_RESPEC_LANG, false)
	character:SetData(rpg.DATA_LAST_RESPEC_LANG, os.time())
	character:Save()

	return true
end

	function charMeta:HavenRpgApplyPlayerLanguageRespec(payload)
	return rpg.ApplyLanguageRespec(self, istable(payload) and (payload.languages or payload) or {})
end

function charMeta:HavenRpgSetProficiency(id, enabled)
	return rpg.SetProficiency(self, id, enabled)
end

function charMeta:HavenRpgHasProficiency(id)
	return rpg.HasProficiency(self, id)
end
