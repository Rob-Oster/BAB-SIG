-- SF2e live condition helpers + bonus/flat-check utilities.
-- Catalog definitions stay in conditions/; encounter state lives on combatant.conditions.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.COVER_GRADES = {
	none = {id = "none", bonus = 0, label = "None"},
	lesser = {id = "lesser", bonus = 1, label = "Lesser"},
	standard = {id = "standard", bonus = 2, label = "Standard"},
	greater = {id = "greater", bonus = 4, label = "Greater"}
}

rpg.COVER_GRADE_ORDER = {"none", "lesser", "standard", "greater"}

local ALIASES = {
	flat_footed = "off_guard",
	off_guard = "off_guard"
}

local function canonicalId(id)
	id = string.lower(tostring(id or ""))

	if (ALIASES[id]) then
		return ALIASES[id]
	end

	local def = rpg.conditions and rpg.conditions.list and rpg.conditions.list[id]

	if (def and def.aliasOf) then
		return tostring(def.aliasOf)
	end

	return id
end

--- Highest bonus of each type stacks; different types stack with each other.
--- Pass positive numbers for bonuses and negative for penalties of that type.
function rpg.SumBonuses(parts)
	parts = istable(parts) and parts or {}
	local circ, status, item = 0, 0, 0

	if (istable(parts.circumstance)) then
		for _, v in ipairs(parts.circumstance) do
			local n = tonumber(v) or 0

			if (n > 0) then
				circ = math.max(circ, n)
			elseif (n < 0) then
				circ = math.min(circ, n)
			end
		end
	elseif (parts.circumstance != nil) then
		circ = tonumber(parts.circumstance) or 0
	end

	if (istable(parts.status)) then
		local bestPos, worstNeg = 0, 0

		for _, v in ipairs(parts.status) do
			local n = tonumber(v) or 0

			if (n > 0) then
				bestPos = math.max(bestPos, n)
			elseif (n < 0) then
				worstNeg = math.min(worstNeg, n)
			end
		end

		status = bestPos + worstNeg
	elseif (parts.status != nil) then
		status = tonumber(parts.status) or 0
	end

	if (istable(parts.item)) then
		local bestPos, worstNeg = 0, 0

		for _, v in ipairs(parts.item) do
			local n = tonumber(v) or 0

			if (n > 0) then
				bestPos = math.max(bestPos, n)
			elseif (n < 0) then
				worstNeg = math.min(worstNeg, n)
			end
		end

		item = bestPos + worstNeg
	elseif (parts.item != nil) then
		item = tonumber(parts.item) or 0
	end

	return circ + status + item, circ, status, item
end

--- Raw d20 vs DC. Never accepts modifiers.
function rpg.FlatCheck(dc)
	dc = tonumber(dc) or 10
	local roll = math.random(1, 20)

	if (dc <= 1) then
		return true, 3, roll -- auto success treated as crit for callers that care
	end

	if (dc >= 21) then
		return false, 0, roll
	end

	local degree = rpg.DegreeOfSuccess(roll, roll, dc)

	return degree >= 2, degree, roll
end

function rpg.CoverBonus(gradeId)
	local grade = rpg.COVER_GRADES[tostring(gradeId or "none")]

	return grade and grade.bonus or 0
end

function rpg.CoverLabel(gradeId)
	local grade = rpg.COVER_GRADES[tostring(gradeId or "none")]

	return grade and grade.label or "None"
end

--- Operative Aim: treat cover one step worse (greater→standard→lesser→none).
function rpg.WorsenCoverGrade(gradeId)
	local id = tostring(gradeId or "none")

	if (id == "greater") then
		return "standard"
	end

	if (id == "standard") then
		return "lesser"
	end

	if (id == "lesser") then
		return "none"
	end

	return "none"
end

function rpg.NormalizeCoverGrade(token)
	token = string.lower(tostring(token or "none"))

	if (rpg.COVER_GRADES[token]) then
		return token
	end

	return "none"
end

function rpg.HasCondition(combatant, id)
	if (!istable(combatant) or !istable(combatant.conditions)) then
		return false
	end

	id = canonicalId(id)
	local value = combatant.conditions[id]

	if (value == nil and id == "off_guard") then
		value = combatant.conditions.flat_footed
	end

	if (value == nil or value == false) then
		return false
	end

	if (isnumber(value)) then
		return value > 0
	end

	return value == true or value != nil
end

function rpg.GetConditionValue(combatant, id)
	if (!rpg.HasCondition(combatant, id)) then
		return 0
	end

	id = canonicalId(id)
	local value = combatant.conditions[id]

	if (value == nil and id == "off_guard") then
		value = combatant.conditions.flat_footed
	end

	if (isnumber(value)) then
		return value
	end

	return 1
end

function rpg.ApplyCondition(combatant, id, value)
	if (!istable(combatant)) then
		return false
	end

	combatant.conditions = combatant.conditions or {}
	id = canonicalId(id)

	-- Aegis of the Archon: warded allies are immune to mental frightened/confused.
	if (SERVER and value ~= nil and value ~= false
		and (id == "frightened" or id == "confused")
		and rpg.combat and rpg.combat.IsAegisProtectedCombatant
		and rpg.combat.IsAegisProtectedCombatant(combatant)) then
		return true
	end

	-- Admin audit: every condition add/remove is Helix-logged.
	if (SERVER and combatant.entIndex and ix.log and ix.log.Add) then
		local condPly = Entity(combatant.entIndex)

		if (IsValid(condPly) and condPly:IsPlayer()) then
			ix.log.Add(condPly, "sf2eCondition", id,
				(value == nil or value == false) and "removed" or "applied",
				tostring(value ~= nil and value ~= false and value or ""))
		end
	end

	local def = rpg.conditions and rpg.conditions.list and rpg.conditions.list[id]
	local wantsValue = def and def.value == true

	if (value == nil or value == false) then
		combatant.conditions[id] = nil

		if (id == "off_guard") then
			combatant.conditions.flat_footed = nil
		end

		if (SERVER and combatant.entIndex and rpg.SyncConditionsToCharacter) then
			rpg.SyncConditionsToCharacter(Entity(combatant.entIndex))
		end

		return true
	end

	if (wantsValue or isnumber(value)) then
		local n = math.max(0, math.floor(tonumber(value) or 1))

		if (n <= 0) then
			combatant.conditions[id] = nil
		else
			local existing = tonumber(combatant.conditions[id]) or 0
			combatant.conditions[id] = math.max(existing, n)
		end
	else
		combatant.conditions[id] = true
	end

	if (id == "off_guard") then
		combatant.conditions.flat_footed = combatant.conditions.off_guard
	end

	if (SERVER and combatant.entIndex and rpg.SyncConditionsToCharacter) then
		rpg.SyncConditionsToCharacter(Entity(combatant.entIndex))
	end

	return true
end

function rpg.RemoveCondition(combatant, id)
	return rpg.ApplyCondition(combatant, id, false)
end

-- Persistent conditions: catalog conditions on player combatants are mirrored
-- onto the character's DATA_CONDITIONS so statuses (including dead/dying)
-- survive relogs. Detection/stealth states and per-turn combat-flow flags are
-- excluded; ids outside the condition catalog are runtime-only.
rpg.PERSIST_CONDITION_DENYLIST = {
	unnoticed = true,
	undetected = true,
	hidden = true,
	concealed = true,
	invisible = true,
	fleeing = true,
	grabbed = true,
	restrained = true,
	-- Situational: re-derived from prone/flanking each fight, never persisted.
	off_guard = true
}

local function isScalarConditionValue(v)
	return v == true or isnumber(v) or isstring(v)
end

function rpg.IsPersistableCondition(id)
	id = canonicalId(id)

	local def = rpg.conditions and rpg.conditions.list and rpg.conditions.list[id]

	return def != nil and rpg.PERSIST_CONDITION_DENYLIST[id] != true
end

function rpg.GetPersistedConditions(character)
	if (!character or !character.GetData) then
		return {}
	end

	local data = character:GetData(rpg.DATA_CONDITIONS)

	return istable(data) and data or {}
end

function rpg.SetPersistedCondition(character, id, value)
	if (!character or !character.GetData or !character.SetData) then
		return false
	end

	id = canonicalId(id)

	if (!rpg.IsPersistableCondition(id)) then
		return false
	end

	local out = {}

	for k, v in pairs(rpg.GetPersistedConditions(character)) do
		out[canonicalId(k)] = v
	end

	if (value == nil or value == false) then
		out[id] = nil
	elseif (isnumber(value)) then
		if (value > 0) then
			out[id] = value
		else
			out[id] = nil
		end
	else
		out[id] = true
	end

	character:SetData(rpg.DATA_CONDITIONS, out)

	return true
end

local function conditionsEqual(a, b)
	for k, v in pairs(a) do
		if (b[k] ~= v) then
			return false
		end
	end

	for k in pairs(b) do
		if (a[k] == nil) then
			return false
		end
	end

	return true
end

--- Merge live combatant conditions + authoritative character counters into
--- DATA_CONDITIONS. Safe to call with no combatant (OOC transitions): the
--- existing persisted table is kept as the base so stored statuses survive.
function rpg.SyncConditionsToCharacter(ent)
	if (!SERVER or !IsValid(ent) or !ent:IsPlayer()) then
		return
	end

	local character = ent:GetCharacter()

	if (!character or !character.GetData) then
		return
	end

	local out = {}

	for id, v in pairs(rpg.GetPersistedConditions(character)) do
		id = canonicalId(id)

		if (isScalarConditionValue(v)) then
			out[id] = v
		end
	end

	local combatant = rpg.combat and rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ent))

	if (combatant and istable(combatant.conditions)) then
		for id, v in pairs(combatant.conditions) do
			id = canonicalId(id)

			if (rpg.IsPersistableCondition(id) and isScalarConditionValue(v)) then
				out[id] = v
			end
		end
	end

	-- Character data counters are authoritative; combatant conditions hold
	-- high-water marks that must not overwrite the live values.
	local function dataNum(key)
		return math.max(0, math.floor(tonumber(character:GetData(key, 0)) or 0))
	end

	local dying = dataNum(rpg.DATA_DYING)
	local wounded = dataNum(rpg.DATA_WOUNDED)
	local doomed = dataNum(rpg.DATA_DOOMED)
	local remain = dataNum(rpg.DATA_UNCONSCIOUS_REMAIN)

	if (dying > 0) then
		out.dying = dying
	else
		out.dying = nil
	end

	if (wounded > 0) then
		out.wounded = wounded
	else
		out.wounded = nil
	end

	if (doomed > 0) then
		out.doomed = doomed
	else
		out.doomed = nil
	end

	if (remain <= 0 and dying <= 0 and !ent:GetNWBool("ixSf2eKnockedOut", false)) then
		out.unconscious = nil
	end

	-- Timed conditions (conditionRounds) persist alongside so durations survive
	-- relogs; OOC they tick down at 6 seconds per round.
	local outRounds = {}
	local storedRounds = character:GetData(rpg.DATA_CONDITION_ROUNDS)

	if (istable(storedRounds)) then
		for id, rounds in pairs(storedRounds) do
			id = canonicalId(id)

			if (out[id] ~= nil and isnumber(rounds) and rounds > 0) then
				outRounds[id] = math.floor(rounds)
			end
		end
	end

	if (combatant and istable(combatant.conditionRounds)) then
		for id, rounds in pairs(combatant.conditionRounds) do
			id = canonicalId(id)

			if (out[id] ~= nil and isnumber(rounds) and rounds > 0) then
				outRounds[id] = math.max(outRounds[id] or 0, math.floor(rounds))
			end
		end
	end

	local prev = {}
	local prevRounds = {}

	for id, v in pairs(rpg.GetPersistedConditions(character)) do
		prev[canonicalId(id)] = v
	end

	if (istable(storedRounds)) then
		for id, rounds in pairs(storedRounds) do
			prevRounds[canonicalId(id)] = rounds
		end
	end

	if (!conditionsEqual(out, prev)) then
		character:SetData(rpg.DATA_CONDITIONS, out)
	end

	if (!conditionsEqual(outRounds, prevRounds)) then
		character:SetData(rpg.DATA_CONDITION_ROUNDS, outRounds)
	end
end

function rpg.GetStatusPenalty(combatant)
	if (!istable(combatant)) then
		return 0
	end

	local frightened = rpg.GetConditionValue(combatant, "frightened")
	local sickened = rpg.GetConditionValue(combatant, "sickened")

	return -math.max(frightened, sickened)
end

function rpg.GetDetection(combatant)
	if (!istable(combatant) or !istable(combatant.conditions)) then
		return "observed"
	end

	if (combatant.conditions.unnoticed) then
		return "unnoticed"
	end

	if (combatant.conditions.undetected) then
		return "undetected"
	end

	if (combatant.conditions.hidden) then
		return "hidden"
	end

	return "observed"
end

function rpg.SetDetection(combatant, state)
	if (!istable(combatant)) then
		return
	end

	combatant.conditions = combatant.conditions or {}
	combatant.conditions.hidden = nil
	combatant.conditions.undetected = nil
	combatant.conditions.unnoticed = nil

	state = tostring(state or "observed")

	if (state == "hidden" or state == "undetected" or state == "unnoticed") then
		combatant.conditions[state] = true
	end
end

--- Two allies opposite a foe → foe is off-guard to those allies.
function rpg.IsFlanking(enc, attackerC, targetC)
	if (!enc or !attackerC or !targetC) then
		return false
	end

	local attacker = Entity(attackerC.entIndex or 0)
	local target = Entity(targetC.entIndex or 0)

	if (!IsValid(attacker) or !IsValid(target)) then
		return false
	end

	local tPos = target:WorldSpaceCenter()
	local aPos = attacker:WorldSpaceCenter()
	local toAttacker = (aPos - tPos)

	if (toAttacker:LengthSqr() < 1) then
		return false
	end

	toAttacker:Normalize()
	local reach = rpg.FeetToUnits and rpg.FeetToUnits(5) or (5 * (rpg.UNITS_PER_FOOT or 12))

	for _, other in pairs(enc.combatants or {}) do
		if (other == attackerC or other == targetC or other.left or other.downed or other.observer) then
			continue
		end

		if (!rpg.combat.AreHostile(enc, other.allegiance, targetC.allegiance)) then
			continue
		end

		if (other.allegiance != attackerC.allegiance and !rpg.combat.AreHostile(enc, attackerC.allegiance, targetC.allegiance)) then
			-- ally must share hostility toward target; same allegiance is enough
		end

		if (other.allegiance != attackerC.allegiance) then
			continue
		end

		local ally = Entity(other.entIndex or 0)

		if (!IsValid(ally)) then
			continue
		end

		local toAlly = ally:WorldSpaceCenter() - tPos

		if (toAlly:LengthSqr() > (reach * reach) or (aPos - tPos):LengthSqr() > (reach * reach)) then
			-- both must be adjacent-ish (within ~5 ft + a little slack for models)
			local slack = reach * 1.75

			if ((ally:WorldSpaceCenter() - tPos):LengthSqr() > slack * slack) then
				continue
			end

			if ((aPos - tPos):LengthSqr() > slack * slack) then
				continue
			end
		end

		toAlly:Normalize()

		-- Opposite-ish: dot product of directions from target roughly negative.
		if (toAttacker:Dot(toAlly) <= -0.5) then
			return true
		end
	end

	return false
end

function rpg.RefreshFlankingOffGuard(enc)
	if (!enc) then
		return
	end

	for _, c in pairs(enc.combatants or {}) do
		if (c._flankOffGuard) then
			rpg.RemoveCondition(c, "off_guard")
			c._flankOffGuard = nil
		end
	end

	-- Off-guard from flanking is attacker-relative in full SF2e; we approximate as
	-- the foe is off-guard while any valid flank exists against them.
	for idx, targetC in pairs(enc.combatants or {}) do
		if (targetC.left or targetC.downed or targetC.observer) then
			continue
		end

		for _, attackerC in pairs(enc.combatants or {}) do
			if (attackerC == targetC or attackerC.left or attackerC.downed) then
				continue
			end

			if (!rpg.combat.AreHostile(enc, attackerC.allegiance, targetC.allegiance)) then
				continue
			end

			if (rpg.IsFlanking(enc, attackerC, targetC)) then
				rpg.ApplyCondition(targetC, "off_guard", true)
				targetC._flankOffGuard = true
				break
			end
		end
	end
end

--- Actions regained at turn start after quickened / slowed / stunned.
function rpg.GetTurnActions(combatant)
	local base = tonumber(ix.config and ix.config.Get and ix.config.Get("havenRpgCombatActionsPerTurn", 3)) or 3
	base = math.max(0, math.floor(base))

	if (!istable(combatant)) then
		return base
	end

	local quickened = rpg.HasCondition(combatant, "quickened") and 1 or 0
	local slowed = rpg.GetConditionValue(combatant, "slowed")
	local stunned = rpg.GetConditionValue(combatant, "stunned")

	-- Stunned spends actions equal to its value, then reduces; simplified: lose that many actions this turn.
	local actions = base + quickened - slowed - stunned

	return math.max(0, actions)
end

--- Tick turn-start condition bookkeeping (frightened, cover flags, stunned clear stub).
function rpg.TickTurnStartConditions(combatant)
	if (!istable(combatant)) then
		return
	end

	combatant.conditions = combatant.conditions or {}

	if (combatant.conditions.raised_shield) then
		combatant.conditions.raised_shield = nil
		combatant.shieldBlockAvailable = nil
	end

	if (combatant.conditions.taking_cover) then
		combatant.conditions.taking_cover = nil
	end

	-- Active hunkering clears; claimed cover for the fight persists via tookCoverThisCombat / coverClaimed.

	if (combatant.conditions.frightened) then
		local nextVal = math.max(0, (tonumber(combatant.conditions.frightened) or 1) - 1)

		if (nextVal <= 0) then
			combatant.conditions.frightened = nil
		else
			combatant.conditions.frightened = nextVal
		end
	end

	if (combatant.conditions.stunned) then
		-- Simplified: stunned value is spent as lost actions in GetTurnActions, then cleared.
		combatant.conditions.stunned = nil
	end

	-- Timed on-hit conditions (sfOnHit rounds=N): expire at the start of this creature's turn.
	if (istable(combatant.conditionRounds)) then
		for id, rounds in pairs(combatant.conditionRounds) do
			local nextVal = math.max(0, math.floor(tonumber(rounds) or 0) - 1)

			if (nextVal <= 0) then
				combatant.conditionRounds[id] = nil
				rpg.RemoveCondition(combatant, id)
			else
				combatant.conditionRounds[id] = nextVal
			end
		end
	end

	-- Persistent damage ticks at end of turn (rpg.combat.EndTurn → rpg.TickPersistentDamage).
end

local function setProneNW(combatant, on)
	if (!SERVER or !istable(combatant) or !combatant.entIndex) then
		return
	end

	local ent = Entity(combatant.entIndex)

	if (IsValid(ent) and ent:IsPlayer()) then
		ent:SetNWBool("ixSf2eProne", on == true)
	end
end

function rpg.ApplyProne(combatant)
	if (!istable(combatant)) then
		return
	end

	rpg.ApplyCondition(combatant, "prone", true)
	rpg.ApplyCondition(combatant, "off_guard", true)
	setProneNW(combatant, true)
end

function rpg.ClearProne(combatant)
	if (!istable(combatant)) then
		return
	end

	rpg.RemoveCondition(combatant, "prone")
	setProneNW(combatant, false)

	-- Keep off-guard if another source (flanking) still applies; callers may refresh.
	if (!combatant._flankOffGuard) then
		rpg.RemoveCondition(combatant, "off_guard")
	end
end
