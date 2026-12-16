-- Feat prerequisite checks for SF2e sheet /respec / level-up.
-- Multiclassing is done via archetype Dedication feats that spend class feat slots.

local rpg = ix.haven.rpg

local MULTICLASS_TAGS = {
	soldier = true,
	operative = true,
	envoy = true,
	civilian = true,
	resonant = true,
	medic = true,
	mechanic = true,
	protektor = true
}

local function featHasTrait(feat, trait)
	if (!feat or !isstring(trait)) then
		return false
	end

	for _, t in ipairs(feat.traits or {}) do
		if (t == trait) then
			return true
		end
	end

	return false
end

function rpg.IsDedicationFeat(feat)
	return istable(feat) and featHasTrait(feat, "dedication")
end

--- Class/archetype tag on a dedication (soldier, operative, medic, ...).
function rpg.GetDedicationTag(feat)
	if (!istable(feat)) then
		return nil
	end

	for _, t in ipairs(feat.traits or {}) do
		if (MULTICLASS_TAGS[t]) then
			return t
		end
	end
end

--- How many non-dedication archetype feats the character owns for a dedication's tag.
function rpg.CountArchetypeFollowups(owned, dedicationFeat)
	local tag = rpg.GetDedicationTag(dedicationFeat)
	local count = 0

	if (!tag or !istable(owned)) then
		return 0
	end

	for featId in pairs(owned) do
		local other = rpg.feats.list[featId]

		if (other and other.kind == "archetype" and !rpg.IsDedicationFeat(other) and featHasTrait(other, tag)) then
			count = count + 1
		end
	end

	return count
end

--- Whether an archetype feat still has class-feat budget to spend (unless free archetypes).
function rpg.CanSpendArchetypeFeatSlot(counts, classFeatLimit)
	counts = counts or {}
	classFeatLimit = math.max(0, math.floor(tonumber(classFeatLimit) or 0))

	if (ix.config.Get("havenRpgFreeArchetypes", false)) then
		return (counts.archetype or 0) < classFeatLimit
	end

	return (counts.class or 0) < classFeatLimit
end

function rpg.CheckFeatPrereqs(character, featId, draftFeats, draftSkills, draftClass)
	featId = rpg.NormalizeFeatId(featId)
	local feat = rpg.feats.list[featId]

	if (!feat) then
		return false, "Unknown feat."
	end

	local level = character and rpg.GetLevel(character) or 1

	if (istable(draftFeats) and draftFeats.level) then
		level = tonumber(draftFeats.level) or level
	end

	if ((tonumber(feat.level) or 1) > level) then
		return false, "Feat level too high."
	end

	if (feat.kind == "class" and feat.class) then
		local classId = rpg.NormalizeClassId(draftClass or (character and character:GetData(rpg.DATA_CLASS)))
		local classDef = classId and rpg.classes.list[classId]
		local sfId = classDef and classDef.sf2eId

		if (feat.class != classId and feat.class != sfId) then
			return false, "Wrong class."
		end
	end

	if (feat.kind == "ancestry" and feat.ancestry) then
		local ancestry = (istable(draftFeats) and draftFeats.ancestry)
			or (character and character:GetData(rpg.DATA_ANCESTRY))

		if (ancestry and ancestry != feat.ancestry) then
			return false, "Wrong ancestry."
		end
	end

	if (feat.requiresBioresonance) then
		local attuned = rpg.CharacterHasBioresonance and rpg.CharacterHasBioresonance(character)

		if (!attuned) then
			return false, "Needs bioresonance."
		end
	end

	local owned = {}

	if (istable(draftFeats) and draftFeats[1]) then
		for _, id in ipairs(draftFeats) do
			owned[rpg.NormalizeFeatId(id)] = true
		end
	elseif (character) then
		for _, id in ipairs(rpg.GetFeatList(character)) do
			owned[rpg.NormalizeFeatId(id)] = true
		end
	end

	-- Multiclass dedications: cannot dedicate into your own primary class.
	if (rpg.IsDedicationFeat(feat)) then
		local tag = rpg.GetDedicationTag(feat)
		local classId = rpg.NormalizeClassId(draftClass or (character and character:GetData(rpg.DATA_CLASS)))
		local classDef = classId and rpg.classes.list[classId]
		local sfId = classDef and classDef.sf2eId

		if (tag and (tag == classId or tag == sfId)) then
			return false, "Already that class."
		end

		-- SF2e: finish 2 feats from your current dedication before taking another.
		for ownedId in pairs(owned) do
			if (ownedId != featId) then
				local ownedFeat = rpg.feats.list[ownedId]

				if (rpg.IsDedicationFeat(ownedFeat) and rpg.CountArchetypeFollowups(owned, ownedFeat) < 2) then
					return false, "Need 2 feats from your current dedication first."
				end
			end
		end
	end

	local skills = draftSkills

	if (!istable(skills) and character) then
		skills = character:GetData(rpg.DATA_SKILL_RANKS, {})
	end

	skills = skills or {}

	for _, pre in ipairs(feat.prereqs or {}) do
		if (isstring(pre)) then
			pre = rpg.NormalizeFeatId(pre)

			if (!owned[pre] and pre != rpg.NormalizeFeatId(featId)) then
				return false, "Missing feat " .. pre
			end
		elseif (istable(pre)) then
			if (pre.skill) then
				local skillId = rpg.NormalizeSkillId(pre.skill)
				local rank = tonumber(skills[skillId]) or 0

				if (skillId == "occultism") then
					rank = math.max(rank, tonumber(skills.arcana) or 0)
					rank = math.max(rank, tonumber(skills.religion) or 0)
				end

				if (rank < (tonumber(pre.rank) or 1)) then
					return false, "Need higher " .. skillId
				end
			end

			if (pre.feat and !owned[rpg.NormalizeFeatId(pre.feat)]) then
				return false, "Missing feat " .. pre.feat
			end
		end
	end

	local function resolveArmorRank(category)
		category = tostring(category or "")
		local rank = 0

		if (character and rpg.GetArmorProfRank) then
			rank = math.max(rank, rpg.GetArmorProfRank(character, category) or 0)
		end

		local classId = rpg.NormalizeClassId(draftClass or (character and character:GetData(rpg.DATA_CLASS)))
		local classDef = classId and rpg.classes.list[classId]

		if (classDef and istable(classDef.armor) and (tonumber(classDef.armor[category]) or 0) > 0) then
			rank = math.max(rank, rpg.RANK_TRAINED)
		end

		for ownedId in pairs(owned) do
			local ownedFeat = rpg.feats.list[ownedId]

			if (ownedFeat and ownedFeat.armorProfImprove == category) then
				rank = math.max(rank, rpg.RANK_TRAINED)
			end
		end

		return rank
	end

	local function resolveWeaponRank(category)
		category = tostring(category or "")
		local rank = 0

		if (character and rpg.GetWeaponProfRank) then
			rank = math.max(rank, rpg.GetWeaponProfRank(character, category) or 0)
		end

		local classId = rpg.NormalizeClassId(draftClass or (character and character:GetData(rpg.DATA_CLASS)))
		local classDef = classId and rpg.classes.list[classId]

		if (classDef and istable(classDef.weapons) and (tonumber(classDef.weapons[category]) or 0) > 0) then
			rank = math.max(rank, rpg.RANK_TRAINED)
		end

		for ownedId in pairs(owned) do
			local ownedFeat = rpg.feats.list[ownedId]

			if (ownedFeat and ownedFeat.weaponProfImprove == category) then
				rank = math.max(rank, rpg.RANK_TRAINED)
			end
		end

		return rank
	end

	if (istable(feat.requiredArmorProf)) then
		local need = math.max(1, math.floor(tonumber(feat.requiredArmorProf.rank) or 1))
		local cat = feat.requiredArmorProf.category or "unarmored"

		if (resolveArmorRank(cat) < need) then
			return false, "Need Trained in " .. tostring(cat) .. " armor"
		end
	end

	if (istable(feat.requiredWeaponProf)) then
		local need = math.max(1, math.floor(tonumber(feat.requiredWeaponProf.rank) or 1))
		local cat = feat.requiredWeaponProf.category or "unarmed"

		if (resolveWeaponRank(cat) < need) then
			return false, "Need Trained in " .. tostring(cat) .. " weapons"
		end
	end

	return true
end
