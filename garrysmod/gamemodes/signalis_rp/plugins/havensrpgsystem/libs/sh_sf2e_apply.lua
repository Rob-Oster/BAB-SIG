-- Resolve, validate, and commit an SF2e build. Shared so the /respec wizard preview
-- and the server-side apply path agree on every number.

local rpg = ix.haven.rpg
local charMeta = ix.meta.character

--- @realm shared
function rpg.ValidateHeritageForCharacter(character, heritageId, ancestryId)
	heritageId = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(heritageId) or heritageId
	local heritage = rpg.heritages.list[heritageId]

	if (!heritage) then
		return false, "Unknown heritage."
	end

	if (ancestryId and heritage.ancestry and heritage.ancestry != ancestryId) then
		return false, "Heritage does not match ancestry."
	end

	if (character:GetData(rpg.DATA_HERITAGE_UNLOCK) == true) then
		return true
	end

	local helixClass = rpg.GetHelixClassId(character) or ""
	local expected = rpg.HeritageIdForHelixClass(helixClass)
	expected = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(expected) or expected

	if (!expected) then
		return false, "Could not resolve your unit type for heritage. Contact staff."
	end

	if (heritageId == expected) then
		return true
	end

	if (istable(heritage.helixClasses)) then
		for _, classId in ipairs(heritage.helixClasses) do
			if (classId == helixClass) then
				return true
			end
		end
	end

	return false, "Heritage must match your unit type. Ask staff for an unlock."
end

--- Whether a heritage may take a given SF2e class (ids, not display names).
-- @realm shared
function rpg.IsClassAllowedForHeritage(heritageId, classId)
	classId = rpg.NormalizeClassId(classId)
	heritageId = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(heritageId) or heritageId

	if (!isstring(classId) or classId == "") then
		return false, "Pick a class."
	end

	local heritage = rpg.heritages.list[heritageId]

	if (!heritage) then
		return true
	end

	local banned = heritage.forbiddenClasses

	if (!istable(banned)) then
		return true
	end

	for _, bannedId in ipairs(banned) do
		if (rpg.NormalizeClassId(bannedId) == classId) then
			local classDef = rpg.ResolveClassDef and rpg.ResolveClassDef(classId) or rpg.classes.list[classId]
			local className = (classDef and classDef.name) or classId
			local heritageName = heritage.name or heritageId

			return false, string.format("%s cannot take the %s class.", heritageName, className)
		end
	end

	return true
end

local function listContainsId(list, id)
	if (!istable(list) or #list == 0 or !isstring(id) or id == "") then
		return false
	end

	for _, entry in ipairs(list) do
		if (entry == id) then
			return true
		end
	end

	return false
end

--- Whether a background may be taken with the given ancestry / heritage / bioresonance.
--- Empty or missing allow-lists mean "any".
--- If both lists are set, ancestry AND heritage must match their lists.
--- `requiresBioresonance = true` needs an owned bio proficiency (Gedämpft / tier 1+).
--- Pass `bioAttuned` when known; otherwise bioTier >= 1 is the legacy fallback.
-- @realm shared
function rpg.IsBackgroundAllowedForOrigin(backgroundId, ancestryId, heritageId, customBackground, bioTier, bioAttuned)
	local def = rpg.ResolveBackgroundDef
		and rpg.ResolveBackgroundDef(backgroundId, customBackground)
		or (rpg.backgrounds.list[rpg.NormalizeBackgroundId(backgroundId)])

	if (!def) then
		return false, "Pick a background."
	end

	-- Custom backgrounds are open to every origin.
	if (def.isCustom) then
		return true
	end

	local bgName = def.name or backgroundId

	if (def.requiresBioresonance == true) then
		if (bioAttuned == nil) then
			bioAttuned = math.max(0, math.floor(tonumber(bioTier) or 0)) >= 1
		end

		if (!bioAttuned) then
			return false, string.format("%s requires a bioresonance tier.", bgName)
		end
	end

	local ancestryList = def.allowedAncestries
	local heritageList = def.allowedHeritages
	local hasAncestryGate = istable(ancestryList) and #ancestryList > 0
	local hasHeritageGate = istable(heritageList) and #heritageList > 0

	if (!hasAncestryGate and !hasHeritageGate and def.requiresBioresonance != true) then
		return true
	end

	if (hasAncestryGate and !listContainsId(ancestryList, ancestryId)) then
		local ancestryName = (rpg.ancestries.list[ancestryId] and rpg.ancestries.list[ancestryId].name)
			or ancestryId or "your ancestry"

		return false, string.format("%s is not available to %s.", bgName, ancestryName)
	end

	heritageId = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(heritageId) or heritageId

	if (hasHeritageGate) then
		local heritageOk = listContainsId(heritageList, heritageId)

		-- Honor legacy heritage ids still written in background allow-lists.
		if (!heritageOk and istable(heritageList)) then
			for _, entry in ipairs(heritageList) do
				local normalized = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(entry) or entry

				if (normalized == heritageId) then
					heritageOk = true
					break
				end
			end
		end

		if (!heritageOk) then
			local heritageName = (rpg.heritages.list[heritageId] and rpg.heritages.list[heritageId].name)
				or heritageId or "your heritage"

			return false, string.format("%s is not available to %s.", bgName, heritageName)
		end
	end

	return true
end

--- Normalize a lore gate field: string id, or list of ids. Empty / nil = no gate.
local function normalizeRequirementList(value)
	if (isstring(value) and value != "") then
		return {value}
	end

	if (!istable(value) or #value == 0) then
		return nil
	end

	local out = {}

	for _, entry in ipairs(value) do
		if (isstring(entry) and entry != "") then
			out[#out + 1] = entry
		end
	end

	return #out > 0 and out or nil
end

local function requirementListContains(list, id, normalizeFn)
	if (!istable(list) or !isstring(id) or id == "") then
		return false
	end

	local needle = normalizeFn and normalizeFn(id) or id

	for _, entry in ipairs(list) do
		local hay = normalizeFn and normalizeFn(entry) or entry

		if (hay == needle or entry == id) then
			return true
		end
	end

	return false
end

--- Whether a lore may be taken with the given ancestry / heritage / background / bioresonance.
--- Optional LORE fields (string or list of ids; omit = any):
---   requiredAncestry, requiredHeritage, requiredBackground
--- `requiresBioresonance = true` needs an owned bio proficiency (Gedämpft / tier 0+).
--- All set gates must pass (AND). Within a list, any match is enough (OR).
-- @realm shared
function rpg.IsLoreAllowedForOrigin(loreId, ancestryId, heritageId, backgroundId, bioTier, bioAttuned)
	local def = rpg.lores.list[loreId]

	if (!def) then
		return false, "Unknown lore."
	end

	if (def.adminOnly or def.isCustom) then
		return false, "Forbidden lores are not commonly available when building your character. Contact staff if you believe you should have one via a DM ticket."
	end

	local loreName = def.name or loreId

	if (def.forbidden) then
		return false, "Forbidden lores are not commonly available when building your character. Contact staff if you believe you should have one via a DM ticket."
	end

	if (def.requiresBioresonance == true) then
		if (bioAttuned == nil) then
			bioAttuned = math.max(0, math.floor(tonumber(bioTier) or 0)) >= 1
		end

		if (!bioAttuned) then
			return false, string.format("%s requires a bioresonance tier.", loreName)
		end
	end

	local ancestryReq = normalizeRequirementList(def.requiredAncestry)
	local heritageReq = normalizeRequirementList(def.requiredHeritage)
	local backgroundReq = normalizeRequirementList(def.requiredBackground)

	if (!ancestryReq and !heritageReq and !backgroundReq) then
		return true
	end

	if (ancestryReq and !requirementListContains(ancestryReq, ancestryId)) then
		local ancestryName = (rpg.ancestries.list[ancestryId] and rpg.ancestries.list[ancestryId].name)
			or ancestryId or "your ancestry"

		return false, string.format("%s requires a different ancestry (not %s).", loreName, ancestryName)
	end

	heritageId = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(heritageId) or heritageId

	if (heritageReq and !requirementListContains(heritageReq, heritageId, rpg.NormalizeHeritageId)) then
		local heritageName = (rpg.heritages.list[heritageId] and rpg.heritages.list[heritageId].name)
			or heritageId or "your heritage"

		return false, string.format("%s requires a different heritage (not %s).", loreName, heritageName)
	end

	backgroundId = rpg.NormalizeBackgroundId and rpg.NormalizeBackgroundId(backgroundId) or backgroundId

	if (backgroundReq and !requirementListContains(backgroundReq, backgroundId, rpg.NormalizeBackgroundId)) then
		local bgDef = rpg.backgrounds.list[backgroundId]
		local bgName = (bgDef and bgDef.name) or backgroundId or "your background"

		return false, string.format("%s requires a different background (not %s).", loreName, bgName)
	end

	return true
end

--- Boosts and flaws granted automatically by ancestry, background, and class.
--- Returns a map of attribute key -> net modifier.
-- @realm shared
function rpg.GetAutomaticBoosts(draft)
	local out = {}

	for _, key in ipairs(rpg.ATTR_KEYS) do
		out[key] = 0
	end

	local function apply(list, delta)
		if (!istable(list)) then
			return
		end

		for _, key in ipairs(list) do
			if (out[key] != nil) then
				out[key] = out[key] + delta
			end
		end
	end

	local ancestry = rpg.ancestries.list[draft.ancestry]
	draft.class = rpg.NormalizeClassId(draft.class)
	draft.background = rpg.NormalizeBackgroundId(draft.background)
	draft.subclass = rpg.NormalizeSubclassId(draft.subclass)

	local background = rpg.ResolveBackgroundDef(draft.background, draft.customBackground)
	local classDef = rpg.ResolveClassDef and rpg.ResolveClassDef(draft.class) or rpg.classes.list[draft.class]

	if (ancestry) then
		apply(ancestry.boosts, 1)
		apply(ancestry.flaws, -1)
	end

	if (background) then
		apply(background.boosts, 1)
	end

	if (classDef and isstring(classDef.keyAttribute) and out[classDef.keyAttribute] != nil) then
		out[classDef.keyAttribute] = out[classDef.keyAttribute] + 1
	end

	return out
end

--- Skills trained for free by class and background.
-- @realm shared
function rpg.GetAutomaticSkills(draft)
	local out = {}

	local function apply(list)
		if (!istable(list)) then
			return
		end

		for _, skillId in ipairs(list) do
			skillId = rpg.NormalizeSkillId(skillId)

			if (rpg.skills.list[skillId]) then
				out[skillId] = rpg.RANK_TRAINED
			end
		end
	end

	apply((rpg.ResolveClassDef(draft.class) or {}).skills)
	apply((rpg.ResolveBackgroundDef(draft.background, draft.customBackground) or {}).skills)

	return rpg.NormalizeSkillRankMap(out)
end

--- Final attribute modifiers for a draft: automatic boosts plus player allocations.
-- @realm shared
function rpg.ResolveDraftAttributes(draft, budget)
	local auto = rpg.GetAutomaticBoosts(draft)
	local allocated = istable(draft.boosts) and draft.boosts or {}
	local cap = budget and budget.attributeCap or 7
	local out = {}

	for _, key in ipairs(rpg.ATTR_KEYS) do
		local total = (auto[key] or 0) + math.max(0, math.floor(tonumber(allocated[key]) or 0))

		-- SF2e: each boost past +4 accrues at half value until the next whole point.
		if (total > 4) then
			total = 4 + (total - 4) * 0.5
		end

		out[key] = math.Clamp(total, -2, cap)
	end

	return out, auto
end

--- Final skill ranks for a draft: automatic training plus player picks.
-- @realm shared
function rpg.ResolveDraftSkills(draft)
	local out = rpg.GetAutomaticSkills(draft)
	local picks = istable(draft.skillRanks) and draft.skillRanks or {}

	for skillId, rank in pairs(picks) do
		skillId = rpg.NormalizeSkillId(skillId)

		if (rpg.skills.list[skillId]) then
			out[skillId] = math.max(out[skillId] or 0, math.Clamp(math.floor(tonumber(rank) or 0), 0, rpg.RANK_LEGENDARY))
		end
	end

	return rpg.NormalizeSkillRankMap(out)
end

--- Weapon/armor proficiency feats may be taken more than once; each copy counts.
-- @realm shared
function rpg.IsRepeatableProfFeat(feat)
	return istable(feat) and (feat.weaponProfImprove != nil or feat.armorProfImprove != nil)
end

--- Counts every feat in a draft by kind so budgets can be checked.
-- @realm shared
function rpg.CountDraftFeats(draft)
	local counts = {class = 0, skill = 0, general = 0, ancestry = 0, archetype = 0}
	local seen = {}

	for _, rawId in ipairs(istable(draft.feats) and draft.feats or {}) do
		local featId = rpg.NormalizeFeatId and rpg.NormalizeFeatId(rawId) or rawId
		local feat = rpg.feats.list[featId]
		local repeatable = feat and rpg.IsRepeatableProfFeat(feat)

		if (feat and (repeatable or !seen[featId])) then
			seen[featId] = true

			local kind = feat.kind or "general"

			-- Archetype dedications consume a class feat slot unless free archetypes are on.
			if (kind == "archetype") then
				counts.archetype = (counts.archetype or 0) + 1

				if (!ix.config.Get("havenRpgFreeArchetypes", false)) then
					counts.class = (counts.class or 0) + 1
				end
			else
				counts[kind] = (counts[kind] or 0) + 1
			end
		end
	end

	return counts, seen
end

--- Full validation of a draft against its level budget.
--- Returns `true`, or `false` plus a player-facing reason.
-- @realm shared
function rpg.ValidateSf2eBuild(character, draft)
	if (!character or !istable(draft)) then
		return false, "Invalid build."
	end

	if (!rpg.ancestries.list[draft.ancestry]) then
		return false, "Pick an ancestry."
	end

	draft.heritage = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(draft.heritage) or draft.heritage

	if (!rpg.heritages.list[draft.heritage]) then
		return false, "Pick a heritage."
	end

	if (!rpg.ResolveBackgroundDef(draft.background, draft.customBackground)) then
		return false, "Pick a background."
	end

	draft.class = rpg.NormalizeClassId(draft.class)
	draft.background = rpg.NormalizeBackgroundId(draft.background)
	draft.subclass = rpg.NormalizeSubclassId(draft.subclass)
	draft.customBackground = rpg.SanitizeCustomBackground(draft.customBackground)

	local backgroundDef = rpg.ResolveBackgroundDef(draft.background, draft.customBackground)

	if (backgroundDef and backgroundDef.isCustom) then
		if (draft.customBackground.name == "") then
			return false, "Custom background needs a name."
		end

		if (draft.customBackground.description == "") then
			return false, "Custom background needs a description."
		end

		if (#draft.customBackground.boosts < 2) then
			return false, "Custom background needs two attribute boosts."
		end

		if (draft.customBackground.boosts[1] == draft.customBackground.boosts[2]) then
			return false, "Custom background boosts must be two different attributes."
		end

		if (#draft.customBackground.skills < 2) then
			return false, "Custom background needs two skills."
		end

		if (draft.customBackground.skills[1] == draft.customBackground.skills[2]) then
			return false, "Custom background skills must be two different skills."
		end
	end

	local classDef = rpg.ResolveClassDef(draft.class)

	if (!classDef) then
		return false, "Pick a class."
	end

	local ok, err = rpg.ValidateHeritageForCharacter(character, draft.heritage, draft.ancestry)

	if (!ok) then
		return false, err
	end

	ok, err = rpg.IsClassAllowedForHeritage(draft.heritage, draft.class)

	if (!ok) then
		return false, err
	end

	local bioTier = rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(character) or 0
	local bioAttuned = rpg.CharacterHasBioresonance and rpg.CharacterHasBioresonance(character) or false

	ok, err = rpg.IsBackgroundAllowedForOrigin(
		draft.background, draft.ancestry, draft.heritage, draft.customBackground, bioTier, bioAttuned)

	if (!ok) then
		return false, err
	end

	if (classDef.requiresBioresonance) then
		if (!bioAttuned) then
			return false, "That class needs a bioresonance tier you do not have."
		end
	end

	-- Subclass must be one this class actually offers.
	if (istable(classDef.subclasses) and #classDef.subclasses > 0) then
		local found = false

		for _, sub in ipairs(classDef.subclasses) do
			if (sub.id == draft.subclass) then
				found = true
				break
			end
		end

		if (!found) then
			return false, "Pick a subclass."
		end
	end

	local level = math.Clamp(math.floor(tonumber(draft.level) or 1), 1, 20)
	local budget = rpg.GetBuildBudget(
		level,
		draft.class,
		draft.background,
		draft.ancestry,
		draft.customBackground
	)

	-- Attribute boosts.
	local spentBoosts = 0

	for _, key in ipairs(rpg.ATTR_KEYS) do
		spentBoosts = spentBoosts + math.max(0, math.floor(tonumber((draft.boosts or {})[key]) or 0))
	end

	if (spentBoosts > budget.boosts) then
		return false, string.format("Too many attribute boosts (%d of %d).", spentBoosts, budget.boosts)
	end

	local attributes = rpg.ResolveDraftAttributes(draft, budget)

	for _, key in ipairs(rpg.ATTR_KEYS) do
		if (attributes[key] > budget.attributeCap) then
			return false, string.format("%s exceeds the level %d cap of +%d.",
				string.upper(key), level, budget.attributeCap)
		end
	end

	-- INT/WIS/CHA choice bonuses (skills, lores, language points) after boosts resolve.
	if (rpg.ApplyAttributeChoiceBonusesToBudget) then
		rpg.ApplyAttributeChoiceBonusesToBudget(budget, draft)
	end

	-- Skills: every rank step costs a skill raise. Up to `trainedSkills`
	-- non-automatic skills get their trained step covered by origin/class grants.
	local auto = rpg.GetAutomaticSkills(draft)
	local resolved = rpg.ResolveDraftSkills(draft)
	local increases = 0
	local freeTrainings = math.max(0, math.floor(tonumber(budget.trainedSkills) or 0))

	for skillId, rank in pairs(resolved) do
		if (rank > budget.maxSkillRank) then
			return false, string.format("%s is above the level %d rank cap (%s).",
				(rpg.skills.list[skillId] or {}).name or skillId, level, rpg.RANK_NAMES[budget.maxSkillRank])
		end

		local base = auto[skillId] or 0

		if (rank > base) then
			local steps = rank - base

			if (base == 0 and freeTrainings > 0) then
				freeTrainings = freeTrainings - 1
				steps = steps - 1
			end

			increases = increases + steps
		end
	end

	if (increases > budget.skillIncreases) then
		return false, string.format("Too many skill increases (%d of %d).", increases, budget.skillIncreases)
	end

	-- Lore (player/chargen picks only — staff grants live in DATA_ADMIN_LORES).
	-- Lores the character already owns are grandfathered so a newly forbidden
	-- lore can't soft-lock their next level-up/respec.
	local ownedLores = {}

	for _, dataKey in ipairs({rpg.DATA_LORE, rpg.DATA_ADMIN_LORES}) do
		local owned = character.GetData and character:GetData(dataKey)

		if (istable(owned)) then
			for loreId in pairs(owned) do
				ownedLores[loreId] = true
			end
		end
	end

	local loreCount = 0

	for loreId, rank in pairs(istable(draft.lore) and draft.lore or {}) do
		if (!rpg.lores.list[loreId]) then
			return false, "Unknown lore: " .. tostring(loreId)
		end

		if ((tonumber(rank) or 0) > 0) then
			if (!ownedLores[loreId] and rpg.IsPlayerSelectableLore and !rpg.IsPlayerSelectableLore(loreId)) then
				return false, "Forbidden lores are not commonly available when building your character. Contact staff if you believe you should have one via a DM ticket."
			end

			loreCount = loreCount + 1

			-- Forbidden lores the character already owns are grandfathered;
			-- the origin gate would otherwise evict them on the next build.
			local loreDef = rpg.lores.list[loreId]
			local skipOrigin = ownedLores[loreId] and loreDef and loreDef.forbidden == true
			local loreOk, loreErr = true, nil

			if (!skipOrigin and rpg.IsLoreAllowedForOrigin) then
				loreOk, loreErr = rpg.IsLoreAllowedForOrigin(
					loreId, draft.ancestry, draft.heritage, draft.background, bioTier, bioAttuned)
			end

			if (!loreOk) then
				return false, loreErr
			end
		end
	end

	if (loreCount > budget.lores) then
		return false, string.format("Too many lores (%d of %d).", loreCount, budget.lores)
	end

	-- Feats: budget per kind, plus prerequisites resolved against the draft itself.
	local counts = rpg.CountDraftFeats(draft)
	local limits = {
		class = budget.classFeats,
		skill = budget.skillFeats,
		general = budget.generalFeats,
		ancestry = budget.ancestryFeats
	}

	for kind, limit in pairs(limits) do
		if ((counts[kind] or 0) > limit) then
			return false, string.format("Too many %s feats (%d of %d).", kind, counts[kind], limit)
		end
	end

	local draftFeats = istable(draft.feats) and draft.feats or {}
	draftFeats.level = level
	draftFeats.ancestry = draft.ancestry

	for _, featId in ipairs(draftFeats) do
		local featOk, featErr = rpg.CheckFeatPrereqs(character, featId, draftFeats, resolved, draft.class)

		if (!featOk) then
			return false, string.format("%s: %s", (rpg.feats.list[featId] or {}).name or featId, tostring(featErr))
		end
	end

	draftFeats.level = nil
	draftFeats.ancestry = nil

	if (istable(draft.languages)) then
		local floors = rpg.GetLanguageAdminFloorMap and rpg.GetLanguageAdminFloorMap(character) or {}
		local cleanLang = rpg.SanitizeLanguageAllocMap and rpg.SanitizeLanguageAllocMap(draft.languages)
			or draft.languages
		cleanLang = rpg.ClampLanguageAllocToAdminFloors and rpg.ClampLanguageAllocToAdminFloors(cleanLang, floors)
			or cleanLang
		local langPool = rpg.GetLanguagePointPoolForDraft
			and rpg.GetLanguagePointPoolForDraft(character, draft.feats, draft)
			or (rpg.GetLanguagePointPoolForFeatIds and rpg.GetLanguagePointPoolForFeatIds(draft.feats))
			or math.max(0, math.floor(tonumber(ix.config.Get("havenRpgCreationPointsLanguage", 300)) or 300))
		local langSpent = rpg.LanguagePoolCostTotal and rpg.LanguagePoolCostTotal(cleanLang, floors) or 0

		if (langSpent > langPool) then
			return false, string.format("Too many language points spent (%d of %d).", langSpent, langPool)
		end

		draft.languages = cleanLang
	end

	return true, nil, budget, attributes, resolved
end

--- Validate then write a build onto the character.
-- @realm server
function rpg.ApplySf2eBuild(character, draft)
	local wasIncomplete = character:GetData(rpg.DATA_SHEET_COMPLETE) != true
	local ok, err, budget, attributes, skills = rpg.ValidateSf2eBuild(character, draft)

	if (!ok) then
		return false, err
	end

	local classDef = rpg.ResolveClassDef(draft.class)
	local level = budget.level

	for _, key in ipairs(rpg.ATTR_KEYS) do
		character:SetAttrib(key, attributes[key])
	end

	character:SetData(rpg.DATA_ANCESTRY, draft.ancestry)
	character:SetData(rpg.DATA_HERITAGE, draft.heritage)
	character:SetData(rpg.DATA_BACKGROUND, draft.background)

	local appliedBackground = rpg.ResolveBackgroundDef(draft.background, draft.customBackground)

	if (appliedBackground and appliedBackground.isCustom) then
		character:SetData(rpg.DATA_CUSTOM_BACKGROUND, draft.customBackground)
	else
		character:SetData(rpg.DATA_CUSTOM_BACKGROUND, nil)
	end

	character:SetData(rpg.DATA_CLASS, draft.class)
	character:SetData(rpg.DATA_SUBCLASS, isstring(draft.subclass) and draft.subclass or "")
	character:SetData(rpg.DATA_LEVEL, level)
	character:SetData(rpg.DATA_SKILL_RANKS, rpg.NormalizeSkillRankMap(skills))
	character:SetData(rpg.DATA_LORE, rpg.CopyTable(draft.lore, {}))
	character:SetData(rpg.DATA_ATTRIBUTE_BOOSTS, rpg.CopyTable(draft.boosts, {}))

	local feats = {}

	for _, featId in ipairs(istable(draft.feats) and draft.feats or {}) do
		featId = rpg.NormalizeFeatId(featId)

		if (rpg.feats.list[featId]) then
			feats[#feats + 1] = featId
		end
	end

	character:SetData(rpg.DATA_FEATS, feats)

	-- Proficiency ranks come from the class chassis, then scale with level.
	local weaponProf = rpg.CopyTable(classDef.weapons, {})
	local armorProf
	local perceptionRank = math.floor(tonumber(classDef.perception) or rpg.RANK_TRAINED)
	local saves = istable(classDef.saves) and classDef.saves or {fort = 1, ref = 1, will = 1}

	local function scaleRank(rank, level)
		rank = math.floor(tonumber(rank) or 0)

		if (rank <= 0) then
			return 0
		end

		if (rank >= rpg.RANK_EXPERT) then
			if (level >= 17) then
				return rpg.RANK_LEGENDARY
			end

			if (level >= 7) then
				return rpg.RANK_MASTER
			end

			return rpg.RANK_EXPERT
		end

		if (level >= 19) then
			return rpg.RANK_LEGENDARY
		end

		if (level >= 11) then
			return rpg.RANK_MASTER
		end

		if (level >= 3) then
			return rpg.RANK_EXPERT
		end

		return rpg.RANK_TRAINED
	end

	for key, rank in pairs(weaponProf) do
		weaponProf[key] = scaleRank(rank, level)
	end

	character:SetData(rpg.DATA_WEAPON_PROF, weaponProf)

	armorProf = {}

	for _, category in ipairs({"unarmored", "light", "medium", "heavy"}) do
		local rank = rpg.GetArmorProfRank(character, category)

		if (rank > 0) then
			armorProf[category] = rank
		end
	end

	character:SetData(rpg.DATA_ARMOR_PROF, armorProf)
	character:SetData(rpg.DATA_PERCEPTION_RANK, scaleRank(perceptionRank, level))
	character:SetData(rpg.DATA_SAVE_FORT, scaleRank(saves.fort, level))
	character:SetData(rpg.DATA_SAVE_REF, scaleRank(saves.ref, level))
	character:SetData(rpg.DATA_SAVE_WILL, scaleRank(saves.will, level))

	-- Keep a copy of the raw draft so admins can inspect or re-import a sheet.
	character:SetData(rpg.DATA_BUILD, {
		ancestry = draft.ancestry,
		heritage = draft.heritage,
		background = draft.background,
		customBackground = (appliedBackground and appliedBackground.isCustom)
			and rpg.CopyTable(draft.customBackground, {})
			or nil,
		class = draft.class,
		subclass = draft.subclass,
		level = level,
		boosts = rpg.CopyTable(draft.boosts, {}),
		skillRanks = skills,
		lore = rpg.CopyTable(draft.lore, {}),
		feats = feats
	})

	character:SetData(rpg.DATA_SHEET_COMPLETE, true)
	character:SetData(rpg.DATA_FORCE_RESPEC, false)
	character:SetData(rpg.DATA_ALLOW_RESPEC, false)
	character:SetData(rpg.DATA_LAST_RESPEC, os.time())
	character:SetData(rpg.DATA_DYING, 0)
	character:SetData(rpg.DATA_WOUNDED, 0)
	character:SetData(rpg.DATA_DOOMED, 0)
	character:SetData(rpg.DATA_CONDITIONS, {})

	-- Full rebuild matches the spent level; remaining pending is restored by ApplyLevelUpBuild.
	if (rpg.SetPendingLevels) then
		rpg.SetPendingLevels(character, 0)
	end

	-- Replikas finish first chargen at level 1, then get Level Up clicks up to their
	-- intended start (level 1 + post-gen bonus). Force / major-patch respec must NOT
	-- re-grant those clicks when the sheet is already at or above that start
	-- (e.g. a level 5 Replika must stay 5, not become 7).
	if (wasIncomplete and rpg.PostGenBonusLevelsForCharacter and rpg.AddPendingLevels) then
		local bonus = math.max(0, math.floor(tonumber(rpg.PostGenBonusLevelsForCharacter(character)) or 0))
		local intendedStart = (rpg.StartingLevelForCharacter and rpg.StartingLevelForCharacter(character) or 1) + bonus
		local need = math.max(0, intendedStart - level)

		if (bonus > 0 and need > 0) then
			rpg.AddPendingLevels(character, math.min(bonus, need))
		end
	end

	if (!character:GetData(rpg.DATA_ALLEGIANCE)) then
		character:SetData(rpg.DATA_ALLEGIANCE, rpg.GetDefaultPlayerAllegiance and rpg.GetDefaultPlayerAllegiance() or rpg.DEFAULT_ALLEGIANCE_PLAYER)
	end

	-- Focus pool is fully derived; set the max first so GetFocusMax sees the new feats.
	local focusMax = rpg.GetFocusMax(character)

	character:SetData(rpg.DATA_FOCUS_MAX, focusMax)
	character:SetData(rpg.DATA_FOCUS_POINTS, focusMax)

	if (classDef.requiresBioresonance) then
		character:SetData(rpg.DATA_SPELL_SLOTS, rpg.GetSpellSlotsForLevel(level))
	else
		character:SetData(rpg.DATA_SPELL_SLOTS, {})
	end

	for _, featId in ipairs(feats) do
		local feat = rpg.feats.list[featId]

		if (feat and isfunction(feat.OnApply)) then
			local applyOk, applyErr = pcall(feat.OnApply, feat, character)

			if (!applyOk) then
				ErrorNoHalt(string.format("[Haven RPG] Feat '%s' OnApply failed: %s\n", featId, tostring(applyErr)))
			end
		end
	end

	-- After feats so linguist bonuses are already on the character pool.
	if (istable(draft.languages) and rpg.ApplyLanguageRespec) then
		local langOk, langErr = rpg.ApplyLanguageRespec(character, draft.languages)

		if (!langOk) then
			return false, langErr
		end
	end

	rpg.RefreshPhysicalStats(character)

	return true
end

function charMeta:Sf2eApplyBuild(draft)
	return rpg.ApplySf2eBuild(self, draft)
end

function charMeta:Sf2eGetLevel()
	return rpg.GetLevel(self)
end

function charMeta:Sf2eHasFeat(id)
	return rpg.HasFeat(self, id)
end
