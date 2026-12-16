-- Incremental SF2e level-ups: pending counters, delta budgets, validate/apply.

local rpg = ix.haven.rpg

--- @realm shared
function rpg.GetPendingLevels(character)
	if (!character) then
		return 0
	end

	return math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_PENDING_LEVELS, 0)) or 0))
end

--- @realm shared
function rpg.SetPendingLevels(character, amount)
	if (!character) then
		return 0
	end

	amount = math.max(0, math.floor(tonumber(amount) or 0))
	character:SetData(rpg.DATA_PENDING_LEVELS, amount)

	return amount
end

--- @realm shared
function rpg.AddPendingLevels(character, delta)
	if (!character) then
		return 0
	end

	delta = math.floor(tonumber(delta) or 0)

	return rpg.SetPendingLevels(character, rpg.GetPendingLevels(character) + delta)
end

--- Level the applied DATA_BUILD is built for (choices already spent).
-- @realm shared
function rpg.GetAppliedBuildLevel(character)
	if (!character) then
		return 1
	end

	local build = character:GetData(rpg.DATA_BUILD)

	if (istable(build) and tonumber(build.level)) then
		return math.Clamp(math.floor(tonumber(build.level) or 1), 1, 20)
	end

	if (rpg.IsSheetComplete and rpg.IsSheetComplete(character)) then
		return rpg.GetLevel(character)
	end

	return 1
end

--- @realm shared
function rpg.CanPlayerLevelUp(character)
	if (!character) then
		return false
	end

	if (rpg.IsForceRespec and rpg.IsForceRespec(character)) then
		return false
	end

	if (rpg.IsSheetComplete and !rpg.IsSheetComplete(character)) then
		return false
	end

	return rpg.GetPendingLevels(character) > 0
end

--- Budget gained when advancing from `fromLevel` to `toLevel` (usually +1).
-- @realm shared
function rpg.GetLevelDeltaBudget(fromLevel, toLevel, classId, backgroundId, ancestryId, customBackground)
	fromLevel = math.Clamp(math.floor(tonumber(fromLevel) or 1), 1, 20)
	toLevel = math.Clamp(math.floor(tonumber(toLevel) or fromLevel), 1, 20)

	if (toLevel <= fromLevel) then
		local empty = rpg.GetBuildBudget(fromLevel, classId, backgroundId, ancestryId, customBackground)

		empty.boosts = 0
		empty.classFeats = 0
		empty.skillFeats = 0
		empty.generalFeats = 0
		empty.ancestryFeats = 0
		empty.skillIncreases = 0
		empty.trainedSkills = 0
		empty.lores = 0
		empty.fromLevel = fromLevel
		empty.toLevel = toLevel

		return empty
	end

	local before = rpg.GetBuildBudget(fromLevel, classId, backgroundId, ancestryId, customBackground)
	local after = rpg.GetBuildBudget(toLevel, classId, backgroundId, ancestryId, customBackground)

	return {
		level = toLevel,
		fromLevel = fromLevel,
		toLevel = toLevel,
		boosts = math.max(0, after.boosts - before.boosts),
		classFeats = math.max(0, after.classFeats - before.classFeats),
		skillFeats = math.max(0, after.skillFeats - before.skillFeats),
		generalFeats = math.max(0, after.generalFeats - before.generalFeats),
		ancestryFeats = math.max(0, after.ancestryFeats - before.ancestryFeats),
		skillIncreases = math.max(0, after.skillIncreases - before.skillIncreases),
		trainedSkills = math.max(0, after.trainedSkills - before.trainedSkills),
		lores = math.max(0, after.lores - before.lores),
		maxSkillRank = after.maxSkillRank,
		attributeCap = after.attributeCap
	}
end

--- Snapshot of the character's current applied build as a draft table.
-- @realm shared
function rpg.BuildDraftFromCharacter(character)
	if (!character) then
		return nil
	end

	local build = character:GetData(rpg.DATA_BUILD)
	local feats = {}

	if (istable(build) and istable(build.feats)) then
		for _, featId in ipairs(build.feats) do
			feats[#feats + 1] = featId
		end
	else
		for _, featId in ipairs(rpg.GetFeatList(character)) do
			feats[#feats + 1] = featId
		end
	end

	local boosts = {}

	if (istable(build) and istable(build.boosts)) then
		boosts = rpg.CopyTable(build.boosts, {})
	else
		boosts = rpg.CopyTable(character:GetData(rpg.DATA_ATTRIBUTE_BOOSTS, {}), {})
	end

	local skillRanks = {}

	if (istable(build) and istable(build.skillRanks)) then
		skillRanks = rpg.NormalizeSkillRankMap(build.skillRanks)
	else
		skillRanks = rpg.NormalizeSkillRankMap(character:GetData(rpg.DATA_SKILL_RANKS, {}))
	end

	local lore = {}

	if (istable(build) and istable(build.lore)) then
		lore = rpg.CopyTable(build.lore, {})
	else
		lore = rpg.CopyTable(character:GetData(rpg.DATA_LORE, {}), {})
	end

	local fromBuild = istable(build) and istable(build.customBackground) and build.customBackground or nil
	local fromChar = character:GetData(rpg.DATA_CUSTOM_BACKGROUND)
	local customBackground = fromBuild

	if (!istable(customBackground) or !isstring(customBackground.name) or customBackground.name:Trim() == "") then
		if (istable(fromChar) and isstring(fromChar.name) and fromChar.name:Trim() != "") then
			customBackground = fromChar
		end
	end

	return {
		ancestry = (istable(build) and build.ancestry) or character:GetData(rpg.DATA_ANCESTRY),
		heritage = (istable(build) and build.heritage) or character:GetData(rpg.DATA_HERITAGE),
		background = (istable(build) and build.background) or character:GetData(rpg.DATA_BACKGROUND),
		customBackground = rpg.SanitizeCustomBackground(customBackground),
		class = rpg.NormalizeClassId((istable(build) and build.class) or character:GetData(rpg.DATA_CLASS)),
		subclass = rpg.NormalizeSubclassId((istable(build) and build.subclass) or character:GetData(rpg.DATA_SUBCLASS, "")),
		level = rpg.GetAppliedBuildLevel(character),
		boosts = boosts,
		skillRanks = skillRanks,
		lore = lore,
		feats = feats
	}
end

local function featSet(list)
	local set = {}

	for _, id in ipairs(istable(list) and list or {}) do
		if (isstring(id) and id != "") then
			set[id] = true
		end
	end

	return set
end

--- Validate an incremental level-up draft (base + new picks at applied+1).
-- @realm shared
function rpg.ValidateLevelUpBuild(character, draft)
	if (!character or !istable(draft)) then
		return false, "Invalid level-up."
	end

	if (!rpg.CanPlayerLevelUp(character)) then
		return false, "No pending level-ups."
	end

	local base = rpg.BuildDraftFromCharacter(character)

	if (!base) then
		return false, "No applied sheet to level up from."
	end

	local fromLevel = rpg.GetAppliedBuildLevel(character)
	local toLevel = fromLevel + 1

	if (toLevel > 20) then
		return false, "Already at maximum level."
	end

	draft.level = toLevel
	draft.ancestry = base.ancestry
	draft.heritage = base.heritage
	draft.background = base.background
	draft.class = base.class
	draft.subclass = base.subclass
	-- Level-up does not rebuild the background. Keep the saved custom name and picks.
	draft.customBackground = rpg.SanitizeCustomBackground(base.customBackground)

	if (draft.ancestry != base.ancestry or draft.heritage != base.heritage
		or draft.background != base.background or draft.class != base.class
		or (draft.subclass or "") != (base.subclass or "")) then
		return false, "Level-up cannot change origin or class."
	end

	local delta = rpg.GetLevelDeltaBudget(
		fromLevel,
		toLevel,
		draft.class,
		draft.background,
		draft.ancestry,
		draft.customBackground
	)

	-- Boosts may only increase; extra spend limited to the delta.
	local boostGain = 0

	for _, key in ipairs(rpg.ATTR_KEYS) do
		local before = math.max(0, math.floor(tonumber(base.boosts[key]) or 0))
		local after = math.max(0, math.floor(tonumber((draft.boosts or {})[key]) or 0))

		if (after < before) then
			return false, "Cannot remove attribute boosts on level-up."
		end

		boostGain = boostGain + (after - before)
	end

	if (boostGain > delta.boosts) then
		return false, string.format("Too many new attribute boosts (%d of %d).", boostGain, delta.boosts)
	end

	-- Skills may only rise. Every rank step costs a skill raise; there is no
	-- separate pool for training new skills (trained->legendary steps included).
	local baseSkills = rpg.NormalizeSkillRankMap(base.skillRanks)
	local draftSkills = rpg.ResolveDraftSkills(draft)
	local newIncreases = 0

	for skillId, rank in pairs(draftSkills) do
		local before = math.max(0, math.floor(tonumber(baseSkills[skillId]) or 0))

		if (rank < before) then
			return false, "Cannot lower skill ranks on level-up."
		end

		newIncreases = newIncreases + math.max(0, rank - before)
	end

	for skillId, before in pairs(baseSkills) do
		if ((draftSkills[skillId] or 0) < before) then
			return false, "Cannot lower skill ranks on level-up."
		end
	end

	local baseAttrBonus = rpg.GetAttributeChoiceBonusesFromDraft and rpg.GetAttributeChoiceBonusesFromDraft(base) or {}
	local draftAttrBonus = rpg.GetAttributeChoiceBonusesFromDraft and rpg.GetAttributeChoiceBonusesFromDraft(draft) or {}
	local intTrainGain = math.max(0, (draftAttrBonus.trainedSkills or 0) - (baseAttrBonus.trainedSkills or 0))
	local skillAllowance = (delta.skillIncreases or 0) + (delta.trainedSkills or 0) + intTrainGain

	if (newIncreases > skillAllowance) then
		return false, string.format("Too many skill increases (%d of %d).", newIncreases, skillAllowance)
	end

	-- Feats: keep all prior picks; new picks limited by delta kind budgets.
	-- Counted as a multiset so repeatable proficiency feats can stack.
	local beforeCounts = {}

	for _, featId in ipairs(istable(base.feats) and base.feats or {}) do
		beforeCounts[featId] = (beforeCounts[featId] or 0) + 1
	end

	local afterCounts = {}

	for _, featId in ipairs(istable(draft.feats) and draft.feats or {}) do
		afterCounts[featId] = (afterCounts[featId] or 0) + 1
	end

	for featId, count in pairs(beforeCounts) do
		if ((afterCounts[featId] or 0) < count) then
			return false, "Cannot remove feats on level-up."
		end
	end

	local newFeats = {}

	for _, featId in ipairs(istable(draft.feats) and draft.feats or {}) do
		local remaining = beforeCounts[featId] or 0

		if (remaining > 0) then
			beforeCounts[featId] = remaining - 1
		else
			newFeats[#newFeats + 1] = featId
		end
	end

	local newCounts = rpg.CountDraftFeats({feats = newFeats})
	local limits = {
		class = delta.classFeats,
		skill = delta.skillFeats,
		general = delta.generalFeats,
		ancestry = delta.ancestryFeats
	}

	for kind, limit in pairs(limits) do
		if ((newCounts[kind] or 0) > limit) then
			return false, string.format("Too many new %s feats (%d of %d).", kind, newCounts[kind], limit)
		end
	end

	-- Lore: may only add within delta (normally 0 after chargen).
	local loreGain = 0
	local baseLore = istable(base.lore) and base.lore or {}
	local draftLore = istable(draft.lore) and draft.lore or {}

	for loreId, rank in pairs(draftLore) do
		local before = math.max(0, math.floor(tonumber(baseLore[loreId]) or 0))
		local after = math.max(0, math.floor(tonumber(rank) or 0))

		if (after < before) then
			return false, "Cannot remove lore on level-up."
		end

		if (before <= 0 and after > 0) then
			loreGain = loreGain + 1
		end
	end

	local wisLoreGain = math.max(0, (draftAttrBonus.lores or 0) - (baseAttrBonus.lores or 0))
	local loreAllowance = (delta.lores or 0) + wisLoreGain

	if (loreGain > loreAllowance) then
		return false, string.format("Too many new lores (%d of %d).", loreGain, loreAllowance)
	end

	-- Full sheet rules at the new level (caps, prereqs, totals).
	local ok, err = rpg.ValidateSf2eBuild(character, draft)

	if (!ok) then
		return false, err
	end

	return true, nil, delta, toLevel
end

--- Apply one pending level-up. Raises mechanical level if it was behind.
-- @realm server
function rpg.ApplyLevelUpBuild(character, draft)
	if (!SERVER) then
		return false, "Server only."
	end

	local mechanical = rpg.GetLevel(character)
	local remaining = math.max(0, rpg.GetPendingLevels(character) - 1)
	local ok, err, delta, toLevel = rpg.ValidateLevelUpBuild(character, draft)

	if (!ok) then
		return false, err
	end

	local applyOk, applyErr = rpg.ApplySf2eBuild(character, draft)

	if (!applyOk) then
		return false, applyErr
	end

	-- ApplySf2eBuild writes draft.level and clears pending; restore XP lead + remaining clicks.
	character:SetData(rpg.DATA_LEVEL, math.max(mechanical, toLevel))
	rpg.SetPendingLevels(character, remaining)

	return true, nil, toLevel, delta
end
