-- Shared combat encounter state for SF2e turn-based fights.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.combat = rpg.combat or {}
rpg.combat.encounters = rpg.combat.encounters or {}
rpg.combat.nextId = rpg.combat.nextId or 1

rpg.COMBAT_STATUS = {
	ACTIVE = "active",
	ENDED = "ended"
}

function rpg.combat.CreateEncounter(opts)
	opts = istable(opts) and opts or {}
	local id = rpg.combat.nextId
	rpg.combat.nextId = id + 1

	local enc = {
		id = id,
		status = rpg.COMBAT_STATUS.ACTIVE,
		-- Turns stay off until ConfirmStart (HUD / GM Start Combat).
		started = false,
		combatants = {}, -- [entIndex] = combatant
		order = {}, -- ent indices in initiative order
		turnIndex = 1,
		round = 1,
		awardXp = opts.awardXp == true,
		xpRank = opts.xpRank,
		xpAmount = math.max(0, math.floor(tonumber(opts.xpAmount) or 0)),
		paused = false,
		-- EntIndex of the GM with "Automatically Possess CENTs" on (nil/0 = off). One per fight.
		autoPossessGm = nil,
		hostility = {} -- allegiance -> set of hostile allegiances; empty = all other allegiances hostile
	}

	rpg.combat.encounters[id] = enc
	return enc
end

function rpg.combat.Get(id)
	return rpg.combat.encounters[id]
end

--- Viewer-aware name for a combatant row or entity (never leaks CENT true names).
function rpg.combat.GetDisplayName(combatantOrEnt, viewer)
	if (IsValid(combatantOrEnt)) then
		if (combatantOrEnt.GetDisplayNameFor) then
			return combatantOrEnt:GetDisplayNameFor(viewer)
		end

		if (combatantOrEnt:IsPlayer()) then
			local character = combatantOrEnt:GetCharacter()

			return (character and character:GetName()) or combatantOrEnt:Name() or "?"
		end
	end

	local c = istable(combatantOrEnt) and combatantOrEnt or nil

	if (!c) then
		return "?"
	end

	if (c.isCent) then
		local ent = Entity(c.entIndex or 0)

		if (IsValid(ent) and ent.GetDisplayNameFor) then
			return ent:GetDisplayNameFor(viewer)
		end

		if (c.knownPublicly) then
			return c.name or "CENT"
		end

		if (IsValid(viewer) and viewer:IsPlayer()) then
			local character = viewer:GetCharacter()
			local persistId = c.persistId

			if (character and persistId and rpg.CentIsRecognized and rpg.CentIsRecognized(character, persistId)) then
				return c.name or "CENT"
			end

			-- Admins see true names via IsRecognizedBy on live ents; for stale rows, same rule.
			if (viewer:IsAdmin()) then
				return c.name or "CENT"
			end
		end

		local cover = c.unrecognizedName

		if (isstring(cover) and cover != "") then
			return cover
		end

		return "Unknown Figure"
	end

	return c.name or "?"
end

function rpg.combat.FindForEntity(ent)
	if (!IsValid(ent)) then return nil, nil end
	local idx = ent:EntIndex()
	for id, enc in pairs(rpg.combat.encounters) do
		local row = enc.status == rpg.COMBAT_STATUS.ACTIVE and enc.combatants[idx] or nil

		-- Left combatants stay in the table for history, but they are not "in" the fight.
		if (row and row.left != true) then
			return enc, row
		end
	end
	return nil, nil
end

--- Players who must not be Strike/halo/AoE targets: Helix noclip observer, combat GM mode,
--- or a staff body while possessing (the CENT remains targetable).
function rpg.IsCombatUntargetable(ent)
	if (!IsValid(ent) or !ent:IsPlayer()) then
		return false
	end

	-- Helix observer = noclip (not seated).
	if (ent:GetMoveType() == MOVETYPE_NOCLIP and !ent:InVehicle()) then
		return true
	end

	-- Possessing staff: target the CENT, never the hidden controller body.
	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ent)) then
		return true
	end

	-- Combat GM / observer flag on this player combatant.
	if (SERVER and rpg.combat and rpg.combat.FindForEntity) then
		local _, row = rpg.combat.FindForEntity(ent)

		if (row and row.observer == true) then
			return true
		end
	elseif (CLIENT and istable(rpg._combatState) and istable(rpg._combatState.combatants)) then
		local row = rpg._combatState.combatants[ent:EntIndex()]
			or rpg._combatState.combatants[tostring(ent:EntIndex())]

		if (row and row.observer == true) then
			return true
		end
	end

	return false
end

function rpg.CanCombatTarget(ent)
	if (!IsValid(ent)) then
		return false
	end

	if (rpg.IsCombatUntargetable(ent)) then
		return false
	end

	if (ent:IsPlayer()) then
		return ent:Alive()
	end

	if (ent:GetClass() == "ix_haven_cent") then
		if (rpg.IsCentDead and rpg.IsCentDead(ent)) then
			return false
		end

		if (rpg.IsCentCorpse and rpg.IsCentCorpse(ent)) then
			return false
		end

		return true
	end

	return false
end

function rpg.combat.IsInCombat(ent)
	local enc = rpg.combat.FindForEntity(ent)
	return enc != nil
end

function rpg.combat.MakeCombatant(ent, allegiance)
	local character = ent:IsPlayer() and ent:GetCharacter() or nil
	local isCent = ent:GetClass() == "ix_haven_cent"

	local hp, maxHp, ac, speed, perception = 10, 10, 10, 25, 0
	local name = tostring(ent)

	if (character) then
		hp = ent:Health()
		maxHp = rpg.GetMaxHitPoints(character)
		ac = rpg.GetArmorClass(character)
		speed = rpg.GetSpeedFeet(character)
		perception = rpg.GetPerceptionModifier(character)
		name = character:GetName()
		allegiance = allegiance or rpg.GetAllegiance(character)
	elseif (isCent and ent.GetCombatSheet) then
		local sheet = ent:GetCombatSheet()
		hp = sheet.hp or ent:Health()
		maxHp = sheet.maxHp or hp
		ac = sheet.ac or 15

		if (rpg.IsCentFlightMode and rpg.IsCentFlightMode(ent)) then
			speed = sheet.flyingSpeed or (rpg.GetCentFlyingSpeed and rpg.GetCentFlyingSpeed(ent)) or 0
		else
			speed = sheet.speed or 25
		end

		perception = sheet.perception or 0
		name = sheet.name or "CENT"
		allegiance = allegiance or sheet.allegiance or rpg.DEFAULT_ALLEGIANCE_CENT
	end

	local faction = nil

	if (isCent) then
		faction = (rpg.GetCentFaction and rpg.GetCentFaction(ent))
			or ent.CentFaction
			or (ent.ExtraData and ent.ExtraData.faction)
			or (ent.GetCombatSheet and ent:GetCombatSheet() and ent:GetCombatSheet().faction)
	elseif (character and character.GetFaction) then
		local facIndex = character:GetFaction()
		local facTable = ix.faction and ix.faction.indices and ix.faction.indices[facIndex]
		faction = facTable and (facTable.name or facTable.uniqueID) or nil
	end

	local combatant = {
		entIndex = ent:EntIndex(),
		ent = ent,
		characterId = character and character:GetID() or nil,
		name = name,
		unrecognizedName = isCent and ent.GetUnrecognizedName and ent:GetUnrecognizedName() or nil,
		persistId = isCent and ent.GetPersistID and ent:GetPersistID() or nil,
		knownPublicly = isCent and ent.GetKnownPublicly and ent:GetKnownPublicly() == true or false,
		allegiance = allegiance or (rpg.GetDefaultPlayerAllegiance and rpg.GetDefaultPlayerAllegiance()) or rpg.DEFAULT_ALLEGIANCE_PLAYER,
		faction = faction,
		initiative = 0,
		initiativeRoll = 0,
		initiativePending = false,
		actions = 3,
		reaction = true,
		map = 0, -- multiple attack penalty steps 0/1/2
		speedFeet = speed,
		speedRemaining = 0, -- Stride/Step grants budget; turn start does not
		allowPassthrough = false, -- red by default: others may not pass through your space
		hp = hp,
		maxHp = maxHp,
		tempHp = 0,
		ac = ac,
		perception = perception,
		conditions = {},
		tookCoverThisCombat = false,
		coverClaimed = "none",
		detection = "observed",
		isCent = isCent,
		left = false,
		downed = false,
		disconnected = false,
		observer = false
	}

	-- Persisted character conditions (statuses that survived relog / OOC time)
	-- seed the combatant so they apply in the next fight.
	if (character and character.GetData and rpg.GetPersistedConditions and rpg.IsPersistableCondition) then
		for id, v in pairs(rpg.GetPersistedConditions(character)) do
			if ((v == true or isnumber(v) or isstring(v)) and rpg.IsPersistableCondition(id)) then
				combatant.conditions[id] = v
			end
		end
	end

	-- Prone implies off-guard; off_guard itself never persists.
	if (combatant.conditions.prone and combatant.conditions.off_guard == nil) then
		combatant.conditions.off_guard = true
		combatant.conditions.flat_footed = true
	end

	return combatant
end

--- Normalize CENT/player faction labels into empire / nation / other.
function rpg.GetFactionSide(faction)
	local f = string.lower(tostring(faction or ""))

	if (f == "") then
		return nil
	end

	if (string.find(f, "empire", 1, true)) then
		return "empire"
	end

	if (string.find(f, "nation", 1, true)) then
		return "nation"
	end

	return nil
end

--- Empire ↔ Nation are naturally opposed unless they share an allegiance string.
function rpg.AreFactionsNaturallyHostile(factionA, factionB)
	local a = rpg.GetFactionSide(factionA)
	local b = rpg.GetFactionSide(factionB)

	return a and b and a != b
end

--- Explicit encounter hostility mark (enc.hostility[a][b] = true).
function rpg.combat.IsMarkedHostile(enc, a, b)
	if (!istable(enc) or !istable(enc.hostility) or !a or !b) then
		return false
	end

	if (enc.hostility[a] and enc.hostility[a][b] == true) then
		return true
	end

	if (enc.hostility[b] and enc.hostility[b][a] == true) then
		return true
	end

	return false
end

--- "ally" | "hostile" | "other" for halos / UI.
--- ally = same allegiance; hostile = marked or Empire↔Nation; other = different but unmarked.
function rpg.GetCombatantRelation(viewerC, targetC, enc)
	if (!istable(viewerC) or !istable(targetC)) then
		return "other"
	end

	local a = viewerC.allegiance
	local b = targetC.allegiance

	if (isstring(a) and isstring(b) and a != "" and a == b) then
		return "ally"
	end

	if (rpg.combat.IsMarkedHostile(enc, a, b)) then
		return "hostile"
	end

	if (rpg.AreFactionsNaturallyHostile(viewerC.faction, targetC.faction)) then
		return "hostile"
	end

	return "other"
end

-- Alias used by some combat helpers; keep both paths valid.
rpg.combat.GetCombatantRelation = rpg.GetCombatantRelation

function rpg.combat.AreHostile(enc, a, b, opts)
	if (!a or !b or a == b) then
		return false
	end

	-- Same allegiance always allies, even Empire vs Nation bodies.
	if (rpg.combat.IsMarkedHostile(enc, a, b)) then
		return true
	end

	opts = opts or {}

	if (rpg.AreFactionsNaturallyHostile(opts.factionA, opts.factionB)) then
		return true
	end

	-- Default: different allegiances are hostile (L85 Crew vs Hostiles, etc.).
	local host = istable(enc) and enc.hostility or nil

	if (istable(host) and host[a]) then
		return host[a][b] == true
	end

	return a != b
end

function rpg.combat.InitiativeModifier(c)
	local bonus = tonumber(c and c.perception) or 0
	local ent = c and Entity(c.entIndex or 0)

	if (IsValid(ent) and ent:IsPlayer() and ent:GetCharacter() and rpg.GetFeatList) then
		for _, featId in ipairs(rpg.GetFeatList(ent:GetCharacter())) do
			local feat = rpg.feats and rpg.feats.list and rpg.feats.list[featId]

			if (feat and feat.initiativeBonus) then
				bonus = bonus + (tonumber(feat.initiativeBonus) or 0)
			end
		end
	end

	return bonus
end

function rpg.combat.AddCombatant(enc, ent, allegiance)
	if (!enc or !IsValid(ent)) then return nil end

	if ((rpg.IsCentDead and rpg.IsCentDead(ent)) or (rpg.IsCentCorpse and rpg.IsCentCorpse(ent))) then
		return nil
	end

	local c = rpg.combat.MakeCombatant(ent, allegiance)
	local isPlayer = ent:IsPlayer() and !c.isCent
	local enteredUnconscious = false

	if (isPlayer) then
		c.allowPassthrough = ent:GetNWBool("ixSf2eAllowPassthrough", false) == true
	end

	-- Players click to roll. CENTs roll when they enter so the order can start.
	if (isPlayer) then
		c.initiativePending = true
		c.initiativeRoll = 0
		c.initiative = 0
	else
		local roll = math.random(1, 20)
		c.initiativeRoll = roll
		c.initiative = roll + rpg.combat.InitiativeModifier(c)
		c.initiativePending = false
	end

	-- Already knocked out when pulled into the fight: red X, no initiative roll (defaults to 0).
	if (isPlayer and ent:GetNWBool("ixSf2eKnockedOut", false)) then
		local character = ent:GetCharacter()
		local dying = character
			and math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0))
			or 0

		c.downed = true
		c.dying = dying
		c.initiativePending = false
		c.initiativeRoll = 0
		c.initiative = 0
		enteredUnconscious = true

		if (character and rpg.DATA_UNCONSCIOUS_REMAIN) then
			c.unconsciousRemain = math.max(0,
				math.floor(tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0))
		end

		if (rpg.ApplyCondition) then
			rpg.ApplyCondition(c, "unconscious", true)

			if (rpg.ApplyProne) then
				rpg.ApplyProne(c)
			end

			if (dying > 0) then
				rpg.ApplyCondition(c, "dying", dying)
				rpg.ApplyCondition(c, "blinded", true)
			end
		end
	end

	-- OOC raised shield carries into the fight while its 60s window is open.
	if (SERVER and isPlayer and IsValid(ent)) then
		local oocShield = ent._sf2eShieldOoc

		if (istable(oocShield) and (oocShield.expiry or 0) > CurTime()) then
			c.conditions = c.conditions or {}
			c.conditions.raised_shield = true
			c.shieldBlockAvailable = true
			c.shieldHardness = tonumber(oocShield.hardness) or 5
			c.shieldAcBonus = tonumber(oocShield.acBonus) or 2
		end
	end

	enc.combatants[c.entIndex] = c

	if (SERVER and !c.initiativePending and !enteredUnconscious and rpg.combat.AnnounceInitiative) then
		rpg.combat.AnnounceInitiative(enc, c)
	end

	return c
end

--- Fighters still in the encounter must each have an initiative result.
--- Observers do not roll. A disconnected player is not waiting at the table.
function rpg.combat.AllInitiativeRolled(enc)
	if (!enc or !istable(enc.combatants)) then
		return false
	end

	local any = false

	for _, c in pairs(enc.combatants) do
		if (c and !c.left and !c.observer and !c.disconnected) then
			any = true

			if (c.initiativePending) then
				return false
			end
		end
	end

	return any
end

function rpg.combat.SortInitiative(enc)
	local order = {}

	for idx, c in pairs(enc.combatants) do
		if (!c.left and !c.observer and !c.initiativePending) then
			order[#order + 1] = idx
		end
	end

	table.sort(order, function(a, b)
		local ca, cb = enc.combatants[a], enc.combatants[b]

		if (ca.initiative != cb.initiative) then
			return ca.initiative > cb.initiative
		end

		-- Same count: whoever cut in with Delay goes first.
		local aSlot = tonumber(ca.delaySlot) or 0
		local bSlot = tonumber(cb.delaySlot) or 0

		if (aSlot != bSlot) then
			return aSlot > bSlot
		end

		-- Enemy wins initiative ties vs PCs.
		local aEnt, bEnt = Entity(ca.entIndex or 0), Entity(cb.entIndex or 0)
		local aPc = IsValid(aEnt) and aEnt:IsPlayer() and !ca.isCent
		local bPc = IsValid(bEnt) and bEnt:IsPlayer() and !cb.isCent

		if (aPc != bPc) then
			return !aPc
		end

		if (ca.perception != cb.perception) then
			return ca.perception > cb.perception
		end

		return a < b
	end)

	enc.order = order
	enc.turnIndex = 1
	enc.round = 1
end

--- Rebuild initiative order without resetting the round.
--- Returns true if the current actor changed (caller should StartTurn).
function rpg.combat.RefreshOrder(enc)
	if (!enc) then
		return false
	end

	local oldOrder = enc.order or {}
	local turnIndex = tonumber(enc.turnIndex) or 1
	local previous = oldOrder[turnIndex]
	local order = {}

	for idx, c in pairs(enc.combatants) do
		if (!c.left and !c.observer and !c.initiativePending) then
			order[#order + 1] = idx
		end
	end

	table.sort(order, function(a, b)
		local ca, cb = enc.combatants[a], enc.combatants[b]

		if (!ca or !cb) then
			return tostring(a) < tostring(b)
		end

		if (ca.initiative != cb.initiative) then
			return ca.initiative > cb.initiative
		end

		local aSlot = tonumber(ca.delaySlot) or 0
		local bSlot = tonumber(cb.delaySlot) or 0

		if (aSlot != bSlot) then
			return aSlot > bSlot
		end

		local aEnt, bEnt = Entity(ca.entIndex or 0), Entity(cb.entIndex or 0)
		local aPc = IsValid(aEnt) and aEnt:IsPlayer() and !ca.isCent
		local bPc = IsValid(bEnt) and bEnt:IsPlayer() and !cb.isCent

		if (aPc != bPc) then
			return !aPc
		end

		if (ca.perception != cb.perception) then
			return ca.perception > cb.perception
		end

		return a < b
	end)

	enc.order = order

	local function indexOf(list, value)
		for i, idx in ipairs(list) do
			if (idx == value) then
				return i
			end
		end
	end

	if (previous and indexOf(order, previous)) then
		enc.turnIndex = indexOf(order, previous)
		return false
	end

	-- Former current left the order: prefer the next survivor from the old order.
	if (previous and #oldOrder > 0) then
		for i = turnIndex + 1, #oldOrder do
			local at = indexOf(order, oldOrder[i])

			if (at) then
				enc.turnIndex = at
				return true
			end
		end

		for i = 1, turnIndex do
			local at = indexOf(order, oldOrder[i])

			if (at) then
				enc.turnIndex = at
				return true
			end
		end
	end

	enc.turnIndex = 1

	return #order > 0
end

--- Pull AC, max HP, temp HP, speed, and name from the live sheet.
--- The combat card otherwise keeps whatever those were when the fight started.
function rpg.combat.RefreshCombatantVitals(c)
	if (!istable(c)) then
		return
	end

	local ent = Entity(c.entIndex or 0)

	if (!IsValid(ent)) then
		return
	end

	if (ent:IsPlayer()) then
		local character = ent:GetCharacter()

		if (!character) then
			c.hp = ent:Health()
			return
		end

		c.name = character:GetName()
		c.maxHp = rpg.GetMaxHitPoints and rpg.GetMaxHitPoints(character) or c.maxHp
		c.speedFeet = rpg.GetSpeedFeet and rpg.GetSpeedFeet(character) or c.speedFeet
		c.perception = rpg.GetPerceptionModifier and rpg.GetPerceptionModifier(character) or c.perception
		c.tempHp = rpg.GetTempHp and rpg.GetTempHp(character) or 0
		c.allegiance = rpg.GetAllegiance and rpg.GetAllegiance(character) or c.allegiance
		c.ac = rpg.GetArmorClass and rpg.GetArmorClass(character, {combatant = c}) or c.ac

		if (SERVER) then
			local maxHp = math.max(1, math.floor(tonumber(c.maxHp) or 1))

			if (ent:GetMaxHealth() != maxHp) then
				ent:SetMaxHealth(maxHp)
			end

			if (ent:Health() > maxHp) then
				ent:SetHealth(maxHp)
			end
		end

		c.hp = ent:Health()

		return
	end

	if (c.isCent and ent.GetCombatSheet) then
		local sheet = ent:GetCombatSheet() or {}
		local bonus = rpg.GetAcModifierTotal and rpg.GetAcModifierTotal(nil, {combatant = c}) or 0

		c.name = sheet.name or c.name
		c.maxHp = tonumber(sheet.maxHp) or c.maxHp or ent:GetMaxHealth()
		c.ac = (tonumber(sheet.ac) or 10) + (tonumber(bonus) or 0)
		c.tempHp = math.max(0, math.floor(tonumber(c.tempHp or sheet.tempHp or 0) or 0))
		c.hp = ent:Health()
	end
end

--- SF2E cones are 90° quarter-circles (range = radius).
--- mode: true/"auto" = half range; "assault"/"spray" = one-third; false/"area" = full.
function rpg.combat.GetFireConeParams(weaponItem, mode)
	local rangeFeet = math.max(5, math.floor(tonumber(weaponItem and weaponItem.sfRange) or 30))

	if (mode == true or mode == "auto" or mode == "automatic") then
		return math.max(5, math.floor(rangeFeet * 0.5)), 90
	end

	if (mode == "assault" or mode == "spray") then
		return math.max(5, math.floor(rangeFeet / 3)), 90
	end

	return rangeFeet, 90
end

--- Horizontal quarter-circle test (SF2E grid cone in 3D). Pitch is ignored.
function rpg.combat.IsPointInCone(origin, forward, point, rangeUnits, coneDeg)
	if (!isvector(origin) or !isvector(forward) or !isvector(point)) then
		return false
	end

	local delta = Vector(point.x - origin.x, point.y - origin.y, 0)
	local dist = delta:Length()

	if (dist > (tonumber(rangeUnits) or 0) or dist < 1) then
		return false
	end

	local dir = Vector(forward.x, forward.y, 0)

	if (dir:LengthSqr() < 0.0001) then
		return false
	end

	dir:Normalize()
	delta:Normalize()

	local cosLimit = math.cos(math.rad((tonumber(coneDeg) or 90) * 0.5))

	return delta:Dot(dir) >= cosLimit
end

function rpg.combat.Current(enc)
	if (!enc or enc.started != true) then
		return nil
	end

	local idx = enc.order and enc.order[enc.turnIndex]
	return idx and enc.combatants[idx] or nil
end

--- True once Start Combat has locked initiative and opened the first turn.
function rpg.combat.HasStarted(enc)
	return istable(enc) and enc.started == true
end

function rpg.combat.StartTurn(enc)
	local c = rpg.combat.Current(enc)
	if (!c) then return end

	c.conditions = c.conditions or {}

	if (rpg.TickTurnStartConditions) then
		rpg.TickTurnStartConditions(c)
	end

	c.actions = rpg.GetTurnActions and rpg.GetTurnActions(c) or 3
	c.reaction = true
	c.reactionsRemaining = math.max(1, tonumber(c.extraReactions) or 0) + 1
	c.map = 0
	c.struckWeapons = {} -- unwieldy: one Strike per weapon per turn
	c.sweepTargets = {} -- sweep: prior targets this turn
	c.forcefulStrikes = {} -- forceful: Strike count per weapon this turn
	c.backswingReady = {} -- backswing: miss → +1 next attack
	c.usedFlourish = nil -- one flourish action per turn
	c.aimBonus = nil
	c.aimCoverStep = nil
	-- Movement requires spending an action on Stride (or Step) first.
	c.speedRemaining = 0
	c.combatAnchor = nil

	local turnEnt = Entity(c.entIndex)

	if (IsValid(turnEnt) and turnEnt:IsPlayer() and rpg.combat.SyncSpeedRemainingNW) then
		rpg.combat.SyncSpeedRemainingNW(turnEnt, 0)
	end

	if (rpg.RefreshFlankingOffGuard) then
		rpg.RefreshFlankingOffGuard(enc)
	end

	c.deathSaveRolled = nil

	local ent = Entity(c.entIndex)

	if (IsValid(ent) and ent:IsPlayer() and ent:GetCharacter() and rpg.GetArmorClass) then
		c.ac = rpg.GetArmorClass(ent:GetCharacter())
	end
end

function rpg.combat.HostileSidesAlive(enc)
	local sides = {}

	for _, c in pairs(enc.combatants) do
		if (!c.left and !c.downed and !c.observer and (IsValid(Entity(c.entIndex)) or c.disconnected)) then
			sides[c.allegiance] = true
		end
	end

	local list = {}

	for side in pairs(sides) do
		list[#list + 1] = side
	end

	return list
end

--- True when a fighter cannot act: dying, unconscious, or dead.
function rpg.combat.IsCombatantDownedOrDead(c)
	if (!istable(c) or c.left == true) then
		return true
	end

	if (c.downed == true) then
		return true
	end

	local ent = Entity(c.entIndex or 0)

	if (IsValid(ent) and ent:IsPlayer()) then
		if (ent:GetNWBool("ixSf2eDeathChoice", false) or ent:GetNWBool("ixSf2eKnockedOut", false)) then
			return true
		end
	end

	return false
end

--- present = still in the fight (includes downed). standing = able to act.
function rpg.combat.CountFighters(enc)
	local present, standing = 0, 0

	if (!enc or !istable(enc.combatants)) then
		return present, standing
	end

	for _, c in pairs(enc.combatants) do
		if (c and c.left != true and c.observer != true) then
			present = present + 1

			if (!rpg.combat.IsCombatantDownedOrDead(c)) then
				standing = standing + 1
			end
		end
	end

	return present, standing
end

--- Combat stays up through same-allegiance fights and a lone GM observer.
--- A fight with only CENTs left (no players / GMs) ends — otherwise Leave Combat
--- in a 1v1 vs CENT would trap the unit in a zombie encounter.
--- Also ends when only one fighter remains, or when nobody is left standing
--- (everyone else is dying, unconscious, or dead).
function rpg.combat.ShouldEnd(enc)
	if (!enc or !istable(enc.combatants)) then
		return true
	end

	local hasPlayerOrGm = false

	for _, c in pairs(enc.combatants) do
		if (c and c.left != true) then
			local ent = Entity(c.entIndex or 0)
			local isPlayer = (IsValid(ent) and ent:IsPlayer()) or (c.characterId != nil and c.isCent != true)

			-- Active player fighters, disconnected PCs still counted in the roster,
			-- or combat GMs keep the encounter alive. CENTs alone do not.
			if (c.observer == true or isPlayer or c.disconnected == true) then
				hasPlayerOrGm = true
				break
			end
		end
	end

	if (!hasPlayerOrGm) then
		return true
	end

	local present, standing = rpg.combat.CountFighters(enc)

	-- Someone left and only one body remains — even if that body is dying/dead.
	if (present <= 1) then
		return true
	end

	-- Nobody standing: only dying / unconscious / dead remain.
	if (standing <= 0) then
		return true
	end

	return false
end

function rpg.combat.SpendAction(c, cost, generatesMap)
	cost = math.max(0, math.floor(tonumber(cost) or 1))
	if ((c.actions or 0) < cost) then return false end
	c.actions = c.actions - cost
	if (generatesMap) then
		c.map = math.min(2, (c.map or 0) + 1)
	end

	-- A Stride or Step ends when you take another action. Leftover movement is lost.
	c.speedRemaining = 0
	c.movePreview = nil
	c.movePreviewKind = nil
	c.movePreviewLocked = nil
	c.movePreviewStart = nil
	c.movePreviewLockPos = nil
	c.movePreviewBudget = nil
	c.movePreviewSpeedAtLock = nil
	c.strideProvokes = false

	if (SERVER and rpg.combat.SyncSpeedRemainingNW) then
		local ent = Entity(c.entIndex or 0)

		if (IsValid(ent) and ent:IsPlayer()) then
			rpg.combat.SyncSpeedRemainingNW(ent, 0)
			ent:SetNWBool("ixSf2eMovePreview", false)
		end
	end

	return true
end

function rpg.combat.MapPenalty(c, weaponItem)
	local map = tonumber(c and c.map) or 0
	if (map <= 0) then return 0 end

	local agile = false

	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "agile")) then
		agile = true
	elseif (istable(weaponItem) and istable(weaponItem.sfTraits)) then
		for _, token in ipairs(weaponItem.sfTraits) do
			if (rpg.NormalizeItemTraitId and rpg.NormalizeItemTraitId(token) == "agile") then
				agile = true
				break
			end
		end
	end

	if (agile) then
		if (map == 1) then return -4 end
		return -8
	end

	if (map == 1) then return -5 end
	return -10
end

--- Weapon used for MAP display: empty hands / synthetic fists resolve to ancestry unarmed (Agile for Gestalt).
function rpg.combat.GetMapDisplayWeapon(ply, character)
	ply = IsValid(ply) and ply or (CLIENT and LocalPlayer()) or nil
	character = character or (IsValid(ply) and ply:GetCharacter()) or nil

	local weaponItem = IsValid(ply) and rpg.GetEquippedWeaponItem and rpg.GetEquippedWeaponItem(ply) or nil

	if (rpg.IsUnarmedWeaponItem and rpg.IsUnarmedWeaponItem(weaponItem)) then
		weaponItem = nil
	end

	if (!istable(weaponItem) and rpg.GetUnarmedWeaponItem) then
		weaponItem = rpg.GetUnarmedWeaponItem(character)
	end

	return weaponItem
end
