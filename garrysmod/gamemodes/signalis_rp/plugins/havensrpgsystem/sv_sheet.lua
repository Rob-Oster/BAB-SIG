if (!SERVER) then return end

-- Admin sheet inspector: read a target's resolved SF2e sheet and apply staff actions.

util.AddNetworkString("ixSf2eSheetInspect")
util.AddNetworkString("ixSf2eSheetAction")
util.AddNetworkString("ixRpgSheetRoll")

-- The 1frameworkedits scoreboard has a "Haven RPG Menu" entry that sends this.
util.AddNetworkString("ixRpgMenuRequestOpen")

local rpg = ix.haven.rpg

--- Everything the inspector panel renders, already resolved server-side.
local function buildInspectPayload(target)
	local character = target:GetCharacter()

	if (!character) then
		return nil
	end

	local complete = rpg.IsSheetComplete(character)
	local level = rpg.GetLevel(character)

	local payload = {
		entIndex = target:EntIndex(),
		steamName = target:Nick(),
		name = character:GetName(),
		complete = complete,
		level = level,
		xp = rpg.GetXp(character),
		xpNext = rpg.XpToNextLevel(level),
		allegiance = rpg.GetAllegiance(character),
		heroPoints = math.floor(tonumber(character:GetData(rpg.DATA_HERO_POINTS, 0)) or 0),
		heritageUnlock = character:GetData(rpg.DATA_HERITAGE_UNLOCK) == true,
		forceRespec = rpg.IsForceRespec(character),
		allowRespec = rpg.IsAllowRespec(character),
		pendingLevels = rpg.GetPendingLevels and rpg.GetPendingLevels(character) or 0,
		lastRespec = rpg.GetLastRespecTime(character, false),
		bioTier = rpg.GetCharacterBioresonanceTier and (rpg.GetCharacterBioresonanceTier(character) or 0) or 0,
		attributes = {},
		skills = {},
		lores = rpg.GetLoreList(character),
		adminLores = rpg.SanitizeAdminLoreMap(character:GetData(rpg.DATA_ADMIN_LORES)),
		customLore = rpg.SanitizeCustomLore(character:GetData(rpg.DATA_CUSTOM_LORE)),
		loreCategories = rpg.GetLoreCategoryIds and rpg.GetLoreCategoryIds() or {},
		feats = {},
		saves = {},
		ancestry = (rpg.GetAncestryDef(character) or {}).name,
		heritage = (rpg.GetHeritageDef(character) or {}).name,
		background = (rpg.GetBackgroundDef(character) or {}).name,
		class = (rpg.GetClassDef(character) or {}).name,
		subclass = character:GetData(rpg.DATA_SUBCLASS, ""),
		hp = target:Health(),
		maxHp = rpg.GetMaxHitPoints(character),
		ac = rpg.GetArmorClass(character),
		speed = rpg.GetSpeedFeet(character),
		perception = rpg.GetPerceptionModifier(character),
		focus = rpg.GetFocusPoints(character),
		focusMax = rpg.GetFocusMax(character),
		adminAwards = rpg.GetAdminAwardsSummary and rpg.GetAdminAwardsSummary(character) or nil,
		hardness = rpg.GetCharacterHardness and rpg.GetCharacterHardness(character) or 0
	}

	for _, key in ipairs(rpg.ATTR_KEYS) do
		payload.attributes[key] = rpg.GetAttributeModifier(character, key)
	end

	for _, save in ipairs({"fort", "ref", "will"}) do
		payload.saves[save] = {
			rank = rpg.GetSaveRank(character, save),
			modifier = rpg.GetSaveModifier(character, save)
		}
	end

	for skillId in pairs(rpg.skills.list) do
		local rank = rpg.GetSkillRank(character, skillId)

		if (rank > 0) then
			payload.skills[skillId] = {rank = rank, modifier = rpg.GetSkillModifier(character, skillId)}
		end
	end

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]

		if (feat) then
			payload.feats[#payload.feats + 1] = {
				id = featId,
				name = feat.name,
				kind = feat.kind or "general",
				level = tonumber(feat.level) or 1,
				adminGranted = rpg.HasAdminFeat and rpg.HasAdminFeat(character, featId) or false
			}
		end
	end

	table.sort(payload.feats, function(a, b)
		if (a.kind != b.kind) then
			return a.kind < b.kind
		end

		return a.level < b.level
	end)

	return payload
end

function rpg.SendSheetInspect(client, target)
	if (!IsValid(client) or !IsValid(target)) then
		return false
	end

	local payload = buildInspectPayload(target)

	if (!payload) then
		client:Notify("That player has no character.")
		return false
	end

	net.Start("ixSf2eSheetInspect")
	net.WriteTable(payload)
	net.Send(client)

	return true
end

net.Receive("ixRpgMenuRequestOpen", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local target = net.ReadEntity()

	if (!IsValid(target) or !target:IsPlayer()) then
		return
	end

	rpg.SendSheetInspect(client, target)
end)

--- Staff actions. Every one re-checks admin access; the client panel is only a view.
local ACTIONS = {
	setLevel = function(client, character, value)
		rpg.SetLevel(character, value)

		return string.format("Level set to %d.", rpg.GetLevel(character))
	end,
	awardXpRank = function(client, character, value)
		local rank = rpg.XP_RANKS[tostring(value)]

		if (!rank) then
			return "Unknown XP rank."
		end

		local level, gained = rpg.AwardXp(character, rank.xp)

		return string.format("Awarded %d XP (%s). Level %d%s.",
			rank.xp, rank.label, level, gained > 0 and string.format(", +%d levels", gained) or "")
	end,
	awardXpAmount = function(client, character, value)
		local amount = math.floor(tonumber(value) or 0)

		if (amount == 0) then
			return "Enter a non-zero XP amount."
		end

		local level, gained = rpg.AwardXp(character, amount)

		if (amount > 0) then
			return string.format("Awarded %d XP. Level %d%s.",
				amount, level, gained > 0 and string.format(", +%d levels", gained) or "")
		end

		return string.format("Removed %d XP. Level %d.", math.abs(amount), level)
	end,
	forceRespec = function(client, character)
		rpg.WipeRpgSheetKeepLangAndBio(character)
		character:SetData(rpg.DATA_FORCE_RESPEC, true)
		rpg.NotifyRespecState(character)

		return "Sheet wiped. Target must run /respec."
	end,
	allowRespec = function(client, character)
		character:SetData(rpg.DATA_ALLOW_RESPEC, true)
		rpg.NotifyRespecState(character)

		return "Respec granted."
	end,
	allowRespecLanguages = function(client, character)
		character:SetData(rpg.DATA_ALLOW_RESPEC_LANG, true)
		rpg.NotifyRespecState(character)

		return "Language respec granted."
	end,
	toggleHeritageUnlock = function(client, character)
		local unlocked = character:GetData(rpg.DATA_HERITAGE_UNLOCK) != true

		character:SetData(rpg.DATA_HERITAGE_UNLOCK, unlocked)

		return unlocked and "Heritage restriction lifted." or "Heritage restriction restored."
	end,
	setAllegiance = function(client, character, value)
		value = tostring(value or ""):Trim()

		if (value == "" or #value > 32) then
			return "Allegiance must be 1 to 32 characters."
		end

		character:SetData(rpg.DATA_ALLEGIANCE, value)

		return "Allegiance set to " .. value .. "."
	end,
	grantHeroPoint = function(client, character)
		local points = math.floor(tonumber(character:GetData(rpg.DATA_HERO_POINTS, 0)) or 0) + 1

		character:SetData(rpg.DATA_HERO_POINTS, math.min(3, points))

		return "Hero point granted."
	end,
	heal = function(client, character)
		local ply = character:GetPlayer()

		character:SetData(rpg.DATA_DYING, 0)
		character:SetData(rpg.DATA_WOUNDED, 0)
		character:SetData(rpg.DATA_CONDITIONS, {})

		if (IsValid(ply)) then
			ply:SetHealth(rpg.GetMaxHitPoints(character))
		end

		return "Fully healed and conditions cleared."
	end,
	setBioTier = function(client, character, value)
		local maxTier = (rpg.BIORESONANCE_MAX_TIER ~= nil) and rpg.BIORESONANCE_MAX_TIER or 10
		local tier = math.Clamp(math.floor(tonumber(value) or 0), 0, maxTier)

		if (!rpg.SetCharacterBioresonanceTier) then
			return "Bioresonance API missing."
		end

		rpg.SetCharacterBioresonanceTier(character, tier)

		local formatted = rpg.FormatBioresonanceTier and rpg.FormatBioresonanceTier(tier)
			or string.format("%d, %s.", tier, rpg.BioresonanceTierLabel and rpg.BioresonanceTierLabel(tier) or tostring(tier))

		return "Bioresonance set to " .. formatted
	end,
	--- Grant any existing (non-placeholder) lore, ignoring chargen prerequisites.
	grantAdminLore = function(client, character, value)
		local loreId = tostring(value or ""):Trim()
		local def = rpg.lores.list[loreId]

		if (!def or def.isCustom or loreId == rpg.CUSTOM_LORE_ID) then
			return "Pick an existing lore definition."
		end

		local adminLores = rpg.SanitizeAdminLoreMap(character:GetData(rpg.DATA_ADMIN_LORES))

		adminLores[loreId] = rpg.RANK_TRAINED
		character:SetData(rpg.DATA_ADMIN_LORES, adminLores)

		return string.format("Granted lore: %s.", def.name or loreId)
	end,
	--- Invent a character-specific custom lore (Custom Lore placeholder).
	setCustomLore = function(client, character, value)
		if (!istable(value)) then
			return "Custom lore needs name, description, and category."
		end

		local custom = rpg.SanitizeCustomLore(value)

		if (custom.name == "") then
			return "Custom lore needs a name."
		end

		if (custom.description == "") then
			return "Custom lore needs a description."
		end

		if (custom.category == "") then
			return "Custom lore needs a valid existing category."
		end

		local adminLores = rpg.SanitizeAdminLoreMap(character:GetData(rpg.DATA_ADMIN_LORES))

		adminLores[rpg.CUSTOM_LORE_ID] = rpg.RANK_TRAINED
		character:SetData(rpg.DATA_ADMIN_LORES, adminLores)
		character:SetData(rpg.DATA_CUSTOM_LORE, custom)

		return string.format("Custom lore set: %s (%s).", custom.name, custom.category)
	end,
	removeAdminLore = function(client, character, value)
		local loreId = tostring(value or ""):Trim()
		local adminLores = rpg.SanitizeAdminLoreMap(character:GetData(rpg.DATA_ADMIN_LORES))

		if ((tonumber(adminLores[loreId]) or 0) <= 0) then
			return "That staff-granted lore is not on this character."
		end

		local def = rpg.ResolveLoreDef and rpg.ResolveLoreDef(loreId, character:GetData(rpg.DATA_CUSTOM_LORE))
			or rpg.lores.list[loreId]
		local label = (def and def.name) or loreId

		adminLores[loreId] = nil
		character:SetData(rpg.DATA_ADMIN_LORES, adminLores)

		if (loreId == rpg.CUSTOM_LORE_ID) then
			character:SetData(rpg.DATA_CUSTOM_LORE, nil)
		end

		return string.format("Removed staff lore: %s.", label)
	end,
	--- Force Award: permanent grants that survive respec and do not spend build budget.
	forceAwardFeat = function(client, character, value)
		local featId = rpg.NormalizeFeatId and rpg.NormalizeFeatId(tostring(value or ""):Trim())
			or tostring(value or ""):Trim()
		local feat = rpg.feats.list[featId]

		if (!feat) then
			return "Unknown feat."
		end

		local awards = rpg.GetAdminAwards(character)
		awards.feats[featId] = true
		rpg.SetAdminAwards(character, awards)
		rpg.RefreshPhysicalStats(character)

		return string.format("Force awarded feat: %s.", feat.name or featId)
	end,
	removeForceAwardFeat = function(client, character, value)
		local featId = rpg.NormalizeFeatId and rpg.NormalizeFeatId(tostring(value or ""):Trim())
			or tostring(value or ""):Trim()
		local awards = rpg.GetAdminAwards(character)

		if (!awards.feats[featId]) then
			return "That Force Award feat is not on this character."
		end

		awards.feats[featId] = nil
		rpg.SetAdminAwards(character, awards)
		rpg.RefreshPhysicalStats(character)

		local feat = rpg.feats.list[featId]

		return string.format("Removed Force Award feat: %s.", (feat and feat.name) or featId)
	end,
	forceAwardSkill = function(client, character, value)
		if (!istable(value)) then
			return "Skill award needs id and rank."
		end

		local skillId = rpg.NormalizeSkillId and rpg.NormalizeSkillId(tostring(value.id or ""):Trim())
			or tostring(value.id or ""):Trim()
		local rank = math.Clamp(math.floor(tonumber(value.rank) or 0), 0, rpg.RANK_LEGENDARY)

		if (!rpg.skills.list[skillId]) then
			return "Unknown skill."
		end

		local awards = rpg.GetAdminAwards(character)

		if (rank <= 0) then
			awards.skills[skillId] = nil
		else
			awards.skills[skillId] = rank
		end

		rpg.SetAdminAwards(character, awards)

		local name = rpg.skills.list[skillId].name or skillId

		if (rank <= 0) then
			return string.format("Cleared Force Award skill: %s.", name)
		end

		return string.format("Force awarded %s at %s.", name, rpg.RANK_NAMES[rank] or tostring(rank))
	end,
	forceAwardWeaponProf = function(client, character, value)
		if (!istable(value)) then
			return "Weapon proficiency award needs category and rank."
		end

		local category = string.lower(tostring(value.id or value.category or ""):Trim())
		local rank = math.Clamp(math.floor(tonumber(value.rank) or 0), 0, rpg.RANK_LEGENDARY)
		local allowed = false

		for _, id in ipairs(rpg.ADMIN_WEAPON_PROF_CATEGORIES or {}) do
			if (id == category) then
				allowed = true
				break
			end
		end

		if (!allowed) then
			return "Weapon category must be unarmed, simple, martial, or advanced."
		end

		local awards = rpg.GetAdminAwards(character)

		if (rank <= 0) then
			awards.weaponProf[category] = nil
		else
			awards.weaponProf[category] = rank
		end

		rpg.SetAdminAwards(character, awards)

		if (rank <= 0) then
			return string.format("Cleared Force Award weapon proficiency: %s.", category)
		end

		return string.format("Force awarded %s weapons at %s.", category, rpg.RANK_NAMES[rank] or tostring(rank))
	end,
	forceAwardArmorProf = function(client, character, value)
		if (!istable(value)) then
			return "Armor proficiency award needs category and rank."
		end

		local category = string.lower(tostring(value.id or value.category or ""):Trim())
		local rank = math.Clamp(math.floor(tonumber(value.rank) or 0), 0, rpg.RANK_LEGENDARY)
		local allowed = false

		for _, id in ipairs(rpg.ADMIN_ARMOR_PROF_CATEGORIES or {}) do
			if (id == category) then
				allowed = true
				break
			end
		end

		if (!allowed) then
			return "Armor category must be unarmored, light, medium, or heavy."
		end

		local awards = rpg.GetAdminAwards(character)

		if (rank <= 0) then
			awards.armorProf[category] = nil
		else
			awards.armorProf[category] = rank
		end

		rpg.SetAdminAwards(character, awards)

		if (rank <= 0) then
			return string.format("Cleared Force Award armor proficiency: %s.", category)
		end

		return string.format("Force awarded %s armor at %s.", category, rpg.RANK_NAMES[rank] or tostring(rank))
	end,
	forceAwardProficiency = function(client, character, value)
		local profId = tostring(value or ""):Trim()
		local def = rpg.proficiencies.list[profId]

		if (!def) then
			return "Unknown proficiency."
		end

		local awards = rpg.GetAdminAwards(character)
		awards.proficiencies[profId] = true
		rpg.SetAdminAwards(character, awards)

		return string.format("Force awarded proficiency: %s.", def.name or profId)
	end,
	removeForceAwardProficiency = function(client, character, value)
		local profId = tostring(value or ""):Trim()
		local awards = rpg.GetAdminAwards(character)

		if (!awards.proficiencies[profId]) then
			return "That Force Award proficiency is not on this character."
		end

		awards.proficiencies[profId] = nil
		rpg.SetAdminAwards(character, awards)

		local def = rpg.proficiencies.list[profId]

		return string.format("Removed Force Award proficiency: %s.", (def and def.name) or profId)
	end,
	forceAwardMaxHp = function(client, character, value)
		local amount = math.max(0, math.floor(tonumber(value) or 0))
		local awards = rpg.GetAdminAwards(character)
		awards.maxHp = amount
		rpg.SetAdminAwards(character, awards)
		rpg.RefreshPhysicalStats(character)

		return string.format("Force Award max HP bonus set to +%d.", amount)
	end,
	forceAwardAc = function(client, character, value)
		local amount = math.floor(tonumber(value) or 0)
		local awards = rpg.GetAdminAwards(character)
		awards.ac = amount
		rpg.SetAdminAwards(character, awards)

		return string.format("Force Award AC bonus set to %+d.", amount)
	end,
	forceAwardHardness = function(client, character, value)
		local amount = math.max(0, math.floor(tonumber(value) or 0))
		local awards = rpg.GetAdminAwards(character)
		awards.hardness = amount
		rpg.SetAdminAwards(character, awards)

		return string.format("Force Award hardness set to %d.", amount)
	end
}

net.Receive("ixSf2eSheetAction", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local actionId = net.ReadString()
	local target = net.ReadEntity()
	local value = net.ReadType()

	local handler = ACTIONS[actionId]

	if (!handler or !IsValid(target) or !target:IsPlayer()) then
		return
	end

	local character = target:GetCharacter()

	if (!character) then
		client:Notify("That player has no character.")
		return
	end

	local result = handler(client, character, value)

	character:Save()
	character:Sync()

	hook.Run("HavenRpgSheetUpdated", target, character)

	client:Notify(string.format("[%s] %s", character:GetName(), tostring(result or "Done.")))
	rpg.SendSheetInspect(client, target)

	ix.log.Add(client, "sf2eSheetAction", character:GetName(), actionId, tostring(value))
end)

--- Log format for staff sheet edits.
local function registerSf2eLogTypes()
	if (rpg._sf2eLogTypesRegistered or !(ix.log and ix.log.AddType)) then
		return
	end

	rpg._sf2eLogTypesRegistered = true
	if (ix.log and ix.log.AddType) then
		ix.log.AddType("sf2eSheetAction", function(client, name, action, value)
			return string.format("%s used SF2e action '%s' on %s (value: %s)",
				client:Name(), action, name, value)
		end, FLAG_WARNING)

		ix.log.AddType("sf2eCheckRoll", function(client, label, roll, total, dc, degree, visMode)
			return string.format("%s rolled %s: d20 %d%+d = %d (DC %s, degree %s, vis %s)",
				client:Name(), tostring(label), roll, total - roll, total,
				tostring(dc or 0), tostring(degree), tostring(visMode or "public"))
		end, FLAG_NORMAL)

		ix.log.AddType("sf2eCombatAction", function(client, action, detail)
			return string.format("%s combat action '%s'%s", client:Name(), tostring(action),
				detail and (" — " .. tostring(detail)) or "")
		end, FLAG_NORMAL)

		ix.log.AddType("sf2eDying", function(client, event, detail)
			return string.format("%s %s%s", client:Name(), tostring(event),
				detail and (" — " .. tostring(detail)) or "")
		end, FLAG_WARNING)

		ix.log.AddType("sf2eCondition", function(client, event, detail)
			return string.format("%s condition %s%s", client:Name(), tostring(event),
				detail and (" — " .. tostring(detail)) or "")
		end, FLAG_NORMAL)

		ix.log.AddType("sf2eParty", function(client, event, detail)
			return string.format("%s party %s%s", client:Name(), tostring(event),
				detail and (" — " .. tostring(detail)) or "")
		end, FLAG_NORMAL)
	end
end

hook.Add("InitializedPlugins", "ixSf2eSheetLogType", registerSf2eLogTypes)
hook.Add("InitPostEntity", "ixSf2eSheetLogTypeLate", registerSf2eLogTypes)

net.Receive("ixRpgSheetRoll", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	if (!rpg.IsSheetComplete(character)) then
		client:Notify("Build your character sheet with /respec first.")
		return
	end

	local tier = net.ReadString()
	local key = net.ReadString()
	local mode = net.ReadString()
	local dcRaw = net.ReadUInt(8)
	local visMode = net.ReadString()
	local dc = dcRaw > 0 and math.Clamp(dcRaw, 1, 99) or nil

	if (visMode != "private_gm" and visMode != "blind_gm" and visMode != "self") then
		visMode = "public"
	end

	if (mode != "advantage" and mode != "disadvantage") then
		mode = "normal"
	end

	local label

	if (tier == "save" and (key == "fort" or key == "ref" or key == "will")) then
		label = key == "fort" and "Fortitude" or (key == "ref" and "Reflex" or "Will")
	elseif (tier == "skill" and rpg.skills.list[key]) then
		label = rpg.skills.list[key].name or key
	elseif (tier == "perception" and key == "perception") then
		label = "Perception"
	elseif (tier == "lore") then
		if (rpg.GetLoreRank(character, key) < rpg.RANK_TRAINED) then
			client:Notify("You are not trained in that lore.")
			return
		end

		local def = rpg.ResolveLoreDef and rpg.ResolveLoreDef(key, character:GetData(rpg.DATA_CUSTOM_LORE))
			or rpg.lores.list[key]

		label = (def and def.name) or key
	else
		return
	end

	local modifier = rpg.ComputeRollModifier(character, tier, key)
	local roll, total = rpg.RollCheck(character, modifier, mode)
	local degree = dc and rpg.DegreeOfSuccess(roll, total, dc) or nil
	local modeNote = mode == "normal" and "" or (", " .. mode)

	rpg.AnnounceCheckResult(client, label .. modeNote, roll, total, dc or 0, degree, {visMode = visMode})
end)
