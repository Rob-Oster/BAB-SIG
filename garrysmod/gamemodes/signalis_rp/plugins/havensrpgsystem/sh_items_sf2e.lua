-- Shared helpers for SF2e item fields and craft gates.

local rpg = ix.haven.rpg

rpg.CRAFT_RANK_NAMES = {[1] = "Basic", [2] = "Advanced", [3] = "Master"}

rpg.CRAFT_PRODUCT_ARTISAN = "artisan"
rpg.CRAFT_PRODUCT_COMMODITY = "commodity"
rpg.CRAFT_PRODUCT_BULK = "bulkcommodity"

-- Which skill gate a craft specialty uses (defaults to Crafting).
rpg.CRAFT_SPECIALTY_SKILLS = {
	metalworking = "crafting",
	blacksmithing = "crafting",
	armorcrafting = "crafting",
	weaponsmithing = "crafting",
	stoneworking = "crafting",
	mechanics = "crafting",
	electronics = "crafting",
	gunsmithing = "crafting",
	ammunition_manufacturing = "crafting",
	cooking = "crafting",
	chemistry = "crafting",
	tailoring = "crafting",
	woodworking = "crafting",
	glassworking = "crafting",
	construction = "crafting",
	demolitions = "crafting",
	engraving = "crafting",
	illustration = "crafting",
	photography = "crafting",
	sculpting = "crafting",
	writing = "crafting",
	agriculture = "nature",
	animal_handling = "nature",
	surgery = "medicine",
	biomechanics = "medicine",
	paramedicine = "medicine",
	programming = "computers",
	hacking = "computers",
	communications = "computers",
	music = "performance"
}

--- nil / unknown productType ⇒ commodity.
function rpg.GetCraftProductType(recipe)
	if (!istable(recipe)) then
		return rpg.CRAFT_PRODUCT_COMMODITY
	end

	local t = recipe.productType

	if (t == rpg.CRAFT_PRODUCT_ARTISAN or t == rpg.CRAFT_PRODUCT_BULK) then
		return t
	end

	return rpg.CRAFT_PRODUCT_COMMODITY
end

function rpg.IsArtisanCraft(recipe)
	return rpg.GetCraftProductType(recipe) == rpg.CRAFT_PRODUCT_ARTISAN
end

function rpg.IsBulkCommodityCraft(recipe)
	return rpg.GetCraftProductType(recipe) == rpg.CRAFT_PRODUCT_BULK
end

function rpg.GetCraftSpecialtySkill(specialty)
	if (!isstring(specialty) or specialty == "") then
		return "crafting"
	end

	return rpg.CRAFT_SPECIALTY_SKILLS[specialty] or "crafting"
end

function rpg.GetCraftSpecialtyRank(character, specialty)
	if (!character or !isstring(specialty)) then return 0 end
	local best = 0
	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (feat and feat.craftSpecialty == specialty) then
			best = math.max(best, tonumber(feat.craftRank) or 0)
		end
	end
	return best
end

local function craftNeedSkillRank(needCraftRank)
	needCraftRank = math.floor(tonumber(needCraftRank) or 0)
	if (needCraftRank <= 0) then return rpg.RANK_UNTRAINED end
	if (needCraftRank >= 3) then return rpg.RANK_MASTER end
	if (needCraftRank >= 2) then return rpg.RANK_EXPERT end
	return rpg.RANK_TRAINED
end

local function canCraftSpecialtyRank(character, specialty, needRank)
	needRank = math.floor(tonumber(needRank) or 0)
	if (needRank <= 0) then return true end
	if (!isstring(specialty) or specialty == "") then
		return false, "Recipe is missing a craft specialty."
	end

	local skillId = rpg.GetCraftSpecialtySkill(specialty)
	local skillRank = rpg.GetSkillRank(character, skillId)
	local skillName = (rpg.skills.list[skillId] and rpg.skills.list[skillId].name) or skillId
	local needSkill = craftNeedSkillRank(needRank)

	if (skillRank < needSkill) then
		if (needSkill >= rpg.RANK_MASTER) then
			return false, "Requires Master " .. skillName .. "."
		elseif (needSkill >= rpg.RANK_EXPERT) then
			return false, "Requires Expert " .. skillName .. "."
		end

		return false, "Requires training in " .. skillName .. "."
	end

	local have = rpg.GetCraftSpecialtyRank(character, specialty)
	if (have < needRank) then
		return false, "Requires " .. (rpg.CRAFT_RANK_NAMES[needRank] or "?") .. " " .. specialty .. "."
	end

	return true
end

--- Feat gate only. Rank 0 means no specialty feat is required (DC rolls may still apply).
function rpg.CanCraftRecipe(character, recipe)
	if (!character or !istable(recipe)) then return true end

	local needRank = math.floor(tonumber(recipe.sfCraftRank) or 0)

	if (needRank > 0) then
		local ok, err = canCraftSpecialtyRank(character, recipe.sfCraftSpecialty, needRank)
		if (!ok) then return false, err end
	end

	if (istable(recipe.sfCraftRequirements)) then
		for extraSpec, extraRank in pairs(recipe.sfCraftRequirements) do
			local ok, err = canCraftSpecialtyRank(character, extraSpec, extraRank)
			if (!ok) then return false, err end
		end
	end

	return true
end

--- Quality ladder ids used when artisan crafts step quality up/down. nil = Commercial.
rpg.CRAFT_QUALITY_STEPS = {
	"Worn",
	nil,
	"decentquality",
	"highquality",
	"Exceptional",
	"Mastercrafted",
	"Legendary",
	"Artifact"
}

function rpg.GetCraftQualityStepIndex(qualityId)
	if (qualityId == nil or qualityId == "" or qualityId == "commercial" or qualityId == "Commercial") then
		return 2
	end

	-- The ladder has a nil slot (Commercial), so ipairs would stop after the first entry.
	for i = 1, table.maxn(rpg.CRAFT_QUALITY_STEPS) do
		local id = rpg.CRAFT_QUALITY_STEPS[i]

		if (id != nil and tostring(id) == tostring(qualityId)) then
			return i
		end
	end

	return 2
end

function rpg.ShiftCraftQualityId(qualityId, delta)
	local idx = rpg.GetCraftQualityStepIndex(qualityId) + (tonumber(delta) or 0)
	idx = math.Clamp(idx, 1, table.maxn(rpg.CRAFT_QUALITY_STEPS))
	return rpg.CRAFT_QUALITY_STEPS[idx]
end

--- Map leftover RECIPE.skillRequirements onto SF2e fields (in-memory). File migration preferred.
rpg.LEGACY_CRAFT_SKILL_MAP = {
	electronics = "electronics",
	blacksmithing = "blacksmithing",
	metalworking = "metalworking",
	tailoring = "tailoring",
	chemistry = "chemistry",
	sculpting = "sculpting",
	construction = "construction",
	demolitions = "demolitions",
	mechanics = "mechanics",
	medical = "paramedicine",
	firstaid = "paramedicine",
	mining = "stoneworking",
	reloading = "ammunition_manufacturing",
}

local function legacyCraftRankFromLevel(lv)
	lv = math.floor(tonumber(lv) or 0)
	if (lv <= 7) then return 0 end
	if (lv <= 15) then return 1 end
	if (lv <= 24) then return 2 end
	return 3
end

local function legacyCraftDCFromLevel(lv)
	lv = math.floor(tonumber(lv) or 0)
	return math.Clamp(10 + math.floor((lv + 1) / 2), 10, 30)
end

function rpg.ApplyLegacyCraftRecipeMigration(recipe)
	if (!istable(recipe)) then return end

	local id = tostring(recipe.uniqueID or "")

	if (recipe.sfSmelting == nil and (string.find(id, "smelt_", 1, true)
		or id == "iron_recipe" or id == "brass_recipe" or id == "steel_recipe"
		or string.find(id, "forge_scrapmetal", 1, true))) then
		recipe.sfSmelting = true
	end

	if (recipe.productType == nil) then
		if (string.find(id, "_bulk", 1, true)) then
			recipe.productType = rpg.CRAFT_PRODUCT_BULK
		elseif (string.sub(id, 1, 12) == "recipe_sew_"
			or string.find(id, "walkietalkie", 1, true) or string.find(id, "longrange", 1, true)
			or string.find(id, "handheld_radio", 1, true) or string.find(id, "hybrid", 1, true)
			or string.find(id, "duplex", 1, true) or string.find(id, "digilock", 1, true)
			or string.find(id, "deadlock", 1, true) or string.find(id, "mechanized_armor", 1, true)
			or string.find(id, "glassblow", 1, true) or string.find(id, "forge_stovepot", 1, true)) then
			recipe.productType = rpg.CRAFT_PRODUCT_ARTISAN
		end
	end

	if (recipe.sfCraftSpecialty or recipe.sfCraftRank or recipe.sfCraftDC) then
		return
	end

	if (!istable(recipe.skillRequirements)) then
		return
	end

	local mapped = {}

	for oldSkill, level in pairs(recipe.skillRequirements) do
		local spec = rpg.LEGACY_CRAFT_SKILL_MAP[oldSkill]
		if (string.find(id, "glassblow", 1, true)) then
			spec = "glassworking"
		end
		if (spec) then
			mapped[spec] = math.max(mapped[spec] or 0, math.floor(tonumber(level) or 0))
		end
	end

	local primary, primaryLv = nil, -1

	for spec, lv in pairs(mapped) do
		if (lv > primaryLv) then
			primary, primaryLv = spec, lv
		end
	end

	if (!primary) then
		return
	end

	recipe.sfCraftSpecialty = primary
	recipe.sfCraftRank = legacyCraftRankFromLevel(primaryLv)
	recipe.sfCraftDC = legacyCraftDCFromLevel(primaryLv)

	local extras = {}

	for spec, lv in pairs(mapped) do
		if (spec != primary) then
			local rk = legacyCraftRankFromLevel(lv)
			if (rk > 0) then
				extras[spec] = rk
			end
		end
	end

	if (next(extras)) then
		recipe.sfCraftRequirements = extras
	end
end

--- Roll Crafting (or specialty skill) vs recipe DC. Returns degree 0-3, roll, total, dc.
function rpg.ResolveCraftCheck(character, recipe)
	local dc = math.floor(tonumber(recipe and recipe.sfCraftDC) or 0)

	if (dc <= 0) then
		return 2, 10, 10, 0
	end

	local specialty = recipe and recipe.sfCraftSpecialty
	local skillId = rpg.GetCraftSpecialtySkill(specialty)
	local mod = rpg.GetSkillModifier(character, skillId) or 0
	local roll, total = rpg.RollCheck(character, mod)
	local degree = rpg.DegreeOfSuccess(roll, total, dc)
	local skillDef = rpg.skills and rpg.skills.list and rpg.skills.list[skillId]
	local label = "crafting"

	if (isstring(specialty) and specialty != "") then
		label = string.gsub(specialty, "_", " ")
	elseif (skillDef and skillDef.name) then
		label = skillDef.name
	elseif (istable(recipe) and recipe.name) then
		label = "crafting: " .. tostring(recipe.name)
	end

	if (rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(character, label, roll, total, dc, degree)
	end

	return degree, roll, total, dc
end

function rpg.GetHungerMult(character)
	local mult = 1
	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (feat and feat.hungerMult) then
			mult = mult * (tonumber(feat.hungerMult) or 1)
		end
	end
	return mult
end

function rpg.GetThirstMult(character)
	local mult = 1
	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (feat and feat.thirstMult) then
			mult = mult * (tonumber(feat.thirstMult) or 1)
		end
	end
	return mult
end

-- Default SF profiles by weaponCategory
rpg.SF_WEAPON_DEFAULTS = {
	primary = {sfCategory = "martial", sfGroup = "rifle", sfDamage = "1d8", sfDamageType = "piercing", sfRange = 80, sfReload = 1, sfBulk = 1, sfHands = 2, sfTraits = {"volley_30"}},
	secondary = {sfCategory = "martial", sfGroup = "pistol", sfDamage = "1d6", sfDamageType = "piercing", sfRange = 40, sfReload = 1, sfBulk = 1, sfHands = 1, sfTraits = {}},
	sidearm = {sfCategory = "martial", sfGroup = "pistol", sfDamage = "1d6", sfDamageType = "piercing", sfRange = 40, sfReload = 1, sfBulk = 1, sfHands = 1, sfTraits = {}},
	melee = {sfCategory = "martial", sfGroup = "knife", sfDamage = "1d6", sfDamageType = "slashing", sfRange = 5, sfReload = 0, sfBulk = 1, sfHands = 1, sfMelee = true, sfTraits = {}},
	grenade = {sfCategory = "martial", sfGroup = "grenade", sfDamage = "2d6", sfDamageType = "fire", sfRange = 20, sfBurstRadius = 10, sfReload = 0, sfBulk = 1, sfHands = 1, sfGrenade = true, sfTraits = {"splash", "thrown"}},
	special = {sfCategory = "martial", sfGroup = "special", sfDamage = "1d8", sfDamageType = "piercing", sfRange = 60, sfReload = 1, sfBulk = 2, sfHands = 2, sfTraits = {}},
	shield = {sfCategory = "martial", sfGroup = "special", sfDamage = "1d4", sfDamageType = "bludgeoning", sfRange = 5, sfReload = 0, sfBulk = 2, sfHands = 1, sfMelee = true, sfAcBonus = 2, sfHardness = 5, sfTraits = {}},
	tool = {sfCombat = false},
	smoke = {sfCombat = false},
}

--- Map odd forge/schema categories onto a defaults profile.
rpg.SF_WEAPON_CATEGORY_ALIASES = {
	pistol = "secondary",
	handgun = "sidearm",
	launcher = "special",
	explosive = "grenade",
	thrown = "grenade",
	club = "melee",
	knife = "melee",
	sword = "melee",
}

--- Convert legacy score-style strength (10/12/14/16) to SF2e modifier (+0/+1/+2/+3).
function rpg.NormalizeSfStrengthRequirement(value)
	value = tonumber(value)
	if (value == nil) then return nil end
	if (value >= 10) then
		return math.floor((value - 10) / 2)
	end
	return math.floor(value)
end

rpg.SF_ITEM_FIELD_KEYS = {
	"sfDamage", "sfDamageType", "sfDamageBonus", "sfAttackBonus", "sfAttackMod", "sfToHitBonus",
	"sfExtraDamage", "sfExtraDamageType",
	"sfMeleeExtraDamage", "sfMeleeExtraDamageType",
	"sfRangedExtraDamage", "sfRangedExtraDamageType",
	"sfBayonetExtraDamage", "sfBayonetExtraDamageType",
	"sfOnHit", "sfEffects",
	"sfPersistentDamage", "sfPersistentDamageType", "sfPersistentDamageOn",
	"sfPersistent", "sfPersistentType", "sfPersistentOn",
	"sfAcBonus", "sfDexCap", "sfSpeedPenalty", "sfSpeedBonus", "sfBulk", "sfStrength",
	"sfArmorCategory", "sfCheckPenalty", "sfCategory", "sfGroup", "sfRange", "sfReload",
	"sfHands", "sfTraits", "sfMelee", "sfMagazine", "sfExpend", "sfAreaExpend", "sfGrenade", "sfHardness",
	"sfModes", "sfInjectionMl",
	"sfBurstRadius", "sfReach", "sfBayonet", "sfBayonetDamage", "sfBayonetDamageType",
	"sfMeleeDamage", "sfMeleeDamageType", "sfRangedDamage", "sfRangedDamageType",
}

local SF_ITEM_FIELD_KEYS = rpg.SF_ITEM_FIELD_KEYS

function rpg.ItemHasSfFields(item)
	if (!istable(item) or item.sfCombat == false) then return false end

	for _, key in ipairs(SF_ITEM_FIELD_KEYS) do
		if (item[key] != nil) then
			return true
		end
	end

	return false
end

--- Resolve the table that actually holds SF fields (instance data → definition).
--- Instance GetData overrides (personalization tool) always win over the stock definition.
function rpg.ResolveItemSfSource(item)
	if (!istable(item)) then return nil end

	local uid = item.uniqueID
	local def = (uid and ix.item and ix.item.list and ix.item.list[uid]) or nil

	-- Prefer the live Helix instance so GetData / quality / modes stay correct.
	local instance = item

	if (item.id and ix.item and ix.item.instances and istable(ix.item.instances[item.id])) then
		instance = ix.item.instances[item.id]
	end

	local overrides = nil

	if (instance.GetData) then
		for _, key in ipairs(SF_ITEM_FIELD_KEYS) do
			local v = instance:GetData(key, nil)

			if (v != nil) then
				overrides = overrides or {}
				overrides[key] = v
			end
		end
	elseif (istable(instance.data)) then
		for _, key in ipairs(SF_ITEM_FIELD_KEYS) do
			local v = instance.data[key]

			if (v != nil) then
				overrides = overrides or {}
				overrides[key] = v
			end
		end
	end

	if (overrides) then
		local proxy = {}

		for key, value in pairs(overrides) do
			proxy[key] = value
		end

		-- Forward instance methods so later GetData does not run against an empty proxy table.
		proxy.GetData = function(_, key, default)
			if (instance.GetData) then
				return instance:GetData(key, default)
			end

			if (istable(instance.data) and instance.data[key] != nil) then
				return instance.data[key]
			end

			return default
		end

		proxy.SetData = function(_, key, value, receivers, noSave, noCheckEntity)
			if (instance.SetData) then
				return instance:SetData(key, value, receivers, noSave, noCheckEntity)
			end
		end

		proxy.GetID = function()
			if (instance.GetID) then
				return instance:GetID()
			end

			return instance.id
		end

		proxy.id = instance.id
		proxy.player = instance.player
		proxy.invID = instance.invID
		proxy.data = instance.data
		proxy.uniqueID = instance.uniqueID or (def and def.uniqueID)
		proxy.class = instance.class or (def and def.class)
		proxy.weaponCategory = instance.weaponCategory or (def and def.weaponCategory)

		setmetatable(proxy, {__index = instance})

		return proxy
	end

	if (rpg.ItemHasSfFields(instance)) then
		return instance
	end

	if (def and rpg.ItemHasSfFields(def)) then
		return def
	end

	return instance
end

local function titleCaseWord(value)
	value = tostring(value or "")
	if (value == "") then return value end
	return string.upper(string.sub(value, 1, 1)) .. string.sub(value, 2)
end

local function formatSigned(value)
	value = tonumber(value) or 0
	if (value > 0) then
		return "+" .. tostring(value)
	end
	return tostring(value)
end

--- Ordered SF2e stat lines for tooltips / descriptions. Returns a list of strings.
function rpg.GetItemSfDescriptionLines(item)
	-- ResolveWeaponCombatItem already merges instance personalization + active mode.
	if (rpg.ResolveWeaponCombatItem) then
		item = rpg.ResolveWeaponCombatItem(item)
	elseif (rpg.ResolveItemSfSource) then
		item = rpg.ResolveItemSfSource(item)
	end

	if (!istable(item) or item.sfCombat == false) then
		return {}
	end

	local lines = {}

	if (item._sfActiveMode and (item._sfActiveMode.name or item._sfActiveMode.id)) then
		lines[#lines + 1] = "Mode: " .. tostring(item._sfActiveMode.name or item._sfActiveMode.id)
	end

	if (item.sfDamage != nil or item.sfExtraDamage != nil) then
		local isThrow = rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(item)
		local parts = rpg.GetWeaponDamageParts and rpg.GetWeaponDamageParts(item, {
			damage = item.sfDamage or "1d6",
			damageType = item.sfDamageType or "piercing",
			mode = item.sfMelee and "melee" or "ranged",
			applyGrade = true
		}) or nil

		if (istable(parts) and #parts > 0) then
			local bits = {}

			for _, part in ipairs(parts) do
				bits[#bits + 1] = string.format("%s %s", part.dice, part.damageType)
			end

			lines[#lines + 1] = (isThrow and "Area Damage: " or "Attack Damage: ") .. table.concat(bits, " + ")
		else
			local dmgExpr = tostring(item.sfDamage or "1d6")

			if (rpg.ApplyGradeDamageDice) then
				dmgExpr = rpg.ApplyGradeDamageDice(dmgExpr, item)
			end

			local dmg = dmgExpr

			if (item.sfDamageType != nil and tostring(item.sfDamageType) != "") then
				dmg = dmg .. " " .. tostring(item.sfDamageType)
			end

			lines[#lines + 1] = (isThrow and "Area Damage: " or "Attack Damage: ") .. dmg
		end
	elseif (item.sfDamageType != nil) then
		lines[#lines + 1] = "Damage Type: " .. tostring(item.sfDamageType)
	end

	if (item.sfDamageBonus != nil) then
		lines[#lines + 1] = "Damage Bonus: " .. formatSigned(item.sfDamageBonus)
	end

	if (rpg.GetWeaponOnHitEffects) then
		local onHitBits = {}

		for _, effect in ipairs(rpg.GetWeaponOnHitEffects(item)) do
			local label = rpg.FormatOnHitEffectLabel and rpg.FormatOnHitEffectLabel(effect)

			if (label) then
				onHitBits[#onHitBits + 1] = label
			end
		end

		if (#onHitBits > 0) then
			lines[#lines + 1] = "On Hit: " .. table.concat(onHitBits, "; ")
		end
	end

	if (rpg.GetWeaponPersistentDamageEffects) then
		local persistBits = {}

		for _, effect in ipairs(rpg.GetWeaponPersistentDamageEffects(item)) do
			local label = rpg.FormatPersistentEffectLabel and rpg.FormatPersistentEffectLabel(effect)

			if (label) then
				persistBits[#persistBits + 1] = label
			end
		end

		if (#persistBits > 0) then
			lines[#lines + 1] = "Persistent: " .. table.concat(persistBits, "; ")
		end
	end

	local attackMod = nil

	if (rpg.GetWeaponTrackingBonus and (item.sfDamage != nil or item.class or item.weaponCategory or item.sfAttackBonus != nil)) then
		attackMod = rpg.GetWeaponTrackingBonus(item)
	else
		attackMod = item.sfAttackBonus
		if (attackMod == nil) then attackMod = item.sfAttackMod end
		if (attackMod == nil) then attackMod = item.sfToHitBonus end
	end

	if (attackMod != nil and tonumber(attackMod) != 0) then
		lines[#lines + 1] = "Attack Modifier: " .. formatSigned(attackMod)
	end

	if (rpg.GetItemGradeTooltipLines) then
		for _, gradeLine in ipairs(rpg.GetItemGradeTooltipLines(item)) do
			lines[#lines + 1] = gradeLine
		end
	end

	if (item.sfAcBonus != nil) then
		local ac = tonumber(item.sfAcBonus) or 0

		if (rpg.GetArmorGradeAcBonus) then
			ac = ac + rpg.GetArmorGradeAcBonus(item)
		end

		lines[#lines + 1] = "AC Bonus: " .. formatSigned(ac)
	end

	if (item.sfDexCap != nil) then
		lines[#lines + 1] = "Dexterity Cap: " .. formatSigned(item.sfDexCap)
	end

	if (item.sfSpeedPenalty != nil or item.sfSpeedBonus != nil) then
		local speedMod = (tonumber(item.sfSpeedBonus) or 0) - (tonumber(item.sfSpeedPenalty) or 0)
		lines[#lines + 1] = "Speed Modifier: " .. formatSigned(speedMod) .. " ft"
	end

	if (item.sfBulk != nil) then
		local bulk = tonumber(item.sfBulk) or 0

		if (rpg.GetItemTraitBulkBonus) then
			bulk = bulk + rpg.GetItemTraitBulkBonus(item)
		end

		lines[#lines + 1] = "Bulk: " .. tostring(bulk)
	end

	if (item.sfStrength != nil) then
		local need = rpg.NormalizeSfStrengthRequirement(item.sfStrength) or 0
		lines[#lines + 1] = "Strength Prerequisite: " .. formatSigned(need)
	end

	if (item.sfArmorCategory != nil) then
		lines[#lines + 1] = "Armor Category: " .. titleCaseWord(item.sfArmorCategory)
	end

	if (item.sfCheckPenalty != nil) then
		local penalty = tonumber(item.sfCheckPenalty) or 0
		lines[#lines + 1] = "Check Penalty: " .. ((penalty > 0) and ("−" .. tostring(penalty)) or tostring(penalty))
	end

	if (item.sfCategory != nil) then
		lines[#lines + 1] = "Weapon Category: " .. titleCaseWord(item.sfCategory)
	end

	if (item.sfGroup != nil) then
		lines[#lines + 1] = "Weapon Group: " .. titleCaseWord(item.sfGroup)
	end

	if (item.sfRange != nil) then
		lines[#lines + 1] = "Range: " .. tostring(item.sfRange) .. " ft"
	end

	if (item.sfBurstRadius != nil) then
		lines[#lines + 1] = "Burst: " .. tostring(item.sfBurstRadius) .. " ft"
	end

	if (item.sfReach != nil) then
		lines[#lines + 1] = "Reach: " .. tostring(item.sfReach) .. " ft"
	end

	if (item.sfReload != nil) then
		lines[#lines + 1] = "Reload: " .. tostring(item.sfReload)
	end

	if (item.sfMagazine != nil) then
		lines[#lines + 1] = "Magazine: " .. tostring(item.sfMagazine)
	end

	if (rpg.GetWeaponInjectionMlPerRound) then
		local ml = rpg.GetWeaponInjectionMlPerRound(item)

		if (ml and ml > 0) then
			local capMl = math.floor((rpg.GetWeaponInjectionCapacityLiters(item) or 0) * 1000 + 0.5)
			lines[#lines + 1] = string.format("Injection: %d ml/round (%d ml capacity)", ml, capMl)
		end
	end

	do
		local expend = nil

		if (rpg.GetWeaponExpend) then
			expend = rpg.GetWeaponExpend(item)
		elseif (item.sfExpend != nil) then
			expend = math.max(1, math.floor(tonumber(item.sfExpend) or 1))
		end

		-- Only show when the weapon declares an Expend above the default Strike of 1,
		-- or when it explicitly carries an expend_* trait / sfExpend field.
		local hasExpendTrait = false

		if (istable(item.sfTraits)) then
			for _, token in ipairs(item.sfTraits) do
				local raw = string.lower(tostring(token or "")):gsub("%s+", "_")

				if (string.match(raw, "^expend[_%-]?%d*$")) then
					hasExpendTrait = true
					break
				end
			end
		end

		if (hasExpendTrait or item.sfExpend != nil) then
			lines[#lines + 1] = "Expend: " .. tostring(expend or 1)
		end
	end

	if (item.sfHands != nil) then
		lines[#lines + 1] = "Hands: " .. tostring(item.sfHands)
	end

	if (item.sfMelee != nil) then
		lines[#lines + 1] = "Melee: " .. (item.sfMelee and "Yes" or "No")
	end

	if (istable(item.sfTraits) and #item.sfTraits > 0) then
		local traits = {}
		local seen = {}

		for _, trait in ipairs(item.sfTraits) do
			local key = rpg.NormalizeItemTraitId and rpg.NormalizeItemTraitId(trait)
				or string.lower(tostring(trait or ""))

			if (key == "" or seen[key]) then
				continue
			end

			seen[key] = true
			traits[#traits + 1] = (rpg.FormatItemTraitLabel and rpg.FormatItemTraitLabel(trait))
				or tostring(trait):gsub("_", " ")
		end

		if (#traits > 0) then
			lines[#lines + 1] = "Traits: " .. table.concat(traits, ", ")
		end
	end

	return lines
end

--- Multi-line SF2e block (for non-tooltip consumers).
function rpg.FormatItemSfDescription(item)
	return table.concat(rpg.GetItemSfDescriptionLines(item), "\n")
end

function rpg.NormalizeWeaponCategory(category)
	category = string.lower(tostring(category or "primary"))

	if (rpg.SF_WEAPON_DEFAULTS[category]) then
		return category
	end

	local alias = rpg.SF_WEAPON_CATEGORY_ALIASES and rpg.SF_WEAPON_CATEGORY_ALIASES[category]

	if (alias and rpg.SF_WEAPON_DEFAULTS[alias]) then
		return alias
	end

	return "primary"
end

function rpg.EnsureItemSfFields(itemTable)
	if (!istable(itemTable)) then return end
	if (itemTable.sfCombat == false) then return end

	if (itemTable.class or itemTable.weaponCategory) then
		local cat = rpg.NormalizeWeaponCategory(itemTable.weaponCategory or "primary")
		local def = rpg.SF_WEAPON_DEFAULTS[cat] or rpg.SF_WEAPON_DEFAULTS.primary

		if (def.sfCombat == false) then
			itemTable.sfCombat = false
			return
		end

		itemTable.sfCombat = itemTable.sfCombat != false
		for k, v in pairs(def) do
			if (k != "sfCombat" and itemTable[k] == nil) then
				itemTable[k] = istable(v) and table.Copy(v) or v
			end
		end
	end

	-- Incomplete weapons (forge one-offs, old templates): inert placeholder until personalized.
	if ((itemTable.isWeapon or itemTable.class or itemTable.weaponCategory) and itemTable.sfCombat != false) then
		if (itemTable.sfCategory == nil or itemTable.sfCategory == "") then
			itemTable.sfCategory = "martial"
		end

		if (itemTable.sfDamage == nil or itemTable.sfDamage == "") then
			itemTable.sfDamage = "0d0"
		end

		if (itemTable.sfDamageType == nil or itemTable.sfDamageType == "") then
			itemTable.sfDamageType = "bludgeoning"
		end
	end

	if (itemTable.outfitCategory == "body" and itemTable.sfArmorCategory == nil and string.find(string.lower(itemTable.uniqueID or itemTable.name or ""), "armor")) then
		itemTable.sfArmorCategory = itemTable.sfArmorCategory or "medium"
		itemTable.sfAcBonus = itemTable.sfAcBonus or 3
		itemTable.sfDexCap = itemTable.sfDexCap or 2
		itemTable.sfCheckPenalty = itemTable.sfCheckPenalty or 1
		itemTable.sfSpeedPenalty = itemTable.sfSpeedPenalty or 5
		itemTable.sfBulk = itemTable.sfBulk or 2
		itemTable.sfStrength = itemTable.sfStrength or 1
	end

	if (itemTable.sfStrength != nil) then
		itemTable.sfStrength = rpg.NormalizeSfStrengthRequirement(itemTable.sfStrength)
	end

	if (rpg.EnsureWeaponTraitFunctions) then
		rpg.EnsureWeaponTraitFunctions(itemTable)
	end
end

local function stampAllItemSfFields()
	if (!ix.item or !ix.item.list) then return end

	for _, item in pairs(ix.item.list) do
		rpg.EnsureItemSfFields(item)
	end
end

hook.Add("InitializedPlugins", "ixSf2eStampItemDefaults", function()
	-- One deferred pass — three full ix.item.list walks stacked with forge/functionality
	-- and hit the character menu on connect.
	timer.Simple(0, stampAllItemSfFields)
end)

--- Recalculate AC / speed when armor is dragged on or off the equipment pane.
local function refreshArmorStats(client, item)
	if (!IsValid(client) or !item or !item.sfArmorCategory) then
		return
	end

	local character = client:GetCharacter()

	if (character and rpg.RefreshPhysicalStats) then
		rpg.RefreshPhysicalStats(character)
	end
end

hook.Add("CharPanelItemEquipped", "ixSf2eArmorPaneEquip", refreshArmorStats)
hook.Add("CharPanelItemUnequipped", "ixSf2eArmorPaneUnequip", refreshArmorStats)

-- ixcraft gate (OnCanCraft fires this; messaging comes from recipe failure lines / CraftRecipe notify)
hook.Add("CanPlayerCraft", "ixSf2eCraftGate", function(client, recipe)
	local char = client and client:GetCharacter()
	if (!char or !recipe) then return end
	local ok, err = rpg.CanCraftRecipe(char, recipe)
	if (!ok) then
		return false, err or "Cannot craft."
	end
end)
