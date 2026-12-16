-- Staff Force Awards: permanent sheet grants that survive /respec and do not spend build budget.

local rpg = ix.haven.rpg

rpg.ADMIN_WEAPON_PROF_CATEGORIES = {"unarmed", "simple", "martial", "advanced"}
rpg.ADMIN_ARMOR_PROF_CATEGORIES = {"unarmored", "light", "medium", "heavy"}

local function clampRank(rank)
	return math.Clamp(math.floor(tonumber(rank) or 0), 0, rpg.RANK_LEGENDARY or 4)
end

--- @realm shared
function rpg.SanitizeAdminAwards(raw)
	local out = {
		feats = {},
		skills = {},
		weaponProf = {},
		armorProf = {},
		proficiencies = {},
		maxHp = 0,
		ac = 0,
		hardness = 0
	}

	if (!istable(raw)) then
		return out
	end

	if (istable(raw.feats)) then
		if (raw.feats[1]) then
			for _, featId in ipairs(raw.feats) do
				if (isstring(featId) and featId != "") then
					out.feats[rpg.NormalizeFeatId and rpg.NormalizeFeatId(featId) or featId] = true
				end
			end
		else
			for featId, on in pairs(raw.feats) do
				if (on and isstring(featId) and featId != "") then
					out.feats[rpg.NormalizeFeatId and rpg.NormalizeFeatId(featId) or featId] = true
				end
			end
		end
	end

	if (istable(raw.skills)) then
		for skillId, rank in pairs(raw.skills) do
			if (isstring(skillId) and skillId != "") then
				local id = rpg.NormalizeSkillId and rpg.NormalizeSkillId(skillId) or skillId
				local value = clampRank(rank)

				if (value > 0) then
					out.skills[id] = value
				end
			end
		end
	end

	if (istable(raw.weaponProf)) then
		for category, rank in pairs(raw.weaponProf) do
			if (isstring(category) and category != "") then
				local value = clampRank(rank)

				if (value > 0) then
					out.weaponProf[category] = value
				end
			end
		end
	end

	if (istable(raw.armorProf)) then
		for category, rank in pairs(raw.armorProf) do
			if (isstring(category) and category != "") then
				local value = clampRank(rank)

				if (value > 0) then
					out.armorProf[category] = value
				end
			end
		end
	end

	if (istable(raw.proficiencies)) then
		if (raw.proficiencies[1]) then
			for _, profId in ipairs(raw.proficiencies) do
				if (isstring(profId) and profId != "") then
					out.proficiencies[profId] = true
				end
			end
		else
			for profId, on in pairs(raw.proficiencies) do
				if (on and isstring(profId) and profId != "") then
					out.proficiencies[profId] = true
				end
			end
		end
	end

	out.maxHp = math.max(0, math.floor(tonumber(raw.maxHp) or 0))
	out.ac = math.floor(tonumber(raw.ac) or 0)
	out.hardness = math.max(0, math.floor(tonumber(raw.hardness) or 0))

	return out
end

--- @realm shared
function rpg.GetAdminAwards(character)
	if (!character or !character.GetData or !rpg.DATA_ADMIN_AWARDS) then
		return rpg.SanitizeAdminAwards(nil)
	end

	return rpg.SanitizeAdminAwards(character:GetData(rpg.DATA_ADMIN_AWARDS))
end

--- @realm server
function rpg.SetAdminAwards(character, awards)
	if (!SERVER or !character or !character.SetData or !rpg.DATA_ADMIN_AWARDS) then
		return false
	end

	character:SetData(rpg.DATA_ADMIN_AWARDS, rpg.SanitizeAdminAwards(awards))

	return true
end

--- @realm shared
function rpg.HasAdminFeat(character, featId)
	if (!character or !isstring(featId)) then
		return false
	end

	featId = rpg.NormalizeFeatId and rpg.NormalizeFeatId(featId) or featId
	local awards = rpg.GetAdminAwards(character)

	return awards.feats[featId] == true
end

--- @realm shared
function rpg.GetAdminFeatList(character)
	local out = {}
	local awards = rpg.GetAdminAwards(character)

	for featId, on in pairs(awards.feats or {}) do
		if (on) then
			out[#out + 1] = featId
		end
	end

	table.sort(out)

	return out
end

--- @realm shared
function rpg.GetAdminSkillRank(character, skillId)
	if (!character or !isstring(skillId)) then
		return 0
	end

	skillId = rpg.NormalizeSkillId and rpg.NormalizeSkillId(skillId) or skillId
	local awards = rpg.GetAdminAwards(character)

	return clampRank(awards.skills[skillId])
end

--- @realm shared
function rpg.GetAdminWeaponProfRank(character, category)
	if (!character or !isstring(category)) then
		return 0
	end

	local awards = rpg.GetAdminAwards(character)

	return clampRank(awards.weaponProf[category])
end

--- @realm shared
function rpg.GetAdminArmorProfRank(character, category)
	if (!character or !isstring(category)) then
		return 0
	end

	local awards = rpg.GetAdminAwards(character)

	return clampRank(awards.armorProf[category])
end

--- @realm shared
function rpg.HasAdminProficiency(character, id)
	if (!character or !isstring(id)) then
		return false
	end

	local awards = rpg.GetAdminAwards(character)

	return awards.proficiencies[id] == true
end

--- @realm shared
function rpg.GetAdminMaxHpBonus(character)
	return rpg.GetAdminAwards(character).maxHp or 0
end

--- @realm shared
function rpg.GetAdminAcBonus(character)
	return rpg.GetAdminAwards(character).ac or 0
end

--- Character hardness: flat damage reduction from Force Awards (not shield hardness).
--- @realm shared
function rpg.GetCharacterHardness(character)
	return rpg.GetAdminAwards(character).hardness or 0
end

--- Compact payload for /rpgmenu info + removal buttons.
--- @realm shared
function rpg.GetAdminAwardsSummary(character)
	local awards = rpg.GetAdminAwards(character)
	local summary = {
		feats = {},
		skills = {},
		weaponProf = {},
		armorProf = {},
		proficiencies = {},
		maxHp = awards.maxHp,
		ac = awards.ac,
		hardness = awards.hardness
	}

	for featId in pairs(awards.feats) do
		local feat = rpg.feats and rpg.feats.list and rpg.feats.list[featId]
		summary.feats[#summary.feats + 1] = {
			id = featId,
			name = (feat and feat.name) or featId
		}
	end

	table.sort(summary.feats, function(a, b)
		return a.name < b.name
	end)

	for skillId, rank in pairs(awards.skills) do
		local def = rpg.skills and rpg.skills.list and rpg.skills.list[skillId]
		summary.skills[#summary.skills + 1] = {
			id = skillId,
			name = (def and def.name) or skillId,
			rank = rank
		}
	end

	table.sort(summary.skills, function(a, b)
		return a.name < b.name
	end)

	for category, rank in pairs(awards.weaponProf) do
		summary.weaponProf[#summary.weaponProf + 1] = {id = category, rank = rank}
	end

	table.sort(summary.weaponProf, function(a, b)
		return a.id < b.id
	end)

	for category, rank in pairs(awards.armorProf) do
		summary.armorProf[#summary.armorProf + 1] = {id = category, rank = rank}
	end

	table.sort(summary.armorProf, function(a, b)
		return a.id < b.id
	end)

	for profId in pairs(awards.proficiencies) do
		local def = rpg.proficiencies and rpg.proficiencies.list and rpg.proficiencies.list[profId]
		summary.proficiencies[#summary.proficiencies + 1] = {
			id = profId,
			name = (def and def.name) or profId
		}
	end

	table.sort(summary.proficiencies, function(a, b)
		return a.name < b.name
	end)

	return summary
end
