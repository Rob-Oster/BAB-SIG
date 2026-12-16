-- SF2e character sheet resolver: attributes, skills, AC, HP, Speed, saves, Perception.

local rpg = ix.haven.rpg

--- Helix notifies / combat chat render em dashes poorly. Prefer ASCII separators.
function rpg.ScrubUiText(text)
	if (!isstring(text)) then
		return text
	end

	text = string.gsub(text, "—", "; ")
	text = string.gsub(text, "–", "-")

	return text
end

do
	local meta = FindMetaTable("Player")

	if (meta and !meta._havenRpgNotifyScrubbed) then
		local oldNotify = meta.Notify

		function meta:Notify(message)
			return oldNotify(self, rpg.ScrubUiText(message))
		end

		meta._havenRpgNotifyScrubbed = true
	end
end

--- Attribute modifier is stored directly on Helix attributes (boosts = modifier value).
function rpg.GetAttributeModifier(character, key)
	if (!character or !isstring(key)) then return 0 end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return 0 end
	return math.floor(tonumber(character:GetAttribute(key, 0)) or 0)
end

function rpg.GetLevel(character)
	if (!character) then return 1 end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return 1 end
	return math.Clamp(math.floor(tonumber(character:GetData(rpg.DATA_LEVEL, 1)) or 1), 1, 20)
end

function rpg.GetSkillRank(character, skillId)
	if (!character or !isstring(skillId)) then return rpg.RANK_UNTRAINED end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return rpg.RANK_UNTRAINED end
	skillId = rpg.NormalizeSkillId(skillId)
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {})
	if (!istable(ranks)) then ranks = {} end
	local rank = math.floor(tonumber(ranks[skillId]) or 0)
	-- Legacy sheets may still store arcana/religion; fold them into occultism when reading.
	if (skillId == "occultism") then
		rank = math.max(rank, math.floor(tonumber(ranks.arcana) or 0))
		rank = math.max(rank, math.floor(tonumber(ranks.religion) or 0))
	end
	-- Staff Force Award skill ranks are a floor and never spend build budget.
	if (rpg.GetAdminSkillRank) then
		rank = math.max(rank, rpg.GetAdminSkillRank(character, skillId))
	end
	return math.Clamp(rank, 0, rpg.RANK_LEGENDARY)
end

function rpg.GetLoreRank(character, loreId)
	if (!character or !isstring(loreId)) then return rpg.RANK_UNTRAINED end

	local lores = character:GetData(rpg.DATA_LORE, {})
	local playerRank = 0

	if (istable(lores)) then
		playerRank = math.Clamp(math.floor(tonumber(lores[loreId]) or 0), 0, rpg.RANK_LEGENDARY)
	end

	local adminLores = rpg.SanitizeAdminLoreMap
		and rpg.SanitizeAdminLoreMap(character:GetData(rpg.DATA_ADMIN_LORES))
		or {}
	local adminRank = math.Clamp(math.floor(tonumber(adminLores[loreId]) or 0), 0, rpg.RANK_LEGENDARY)

	return math.max(playerRank, adminRank)
end

function rpg.HasFeat(character, featId)
	if (!character or !isstring(featId)) then return false end

	featId = rpg.NormalizeFeatId(featId)

	if (rpg.HasAdminFeat and rpg.HasAdminFeat(character, featId)) then
		return true
	end

	local feats = character:GetData(rpg.DATA_FEATS, {})
	if (!istable(feats)) then return false end
	if (feats[1]) then
		for _, id in ipairs(feats) do
			if (rpg.NormalizeFeatId(id) == featId) then return true end
		end
		return false
	end
	return feats[featId] == true or feats[rpg.NormalizeFeatId(featId)] == true
end

function rpg.GetFeatList(character)
	local feats = character and character:GetData(rpg.DATA_FEATS, {}) or {}
	local out = {}
	local seen = {}
	if (!istable(feats)) then feats = {} end
	if (feats[1]) then
		for _, id in ipairs(feats) do
			local norm = rpg.NormalizeFeatId and rpg.NormalizeFeatId(id) or id
			if (!seen[norm]) then
				seen[norm] = true
				out[#out + 1] = id
			end
		end
	else
		for id, on in pairs(feats) do
			if (on) then
				local norm = rpg.NormalizeFeatId and rpg.NormalizeFeatId(id) or id
				if (!seen[norm]) then
					seen[norm] = true
					out[#out + 1] = id
				end
			end
		end
	end

	-- Staff Force Award feats are part of the character, outside the build budget.
	if (rpg.GetAdminFeatList) then
		for _, featId in ipairs(rpg.GetAdminFeatList(character)) do
			local norm = rpg.NormalizeFeatId and rpg.NormalizeFeatId(featId) or featId
			if (!seen[norm]) then
				seen[norm] = true
				out[#out + 1] = featId
			end
		end
	end

	return out
end

function rpg.GetClassDef(character)
	return rpg.ResolveClassDef(character and character:GetData(rpg.DATA_CLASS))
end

function rpg.GetAncestryDef(character)
	local id = character and character:GetData(rpg.DATA_ANCESTRY)
	return id and rpg.ancestries.list[id] or nil
end

function rpg.GetHeritageDef(character)
	local id = character and character:GetData(rpg.DATA_HERITAGE)
	id = rpg.NormalizeHeritageId and rpg.NormalizeHeritageId(id) or id
	return id and rpg.heritages.list[id] or nil
end

function rpg.GetBackgroundDef(character)
	if (!character) then
		return nil
	end

	return rpg.ResolveBackgroundDef(
		character:GetData(rpg.DATA_BACKGROUND),
		character:GetData(rpg.DATA_CUSTOM_BACKGROUND)
	)
end

function rpg.GetPerceptionRank(character)
	if (!character) then return rpg.RANK_UNTRAINED end
	return math.Clamp(math.floor(tonumber(character:GetData(rpg.DATA_PERCEPTION_RANK, rpg.RANK_TRAINED)) or rpg.RANK_TRAINED), 0, rpg.RANK_LEGENDARY)
end

function rpg.GetSaveRank(character, saveKey)
	local dataKey = saveKey == "fort" and rpg.DATA_SAVE_FORT
		or saveKey == "ref" and rpg.DATA_SAVE_REF
		or rpg.DATA_SAVE_WILL
	local fallback = rpg.RANK_TRAINED
	local classDef = rpg.GetClassDef(character)
	if (classDef and classDef.saves and classDef.saves[saveKey]) then
		fallback = classDef.saves[saveKey]
	end
	return math.Clamp(math.floor(tonumber(character:GetData(dataKey, fallback)) or fallback), 0, rpg.RANK_LEGENDARY)
end

function rpg.GetWeaponProfRank(character, category)
	local t = character and character:GetData(rpg.DATA_WEAPON_PROF, {}) or {}
	if (!istable(t)) then t = {} end
	local rank = math.Clamp(math.floor(tonumber(t[category]) or 0), 0, rpg.RANK_LEGENDARY)

	if (rpg.GetAdminWeaponProfRank) then
		rank = math.max(rank, rpg.GetAdminWeaponProfRank(character, category))
	end

	return math.Clamp(rank, 0, rpg.RANK_LEGENDARY)
end

--- Armor rank from the class, then that class's armor features, then feats.
--- SF2e does not run armor through the skill ladder (expert at 3, master at 11).
function rpg.GetArmorProfRank(character, category)
	category = category or "unarmored"

	local classDef = rpg.GetClassDef(character)
	local level = rpg.GetLevel(character)
	local rank = 0

	if (classDef and istable(classDef.armor)) then
		rank = math.floor(tonumber(classDef.armor[category]) or 0)
	end

	-- Soldier: Protected (7) raises trained categories to expert.
	-- Juggernaut (13) raises expert medium and heavy armor to master.
	if (classDef and classDef.sf2eId == "soldier") then
		if (level >= 7 and rank == rpg.RANK_TRAINED) then
			rank = rpg.RANK_EXPERT
		end

		if (level >= 13 and (category == "medium" or category == "heavy") and rank >= rpg.RANK_EXPERT) then
			rank = math.max(rank, rpg.RANK_MASTER)
		end
	end

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]

		if (!feat) then
			continue
		end

		if (istable(feat.trainArmor)) then
			for _, trainedCategory in ipairs(feat.trainArmor) do
				if (trainedCategory == category and rank < rpg.RANK_TRAINED) then
					rank = rpg.RANK_TRAINED
				end
			end
		end

		if (feat.armorProfImprove == category) then
			rank = rank + 1
		end
	end

	if (rpg.GetAdminArmorProfRank) then
		rank = math.max(rank, rpg.GetAdminArmorProfRank(character, category))
	end

	return math.Clamp(rank, rpg.RANK_UNTRAINED, rpg.RANK_LEGENDARY)
end

local function readArmorNumber(value, fallback)
	if (value == nil or value == false or value == "") then
		return fallback
	end

	return tonumber(value) or fallback
end

--- Situational AC pieces. Same-type bonuses do not stack; a bonus and a penalty of one type both apply.
function rpg.GetAcModifierTotal(character, context)
	local circumstance, status = {}, {}
	local item = {}

	if (character) then
		for _, featId in ipairs(rpg.GetFeatList(character)) do
			local feat = rpg.feats.list[featId]
			local bonus = feat and tonumber(feat.acBonus) or 0

			if (bonus != 0) then
				local bonusType = feat.acBonusType or "circumstance"

				if (bonusType == "status") then
					status[#status + 1] = bonus
				elseif (bonusType == "item") then
					-- Item bonuses from armor itself are applied separately.
				else
					circumstance[#circumstance + 1] = bonus
				end
			end
		end

		-- Staff Force Award AC is an untyped sheet bonus (survives respec).
		local adminAc = rpg.GetAdminAcBonus and rpg.GetAdminAcBonus(character) or 0

		if (adminAc != 0) then
			item[#item + 1] = adminAc
		end
	end

	local combatant = context and context.combatant

	if (istable(combatant)) then
		local coverBonus = tonumber(context.coverBonus) or 0

		if (coverBonus > 0) then
			circumstance[#circumstance + 1] = coverBonus
		end

		if (combatant.conditions and combatant.conditions.raised_shield) then
			circumstance[#circumstance + 1] = tonumber(combatant.shieldAcBonus) or 2
		end

		-- Off-guard is a circumstance penalty. Prone and unconscious include it.
		-- It applies against every Strike, and it does not stack with itself.
		if (rpg.HasCondition and (
			rpg.HasCondition(combatant, "off_guard")
			or rpg.HasCondition(combatant, "prone")
			or rpg.HasCondition(combatant, "unconscious")
		)) then
			circumstance[#circumstance + 1] = -2
		end

		if (rpg.GetConditionValue) then
			local frightened = rpg.GetConditionValue(combatant, "frightened")
			local sickened = rpg.GetConditionValue(combatant, "sickened")
			local clumsy = rpg.GetConditionValue(combatant, "clumsy")

			if (rpg.HasCondition and rpg.HasCondition(combatant, "encumbered")) then
				clumsy = math.max(clumsy, 1)
			end

			if (frightened > 0) then
				status[#status + 1] = -frightened
			end

			if (sickened > 0) then
				status[#status + 1] = -sickened
			end

			if (clumsy > 0) then
				status[#status + 1] = -clumsy
			end
		end

		if (rpg.HasCondition and rpg.HasCondition(combatant, "fatigued")) then
			status[#status + 1] = -1
		end

		if (rpg.HasCondition and rpg.HasCondition(combatant, "unconscious")) then
			status[#status + 1] = -4
		end
	end

	if (!rpg.SumBonuses) then
		local total = 0

		for _, value in ipairs(circumstance) do
			total = total + value
		end

		for _, value in ipairs(status) do
			total = total + value
		end

		for _, value in ipairs(item) do
			total = total + value
		end

		return total
	end

	return rpg.SumBonuses({
		circumstance = circumstance,
		status = status,
		item = item
	})
end

--- Skill check modifier = attribute + proficiency bonus.
function rpg.GetSkillModifier(character, skillId)
	local def = rpg.skills.list[skillId]
	if (!def) then return 0 end
	local attr = def.attribute or "int"
	local rank = rpg.GetSkillRank(character, skillId)
	local level = rpg.GetLevel(character)
	return rpg.GetAttributeModifier(character, attr) + rpg.ProficiencyBonus(level, rank)
end

function rpg.GetPerceptionModifier(character)
	local level = rpg.GetLevel(character)
	local rank = rpg.GetPerceptionRank(character)
	return rpg.GetAttributeModifier(character, "wis") + rpg.ProficiencyBonus(level, rank)
end

function rpg.GetSaveModifier(character, saveKey)
	local attr = saveKey == "fort" and "con" or saveKey == "ref" and "dex" or "wis"
	local level = rpg.GetLevel(character)
	local rank = rpg.GetSaveRank(character, saveKey)
	local total = rpg.GetAttributeModifier(character, attr) + rpg.ProficiencyBonus(level, rank)
	local armor = rpg.GetEquippedArmorItem(character)

	if (armor and rpg.GetArmorResilientBonus) then
		total = total + rpg.GetArmorResilientBonus(armor)
	end

	if (rpg.SumFeatField) then
		if (saveKey == "fort") then
			total = total + rpg.SumFeatField(character, "fortSaveBonus")
		elseif (saveKey == "ref") then
			total = total + rpg.SumFeatField(character, "refSaveBonus")
		elseif (saveKey == "will") then
			total = total + rpg.SumFeatField(character, "willSaveBonus")
		end
	end

	return total
end

--- Extra weapon damage dice when Power Attacking with Savage Attacker.
-- Breakpoints: +1 (1–9), +2 (10–17), +3 (18–20).
function rpg.GetPowerAttackExtraDice(level)
	level = math.Clamp(math.floor(tonumber(level) or 1), 1, 20)

	if (level >= 18) then
		return 3
	end

	if (level >= 10) then
		return 2
	end

	return 1
end

--- Equipped armor item with SF fields, or nil.
--- Prefers Haven equipment-pane slots (chest / body), then legacy Helix outfit Equip.
function rpg.GetEquippedArmorItem(character)
	if (!character) then return nil end

	if (character.GetCharPanel) then
		local panel = character:GetCharPanel()

		if (panel and panel.GetItems) then
			for _, item in pairs(panel:GetItems()) do
				if (item and item.sfArmorCategory) then
					return item
				end
			end
		end
	end

	local inv = character:GetInventory()

	if (!inv) then
		return nil
	end

	for _, item in pairs(inv:GetItems()) do
		if (item and item.GetData and item:GetData("equip") and item.sfArmorCategory) then
			return item
		end
	end

	return nil
end

--- AC = 10 + Dexterity (up to the armor's Dex Cap) + proficiency + the armor's item bonus.
--- A negative Dexterity modifier still applies. Untrained armor adds no proficiency, but the item bonus remains.
--- context.combatant adds cover, a raised shield, and conditions. Same-type bonuses do not stack.
function rpg.GetArmorClass(character, context)
	if (!character) then return 10 end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return 10 end
	local dex = rpg.GetAttributeModifier(character, "dex")
	local armor = rpg.GetEquippedArmorItem(character)
	local category = "unarmored"
	local itemBonus = 0
	local dexCap = 999
	if (armor) then
		category = armor.sfArmorCategory or "light"
		itemBonus = readArmorNumber(armor.sfAcBonus, 0)

		if (rpg.GetArmorGradeAcBonus) then
			itemBonus = itemBonus + rpg.GetArmorGradeAcBonus(armor)
		end

		dexCap = readArmorNumber(armor.sfDexCap, 999)
	end
	-- The cap limits the bonus only. A penalty from Dexterity still lowers AC.
	local dexUsed = math.min(dex, dexCap)
	local level = rpg.GetLevel(character)
	local armorRank = rpg.GetArmorProfRank(character, category)
	local prof = rpg.ProficiencyBonus(level, armorRank)

	return 10 + dexUsed + prof + itemBonus + rpg.GetAcModifierTotal(character, context)
end

--- Focus pool size: class base plus every feat that widens it.
function rpg.GetFocusMax(character)
	if (!character) then return 0 end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return 0 end

	local classDef = rpg.GetClassDef(character)
	local total = tonumber(classDef and classDef.focusPoints) or 0

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]

		if (feat) then
			total = total + (tonumber(feat.focusPoints) or 0) + (tonumber(feat.focusPointsBonus) or 0)
		end
	end

	return math.Clamp(math.floor(total), 0, 3)
end

--- Currently available focus points, clamped to the pool.
function rpg.GetFocusPoints(character)
	if (!character) then return 0 end

	local max = rpg.GetFocusMax(character)

	return math.Clamp(math.floor(tonumber(character:GetData(rpg.DATA_FOCUS_POINTS, max)) or max), 0, max)
end

--- Key attribute value meaning "whichever attribute is currently highest".
rpg.KEY_ATTRIBUTE_WILDCARD = "wildcard"

--- Subclass table (from the class definition) for a subclass id, or nil.
function rpg.GetSubclassDef(classDef, subclassId)
	if (!istable(classDef) or !istable(classDef.subclasses) or !isstring(subclassId) or subclassId == "") then
		return nil
	end

	if (rpg.NormalizeSubclassId) then
		subclassId = rpg.NormalizeSubclassId(subclassId)
	end

	for _, sub in ipairs(classDef.subclasses) do
		if (sub.id == subclassId) then
			return sub
		end
	end

	return nil
end

--- Class DC key attribute for a class and subclass id. A subclass keyAttribute overrides the class one.
--- "wildcard" resolves to the character's highest attribute; ties prefer the class key attribute.
-- @return string Attribute key (str, dex, con, int, wis, cha) or "wildcard" when no character is given.
function rpg.ResolveClassDCKey(classDef, subclassId, character)
	local classKey = (classDef and isstring(classDef.keyAttribute) and classDef.keyAttribute) or "int"
	local sub = rpg.GetSubclassDef(classDef, subclassId)
	local key = (sub and isstring(sub.keyAttribute) and sub.keyAttribute != "") and string.lower(sub.keyAttribute) or classKey

	if (key != rpg.KEY_ATTRIBUTE_WILDCARD) then
		return key
	end

	if (!character) then
		return key
	end

	local best, bestValue = nil, -math.huge

	for _, attr in ipairs(rpg.ATTR_KEYS) do
		local value = rpg.GetAttributeModifier(character, attr)

		if (value > bestValue or (value == bestValue and attr == classKey)) then
			best, bestValue = attr, value
		end
	end

	return best or classKey
end

--- Key attribute used for this character's Class DC.
function rpg.GetClassDCKey(character)
	if (!character) then
		return "int"
	end

	local subclassId = character:GetData(rpg.DATA_SUBCLASS, "")

	return rpg.ResolveClassDCKey(rpg.GetClassDef(character), subclassId, character)
end

--- Short label for UI (e.g. "WIS" or "Highest").
function rpg.GetKeyAttributeLabel(key)
	if (key == rpg.KEY_ATTRIBUTE_WILDCARD) then
		return "Highest"
	end

	return string.upper(tostring(key or "int"))
end

--- Class DC = 10 + key attribute + class proficiency (trained; Expert 9, Master 17).
--- The key attribute comes from the subclass when it defines one, otherwise from the class.
function rpg.GetClassDC(character)
	if (!character) then
		return 10
	end

	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then
		return 10
	end

	local key = rpg.GetClassDCKey(character)
	local level = rpg.GetLevel(character)
	local rank = rpg.RANK_TRAINED

	if (level >= 17) then
		rank = rpg.RANK_MASTER
	elseif (level >= 9) then
		rank = rpg.RANK_EXPERT
	end

	return 10 + rpg.GetAttributeModifier(character, key) + rpg.ProficiencyBonus(level, rank)
end

--- Spell slots by rank for a given character level (SF2e mystic-style, cap 4/rank).
function rpg.GetSpellSlotsForLevel(level)
	level = math.Clamp(math.floor(tonumber(level) or 1), 1, 20)
	local slots = {}

	for rank = 1, 10 do
		local unlock = rank * 2 - 1

		if (level >= unlock) then
			local count = 2

			if (level >= unlock + 1) then
				count = 3
			end

			if (level >= unlock + 2) then
				count = 4
			end

			slots[rank] = math.min(4, count)
		end
	end

	return slots
end

function rpg.GetSpellSlots(character)
	if (!character) then
		return {}
	end

	local classDef = rpg.GetClassDef(character)

	if (!classDef or !classDef.requiresBioresonance) then
		return {}
	end

	local stored = character:GetData(rpg.DATA_SPELL_SLOTS)

	if (istable(stored) and next(stored)) then
		return stored
	end

	return rpg.GetSpellSlotsForLevel(rpg.GetLevel(character))
end

--- Dice notation like "2d8+4", "19d12+21", or "1d4". Returns the rolled total.
function rpg.RollDice(expr)
	if (isnumber(expr)) then
		return math.max(0, math.floor(expr))
	end

	expr = tostring(expr or "1d4"):lower():gsub("%s", "")
	local count, sides, bonus = string.match(expr, "^(%d+)d(%d+)([%+%-]%d+)$")

	if (!count) then
		count, sides = string.match(expr, "^(%d+)d(%d+)$")
		bonus = "0"
	end

	if (!count) then
		return math.max(0, math.floor(tonumber(expr) or 0))
	end

	count = math.max(0, tonumber(count) or 1)
	sides = math.max(1, tonumber(sides) or 4)
	bonus = tonumber(bonus) or 0
	local total = bonus

	-- Allow 0dX+N flat bonuses while still supporting huge pools like 19d12+21.
	for _ = 1, count do
		total = total + math.random(1, sides)
	end

	return math.max(0, math.floor(total))
end

--- Spellcasting modifier: class key attribute (Wisdom for Resonant).
function rpg.GetSpellcastingModifier(character)
	if (!character) then
		return 0
	end

	local classDef = rpg.GetClassDef(character)
	local key = classDef and classDef.keyAttribute or "wis"

	return rpg.GetAttributeModifier(character, key)
end

--- Highest spell rank this character can currently cast.
function rpg.GetMaxSpellRank(character)
	if (!character) then
		return 0
	end

	local slots = rpg.GetSpellSlots(character)
	local maxRank = 0

	for rank, count in pairs(istable(slots) and slots or {}) do
		rank = tonumber(rank) or 0

		if (rank > maxRank and (tonumber(count) or 0) > 0) then
			maxRank = rank
		end
	end

	if (maxRank <= 0) then
		local classDef = rpg.GetClassDef(character)

		if (classDef and classDef.requiresBioresonance) then
			maxRank = math.min(10, math.floor((rpg.GetLevel(character) + 1) / 2))
		end
	end

	return maxRank
end

--- Spells this character can pick in combat: cantrips, focus, and ranked spells they have slots for.
function rpg.GetKnownSpells(character)
	local out = {}

	if (!character) then
		return out
	end

	local classDef = rpg.GetClassDef(character)
	local isCaster = classDef and classDef.requiresBioresonance
	local granted = {}

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]

		if (feat and feat.grantsSpell) then
			granted[feat.grantsSpell] = true
			isCaster = true
		end
	end

	if (!isCaster) then
		return out
	end

	local maxRank = rpg.GetMaxSpellRank(character)

	for id, spell in pairs(rpg.spells.list) do
		local rank = math.floor(tonumber(spell.rank) or 0)
		local traits = spell.traits or {}
		local isCantrip = rank <= 0 or spell.cantrip
		local isFocus = spell.focus or spell.cost == "focus"

		for _, trait in ipairs(traits) do
			if (trait == "cantrip") then
				isCantrip = true
			end

			if (trait == "focus") then
				isFocus = true
			end
		end

		if (rpg.CharacterCanAccessSpell and !rpg.CharacterCanAccessSpell(character, spell)) then
			continue
		end

		if (granted[id] or isCantrip or isFocus or rank <= maxRank) then
			local damage = spell.damage

			if (isCantrip and rpg.GetScaledCantripDamage) then
				damage = rpg.GetScaledCantripDamage(character, spell) or damage
			end

			out[#out + 1] = {
				id = id,
				name = spell.name or id,
				rank = rank,
				cost = spell.cost or (isFocus and "focus" or (isCantrip and "2" or "2")),
				description = (rpg.GetSpellDescription and rpg.GetSpellDescription(character, spell)) or (spell.description or ""),
				focus = isFocus,
				cantrip = isCantrip,
				range = tonumber(spell.range) or 30,
				save = spell.save,
				damage = damage,
				healing = spell.healing,
				damageType = spell.damageType,
				requiresSubclass = spell.requiresSubclass
			}
		end
	end

	table.sort(out, function(a, b)
		if (a.rank != b.rank) then
			return a.rank < b.rank
		end

		return (a.name or "") < (b.name or "")
	end)

	return out
end

--- Every lore the character is trained in, sorted by name.
--- Includes staff-granted lores (`DATA_ADMIN_LORES`) and resolves custom lore display.
function rpg.GetLoreList(character)
	local out = {}

	if (!character) then return out end

	local merged = {}
	local playerLores = character:GetData(rpg.DATA_LORE, {})
	local adminLores = rpg.SanitizeAdminLoreMap
		and rpg.SanitizeAdminLoreMap(character:GetData(rpg.DATA_ADMIN_LORES))
		or {}

	if (istable(playerLores)) then
		for id, rank in pairs(playerLores) do
			rank = math.floor(tonumber(rank) or 0)

			if (rank > 0) then
				merged[id] = rank
			end
		end
	end

	for id, rank in pairs(adminLores) do
		merged[id] = math.max(merged[id] or 0, rank)
	end

	local customData = rpg.SanitizeCustomLore
		and rpg.SanitizeCustomLore(character:GetData(rpg.DATA_CUSTOM_LORE))
		or nil

	for id, rank in pairs(merged) do
		local def = rpg.ResolveLoreDef and rpg.ResolveLoreDef(id, customData) or rpg.lores.list[id]

		out[#out + 1] = {
			id = id,
			rank = rank,
			name = def and def.name or id,
			category = def and def.category or "trade",
			adminGranted = (tonumber(adminLores[id]) or 0) > 0,
			isCustom = def and def.isCustom == true,
			modifier = rpg.GetAttributeModifier(character, "int")
				+ rpg.ProficiencyBonus(rpg.GetLevel(character), rank)
		}
	end

	table.sort(out, function(a, b) return a.name < b.name end)

	return out
end

--- Lore check modifier (Intelligence based).
function rpg.GetLoreModifier(character, loreId)
	return rpg.GetAttributeModifier(character, "int")
		+ rpg.ProficiencyBonus(rpg.GetLevel(character), rpg.GetLoreRank(character, loreId))
end

function rpg.GetMaxHitPoints(character)
	if (!character) then return 10 end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return 10 end
	local ancestry = rpg.GetAncestryDef(character)
	local heritage = rpg.GetHeritageDef(character)
	local classDef = rpg.GetClassDef(character)
	local level = rpg.GetLevel(character)
	local con = rpg.GetAttributeModifier(character, "con")
	local ancestryHp = (ancestry and tonumber(ancestry.hitPoints)) or 8
	if (heritage and heritage.hitPointsBonus) then
		ancestryHp = ancestryHp + (tonumber(heritage.hitPointsBonus) or 0)
	end
	local classHp = (classDef and tonumber(classDef.hpPerLevel)) or 8
	-- Ancestry HP once + (class HP + CON) per level
	local hp = ancestryHp + (classHp + con) * level
	-- Feat bonuses
	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (feat) then
			if (feat.hitPointsBonus) then
				hp = hp + (tonumber(feat.hitPointsBonus) or 0)
			end
			if (feat.hitPointsPerLevel) then
				hp = hp + (tonumber(feat.hitPointsPerLevel) or 0) * level
			end
		end
	end

	-- Staff Force Award max HP (survives respec; does not spend build budget).
	if (rpg.GetAdminMaxHpBonus) then
		hp = hp + rpg.GetAdminMaxHpBonus(character)
	end

	return math.max(1, math.floor(hp))
end

function rpg.GetTempHp(character)
	if (!character or !character.GetData) then
		return 0
	end

	return math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_TEMP_HP, 0) or 0) or 0))
end

function rpg.SetTempHp(character, amount)
	if (!character or !character.SetData) then
		return 0
	end

	amount = math.max(0, math.floor(tonumber(amount or 0) or 0))
	character:SetData(rpg.DATA_TEMP_HP, amount > 0 and amount or nil)

	return amount
end

function rpg.GetSpeedFeet(character)
	if (!character) then return 25 end
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return 25 end
	local ancestry = rpg.GetAncestryDef(character)
	local heritage = rpg.GetHeritageDef(character)
	local speed = (ancestry and tonumber(ancestry.speed)) or 25
	if (heritage and heritage.speed) then
		speed = tonumber(heritage.speed) or speed
	end
	if (heritage and heritage.speedBonus) then
		speed = speed + (tonumber(heritage.speedBonus) or 0)
	end
	local armor = rpg.GetEquippedArmorItem(character)
	if (armor and armor.sfSpeedPenalty) then
		local strMod = rpg.GetAttributeModifier(character, "str")
		local minStr = rpg.NormalizeSfStrengthRequirement and rpg.NormalizeSfStrengthRequirement(armor.sfStrength)
			or tonumber(armor.sfStrength)
			or 0
		if (strMod < minStr) then
			speed = speed - (tonumber(armor.sfSpeedPenalty) or 0)
		end
	end
	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (feat and feat.speedBonus) then
			speed = speed + (tonumber(feat.speedBonus) or 0)
		end
	end
	return math.max(5, math.floor(speed))
end

function rpg.GetSpeedUnits(character)
	return rpg.FeetToUnits(rpg.GetSpeedFeet(character))
end

function rpg.GetSize(character)
	local heritage = rpg.GetHeritageDef(character)
	local ancestry = rpg.GetAncestryDef(character)
	if (heritage and heritage.size) then return heritage.size end
	if (ancestry and ancestry.size) then return ancestry.size end
	return "medium"
end

function rpg.GetBulkLimit(character)
	-- SF2e: 5 + STR modifier
	local str = rpg.GetAttributeModifier(character, "str")
	local limit = 5 + str
	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (feat and feat.bulkBonus) then
			limit = limit + (tonumber(feat.bulkBonus) or 0)
		end
	end
	return math.max(1, limit)
end

function rpg.GetTotalBulk(character)
	if (!character) then return 0 end
	local inv = character:GetInventory()
	if (!inv) then return 0 end
	local total = 0
	for _, item in pairs(inv:GetItems()) do
		if (item) then
			local bulk = tonumber(item.sfBulk) or 0
			-- Light items: 10 L = 1 Bulk handled by fractional; store L as 0.1
			if (item.sfBulkLight) then
				bulk = (tonumber(item.sfBulkLight) or 1) * 0.1
			end
			total = total + bulk
		end
	end
	return total
end

function rpg.IsEncumbered(character)
	return rpg.GetTotalBulk(character) > rpg.GetBulkLimit(character)
end

function rpg.GetDefaultPlayerAllegiance()
	local configured = ix.config and ix.config.Get and ix.config.Get("havenRpgDefaultPlayerAllegiance", nil)

	if (isstring(configured) and string.Trim(configured) != "") then
		return string.Trim(configured)
	end

	return rpg.DEFAULT_ALLEGIANCE_PLAYER or "L85 Crew"
end

function rpg.GetAllegiance(character)
	if (!character) then
		return rpg.GetDefaultPlayerAllegiance()
	end

	local a = character:GetData(rpg.DATA_ALLEGIANCE)

	if (isstring(a) and a != "") then
		return a
	end

	return rpg.GetDefaultPlayerAllegiance()
end

function rpg.IsSheetComplete(character)
	return character and character:GetData(rpg.DATA_SHEET_COMPLETE) == true
end

--- SF2e d20 check total for chat rolls / combat.
--- mode is "advantage" (higher of 2d20), "disadvantage" (lower of 2d20), or a single die.
function rpg.RollCheck(character, modifier, mode)
	local mod = math.floor(tonumber(modifier) or 0)
	local first = math.random(1, 20)
	local roll = first

	if (mode == "advantage" or mode == "disadvantage") then
		local second = math.random(1, 20)

		if (mode == "advantage") then
			roll = math.max(first, second)
		else
			roll = math.min(first, second)
		end
	end

	local total = roll + mod

	-- Aid: the next check inside the aid window resolves an aid check using the
	-- same modifier (whatever the aided is using), then folds in the bonus.
	if (SERVER) then
		local ply = rpg.ResolveRollSpeaker and rpg.ResolveRollSpeaker(character)

		if (IsValid(ply) and istable(ply._sf2eAid) and (ply._sf2eAid.expires or 0) > CurTime()) then
			local aid = ply._sf2eAid
			ply._sf2eAid = nil

			local aidRoll = math.random(1, 20)
			local aidTotal = aidRoll + mod
			local _, aidDegree = rpg.DegreeOfSuccess(aidRoll, aidTotal, 15)
			local bonus = rpg.AidDegreeBonus and rpg.AidDegreeBonus(aidDegree, aidTotal, 15) or 0

			if (bonus ~= 0) then
				total = total + bonus
				ply._sf2eLastAid = {bonus = bonus, by = aid.by, at = CurTime()}
			end
		end
	end

	return roll, total, mod
end

--- Chat colors for degree-of-success outcomes (havenrpgroll).
rpg.DEGREE_COLORS = {
	[0] = Color(255, 48, 48), -- bright red Critical Failure
	[1] = Color(176, 112, 112), -- desaturated red Failure
	[2] = Color(128, 168, 128), -- desaturated green Success
	[3] = Color(72, 232, 96), -- bright green Critical Success
}

--- Resolve a player speaker from a player, character, or combatant-like table.
-- @realm shared
function rpg.ResolveRollSpeaker(source)
	if (IsValid(source) and source:IsPlayer()) then
		return source
	end

	if (istable(source)) then
		if (source.GetPlayer and isfunction(source.GetPlayer)) then
			local ply = source:GetPlayer()

			if (IsValid(ply)) then
				return ply
			end
		end

		if (source.entIndex) then
			local ent = Entity(source.entIndex)

			if (IsValid(ent) and ent:IsPlayer()) then
				return ent
			end
		end
	end

	return nil
end

--- Listeners for SF2e check/notice chat: encounter combatants + scream-range bystanders,
--- or scream range around the speaker when not in combat. (Not the whole server / all admins.)
-- @realm server
function rpg.GetRollChatReceivers(speaker)
	if (!IsValid(speaker) or !speaker:IsPlayer()) then
		return nil
	end

	local receivers, seen = {}, {}

	local function add(ply)
		if (IsValid(ply) and ply:IsPlayer() and !seen[ply]) then
			seen[ply] = true
			receivers[#receivers + 1] = ply
		end
	end

	add(speaker)

	local chatRange = tonumber(ix.config.Get("chatRange", 280)) or 280
	local screamMult = tonumber(ix.config.Get("chatRangeMultScream", 4)) or 4
	local range = math.max(1, chatRange * screamMult)
	local rangeSqr = range * range
	local enc = rpg.combat and rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(speaker))

	if (enc and istable(enc.combatants)) then
		local combatantEnts = {}

		for idx, row in pairs(enc.combatants) do
			if (row and row.left != true) then
				local ent = Entity(idx)

				add(ent)

				if (IsValid(ent)) then
					combatantEnts[#combatantEnts + 1] = ent
				end
			end
		end

		for _, ply in ipairs(player.GetAll()) do
			if (seen[ply]) then
				continue
			end

			local origin = ply:GetPos()

			for _, ent in ipairs(combatantEnts) do
				if (origin:DistToSqr(ent:GetPos()) <= rangeSqr) then
					add(ply)
					break
				end
			end
		end
	else
		local origin = speaker:GetPos()

		for _, ply in ipairs(player.GetAll()) do
			if (IsValid(ply) and ply:GetPos():DistToSqr(origin) <= rangeSqr) then
				add(ply)
			end
		end
	end

	if (#receivers == 0) then
		return nil
	end

	return receivers
end

--- Narrative SF2e line in havenrpgroll chat (damage, dying, turns, OOC recovery, etc.).
-- @realm server
function rpg.AnnounceNotice(speakerOrChar, text, receivers)
	if (!SERVER) then
		return
	end

	text = tostring(text or "")

	if (text == "") then
		return
	end

	local speaker = rpg.ResolveRollSpeaker(speakerOrChar)

	if (!IsValid(speaker) or !speaker:IsPlayer()) then
		return
	end

	receivers = receivers or rpg.GetRollChatReceivers(speaker)

	text = rpg.ScrubUiText(text)

	ix.chat.Send(speaker, "havenrpgroll", text, false, receivers, {mode = "notice"})
end

--- Post a degree-of-success check into havenrpgroll chat (same type as /HavenRpgRollSkill*).
-- opts.visMode: "public" (default), "private_gm", "blind_gm", "self".
-- dc <= 0 means a plain roll with no target — no pass/fail is reported.
-- @realm server
function rpg.AnnounceCheckResult(speakerOrChar, label, roll, total, dc, degree, opts)
	if (!SERVER) then
		return
	end

	local speaker = rpg.ResolveRollSpeaker(speakerOrChar)

	if (!IsValid(speaker) or !speaker:IsPlayer()) then
		return
	end

	opts = istable(opts) and opts or {}
	local visMode = opts.visMode or "public"
	local hasDc = dc ~= nil and dc > 0

	if (hasDc) then
		degree = math.Clamp(math.floor(tonumber(degree) or 2), 0, 3)
	else
		degree = nil
	end

	label = tostring(label or "check")
	roll = math.floor(tonumber(roll) or 0)
	total = math.floor(tonumber(total) or 0)
	dc = math.floor(tonumber(dc) or 0)

	-- Show the Aid contribution on the check it was spent on ("+2 Aid by Name").
	local aidTag = ""
	local lastAid = speaker._sf2eLastAid
	speaker._sf2eLastAid = nil

	if (istable(lastAid) and CurTime() - (tonumber(lastAid.at) or 0) < 5) then
		local bonus = tonumber(lastAid.bonus) or 0
		aidTag = string.format(" (%s%d Aid by %s)", bonus >= 0 and "+" or "", bonus, tostring(lastAid.by or "?"))
	end

	-- Roll visibility receivers.
	local receivers

	if (visMode == "self") then
		receivers = {speaker}
	elseif (visMode == "private_gm" or visMode == "blind_gm") then
		receivers = {}
		local seen = {}

		local function add(ply)
			if (IsValid(ply) and ply:IsPlayer() and !seen[ply]) then
				seen[ply] = true
				receivers[#receivers + 1] = ply
			end
		end

		local inCombat = rpg.combat and rpg.combat.FindForEntity
			and select(1, rpg.combat.FindForEntity(speaker)) or nil

		for _, ply in ipairs(player.GetAll()) do
			if (!ply:IsAdmin()) then
				continue
			end

			-- OOC: every admin sees it. In combat: only GMs actually in GM mode
			-- (noclip) see it — being admin alone doesn't reveal the roll.
			if (!inCombat or ply:GetMoveType() == MOVETYPE_NOCLIP) then
				add(ply)
			end
		end

		-- Private GM still shows the roller their own result; Blind does not.
		if (visMode == "private_gm") then
			add(speaker)
		end
	else
		receivers = rpg.GetRollChatReceivers(speaker)
	end

	if (hasDc) then
		ix.chat.Send(speaker, "havenrpgroll", tostring(total), false, receivers, {
			mode = "check",
			roll = roll,
			total = total,
			dc = dc,
			degree = degree,
			traitLabel = label .. aidTag
		})
	else
		-- No DC: plain roll announcement, no pass/fail degree.
		ix.chat.Send(speaker, "havenrpgroll",
			string.format("%s: %d → %d", label, roll, total), false, receivers,
			{mode = "notice"})
	end

	-- Helix log: every sheet roll is recorded regardless of visibility mode.
	if (ix.log and ix.log.Add) then
		ix.log.Add(speaker, "sf2eCheckRoll", label, roll, total, dc, degree or -1, visMode)
	end
end

function rpg.ComputeRollModifier(character, tier, key, def)
	if (tier == "attribute") then
		return rpg.GetAttributeModifier(character, key)
	end
	if (tier == "skill") then
		return rpg.GetSkillModifier(character, key)
	end
	if (tier == "perception") then
		return rpg.GetPerceptionModifier(character)
	end
	if (tier == "save") then
		return rpg.GetSaveModifier(character, key)
	end
	if (tier == "lore") then
		return rpg.GetLoreModifier(character, key)
	end
	return 0
end

function rpg.RawStatForRoll(character, tier, key)
	return rpg.ComputeRollModifier(character, tier, key)
end

-- Compatibility shims used by older UI/masking
function rpg.GetStoredAttribute(character, key, default)
	if (rpg.ShouldMaskStats and rpg.ShouldMaskStats(character)) then return default or 0 end
	return character:GetAttribute(key, default or 0)
end

function rpg.GetEffectiveAttribute(character, key)
	return rpg.GetAttributeModifier(character, key)
end

function rpg.GetStoredSkill(character, key, default)
	return rpg.GetSkillRank(character, key)
end

function rpg.GetStoredSubskill() return 0 end
function rpg.GetTraitStatBonus() return 0 end
function rpg.ApplyHardStatBounds(_, total) return total end

--- Apply max HP from sheet to player entity.
function rpg.ApplyHitPointsToPlayer(character)
	if (!SERVER or !character) then return end
	local client = character:GetPlayer()
	if (!IsValid(client)) then return end
	local maxHp = rpg.GetMaxHitPoints(character)
	client:SetMaxHealth(maxHp)
	if (client:Health() > maxHp) then
		client:SetHealth(maxHp)
	elseif (client:Health() <= 0 and (tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0) <= 0
		and !client:GetNWBool("ixSf2eKnockedOut", false) and !client:GetNWBool("ixSf2eDeathChoice", false)) then
		client:SetHealth(maxHp)
	end
end

--- Out-of-combat speeds from Helix config. SF2e Speed stays combat-only.
function rpg.ApplySpeedToPlayer(character)
	if (!SERVER or !character) then return end

	local client = character:GetPlayer()

	if (!IsValid(client)) then return end

	if (rpg.ApplyMovementSpeeds) then
		rpg.ApplyMovementSpeeds(client, character)
		return
	end

	client:SetWalkSpeed(math.max(75, math.Round(tonumber(ix.config.Get("walkSpeed", 130)) or 130)))
	client:SetRunSpeed(math.max(75, math.Round(tonumber(ix.config.Get("runSpeed", 225)) or 225)))
end

function rpg.RefreshPhysicalStats(character)
	rpg.ApplyHitPointsToPlayer(character)
	rpg.ApplySpeedToPlayer(character)
end
