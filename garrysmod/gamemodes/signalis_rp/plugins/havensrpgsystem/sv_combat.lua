if (!SERVER) then return end

util.AddNetworkString("ixSf2eCombatSync")
util.AddNetworkString("ixSf2eCombatAction")
util.AddNetworkString("ixSf2eCombatEndTurn")
util.AddNetworkString("ixSf2eCombatCamera")
util.AddNetworkString("ixSf2eCombatSetObserver")
util.AddNetworkString("ixSf2eCombatRequestEnd")
util.AddNetworkString("ixSf2eCombatEndVote")
util.AddNetworkString("ixSf2eCombatEndQuery")
util.AddNetworkString("ixSf2eCombatRequestLeave")
util.AddNetworkString("ixSf2eCombatLeaveVote")
util.AddNetworkString("ixSf2eCombatLeaveQuery")
util.AddNetworkString("ixSf2eCombatIndex")
util.AddNetworkString("ixSf2eCombatIndexRequest")
util.AddNetworkString("ixSf2eCombatJoinAsGm")
util.AddNetworkString("ixSf2eHotbarSync")
util.AddNetworkString("ixSf2eHotbarSave")
util.AddNetworkString("ixSf2eOocAction")
util.AddNetworkString("ixSf2eCombatSetXp")
util.AddNetworkString("ixSf2eCombatInitiative")
util.AddNetworkString("ixSf2eCombatConfirmStart")
util.AddNetworkString("ixSf2eAooOffer")
util.AddNetworkString("ixSf2eAooAnswer")
util.AddNetworkString("ixSf2eAooHold")
util.AddNetworkString("ixSf2eCombatMoveConfirm")
util.AddNetworkString("ixSf2eCombatMoveCancel")
util.AddNetworkString("ixSf2eEngageTarget")
util.AddNetworkString("ixSf2eCombatAutoPossessCents")
util.AddNetworkString("ixSf2ePartyCombatToggle")
util.AddNetworkString("ixSf2ePassthroughIntent")
util.AddNetworkString("ixSf2eGmAoeEffect")
util.AddNetworkString("ixSf2eRepositionPlace")

local rpg = ix.haven.rpg

-- Forward-declared: GM AOE and other early net handlers call into damage after load.
local applyDamageToTarget

net.Receive("ixSf2ePassthroughIntent", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local allow = net.ReadBool() == true
	client:SetNWBool("ixSf2eAllowPassthrough", allow)

	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))
	local c = enc and enc.combatants and enc.combatants[client:EntIndex()]

	if (c) then
		c.allowPassthrough = allow

		if (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	end
end)

net.Receive("ixSf2ePartyCombatToggle", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character or !rpg.DATA_PARTY_COMBAT) then
		return
	end

	local enabled = net.ReadBool() == true

	character:SetData(rpg.DATA_PARTY_COMBAT, enabled)
end)

-- Client sends the Reposition destination only after a successful Athletics check.
-- Payload: bool confirm, then Vector when confirm is true. false clears the pending offer.
net.Receive("ixSf2eRepositionPlace", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local confirm = net.ReadBool() == true
	local dest = confirm and net.ReadVector() or nil
	local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and possessIdx > 0 and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
	end

	if (!enc) then
		return
	end

	local cur = rpg.combat.Current(enc)
	local actingAsCent = possessIdx > 0 and cur and cur.entIndex == possessIdx and client:IsAdmin()

	if (!cur or (cur.entIndex != client:EntIndex() and !actingAsCent)) then
		return
	end

	local pending = cur._repositionPending

	if (!istable(pending)) then
		return
	end

	cur._repositionPending = nil

	if (!confirm) then
		return
	end

	local target = Entity(tonumber(pending.targetIdx) or 0)
	local actorEnt = Entity(cur.entIndex or 0)

	if (!IsValid(target) or !isvector(dest)) then
		return
	end

	local maxFeet = math.max(5, math.floor(tonumber(pending.maxFeet) or 5))
	local reachFeet = math.max(5, math.floor(tonumber(pending.reachFeet) or 5))
	dest = Vector(dest.x, dest.y, target:GetPos().z)

	local fromTarget = dest - target:GetPos()
	fromTarget.z = 0
	local maxUnits = rpg.FeetToUnits(maxFeet)

	if (fromTarget:Length() > maxUnits and fromTarget:Length() > 0) then
		fromTarget:Normalize()
		dest = target:GetPos() + fromTarget * maxUnits
	end

	if (IsValid(actorEnt)) then
		local fromActor = dest - actorEnt:GetPos()
		fromActor.z = 0
		local reachUnits = rpg.FeetToUnits(reachFeet) + 48

		if (fromActor:Length() > reachUnits and fromActor:Length() > 0) then
			fromActor:Normalize()
			dest = actorEnt:GetPos() + fromActor * reachUnits
			dest.z = target:GetPos().z
		end
	end

	dest.z = target:GetPos().z
	target:SetPos(dest)

	if (rpg.combat.Sync) then
		rpg.combat.Sync(enc)
	end
end)

function rpg.combat.BuildIndexRows()
	local rows = {}

	for id, enc in pairs(rpg.combat.encounters or {}) do
		if (enc and enc.status != rpg.COMBAT_STATUS.ENDED) then
			local players, cents = 0, 0

			for _, c in pairs(enc.combatants or {}) do
				if (c and c.left != true) then
					if (c.isCent) then
						cents = cents + 1
					else
						players = players + 1
					end
				end
			end

			rows[#rows + 1] = {
				id = tonumber(enc.id) or tonumber(id) or 0,
				round = tonumber(enc.round) or 1,
				players = players,
				cents = cents,
				paused = enc.paused == true
			}
		end
	end

	table.sort(rows, function(a, b)
		return (a.id or 0) < (b.id or 0)
	end)

	return rows
end

function rpg.combat.SendIndex(client)
	if (IsValid(client) and !client:IsAdmin()) then
		return
	end

	local rows = rpg.combat.BuildIndexRows()

	local function sendTo(ply)
		if (!IsValid(ply) or !ply:IsAdmin()) then
			return
		end

		net.Start("ixSf2eCombatIndex")
			net.WriteUInt(#rows, 8)

			for _, row in ipairs(rows) do
				net.WriteUInt(row.id or 0, 16)
				net.WriteUInt(math.Clamp(row.round or 1, 0, 65535), 16)
				net.WriteUInt(math.Clamp(row.players or 0, 0, 255), 8)
				net.WriteUInt(math.Clamp(row.cents or 0, 0, 255), 8)
				net.WriteBool(row.paused == true)
			end
		net.Send(ply)
	end

	if (IsValid(client)) then
		sendTo(client)
		return
	end

	for _, ply in ipairs(player.GetAll()) do
		sendTo(ply)
	end
end

local function syncEncounter(enc, opts)
	if (!enc) then return end

	opts = opts or {}
	local payload = {
		id = enc.id,
		status = enc.status or rpg.COMBAT_STATUS.ACTIVE,
		started = enc.started == true,
		round = enc.round,
		turnIndex = enc.turnIndex,
		order = enc.order,
		paused = enc.paused,
		awardXp = enc.awardXp,
		xpRank = enc.xpRank,
		xpAmount = enc.xpAmount,
		autoPossessGm = tonumber(enc.autoPossessGm) or 0,
		combatants = {}
	}
	for idx, c in pairs(enc.combatants) do
		local ent = Entity(idx)

		if (rpg.combat.RefreshCombatantVitals) then
			rpg.combat.RefreshCombatantVitals(c)
		end

		if (IsValid(ent) and ent:IsPlayer() and rpg.combat.SyncSpeedRemainingNW) then
			rpg.combat.SyncSpeedRemainingNW(ent, c.speedRemaining or 0)
		end

		local dyingValue = 0
		local woundedValue = 0
		local character = IsValid(ent) and ent:IsPlayer() and ent:GetCharacter() or nil

		if (character) then
			-- Character data is the live value. c.dying is only a leftover from the
			-- last drop and must not put the Death Save button back after a stabilize.
			dyingValue = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0))
			woundedValue = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_WOUNDED, 0)) or 0))
			c.unconsciousRemain = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0))

			if (rpg.SyncConditionsToCharacter) then
				rpg.SyncConditionsToCharacter(ent)
			end

			-- Death choice already fired. A later strike must not resurrect the dying track.
			if (IsValid(ent) and ent:GetNWBool("ixSf2eDeathChoice", false)) then
				dyingValue = 0
				c.left = true
				c.downed = true
			elseif (IsValid(ent) and ent:GetNWBool("ixSf2eKnockedOut", false)) then
				-- Keep the red X if they joined (or stayed) while unconscious / dying.
				c.downed = true
			elseif (dyingValue > 0 or (c.unconsciousRemain or 0) > 0) then
				c.downed = true
			end

			c.dying = dyingValue
		else
			dyingValue = math.max(0, math.floor(tonumber(c.dying) or 0))
		end

		local row = {
			entIndex = c.entIndex,
			name = c.name,
			allegiance = c.allegiance,
			faction = c.faction,
			initiative = c.initiative,
			initiativePending = c.initiativePending == true,
			disconnected = c.disconnected == true,
			actions = c.actions,
			reaction = c.reaction,
			map = c.map,
			speedRemaining = c.speedRemaining,
			speedFeet = c.speedFeet,
			speedGen = IsValid(ent) and ent:IsPlayer() and ent:GetNW2Int("ixSf2eSpeedGen", 0) or 0,
			aooHold = c.aooHold == true,
			movePreview = c.movePreview == true,
			movePreviewKind = c.movePreviewKind,
			movePreviewLocked = c.movePreviewLocked == true,
			movePreviewStart = c.movePreviewStart,
			movePreviewLockPos = c.movePreviewLockPos,
			movePreviewBudget = c.movePreviewBudget,
			movePreviewSpeedAtLock = c.movePreviewSpeedAtLock,
			strideProvokes = c.strideProvokes == true,
			allowPassthrough = c.allowPassthrough == true
				or (IsValid(ent) and ent:IsPlayer() and ent:GetNWBool("ixSf2eAllowPassthrough", false)),
			hp = c.hp or (IsValid(ent) and ent:Health()) or 0,
			maxHp = c.maxHp,
			tempHp = math.max(0, math.floor(tonumber(c.tempHp or 0) or 0)),
			ac = c.ac,
			downed = c.downed == true,
			dying = dyingValue,
			wounded = woundedValue,
			unconsciousRemain = math.max(0, math.floor(tonumber(c.unconsciousRemain) or 0)),
			delaying = c.delaying == true,
			left = c.left,
			observer = c.observer == true,
			isCent = c.isCent,
			conditions = c.conditions,
			tookCoverThisCombat = c.tookCoverThisCombat == true,
			coverClaimed = c.coverClaimed or "none",
			readyAction = c.readyAction,
			sustained = c.sustained,
			uneaseUsed = c.uneaseUsed == true
		}

		if (c.isCent and IsValid(ent) and ent.GetUnrecognizedName) then
			row.unrecognizedName = ent:GetUnrecognizedName()
			row.persistId = ent:GetPersistID()
			row.knownPublicly = ent:GetKnownPublicly() == true
		end

		payload.combatants[idx] = row
	end

	-- Combatants plus any admin watching. Deduped so nobody receives it twice.
	local seen, receivers = {}, {}

	local function addReceiver(ent)
		if (IsValid(ent) and ent:IsPlayer() and !seen[ent]) then
			seen[ent] = true
			receivers[#receivers + 1] = ent
		end
	end

	for idx in pairs(enc.combatants) do
		addReceiver(Entity(idx))
	end

	for _, ply in ipairs(player.GetAll()) do
		if (ply:IsAdmin()) then
			addReceiver(ply)
		end
	end

	if (#receivers == 0) then
		return
	end

	net.Start("ixSf2eCombatSync")
	net.WriteTable(payload)
	net.Send(receivers)

	-- Keep admin tool panels current (skip during multi-target bursts — those call Sync a lot).
	if (!opts or opts.skipIndex != true) then
		if (rpg.combat.SendIndex) then
			rpg.combat.SendIndex()
		end
	end
end

--- opts.skipIndex = true skips the admin index broadcast (use during Area/Auto-Fire cascades).
function rpg.combat.Sync(enc, opts)
	syncEncounter(enc, opts)
end

local function combatMsgName(subject, viewer)
	return rpg.combat.GetDisplayName(subject, viewer)
end

local function combatScreamRange()
	local chatRange = tonumber(ix.config.Get("chatRange", 280)) or 280
	local mult = tonumber(ix.config.Get("chatRangeMultScream", 4)) or 4

	return math.max(1, chatRange * mult)
end

local function scrubCombatText(msg)
	if (rpg.ScrubUiText) then
		return rpg.ScrubUiText(msg)
	end

	if (!isstring(msg)) then
		return msg
	end

	msg = string.gsub(msg, "—", "; ")
	msg = string.gsub(msg, "–", "-")

	return msg
end

--- Combat narrative reaches: people in this encounter + anyone within scream distance of a combatant.
local function combatListeners(enc)
	local list, seen = {}, {}

	local function add(ply)
		if (IsValid(ply) and ply:IsPlayer() and !seen[ply]) then
			seen[ply] = true
			list[#list + 1] = ply
		end
	end

	local combatantEnts = {}

	for idx, row in pairs(enc and enc.combatants or {}) do
		if (row and row.left != true) then
			local ent = Entity(idx)

			add(ent)

			if (IsValid(ent)) then
				combatantEnts[#combatantEnts + 1] = ent
			end
		end
	end

	local range = combatScreamRange()
	local rangeSqr = range * range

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

	return list
end

--- Broadcast combat narrative into havenrpgroll chat (same channel as checks/rolls).
--- `textOrFn` may be a string, or a function(viewer) -> string so CENT names resolve per listener.
function rpg.combat.BroadcastMsg(enc, textOrFn)
	if (!enc) then
		return
	end

	local listeners = combatListeners(enc)

	if (#listeners == 0) then
		return
	end

	local speaker = listeners[1]

	if (isfunction(textOrFn)) then
		local byText = {}

		for _, viewer in ipairs(listeners) do
			local msg = scrubCombatText(textOrFn(viewer))

			if (isstring(msg) and msg != "") then
				local group = byText[msg]

				if (!group) then
					group = {}
					byText[msg] = group
				end

				group[#group + 1] = viewer
			end
		end

		for msg, group in pairs(byText) do
			ix.chat.Send(speaker, "havenrpgroll", msg, false, group, {mode = "notice"})
		end

		return
	end

	if (isstring(textOrFn) and textOrFn != "") then
		ix.chat.Send(speaker, "havenrpgroll", scrubCombatText(textOrFn), false, listeners, {mode = "notice"})
	end
end

function rpg.combat.AnnounceInitiative(enc, c)
	if (!enc or !c) then
		return
	end

	local roll = math.floor(tonumber(c.initiativeRoll or 0) or 0)
	local total = math.floor(tonumber(c.initiative or 0) or 0)
	local mod = total - roll
	local ent = Entity(c.entIndex or 0)

	if (IsValid(ent) and ent:IsPlayer()) then
		ix.chat.Send(ent, "havenrpgroll", tostring(total), false, combatListeners(enc), {
			mode = "additive",
			roll = roll,
			stat = mod,
			total = total,
			sides = 20,
			traitLabel = "Initiative"
		})

		return
	end

	rpg.combat.BroadcastMsg(enc, function(viewer)
		return string.format("%s initiative: d20 %d + %d = %d.", combatMsgName(c, viewer), roll, mod, total)
	end)
end

--- Initiative rolls only refresh the preview order. Turns wait for ConfirmStart.
local function refreshInitiativeOrder(enc)
	rpg.combat.RefreshOrder(enc)

	if (enc.started != true) then
		enc.turnStarted = nil
	end

	syncEncounter(enc)
end

function rpg.combat.CommitInitiativeRoll(enc, c, speaker)
	if (!enc or !c) then
		return false
	end

	local roll = math.random(1, 20)

	c.initiativeRoll = roll
	c.initiative = roll + rpg.combat.InitiativeModifier(c)
	c.initiativePending = false
	rpg.combat.AnnounceInitiative(enc, c, speaker)
	refreshInitiativeOrder(enc)

	return true
end

function rpg.combat.SetInitiativeTotal(enc, c, value)
	if (!enc or !c) then
		return false
	end

	value = math.Clamp(math.floor(tonumber(value) or 0), -40, 99)

	c.initiative = value
	c.initiativeRoll = value
	c.initiativePending = false

	rpg.combat.BroadcastMsg(enc, function(viewer)
		return string.format("%s initiative set to %d.", combatMsgName(c, viewer), value)
	end)

	refreshInitiativeOrder(enc)

	return true
end

--- Raise (or lower) guns/fists for every active fighter in the encounter.
-- Observers are skipped. Players may lower again afterward via Helix raise; CENTs via R.
function rpg.combat.SetCombatantWeaponStance(enc, raised)
	if (!enc) then
		return
	end

	raised = raised == true

	for idx, combatant in pairs(enc.combatants or {}) do
		if (!combatant or combatant.left or combatant.observer == true) then
			continue
		end

		local ent = Entity(tonumber(idx) or 0)

		if (!IsValid(ent)) then
			continue
		end

		if (ent:IsPlayer()) then
			local weapon = ent:GetActiveWeapon()

			if (!IsValid(weapon)) then
				continue
			end

			if (weapon.IsAlwaysRaised or (ALWAYS_RAISED and ALWAYS_RAISED[weapon:GetClass()])) then
				if (ent.SetWepRaised) then
					ent:SetWepRaised(true, weapon)
				end

				continue
			end

			if (weapon.IsAlwaysLowered or weapon.NeverRaised) then
				continue
			end

			if (ent.SetWepRaised) then
				if (raised) then
					if (!ent:IsWepRaised()) then
						ent:SetWepRaised(true, weapon)

						if (weapon.OnRaised) then
							weapon:OnRaised()
						end
					end
				elseif (ent:IsWepRaised()) then
					ent:SetWepRaised(false, weapon)

					if (weapon.OnLowered) then
						weapon:OnLowered()
					end
				end
			end
		elseif (rpg.IsCentEntity and rpg.IsCentEntity(ent) and rpg.SetCentWepRaised) then
			rpg.SetCentWepRaised(ent, raised)
		end
	end
end

function rpg.combat.Begin(participants, opts)
	local enc = rpg.combat.CreateEncounter(opts)
	for _, entry in ipairs(participants or {}) do
		local ent = entry.ent or entry
		local alleg = entry.allegiance
		if (IsValid(ent)) then
			rpg.combat.AddCombatant(enc, ent, alleg)
			if (ent:IsPlayer()) then
				ent:SetNWBool("ixSf2eInCombat", true)
				ent:SetNWInt("ixSf2eCombatId", enc.id)

				local character = ent:GetCharacter()

				if (character) then
					character:SetData("sf2e_combat_id", enc.id)
				end
			elseif (ent.SetCombatId) then
				ent:SetCombatId(enc.id)
			end
		end
	end
	-- Preview order only. ConfirmStart opens the first turn after rolls settle.
	rpg.combat.SortInitiative(enc)
	enc.started = false
	enc.turnStarted = nil
	-- Guns/fists up when combat forms; fighters can still lower afterward.
	rpg.combat.SetCombatantWeaponStance(enc, true)
	syncEncounter(enc)
	rpg.combat.BroadcastMsg(enc, "Combat formed. Roll initiative, then Start Combat.")
	return enc
end

--- Mark a player as a combat observer (HUD + sync, no turn order) or restore them as a fighter.
function rpg.combat.SetObserver(enc, ply, wantObserver)
	if (!enc or !IsValid(ply) or !ply:IsPlayer()) then
		return false, "bad target"
	end

	wantObserver = wantObserver != false
	local idx = ply:EntIndex()
	local c = enc.combatants[idx]

	if (!c or c.left) then
		local alleg = ply:GetCharacter() and rpg.GetAllegiance(ply:GetCharacter()) or rpg.DEFAULT_ALLEGIANCE_PLAYER
		c = rpg.combat.AddCombatant(enc, ply, alleg)

		if (!c) then
			return false, "could not add"
		end
	end

	local wasCurrent = rpg.combat.Current(enc) and rpg.combat.Current(enc).entIndex == idx

	c.left = false
	c.disconnected = false
	c.observer = wantObserver == true

	local knocked = ply:GetNWBool("ixSf2eKnockedOut", false) or c.downed == true

	if (wantObserver and knocked) then
		if (!c.dyingAnchor) then
			c.dyingAnchor = ply:GetPos()
			c.dyingAnchorAng = ply:EyeAngles()
		end

		ply:SetNWBool("ixSf2eGmDyingMove", true)

		if (rpg.ClearDyingPose) then
			rpg.ClearDyingPose(ply)
		end
	elseif (!wantObserver) then
		ply:SetNWBool("ixSf2eGmDyingMove", false)

		if (c.dyingAnchor and knocked) then
			ply:SetPos(c.dyingAnchor)
			ply:SetLocalVelocity(vector_origin)
			ply:SetVelocity(vector_origin)

			if (c.dyingAnchorAng) then
				ply:SetEyeAngles(Angle(0, c.dyingAnchorAng.y or 0, 0))
			end

			if (rpg.PoseDying) then
				rpg.PoseDying(ply)
			end
		end

		c.dyingAnchor = nil
		c.dyingAnchorAng = nil
	end

	ply:SetNWBool("ixSf2eInCombat", true)
	ply:SetNWInt("ixSf2eCombatId", enc.id)

	local character = ply:GetCharacter()

	if (character) then
		character:SetData("sf2e_combat_id", enc.id)
	end

	local actorChanged = rpg.combat.RefreshOrder(enc)

	if (rpg.combat.ShouldEnd(enc)) then
		rpg.combat.AwardAndEnd(enc)
		return true
	end

	-- Prep phase: never open a turn from GM toggles. Live fights only.
	if (enc.started == true) then
		if (wantObserver and (wasCurrent or actorChanged)) then
			if (#(enc.order or {}) > 0) then
				rpg.combat.ActivateTurn(enc)
			else
				enc.turnStarted = nil
				syncEncounter(enc)
			end

			return true
		elseif (!wantObserver) then
			local cur = rpg.combat.Current(enc)

			if (cur and cur.entIndex == idx) then
				rpg.combat.ActivateTurn(enc)

				return true
			end
		end
	else
		enc.turnStarted = nil
	end

	syncEncounter(enc)

	return true
end

local function listCombatGms(enc)
	local gms = {}

	for idx, c in pairs(enc.combatants or {}) do
		if (c and !c.left and c.observer == true and !c.isCent) then
			local ent = Entity(idx)

			if (IsValid(ent) and ent:IsPlayer()) then
				gms[#gms + 1] = ent
			end
		end
	end

	return gms
end

--- Players who may vote on End/Leave Combat. Dying, unconscious, and dead do not count.
local function listCombatPlayers(enc)
	local players = {}

	for idx, c in pairs(enc.combatants or {}) do
		if (c and !c.left and !c.isCent and !c.observer) then
			local ent = Entity(idx)

			if (IsValid(ent) and ent:IsPlayer()
				and !(rpg.combat.IsCombatantDownedOrDead and rpg.combat.IsCombatantDownedOrDead(c))) then
				players[#players + 1] = ent
			end
		end
	end

	return players
end

local function otherCombatVoters(voters, requester)
	local others = {}

	for _, ply in ipairs(voters or {}) do
		if (IsValid(ply) and ply != requester) then
			others[#others + 1] = ply
		end
	end

	return others
end

local function clearEndVote(enc)
	if (enc) then
		enc.endVote = nil
	end
end

local function clearLeaveVote(enc)
	if (enc) then
		enc.leaveVote = nil
	end
end

local function finalizePlayerLeave(enc, ply)
	if (!enc or !IsValid(ply)) then
		return
	end

	local idx = ply:EntIndex()
	local current = rpg.combat.Current and rpg.combat.Current(enc)
	local wasCurrent = current and current.entIndex == idx

	rpg.combat.RemoveCombatant(enc, ply, true)

	local actorChanged = false

	if (rpg.combat.RefreshOrder) then
		actorChanged = rpg.combat.RefreshOrder(enc) == true
	end

	if (rpg.combat.ShouldEnd(enc)) then
		rpg.combat.AwardAndEnd(enc)
		return
	end

	if (enc.started == true and (wasCurrent or actorChanged) and rpg.combat.ActivateTurn) then
		rpg.combat.ActivateTurn(enc)
	else
		syncEncounter(enc)
	end
end

-- Forward declare: beginEndVote calls this before the body is assigned.
local tallyEndVote
local tallyLeaveVote

local function beginEndVote(enc, requester, mode, voters)
	if (!enc or !IsValid(requester) or !istable(voters) or #voters == 0) then
		return false
	end

	local needed = {}
	local voteMap = {}

	for _, ply in ipairs(voters) do
		if (IsValid(ply) and ply:IsPlayer()) then
			needed[#needed + 1] = ply:EntIndex()
			voteMap[ply:EntIndex()] = nil
		end
	end

	if (#needed == 0) then
		return false
	end

	enc.endVote = {
		requester = requester:EntIndex(),
		requesterName = requester:Name() or "Someone",
		mode = mode,
		needed = needed,
		votes = voteMap,
		expires = CurTime() + 45
	}

	-- Requester already wants to end; count their Yes without prompting them.
	enc.endVote.votes[requester:EntIndex()] = true

	local prompt

	if (mode == "gm") then
		prompt = string.format("%s is attempting to end combat. Allow?", enc.endVote.requesterName)
	else
		prompt = string.format(
			"%s is attempting to end combat, and no GM is present; to succeed, all players must vote 'Yes' to end combat.",
			enc.endVote.requesterName
		)
	end

	for _, ply in ipairs(voters) do
		if (IsValid(ply) and ply != requester) then
			net.Start("ixSf2eCombatEndQuery")
				net.WriteUInt(enc.id or 0, 16)
				net.WriteString(prompt)
				net.WriteString(mode or "all")
			net.Send(ply)
		end
	end

	rpg.combat.BroadcastMsg(enc, enc.endVote.requesterName .. " requested to end combat.")
	tallyEndVote(enc)

	return true
end

tallyEndVote = function(enc)
	local vote = enc and enc.endVote

	if (!vote) then
		return
	end

	if (CurTime() > (tonumber(vote.expires) or 0)) then
		clearEndVote(enc)
		rpg.combat.BroadcastMsg(enc, "End-combat vote expired.")
		return
	end

	if (vote.mode == "gm") then
		for _, idx in ipairs(vote.needed or {}) do
			if (vote.votes[idx] == true) then
				clearEndVote(enc)
				rpg.combat.AwardAndEnd(enc)
				return
			end
		end

		-- All GMs voted no?
		local anyPending = false
		local anyYes = false

		for _, idx in ipairs(vote.needed or {}) do
			local v = vote.votes[idx]

			if (v == nil) then
				anyPending = true
			elseif (v == true) then
				anyYes = true
			end
		end

		if (!anyPending and !anyYes) then
			clearEndVote(enc)
			rpg.combat.BroadcastMsg(enc, "GMs denied ending combat.")
		end

		return
	end

	-- Unanimous player vote.
	for _, idx in ipairs(vote.needed or {}) do
		local v = vote.votes[idx]

		if (v == nil) then
			return
		end

		if (v != true) then
			clearEndVote(enc)
			rpg.combat.BroadcastMsg(enc, "End-combat vote failed.")
			return
		end
	end

	clearEndVote(enc)
	rpg.combat.AwardAndEnd(enc)
end

local LEAVE_VOTE_PROMPT_ALL = "%s is requesting permission to leave combat. This is often acceptable if they have not done anything in several turns, broke line of sight more than one round or two ago, and other situations you may deem fit to approve. All players must agree in order to proceed; just like the End Combat vote, only staff can tell what you voted for. Do not use this prompt to minge or trap players OOC, even as a joke; you may be banned for this."

local function beginLeaveVote(enc, requester, mode, voters)
	if (!enc or !IsValid(requester) or !istable(voters) or #voters == 0) then
		return false
	end

	local needed = {}
	local voteMap = {}

	for _, ply in ipairs(voters) do
		if (IsValid(ply) and ply:IsPlayer()) then
			needed[#needed + 1] = ply:EntIndex()
			voteMap[ply:EntIndex()] = nil
		end
	end

	if (#needed == 0) then
		return false
	end

	enc.leaveVote = {
		requester = requester:EntIndex(),
		requesterName = requester:Name() or "Someone",
		mode = mode,
		needed = needed,
		votes = voteMap,
		expires = CurTime() + 45
	}

	-- Requester already wants to leave; count their Yes without prompting them.
	enc.leaveVote.votes[requester:EntIndex()] = true

	local prompt

	if (mode == "gm") then
		prompt = string.format("%s is requesting permission to leave combat. Allow?", enc.leaveVote.requesterName)
	else
		prompt = string.format(LEAVE_VOTE_PROMPT_ALL, enc.leaveVote.requesterName)
	end

	for _, ply in ipairs(voters) do
		if (IsValid(ply) and ply != requester) then
			net.Start("ixSf2eCombatLeaveQuery")
				net.WriteUInt(enc.id or 0, 16)
				net.WriteString(prompt)
				net.WriteString(mode or "all")
			net.Send(ply)
		end
	end

	rpg.combat.BroadcastMsg(enc, enc.leaveVote.requesterName .. " requested to leave combat.")
	tallyLeaveVote(enc)

	return true
end

tallyLeaveVote = function(enc)
	local vote = enc and enc.leaveVote

	if (!vote) then
		return
	end

	if (CurTime() > (tonumber(vote.expires) or 0)) then
		clearLeaveVote(enc)
		rpg.combat.BroadcastMsg(enc, "Leave-combat vote expired.")
		return
	end

	local requester = Entity(tonumber(vote.requester) or 0)

	if (vote.mode == "gm") then
		for _, idx in ipairs(vote.needed or {}) do
			if (vote.votes[idx] == true) then
				clearLeaveVote(enc)

				if (IsValid(requester)) then
					finalizePlayerLeave(enc, requester)
				end

				return
			end
		end

		local anyPending = false
		local anyYes = false

		for _, idx in ipairs(vote.needed or {}) do
			local v = vote.votes[idx]

			if (v == nil) then
				anyPending = true
			elseif (v == true) then
				anyYes = true
			end
		end

		if (!anyPending and !anyYes) then
			clearLeaveVote(enc)
			rpg.combat.BroadcastMsg(enc, "GMs denied leaving combat.")
		end

		return
	end

	-- Unanimous player vote.
	for _, idx in ipairs(vote.needed or {}) do
		local v = vote.votes[idx]

		if (v == nil) then
			return
		end

		if (v != true) then
			clearLeaveVote(enc)
			rpg.combat.BroadcastMsg(enc, "Leave-combat vote failed.")
			return
		end
	end

	clearLeaveVote(enc)

	if (IsValid(requester)) then
		finalizePlayerLeave(enc, requester)
	end
end

--- Lock initiative and open the first turn. GM observers own this when present.
function rpg.combat.ConfirmStart(enc, ply)
	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED) then
		return false, "invalid"
	end

	if (enc.started == true) then
		return false, "already started"
	end

	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false, "bad player"
	end

	local c = enc.combatants[ply:EntIndex()]
	local possessIdx = tonumber(ply:GetNWInt("ixSf2ePossessCent", 0)) or 0
	local centC = (possessIdx > 0) and enc.combatants[possessIdx] or nil

	-- Possessing a CENT in this fight: staff may only be present as observer.
	if ((!c or c.left) and centC and !centC.left) then
		if (rpg.combat.SetObserver) then
			rpg.combat.SetObserver(enc, ply, true)
			c = enc.combatants[ply:EntIndex()]
		end
	end

	if (!c or c.left) then
		return false, "not in combat"
	end

	local gms = listCombatGms(enc)

	-- GM present: observers start. Possessing staff forced to observer also qualifies.
	if (#gms > 0 and c.observer != true) then
		return false, "waiting for GM"
	end

	if (!rpg.combat.AllInitiativeRolled(enc)) then
		return false, "waiting for initiative"
	end

	rpg.combat.SortInitiative(enc)

	if (#(enc.order or {}) == 0) then
		return false, "nobody rolled"
	end

	enc.started = true

	-- Resync realtime wake timers so combat start does not dump a huge Think delta.
	for idx, combatant in pairs(enc.combatants or {}) do
		local ent = Entity(idx)

		if (IsValid(ent) and ent:IsPlayer() and rpg.IsPureUnconscious and rpg.IsPureUnconscious(ent, combatant)) then
			ent.ixSf2eUnconsciousLastTick = CurTime()
		end
	end

	-- Anyone still lowered (or pulled mid-prep) gets raised for the first turn.
	rpg.combat.SetCombatantWeaponStance(enc, true)
	rpg.combat.BroadcastMsg(enc, "Combat started. Round 1.")
	rpg.combat.ActivateTurn(enc)

	return true
end

function rpg.combat.RequestEnd(enc, ply)
	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED or !IsValid(ply)) then
		return false, "invalid"
	end

	local c = enc.combatants[ply:EntIndex()]

	if (!c or c.left) then
		return false, "not in combat"
	end

	if (enc.endVote) then
		ply:Notify("An end-combat vote is already in progress.")
		return false, "busy"
	end

	if (enc.leaveVote) then
		ply:Notify("A leave-combat vote is already in progress.")
		return false, "busy"
	end

	-- GM / observer can end immediately.
	if (c.observer == true) then
		rpg.combat.AwardAndEnd(enc)
		return true
	end

	local gms = listCombatGms(enc)

	if (#gms > 0) then
		beginEndVote(enc, ply, "gm", gms)
		ply:Notify("End-combat request sent to GMs.")
		return true
	end

	local voters = listCombatPlayers(enc)
	local others = otherCombatVoters(voters, ply)

	-- No standing peers left to ask (solo, or everyone else is dying/unconscious/dead).
	if (#others == 0) then
		rpg.combat.AwardAndEnd(enc)
		return true
	end

	beginEndVote(enc, ply, "all", voters)
	ply:Notify("End-combat vote started. Everyone must vote Yes.")

	return true
end

function rpg.combat.RequestLeave(enc, ply)
	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED or !IsValid(ply)) then
		return false, "invalid"
	end

	local c = enc.combatants[ply:EntIndex()]

	if (!c or c.left) then
		return false, "not in combat"
	end

	if (enc.endVote) then
		ply:Notify("An end-combat vote is already in progress.")
		return false, "busy"
	end

	if (enc.leaveVote) then
		ply:Notify("A leave-combat vote is already in progress.")
		return false, "busy"
	end

	-- Combat GMs (including while possessing a CENT) leave immediately.
	if (c.observer == true) then
		finalizePlayerLeave(enc, ply)
		ply:Notify("You left combat.")
		return true
	end

	local gms = listCombatGms(enc)

	if (#gms > 0) then
		beginLeaveVote(enc, ply, "gm", gms)
		ply:Notify("Leave-combat request sent to GMs.")
		return true
	end

	local voters = listCombatPlayers(enc)
	local others = otherCombatVoters(voters, ply)

	-- No standing peers left to ask (solo, or everyone else is dying/unconscious/dead).
	if (#others == 0) then
		finalizePlayerLeave(enc, ply)
		ply:Notify("You left combat.")
		return true
	end

	beginLeaveVote(enc, ply, "all", voters)
	ply:Notify("Leave-combat vote started. Everyone must vote Yes.")

	return true
end

net.Receive("ixSf2eCombatSetObserver", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local targetIdx = net.ReadUInt(16)
	local wantObserver = net.ReadBool()
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(Entity(targetIdx)))
	end

	if (!enc) then
		client:Notify("No active combat.")
		return
	end

	local target = Entity(targetIdx)

	if (!IsValid(target) or !target:IsPlayer()) then
		client:Notify("GM status is for players only.")
		return
	end

	local ok, err = rpg.combat.SetObserver(enc, target, wantObserver)

	if (!ok) then
		client:Notify("Could not update GM status" .. (err and (": " .. err) or "."))
		return
	end

	if (!wantObserver and (tonumber(enc.autoPossessGm) or 0) == target:EntIndex()) then
		enc.autoPossessGm = nil
		syncEncounter(enc)
	end

	rpg.combat.BroadcastMsg(enc, string.format("%s is now a combat %s.",
		target:Name() or "Player", wantObserver and "GM" or "combatant"))
end)

--- GM freeform AOE: damage / heal / set HP / conditions inside a burst or cone.
net.Receive("ixSf2eGmAoeEffect", function(_, client)
	if (!IsValid(client) or !(client:IsAdmin() or (client.IsStaff and client:IsStaff()))) then
		return
	end

	local shape = net.ReadString()
	local rangeFeet = net.ReadUInt(10)
	local burstFeet = net.ReadUInt(10)
	local coneDeg = net.ReadUInt(9)
	local aimPos = net.ReadVector()
	local effect = net.ReadString()
	local conditionId = net.ReadString()
	local amount = net.ReadInt(16)
	local nonlethal = net.ReadBool()

	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(client))
	end

	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED) then
		client:Notify("No active combat.")
		return
	end

	local gmRow = enc.combatants[client:EntIndex()]

	if (!gmRow or gmRow.left or gmRow.observer != true) then
		client:Notify("You must be a combat GM to use AOE Effect.")
		return
	end

	shape = (shape == "cone") and "cone" or "burst"
	rangeFeet = math.Clamp(math.floor(tonumber(rangeFeet) or 30), 5, 120)
	burstFeet = math.Clamp(math.floor(tonumber(burstFeet) or 10), 0, 60)
	coneDeg = math.Clamp(math.floor(tonumber(coneDeg) or 90), 15, 360)
	amount = math.floor(tonumber(amount) or 0)
	effect = tostring(effect or "damage")
	conditionId = string.lower(tostring(conditionId or ""))

	local origin = client:GetPos() + Vector(0, 0, 2)
	local forward = Vector(aimPos.x - origin.x, aimPos.y - origin.y, 0)

	if (forward:LengthSqr() < 1) then
		forward = client:GetAimVector()
		forward.z = 0
	end

	if (forward:LengthSqr() > 0) then
		forward:Normalize()
	else
		forward = Vector(1, 0, 0)
	end

	local rangeUnits = rpg.FeetToUnits and rpg.FeetToUnits(rangeFeet) or (rangeFeet * (rpg.UNITS_PER_FOOT or 12))
	local burstUnits = rpg.FeetToUnits and rpg.FeetToUnits(math.max(5, burstFeet)) or (math.max(5, burstFeet) * (rpg.UNITS_PER_FOOT or 12))
	local center = Vector(aimPos.x, aimPos.y, origin.z)

	if (shape == "burst") then
		local delta = Vector(center.x - origin.x, center.y - origin.y, 0)
		local dist = delta:Length()

		if (dist > rangeUnits and dist > 1) then
			delta:Normalize()
			center = Vector(origin.x + delta.x * rangeUnits, origin.y + delta.y * rangeUnits, origin.z)
		end
	end

	local hit = {}

	for idx, c in pairs(enc.combatants or {}) do
		if (!istable(c) or c.left == true or c.observer == true) then
			continue
		end

		local ent = Entity(tonumber(c.entIndex) or idx)

		if (!IsValid(ent)) then
			continue
		end

		local pos = ent:WorldSpaceCenter()
		local inside = false

		if (shape == "burst") then
			local dx, dy = pos.x - center.x, pos.y - center.y
			inside = (dx * dx + dy * dy) <= (burstUnits * burstUnits)
		else
			inside = rpg.combat.IsPointInCone(origin, forward, pos, rangeUnits, coneDeg)
		end

		if (inside) then
			hit[#hit + 1] = {ent = ent, combatant = c}
		end
	end

	if (#hit <= 0) then
		client:Notify("AOE Effect hit nobody.")
		return
	end

	local applied = 0

	for _, entry in ipairs(hit) do
		local ent = entry.ent
		local c = entry.combatant

		if (effect == "damage") then
			local dealt = math.max(0, amount)

			if (dealt > 0) then
				applyDamageToTarget(enc, ent, c, dealt, {nonlethal = nonlethal == true})
				applied = applied + 1
			end
		elseif (effect == "heal") then
			local heal = math.max(0, amount)

			if (heal > 0) then
				local maxHp = math.max(1, math.floor(tonumber(c.maxHp) or ent:GetMaxHealth() or 1))
				local newHp = math.min(maxHp, ent:Health() + heal)
				ent:SetHealth(newHp)
				c.hp = newHp
				applied = applied + 1
			end
		elseif (effect == "set_hp") then
			local maxHp = math.max(1, math.floor(tonumber(c.maxHp) or ent:GetMaxHealth() or 1))
			local newHp = math.Clamp(amount, 0, maxHp)
			ent:SetHealth(newHp)
			c.hp = newHp

			if (newHp <= 0) then
				rpg.ApplyDying(ent, c, {nonlethal = nonlethal == true})
			elseif (c.downed and rpg.ClearKnockout) then
				-- Restoring HP while downed: leave dying/unconscious clearing to heal hooks.
			end

			applied = applied + 1
		elseif (effect == "condition_add" and conditionId != "") then
			local def = rpg.conditions and rpg.conditions.list and rpg.conditions.list[conditionId]
			local value = true

			if (def and def.value == true) then
				value = math.max(1, amount)
			end

			if (rpg.ApplyCondition) then
				rpg.ApplyCondition(c, conditionId, value)
				applied = applied + 1
			end
		elseif (effect == "condition_remove" and conditionId != "") then
			if (rpg.RemoveCondition) then
				rpg.RemoveCondition(c, conditionId)
				applied = applied + 1
			end
		end
	end

	if (rpg.combat.ShouldEnd and rpg.combat.ShouldEnd(enc)) then
		rpg.combat.AwardAndEnd(enc)
		client:Notify(string.format("AOE Effect applied to %d target(s); combat ended.", applied))
		return
	end

	syncEncounter(enc)

	rpg.combat.BroadcastMsg(enc, function(viewer)
		return string.format("%s used GM AOE Effect (%s) on %d combatant(s).",
			client:Name() or "GM", effect, applied)
	end)

	client:Notify(string.format("AOE Effect applied to %d target(s).", applied))
end)

net.Receive("ixSf2eCombatAutoPossessCents", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local wantOn = net.ReadBool()
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and rpg.combat.FindForEntity) then
		local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)

		if (possessIdx > 0) then
			enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
		end
	end

	if (!enc) then
		client:Notify("No active combat.")
		return
	end

	local ok, err = rpg.combat.SetAutoPossessCents(enc, client, wantOn)

	if (!ok) then
		client:Notify(err == "gm only"
			and "Only a combat GM can use Automatically Possess CENTs."
			or "Could not update auto-possess.")		return
	end

	if (wantOn) then
		client:Notify("Automatically Possess CENTs: ON (exclusive for this fight).")
		rpg.combat.BroadcastMsg(enc, function(viewer)
			if (viewer == client) then
				return nil
			end

			return string.format("%s turned on Automatically Possess CENTs.", client:Name() or "A GM")
		end)
	else
		client:Notify("Automatically Possess CENTs: OFF.")
	end
end)

net.Receive("ixSf2eCombatConfirmStart", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(client))
	end

	-- Possessing: combat id may be on the CENT, not the staff body yet.
	if (!enc and rpg.combat.FindForEntity) then
		local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)

		if (possessIdx > 0) then
			enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
		end
	end

	if (!enc) then
		client:Notify("No active combat.")
		return
	end

	local ok, err = rpg.combat.ConfirmStart(enc, client)

	if (ok) then
		client:Notify("Combat started.")
		return
	end

	if (err == "waiting for GM") then
		client:Notify("A GM is present. Wait for them to Start Combat.")
	elseif (err == "waiting for initiative") then
		client:Notify("Everyone must roll initiative before combat can start.")
	elseif (err == "nobody rolled") then
		client:Notify("At least one combatant must roll initiative first.")
	elseif (err == "already started") then
		client:Notify("Combat already started.")
	else
		client:Notify("Could not start combat.")
	end
end)

net.Receive("ixSf2eCombatRequestEnd", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc) then
		local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)

		if (possessIdx > 0 and rpg.combat.FindForEntity) then
			enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
		end
	end

	if (!enc) then
		client:Notify("You are not in combat.")
		return
	end

	rpg.combat.RequestEnd(enc, client)
end)

net.Receive("ixSf2eCombatRequestLeave", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc) then
		local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)

		if (possessIdx > 0 and rpg.combat.FindForEntity) then
			enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
		end
	end

	if (!enc) then
		client:Notify("You are not in combat.")
		return
	end

	rpg.combat.RequestLeave(enc, client)
end)

net.Receive("ixSf2eCombatEndVote", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local encId = net.ReadUInt(16)
	local allow = net.ReadBool()
	local enc = rpg.combat.Get(encId) or rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))
	local vote = enc and enc.endVote

	if (!vote) then
		return
	end

	local idx = client:EntIndex()
	local allowed = false

	for _, needIdx in ipairs(vote.needed or {}) do
		if (needIdx == idx) then
			allowed = true
			break
		end
	end

	if (!allowed) then
		return
	end

	vote.votes[idx] = allow == true
	tallyEndVote(enc)
end)

net.Receive("ixSf2eCombatLeaveVote", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local encId = net.ReadUInt(16)
	local allow = net.ReadBool()
	local enc = rpg.combat.Get(encId) or rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))
	local vote = enc and enc.leaveVote

	if (!vote) then
		return
	end

	local idx = client:EntIndex()
	local allowed = false

	for _, needIdx in ipairs(vote.needed or {}) do
		if (needIdx == idx) then
			allowed = true
			break
		end
	end

	if (!allowed) then
		return
	end

	vote.votes[idx] = allow == true
	tallyLeaveVote(enc)
end)

net.Receive("ixSf2eCombatIndexRequest", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	rpg.combat.SendIndex(client)
end)

net.Receive("ixSf2eCombatJoinAsGm", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local encId = net.ReadUInt(16)
	local enc = rpg.combat.Get(encId)

	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED) then
		client:Notify("That combat is no longer active.")
		rpg.combat.SendIndex(client)
		return
	end

	-- Leave any other encounter first so the admin isn't stuck on the wrong HUD.
	local currentId = client:GetNWInt("ixSf2eCombatId", 0)

	if (currentId > 0 and currentId != encId) then
		local other = rpg.combat.Get(currentId)

		if (other) then
			rpg.combat.RemoveCombatant(other, client, true)

			if (rpg.combat.RefreshOrder) then
				rpg.combat.RefreshOrder(other)
			end

			if (rpg.combat.Sync) then
				rpg.combat.Sync(other)
			end
		end
	end

	local ok, err = rpg.combat.SetObserver(enc, client, true)

	if (!ok) then
		client:Notify("Could not join as GM" .. (err and (": " .. err) or "."))
		return
	end

	client:Notify(string.format("Joined combat #%d as GM.", encId))
end)

function rpg.combat.RemoveCombatant(enc, ent, leftVoluntarily)
	if (!enc or !IsValid(ent)) then return end
	local c = enc.combatants[ent:EntIndex()]
	if (!c) then return end
	c.left = true
	c.disconnected = false
	if (ent:IsPlayer()) then
		ent:SetNWBool("ixSf2eInCombat", false)
		ent:SetNWInt("ixSf2eCombatId", 0)
		-- Left the fight: realtime unconscious drain resumes from remaining seconds.
		ent.ixSf2eUnconsciousLastTick = CurTime()

		if (rpg.combat.SyncSpeedRemainingNW) then
			rpg.combat.SyncSpeedRemainingNW(ent, 0)
		end

		local character = ent:GetCharacter()

		if (character) then
			character:SetData("sf2e_combat_id", nil)

			if (rpg.DATA_UNCONSCIOUS_REMAIN) then
				local remain = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0))
				ent:SetNWFloat("ixSf2eUnconsciousRemain", remain)
			end
		end
	elseif (ent.SetCombatId) then
		ent:SetCombatId(0)
	end
	if (leftVoluntarily) then
		rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(c, viewer) .. " left combat." end)
	end
end

function rpg.combat.FindForCharacterId(characterId)
	characterId = tonumber(characterId)

	if (!characterId) then
		return nil
	end

	for _, enc in pairs(rpg.combat.encounters) do
		if (enc.status == rpg.COMBAT_STATUS.ACTIVE) then
			for idx, c in pairs(enc.combatants) do
				if (c.characterId == characterId and !c.left) then
					return enc, c, idx
				end
			end
		end
	end
end

--- Drop a disconnecting player from the encounter (they do not linger for rejoin).
function rpg.combat.MarkPlayerDisconnected(ply)
	if (!IsValid(ply)) then
		return
	end

	local character = ply:GetCharacter()
	local enc = rpg.combat.Get(ply:GetNWInt("ixSf2eCombatId", 0))
	local c = enc and enc.combatants[ply:EntIndex()]

	if (!enc or !c) then
		if (character) then
			enc, c = rpg.combat.FindForCharacterId(character:GetID())
		end
	end

	if (!enc or !c or c.left) then
		return
	end

	if (character) then
		c.characterId = character:GetID()
		c.name = character:GetName() or c.name
	end

	-- RemoveCombatant clears NW / character combat id; suppress its "left combat" line.
	rpg.combat.RemoveCombatant(enc, ply, false)
	rpg.combat.BroadcastMsg(enc, function(viewer)
		return combatMsgName(c, viewer) .. " disconnected; they have been removed from combat."
	end)

	if (rpg.combat.RefreshOrder) then
		rpg.combat.RefreshOrder(enc)
	end

	syncEncounter(enc)
end

--- Re-attach a logging-in player to an active encounter they never left.
function rpg.combat.RejoinPlayer(client, character)
	if (!IsValid(client) or !character) then
		return false
	end

	local enc, c, oldIdx = rpg.combat.FindForCharacterId(character:GetID())

	if (!enc or !c) then
		local storedId = tonumber(character:GetData("sf2e_combat_id"))

		if (storedId) then
			enc = rpg.combat.Get(storedId)

			if (enc and enc.status == rpg.COMBAT_STATUS.ACTIVE) then
				for idx, combatant in pairs(enc.combatants) do
					if (combatant.characterId == character:GetID() and !combatant.left) then
						c, oldIdx = combatant, idx
						break
					end
				end
			end
		end
	end

	if (!enc or !c or c.left) then
		character:SetData("sf2e_combat_id", nil)
		return false
	end

	local newIdx = client:EntIndex()

	c.entIndex = newIdx
	c.ent = client
	c.disconnected = false
	c.name = character:GetName() or c.name
	c.characterId = character:GetID()

	if (oldIdx and oldIdx != newIdx) then
		enc.combatants[newIdx] = c
		enc.combatants[oldIdx] = nil

		for i, orderIdx in ipairs(enc.order) do
			if (orderIdx == oldIdx) then
				enc.order[i] = newIdx
			end
		end
	else
		enc.combatants[newIdx] = c
	end

	client:SetNWBool("ixSf2eInCombat", true)
	client:SetNWInt("ixSf2eCombatId", enc.id)
	character:SetData("sf2e_combat_id", enc.id)

	syncEncounter(enc)
	client:Notify("You rejoin the ongoing fight.")
	rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(c, viewer) .. " rejoined combat." end)

	return true
end

--- Staff sets whether this encounter pays XP, and how much.
-- A rank uses the SF2e table. A positive amount overrides the rank. Neither means no XP.
function rpg.combat.SetXp(enc, rank, amount)
	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED) then
		return false
	end

	amount = math.Clamp(math.floor(tonumber(amount) or 0), 0, 10000)
	rank = isstring(rank) and string.lower(rank) or ""

	if (amount > 0) then
		enc.awardXp = true
		enc.xpAmount = amount
		enc.xpRank = nil
	elseif (rpg.XP_RANKS[rank]) then
		enc.awardXp = true
		enc.xpRank = rank
		enc.xpAmount = 0
	else
		enc.awardXp = false
		enc.xpRank = nil
		enc.xpAmount = 0
	end

	syncEncounter(enc)

	return true
end

function rpg.combat.AwardAndEnd(enc)
	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED) then return end
	enc.status = rpg.COMBAT_STATUS.ENDED
	enc.autoPossessGm = nil

	if (enc.awardXp) then
		local custom = math.floor(tonumber(enc.xpAmount) or 0)
		local rank = rpg.XP_RANKS[enc.xpRank or ""]
		local xp = custom > 0 and custom or (rank and rank.xp or 0)
		local xpLabel = custom > 0 and "set value" or (rank and rank.label or "?")

		-- Leaving early still pays out unless the encounter was configured otherwise.
		local payLeavers = enc.xpOnLeave

		if (payLeavers == nil) then
			payLeavers = ix.config.Get("havenRpgCombatXpOnLeave", true)
		end

		for idx, combatant in pairs(enc.combatants) do
			local ent = Entity(idx)

			if (IsValid(ent) and ent:IsPlayer() and (payLeavers or !combatant.left)) then
				local character = ent:GetCharacter()

				if (character and xp > 0) then
					rpg.AwardXp(character, xp)

					if (rpg.AnnounceNotice) then
						rpg.AnnounceNotice(ent, string.format("%s gained %d XP (%s).", ent:Name(), xp, xpLabel))
					end
				end
			end
		end
	end

	-- Lower guns/fists before clearing combat ids (CENT raise logic reads CombatId).
	rpg.combat.SetCombatantWeaponStance(enc, false)

	for idx in pairs(enc.combatants) do
		local ent = Entity(idx)

		if (IsValid(ent)) then
			if (ent:IsPlayer()) then
				ent:SetNWBool("ixSf2eInCombat", false)
				ent:SetNWInt("ixSf2eCombatId", 0)
				-- Resume realtime unconscious drain from the remaining seconds.
				ent.ixSf2eUnconsciousLastTick = CurTime()

				local character = ent:GetCharacter()

				if (character) then
					character:SetData("sf2e_combat_id", nil)

					if (rpg.DATA_UNCONSCIOUS_REMAIN) then
						local remain = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0))
						ent:SetNWFloat("ixSf2eUnconsciousRemain", remain)
					end
				end
			elseif (ent.SetCombatId) then
				-- CENTs use NetworkVar CombatId for E-menu Start vs Pull; must clear on end.
				ent:SetCombatId(0)
			end
		end
	end

	-- Empty order + ended status so clients clear HUD without racing NWBool replication.
	enc.order = {}
	enc.turnIndex = 1
	syncEncounter(enc)
	rpg.combat.BroadcastMsg(enc, "Combat ended.")
	rpg.combat.encounters[enc.id] = nil

	if (rpg.combat.SendIndex) then
		rpg.combat.SendIndex()
	end
end

function rpg.combat.MoveOrderTo(enc, entIndex, position)
	local order = enc.order or {}
	local from

	for i, idx in ipairs(order) do
		if (idx == entIndex) then
			from = i
			break
		end
	end

	if (from) then
		table.remove(order, from)

		if (from < position) then
			position = position - 1
		end
	end

	position = math.Clamp(position, 1, #order + 1)
	table.insert(order, position, entIndex)
	enc.order = order

	return position
end

--- Take the turn you Delayed. Cuts in before a fresh turn, or queues until the current turn ends.
function rpg.combat.ResolveDelayReturn(enc, c)
	if (!enc or !c or !c.delaying or c.left) then
		return
	end

	local cur = rpg.combat.Current(enc)
	local maxActions = cur and (rpg.GetTurnActions and rpg.GetTurnActions(cur) or 3) or 3
	local fresh = cur and cur.entIndex != c.entIndex
		and (cur.actions or 0) >= maxActions
		and (tonumber(cur.map) or 0) == 0
		and (tonumber(cur.speedRemaining) or 0) == 0

	if (cur and cur.entIndex != c.entIndex and !fresh) then
		enc.delayCutIn = c.entIndex
		syncEncounter(enc)

		local ent = Entity(c.entIndex)

		if (IsValid(ent)) then
			if (rpg.AnnounceNotice) then
				rpg.AnnounceNotice(ent, ent:Name() .. " will act as soon as this turn ends.")
			end
		end

		return
	end

	if (cur and cur.entIndex != c.entIndex) then
		c.initiative = cur.initiative
		c.delaySlot = (tonumber(cur.delaySlot) or 0) + 1
	end

	c.delaying = false
	local slot = rpg.combat.MoveOrderTo(enc, c.entIndex, tonumber(enc.turnIndex) or 1)

	enc.turnIndex = slot
	rpg.combat.BroadcastMsg(enc, function(viewer)
		return combatMsgName(c, viewer) .. " acts."
	end)
	rpg.combat.ActivateTurn(enc)
end

--- Start whatever turnIndex currently points at, skipping empty slots and Delays that are still waiting.
function rpg.combat.ActivateTurn(enc)
	if (!enc or enc.paused) then
		return
	end

	if (enc.started != true) then
		enc.turnStarted = nil
		syncEncounter(enc)
		return
	end

	if (rpg.combat.ShouldEnd(enc)) then
		rpg.combat.AwardAndEnd(enc)
		return
	end

	if (#(enc.order or {}) == 0) then
		enc.turnStarted = nil
		syncEncounter(enc)
		return
	end

	local guard = 0

	while (guard < 64) do
		local c = rpg.combat.Current(enc)
		local waiting = c and c.delaying and enc.round < (tonumber(c.delayUntilRound) or 0)

		if (c and !c.left and !c.disconnected and !c.observer and IsValid(Entity(c.entIndex)) and !waiting) then
			if (c.delaying) then
				c.delaying = false
			end

			break
		end

		enc.turnIndex = enc.turnIndex + 1

		if (enc.turnIndex > #enc.order) then
			enc.turnIndex = 1
			enc.round = enc.round + 1
		end

		guard = guard + 1

		if (rpg.combat.ShouldEnd(enc)) then
			rpg.combat.AwardAndEnd(enc)
			return
		end
	end

	rpg.combat.StartTurn(enc)

	local cur = rpg.combat.Current(enc)

	if (cur) then
		enc.turnStarted = CurTime()
		local downedNote = ""

		if (cur.downed) then
			local dyingAmt = math.max(0, math.floor(tonumber(cur.dying) or 0))
			downedNote = dyingAmt > 0 and " (dying)" or " (unconscious)"
		end

		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("Round %d: %s's turn%s.", enc.round, combatMsgName(cur, viewer), downedNote)
		end)

		if (cur.downed) then
			local ent = Entity(cur.entIndex or 0)
			local dyingAmt = math.max(0, math.floor(tonumber(cur.dying) or 0))

			-- Pure nonlethal unconscious: spend one combat-round slice, then skip the turn.
			if (dyingAmt <= 0 and IsValid(ent) and ent:IsPlayer() and rpg.TickUnconsciousRemain) then
				local tickKey = tostring(enc.round or 1) .. ":" .. tostring(enc.turnIndex or 1)
					.. ":" .. tostring(cur.entIndex or 0)

				if (enc._wakeTurnTickKey != tickKey) then
					enc._wakeTurnTickKey = tickKey
					rpg.TickUnconsciousRemain(ent, cur, rpg.SECONDS_PER_ROUND or 6)
				end
			end

			if (cur.downed) then
				cur.actions = 0
				cur.reaction = false
				cur.speedRemaining = 0

				if (dyingAmt <= 0 and IsValid(ent) and ent:IsPlayer()) then
					timer.Simple(0.35, function()
						if (!enc or enc.paused or enc.started != true) then
							return
						end

						if (rpg.combat.Current(enc) != cur or cur.left or !cur.downed) then
							return
						end

						if (math.max(0, math.floor(tonumber(cur.dying) or 0)) > 0) then
							return
						end

						rpg.combat.EndTurn(enc)
					end)
				end
			end
			-- Else they woke on this tick; StartTurn already gave them a full turn.
		end
	end

	syncEncounter(enc)

	if (rpg.combat.MaybeAutoPossessCent) then
		rpg.combat.MaybeAutoPossessCent(enc)
	end
end

--- One GM per fight may auto-possess whichever CENT's turn it is.
function rpg.combat.SetAutoPossessCents(enc, ply, wantOn)
	if (!enc or !IsValid(ply) or !ply:IsPlayer() or !ply:IsAdmin()) then
		return false, "bad"
	end

	local idx = ply:EntIndex()
	local row = enc.combatants[idx]

	if (!row or row.left or row.observer != true) then
		return false, "gm only"
	end

	local current = tonumber(enc.autoPossessGm) or 0

	if (wantOn) then
		enc.autoPossessGm = idx
	elseif (current == idx) then
		enc.autoPossessGm = nil
	else
		-- Someone else owns it; this GM already off.
		return true
	end

	syncEncounter(enc)

	if (wantOn and rpg.combat.MaybeAutoPossessCent) then
		rpg.combat.MaybeAutoPossessCent(enc)
	end

	return true
end

--- Possess the active CENT for the designated GM, or release when it is not a CENT turn.
function rpg.combat.MaybeAutoPossessCent(enc)
	if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED or enc.started != true) then
		return
	end

	local gmIdx = tonumber(enc.autoPossessGm) or 0

	if (gmIdx <= 0) then
		return
	end

	local gm = Entity(gmIdx)

	if (!IsValid(gm) or !gm:IsPlayer() or !gm:IsAdmin()) then
		enc.autoPossessGm = nil
		return
	end

	local gmRow = enc.combatants[gmIdx]

	if (!gmRow or gmRow.left or gmRow.observer != true) then
		enc.autoPossessGm = nil
		return
	end

	local cur = rpg.combat.Current(enc)

	if (!cur or cur.left or cur.observer or !cur.isCent) then
		if (rpg.IsPossessingCent and rpg.IsPossessingCent(gm)) then
			rpg.UnpossessCent(gm, true)
		end

		return
	end

	local cent = Entity(cur.entIndex or 0)

	if (!IsValid(cent) or !(rpg.IsCentEntity and rpg.IsCentEntity(cent))) then
		return
	end

	if (rpg.GetPossessedCent and rpg.GetPossessedCent(gm) == cent) then
		return
	end

	-- Kick any other controller so this fight's auto-possess GM can take the turn.
	for _, other in ipairs(player.GetAll()) do
		if (other != gm and rpg.GetPossessedCent and rpg.GetPossessedCent(other) == cent) then
			rpg.UnpossessCent(other, true)
		end
	end

	rpg.PossessCent(gm, cent)
end

local function flatDistSqr(a, b)
	local dx = (a.x or 0) - (b.x or 0)
	local dy = (a.y or 0) - (b.y or 0)

	return dx * dx + dy * dy
end

local function weaponIsMelee(weaponItem)
	if (!istable(weaponItem)) then
		return false
	end

	if (weaponItem.sfMelee == true) then
		return true
	end

	local raw = string.lower(tostring(weaponItem.weaponCategory or ""))
	local norm = rpg.NormalizeWeaponCategory and rpg.NormalizeWeaponCategory(raw) or raw

	return norm == "melee" or raw == "melee"
end

local function combatantMeleeWeapon(combatant)
	local ent = Entity(combatant and combatant.entIndex or 0)

	if (!IsValid(ent)) then
		return
	end

	local weaponItem

	if (combatant.isCent and rpg.GetCentWeaponItem) then
		local sheet = ent.GetCombatSheet and ent:GetCombatSheet() or {}
		local weapons = istable(sheet.weapons) and sheet.weapons or {}

		for _, entry in ipairs(weapons) do
			if (istable(entry) and (entry.sfMelee == true or entry.melee == true)) then
				weaponItem = {
					sfDamage = entry.sfDamage or entry.damage or "1d8",
					sfDamageType = entry.sfDamageType or entry.damageType or "slashing",
					sfTraits = entry.sfTraits or entry.traits or {},
					sfRange = tonumber(entry.sfRange or entry.range) or 5,
					sfMelee = true,
					sfCategory = entry.sfCategory or entry.category or "melee",
					weaponCategory = "melee",
					sfCombat = true,
					class = entry.class or ""
				}
				break
			end
		end

		if (!weaponItem) then
			weaponItem = rpg.GetCentWeaponItem(ent)
		end
	elseif (ent:IsPlayer() and rpg.GetEquippedWeaponItem) then
		weaponItem = rpg.GetEquippedWeaponItem(ent)
	end

	if (weaponItem and rpg.ResolveItemSfSource) then
		weaponItem = rpg.ResolveItemSfSource(weaponItem)
	end

	if (weaponItem and rpg.ResolveWeaponCombatItem) then
		weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
	end

	if (!weaponIsMelee(weaponItem)) then
		return
	end

	local reach = math.max(1, tonumber(weaponItem.sfRange) or 5)

	return weaponItem, reach
end

local function combatantHasReaction(combatant)
	if (!combatant or combatant.left or combatant.downed or combatant.observer) then
		return false
	end

	return combatant.reaction == true or (tonumber(combatant.reactionsRemaining) or 0) > 0
end

local function spendCombatantReaction(combatant)
	if (!combatantHasReaction(combatant)) then
		return false
	end

	combatant.reaction = false
	combatant.reactionsRemaining = math.max(0, (tonumber(combatant.reactionsRemaining) or 1) - 1)

	return true
end

local function aooController(combatant)
	if (!combatant) then
		return
	end

	local ent = Entity(combatant.entIndex or 0)

	if (combatant.isCent) then
		for _, ply in ipairs(player.GetAll()) do
			if (IsValid(ply) and ply:GetNWInt("ixSf2ePossessCent", 0) == combatant.entIndex) then
				return ply
			end
		end

		return
	end

	if (IsValid(ent) and ent:IsPlayer()) then
		return ent
	end
end

local function sendAooHold(combatant, holding)
	local ply = aooController(combatant)

	if (!IsValid(ply)) then
		return
	end

	if (!combatant.isCent) then
		ply:SetNWBool("ixSf2eAooHold", holding == true)
	end

	net.Start("ixSf2eAooHold")
		net.WriteBool(holding == true)
	net.Send(ply)
end

local function aooOffersFor(enc, moverIndex)
	local pending = {}

	for _, offer in ipairs(enc and enc.aooOffers or {}) do
		if (offer and offer.moverIndex == moverIndex and !offer.resolved) then
			pending[#pending + 1] = offer
		end
	end

	return pending
end

local function finishAooHold(enc, mover)
	if (!mover) then
		return
	end

	if (#aooOffersFor(enc, mover.entIndex) > 0) then
		return
	end

	mover.aooHold = false
	sendAooHold(mover, false)

	local ent = Entity(mover.entIndex or 0)

	if (IsValid(ent) and ent:IsPlayer() and rpg.combat.SyncSpeedRemainingNW) then
		rpg.combat.SyncSpeedRemainingNW(ent, mover.speedRemaining or 0)
	end

	syncEncounter(enc)
end

local function resolveAooOffer(enc, offer, accept)
	if (!enc or !offer or offer.resolved) then
		return
	end

	offer.resolved = true
	timer.Remove("ixSf2eAoo_" .. tostring(enc.id) .. "_" .. tostring(offer.id))

	if (IsValid(offer.asker)) then
		net.Start("ixSf2eAooOffer")
			net.WriteBool(false)
		net.Send(offer.asker)
	end

	local mover = enc.combatants[offer.moverIndex]
	local defender = enc.combatants[offer.defenderIndex]

	if (mover) then
		mover.aooResolved = mover.aooResolved or {}
		mover.aooResolved[offer.defenderIndex] = true
	end

	if (accept and defender and mover and combatantHasReaction(defender)) then
		local weaponItem = offer.weaponItem
		local defenderEnt = Entity(defender.entIndex or 0)
		local moverEnt = Entity(mover.entIndex or 0)
		local prevMap = defender.map
		local prevReaction = defender.reaction
		local prevRemaining = defender.reactionsRemaining

		if (spendCombatantReaction(defender) and IsValid(moverEnt)) then
			local ok = rpg.combat.ResolveStrike(enc, defender, moverEnt, weaponItem, {
				skipSpend = true,
				speaker = IsValid(defenderEnt) and defenderEnt:IsPlayer() and defenderEnt or nil
			})

			if (!ok) then
				defender.map = prevMap
				defender.reaction = prevReaction
				defender.reactionsRemaining = prevRemaining
			else
				defender.map = math.min(2, (tonumber(prevMap) or 0) + 1)

				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s takes an Attack of Opportunity against %s.",
						combatMsgName(defender, viewer), combatMsgName(mover, viewer))
				end)
			end
		end
	end

	-- Nonlethal (or lethal) KO during a Stride: stop movement and end their turn.
	if (mover and mover.downed) then
		local moverEnt = Entity(mover.entIndex or 0)

		for _, otherOffer in ipairs(enc.aooOffers or {}) do
			if (otherOffer and otherOffer.moverIndex == mover.entIndex and !otherOffer.resolved) then
				otherOffer.resolved = true
				timer.Remove("ixSf2eAoo_" .. tostring(enc.id) .. "_" .. tostring(otherOffer.id))

				if (IsValid(otherOffer.asker)) then
					net.Start("ixSf2eAooOffer")
						net.WriteBool(false)
					net.Send(otherOffer.asker)
				end
			end
		end

		mover.movePreview = nil
		mover.movePreviewKind = nil
		mover.movePreviewLocked = nil
		mover.movePreviewStart = nil
		mover.movePreviewLockPos = nil
		mover.movePreviewBudget = nil
		mover.movePreviewSpeedAtLock = nil
		mover.aooHold = false
		mover.strideProvokes = false
		mover.speedRemaining = 0
		mover.actions = 0
		sendAooHold(mover, false)

		if (IsValid(moverEnt)) then
			if (moverEnt:IsPlayer()) then
				moverEnt:SetNWBool("ixSf2eMovePreview", false)

				if (rpg.combat.SyncSpeedRemainingNW) then
					rpg.combat.SyncSpeedRemainingNW(moverEnt, 0)
				end
			elseif (moverEnt.SetNWBool) then
				moverEnt:SetNWBool("ixSf2eMovePreview", false)
			end
		end

		if (rpg.combat.Current(enc) == mover and rpg.combat.EndTurn) then
			rpg.combat.EndTurn(enc)
		else
			syncEncounter(enc)
		end

		return
	end

	finishAooHold(enc, mover)
end

function rpg.combat.OfferAttacksOfOpportunity(enc, mover, oldPos, newPos)
	if (!enc or !mover or mover.left or mover.observer or mover.aooHold or !mover.strideProvokes) then
		return nil
	end

	local moverEnt = Entity(mover.entIndex or 0)

	if (IsValid(moverEnt) and rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(moverEnt)) then
		return nil
	end

	if (!oldPos or !newPos) then
		return nil
	end

	local haltPos
	local defenders = {}

	for idx, other in pairs(enc.combatants) do
		if (other ~= mover and !other.left and !other.observer and !other.downed
			and rpg.combat.AreHostile(enc, mover.allegiance, other.allegiance)
			and combatantHasReaction(other)
			and !(mover.aooResolved and mover.aooResolved[idx])) then
			local weaponItem, reach = combatantMeleeWeapon(other)
			local otherEnt = Entity(other.entIndex or 0)

			if (weaponItem and IsValid(otherEnt)) then
				local origin = otherEnt:WorldSpaceCenter()
				local limit = (rpg.FeetToUnits and rpg.FeetToUnits(reach) or (reach * 12)) + 48
				local limitSqr = limit * limit
				local startInside = flatDistSqr(oldPos, origin) <= limitSqr
				local endInside = flatDistSqr(newPos, origin) <= limitSqr

				if (startInside and !endInside) then
					local asker = aooController(other)

					if (IsValid(asker)) then
						defenders[#defenders + 1] = {
							combatant = other,
							index = idx,
							weaponItem = weaponItem,
							asker = asker
						}
						haltPos = haltPos or oldPos
					end
				end
			end
		end
	end

	if (!haltPos or #defenders < 1) then
		return nil
	end

	mover.aooHold = true

	-- AoO locks the Stride in: cancel returns to this point, not the original start.
	if (mover.movePreview) then
		mover.movePreviewLocked = true
		mover.movePreviewLockPos = haltPos
		mover.movePreviewSpeedAtLock = tonumber(mover.speedRemaining) or 0
	end

	enc.aooOffers = enc.aooOffers or {}
	enc.aooSeq = (tonumber(enc.aooSeq) or 0) + 1

	local moverName = mover.name or "Someone"
	local moverEnt = Entity(mover.entIndex or 0)

	if (IsValid(moverEnt)) then
		if (moverEnt.GetCharacter and moverEnt:IsPlayer() and moverEnt:GetCharacter()) then
			moverName = moverEnt:GetCharacter():GetName() or moverName
		elseif (mover.isCent and moverEnt.GetCombatSheet) then
			moverName = (moverEnt:GetCombatSheet().name) or moverName
		end
	end

	for _, row in ipairs(defenders) do
		local offerId = enc.aooSeq
		enc.aooSeq = enc.aooSeq + 1

		local offer = {
			id = offerId,
			moverIndex = mover.entIndex,
			defenderIndex = row.index,
			weaponItem = row.weaponItem,
			asker = row.asker,
			resolved = false
		}

		enc.aooOffers[#enc.aooOffers + 1] = offer

		net.Start("ixSf2eAooOffer")
			net.WriteBool(true)
			net.WriteUInt(math.Clamp(offerId, 0, 65535), 16)
			net.WriteUInt(math.Clamp(tonumber(enc.id) or 0, 0, 65535), 16)
			net.WriteString(moverName)
		net.Send(row.asker)

		local encId = enc.id
		local savedId = offerId

		timer.Create("ixSf2eAoo_" .. tostring(encId) .. "_" .. tostring(savedId), 15, 1, function()
			local live = rpg.combat.Get and rpg.combat.Get(encId)

			if (!live) then
				return
			end

			for _, pending in ipairs(live.aooOffers or {}) do
				if (pending.id == savedId and !pending.resolved) then
					resolveAooOffer(live, pending, false)
					break
				end
			end
		end)
	end

	sendAooHold(mover, true)
	syncEncounter(enc)

	return haltPos
end

function rpg.combat.EndTurn(enc)
	if (!enc or enc.paused or enc.started != true) then return end

	local leaving = rpg.combat.Current(enc)

	-- SF2e persistent damage: take it at the end of your turn, then flat check to end.
	if (leaving and rpg.TickPersistentDamage) then
		rpg.TickPersistentDamage(leaving, enc)
	end

	if (leaving and rpg.TickWeaponBoostOnEndTurn) then
		rpg.TickWeaponBoostOnEndTurn(leaving)
	end

	if (leaving and leaving.aooHold) then
		for _, offer in ipairs(enc.aooOffers or {}) do
			if (offer and offer.moverIndex == leaving.entIndex and !offer.resolved) then
				offer.resolved = true
				timer.Remove("ixSf2eAoo_" .. tostring(enc.id) .. "_" .. tostring(offer.id))

				if (IsValid(offer.asker)) then
					net.Start("ixSf2eAooOffer")
						net.WriteBool(false)
					net.Send(offer.asker)
				end
			end
		end

		leaving.aooHold = false
		sendAooHold(leaving, false)
	end

	if (rpg.combat.ShouldEnd(enc)) then
		rpg.combat.AwardAndEnd(enc)
		return
	end

	-- Last person standing ends the fight when *they* end their turn (not on a downed auto-skip).
	local _, standing = rpg.combat.CountFighters(enc)

	if (standing <= 1 and leaving and !rpg.combat.IsCombatantDownedOrDead(leaving)) then
		rpg.combat.AwardAndEnd(enc)
		return
	end

	if (#(enc.order or {}) == 0) then
		enc.turnStarted = nil
		syncEncounter(enc)
		return
	end

	if (enc.delayCutIn) then
		local idx = enc.delayCutIn

		enc.delayCutIn = nil

		local c = enc.combatants[idx]

		if (c and c.delaying and !c.left) then
			local start = tonumber(enc.turnIndex) or 1
			local count = #enc.order
			local nextPos
			local wrapped = false

			for step = 1, count do
				local pos = ((start - 1 + step) % count) + 1

				if (enc.order[pos] != idx) then
					local row = enc.combatants[enc.order[pos]]

					if (row and !row.left and !row.observer and !row.disconnected) then
						nextPos = pos
						wrapped = pos <= start
						break
					end
				end
			end

			if (wrapped) then
				enc.round = (tonumber(enc.round) or 1) + 1
			end

			local nextC = nextPos and enc.combatants[enc.order[nextPos]]

			c.delaying = false
			c.initiative = nextC and nextC.initiative or c.initiative
			c.delaySlot = ((nextC and tonumber(nextC.delaySlot)) or 0) + 1
			enc.turnIndex = rpg.combat.MoveOrderTo(enc, idx, nextPos or 1)
			rpg.combat.ActivateTurn(enc)
			return
		end
	end

	enc.turnIndex = enc.turnIndex + 1

	if (enc.turnIndex > #enc.order) then
		enc.turnIndex = 1
		enc.round = enc.round + 1
	end

	rpg.combat.ActivateTurn(enc)
end

--- Auto-pass turns that stall so one AFK combatant cannot freeze an encounter.
timer.Create("ixSf2eCombatVitals", 1, 0, function()
	for _, enc in pairs(rpg.combat.encounters or {}) do
		if (enc.status != rpg.COMBAT_STATUS.ACTIVE) then
			continue
		end

		local dirty = false

		for _, c in pairs(enc.combatants or {}) do
			local before = string.format("%s|%s|%s|%s|%s|%s",
				tostring(c.ac or 0), tostring(c.maxHp or 0), tostring(c.hp or 0),
				tostring(c.tempHp or 0), tostring(c.name or ""), tostring(c.speedFeet or 0))

			if (rpg.combat.RefreshCombatantVitals) then
				rpg.combat.RefreshCombatantVitals(c)
			end

			local after = string.format("%s|%s|%s|%s|%s|%s",
				tostring(c.ac or 0), tostring(c.maxHp or 0), tostring(c.hp or 0),
				tostring(c.tempHp or 0), tostring(c.name or ""), tostring(c.speedFeet or 0))

			if (before != after) then
				dirty = true
			end
		end

		if (dirty and rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	end
end)

if (timer.Exists("ixSf2eCombatTurnTimeout")) then
	timer.Remove("ixSf2eCombatTurnTimeout")
end

--- Supports "2d6", "2d6+1", "19d12+21", flat numbers. Prefers shared rpg.RollDice.
local function rollDice(expr)
	if (rpg.RollDice) then
		return rpg.RollDice(expr)
	end

	expr = tostring(expr or "1d6"):lower():gsub("%s", "")
	local n, sides, bonus = string.match(expr, "^(%d+)d(%d+)([%+%-]%d+)$")

	if (!n) then
		n, sides = string.match(expr, "^(%d+)d(%d+)$")
		bonus = "0"
	end

	if (!n) then
		return math.max(0, math.floor(tonumber(expr) or 0))
	end

	n, sides = math.max(1, tonumber(n) or 1), math.max(1, tonumber(sides) or 6)
	local sum = tonumber(bonus) or 0

	for _ = 1, n do
		sum = sum + math.random(1, sides)
	end

	return math.max(0, math.floor(sum))
end

local function parseExtraToken(extraId, key)
	extraId = tostring(extraId or "")
	key = tostring(key or "")

	if (key == "") then
		return nil
	end

	return string.match(extraId, key .. ":(%w+)")
end

local function parseCoverExtra(extraId)
	local grade = parseExtraToken(extraId, "cover")

	if (grade) then
		return rpg.NormalizeCoverGrade and rpg.NormalizeCoverGrade(grade) or grade
	end

	return nil
end

--- Strike-only lethal/nonlethal intent from the client toggle (`intent:lethal` / `intent:nonlethal`).
local function parseStrikeIntent(extraId)
	local intent = parseExtraToken(extraId, "intent")

	if (intent == "lethal" or intent == "nonlethal") then
		return intent
	end

	return nil
end

applyDamageToTarget = function(enc, targetEnt, targetC, damage, opts)
	opts = opts or {}

	if (damage <= 0 or !IsValid(targetEnt)) then
		return 0
	end

	-- Helix noclip observer / combat GM mode / possessing staff body.
	if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(targetEnt)) then
		return 0
	end

	if (targetC and targetC.observer == true) then
		return 0
	end

	-- Dead and waiting on Respawn / Permadeath. Further hits must not raise dying.
	if (targetEnt:IsPlayer() and targetEnt:GetNWBool("ixSf2eDeathChoice", false)) then
		return 0
	end

	-- Character Force Award hardness (flat DR; not shield hardness).
	if (targetEnt:IsPlayer() and rpg.GetCharacterHardness) then
		local char = targetEnt:GetCharacter()
		local charHardness = char and rpg.GetCharacterHardness(char) or 0

		if (charHardness > 0) then
			local blocked = math.min(damage, charHardness)

			if (blocked > 0) then
				damage = math.max(0, damage - blocked)
			end
		end
	end

	-- Shield Block reaction: reduce by hardness once while raised.
	if (targetC and targetC.conditions and targetC.conditions.raised_shield and targetC.shieldBlockAvailable != false) then
		local hardness = tonumber(targetC.shieldHardness) or 5
		local blocked = math.min(damage, hardness)

		if (blocked > 0 and (targetC.reaction or (targetC.reactionsRemaining or 0) > 0)) then
			damage = math.max(0, damage - blocked)
			targetC.shieldBlockAvailable = false
			targetC.reaction = false
			targetC.reactionsRemaining = math.max(0, (tonumber(targetC.reactionsRemaining) or 1) - 1)
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Shield Blocks (%d).", combatMsgName(targetC, viewer), blocked)
			end)
		end
	end

	local dealt = damage
	local character = targetEnt:IsPlayer() and targetEnt:GetCharacter() or nil
	local tempHp = 0

	if (character and rpg.GetTempHp) then
		tempHp = rpg.GetTempHp(character)
	elseif (targetC) then
		tempHp = math.max(0, math.floor(tonumber(targetC.tempHp or 0) or 0))
	end

	if (tempHp > 0 and damage > 0) then
		local absorbed = math.min(tempHp, damage)

		tempHp = tempHp - absorbed
		damage = damage - absorbed

		if (character and rpg.SetTempHp) then
			rpg.SetTempHp(character, tempHp)
		end
	end

	if (targetC) then
		targetC.tempHp = tempHp
	end

	local newHp = math.max(0, targetEnt:Health() - damage)
	local wasDying = false
	local nonlethal = opts.nonlethal == true

	if (character) then
		wasDying = (tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0) > 0
	elseif (targetC) then
		wasDying = targetC.downed == true and (tonumber(targetC.dying) or 0) > 0
	end

	if (wasDying) then
		newHp = 0
	end

	targetEnt:SetHealth(newHp)

	if (targetC) then
		targetC.hp = newHp
	end

	damage = dealt

	if (newHp <= 0 or wasDying) then
		rpg.ApplyDying(targetEnt, targetC, {
			critical = opts.critical == true,
			nonlethal = (!wasDying) and nonlethal
		})
	end

	return damage
end

--- End-of-turn persistent damage (DC 15 flat check to remove each effect after it deals damage).
function rpg.TickPersistentDamage(combatant, enc)
	if (!istable(combatant) or !istable(combatant.persistentDamage) or #combatant.persistentDamage < 1) then
		return
	end

	local ent = Entity(combatant.entIndex or 0)

	if (!IsValid(ent)) then
		return
	end

	local remaining = {}

	for _, entry in ipairs(combatant.persistentDamage) do
		local dice = tostring(entry.damage or entry.dice or "")
		local dmgType = tostring(entry.damageType or "bleed")

		if (dice != "") then
			local amount = rollDice(dice)

			if (amount > 0 and enc) then
				amount = applyDamageToTarget(enc, ent, combatant, amount, {nonlethal = false})
			elseif (amount > 0) then
				ent:SetHealth(math.max(0, ent:Health() - amount))
				combatant.hp = ent:Health()
			end

			if (enc and rpg.combat.BroadcastMsg) then
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s takes %d persistent %s.",
						combatMsgName(combatant, viewer), amount, dmgType)
				end)
			end

			local ok, degree, flatRoll = rpg.FlatCheck(15)

			if (enc and rpg.AnnounceCheckResult and ent:IsPlayer()) then
				rpg.AnnounceCheckResult(ent, "persistent damage recovery", flatRoll, flatRoll, 15, degree)
			end

			if (ok) then
				if (enc and rpg.combat.BroadcastMsg) then
					rpg.combat.BroadcastMsg(enc, function(viewer)
						return string.format("%s ends persistent %s.",
							combatMsgName(combatant, viewer), dmgType)
					end)
				end
			else
				remaining[#remaining + 1] = entry
			end
		end
	end

	combatant.persistentDamage = remaining

	if (enc) then
		syncEncounter(enc)
	end
end

--- Apply ITEM.sfOnHit conditions + ITEM.sfPersistentDamage based on degree.
--- opts.kind = "attack" | "save"
function rpg.combat.ApplyWeaponHitEffects(enc, attackerC, targetEnt, targetC, weaponItem, degree, opts)
	opts = opts or {}

	if (!istable(weaponItem) or !istable(targetC)) then
		return
	end

	local kind = opts.kind == "save" and "save" or "attack"
	local notes = {}

	for _, effect in ipairs(rpg.GetWeaponOnHitEffects and rpg.GetWeaponOnHitEffects(weaponItem) or {}) do
		local gate = effect.on or ((kind == "save") and "failure" or "hit")

		if (rpg.EffectGateMatches and rpg.EffectGateMatches(gate, degree, kind)) then
			if (rpg.ApplyCondition) then
				rpg.ApplyCondition(targetC, effect.condition, effect.value)
			end

			local rounds = tonumber(effect.rounds)

			if (rounds and rounds > 0) then
				targetC.conditionRounds = targetC.conditionRounds or {}
				local existing = tonumber(targetC.conditionRounds[effect.condition]) or 0
				targetC.conditionRounds[effect.condition] = math.max(existing, math.floor(rounds))
			end

			notes[#notes + 1] = rpg.FormatOnHitEffectLabel and rpg.FormatOnHitEffectLabel(effect)
				or tostring(effect.condition)
		end
	end

	if (rpg.SyncConditionsToCharacter and targetC.entIndex) then
		rpg.SyncConditionsToCharacter(Entity(targetC.entIndex))
	end

	for _, effect in ipairs(rpg.GetWeaponPersistentDamageEffects and rpg.GetWeaponPersistentDamageEffects(weaponItem) or {}) do
		local gate = effect.on or ((kind == "save") and "failure" or "hit")

		if (rpg.EffectGateMatches and rpg.EffectGateMatches(gate, degree, kind)) then
			if (rpg.AddPersistentDamage) then
				rpg.AddPersistentDamage(targetC, {
					damage = effect.damage,
					damageType = effect.damageType,
					source = weaponItem.uniqueID or weaponItem.name
				})
			end

			notes[#notes + 1] = rpg.FormatPersistentEffectLabel and rpg.FormatPersistentEffectLabel(effect)
				or string.format("persistent %s %s", effect.damage, effect.damageType)
		end
	end

	if (#notes > 0 and enc and rpg.combat.BroadcastMsg) then
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s suffers %s.",
				combatMsgName(targetC, viewer), table.concat(notes, ", "))
		end)
	end
end

--- Sample combatants in a cone (Auto-Fire / cone Area Fire).
--- opts.aimPos overrides the aim entity when the shooter pointed at empty space.
function rpg.combat.CollectConeTargets(enc, originEnt, aimEnt, rangeFeet, coneDeg, opts)
	local list = {}
	opts = opts or {}

	if (!enc or !IsValid(originEnt)) then
		return list
	end

	local origin = originEnt:WorldSpaceCenter()
	local aimPos = isvector(opts.aimPos) and opts.aimPos
		or (IsValid(aimEnt) and aimEnt:WorldSpaceCenter())
		or (origin + originEnt:GetForward() * 64)
	local forward = aimPos - origin

	if (forward:LengthSqr() < 1) then
		forward = originEnt:GetForward()
	end

	forward:Normalize()
	local maxDist = rpg.FeetToUnits and rpg.FeetToUnits(rangeFeet or 30) or ((rangeFeet or 30) * (rpg.UNITS_PER_FOOT or 12))

	for idx, c in pairs(enc.combatants) do
		if (c.left or c.downed or c.observer or c.entIndex == originEnt:EntIndex()) then
			continue
		end

		local ent = Entity(idx)

		if (!IsValid(ent)) then
			continue
		end

		if (rpg.combat.IsPointInCone and rpg.combat.IsPointInCone(origin, forward, ent:WorldSpaceCenter(), maxDist, coneDeg)) then
			list[#list + 1] = {ent = ent, combatant = c}
		end
	end

	return list
end

--- Burst / thrown Area Fire: everyone within burstFeet of centerPos (horizontal).
--- opts.includeOrigin = true to allow the thrower to be hit if they stand in the blast.
function rpg.combat.CollectBurstTargets(enc, originEnt, centerPos, burstFeet, opts)
	local list = {}
	opts = opts or {}

	if (!enc or !isvector(centerPos)) then
		return list
	end

	local maxDist = rpg.FeetToUnits and rpg.FeetToUnits(burstFeet or 5) or ((burstFeet or 5) * (rpg.UNITS_PER_FOOT or 12))
	local originIdx = IsValid(originEnt) and originEnt:EntIndex() or -1

	for idx, c in pairs(enc.combatants) do
		if (c.left or c.downed or c.observer) then
			continue
		end

		if (c.entIndex == originIdx and opts.includeOrigin != true) then
			continue
		end

		local ent = Entity(idx)

		if (!IsValid(ent)) then
			continue
		end

		local pos = ent:WorldSpaceCenter()
		local dx, dy = pos.x - centerPos.x, pos.y - centerPos.y

		if ((dx * dx + dy * dy) <= (maxDist * maxDist)) then
			list[#list + 1] = {ent = ent, combatant = c}
		end
	end

	return list
end

function rpg.combat.GetAreaFireDC(attackerC, weaponItem)
	local attacker = Entity(attackerC.entIndex)
	local atkChar = IsValid(attacker) and attacker:IsPlayer() and attacker:GetCharacter() or nil
	local tracking = 0

	if (weaponItem and rpg.GetWeaponTrackingBonus) then
		tracking = rpg.GetWeaponTrackingBonus(weaponItem) or 0
	end

	if (atkChar and rpg.GetClassDC) then
		return rpg.GetClassDC(atkChar) + tracking
	end

	return 10 + (attackerC.perception or 4) + tracking
end

--- Resolve Area Fire / Auto-Fire / Spray. coverGrade applies to Reflex.
--- opts.assault / opts.spray = Assault Spray (1 action, 1/3 range, DC−2, MAP on DC, no crit dmg, 4 ammo/target).
function rpg.combat.ResolveAreaFire(enc, attackerC, aimEnt, weaponItem, opts)
	opts = opts or {}

	if (!enc or !attackerC) then
		return false, "bad"
	end

	if (weaponItem and rpg.ResolveItemSfSource) then
		weaponItem = rpg.ResolveItemSfSource(weaponItem)
	end

	if (weaponItem and rpg.ResolveWeaponCombatItem) then
		weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
	end

	if (rpg.IsAreaOnlyWeapon and rpg.IsAreaOnlyWeapon(weaponItem) == false and opts.requireArea) then
		return false, "not area"
	end

	local attacker = Entity(attackerC.entIndex)
	local isAssault = opts.assault == true or opts.spray == true
	local isAuto = opts.autoFire == true and !isAssault
	local actionCost = math.max(1, math.floor(tonumber(opts.actionCost) or (isAssault and 1 or 2)))
	-- Assault applies current MAP to DC before this action generates MAP.
	local mapPen = (isAssault and rpg.combat.MapPenalty and rpg.combat.MapPenalty(attackerC, weaponItem)) or 0

	local coneMode = isAssault and "assault" or (isAuto and "auto" or "area")
	local coneRange, defaultCone = 30, 90

	if (rpg.combat.GetFireConeParams) then
		coneRange, defaultCone = rpg.combat.GetFireConeParams(weaponItem, coneMode)
	else
		local rangeFeet = tonumber(weaponItem and weaponItem.sfRange) or 30

		if (isAssault) then
			coneRange = math.max(5, math.floor(rangeFeet / 3))
		elseif (isAuto) then
			coneRange = math.max(5, math.floor(rangeFeet * 0.5))
		else
			coneRange = rangeFeet
		end

		defaultCone = 90
	end

	local dmgDice = (weaponItem and weaponItem.sfDamage) or "1d6"
	local dmgType = (weaponItem and weaponItem.sfDamageType) or "damage"
	local damageParts = nil

	if (rpg.GetWeaponDamageParts) then
		damageParts = rpg.GetWeaponDamageParts(weaponItem, {
			damage = dmgDice,
			damageType = dmgType,
			mode = "ranged",
			applyGrade = true
		})
		dmgDice = damageParts[1] and damageParts[1].dice or dmgDice
		dmgType = damageParts[1] and damageParts[1].damageType or dmgType
	elseif (weaponItem and rpg.ApplyGradeDamageDice) then
		dmgDice = rpg.ApplyGradeDamageDice(dmgDice, weaponItem)
	end

	local dc = rpg.combat.GetAreaFireDC(attackerC, weaponItem)

	if (isAssault) then
		dc = dc - 2 + (tonumber(mapPen) or 0)
	end

	-- Kickback: Area Fire / Spray / Auto-Fire have no attack roll, so the Strength
	-- malus hits the save DC instead (same N as the Strike penalty).
	if (weaponItem and rpg.GetWeaponKickback and IsValid(attacker) and attacker:IsPlayer() and attacker:GetCharacter()) then
		local strMod = rpg.GetAttributeModifier(attacker:GetCharacter(), "str") or 0
		local _, kickPen = rpg.GetWeaponKickback(weaponItem, strMod)

		if ((tonumber(kickPen) or 0) > 0) then
			dc = dc - kickPen
		end
	end

	local burstMode = opts.burst == true
		or (!isAuto and !isAssault and rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem))
	local actionLabel = isAssault and "Spray"
		or (isAuto and "Auto-Fire"
		or ((burstMode and rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem)) and "Throw" or "Area Fire"))
	local targets = {}

	if (burstMode) then
		local throwRange = coneRange
		local burstFeet = tonumber(opts.burstFeet)
			or (rpg.GetWeaponBurstRadiusFeet and rpg.GetWeaponBurstRadiusFeet(weaponItem))
			or 5
		local originPos = IsValid(attacker) and attacker:GetPos() or vector_origin
		local center = isvector(opts.aimPos) and opts.aimPos
			or (IsValid(aimEnt) and aimEnt:WorldSpaceCenter())
			or (originPos + (IsValid(attacker) and attacker:GetForward() or Vector(1, 0, 0)) * 64)

		-- Clamp the impact point to the first range increment (throw / blast placement range).
		local maxThrow = rpg.FeetToUnits and rpg.FeetToUnits(throwRange) or (throwRange * (rpg.UNITS_PER_FOOT or 12))
		local delta = Vector(center.x - originPos.x, center.y - originPos.y, 0)
		local dist2d = delta:Length()

		if (dist2d > maxThrow and dist2d > 1) then
			delta:Normalize()
			center = Vector(originPos.x + delta.x * maxThrow, originPos.y + delta.y * maxThrow, center.z)
		end

		-- Grenades / burst: hit everyone in the blast, including the thrower and allies.
		targets = rpg.combat.CollectBurstTargets(enc, attacker, center, burstFeet, {
			includeOrigin = opts.includeOrigin != false
		})
	else
		-- Auto-Fire / cone Area Fire: all combatants in the cone (friendlies included).
		targets = rpg.combat.CollectConeTargets(enc, attacker, aimEnt, coneRange, opts.coneDeg or defaultCone, {
			aimPos = opts.aimPos,
			includeFriendlies = true
		})
	end

	if (#targets == 0 and IsValid(aimEnt)) then
		local tC = enc.combatants[aimEnt:EntIndex()]

		if (tC) then
			targets[1] = {ent = aimEnt, combatant = tC}
		end
	end

	local shotCount = #targets
	local ammoCost = 1

	if (isAssault) then
		shotCount = rpg.GetSimulatedShotCount and rpg.GetSimulatedShotCount(weaponItem, "assault", #targets, attackerC) or math.max(4, #targets * 4)
		ammoCost = shotCount
	elseif (isAuto) then
		shotCount = rpg.GetSimulatedShotCount and rpg.GetSimulatedShotCount(weaponItem, "automatic", #targets, attackerC) or math.max(2, #targets * 2)
		ammoCost = shotCount
	else
		ammoCost = rpg.GetAreaFireAmmoCost and rpg.GetAreaFireAmmoCost(weaponItem, attackerC) or 1
		shotCount = rpg.GetSimulatedShotCount and rpg.GetSimulatedShotCount(weaponItem, "area", #targets, attackerC) or ammoCost
	end

	ammoCost = math.max(0, math.floor(tonumber(ammoCost) or 0))

	if (ammoCost > 0 and rpg.CanExpendWeaponAmmo) then
		local canAmmo, ammoErr = rpg.CanExpendWeaponAmmo(attacker, weaponItem, ammoCost)

		if (!canAmmo) then
			if (IsValid(attacker) and attacker:IsPlayer()) then
				attacker:Notify(ammoErr or "Not enough ammo loaded.")
			end

			return false, "no ammo"
		end
	end

	if (!rpg.combat.SpendAction(attackerC, actionCost, true)) then
		return false, "no actions"
	end

	if (ammoCost > 0 and rpg.TryConsumeWeaponInjection) then
		rpg.TryConsumeWeaponInjection(weaponItem, ammoCost)
	end

	if (ammoCost > 0 and !rpg.TryExpendMagazine(attacker, weaponItem, ammoCost)) then
		-- Spend already happened; still abort the shot resolution.
		if (IsValid(attacker) and attacker:IsPlayer()) then
			attacker:Notify("Not enough ammo loaded.")
		end

		return false, "no ammo"
	end

	local usesFallback = rpg.UsesFallbackStrikeSound and rpg.UsesFallbackStrikeSound(weaponItem, attackerC, attacker)

	if (!usesFallback) then
		rpg.EmitWeaponStrikeSound(attacker, weaponItem, attackerC, true, shotCount)
	end

	local coverGrade = opts.coverGrade or "none"
	local state = {
		outcomeIndex = 0,
		boostApplied = false,
		resolved = 0,
		hit = 0,
		miss = 0,
		totalDamage = 0,
		detailLines = {}
	}

	-- Stagger resolution, but cap total wall-clock so 50-target Titan bursts don't melt the net.
	local targetCount = #targets
	local maxBurstSeconds = 1.35
	local stepDelay = 0.05

	if (targetCount > 1) then
		stepDelay = math.Clamp(maxBurstSeconds / math.max(targetCount - 1, 1), 0.02, 0.08)
	end

	-- Full WriteTable syncs + chat per target caused reliable buffer overflow (~8MB out).
	local syncEvery = (targetCount >= 24 and 10) or (targetCount >= 12 and 6) or (targetCount >= 5 and 3) or 1
	local detailChat = targetCount <= 8

	local function finishAreaFire()
		if (usesFallback and state.outcomeIndex == 0 and IsValid(attacker)) then
			rpg.EmitStrikeOutcomeSound(attacker, 1, 0)
		end

		-- Consumable thrown grenades: remove after the Throw resolves.
		if (burstMode and IsValid(attacker) and attacker:IsPlayer() and istable(weaponItem)) then
			if (weaponItem.ixSingleUseThrowable or weaponItem.sfGrenade or weaponItem.isGrenade) then
				local wep = attacker:GetActiveWeapon()

				if (IsValid(wep) and weaponItem.Remove) then
					local class = wep:GetClass()

					weaponItem:Remove()

					if (isstring(class) and class != "" and IsValid(attacker:GetWeapon(class))) then
						attacker:StripWeapon(class)
					end
				elseif (weaponItem.Remove) then
					weaponItem:Remove()
				end
			end
		end

		if (targetCount > 1) then
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format(
					"%s %s (%d targets): %d hit / %d resisted, %d total dmg (%d ammo).",
					combatMsgName(attackerC, viewer),
					actionLabel,
					state.resolved,
					state.hit,
					state.miss,
					state.totalDamage,
					ammoCost
				)
			end)
		end

		if (enc and enc.status != rpg.COMBAT_STATUS.ENDED) then
			syncEncounter(enc)
		end
	end

	local function resolveOneTarget(entry, index)
		if (!enc or enc.status == rpg.COMBAT_STATUS.ENDED or !istable(entry)) then
			return
		end

		local targetEnt, targetC = entry.ent, entry.combatant

		if (!IsValid(targetEnt) or !istable(targetC) or targetC.left) then
			return
		end

		-- Refresh live combatant row in case of mid-burst updates.
		targetC = enc.combatants[targetEnt:EntIndex()] or targetC

		if (!istable(targetC) or targetC.left or targetC.downed or targetC.observer) then
			return
		end

		if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(targetEnt)) then
			return
		end

		local refMod = 4

		if (targetEnt:IsPlayer() and targetEnt:GetCharacter()) then
			refMod = rpg.GetSaveModifier(targetEnt:GetCharacter(), "ref")
		elseif (targetC and targetC.isCent) then
			refMod = math.floor((targetC.perception or 4) * 0.5)
		end

		local coverBonus = 0

		if (targetC and targetC.tookCoverThisCombat) then
			local grade = coverGrade

			if (attackerC.aimCoverStep) then
				grade = rpg.WorsenCoverGrade(grade)
			end

			coverBonus = rpg.CoverBonus(grade)
		end

		local shieldBonus = 0

		if (targetC and targetC.conditions and targetC.conditions.raised_shield) then
			shieldBonus = tonumber(targetC.shieldAcBonus) or 2
		end

		local circ = select(2, rpg.SumBonuses({circumstance = {coverBonus, shieldBonus}}))
		local statusPen = rpg.GetStatusPenalty and rpg.GetStatusPenalty(targetC) or 0
		local roll = math.random(1, 20)
		local total = roll + refMod + statusPen
		local saveDc = dc + circ
		local degree = rpg.DegreeOfSuccess(roll, total, saveDc)

		if (rpg.AnnounceCheckResult and IsValid(targetEnt) and targetEnt:IsPlayer()) then
			rpg.AnnounceCheckResult(targetEnt, "Reflex save", roll, total, saveDc, degree)
		end

		local damage = 0
		local dmgChunks = nil

		local function rollAreaDamage(partsOverride)
			local parts = partsOverride or damageParts

			if (parts and rpg.RollDamageParts) then
				return rpg.RollDamageParts(parts, rollDice)
			end

			local amount = rollDice(dmgDice)

			return amount, {{damageType = dmgType, amount = amount, primary = true}}, {[dmgType] = amount}
		end

		local critHit = degree <= 0 and !isAssault
		local fatalParts = nil

		if (critHit and rpg.GetWeaponDeadlyFatal and rpg.ApplyFatalDice) then
			local _, fatalExpr = rpg.GetWeaponDeadlyFatal(weaponItem)

			if (fatalExpr) then
				fatalParts = rpg.ApplyFatalDice(damageParts, fatalExpr, dmgType)
			end
		end

		if (degree <= 1) then
			damage, dmgChunks = rollAreaDamage(fatalParts)

			if (critHit) then
				damage = damage * 2

				if (istable(dmgChunks)) then
					for _, chunk in ipairs(dmgChunks) do
						chunk.amount = chunk.amount * 2
					end
				end

				if (rpg.GetWeaponDeadlyFatal) then
					local deadlyExpr = rpg.GetWeaponDeadlyFatal(weaponItem)

					if (deadlyExpr) then
						damage = damage + rollDice(deadlyExpr)
					end
				end
			end
		elseif (degree == 2) then
			damage, dmgChunks = rollAreaDamage()
			damage = math.floor(damage / 2)

			if (istable(dmgChunks)) then
				for _, chunk in ipairs(dmgChunks) do
					chunk.amount = math.floor(chunk.amount / 2)
				end
			end
		end

		if (damage > 0 and rpg.GetWeaponKickback) then
			local strMod = 0

			if (IsValid(attacker) and attacker:IsPlayer() and attacker:GetCharacter()) then
				strMod = rpg.GetAttributeModifier(attacker:GetCharacter(), "str") or 0
			end

			local kickDmg = select(1, rpg.GetWeaponKickback(weaponItem, strMod))

			if ((tonumber(kickDmg) or 0) > 0) then
				damage = damage + kickDmg
			end
		end

		if (damage > 0 and rpg.GetWeaponRazingBonus) then
			damage = damage + (rpg.GetWeaponRazingBonus(weaponItem, targetEnt) or 0)
		end

		if (!state.boostApplied and damage > 0 and rpg.GetActiveWeaponBoost) then
			local boostDie, boostCount = rpg.GetActiveWeaponBoost(weaponItem, attackerC)

			if (boostDie and (tonumber(boostCount) or 0) > 0) then
				local boostTotal = 0

				for _ = 1, math.max(1, math.floor(tonumber(boostCount) or 1)) do
					boostTotal = boostTotal + rollDice(boostDie)
				end

				damage = damage + boostTotal
				state.boostApplied = true

				if (rpg.ClearWeaponBoost) then
					rpg.ClearWeaponBoost(weaponItem, attackerC)
				end
			end
		end

		damage = applyDamageToTarget(enc, targetEnt, targetC, damage, {
			nonlethal = rpg.IsNonlethalWeapon and rpg.IsNonlethalWeapon(weaponItem)
		})

		if (rpg.combat.ApplyWeaponHitEffects) then
			rpg.combat.ApplyWeaponHitEffects(enc, attackerC, targetEnt, targetC, weaponItem, degree, {
				kind = "save"
			})
		end

		if (usesFallback) then
			local heardDegree = (isAssault and degree <= 0) and 1 or degree
			rpg.EmitStrikeOutcomeSound(attacker, 3 - heardDegree, 0)
			state.outcomeIndex = state.outcomeIndex + 1
		end

		state.resolved = state.resolved + 1
		state.totalDamage = state.totalDamage + math.max(0, math.floor(tonumber(damage) or 0))

		if (damage > 0) then
			state.hit = state.hit + 1
		else
			state.miss = state.miss + 1
		end

		local dmgText = rpg.FormatDamageBreakdown and rpg.FormatDamageBreakdown(damage, dmgChunks, dmgType)
			or string.format("%d dmg", damage)

		if (detailChat) then
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s %s vs %s: Reflex %d vs DC %d is a %s (%s)%s",
					combatMsgName(attackerC, viewer),
					actionLabel,
					combatMsgName(targetC, viewer),
					total, saveDc, rpg.DEGREE_NAMES[degree] or "?", dmgText,
					(targetC and targetC.tookCoverThisCombat) and string.format(" [cover %s]", rpg.CoverLabel(coverGrade)) or "")
			end)
		end

		-- Throttled mid-burst sync (skip admin index spam). Final sync is full.
		if (index % syncEvery == 0 and index < targetCount) then
			syncEncounter(enc, {skipIndex = true})
		end
	end

	if (targetCount <= 0) then
		finishAreaFire()

		return true
	end

	if (targetCount == 1) then
		resolveOneTarget(targets[1], 1)
		finishAreaFire()

		return true
	end

	for index, entry in ipairs(targets) do
		local delay = (index - 1) * stepDelay

		timer.Simple(delay, function()
			resolveOneTarget(entry, index)

			if (index >= targetCount) then
				finishAreaFire()
			end
		end)
	end

	return true
end

--- Resolve a Strike vs AC. opts.coverGrade = attacker-ruled cover; opts.spendCost overrides action cost.
function rpg.combat.ResolveStrike(enc, attackerC, targetEnt, weaponItem, opts)
	opts = opts or {}

	if (!enc or !attackerC or !IsValid(targetEnt)) then
		return false, "bad target"
	end

	if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(targetEnt)) then
		return false, "untargetable"
	end

	local earlyTargetC = enc.combatants[targetEnt:EntIndex()]

	if (earlyTargetC and earlyTargetC.observer == true) then
		return false, "observer"
	end

	if (weaponItem and rpg.ResolveItemSfSource) then
		weaponItem = rpg.ResolveItemSfSource(weaponItem)
	end

	if (weaponItem and rpg.ResolveWeaponCombatItem) then
		weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
	end

	local attacker = Entity(attackerC.entIndex)
	local atkChar = IsValid(attacker) and attacker:IsPlayer() and attacker:GetCharacter() or nil

	-- Empty hands: ancestry-based fist (Organic 1d4 Agile/Finesse/Nonlethal, Inorganic 1d6 Parry/Finesse).
	if (!weaponItem and rpg.GetUnarmedWeaponItem) then
		weaponItem = rpg.GetUnarmedWeaponItem(atkChar, {
			isCent = attackerC.isCent == true,
		})
	end

	local dexOrStr = 0
	local prof = 0
	local level = 1
	local itemBonus = 0
	local dmgDice = "1d6"
	local dmgType = "piercing"
	local rangeFeet = 30
	local isMelee = false
	local attackPenalty = 0
	local strikeProfile = rpg.GetWeaponStrikeProfile and rpg.GetWeaponStrikeProfile(weaponItem) or nil
	local weaponKey = weaponItem and (weaponItem.uniqueID or weaponItem.class or tostring(weaponItem)) or "unarmed"

	local damageParts = nil

	if (strikeProfile) then
		if (strikeProfile.mode == "blocked_area" and !opts.allowAreaStrike) then
			return false, "use area fire"
		end

		dmgDice = strikeProfile.damage or "1d6"
		dmgType = strikeProfile.damageType or "piercing"
		isMelee = strikeProfile.isMelee == true
		rangeFeet = isMelee and (strikeProfile.reachFeet or 5) or (strikeProfile.rangeFeet or 30)
		attackPenalty = tonumber(strikeProfile.attackPenalty) or 0
	end

	if (weaponItem) then
		local skipGrade = (strikeProfile and strikeProfile.improvised == true)
			or (rpg.IsUnarmedWeaponItem and rpg.IsUnarmedWeaponItem(weaponItem))

		if (rpg.GetWeaponDamageParts) then
			damageParts = rpg.GetWeaponDamageParts(weaponItem, {
				damage = dmgDice,
				damageType = dmgType,
				mode = (strikeProfile and strikeProfile.mode) or (isMelee and "melee" or "ranged"),
				improvised = strikeProfile and strikeProfile.improvised == true,
				applyGrade = !skipGrade
			})
			dmgDice = damageParts[1] and damageParts[1].dice or dmgDice
			dmgType = damageParts[1] and damageParts[1].damageType or dmgType
		elseif (rpg.ApplyGradeDamageDice and !skipGrade) then
			dmgDice = rpg.ApplyGradeDamageDice(dmgDice, weaponItem)
		end

		local cat = weaponItem.sfCategory or "martial"

		if (rpg.GetWeaponTrackingBonus) then
			itemBonus = rpg.GetWeaponTrackingBonus(weaponItem) or 0
		else
			itemBonus = tonumber(weaponItem.sfAttackBonus or weaponItem.sfAttackMod or weaponItem.sfToHitBonus) or 0
		end

		if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "tracking") and itemBonus <= 0) then
			itemBonus = math.max(itemBonus, 1)
		end

		if (atkChar) then
			level = rpg.GetLevel(atkChar)
			prof = rpg.ProficiencyBonus(level, rpg.GetWeaponProfRank(atkChar, cat))

			if (isMelee and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "finesse")) then
				dexOrStr = math.max(rpg.GetAttributeModifier(atkChar, "str"), rpg.GetAttributeModifier(atkChar, "dex"))
			elseif (isMelee) then
				dexOrStr = rpg.GetAttributeModifier(atkChar, "str")
			else
				dexOrStr = rpg.GetAttributeModifier(atkChar, "dex")
			end
		elseif (attackerC.isCent and IsValid(attacker) and attacker.GetCombatSheet) then
			local sheet = attacker:GetCombatSheet()
			dexOrStr = sheet.attackMod or 4
			prof = 0
			level = sheet.level or 1
		end
	elseif (attackerC.isCent and IsValid(attacker) and attacker.GetCombatSheet) then
		local sheet = attacker:GetCombatSheet()
		dexOrStr = sheet.attackMod or 4
		prof = 0
		level = sheet.level or 1
		isMelee = true
		dmgDice = "1d6"
	elseif (atkChar) then
		level = rpg.GetLevel(atkChar)
		dexOrStr = rpg.GetAttributeModifier(atkChar, "str")
		prof = rpg.ProficiencyBonus(level, rpg.GetWeaponProfRank(atkChar, "unarmed"))
		isMelee = true
	end

	-- Area-only weapons cannot Strike normally (throw-burst uses Improvised Strike instead).
	if (weaponItem and rpg.IsAreaOnlyWeapon and rpg.IsAreaOnlyWeapon(weaponItem)
		and !(rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem))
		and !opts.allowAreaStrike) then
		return false, "use area fire"
	end

	if (weaponItem and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "unwieldy")) then
		attackerC.struckWeapons = attackerC.struckWeapons or {}

		if (attackerC.struckWeapons[weaponKey]) then
			if (IsValid(attacker) and attacker:IsPlayer()) then
				attacker:Notify("Unwieldy: you already Struck with that weapon this turn.")
			end

			return false, "unwieldy"
		end
	end

	local targetC = enc.combatants[targetEnt:EntIndex()]
	local detection = rpg.GetDetection and rpg.GetDetection(targetC) or "observed"

	if (isMelee and IsValid(attacker)) then
		local reach = (strikeProfile and strikeProfile.reachFeet)
			or (rpg.GetWeaponReachFeet and rpg.GetWeaponReachFeet(weaponItem))
			or 5

		reach = math.max(1, tonumber(reach) or 5)

		local dist = attacker:WorldSpaceCenter():Distance(targetEnt:WorldSpaceCenter())
		local limit = (rpg.FeetToUnits and rpg.FeetToUnits(reach) or (reach * 12)) + 48

		if (dist > limit) then
			if (attacker:IsPlayer()) then
				attacker:Notify(string.format("Out of melee reach (%d ft; this weapon reaches %d ft).",
					math.ceil((rpg.UnitsToFeet and rpg.UnitsToFeet(dist) or dist / 12)), reach))
			end

			return false, "out of reach"
		end
	end

	if (detection == "undetected" or detection == "unnoticed") then
		if (IsValid(attacker) and attacker:IsPlayer()) then
			attacker:Notify("You cannot freely target an undetected creature. Seek first.")
		end

		return false, "undetected"
	end

	if (detection == "hidden" or (targetC and targetC.conditions and targetC.conditions.concealed)) then
		local ok, flatDegree, flatRoll = rpg.FlatCheck(5)

		if (rpg.AnnounceCheckResult) then
			rpg.AnnounceCheckResult((opts and opts.speaker) or attacker, "concealment flat check", flatRoll, flatRoll, 5, flatDegree)
		end

		if (!ok) then
			if (!opts.skipSpend and !rpg.combat.SpendAction(attackerC, opts.spendCost or 1, true)) then
				return false, "no actions"
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s loses %s in concealment (flat check failed).",
					combatMsgName(attackerC, viewer), targetC and combatMsgName(targetC, viewer) or "the target")
			end)
			syncEncounter(enc)

			return true, 1, 0
		end
	end

	local spendCost = opts.spendCost or 1
	-- No expend trait / sfExpend → 0 (unarmed and undeclared weapons do not spend ammo).
	local strikeAmmo = rpg.GetWeaponExpend and rpg.GetWeaponExpend(weaponItem) or 0
	strikeAmmo = math.max(0, math.floor(tonumber(strikeAmmo) or 0))

	if (strikeAmmo > 0 and rpg.CanExpendWeaponAmmo) then
		local canAmmo, ammoErr = rpg.CanExpendWeaponAmmo(attacker, weaponItem, strikeAmmo)

		if (!canAmmo) then
			if (IsValid(attacker) and attacker:IsPlayer()) then
				attacker:Notify(ammoErr or "Not enough ammo loaded.")
			end

			return false, "no ammo"
		end
	end

	if (!opts.skipSpend and !rpg.combat.SpendAction(attackerC, spendCost, opts.generatesMap != false)) then
		return false, "no actions"
	end

	local strikeShots = rpg.GetSimulatedShotCount and rpg.GetSimulatedShotCount(weaponItem, "strike", 1, attackerC) or strikeAmmo

	if (strikeAmmo > 0 and rpg.TryConsumeWeaponInjection) then
		rpg.TryConsumeWeaponInjection(weaponItem, strikeAmmo)
	end

	if (strikeAmmo > 0 and !rpg.TryExpendMagazine(attacker, weaponItem, strikeAmmo)) then
		if (IsValid(attacker) and attacker:IsPlayer()) then
			attacker:Notify("Not enough ammo loaded.")
		end

		return false, "no ammo"
	end

	if (weaponItem and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "unwieldy")) then
		attackerC.struckWeapons = attackerC.struckWeapons or {}
		attackerC.struckWeapons[weaponKey] = true
	end

	local map = rpg.combat.MapPenalty(attackerC, weaponItem)
	local statusPen = rpg.GetStatusPenalty and rpg.GetStatusPenalty(attackerC) or 0
	local aimCirc = tonumber(attackerC.aimBonus) or 0
	local weaponNonlethal = rpg.IsNonlethalWeapon and rpg.IsNonlethalWeapon(weaponItem) == true
	local strikeIntent = opts.strikeIntent
	local wantNonlethal

	if (strikeIntent == "nonlethal") then
		wantNonlethal = true
	elseif (strikeIntent == "lethal") then
		wantNonlethal = false
	else
		-- No client intent: follow the weapon's default (nonlethal trait or lethal).
		wantNonlethal = weaponNonlethal
	end

	-- Attacking nonlethally with a lethal weapon, or lethally with a nonlethal weapon: –2 circumstance.
	local intentPenalty = (wantNonlethal != weaponNonlethal) and -2 or 0
	local kickbackDmg, kickbackPen = 0, 0

	if (weaponItem and rpg.GetWeaponKickback) then
		local strMod = atkChar and rpg.GetAttributeModifier(atkChar, "str") or 0
		kickbackDmg, kickbackPen = rpg.GetWeaponKickback(weaponItem, strMod)
	end

	-- Sweep: +1 circumstance if you already attacked a different creature with this weapon this turn.
	local sweepBonus = 0

	if (weaponItem and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "sweep") and IsValid(targetEnt)) then
		attackerC.sweepTargets = attackerC.sweepTargets or {}
		local prior = attackerC.sweepTargets[weaponKey]

		if (istable(prior)) then
			for _, entIdx in ipairs(prior) do
				if (entIdx != targetEnt:EntIndex()) then
					sweepBonus = 1
					break
				end
			end
		end
	end

	-- Backswing: after a miss with this weapon on your turn, +1 to the next attack with it.
	local backswingBonus = 0

	if (weaponItem and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "backswing")
		and attackerC.backswingReady and attackerC.backswingReady[weaponKey]) then
		backswingBonus = 1
	end

	local roll = math.random(1, 20)
	local bonusTotal = rpg.SumBonuses({
		circumstance = {aimCirc, intentPenalty, -kickbackPen, sweepBonus, backswingBonus},
		status = {statusPen},
		item = {itemBonus}
	})
	local total = roll + dexOrStr + prof + bonusTotal + map + attackPenalty

	local acContext = {
		combatant = targetC,
		isMelee = isMelee,
		coverBonus = 0
	}

	if (!isMelee and IsValid(attacker)) then
		local dist = attacker:GetPos():Distance(targetEnt:GetPos())
		local feet = rpg.UnitsToFeet(dist)

		if (feet > rangeFeet) then
			local increments = math.floor(feet / rangeFeet)
			total = total - (2 * increments)
		end

		local volleyFeet = rpg.GetWeaponVolleyFeet and rpg.GetWeaponVolleyFeet(weaponItem)

		if (volleyFeet and feet < volleyFeet) then
			total = total - 2
		end
	end

	-- Foundry-style cover: only if target Took Cover this combat; attacker supplies grade.
	local coverGrade = opts.coverGrade or "none"
	local claimed = (targetC and targetC.coverClaimed) or "none"

	if (targetC and targetC.tookCoverThisCombat) then
		if (attackerC.aimCoverStep) then
			coverGrade = rpg.WorsenCoverGrade(coverGrade)
		end
	else
		coverGrade = "none"
	end

	local coverBonus = rpg.CoverBonus and rpg.CoverBonus(coverGrade) or 0
	acContext.coverBonus = coverBonus

	local ac = (targetC and targetC.ac) or 10

	if (targetEnt:IsPlayer() and targetEnt:GetCharacter()) then
		ac = rpg.GetArmorClass(targetEnt:GetCharacter(), acContext)
	else
		ac = ac + rpg.GetAcModifierTotal(nil, acContext)
	end

	if (rpg.HasCondition and rpg.HasCondition(attackerC, "prone")) then
		total = total - 2
	end

	-- Clear Aim after the Strike it boosts.
	if (attackerC.aimBonus) then
		attackerC.aimBonus = nil
		attackerC.aimCoverStep = nil
	end

	local degree = rpg.DegreeOfSuccess(roll, total, ac)

	if (rpg.AnnounceCheckResult) then
		local speaker = (opts and opts.speaker) or attacker

		rpg.AnnounceCheckResult(speaker, isMelee and "melee strike" or "ranged strike", roll, total, ac, degree)
	end

	local hit = degree >= 2
	local damage = 0
	local dmgChunks = nil
	local critical = degree >= 3

	-- Track Sweep / Backswing / Forceful state for this weapon this turn.
	if (weaponItem and IsValid(targetEnt)) then
		if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "sweep")) then
			attackerC.sweepTargets = attackerC.sweepTargets or {}
			attackerC.sweepTargets[weaponKey] = attackerC.sweepTargets[weaponKey] or {}
			attackerC.sweepTargets[weaponKey][#attackerC.sweepTargets[weaponKey] + 1] = targetEnt:EntIndex()
		end

		attackerC.forcefulStrikes = attackerC.forcefulStrikes or {}
		attackerC.forcefulStrikes[weaponKey] = (tonumber(attackerC.forcefulStrikes[weaponKey]) or 0) + 1

		if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "backswing")) then
			attackerC.backswingReady = attackerC.backswingReady or {}

			if (hit) then
				attackerC.backswingReady[weaponKey] = nil
			else
				attackerC.backswingReady[weaponKey] = true
			end
		end
	end

	if (hit) then
		local function rollStrikeWeaponDamage(partsOverride)
			if (partsOverride and rpg.RollDamageParts) then
				return rpg.RollDamageParts(partsOverride, rollDice)
			end

			if (damageParts and rpg.RollDamageParts) then
				return rpg.RollDamageParts(damageParts, rollDice)
			end

			local amount = rollDice(dmgDice)

			return amount, {{damageType = dmgType, amount = amount, primary = true}}, {[dmgType] = amount}
		end

		local deadly, fatal = nil, nil

		if (critical and rpg.GetWeaponDeadlyFatal) then
			deadly, fatal = rpg.GetWeaponDeadlyFatal(weaponItem)
		end

		if (fatal and rpg.ApplyFatalDice) then
			-- Resize the weapon dice to the fatal die and add one extra die, then the crit double applies.
			local baseParts = damageParts or {
				{dice = dmgDice, damageType = dmgType, primary = true, scaleWithGrade = false}
			}

			damage, dmgChunks = rollStrikeWeaponDamage(rpg.ApplyFatalDice(baseParts, fatal, dmgType))
		else
			damage, dmgChunks = rollStrikeWeaponDamage()
		end

		if (isMelee and atkChar) then
			damage = damage + rpg.GetAttributeModifier(atkChar, "str")
		end

		-- Kickback: flat bonus damage on every hit.
		if ((tonumber(kickbackDmg) or 0) > 0) then
			damage = damage + kickbackDmg
		end

		-- Forceful: 2nd Strike +1 weapon die, 3rd+ Strikes +2 weapon dice (same size as primary).
		if (weaponItem and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "forceful")) then
			local strikeN = tonumber(attackerC.forcefulStrikes and attackerC.forcefulStrikes[weaponKey]) or 1
			local dieSides = string.match(tostring(dmgDice or ""), "d(%d+)")
			local extraDice = (strikeN >= 3) and 2 or ((strikeN >= 2) and 1 or 0)

			if (extraDice > 0 and dieSides) then
				damage = damage + rollDice(extraDice .. "d" .. dieSides)
			end
		end

		-- Power Strike / Vicious Swing: extra weapon dice before crit doubling.
		local powerExtra = math.max(0, math.floor(tonumber(opts.extraWeaponDice) or 0))

		if (powerExtra > 0) then
			local dieSides = string.match(tostring(dmgDice or ""), "d(%d+)")

			if (dieSides) then
				damage = damage + rollDice(powerExtra .. "d" .. dieSides)
			end
		end

		-- Backstabber: +1 precision (+2 if tracking +3) vs off-guard.
		if (weaponItem and rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "backstabber")
			and targetC and rpg.HasCondition and rpg.HasCondition(targetC, "off_guard")) then
			local precision = 1

			if (rpg.WeaponHasTrait(weaponItem, "tracking")) then
				-- Tracking +3 weapons bump backstabber precision (SF2e).
				local trackBonus = tonumber(itemBonus) or 0

				if (trackBonus >= 3) then
					precision = 2
				end
			end

			damage = damage + precision
		end

		-- Razing: extra damage vs objects / structures / vehicles.
		if (rpg.GetWeaponRazingBonus) then
			damage = damage + (rpg.GetWeaponRazingBonus(weaponItem, targetEnt) or 0)
		end

		-- Soldier Primary Target precision (first Strike of the fight).
		if (atkChar and !attackerC.primaryTargetUsed) then
			local classDef = rpg.GetClassDef and rpg.GetClassDef(atkChar)

			if (classDef and classDef.sf2eId == "soldier") then
				local prec = rollDice("1d6")
				local lvl = rpg.GetLevel(atkChar)

				if (lvl >= 17) then
					prec = rollDice("3d6")
				elseif (lvl >= 11) then
					prec = rollDice("2d6")
				end

				damage = damage + prec
				attackerC.primaryTargetUsed = true
				attackerC.primaryTargetIdx = targetEnt:EntIndex()
			end
		end

		-- Operative Exploit Vulnerability stub: aimed foe precision.
		if (attackerC.exploitTarget == targetEnt:EntIndex()) then
			damage = damage + rollDice(attackerC.exploitDice or "1d6")
		end

		if (critical) then
			damage = damage * 2

			if (istable(dmgChunks)) then
				for _, chunk in ipairs(dmgChunks) do
					chunk.amount = chunk.amount * 2
				end
			end

			if (deadly) then
				damage = damage + rollDice(deadly)
			end
		end

		-- Boost: extra damage dice after doubling; consumed on this damaging attack.
		if (rpg.GetActiveWeaponBoost) then
			local boostDie, boostCount = rpg.GetActiveWeaponBoost(weaponItem, attackerC)

			if (boostDie and (tonumber(boostCount) or 0) > 0) then
				local boostTotal = 0

				for _ = 1, math.max(1, math.floor(tonumber(boostCount) or 1)) do
					boostTotal = boostTotal + rollDice(boostDie)
				end

				damage = damage + boostTotal

				if (rpg.ClearWeaponBoost) then
					rpg.ClearWeaponBoost(weaponItem, attackerC)
				end
			end
		end

		damage = applyDamageToTarget(enc, targetEnt, targetC, damage, {
			critical = critical,
			nonlethal = wantNonlethal
		})
	end

	if (weaponItem and targetC and rpg.combat.ApplyWeaponHitEffects) then
		rpg.combat.ApplyWeaponHitEffects(enc, attackerC, targetEnt, targetC, weaponItem, degree, {
			kind = "attack"
		})
	end

	rpg.EmitWeaponStrikeSound(attacker, weaponItem, attackerC, false, strikeShots, degree)

	-- Ready reaction: if we are a hostile acting and someone readied vs us, resolve after.
	rpg.combat.TryTriggerReady(enc, attackerC)

	rpg.combat.BroadcastMsg(enc, function(viewer)
		local coverNote = ""

		if (targetC and targetC.tookCoverThisCombat) then
			coverNote = string.format(" - cover ruled %s (+%d) [claimed %s]",
				rpg.CoverLabel(coverGrade), tonumber(coverBonus) or 0, rpg.CoverLabel(claimed))
		end

		local intentNote = ""

		if (wantNonlethal) then
			intentNote = " (nonlethal)"
		end

		if (intentPenalty != 0) then
			intentNote = intentNote .. " [–2 intent]"
		end

		local hitText = ""

		if (hit) then
			hitText = " for " .. (rpg.FormatDamageBreakdown and rpg.FormatDamageBreakdown(damage, dmgChunks, dmgType)
				or string.format("%d %s", damage, dmgType))
		end

		return string.format("%s Strike vs %s: d20 %d, total %d vs AC %d is a %s%s%s%s",
			combatMsgName(attackerC, viewer), targetC and combatMsgName(targetC, viewer) or "?",
			roll, total, ac, rpg.DEGREE_NAMES[degree] or "?",
			hitText,
			intentNote,
			coverNote)
	end)

	if (rpg.RefreshFlankingOffGuard) then
		rpg.RefreshFlankingOffGuard(enc)
	end

	syncEncounter(enc)

	return true, degree, damage
end

function rpg.combat.TryTriggerReady(enc, actingC)
	if (!enc or !actingC) then
		return
	end

	for _, other in pairs(enc.combatants) do
		if (other == actingC or other.left or other.downed or !other.readyAction) then
			continue
		end

		if (!other.reaction and (tonumber(other.reactionsRemaining) or 0) <= 0) then
			continue
		end

		if (!rpg.combat.AreHostile(enc, other.allegiance, actingC.allegiance)) then
			continue
		end

		local targetEnt = Entity(actingC.entIndex)
		local ready = other.readyAction
		other.readyAction = nil
		other.reaction = false
		other.reactionsRemaining = math.max(0, (tonumber(other.reactionsRemaining) or 1) - 1)

		if (ready == "strike" and IsValid(targetEnt)) then
			local actor = Entity(other.entIndex)
			local weaponItem = nil

			if (other.isCent and rpg.GetCentWeaponItem) then
				weaponItem = rpg.GetCentWeaponItem(actor)
			elseif (IsValid(actor) and actor:IsPlayer() and rpg.GetEquippedWeaponItem) then
				weaponItem = rpg.GetEquippedWeaponItem(actor)
			end

			if (weaponItem and rpg.ResolveItemSfSource) then
				weaponItem = rpg.ResolveItemSfSource(weaponItem)
			end

			if (weaponItem and rpg.ResolveWeaponCombatItem) then
				weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return combatMsgName(other, viewer) .. " uses a readied Strike!"
			end)
			rpg.combat.ResolveStrike(enc, other, targetEnt, weaponItem, {skipSpend = true, generatesMap = true})
		end
	end
end

function rpg.combat.ResolveSpell(enc, casterC, targetEnt, spellId, opts)
	if (!enc or !casterC) then
		return false
	end

	local caster = Entity(casterC.entIndex)
	local char = IsValid(caster) and caster:IsPlayer() and caster:GetCharacter() or nil
	spellId = rpg.NormalizeSpellId and rpg.NormalizeSpellId(spellId) or spellId
	opts = istable(opts) and opts or {}
	local spell = rpg.spells.list[spellId]

	if (!spell) then
		if (IsValid(caster) and caster:IsPlayer()) then
			caster:Notify("Choose a spell from the Cast list.")
		end

		return false
	end

	if (char and rpg.CharacterCanAccessSpell and !rpg.CharacterCanAccessSpell(char, spell)) then
		caster:Notify("Your specialisation cannot cast that spell.")
		return false
	end

	local traits = spell.traits or {}
	local isCantrip = spell.cantrip or (tonumber(spell.rank) or 0) <= 0
	local isFocus = spell.focus or spell.cost == "focus"

	for _, trait in ipairs(traits) do
		if (trait == "cantrip") then
			isCantrip = true
		end

		if (trait == "focus") then
			isFocus = true
		end
	end

	local costActions = tonumber(spell.cost) or 2

	if (isFocus) then
		costActions = 1
	end

	if (char) then
		if (isFocus and rpg.GetFocusPoints(char) <= 0) then
			caster:Notify("No Focus Points remaining.")
			return false
		end

		if (!isCantrip and !isFocus) then
			local rank = math.max(1, math.floor(tonumber(spell.rank) or 1))
			local slots = rpg.GetSpellSlots(char)
			local remaining = tonumber(slots[rank] or slots[tostring(rank)]) or 0

			if (remaining <= 0) then
				caster:Notify("No slots remaining for that rank.")
				return false
			end
		end
	end

	if (!rpg.combat.SpendAction(casterC, costActions, false)) then
		return false
	end

	if (char) then
		if (isFocus) then
			char:SetData(rpg.DATA_FOCUS_POINTS, math.max(0, rpg.GetFocusPoints(char) - 1))
		elseif (!isCantrip) then
			local rank = math.max(1, math.floor(tonumber(spell.rank) or 1))
			local slots = rpg.GetSpellSlots(char)

			slots[rank] = math.max(0, (tonumber(slots[rank] or slots[tostring(rank)]) or 1) - 1)
			char:SetData(rpg.DATA_SPELL_SLOTS, slots)
		end
	end

	if (!IsValid(targetEnt)) then
		targetEnt = caster
	end

	if (IsValid(targetEnt) and targetEnt != caster) then
		if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(targetEnt)) then
			if (IsValid(caster) and caster:IsPlayer()) then
				caster:Notify("That target cannot be affected.")
			end

			return false
		end

		local targetRow = enc.combatants[targetEnt:EntIndex()]

		if (targetRow and targetRow.observer == true) then
			if (IsValid(caster) and caster:IsPlayer()) then
				caster:Notify("That target cannot be affected.")
			end

			return false
		end
	end

	local range = tonumber(spell.range) or 30

	if (IsValid(caster) and IsValid(targetEnt) and range > 0) then
		local feet = rpg.UnitsToFeet(caster:GetPos():Distance(targetEnt:GetPos()))

		if (feet > range + 5) then
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s's %s is out of range.", combatMsgName(casterC, viewer), spell.name or spellId)
			end)
			syncEncounter(enc)
			return false
		end
	end

	local dc = char and rpg.GetClassDC(char) or 15
	local tChar = IsValid(targetEnt) and targetEnt:IsPlayer() and targetEnt:GetCharacter() or nil
	local tC = enc.combatants[IsValid(targetEnt) and targetEnt:EntIndex() or 0]
	local saveKey = spell.save or ((spell.damage and !spell.healing) and "will" or nil)
	local degree, roll, total = 2, 10, 10

	if (saveKey and IsValid(targetEnt) and targetEnt != caster) then
		local saveMod = tChar and rpg.GetSaveModifier(tChar, saveKey) or 4

		if (rpg.HasCondition and rpg.HasCondition(tC, "unconscious") and (saveKey == "ref" or saveKey == "will")) then
			saveMod = saveMod - 4
		end

		-- Resonant Mental Ward: status bonus to mental / bioresonance saves while sustained nearby.
		local wardBonus = 0

		for _, ally in pairs(enc.combatants or {}) do
			if (ally.sustained and ally.sustained.mental_ward and !ally.left) then
				local wardEnt = Entity(ally.entIndex or 0)

				if (IsValid(wardEnt) and IsValid(targetEnt)) then
					local feet = rpg.UnitsToFeet(wardEnt:GetPos():Distance(targetEnt:GetPos()))
					local radius = tonumber(ally.sustained.mental_ward.radiusFeet) or 15

					if (feet <= radius and (saveKey == "will" or spell.mental or spell.bioresonance)) then
						wardBonus = math.max(wardBonus, tonumber(ally.sustained.mental_ward.bonus) or 2)
					end
				end
			end
		end

		saveMod = saveMod + wardBonus + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(tC) or 0)
		roll, total = rpg.RollCheck(tChar or targetEnt, saveMod)
		degree = rpg.DegreeOfSuccess(roll, total, dc)

		if (rpg.AnnounceCheckResult and IsValid(targetEnt) and targetEnt:IsPlayer()) then
			local saveLabel = (saveKey == "fort" and "Fortitude save")
				or (saveKey == "ref" and "Reflex save")
				or (saveKey == "will" and "Will save")
				or (tostring(saveKey) .. " save")

			rpg.AnnounceCheckResult(targetEnt, saveLabel, roll, total, dc, degree)
		end
	end

	local spellCtx = {
		char = char, caster = caster, tChar = tChar, tC = tC, degree = degree,
		roll = roll, total = total, dc = dc, saveKey = saveKey,
		isCantrip = isCantrip,
		casterMod = char and rpg.GetSpellcastingModifier(char) or 0,
		opts = opts
	}

	-- Aegis of the Archon: a warded ally's controller may counteract a
	-- hostile bioresonance effect as a reaction; outcome deferred until they answer.
	if (rpg.combat.TryAegisCounteract and rpg.combat.TryAegisCounteract(enc, casterC, targetEnt, spell, spellId, spellCtx)) then
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s casts %s...", combatMsgName(casterC, viewer), spell.name or spellId)
		end)
		syncEncounter(enc)
		return true
	end

	return rpg.combat.ApplySpellOutcome(enc, casterC, targetEnt, spell, spellId, spellCtx)
end

--- Apply the resolved damage / healing / condition outcome of a spell.
-- Split out of ResolveSpell so Aegis of the Archon can defer the
-- outcome while the ward owner decides on a counteract.
function rpg.combat.ApplySpellOutcome(enc, casterC, targetEnt, spell, spellId, ctx)
	ctx = istable(ctx) and ctx or {}
	local char = ctx.char
	local caster = ctx.caster
	local tChar = ctx.tChar
	local tC = ctx.tC
	local degree = tonumber(ctx.degree) or 2
	local total = tonumber(ctx.total) or 10
	local dc = tonumber(ctx.dc) or 15
	local saveKey = ctx.saveKey
	local isCantrip = ctx.isCantrip
	local casterMod = tonumber(ctx.casterMod) or 0
	local opts = istable(ctx.opts) and ctx.opts or {}

	local damage, heal = 0, 0

	if (spell.healing) then
		if (spell.requiresTargetAncestry == "organic") then
			if (!tChar or !(rpg.IsOrganicAncestry and rpg.IsOrganicAncestry(tChar))) then
				if (IsValid(caster) and caster:IsPlayer()) then
					caster:Notify("That spell only soothes Organic ancestry.")
				end

				syncEncounter(enc)
				return false
			end
		elseif (spell.requiresTargetAncestry == "inorganic") then
			local isObject = IsValid(targetEnt) and !targetEnt:IsPlayer()
			local inorganicOk = tChar and rpg.IsInorganicAncestry and rpg.IsInorganicAncestry(tChar)

			if (!inorganicOk and !(spell.tripleHealOnObject and isObject)) then
				if (IsValid(caster) and caster:IsPlayer()) then
					caster:Notify("That spell only affects Inorganic ancestry (or objects, for Weave Inorganic).")
				end

				syncEncounter(enc)
				return false
			end
		end

		heal = rpg.RollDice(spell.healing) + casterMod + math.max(0, tonumber(opts.heightenBonus) or 0)

		if (spell.adaptiveMend and rpg.GetAdaptiveMendHealMultiplier) then
			heal = heal * rpg.GetAdaptiveMendHealMultiplier(char, tChar)
		end

		if (spell.tripleHealOnObject and IsValid(targetEnt) and !targetEnt:IsPlayer()) then
			heal = heal * 3
		end

		if (IsValid(targetEnt)) then
			local maxHp = tChar and rpg.GetMaxHitPoints(tChar) or targetEnt:GetMaxHealth()
			local newHp = math.min(maxHp, targetEnt:Health() + heal)

			targetEnt:SetHealth(newHp)

			if (tC) then
				tC.hp = newHp
			end
		end
	elseif (spell.damage and degree <= 1) then
		local diceExpr = spell.damage

		if (spell.damageDiceFromBioTier and char and rpg.GetCharacterBioresonanceTier) then
			local tier = math.max(1, rpg.GetCharacterBioresonanceTier(char) or 1)
			local _, sides = string.match(tostring(spell.damage or "1d8"), "^(%d+)d(%d+)$")

			sides = tonumber(sides) or 8
			diceExpr = string.format("%dd%d", tier, sides)
		elseif (isCantrip and rpg.GetScaledCantripDamage) then
			diceExpr = rpg.GetScaledCantripDamage(char, spell) or diceExpr
		end

		if (isCantrip) then
			damage = rpg.RollDice(diceExpr) + casterMod
		else
			damage = rpg.RollDice(diceExpr) + math.floor((char and rpg.GetLevel(char) or 1) / 2)
		end

		if (degree <= 0) then
			damage = damage * 2
		end

		damage = damage + math.max(0, tonumber(opts.heightenBonus) or 0)

		if (IsValid(targetEnt)) then
			local newHp = math.max(0, targetEnt:Health() - damage)

			targetEnt:SetHealth(newHp)

			if (tC) then
				tC.hp = newHp
			end

			if (newHp <= 0) then
				rpg.ApplyDying(targetEnt, tC)
			end
		end
	end

	if (degree <= 1 and tC) then
		tC.conditions = tC.conditions or {}

		if (spell.damageType == "mental" and degree <= 0) then
			rpg.combat.ApplyFrightened(enc, casterC, tC, 1, dc)
		end
	end

	local result = rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[degree] or "?"
	local extra = ""

	if (damage > 0) then
		extra = string.format(" for %d %s", damage, spell.damageType or "damage")
	elseif (heal > 0) then
		extra = string.format(" restoring %d HP", heal)
	end

	rpg.combat.BroadcastMsg(enc, function(viewer)
		return string.format("%s casts %s%s%s",
			combatMsgName(casterC, viewer), spell.name or spellId,
			saveKey and string.format(" (%s %d vs DC %d is a %s)", saveKey, total, dc, result) or "",
			extra)
	end)
	syncEncounter(enc)

	return true
end

--- Unease feat (Resonant): once per combat, a free action when casting a
--- bioresonance spell — one chosen target becomes Frightened 1 on a failed
--- Will save. `casterC` is the acting combatant row; `client` owns the feat.
function rpg.combat.TryUnease(enc, casterC, client, targetIdx)
	if (!enc or !istable(casterC) or !IsValid(client)) then
		return
	end

	if (casterC.uneaseUsed == true) then
		return
	end

	local char = client.GetCharacter and client:GetCharacter() or nil

	if (!char or !rpg.HasFeat(char, "unease")) then
		return
	end

	targetIdx = tonumber(targetIdx) or 0
	local tC = enc.combatants[targetIdx]

	if (!istable(tC) or tC.observer == true or tC.left == true or targetIdx == casterC.entIndex) then
		return
	end

	casterC.uneaseUsed = true

	local tEnt = Entity(targetIdx)
	local tChar = IsValid(tEnt) and tEnt:IsPlayer() and tEnt:GetCharacter() or nil
	local saveMod = tChar and rpg.GetSaveModifier(tChar, "will") or 4

	saveMod = saveMod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(tC) or 0)

	local dc = rpg.GetClassDC(char)
	local roll, total = rpg.RollCheck(tChar or tEnt, saveMod)
	local degree = rpg.DegreeOfSuccess(roll, total, dc)

	if (degree <= 1) then
		rpg.combat.ApplyFrightened(enc, casterC, tC, 1, dc)
	end

	if (IsValid(tEnt) and tEnt:IsPlayer() and rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(tEnt, "Unease Will save", roll, total, dc, degree)
	end

	rpg.combat.BroadcastMsg(enc, function(viewer)
		return string.format("%s's Unease washes over %s (Will %d vs DC %d: %s).",
			combatMsgName(casterC, viewer), combatMsgName(tC, viewer),
			total, dc, (rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[degree]) or "?")
	end)

	syncEncounter(enc)
end

--- Broken Chord feat (Resonant): 2 actions, mental damage in a cone.
--- Song deals 4d4; every other subclass deals TdT (T = bioresonance tier).
--- Empyrean extends the cone to 30 feet (others 15). Basic Will save vs
--- class DC; critical failures are deafened for 1 round.
function rpg.combat.BrokenChord(enc, casterC, client, aimEnt, aimPos)
	local char = client.GetCharacter and client:GetCharacter() or nil

	if (!enc or !istable(casterC) or !IsValid(client) or !char) then
		return false
	end

	if (!rpg.HasFeat(char, "broken_chord")) then
		client:Notify("You do not know Broken Chord.")
		return false
	end

	local subclass = string.lower(tostring(rpg.GetCharacterSubclass and rpg.GetCharacterSubclass(char) or ""))
	local isSong = subclass == "song"
	local isEmpyrean = subclass == "empyrean"

	local damageExpr
	local damageLabel

	if (isSong) then
		damageExpr = "4d4"
		damageLabel = "4d4"
	else
		local tier = 1

		if (rpg.GetCharacterBioresonanceTier) then
			tier = math.max(1, math.min(10, math.floor(tonumber(rpg.GetCharacterBioresonanceTier(char)) or 1)))
		end

		damageExpr = tier .. "d" .. tier
		damageLabel = damageExpr
	end

	local damage = rollDice(damageExpr)
	local rangeFeet = isEmpyrean and 30 or 15
	local originEnt = Entity(casterC.entIndex)

	if (!IsValid(originEnt)) then
		return false
	end

	local aimEntValid = IsValid(aimEnt) and aimEnt or nil
	local targets = rpg.combat.CollectConeTargets(enc, originEnt, aimEntValid, rangeFeet, 90, {
		aimPos = aimPos
	})
	local dc = rpg.GetClassDC(char)
	local failed = 0

	for _, entry in ipairs(targets) do
		local tEnt, tC = entry.ent, entry.combatant
		local tChar = IsValid(tEnt) and tEnt:IsPlayer() and tEnt:GetCharacter() or nil
		local saveMod = tChar and rpg.GetSaveModifier(tChar, "will") or 4

		saveMod = saveMod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(tC) or 0)

		local roll, total = rpg.RollCheck(tChar or tEnt, saveMod)
		local degree = rpg.DegreeOfSuccess(roll, total, dc)

		if (IsValid(tEnt) and tEnt:IsPlayer() and rpg.AnnounceCheckResult) then
			rpg.AnnounceCheckResult(tEnt, "Broken Chord Will save", roll, total, dc, degree)
		end

		if (degree <= 1) then
			failed = failed + 1

			local critFail = degree <= 0
			local dmg = critFail and (damage * 2) or damage

			applyDamageToTarget(enc, tEnt, tC, dmg, {critical = critFail})

			if (critFail) then
				rpg.ApplyCondition(tC, "deafened")
				tC.conditionRounds = tC.conditionRounds or {}
				tC.conditionRounds["deafened"] = math.max(tonumber(tC.conditionRounds["deafened"]) or 0, 1)
			end
		end
	end

	local rangeTxt = isEmpyrean and "30-foot" or "15-foot"

	rpg.combat.BroadcastMsg(enc, function(viewer)
		return string.format("%s breaks a chord: %s mental damage (%s) in a %s cone; %d fail their Will save.",
			combatMsgName(casterC, viewer), damageLabel, damageExpr, rangeTxt, failed)
	end)

	syncEncounter(enc)

	return true
end

local function maxDyingFor(char)
	if (rpg.GetMaxDying) then
		return rpg.GetMaxDying(char)
	end

	return 4
end

--- True Helix death (ragdoll, death screen, respawn). Only after dying track maxes out.
function rpg.TriggerHelixDeath(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	local char = ply:GetCharacter()

	if (char) then
		-- Helix respawn is a clean slate (same as Dead-phase Respawn).
		char:SetData(rpg.DATA_DYING, 0)
		char:SetData(rpg.DATA_WOUNDED, 0)
		char:SetData("health", nil)
		rpg.SetPersistedCondition(char, "prone", false)
	end

	if (ix.log and ix.log.Add) then
		ix.log.Add(ply, "sf2eDying", "died", istable(combatant) and "lethal damage" or "")
	end

	rpg.ClearUnconsciousTimer(ply, combatant)

	if (combatant) then
		combatant.downed = true
		combatant.hp = 0
		rpg.RemoveCondition(combatant, "dying")
		rpg.RemoveCondition(combatant, "unconscious")
	end

	ply:SetNWBool("ixSf2eKnockedOut", false)
	ply:SetNWBool("ixSf2eProne", false)
	rpg.SyncConditionsToCharacter(ply)

	if (rpg.ClearDyingPose) then
		rpg.ClearDyingPose(ply)
	end

	ply.ixSf2eSkipDeathSound = true
	ply.ixSf2eClearWoundedOnSpawn = true
	ply.ixSf2eRespawnGrace = CurTime() + 3
	ply:SetNWBool("ixSf2eShowDeathStatus", true)
	ply:SetNWBool("ixSf2ePermadeathEnding", false)
	ply.ixSf2eAllowHelixDeath = true
	ply:Kill()
end

function rpg.ClearUnconsciousTimer(ply, combatant)
	if (IsValid(ply) and ply:IsPlayer()) then
		local char = ply:GetCharacter()

		if (char and rpg.DATA_UNCONSCIOUS_REMAIN) then
			char:SetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)
		end

		ply:SetNWFloat("ixSf2eUnconsciousRemain", 0)
	end

	if (combatant) then
		combatant.unconsciousRemain = 0
	end
end

function rpg.SyncUnconsciousRemain(ply, combatant, remain)
	local maxDur = math.max(
		math.floor(tonumber(rpg.UNCONSCIOUS_DURATION) or 300),
		math.floor(tonumber(rpg.UNCONSCIOUS_MAX_DURATION) or 600))

	remain = math.min(maxDur, math.max(0, math.floor(tonumber(remain) or 0)))

	if (IsValid(ply) and ply:IsPlayer()) then
		local char = ply:GetCharacter()

		if (char and rpg.DATA_UNCONSCIOUS_REMAIN) then
			char:SetData(rpg.DATA_UNCONSCIOUS_REMAIN, remain)
		end

		ply:SetNWFloat("ixSf2eUnconsciousRemain", remain)
	end

	if (combatant) then
		combatant.unconsciousRemain = remain
	end
end

--- True when knocked with no dying value (nonlethal KO / wake-timer track).
function rpg.IsPureUnconscious(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false
	end

	if (!ply:GetNWBool("ixSf2eKnockedOut", false) or ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return false
	end

	local dying = 0
	local char = ply:GetCharacter()

	if (char) then
		dying = math.max(0, math.floor(tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0))
	elseif (combatant) then
		dying = math.max(0, math.floor(tonumber(combatant.dying) or 0))
	end

	return dying <= 0
end

function rpg.BeginUnconsciousTimer(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	local duration = math.max(1, math.floor(tonumber(rpg.UNCONSCIOUS_DURATION) or 300))

	rpg.SyncUnconsciousRemain(ply, combatant, duration)
	ply.ixSf2eUnconsciousLastTick = CurTime()
end

--- Dying just hit 0 while still at 0 HP: stay knocked out until Stabilize / heal / timer.
--- Does not wake the character or restore hit points.
function rpg.ConvertDyingToUnconscious(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false
	end

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ply))

	if (!combatant and enc) then
		combatant = enc.combatants and enc.combatants[ply:EntIndex()] or nil
	end

	local char = ply:GetCharacter()

	if (char) then
		char:SetData(rpg.DATA_DYING, 0)
	end

	ply:SetNWBool("ixSf2eKnockedOut", true)
	ply:SetHealth(0)

	if (combatant) then
		combatant.downed = true
		combatant.hp = 0
		combatant.dying = 0
		rpg.RemoveCondition(combatant, "dying")
		rpg.ApplyCondition(combatant, "unconscious", true)

		if (rpg.ApplyProne) then
			rpg.ApplyProne(combatant)
		end

		-- Match pure nonlethal KO: unconscious + prone, not the dying blinded track.
		rpg.RemoveCondition(combatant, "blinded")
	end

	if (rpg.PoseDying and !ply:GetNWBool("ixSf2eGmDyingMove", false)) then
		rpg.PoseDying(ply)
	end

	if (rpg.BeginUnconsciousTimer) then
		rpg.BeginUnconsciousTimer(ply, combatant)
	end

	return true
end

--- Wake from pure nonlethal unconscious at 1 HP (heal / Stabilize / timer).
function rpg.WakeFromUnconscious(ply, combatant, reason)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false
	end

	if (!rpg.IsPureUnconscious(ply, combatant)) then
		return false
	end

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ply))

	if (!combatant and enc) then
		combatant = enc.combatants and enc.combatants[ply:EntIndex()] or nil
	end

	rpg.ClearUnconsciousTimer(ply, combatant)
	rpg.ClearKnockout(ply, combatant)
	-- Timer wake starts at 1 HP; a heal may already have restored more — keep it.
	ply:SetHealth(math.max(1, ply:Health()))

	if (combatant) then
		combatant.hp = ply:Health()
	end

	local suffix = " awakens."

	if (reason == "stabilize") then
		suffix = " is stabilized and awakens."
	elseif (reason == "heal") then
		suffix = " is healed and awakens."
	elseif (reason == "timer") then
		suffix = " stirs awake (unconscious condition ended)."
	end

	if (enc and rpg.combat.BroadcastMsg) then
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return combatMsgName(combatant or ply, viewer) .. suffix
		end)

		if (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	elseif (rpg.AnnounceNotice) then
		rpg.AnnounceNotice(ply, ply:Name() .. suffix)
	end

	return true
end

--- Nonlethal hit on pure unconscious: reset toward 5:00; +30s if >80% of baseline remained (cap 10:00).
function rpg.ResetUnconsciousTimerOnNonlethalHit(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer() or !rpg.IsPureUnconscious(ply, combatant)) then
		return false
	end

	local base = math.max(1, math.floor(tonumber(rpg.UNCONSCIOUS_DURATION) or 300))
	local maxDur = math.max(base, math.floor(tonumber(rpg.UNCONSCIOUS_MAX_DURATION) or (base * 2)))
	local highWater = base * 0.8
	local char = ply:GetCharacter()
	local remainBefore = char and math.max(0, tonumber(char:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0)
		or math.max(0, tonumber(ply:GetNWFloat("ixSf2eUnconsciousRemain", 0)) or 0)
	local newRemain = base

	if (remainBefore > highWater) then
		if (remainBefore >= base) then
			newRemain = math.min(maxDur, remainBefore + 30)
		else
			newRemain = math.min(maxDur, base + 30)
		end
	end

	rpg.SyncUnconsciousRemain(ply, combatant, newRemain)
	ply.ixSf2eUnconsciousLastTick = CurTime()

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ply))

	if (enc and rpg.combat.Sync) then
		rpg.combat.Sync(enc)
	end

	return true
end

--- Advance the wake timer. In live combat this is called once per their turn (6s).
--- Outside live combat a Think hook drains real time. Remain is always stored in seconds.
function rpg.TickUnconsciousRemain(ply, combatant, deltaSeconds)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	if (!rpg.IsPureUnconscious(ply, combatant)) then
		return
	end

	deltaSeconds = tonumber(deltaSeconds) or 0

	if (deltaSeconds <= 0) then
		return
	end

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ply))

	if (!combatant and enc) then
		combatant = enc.combatants and enc.combatants[ply:EntIndex()] or nil
	end

	local char = ply:GetCharacter()
	local remain = char and math.max(0, tonumber(char:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0)
		or math.max(0, tonumber(ply:GetNWFloat("ixSf2eUnconsciousRemain", 0)) or 0)

	remain = math.max(0, remain - deltaSeconds)
	rpg.SyncUnconsciousRemain(ply, combatant, remain)

	if (remain <= 0) then
		rpg.WakeFromUnconscious(ply, combatant, "timer")
	elseif (enc and rpg.combat.Sync) then
		-- Keep the action-bar timer in sync without spamming every Think frame.
		if (deltaSeconds >= (rpg.SECONDS_PER_ROUND or 6) * 0.9) then
			rpg.combat.Sync(enc)
		end
	end
end

function rpg.ClearKnockout(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	local char = ply:GetCharacter()

	if (char) then
		char:SetData(rpg.DATA_DYING, 0)
	end

	rpg.ClearUnconsciousTimer(ply, combatant)
	ply:SetNWBool("ixSf2eKnockedOut", false)

	if (rpg.ClearDyingPose) then
		rpg.ClearDyingPose(ply)
	end

	if (combatant) then
		combatant.downed = false
		combatant.dying = 0
		rpg.RemoveCondition(combatant, "dying")
		rpg.RemoveCondition(combatant, "unconscious")
		rpg.RemoveCondition(combatant, "blinded")
		-- Wake keeps prone: the downed body stays flat until they Stand.
	end

	rpg.SyncConditionsToCharacter(ply)
end

--- Apply dying / unconscious when reduced to 0 HP.
--- opts.critical = crit KO (dying 2); opts.nonlethal = unconscious without dying.
--- CENTs always ragdoll via KillCent (lethal and nonlethal look the same).
function rpg.ApplyDying(ent, combatant, opts)
	opts = opts or {}

	if (!IsValid(ent)) then
		return
	end

	-- Re-entry guard from Helix/OOC damage while resolving true death.
	-- Death choice means they are already dead: do not add another dying step.
	if (ent.ixSf2eAllowHelixDeath or (ent:IsPlayer() and ent:GetNWBool("ixSf2eDeathChoice", false))) then
		return
	end

	if (ix.log and ix.log.Add and ent:IsPlayer()) then
		ix.log.Add(ent, "sf2eDying", "downed", istable(combatant) and "in combat" or "")
	end

	-- Non-players (CENTs): always KillCent so lethal vs nonlethal is indistinguishable.
	if (!ent:IsPlayer() and ent.KillCent) then
		if (combatant) then
			combatant.downed = true
			combatant.hp = 0
		end

		ent:KillCent("combat")

		return
	end

	local char = ent:IsPlayer() and ent:GetCharacter() or nil

	if (char) then
		if (opts.nonlethal) then
			if (rpg.IsPureUnconscious(ent, combatant)) then
				if (rpg.ResetUnconsciousTimerOnNonlethalHit(ent, combatant)) then
					local encHit = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ent))

					if (encHit and rpg.combat.BroadcastMsg) then
						rpg.combat.BroadcastMsg(encHit, function(viewer)
							return combatMsgName(combatant or ent, viewer)
								.. "'s unconscious timer is refreshed (nonlethal)."
						end)
					elseif (ent:IsPlayer() and rpg.AnnounceNotice) then
						rpg.AnnounceNotice(ent, ent:Name() .. "'s unconscious timer is refreshed.")
					end
				end

				return
			end

			char:SetData(rpg.DATA_DYING, 0)

			if (combatant) then
				combatant.downed = true
				combatant.hp = 0
				combatant.dying = 0
				rpg.RemoveCondition(combatant, "dying")
				rpg.ApplyCondition(combatant, "unconscious", true)
				rpg.ApplyProne(combatant)
			end

			ent:SetNWBool("ixSf2eKnockedOut", true)
			ent:SetHealth(0)
			rpg.BeginUnconsciousTimer(ent, combatant)

			if (rpg.PoseDying) then
				rpg.PoseDying(ent)
			end

			local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ent))

			if (enc and rpg.combat.BroadcastMsg) then
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return combatMsgName(combatant or ent, viewer) .. " is knocked unconscious (nonlethal)."
				end)
			elseif (ent:IsPlayer() and rpg.AnnounceNotice) then
				rpg.AnnounceNotice(ent, ent:Name() .. " is knocked unconscious.")
			end

			if (enc and rpg.combat.ShouldEnd and rpg.combat.ShouldEnd(enc)) then
				rpg.combat.AwardAndEnd(enc)
			elseif (enc and rpg.combat.Sync) then
				rpg.combat.Sync(enc)
			end

			return
		end

		-- Entering the dying track ends any nonlethal wake timer.
		rpg.ClearUnconsciousTimer(ent, combatant)

		local wounded = math.max(0, math.floor(tonumber(char:GetData(rpg.DATA_WOUNDED, 0)) or 0))
		local doomed = math.max(0, math.floor(tonumber(char:GetData(rpg.DATA_DOOMED, 0)) or 0))
		local already = math.max(0, math.floor(tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0))
		local bump = (opts.critical == true) and 2 or 1
		local dying = bump + wounded

		if (already > 0) then
			dying = already + bump
		end

		char:SetData(rpg.DATA_DYING, dying)

		if (wounded > 0 and rpg.ApplyCondition and combatant) then
			rpg.ApplyCondition(combatant, "wounded", wounded)
		end

		if (combatant) then
			combatant.downed = true
			combatant.hp = 0
			combatant.dying = dying
			rpg.ApplyCondition(combatant, "dying", dying)
			rpg.ApplyCondition(combatant, "unconscious", true)
			rpg.ApplyProne(combatant)
			-- Unconscious: off-guard already from prone; blinded for awareness.
			rpg.ApplyCondition(combatant, "blinded", true)
		end

		ent:SetNWBool("ixSf2eKnockedOut", true)
		ent:SetHealth(0)

		if (rpg.PoseDying and !ent:GetNWBool("ixSf2eGmDyingMove", false)) then
			rpg.PoseDying(ent)
		end

		-- Dying value at or above the limit is dead. Doomed lowers that limit.
		if (rpg.TryEnterDeathFromDying and rpg.TryEnterDeathFromDying(ent, combatant)) then
			return
		end

		if ((dying + doomed) >= maxDyingFor(char)) then
			if (rpg.EnterDeathChoice) then
				rpg.EnterDeathChoice(ent, combatant)
			else
				rpg.TriggerHelixDeath(ent, combatant)
			end

			return
		end

		local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ent))

		local note = "Dying " .. dying .. "!"

		if (already > 0) then
			note = "Dying " .. already .. " → " .. dying .. "!"
		elseif (wounded > 0) then
			note = note .. " (includes Wounded " .. wounded .. ")"
		end

		if (already > 0 and wounded > 0) then
			note = note .. " Wounded " .. wounded .. "."
		end

		if (enc and combatant and rpg.combat.BroadcastMsg) then
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return combatMsgName(combatant, viewer) .. " is " .. note
			end)
		elseif (ent:IsPlayer() and rpg.AnnounceNotice) then
			rpg.AnnounceNotice(ent, ent:Name() .. " is " .. note)
		end

		if (enc and rpg.combat.ShouldEnd and rpg.combat.ShouldEnd(enc)) then
			rpg.combat.AwardAndEnd(enc)
		elseif (enc and rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	elseif (IsValid(ent) and ent.KillCent) then
		if (combatant) then
			combatant.downed = true
			combatant.hp = 0
		end

		ent:KillCent("combat")
	elseif (combatant) then
		combatant.downed = true
		ent:SetHealth(0)
	end
end

--- Flat-check recovery at start of turn (and OOC tick). DC 10 + dying.
function rpg.combat.TryDyingRecovery(enc, combatant)
	if (!combatant or !combatant.downed) then
		return
	end

	local ent = Entity(combatant.entIndex or 0)

	if (!IsValid(ent) or !ent:IsPlayer()) then
		return
	end

	local char = ent:GetCharacter()

	if (!char) then
		return
	end

	if (ent:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	local dying = tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0

	if (dying <= 0) then
		return
	end

	local dc = 10 + dying
	local ok, degree, roll = rpg.FlatCheck(dc)

	if (rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(ent, "dying recovery", roll, roll, dc, degree)
	end

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ent))

	local function recoveryNotice(msgFn)
		if (enc and rpg.combat.BroadcastMsg) then
			rpg.combat.BroadcastMsg(enc, msgFn)
		else
			local msg = isfunction(msgFn) and msgFn(ent) or msgFn

			if (isstring(msg) and msg != "" and rpg.AnnounceNotice) then
				rpg.AnnounceNotice(ent, msg)
			end
		end
	end

	if (degree >= 3) then
		-- Critical success: lose dying, gain wounded — still unconscious at 0 HP.
		char:SetData(rpg.DATA_DYING, 0)
		local wounded = (tonumber(char:GetData(rpg.DATA_WOUNDED, 0)) or 0) + 1
		char:SetData(rpg.DATA_WOUNDED, wounded)
		rpg.ConvertDyingToUnconscious(ent, combatant)
		recoveryNotice(function(viewer)
			return string.format(
				"%s critically recovers from dying but remains unconscious. Wounded %d.",
				combatMsgName(combatant, viewer), wounded)
		end)
	elseif (degree >= 2) then
		dying = math.max(0, dying - 1)
		char:SetData(rpg.DATA_DYING, dying)

		if (dying <= 0) then
			local wounded = (tonumber(char:GetData(rpg.DATA_WOUNDED, 0)) or 0) + 1
			char:SetData(rpg.DATA_WOUNDED, wounded)
			rpg.ConvertDyingToUnconscious(ent, combatant)
			recoveryNotice(function(viewer)
				return string.format(
					"%s recovers from dying but remains unconscious. Wounded %d.",
					combatMsgName(combatant, viewer), wounded)
			end)
		else
			rpg.ApplyCondition(combatant, "dying", dying)
			recoveryNotice(function(viewer)
				return string.format("%s Dying recovery. Dying %d.", combatMsgName(combatant, viewer), dying)
			end)
		end
	elseif (degree <= 0) then
		-- Critical failure: dying increases by 2 (two increments while already dying).
		rpg.ApplyDying(ent, combatant, {critical = false})

		if (!ent:GetNWBool("ixSf2eDeathChoice", false)) then
			rpg.ApplyDying(ent, combatant, {critical = false})
		end
	else
		-- Failure: dying value increases by 1.
		rpg.ApplyDying(ent, combatant, {critical = false})
	end

	if (ent:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	if (rpg.TryEnterDeathFromDying) then
		rpg.TryEnterDeathFromDying(ent, combatant)
	end

	if (enc and rpg.combat.Sync and !ent:GetNWBool("ixSf2eDeathChoice", false)) then
		rpg.combat.Sync(enc)
	end
end

-- Freeze ARC9 fire in combat (movement keys cleared in ixSf2eCombatMoveKeys)
hook.Add("StartCommand", "ixSf2eCombatBlockFire", function(ply, cmd)
	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eInCombat", false)) then return end

	local enc = rpg.combat.Get(ply:GetNWInt("ixSf2eCombatId", 0))
	local c = enc and enc.combatants[ply:EntIndex()]

	if (c and c.observer) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)

-- OOC lethal hits are converted in sv_dying.lua before Helix's death path can run.

net.Receive("ixSf2eCombatSetXp", function(_, client)
	if (!IsValid(client)) then
		return
	end

	if (!client:IsAdmin() and !(client.IsStaff and client:IsStaff())) then
		return
	end

	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc) then
		client:Notify("Not in combat.")
		return
	end

	local rank = net.ReadString()
	local amount = net.ReadUInt(16)

	if (!rpg.combat.SetXp(enc, rank, amount)) then
		return
	end

	if (enc.awardXp) then
		local label = (enc.xpAmount or 0) > 0 and (enc.xpAmount .. " XP")
			or ((rpg.XP_RANKS[enc.xpRank] or {}).label or enc.xpRank)

		client:Notify("Encounter XP set to " .. tostring(label) .. ".")
	else
		client:Notify("This encounter will not award XP.")
	end
end)

net.Receive("ixSf2eCombatInitiative", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local entIndex = net.ReadUInt(16)
	local mode = net.ReadString()
	local value = net.ReadInt(16)
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))
	local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)

	if (!enc and possessIdx > 0 and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
	end

	if (!enc) then
		for _, candidate in pairs(rpg.combat.encounters or {}) do
			if (candidate.combatants and candidate.combatants[entIndex] and candidate.status != rpg.COMBAT_STATUS.ENDED) then
				enc = candidate
				break
			end
		end
	end

	if (!enc) then
		return
	end

	local combatant = enc.combatants[entIndex]

	if (!combatant or combatant.left) then
		return
	end

	local staff = client:IsAdmin() or (client.IsStaff and client:IsStaff())
	local actingAsCent = possessIdx > 0 and entIndex == possessIdx and staff

	if (mode == "roll") then
		if (entIndex != client:EntIndex() and !actingAsCent) then
			return
		end

		local rollEnt = Entity(entIndex)

		if (IsValid(rollEnt) and rollEnt:IsPlayer() and rollEnt:GetNWBool("ixSf2eKnockedOut", false)) then
			combatant.initiativePending = false
			combatant.initiativeRoll = 0
			combatant.initiative = 0
			combatant.downed = true
			client:Notify("Unconscious combatants stay at initiative 0.")
			rpg.combat.Sync(enc)
			return
		end

		if (!combatant.initiativePending) then
			client:Notify("You already rolled initiative.")
			return
		end

		rpg.combat.CommitInitiativeRoll(enc, combatant, client)
		return
	end

	if (!staff) then
		return
	end

	if (mode == "reroll") then
		rpg.combat.CommitInitiativeRoll(enc, combatant, client)
	elseif (mode == "set") then
		rpg.combat.SetInitiativeTotal(enc, combatant, value)
	end
end)

net.Receive("ixSf2eCombatEndTurn", function(_, client)
	if (!IsValid(client)) then return end

	local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and possessIdx > 0 and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
	end

	if (!enc) then return end

	local cur = rpg.combat.Current(enc)

	if (!cur) then return end

	local mine = enc.combatants[client:EntIndex()]
		or (possessIdx > 0 and enc.combatants[possessIdx])
		or cur

	if (mine and mine.movePreview) then
		client:Notify("Confirm or cancel your movement first (left/right click).")
		return
	end

	if (cur.entIndex == client:EntIndex()) then
		rpg.combat.EndTurn(enc)
		return
	end

	if (possessIdx > 0 and cur.entIndex == possessIdx and client:IsAdmin()) then
		rpg.combat.EndTurn(enc)
		return
	end

	if (client:IsAdmin()) then
		rpg.combat.EndTurn(enc)
	end
end)

net.Receive("ixSf2eCombatAction", function(_, client)
	if (!IsValid(client)) then return end
	local actionId = net.ReadString()
	local targetIdx = net.ReadUInt(16)
	local extraId = net.ReadString()
	local hasAim = net.ReadBool()
	local aimPos = hasAim and net.ReadVector() or nil

	local possessIdx = client:GetNWInt("ixSf2ePossessCent", 0)
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and possessIdx > 0 and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
	end

	if (!enc) then return end

	if (actionId == "return_from_delay") then
		local mine = enc.combatants[client:EntIndex()]

		if (!mine or !mine.delaying) then
			client:Notify("You are not Delaying.")
			return
		end

		rpg.combat.ResolveDelayReturn(enc, mine)
		return
	end

	local cur = rpg.combat.Current(enc)
	local actingAsCent = possessIdx > 0 and cur and cur.entIndex == possessIdx and client:IsAdmin()

	if (!cur or (cur.entIndex != client:EntIndex() and !actingAsCent)) then
		client:Notify("Not your turn.")
		return
	end

	if (cur.movePreview) then
		client:Notify("Confirm or cancel your movement first (left/right click).")
		return
	end

	local actorEnt = actingAsCent and Entity(possessIdx) or client

	if (ix.log and ix.log.Add) then
		ix.log.Add(client, "sf2eCombatAction", actionId,
			targetIdx > 0 and ("target entindex " .. targetIdx) or nil)
	end

	local function resolveActiveWeaponItem()
		local weaponItem = nil

		if (actingAsCent and rpg.GetCentWeaponItem) then
			weaponItem = rpg.GetCentWeaponItem(actorEnt)
		elseif (rpg.GetEquippedWeaponItem) then
			weaponItem = rpg.GetEquippedWeaponItem(client)
		else
			local wep = client:GetActiveWeapon()

			if (IsValid(wep) and istable(wep.ixItem) and wep.ixItem.sfCombat != false) then
				weaponItem = wep.ixItem
			end
		end

		if (weaponItem and rpg.ResolveItemSfSource) then
			weaponItem = rpg.ResolveItemSfSource(weaponItem)
		end

		if (weaponItem and rpg.ResolveWeaponCombatItem) then
			weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
		end

		return weaponItem
	end

	local function athleticsCheck(skillId)
		if (actingAsCent and IsValid(actorEnt) and actorEnt.GetCombatSheet) then
			return actorEnt:GetCombatSheet().perception or 0
		end

		local char = client:GetCharacter()

		return char and rpg.GetSkillModifier(char, skillId or "athletics") or 0
	end

	if (actionId == "strike") then
		local target = Entity(targetIdx)
		local weaponItem = resolveActiveWeaponItem()
		local coverGrade = parseCoverExtra(extraId)
		local strikeIntent = parseStrikeIntent(extraId)
		local strikeMode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem)

		if (strikeMode == "blocked_area") then
			client:Notify("That weapon uses Area Fire, not Strike.")
			return
		end

		rpg.combat.ResolveStrike(enc, cur, target, weaponItem, {
			coverGrade = coverGrade or "none",
			strikeIntent = strikeIntent,
			speaker = client
		})
	elseif (actionId == "automatic_fire" or actionId == "auto_fire") then
		local target = Entity(targetIdx)
		local weaponItem = resolveActiveWeaponItem()

		if (!rpg.IsAutomaticWeapon or !rpg.IsAutomaticWeapon(weaponItem)) then
			client:Notify("Your weapon does not have the automatic trait.")
			return
		end

		rpg.combat.ResolveAreaFire(enc, cur, target, weaponItem, {
			autoFire = true,
			coverGrade = parseCoverExtra(extraId) or "none",
			coneDeg = 90,
			aimPos = aimPos
		})
	elseif (actionId == "spray" or actionId == "assault_fire") then
		local target = Entity(targetIdx)
		local weaponItem = resolveActiveWeaponItem()

		if (!rpg.IsAssaultWeapon or !rpg.IsAssaultWeapon(weaponItem)) then
			client:Notify("Your weapon does not have the assault trait.")
			return
		end

		rpg.combat.ResolveAreaFire(enc, cur, target, weaponItem, {
			assault = true,
			actionCost = 1,
			coverGrade = parseCoverExtra(extraId) or "none",
			coneDeg = 90,
			aimPos = aimPos
		})
	elseif (actionId == "point_blank_shot" or actionId == "area_fire") then
		local target = Entity(targetIdx)
		local weaponItem = resolveActiveWeaponItem()
		local canArea = weaponItem and (
			(rpg.IsAreaOnlyWeapon and rpg.IsAreaOnlyWeapon(weaponItem))
			or (rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem))
			or (rpg.IsThrownGrenade and rpg.IsThrownGrenade(weaponItem))
			or (rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem))
			or (rpg.WeaponHasTrait and (rpg.WeaponHasTrait(weaponItem, "area") or rpg.WeaponHasTrait(weaponItem, "blast")))
		)

		if (!canArea) then
			client:Notify("Your weapon does not support Area Fire.")
			return
		end

		local burst = rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem)

		rpg.combat.ResolveAreaFire(enc, cur, target, weaponItem, {
			autoFire = false,
			requireArea = false,
			burst = burst == true,
			burstFeet = rpg.GetWeaponBurstRadiusFeet and rpg.GetWeaponBurstRadiusFeet(weaponItem) or nil,
			coverGrade = parseCoverExtra(extraId) or "none",
			coneDeg = 90,
			aimPos = aimPos
		})
	elseif (actionId == "double_tap") then
		local target = Entity(targetIdx)
		local weaponItem = resolveActiveWeaponItem()
		local char = client:GetCharacter()

		if (!IsValid(target)) then
			client:Notify("Aim at a target first.")
			return
		end

		if (!char or !rpg.HasFeat or !rpg.HasFeat(char, "double_tap")) then
			client:Notify("You do not know Double Tap.")
			return
		end

		if (cur.usedFlourish == true) then
			client:Notify("You can use only one flourish action per turn.")
			return
		end

		local strikeMode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem)

		if (strikeMode != "ranged") then
			client:Notify("Double Tap requires a ranged weapon.")
			return
		end

		-- Flourish activity (2 actions): Aim, then two ranged Strikes with MAP.
		if ((cur.actions or 0) < 2) then
			client:Notify("Double Tap costs 2 actions.")
			return
		end

		local mapBefore = math.floor(tonumber(cur.map) or 0)

		if (!rpg.combat.SpendAction(cur, 2, false)) then
			return
		end

		cur.map = mapBefore
		cur.usedFlourish = true
		cur.aimBonus = rpg.GetLevel and rpg.GetLevel(char) or 1
		cur.aimCoverStep = true

		local coverGrade = parseCoverExtra(extraId) or "none"
		local strikeIntent = parseStrikeIntent(extraId)

		rpg.combat.ResolveStrike(enc, cur, target, weaponItem, {
			coverGrade = coverGrade,
			speaker = client,
			skipSpend = true,
			generatesMap = false,
			strikeIntent = strikeIntent,
		})
		cur.map = math.min(2, mapBefore + 1)

		rpg.combat.ResolveStrike(enc, cur, target, weaponItem, {
			coverGrade = coverGrade,
			speaker = client,
			skipSpend = true,
			generatesMap = false,
			strikeIntent = strikeIntent,
		})
		cur.map = math.min(2, mapBefore + 2)
		syncEncounter(enc)
	elseif (actionId == "power_strike") then
		local target = Entity(targetIdx)
		local weaponItem = resolveActiveWeaponItem()
		local char = client:GetCharacter()

		if (!IsValid(target)) then
			client:Notify("Aim at a target first.")
			return
		end

		if (!char or !rpg.HasFeat or !rpg.HasFeat(char, "power_strike")) then
			client:Notify("You do not know Power Strike.")
			return
		end

		if (cur.usedFlourish == true) then
			client:Notify("You can use only one flourish action per turn.")
			return
		end

		-- Empty hands resolve to unarmed melee fists inside ResolveStrike.
		local strikeMode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem)
		local profile = rpg.GetWeaponStrikeProfile and rpg.GetWeaponStrikeProfile(weaponItem)
		local isMelee = (strikeMode == "melee" or strikeMode == "unarmed")
			or (istable(profile) and profile.isMelee == true)

		if (!isMelee) then
			client:Notify("Power Strike requires a melee Strike (fists ok).")
			return
		end

		if ((cur.actions or 0) < 2) then
			client:Notify("Power Strike costs 2 actions.")
			return
		end

		-- Spend the activity first without MAP; the Strike rolls at current MAP, then
		-- this counts as two attacks for the multiple attack penalty.
		local mapBefore = math.floor(tonumber(cur.map) or 0)

		if (!rpg.combat.SpendAction(cur, 2, false)) then
			return
		end

		cur.map = mapBefore
		cur.usedFlourish = true

		local extraDice = rpg.GetPowerAttackExtraDice and rpg.GetPowerAttackExtraDice(rpg.GetLevel(char)) or 1

		if (rpg.HasFeat(char, "savage_attacker") and rpg.GetPowerAttackExtraDice) then
			extraDice = extraDice + rpg.GetPowerAttackExtraDice(rpg.GetLevel(char))
		end

		local coverGrade = parseCoverExtra(extraId) or "none"
		local strikeIntent = parseStrikeIntent(extraId)

		rpg.combat.ResolveStrike(enc, cur, target, weaponItem, {
			coverGrade = coverGrade,
			speaker = client,
			skipSpend = true,
			generatesMap = false,
			extraWeaponDice = extraDice,
			strikeIntent = strikeIntent,
		})

		cur.map = math.min(2, mapBefore + 2)
		syncEncounter(enc)
	elseif (actionId == "aim") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			local char = client:GetCharacter()
			cur.aimBonus = char and rpg.GetLevel(char) or 1
			cur.aimCoverStep = true
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return combatMsgName(cur, viewer) .. " Aims."
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "advisor" or actionId == "direct") then
		local target = Entity(targetIdx)

		if (!IsValid(target)) then
			client:Notify("Aim at an ally first.")
			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			local tC = enc.combatants[target:EntIndex()]

			if (tC) then
				tC.statusNextCheck = math.max(tonumber(tC.statusNextCheck) or 0, 1)
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Advises %s (+1 status to their next check).",
					combatMsgName(cur, viewer), tC and combatMsgName(tC, viewer) or "?")
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "mental_ward") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mwChar = client.GetCharacter and client:GetCharacter() or nil
			local aegis = mwChar and rpg.HasFeat(mwChar, "aegis_of_the_archon") or false

			cur.sustained = cur.sustained or {}
			cur.sustained.mental_ward = aegis and {
				bonus = 6,
				radiusFeet = 60,
				aegis = true
			} or {
				bonus = 2,
				radiusFeet = 15
			}
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return combatMsgName(cur, viewer) .. (aegis
					and " raises an Aegis of the Archon ward (60 ft, mental resistance 6; Sustain to keep)."
					or " raises a Resonant Mental Ward (Sustain to keep).")
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "sustain") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			if (cur.sustained and cur.sustained.mental_ward) then
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return combatMsgName(cur, viewer) .. " Sustains Mental Ward."
				end)
			else
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return combatMsgName(cur, viewer) .. " Sustains an effect."
				end)
			end

			syncEncounter(enc)
		end
	elseif (actionId == "dismiss") then
		cur.sustained = nil
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return combatMsgName(cur, viewer) .. " Dismisses a sustained effect."
		end)
		syncEncounter(enc)
	elseif (actionId == "delay") then
		if (cur.downed) then
			client:Notify("You can't Delay while dying.")
			return
		end

		local maxActions = rpg.GetTurnActions and rpg.GetTurnActions(cur) or 3

		if (maxActions <= 0) then
			client:Notify("You can't act, so you can't Delay.")
			return
		end

		if ((cur.actions or 0) < maxActions or (tonumber(cur.map) or 0) > 0 or (tonumber(cur.speedRemaining) or 0) > 0) then
			client:Notify("Delay is only at the start of your turn, before you act.")
			return
		end

		cur.delaying = true
		cur.delayUntilRound = (tonumber(enc.round) or 1) + 1
		cur.delaySlot = nil
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return combatMsgName(cur, viewer) .. " Delays."
		end)
		rpg.combat.EndTurn(enc)
	elseif (actionId == "death_save") then
		if (!cur.downed) then
			client:Notify("You are not dying.")
			return
		end

		if (cur.deathSaveRolled) then
			client:Notify("You already rolled your death save this turn.")
			return
		end

		cur.deathSaveRolled = true

		if (isfunction(rpg.combat.TryDyingRecovery)) then
			rpg.combat.TryDyingRecovery(enc, cur)
		end

		if (enc.status == rpg.COMBAT_STATUS.ACTIVE and rpg.combat.Current(enc) == cur and !cur.left) then
			if (cur.downed) then
				rpg.combat.EndTurn(enc)
			else
				cur.actions = rpg.GetTurnActions and rpg.GetTurnActions(cur) or 3
				cur.reaction = true
				syncEncounter(enc)
			end
		end
	elseif (actionId == "take_cover") then
		local grade = rpg.NormalizeCoverGrade and rpg.NormalizeCoverGrade(extraId) or tostring(extraId or "standard")

		if (grade == "none") then
			grade = "standard"
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			cur.conditions = cur.conditions or {}
			cur.conditions.taking_cover = true
			cur.tookCoverThisCombat = true
			cur.coverClaimed = grade
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Takes Cover (claims %s).", combatMsgName(cur, viewer), rpg.CoverLabel(grade))
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "stride") then
		-- Stride spends an action to unlock this turn's Speed budget; WASD spends that budget.
		-- LMB confirms the path; RMB cancels (full refund until an AoO locks the stride).
		if (rpg.HasCondition and rpg.HasCondition(cur, "prone")) then
			if (IsValid(client)) then
				client:Notify("You must Crawl while prone.")
			end

			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			if (rpg.combat.RefreshCombatantVitals) then
				rpg.combat.RefreshCombatantVitals(cur)
			end

			local budget = math.floor(tonumber(cur.speedFeet) or 0)

			if (budget < 5) then
				budget = 25
			end

			local startPos = IsValid(actorEnt) and actorEnt:GetPos() or nil

			cur.speedRemaining = budget
			cur.strideProvokes = true
			cur.aooResolved = {}
			cur.aooHold = false
			cur._stridePos = startPos
			cur.movePreview = true
			cur.movePreviewKind = "stride"
			cur.movePreviewStart = startPos
			cur.movePreviewBudget = budget
			cur.movePreviewLocked = false
			cur.movePreviewLockPos = nil
			cur.movePreviewSpeedAtLock = nil

			if (IsValid(actorEnt) and actorEnt:IsPlayer()) then
				actorEnt:SetNWBool("ixSf2eAooHold", false)
				actorEnt:SetNWBool("ixSf2eMovePreview", true)

				if (rpg.combat.SyncSpeedRemainingNW) then
					rpg.combat.SyncSpeedRemainingNW(actorEnt, cur.speedRemaining)
				end
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Strides (%d ft).", combatMsgName(cur, viewer), budget)
			end)

			if (IsValid(client)) then
				client:Notify(string.format("Stride (%d ft). Move, then left click to confirm or right click to cancel.", budget))
			end

			syncEncounter(enc)
		end
	elseif (actionId == "step") then
		if (rpg.HasCondition and rpg.HasCondition(cur, "prone")) then
			if (IsValid(client)) then
				client:Notify("You cannot Step while prone.")
			end

			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			if (rpg.combat.RefreshCombatantVitals) then
				rpg.combat.RefreshCombatantVitals(cur)
			end

			local speedFeet = math.max(5, math.floor(tonumber(cur.speedFeet) or 25))
			local startPos = IsValid(actorEnt) and actorEnt:GetPos() or nil
			local granted = 5

			cur.speedRemaining = math.min(speedFeet, (cur.speedRemaining or 0) + granted)
			cur.strideProvokes = false
			cur.conditions = cur.conditions or {}
			cur.conditions.stepped = true
			cur._stridePos = startPos
			cur.movePreview = true
			cur.movePreviewKind = "step"
			cur.movePreviewStart = startPos
			cur.movePreviewBudget = granted
			cur.movePreviewLocked = false
			cur.movePreviewLockPos = nil
			cur.movePreviewSpeedAtLock = nil

			if (IsValid(actorEnt) and actorEnt:IsPlayer()) then
				actorEnt:SetNWBool("ixSf2eMovePreview", true)

				if (rpg.combat.SyncSpeedRemainingNW) then
					rpg.combat.SyncSpeedRemainingNW(actorEnt, cur.speedRemaining)
				end
			end

			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " Steps." end)

			if (IsValid(client)) then
				client:Notify("Step (5 ft). Move, then left click to confirm or right click to cancel.")
			end

			syncEncounter(enc)
		end
	elseif (actionId == "tumble_through") then
		if (rpg.HasCondition and rpg.HasCondition(cur, "prone")) then
			if (IsValid(client)) then
				client:Notify("You cannot Tumble Through while prone.")
			end

			return
		end

		local mode = string.lower(tostring(extraId or "land"))
		mode = string.match(mode, "mode:(%w+)") or mode
		mode = (mode == "fly" or mode == "swim" or mode == "climb") and mode or "land"

		local budget = 0
		local modeLabel = "Land"

		if (mode == "fly") then
			modeLabel = "Fly"

			if (actingAsCent and IsValid(actorEnt) and rpg.GetCentFlyingSpeed) then
				budget = math.floor(tonumber(rpg.GetCentFlyingSpeed(actorEnt)) or 0)
			else
				budget = math.floor(tonumber(cur.flyingSpeedFeet or cur.flyingSpeed) or 0)
			end
		elseif (mode == "swim") then
			modeLabel = "Swim"
			budget = math.floor(tonumber(cur.swimSpeedFeet or cur.swimSpeed) or 0)
		elseif (mode == "climb") then
			modeLabel = "Climb"
			budget = math.floor(tonumber(cur.climbSpeedFeet or cur.climbSpeed) or 0)
		else
			budget = math.floor(tonumber(cur.speedFeet) or 0)

			if (budget < 5) then
				budget = 25
			end
		end

		if (budget < 5) then
			if (IsValid(client)) then
				client:Notify(string.format("You have no %s Speed for Tumble Through.", modeLabel))
			end

			return
		end

		if (!rpg.combat.SpendAction(cur, 1, false)) then
			return
		end

		if (rpg.combat.RefreshCombatantVitals) then
			rpg.combat.RefreshCombatantVitals(cur)
		end

		local startPos = IsValid(actorEnt) and actorEnt:GetPos() or nil

		-- Full Speed Stride (or Climb/Fly/Swim). Acrobatics is rolled when entering a space.
		cur.speedRemaining = budget
		cur.strideProvokes = true
		cur.aooResolved = {}
		cur.aooHold = false
		cur._stridePos = startPos
		cur.movePreview = true
		cur.movePreviewKind = "tumble"
		cur.movePreviewMode = mode
		cur.movePreviewStart = startPos
		cur.movePreviewBudget = budget
		cur.movePreviewLocked = false
		cur.movePreviewLockPos = nil
		cur.movePreviewSpeedAtLock = nil
		cur.tumbleResolved = {}
		cur.tumbleDifficultIdx = nil

		if (IsValid(actorEnt) and actorEnt:IsPlayer()) then
			actorEnt:SetNWBool("ixSf2eAooHold", false)
			actorEnt:SetNWBool("ixSf2eMovePreview", true)

			if (rpg.combat.SyncSpeedRemainingNW) then
				rpg.combat.SyncSpeedRemainingNW(actorEnt, cur.speedRemaining)
			end
		end

		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s begins Tumble Through (%s, %d ft).",
				combatMsgName(cur, viewer), modeLabel, budget)
		end)

		if (IsValid(client)) then
			client:Notify(string.format(
				"Tumble Through (%s, %d ft). Entering within 4 ft of an unwilling creature requires Acrobatics.",
				modeLabel, budget))
		end

		syncEncounter(enc)
	elseif (actionId == "climb" or actionId == "fly" or actionId == "swim") then
		if (rpg.HasCondition and rpg.HasCondition(cur, "prone")) then
			if (IsValid(client)) then
				client:Notify("You must Stand or Crawl while prone.")
			end

			return
		end

		local budget = 0
		local label = "Climb"

		if (actionId == "fly") then
			label = "Fly"

			if (actingAsCent and IsValid(actorEnt) and rpg.GetCentFlyingSpeed) then
				budget = math.floor(tonumber(rpg.GetCentFlyingSpeed(actorEnt)) or 0)
			else
				budget = math.floor(tonumber(cur.flyingSpeedFeet or cur.flyingSpeed) or 0)
			end
		elseif (actionId == "swim") then
			label = "Swim"
			budget = math.floor(tonumber(cur.swimSpeedFeet or cur.swimSpeed) or 0)
		else
			budget = math.floor(tonumber(cur.climbSpeedFeet or cur.climbSpeed) or 0)
		end

		if (budget < 5) then
			if (IsValid(client)) then
				client:Notify(string.format("You have no %s Speed.", label))
			end

			return
		end

		if (!rpg.combat.SpendAction(cur, 1, false)) then
			return
		end

		if (rpg.combat.RefreshCombatantVitals) then
			rpg.combat.RefreshCombatantVitals(cur)
		end

		local startPos = IsValid(actorEnt) and actorEnt:GetPos() or nil

		cur.speedRemaining = budget
		cur.strideProvokes = true
		cur.aooResolved = {}
		cur.aooHold = false
		cur._stridePos = startPos
		cur.movePreview = true
		cur.movePreviewKind = "stride"
		cur.movePreviewStart = startPos
		cur.movePreviewBudget = budget
		cur.movePreviewLocked = false
		cur.movePreviewLockPos = nil
		cur.movePreviewSpeedAtLock = nil

		if (IsValid(actorEnt) and actorEnt:IsPlayer()) then
			actorEnt:SetNWBool("ixSf2eAooHold", false)
			actorEnt:SetNWBool("ixSf2eMovePreview", true)

			if (rpg.combat.SyncSpeedRemainingNW) then
				rpg.combat.SyncSpeedRemainingNW(actorEnt, cur.speedRemaining)
			end
		end

		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s uses %s (%d ft).", combatMsgName(cur, viewer), label, budget)
		end)

		if (IsValid(client)) then
			client:Notify(string.format("%s (%d ft). Move, then left click to confirm or right click to cancel.", label, budget))
		end

		syncEncounter(enc)
	elseif (actionId == "reload") then
		if (actingAsCent) then
			if (rpg.combat.SpendAction(cur, 1, false)) then
				rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " reloads." end)
				syncEncounter(enc)
			end
		else
			local weaponItem = resolveActiveWeaponItem()
			local ok, costOrErr = rpg.CombatReloadWeapon(client, weaponItem, cur)

			if (ok) then
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s reloads (%d action%s).",
						combatMsgName(cur, viewer), costOrErr, costOrErr == 1 and "" or "s")
				end)
				syncEncounter(enc)
			elseif (costOrErr == "no actions") then
				client:Notify("Not enough actions to reload.")
			end
		end
	elseif (actionId == "parry") then
		local parryWeapon = resolveActiveWeaponItem()

		if (!parryWeapon and rpg.GetUnarmedWeaponItem) then
			parryWeapon = rpg.GetUnarmedWeaponItem(actingAsCent and nil or client:GetCharacter(), {
				isCent = actingAsCent == true,
			})
		end

		if (!(rpg.CanParryWith and rpg.CanParryWith(parryWeapon, client:GetCharacter()))) then
			if (IsValid(client)) then
				client:Notify("You need a Parry weapon (trained+) or Inorganic fists to Parry.")
			end

			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			cur.conditions = cur.conditions or {}
			cur.conditions.raised_shield = true
			cur.shieldBlockAvailable = false
			cur.shieldHardness = 0
			cur.shieldAcBonus = 1
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Parries (+1 AC).", combatMsgName(cur, viewer))
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "raise_shield") then
		local shieldItem = (!actingAsCent and rpg.GetEquippedShieldItem) and rpg.GetEquippedShieldItem(client) or nil

		if (!actingAsCent and !shieldItem) then
			if (IsValid(client)) then
				client:Notify("You need an equipped shield to Raise a Shield.")
			end

			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			local acBonus = tonumber(shieldItem and (shieldItem.sfAcBonus or shieldItem.sfShieldBonus)) or 2
			local hardness = tonumber(shieldItem and shieldItem.sfHardness) or 5

			cur.conditions = cur.conditions or {}
			cur.conditions.raised_shield = true
			cur.shieldBlockAvailable = true
			cur.shieldHardness = hardness
			cur.shieldAcBonus = acBonus
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s raises a shield (+%d AC; Shield Block hardness %d).",
					combatMsgName(cur, viewer), acBonus, hardness)
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "drop_prone") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			rpg.ApplyProne(cur)
			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " drops prone." end)
			syncEncounter(enc)
		end
	elseif (actionId == "stand") then
		if (rpg.HasCondition and rpg.HasCondition(cur, "prone") and rpg.combat.SpendAction(cur, 1, false)) then
			rpg.ClearProne(cur)

			if (rpg.RefreshFlankingOffGuard) then
				rpg.RefreshFlankingOffGuard(enc)
			end

			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " Stands." end)
			syncEncounter(enc)
		end
	elseif (actionId == "crawl") then
		if (rpg.HasCondition and rpg.HasCondition(cur, "prone") and rpg.combat.SpendAction(cur, 1, false)) then
			cur.speedRemaining = math.min(cur.speedFeet or 25, (cur.speedRemaining or 0) + 5)

			if (IsValid(actorEnt) and actorEnt:IsPlayer() and rpg.combat.SyncSpeedRemainingNW) then
				rpg.combat.SyncSpeedRemainingNW(actorEnt, cur.speedRemaining)
			end

			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " Crawls." end)
			syncEncounter(enc)
		end
	elseif (actionId == "hide") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mod = athleticsCheck("stealth")
			local statusPen = rpg.GetStatusPenalty and rpg.GetStatusPenalty(cur) or 0
			local roll = math.random(1, 20)
			local total = roll + mod + statusPen
			local dc = 15
			local degree = rpg.DegreeOfSuccess(roll, total, dc)

			if (rpg.AnnounceCheckResult) then
				rpg.AnnounceCheckResult(client, "Hide", roll, total, dc, degree)
			end

			if (degree >= 2) then
				rpg.SetDetection(cur, "hidden")
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s Hides (Stealth %d vs DC %d) and is hidden.", combatMsgName(cur, viewer), total, dc)
				end)
			else
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s fails to Hide (Stealth %d vs DC %d).", combatMsgName(cur, viewer), total, dc)
				end)
			end

			syncEncounter(enc)
		end
	elseif (actionId == "sneak") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mod = athleticsCheck("stealth")
			local roll = math.random(1, 20)
			local total = roll + mod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(cur) or 0)
			local dc = 15
			local degree = rpg.DegreeOfSuccess(roll, total, dc)

			if (rpg.AnnounceCheckResult) then
				rpg.AnnounceCheckResult(client, "Sneak", roll, total, dc, degree)
			end

			cur.speedRemaining = math.min(cur.speedFeet or 25, (cur.speedRemaining or 0) + math.min(cur.speedFeet or 25, 15))

			if (degree >= 2) then
				rpg.SetDetection(cur, degree >= 3 and "undetected" or "hidden")
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Sneaks (Stealth %d vs DC %d): %s.",
					combatMsgName(cur, viewer), total, dc, rpg.DEGREE_NAMES[degree] or "?")
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "demoralize") then
		local target = Entity(targetIdx)

		if (!IsValid(target)) then
			client:Notify("Aim at a target first.")
			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mod = 0

			if (actingAsCent and IsValid(actorEnt) and actorEnt.GetCombatSheet) then
				mod = actorEnt:GetCombatSheet().perception or 0
			else
				local char = client:GetCharacter()
				mod = char and rpg.GetSkillModifier(char, "intimidation") or 0
			end

			local roll, total = rpg.RollCheck(client:GetCharacter() or client, mod)
			local dc = 10
			local tChar = target:IsPlayer() and target:GetCharacter() or nil

			if (tChar) then
				dc = 10 + rpg.GetSaveModifier(tChar, "will")
			else
				dc = 15
			end

			local degree = rpg.DegreeOfSuccess(roll, total, dc)

			if (rpg.AnnounceCheckResult) then
				rpg.AnnounceCheckResult(client, "Demoralize", roll, total, dc, degree)
			end

			local tC = enc.combatants[target:EntIndex()]

			if (degree >= 2 and tC) then
				rpg.combat.ApplyFrightened(enc, cur, tC, (degree >= 3) and 2 or 1, dc)
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s Demoralizes %s (Intimidation %d vs DC %d). Frightened %d.",
						combatMsgName(cur, viewer), combatMsgName(tC, viewer), total, dc, tC.conditions.frightened)
				end)
			else
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return string.format("%s fails to Demoralize (Intimidation %d vs DC %d).", combatMsgName(cur, viewer), total, dc)
				end)
			end

			syncEncounter(enc)
		end
	elseif (actionId == "seek") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mod = cur.perception or 0

			if (!actingAsCent) then
				local char = client:GetCharacter()
				mod = char and rpg.GetPerceptionModifier(char) or mod
			end

			local roll = math.random(1, 20)
			local total = roll + mod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(cur) or 0)
			local seekDc = 15
			local degree = rpg.DegreeOfSuccess(roll, total, seekDc)
			local found = 0

			if (rpg.AnnounceCheckResult) then
				rpg.AnnounceCheckResult(client, "Seek", roll, total, seekDc, degree)
			end

			for _, other in pairs(enc.combatants) do
				local det = rpg.GetDetection and rpg.GetDetection(other) or "observed"

				if ((det == "hidden" or det == "undetected") and rpg.combat.AreHostile(enc, cur.allegiance, other.allegiance)) then
					local dc = 15 + ((det == "undetected") and 2 or 0)

					if (total >= dc) then
						rpg.SetDetection(other, "observed")
						found = found + 1

						-- Operative Exploit Vulnerability mark
						local char = client:GetCharacter()
						local classDef = char and rpg.GetClassDef and rpg.GetClassDef(char)

						if (classDef and classDef.sf2eId == "operative") then
							cur.exploitTarget = other.entIndex
							local lvl = rpg.GetLevel(char)
							cur.exploitDice = (lvl >= 17 and "3d6") or (lvl >= 11 and "2d6") or "1d6"
						end
					end
				end
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Seeks (Perception %d) and reveals %d hidden combatant(s).",
					combatMsgName(cur, viewer), total, found)
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "grapple" or actionId == "shove" or actionId == "trip"
		or actionId == "disarm" or actionId == "reposition") then
		local target = Entity(targetIdx)

		if (!IsValid(target)) then
			client:Notify("Aim at a target first.")
			return
		end

		if (!rpg.combat.SpendAction(cur, 1, true)) then
			return
		end

		local tC = enc.combatants[target:EntIndex()]
		local mod = athleticsCheck("athletics")
		local roll = math.random(1, 20)
		local total = roll + mod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(cur) or 0) + rpg.combat.MapPenalty(cur, nil)
		local dc = 15

		if (target:IsPlayer() and target:GetCharacter()) then
			dc = 10 + rpg.GetAttributeModifier(target:GetCharacter(), "str") + rpg.ProficiencyBonus(rpg.GetLevel(target:GetCharacter()), rpg.GetSkillRank(target:GetCharacter(), "athletics"))
		end

		local degree = rpg.DegreeOfSuccess(roll, total, dc)
		local label = ({
			grapple = "Grapple",
			shove = "Shove",
			trip = "Trip",
			disarm = "Disarm",
			reposition = "Reposition",
		})[actionId] or actionId

		if (rpg.AnnounceCheckResult) then
			rpg.AnnounceCheckResult(client, label, roll, total, dc, degree)
		end

		local function grantFollowStride(feet)
			feet = math.max(5, math.floor(tonumber(feet) or 5))

			if (rpg.combat.RefreshCombatantVitals) then
				rpg.combat.RefreshCombatantVitals(cur)
			end

			local startPos = IsValid(actorEnt) and actorEnt:GetPos() or nil

			cur.speedRemaining = math.min(math.max(5, tonumber(cur.speedFeet) or 25), feet)
			cur.strideProvokes = true
			cur.movePreview = true
			cur.movePreviewKind = "stride"
			cur.movePreviewStart = startPos
			cur.movePreviewBudget = feet
			cur.movePreviewLocked = false
			cur.movePreviewLockPos = nil
			cur.movePreviewSpeedAtLock = nil

			if (IsValid(actorEnt) and actorEnt:IsPlayer()) then
				actorEnt:SetNWBool("ixSf2eMovePreview", true)

				if (rpg.combat.SyncSpeedRemainingNW) then
					rpg.combat.SyncSpeedRemainingNW(actorEnt, cur.speedRemaining)
				end
			end

			if (IsValid(client)) then
				client:Notify(string.format("Shove follow-up: Stride up to %d ft after them (same direction), then left click to confirm.", feet))
			end
		end

		if (degree == 0 and actionId == "shove") then
			-- Critical failure: lose balance and fall prone.
			if (rpg.ApplyProne) then
				rpg.ApplyProne(cur)
			end
		elseif (degree >= 2 and tC) then
			if (actionId == "grapple") then
				rpg.ApplyCondition(tC, "grabbed", true)
			elseif (actionId == "shove") then
				local shoveFeet = degree >= 3 and 10 or 5

				if (IsValid(actorEnt)) then
					local dir = actorEnt:GetForward()
					dir.z = 0

					if (dir:LengthSqr() < 0.001) then
						dir = Vector(1, 0, 0)
					else
						dir:Normalize()
					end

					target:SetPos(target:GetPos() + dir * (rpg.FeetToUnits(shoveFeet)))
				end

				-- Subordinate Stride for the same distance (included in Shove).
				grantFollowStride(shoveFeet)
			elseif (actionId == "trip") then
				rpg.ApplyProne(tC)
			elseif (actionId == "disarm") then
				rpg.ApplyCondition(tC, "off_guard", true)
				tC._disarmedUntil = (tC._disarmedUntil or 0) + 1

				if (target:IsPlayer()) then
					local wep = target:GetActiveWeapon()

					if (IsValid(wep) and wep:GetClass() != "ix_hands" and wep:GetClass() != "weapon_hands") then
						target:DropWeapon(wep)
					end
				end
			elseif (actionId == "reposition") then
				-- Destination is chosen only after a success so max-feet from degree applies.
				local maxFeet = degree >= 3 and 10 or 5

				cur._repositionPending = {
					targetIdx = target:EntIndex(),
					maxFeet = maxFeet,
					reachFeet = 5,
				}

				if (IsValid(client)) then
					net.Start("ixSf2eRepositionPlace")
					net.WriteUInt(target:EntIndex(), 16)
					net.WriteUInt(maxFeet, 8)
					net.WriteUInt(5, 8)
					net.Send(client)
				end
			end
		elseif (actionId == "reposition") then
			cur._repositionPending = nil
		end

		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s %s vs %s: Athletics %d vs DC %d is a %s.",
				combatMsgName(cur, viewer), label, tC and combatMsgName(tC, viewer) or "?",
				total, dc, rpg.DEGREE_NAMES[degree] or "?")
		end)
		syncEncounter(enc)
	elseif (actionId == "escape") then
		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mod = math.max(athleticsCheck("athletics"), athleticsCheck("acrobatics"))
			local roll = math.random(1, 20)
			local total = roll + mod
			local dc = 15
			local degree = rpg.DegreeOfSuccess(roll, total, dc)

			if (rpg.AnnounceCheckResult) then
				rpg.AnnounceCheckResult(client, "Escape", roll, total, dc, degree)
			end

			if (degree >= 2) then
				rpg.RemoveCondition(cur, "grabbed")
				rpg.RemoveCondition(cur, "restrained")
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Escapes (%d vs DC %d): %s.",
					combatMsgName(cur, viewer), total, dc, rpg.DEGREE_NAMES[degree] or "?")
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "feint") then
		local target = Entity(targetIdx)

		if (!IsValid(target)) then
			client:Notify("Aim at a target first.")
			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			local mod = athleticsCheck("deception")
			local roll = math.random(1, 20)
			local total = roll + mod
			local dc = 15
			local tChar = target:IsPlayer() and target:GetCharacter() or nil

			if (tChar) then
				dc = 10 + rpg.GetPerceptionModifier(tChar)
			end

			local degree = rpg.DegreeOfSuccess(roll, total, dc)

			if (rpg.AnnounceCheckResult) then
				rpg.AnnounceCheckResult(client, "Feint", roll, total, dc, degree)
			end

			local tC = enc.combatants[target:EntIndex()]

			if (degree >= 2 and tC) then
				rpg.ApplyCondition(tC, "off_guard", true)
				tC._feintOffGuardFrom = cur.entIndex
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s Feints vs %s (%d vs DC %d): %s.",
					combatMsgName(cur, viewer), tC and combatMsgName(tC, viewer) or "?",
					total, dc, rpg.DEGREE_NAMES[degree] or "?")
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "aid") then
		local target = Entity(targetIdx)

		if (!IsValid(target)) then
			client:Notify("Aim at an ally first.")
			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			local tC = enc.combatants[target:EntIndex()]

			-- Aid now feeds the shared aid window: the target's next check rolls
			-- an aid check with the same modifier and shows "+N Aid by Name".
			if (target:IsPlayer() and rpg.GrantAid) then
				local byName = (IsValid(client) and client:Name()) or (cur and cur.name) or "?"
				rpg.GrantAid(target, byName, 600)
				target:Notify(byName .. " is aiding you.")
			end

			if (tC) then
				tC.aidBonus = math.max(tonumber(tC.aidBonus) or 0, 1)
			end

			rpg.combat.BroadcastMsg(enc, function(viewer)
				return string.format("%s readies Aid for %s.",
					combatMsgName(cur, viewer), tC and combatMsgName(tC, viewer) or "?")
			end)
			syncEncounter(enc)
		end
	elseif (actionId == "stabilize") then
		local target = Entity(targetIdx)

		if (!IsValid(target) or !target:IsPlayer()) then
			client:Notify("Aim at a dying or unconscious ally.")
			return
		end

		local tChar = target:GetCharacter()
		local tC = enc.combatants[target:EntIndex()]
		local dying = tChar and (tonumber(tChar:GetData(rpg.DATA_DYING, 0)) or 0) or 0
		local pureUnconscious = target:GetNWBool("ixSf2eKnockedOut", false) and dying <= 0
			and !target:GetNWBool("ixSf2eDeathChoice", false)

		if (dying <= 0 and !pureUnconscious) then
			client:Notify("Aim at a dying or unconscious ally.")
			return
		end

		if (rpg.combat.SpendAction(cur, 2, false)) then
			rpg.combat.BroadcastMsg(enc, function(viewer)
				return combatMsgName(cur, viewer) .. " Stabilizes " .. (tC and combatMsgName(tC, viewer) or target:Name()) .. "."
			end)

			if (pureUnconscious) then
				rpg.WakeFromUnconscious(target, tC, "stabilize")
			elseif (tChar) then
				tChar:SetData(rpg.DATA_DYING, math.max(0, dying - 1))

				if ((tonumber(tChar:GetData(rpg.DATA_DYING, 0)) or 0) <= 0) then
					-- Dying cleared: stay unconscious until another Stabilize or a heal.
					local wounded = (tonumber(tChar:GetData(rpg.DATA_WOUNDED, 0)) or 0) + 1
					tChar:SetData(rpg.DATA_WOUNDED, wounded)
					rpg.ConvertDyingToUnconscious(target, tC)
					rpg.combat.BroadcastMsg(enc, function(viewer)
						return (tC and combatMsgName(tC, viewer) or target:Name())
							.. " is no longer dying but remains unconscious. Wounded " .. wounded .. "."
					end)
				elseif (tC) then
					tC.dying = math.max(0, math.floor(tonumber(tChar:GetData(rpg.DATA_DYING, 0)) or 0))
				end
			end

			syncEncounter(enc)
		end
	elseif (actionId == "interact") then
		-- Stims / grenades: thrown or area items resolve as Area Fire (spends its own actions).
		-- extraId "radio" is the Interact-consent path for radio chat: always a plain action spend.
		local weaponItem = resolveActiveWeaponItem()
		local isGrenade = extraId != "radio" and weaponItem and (
			(rpg.IsThrownGrenade and rpg.IsThrownGrenade(weaponItem))
			or (rpg.WeaponHasTrait and (rpg.WeaponHasTrait(weaponItem, "area") or rpg.WeaponHasTrait(weaponItem, "blast")))
		)
		local interactDoor = Entity(targetIdx)

		-- Doors cost 1 Interact action to open/close while in combat.
		if (IsValid(interactDoor) and rpg.IsCombatDoorTarget and rpg.IsCombatDoorTarget(interactDoor)) then
			local lockPlugin = ix.plugin.Get("locksystem")
			local doorLocked = lockPlugin and lockPlugin.IsDoorLockedByPlugin
				and lockPlugin:IsDoorLockedByPlugin(interactDoor) or false

			if (doorLocked) then
				client:Notify("That door is locked.")
			elseif (rpg.combat.SpendAction(cur, 1, false)) then
				if (rpg.ToggleCombatDoor) then
					rpg.ToggleCombatDoor(interactDoor, client)
				end
				rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " opens a door." end)
				syncEncounter(enc)
			end
		elseif (isGrenade) then
			rpg.combat.ResolveAreaFire(enc, cur, Entity(targetIdx), weaponItem, {
				autoFire = false,
				coverGrade = parseCoverExtra(extraId) or "none",
				coneDeg = 360
			})
		elseif (rpg.combat.SpendAction(cur, 1, false)) then
			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " Interacts with an item." end)
			syncEncounter(enc)
		end
	elseif (actionId == "ready") then
		if (rpg.combat.SpendAction(cur, 2, false)) then
			cur.conditions = cur.conditions or {}
			cur.conditions.ready_strike = true
			cur.readyAction = "strike" -- reaction; does not change initiative
			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " Readies a Strike (reaction)." end)
			syncEncounter(enc)
		end
	elseif (actionId == "cast_spell") then
		local target = Entity(targetIdx)

		if (!IsValid(target)) then
			target = client
		end

		-- Optional "|unease=<entIndex>" / "|overcharge" suffixes pick feat options.
		local spellId = tostring(extraId or "")
		local uneaseIdx, wantOvercharge = nil, false

		spellId = string.gsub(spellId, "|unease=(%d+)", function(n)
			uneaseIdx = tonumber(n)
			return ""
		end)
		spellId = string.gsub(spellId, "|overcharge", function()
			wantOvercharge = true
			return ""
		end)
		spellId = string.gsub(spellId, "^|+", ""):gsub("|+$", "")

		local overchargeChar
		local spellOpts

		if (wantOvercharge) then
			overchargeChar = client.GetCharacter and client:GetCharacter() or nil
			local normId = rpg.NormalizeSpellId and rpg.NormalizeSpellId(spellId) or spellId
			local spellDef = rpg.spells.list[normId]
			local sRank = spellDef and math.floor(tonumber(spellDef.rank) or 0) or 0
			local sCantrip = !spellDef or spellDef.cantrip or sRank <= 0
				or spellDef.focus or spellDef.cost == "focus"

			local isBio = spellDef and spellDef.tradition == "bioresonance"

			for _, trait in ipairs(spellDef and spellDef.traits or {}) do
				if (trait == "cantrip") then sCantrip = true end
				if (trait == "focus") then sCantrip = true end
				if (trait == "bioresonance") then isBio = true end
			end

			if (!overchargeChar or !rpg.HasFeat(overchargeChar, "synaptic_overcharge")
				or rpg.FeatUsedToday(overchargeChar, "synaptic_overcharge")
				or !spellDef or !isBio or sRank < 1 or sRank > 3 or sCantrip) then
				client:Notify("Synaptic Overcharge is not available for that spell.")
				return
			end

			spellOpts = {heightenBonus = 2}
		end

		if (rpg.combat.ResolveSpell(enc, cur, target, spellId, spellOpts) ~= false) then
			if (wantOvercharge and overchargeChar) then
				rpg.MarkFeatUsedToday(overchargeChar, "synaptic_overcharge")
				rpg.ApplyCondition(cur, "drained", 1)
				rpg.combat.BroadcastMsg(enc, function(viewer)
					return combatMsgName(cur, viewer) .. " overcharges the spell (Drained 1)."
				end)
				syncEncounter(enc)
			end

			if (uneaseIdx) then
				rpg.combat.TryUnease(enc, cur, client, tonumber(uneaseIdx))
			end
		end
	elseif (actionId == "broken_chord") then
		local char = client:GetCharacter()

		if (!char or !rpg.HasFeat(char, "broken_chord")) then
			client:Notify("You do not know Broken Chord.")
			return
		end

		if (rpg.combat.SpendAction(cur, 2, false)) then
			rpg.combat.BrokenChord(enc, cur, client, Entity(targetIdx), aimPos)
		end
	elseif (actionId == "battle_medicine") then
		local target = Entity(targetIdx)

		if (!IsValid(target) or !target:IsPlayer()) then
			target = client
		end

		-- SF2e: once per target per day (twice with Combat Medic), tracked on the
		-- healer's character so it survives across encounters and relogs.
		local canUse, used, max = rpg.CanBattleMedicine(client, target)

		if (!canUse) then
			if (max <= 0) then
				client:Notify("You do not know Battle Medicine.")
			else
				client:Notify("Battle Medicine already used on that target today.")
			end

			return
		end

		if (rpg.combat.SpendAction(cur, 1, false)) then
			if (rpg.RecordBattleMedicineUse) then
				rpg.RecordBattleMedicineUse(client, target)
			end

			if (rpg.TreatWounds) then
				rpg.TreatWounds(client, target)
			end

			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " uses Battle Medicine." end)
			syncEncounter(enc)
		end
	else
		local def = rpg.combatActions.list[actionId] or rpg.actions.list[actionId]
		local cost = def and tonumber(def.cost) or 1

		if (rpg.combat.SpendAction(cur, cost, def and def.map)) then
			rpg.combat.BroadcastMsg(enc, function(viewer) return combatMsgName(cur, viewer) .. " uses " .. (def and def.name or actionId) .. "." end)
			syncEncounter(enc)
		end
	end
end)

--- Allegiance for any combat participant, player or CENT.
local function allegianceFor(ent)
	if (!IsValid(ent)) then
		return rpg.DEFAULT_ALLEGIANCE_CENT
	end

	if (ent:IsPlayer()) then
		local character = ent:GetCharacter()

		return character and rpg.GetAllegiance(character) or rpg.DEFAULT_ALLEGIANCE_PLAYER
	end

	if (ent.GetCombatSheet) then
		local sheet = ent:GetCombatSheet()

		return sheet and sheet.allegiance or rpg.DEFAULT_ALLEGIANCE_CENT
	end

	return rpg.DEFAULT_ALLEGIANCE_CENT
end

--- Pull `client` and `entity` into a fresh encounter, or into an existing one
--- if either side is already fighting.
--- opts.solo = true skips party auto-pull (also see hook Sf2ePartySoloEngage).
--- opts.actorEntity = possessed CENT (or other body) that enters combat instead of `client`.
--- When actorEntity is set, `client` is forced to observer if they are a player.
function rpg.combat.StartBetween(client, entity, opts)
	opts = opts or {}

	if (!IsValid(client) or !IsValid(entity) or client == entity) then
		return false
	end

	local actor = IsValid(opts.actorEntity) and opts.actorEntity or client

	if (actor == entity) then
		return false
	end

	if (rpg.IsCentDead and rpg.IsCentDead(entity)) then
		if (IsValid(client)) then
			client:Notify("That unit is dead.")
		end

		return false
	end

	if (rpg.IsCentCorpse and rpg.IsCentCorpse(entity)) then
		if (IsValid(client)) then
			client:Notify("That unit is dead.")
		end

		return false
	end

	-- Only players and valid CENTs may enter combat. This also guards every
	-- caller (aim engage, net receivers, OOC strike, etc.) against generic
	-- entities like ix_container fridges being pulled into encounters.
	if (rpg.IsEngageCombatant and !rpg.IsEngageCombatant(entity)) then
		if (IsValid(client) and client:IsPlayer()) then
			client:Notify("That cannot be fought.")
		end

		return false
	end

	if (rpg.IsCentDead and rpg.IsCentDead(actor)) then
		if (IsValid(client)) then
			client:Notify("That unit is dead.")
		end

		return false
	end

	local solo = opts.solo == true
		or (rpg.party and rpg.party.ShouldSoloEngage and rpg.party.ShouldSoloEngage(client, entity, opts))

	local pullOpts = {
		solo = solo,
		attacker = actor,
		target = entity
	}

	local function pullParties(enc)
		if (!enc or solo or !rpg.party or !rpg.party.PullCompanionsIntoEncounter) then
			return
		end

		rpg.party.PullCompanionsIntoEncounter(enc, actor, pullOpts)
		rpg.party.PullCompanionsIntoEncounter(enc, entity, pullOpts)
	end

	local function ensureObserver(enc)
		if (!enc or !IsValid(client) or !client:IsPlayer() or actor == client) then
			return
		end

		if (rpg.combat.SetObserver) then
			rpg.combat.SetObserver(enc, client, true)
		end
	end

	local existing = rpg.combat.FindForEntity(actor) or rpg.combat.FindForEntity(entity)

	if (existing) then
		for _, ent in ipairs({actor, entity}) do
			if (rpg.combat.JoinEncounter) then
				rpg.combat.JoinEncounter(existing, ent, allegianceFor(ent))
			elseif (!existing.combatants[ent:EntIndex()]) then
				rpg.combat.AddCombatant(existing, ent, allegianceFor(ent))

				if (ent:IsPlayer()) then
					ent:SetNWBool("ixSf2eInCombat", true)
					ent:SetNWInt("ixSf2eCombatId", existing.id)
				elseif (ent.SetCombatId) then
					ent:SetCombatId(existing.id)
				end
			end
		end

		-- Late joiners also get guns/fists raised (can lower after).
		rpg.combat.SetCombatantWeaponStance(existing, true)

		pullParties(existing)
		ensureObserver(existing)

		-- Live fights must keep the current round/turn. SortInitiative resets both
		-- and was wiping client HUD state when admins received unrelated sync churn.
		if (existing.started == true and rpg.combat.RefreshOrder) then
			local actorChanged = rpg.combat.RefreshOrder(existing)

			if (actorChanged and rpg.combat.ActivateTurn) then
				rpg.combat.ActivateTurn(existing)
			else
				rpg.combat.Sync(existing)
			end
		else
			rpg.combat.SortInitiative(existing)
			rpg.combat.Sync(existing)
		end

		rpg.combat.BroadcastMsg(existing, "Combatants joined the encounter.")

		return true
	end

	local enc = rpg.combat.Begin({
		{ent = actor, allegiance = allegianceFor(actor)},
		{ent = entity, allegiance = allegianceFor(entity)}
	})

	pullParties(enc)
	ensureObserver(enc)

	if (enc and rpg.combat.SortInitiative) then
		rpg.combat.SortInitiative(enc)
		rpg.combat.Sync(enc)
	end

	return true
end

--- Track grenade item UIDs so a voided engagement blast can refund the throwable.
hook.Add("PlayerSwitchWeapon", "ixSf2eTrackGrenadeEngagement", function(ply, _old, newWep)
	if (!IsValid(ply) or !IsValid(newWep) or !istable(newWep.ixItem)) then
		return
	end

	local item = newWep.ixItem

	if (item.isGrenade or item.sfGrenade == true) then
		ply.ixSf2eLastGrenadeUID = item.uniqueID
		ply.ixSf2eGrenadeRefunded = nil
	end
end)

local engagementNotifyUntil = {}

local function resolveEngagementAttacker(ent, dmg)
	local attacker = IsValid(ent) and ent or nil

	if (dmg) then
		attacker = dmg:GetAttacker()
	end

	if (IsValid(attacker) and attacker:IsWeapon()) then
		attacker = attacker:GetOwner()
	end

	if ((!IsValid(attacker) or !attacker:IsPlayer()) and dmg) then
		local inf = dmg:GetInflictor()

		if (IsValid(inf)) then
			if (inf:IsPlayer()) then
				attacker = inf
			elseif (inf:IsWeapon()) then
				attacker = inf:GetOwner()
			elseif (IsValid(inf:GetOwner()) and inf:GetOwner():IsPlayer()) then
				attacker = inf:GetOwner()
			end
		end
	end

	if (IsValid(attacker) and attacker:IsPlayer()) then
		return attacker
	end
end

local function engagementWeaponItem(attacker)
	if (!IsValid(attacker)) then
		return nil
	end

	local wep = attacker:GetActiveWeapon()

	if (IsValid(wep) and istable(wep.ixItem)) then
		return wep.ixItem
	end
end

local function sameEncounter(attacker, target)
	local encA = rpg.combat.FindForEntity(attacker)
	local encB = rpg.combat.FindForEntity(target)

	return encA and encB and encA == encB
end

local function canEngageTarget(attacker, target)
	if (!ix.config.Get("havenRpgAttackStartsCombat", true)) then
		return false
	end

	if (!IsValid(attacker) or !attacker:IsPlayer()) then
		return false
	end

	if (!rpg.IsEngageCombatant or !rpg.IsEngageCombatant(target) or attacker == target) then
		return false
	end

	if (sameEncounter(attacker, target)) then
		return false
	end

	local character = attacker:GetCharacter()

	if (!character) then
		return false
	end

	if (rpg.IsSheetComplete and !rpg.IsSheetComplete(character) and !attacker:IsAdmin()) then
		if ((attacker.ixSf2eEngageSheetWarn or 0) < CurTime()) then
			attacker.ixSf2eEngageSheetWarn = CurTime() + 3
			attacker:Notify("Build your character sheet with /respec before starting combat.")
		end

		return false
	end

	return true
end

local function notifyEngagementStarted(attacker, target)
	local notifyKey = tostring(attacker:SteamID64() or attacker:EntIndex()) .. "_" .. tostring(target:EntIndex())
	local now = CurTime()
	local notify = !engagementNotifyUntil[notifyKey] or now > engagementNotifyUntil[notifyKey]

	engagementNotifyUntil[notifyKey] = now + 0.75

	if (!rpg.combat.StartBetween(attacker, target) or !notify) then
		return false
	end

	local enc = rpg.combat.FindForEntity(attacker)

	if (enc and enc.started == true) then
		attacker:Notify("Pulled into combat.")
	else
		attacker:Notify("Combat formed. Roll initiative, then Start Combat.")
	end

	return true
end

local function refundGrenadeIfNeeded(attacker)
	if (!IsValid(attacker) or attacker.ixSf2eGrenadeRefunded) then
		return
	end

	local uid = attacker.ixSf2eLastGrenadeUID

	if (!isstring(uid) or uid == "" or !ix.item.list[uid]) then
		return
	end

	local char = attacker:GetCharacter()

	if (!char or !char.GetInventory) then
		return
	end

	local inv = char:GetInventory()

	if (inv and not inv:Add(uid)) then
		ix.item.Spawn(uid, attacker)
	end

	attacker.ixSf2eGrenadeRefunded = true
end

local function tryEngageFromAim(ply, target, opts)
	opts = opts or {}

	if (!IsValid(ply) or !IsValid(target)) then
		return false
	end

	if (!rpg.CanEngageWithRaisedWeapon or !rpg.CanEngageWithRaisedWeapon(ply)) then
		return false
	end

	local actor = ply
	local cent = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)

	if (IsValid(cent)) then
		actor = cent
	end

	if (actor == target or target == ply) then
		return false
	end

	if (!canEngageTarget(ply, target)) then
		return false
	end

	-- Net path already matched the client's halo. Server soft-aim is unreliable while
	-- possessing because ShootPos / eye traces start inside the CENT mesh.
	if (!opts.fromClientHalo) then
		local pad = IsValid(cent) and 28 or 10

		if (rpg.IsEngageAimOnTarget and !rpg.IsEngageAimOnTarget(ply, target, {padDeg = pad})) then
			return false
		end
	end

	local now = CurTime()

	if ((ply.ixSf2eEngageAt or 0) > now) then
		return true
	end

	ply.ixSf2eEngageAt = now + 0.35

	if (actor != ply) then
		local notifyKey = tostring(ply:SteamID64() or ply:EntIndex()) .. "_" .. tostring(target:EntIndex())
		local notify = !engagementNotifyUntil[notifyKey] or now > engagementNotifyUntil[notifyKey]

		engagementNotifyUntil[notifyKey] = now + 0.75

		if (!rpg.combat.StartBetween(ply, target, {actorEntity = actor}) or !notify) then
			return false
		end

		local enc = rpg.combat.FindForEntity(actor)
		local actorName = (IsValid(actor) and actor.GetCentName and actor:GetCentName()) or "the CENT"

		if (enc and enc.started == true) then
			ply:Notify("Pulled into combat as " .. actorName .. ".")
		else
			ply:Notify("Combat formed as " .. actorName .. ". Start Combat when ready.")
		end

		return true
	end

	return notifyEngagementStarted(ply, target)
end

--- Client reports the haloed engage target on left click (matches what they see).
net.Receive("ixSf2eEngageTarget", function(_, ply)
	if (!IsValid(ply)) then
		return
	end

	local target = net.ReadEntity()

	tryEngageFromAim(ply, target, {fromClientHalo = true})
end)

--- Fallback: raised-weapon left click with server soft aim (no net / prediction edge cases).
hook.Add("StartCommand", "ixSf2eEngageIntercept", function(ply, cmd)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	if (!cmd:KeyDown(IN_ATTACK)) then
		return
	end

	if (!rpg.CanEngageWithRaisedWeapon or !rpg.CanEngageWithRaisedWeapon(ply)) then
		return
	end

	local target = rpg.FindEngageAimTarget and select(1, rpg.FindEngageAimTarget(ply))

	if (!IsValid(target) or !canEngageTarget(ply, target)) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
	tryEngageFromAim(ply, target)
end)

--- Grenades still throw; blast pulls into combat and refunds the throwable.
hook.Add("EntityTakeDamage", "ixSf2eGrenadeStartsCombat", function(target, dmg)
	if (!IsValid(target) or !dmg) then
		return
	end

	if (!ix.config.Get("havenRpgAttackStartsCombat", true)) then
		return
	end

	if (!rpg.IsEngageCombatant or !rpg.IsEngageCombatant(target)) then
		return
	end

	local dtype = dmg:GetDamageType() or 0

	if (bit.band(dtype, DMG_BLAST) == 0) then
		return
	end

	local attacker = resolveEngagementAttacker(nil, dmg)

	if (!IsValid(attacker) or !canEngageTarget(attacker, target)) then
		return
	end

	local item = engagementWeaponItem(attacker)
	local fromGrenade = istable(item) and (item.isGrenade or item.sfGrenade == true)

	if (!fromGrenade and !isstring(attacker.ixSf2eLastGrenadeUID)) then
		return
	end

	dmg:SetDamage(0)
	dmg:ScaleDamage(0)
	refundGrenadeIfNeeded(attacker)
	notifyEngagementStarted(attacker, target)

	return true
end)

--- Helix resolves an entity menu choice to `entity:OnSelect<Option>(client, data)`,
--- falling back to `entity:OnOptionSelected`. For players that fallback fires the
--- `OnPlayerOptionSelected` hook, so that is where "Start Combat" is handled.
--- The menu itself is populated client-side in cl_combat_hud.lua.
hook.Add("OnPlayerOptionSelected", "ixSf2eStartCombat", function(target, client, option)
	if (option != "Start Combat" and option != "Pull Into Combat") then
		return
	end

	if (!IsValid(client) or !IsValid(target)) then
		return
	end

	local character = client:GetCharacter()

	if (!character or !rpg.IsSheetComplete(character)) then
		client:Notify("Build your character sheet with /respec first.")
		return
	end

	if (rpg.combat.StartBetween(client, target)) then
		local enc = rpg.combat.FindForEntity(client)

		if (enc and enc.started == true) then
			client:Notify("Pulled into combat.")
		else
			client:Notify("Combat formed. Roll initiative, then Start Combat.")
		end
	end
end)

hook.Add("PlayerDisconnected", "ixSf2eCombatDisconnect", function(client)
	if (IsValid(client)) then
		local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

		if (enc and (tonumber(enc.autoPossessGm) or 0) == client:EntIndex()) then
			enc.autoPossessGm = nil
		end
	end

	if (rpg.combat and rpg.combat.MarkPlayerDisconnected) then
		rpg.combat.MarkPlayerDisconnected(client)
	end
end)

--- Acrobatics vs the blocker's Reflex DC when first entering their 4 ft bubble during Tumble Through.
function rpg.combat.TryTumbleThroughCheck(enc, mover, moverEnt, other, otherEnt)
	if (!enc or !mover or !IsValid(moverEnt)) then
		return false
	end

	local client = moverEnt:IsPlayer() and moverEnt or nil
	local mod = 0

	if (IsValid(client) and client:GetCharacter() and rpg.GetSkillModifier) then
		mod = rpg.GetSkillModifier(client:GetCharacter(), "acrobatics") or 0
	elseif (mover.isCent and IsValid(moverEnt) and moverEnt.GetCombatSheet) then
		mod = (moverEnt:GetCombatSheet().perception or 0)
	end

	local roll = math.random(1, 20)
	local total = roll + mod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(mover) or 0)
	local dc = 15
	local otherChar = IsValid(otherEnt) and otherEnt:IsPlayer() and otherEnt:GetCharacter() or nil

	if (otherChar and rpg.GetClassDC) then
		dc = rpg.GetClassDC(otherChar)
	elseif (istable(other) and other.isCent and IsValid(otherEnt) and otherEnt.GetCombatSheet) then
		local sheet = otherEnt:GetCombatSheet()
		dc = 10 + (tonumber(sheet.ac) or 10) - 10 + (tonumber(sheet.level) or 1)
	end

	local degree = rpg.DegreeOfSuccess(roll, total, dc)

	if (rpg.AnnounceCheckResult and IsValid(client)) then
		rpg.AnnounceCheckResult(client, "Tumble Through", roll, total, dc, degree)
	end

	rpg.combat.BroadcastMsg(enc, function(viewer)
		local moverName = combatMsgName(mover, viewer)
		local otherName = istable(other) and combatMsgName(other, viewer) or "?"

		return string.format("%s Tumbles Through %s: Acrobatics %d vs Reflex DC %d is a %s.",
			moverName, otherName, total, dc, (rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[degree]) or "?")
	end)

	if (degree >= 2) then
		if (IsValid(client)) then
			client:Notify("Tumble Through succeeded. Their space is difficult terrain.")
		end

		return true
	end

	-- Failure: movement ends (budget already cleared by ResolveProximityMove).
	if (IsValid(moverEnt) and moverEnt:IsPlayer()) then
		moverEnt:SetNWBool("ixSf2eMovePreview", false)

		if (rpg.combat.SyncSpeedRemainingNW) then
			rpg.combat.SyncSpeedRemainingNW(moverEnt, 0)
		end
	end

	if (IsValid(client)) then
		client:Notify("Tumble Through failed. Your movement ends.")
	end

	if (rpg.combat.Sync) then
		rpg.combat.Sync(enc)
	end

	return false
end

hook.Add("PlayerTick", "ixSf2eAooStride", function(ply)
	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eInCombat", false)) then
		return
	end

	local enc = rpg.combat.Get(ply:GetNWInt("ixSf2eCombatId", 0))
	local mover = enc and enc.combatants[ply:EntIndex()]

	if (!mover) then
		return
	end

	if (mover.aooHold) then
		if (mover._stridePos) then
			ply:SetPos(mover._stridePos)
			ply:SetLocalVelocity(vector_origin)
			ply:SetVelocity(vector_origin)
		end

		return
	end

	if (!mover.strideProvokes or (tonumber(mover.speedRemaining) or 0) <= 0) then
		mover._stridePos = ply:GetPos()
		return
	end

	local oldPos = mover._stridePos
	local newPos = ply:GetPos()

	if (!oldPos) then
		mover._stridePos = newPos
		return
	end

	if (oldPos:DistToSqr(newPos) < 4) then
		return
	end

	local haltPos = rpg.combat.OfferAttacksOfOpportunity(enc, mover, oldPos, newPos)

	if (haltPos) then
		ply:SetPos(haltPos)
		ply:SetLocalVelocity(vector_origin)
		ply:SetVelocity(vector_origin)
		mover._stridePos = haltPos
		return
	end

	mover._stridePos = newPos
end)

net.Receive("ixSf2eAooAnswer", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local offerId = net.ReadUInt(16)
	local encId = net.ReadUInt(16)
	local accept = net.ReadBool()
	local enc = rpg.combat.Get(encId)

	if (!enc) then
		return
	end

	for _, offer in ipairs(enc.aooOffers or {}) do
		if (offer.id == offerId and !offer.resolved and offer.asker == client) then
			resolveAooOffer(enc, offer, accept)
			break
		end
	end
end)

local function clearMovePreviewFlags(c, actorEnt)
	if (!c) then
		return
	end

	c.movePreview = nil
	c.movePreviewKind = nil
	c.movePreviewLocked = nil
	c.movePreviewStart = nil
	c.movePreviewLockPos = nil
	c.movePreviewBudget = nil
	c.movePreviewSpeedAtLock = nil

	if (IsValid(actorEnt) and actorEnt:IsPlayer()) then
		actorEnt:SetNWBool("ixSf2eMovePreview", false)
	elseif (IsValid(actorEnt) and actorEnt.SetNWBool) then
		actorEnt:SetNWBool("ixSf2eMovePreview", false)
	end
end

--- Resolve the combatant whose Stride/Step is active (possessed CENT or the player).
local function resolveMovePreviewActor(client)
	if (!IsValid(client)) then
		return nil, nil, nil, nil
	end

	local possessIdx = tonumber(client:GetNWInt("ixSf2ePossessCent", 0)) or 0
	local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

	if (!enc and possessIdx > 0 and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(Entity(possessIdx)))
	end

	if (!enc and rpg.combat.FindForEntity) then
		enc = select(1, rpg.combat.FindForEntity(client))
	end

	if (!enc) then
		return nil, nil, nil, nil
	end

	local cur = rpg.combat.Current(enc)
	local mine = enc.combatants[client:EntIndex()]

	if (possessIdx > 0 and enc.combatants[possessIdx]) then
		mine = enc.combatants[possessIdx]
	end

	-- Prefer whoever is actually mid-stride if both somehow exist.
	if (mine and !mine.movePreview and cur and enc.combatants[cur.entIndex]
		and enc.combatants[cur.entIndex].movePreview) then
		mine = enc.combatants[cur.entIndex]
	end

	local actorEnt = client

	if (mine) then
		local ent = Entity(tonumber(mine.entIndex) or 0)

		if (IsValid(ent)) then
			actorEnt = ent
		end
	end

	return enc, cur, mine, actorEnt
end

local function placeMoveActor(actorEnt, pos)
	if (!IsValid(actorEnt) or !isvector(pos)) then
		return
	end

	actorEnt:SetPos(pos)

	if (actorEnt:IsPlayer()) then
		actorEnt:SetLocalVelocity(vector_origin)
		actorEnt:SetVelocity(vector_origin)
	elseif (rpg.PlantCentFeet) then
		rpg.PlantCentFeet(actorEnt)
	end
end

net.Receive("ixSf2eCombatMoveConfirm", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local enc, cur, mine, actorEnt = resolveMovePreviewActor(client)

	if (!enc or !cur or !mine or cur.entIndex != mine.entIndex or !mine.movePreview) then
		return
	end

	if (mine.aooHold) then
		client:Notify("Resolve the Attack of Opportunity first.")
		return
	end

	-- Confirming ends the Stride/Step: leftover Speed cannot be spent walking afterward.
	clearMovePreviewFlags(mine, actorEnt)
	mine.strideProvokes = false
	mine.speedRemaining = 0

	if (IsValid(actorEnt) and actorEnt:IsPlayer() and rpg.combat.SyncSpeedRemainingNW) then
		rpg.combat.SyncSpeedRemainingNW(actorEnt, 0)
	end

	syncEncounter(enc)
	client:Notify("Movement confirmed.")
end)

net.Receive("ixSf2eCombatMoveCancel", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local enc, cur, mine, actorEnt = resolveMovePreviewActor(client)

	if (!enc or !cur or !mine or cur.entIndex != mine.entIndex or !mine.movePreview) then
		return
	end

	if (mine.aooHold) then
		client:Notify("Resolve the Attack of Opportunity first.")
		return
	end

	local locked = mine.movePreviewLocked == true
	local lockPos = mine.movePreviewLockPos
	local startPos = mine.movePreviewStart

	if (locked and isvector(lockPos)) then
		placeMoveActor(actorEnt, lockPos)
		mine._stridePos = lockPos
		mine.speedRemaining = math.max(0, tonumber(mine.movePreviewSpeedAtLock) or 0)

		if (rpg.combat.SyncSpeedRemainingNW and IsValid(actorEnt) and actorEnt:IsPlayer()) then
			rpg.combat.SyncSpeedRemainingNW(actorEnt, mine.speedRemaining)
		end

		-- Keep preview active so they can finish remaining movement from the interrupt.
		client:Notify("Returned to the interruption point. Remaining movement kept.")
		syncEncounter(enc)
		return
	end

	if (isvector(startPos)) then
		placeMoveActor(actorEnt, startPos)
	end

	mine._stridePos = startPos
	mine.speedRemaining = 0
	mine.strideProvokes = false
	mine.actions = (tonumber(mine.actions) or 0) + 1

	if (mine.conditions) then
		mine.conditions.stepped = nil
	end

	clearMovePreviewFlags(mine, actorEnt)

	if (rpg.combat.SyncSpeedRemainingNW and IsValid(actorEnt) and actorEnt:IsPlayer()) then
		rpg.combat.SyncSpeedRemainingNW(actorEnt, 0)
	end

	syncEncounter(enc)
	client:Notify("Movement cancelled. Action refunded.")
end)

----------------------------------------------------------------
-- Combat Interact gates: bag moves, bag drops, equips, door unlocks
----------------------------------------------------------------

util.AddNetworkString("ixSf2eInteractPermit")
util.AddNetworkString("ixSf2eInteractPermitResult")
util.AddNetworkString("ixSf2eCombatPickupAsk")

local interactPermitSeq = 0
local INTERACT_PERMIT_TTL = 10

local function bagUI()
	return ix.haven and ix.haven.bagUI
end

local function isBagInvID(character, invID)
	local ui = bagUI()
	return ui and ui.CharacterOwnsBagInventory and ui.CharacterOwnsBagInventory(character, invID) == true
end

local function isArmorItem(item)
	if (!istable(item)) then return false end
	if (item.sfArmorCategory) then return true end
	return string.lower(tostring(item.category or "")) == "armor"
end

local function actorFromInventory(inv)
	if (!inv or !inv.GetOwner) then return nil end
	local owner = inv:GetOwner()
	if (IsValid(owner) and owner:IsPlayer()) then return owner end
	return nil
end

local function combatantFor(ply)
	if (!IsValid(ply) or !ply:IsPlayer()) then return nil end
	if (!ply:GetNWBool("ixSf2eInCombat", false)) then return nil end
	local enc = rpg.combat.FindForEntity(ply)
	return enc and enc.combatants and enc.combatants[ply:EntIndex()] or nil
end

--- Encounter + acting combatant for Interact spends. Requires combat started and your turn
--- (player body or possessed CENT). Returns enc, combatant, errReason.
local function interactTurnCombatant(ply)
	if (!IsValid(ply) or !ply:IsPlayer() or !ply:GetNWBool("ixSf2eInCombat", false)) then
		return nil, nil, "Not in combat."
	end

	local enc = rpg.combat.Get(ply:GetNWInt("ixSf2eCombatId", 0))
		or select(1, rpg.combat.FindForEntity(ply))

	if (!enc or enc.status == (rpg.COMBAT_STATUS and rpg.COMBAT_STATUS.ENDED)) then
		return nil, nil, "Not in combat."
	end

	if (enc.started != true) then
		return nil, nil, "Wait until combat has started."
	end

	local cur = rpg.combat.Current(enc)

	if (!cur) then
		return nil, nil, "Wait until combat has started."
	end

	local possessIdx = tonumber(ply:GetNWInt("ixSf2ePossessCent", 0)) or 0
	local mine = enc.combatants and enc.combatants[ply:EntIndex()] or nil
	local possessed = (possessIdx > 0 and enc.combatants) and enc.combatants[possessIdx] or nil
	local actor

	if (possessed and cur == possessed) then
		actor = possessed
	elseif (mine and cur == mine) then
		actor = mine
	end

	if (!actor) then
		return nil, nil, "You can only do that on your turn."
	end

	if (actor.observer == true or actor.left == true
		or (rpg.combat.IsCombatantDownedOrDead and rpg.combat.IsCombatantDownedOrDead(actor))) then
		return nil, nil, "You cannot act right now."
	end

	return enc, actor, nil
end

function rpg.SpendInteractActions(ply, cost)
	local enc, c = interactTurnCombatant(ply)
	if (!c) then return false end

	if (rpg.combat.SpendAction(c, cost, false) != true) then
		return false
	end

	if (enc) then
		syncEncounter(enc)
	end

	return true
end

local function replyPermit(client, ok, pid, reason)
	net.Start("ixSf2eInteractPermitResult")
	net.WriteString(pid or "")
	net.WriteBool(ok == true)
	net.WriteString(reason or "")
	net.Send(client)
end

local function storePermit(client, op, params)
	client._sf2eInteractPermits = client._sf2eInteractPermits or {}
	local now = CurTime()
	for id, p in pairs(client._sf2eInteractPermits) do
		if (now - (p.at or 0) > INTERACT_PERMIT_TTL) then
			client._sf2eInteractPermits[id] = nil
		end
	end
	interactPermitSeq = interactPermitSeq + 1
	local pid = "ip" .. interactPermitSeq
	client._sf2eInteractPermits[pid] = {op = op, params = params or {}, at = now}
	return pid
end

function rpg.ConsumeInteractPermit(client, op, params)
	params = params or {}
	local store = client and client._sf2eInteractPermits
	if (!store) then return false end
	local now = CurTime()
	local bestId, bestScore
	for id, p in pairs(store) do
		if (now - (p.at or 0) > INTERACT_PERMIT_TTL) then
			store[id] = nil
		elseif (p.op == op) then
			local score = 0
			local pm = p.params or {}
			if (params.itemID ~= nil and pm.itemID == params.itemID) then score = score + 4 end
			if (params.invID ~= nil and pm.invID == params.invID) then score = score + 2 end
			if (params.fromInv ~= nil and pm.fromInv == params.fromInv) then score = score + 1 end
			if (params.toInv ~= nil and pm.toInv == params.toInv) then score = score + 1 end
			if (bestScore == nil or score > bestScore) then
				bestId, bestScore = id, score
			end
		end
	end
	if (bestId and (params.itemID == nil or bestScore >= 4)) then
		store[bestId] = nil
		return true
	end
	return false
end

net.Receive("ixSf2eInteractPermit", function(_, client)
	if (!IsValid(client) or !client:IsPlayer()) then return end
	local op = net.ReadString()
	local params = net.ReadTable() or {}
	local enc, c, turnErr = interactTurnCombatant(client)
	local char = client:GetCharacter()

	if (!c or !char) then
		replyPermit(client, false, nil, turnErr or "Not in combat.")
		return
	end

	local cost = 0
	if (op == "equip") then
		local item = ix.item and ix.item.instances and ix.item.instances[tonumber(params.itemID or 0)]
		if (!item) then
			replyPermit(client, false, nil, "Unknown item.")
			return
		end
		if (isArmorItem(item)) then
			replyPermit(client, false, nil, "Armor cannot be equipped in combat.")
			return
		end
		cost = isBagInvID(char, item.invID) and 2 or 1
	elseif (op == "move") then
		if (!isBagInvID(char, params.fromInv) and !isBagInvID(char, params.toInv)) then
			replyPermit(client, false, nil, "Not a backpack move.")
			return
		end
		cost = 1
	elseif (op == "drop") then
		if (!isBagInvID(char, params.invID)) then
			replyPermit(client, false, nil, "Not a backpack drop.")
			return
		end
		cost = 1
	elseif (op == "take") then
		local itemID = tonumber(params.itemID or 0) or 0
		local item = itemID > 0 and ix.item and ix.item.instances and ix.item.instances[itemID]
		if (!item or !IsValid(item.entity)) then
			-- Entity may not be bound on the instance yet; allow if the world ent still holds this id.
			local ent = Entity(tonumber(params.entIndex or 0) or 0)
			if (!IsValid(ent) or ent:GetClass() != "ix_item" or tonumber(ent.ixItemID) != itemID) then
				replyPermit(client, false, nil, "Item is no longer available.")
				return
			end
		end
		cost = 1
	else
		replyPermit(client, false, nil, "Unknown action.")
		return
	end

	if (!rpg.combat.SpendAction(c, cost, false)) then
		replyPermit(client, false, nil, "Not enough actions.")
		return
	end

	if (enc) then
		syncEncounter(enc)
	end

	replyPermit(client, true, storePermit(client, op, params), "")
end)

-- Bag <-> main inventory moves cost 1 Interact action in combat.
hook.Add("CanTransferItem", "ixSf2eCombatBagMoveGate", function(item, curInv, inv)
	local actor = actorFromInventory(curInv) or actorFromInventory(inv)
	if (!actor or !combatantFor(actor)) then return end
	local char = actor:GetCharacter()
	if (!char) then return end
	local curID = curInv and curInv.GetID and curInv:GetID()
	local newID = inv and inv.GetID and inv:GetID()
	if (!curID or !newID) then return end -- world pseudo-inventory etc: handled elsewhere
	local curBag = isBagInvID(char, curID)
	local newBag = isBagInvID(char, newID)
	if (!curBag and !newBag) then return end
	local mainInv = char.GetInventory and char:GetInventory()
	local mainID = mainInv and mainInv.GetID and mainInv:GetID()
	local crossesMain = (curBag and tonumber(newID) == tonumber(mainID))
		or (newBag and tonumber(curID) == tonumber(mainID))
		or (curBag and newBag)
	if (!crossesMain) then return end
	if (rpg.ConsumeInteractPermit(actor, "move", {
		itemID = istable(item) and item.id or nil,
		fromInv = curID,
		toInv = newID
	})) then
		return
	end
	actor:Notify("Moving items to/from your backpack in combat costs an Interact action.")
	return false
end)

-- Dropping from a bag inventory costs 1 Interact action; main inventory drops are free.
hook.Add("CanPlayerInteractItem", "ixSf2eCombatBagDropGate", function(client, action, item, data)
	if (action != "drop" or !IsValid(client) or !client:IsPlayer()) then return end
	if (!combatantFor(client)) then return end
	local char = client:GetCharacter()
	if (!char) then return end
	local itemID = isnumber(item) and item or (istable(item) and item.id)
	local inst = itemID and ix.item and ix.item.instances and ix.item.instances[itemID]
	if (!inst or !inst.invID or !isBagInvID(char, inst.invID)) then return end
	if (rpg.ConsumeInteractPermit(client, "drop", {itemID = itemID, invID = inst.invID})) then
		return
	end
	client:Notify("Dropping items from your backpack in combat costs an Interact action.")
	return false
end)

-- World pickups cost 1 Interact action in combat (consent + pre-pay via permit).
hook.Add("CanPlayerTakeItem", "ixSf2eCombatPickupGate", function(client, item)
	if (!IsValid(client) or !client:IsPlayer() or !combatantFor(client)) then
		return
	end

	local itemID
	local entIndex = 0

	if (isentity(item) and IsValid(item)) then
		itemID = item.ixItemID
		entIndex = item:EntIndex()
	elseif (istable(item)) then
		itemID = item.id
		entIndex = IsValid(item.entity) and item.entity:EntIndex() or 0
	elseif (isnumber(item)) then
		itemID = item
	end

	if (rpg.ConsumeInteractPermit(client, "take", {itemID = itemID, entIndex = entIndex})) then
		return
	end

	client:Notify("Picking up items in combat costs an Interact action.")
	return false
end)

-- E-use on world items in combat: block the free take and ask the client for Interact consent.
hook.Add("PlayerUse", "ixSf2eCombatPickupAsk", function(ply, ent)
	if (!IsValid(ply) or !ply:IsPlayer() or !IsValid(ent) or ent:GetClass() != "ix_item") then
		return
	end

	if (!combatantFor(ply)) then
		return
	end

	local itemID = tonumber(ent.ixItemID) or 0

	if (itemID <= 0) then
		return
	end

	local _, actor, turnErr = interactTurnCombatant(ply)

	if (!actor) then
		local now = CurTime()

		if ((ply._sf2ePickupDenyAt or 0) + 1.25 <= now) then
			ply._sf2ePickupDenyAt = now
			ply:Notify(turnErr or "You cannot pick that up right now.")
		end

		return false
	end

	local now = CurTime()

	if ((ply._sf2ePickupAskAt or 0) + 1.25 > now) then
		return false
	end

	ply._sf2ePickupAskAt = now

	net.Start("ixSf2eCombatPickupAsk")
		net.WriteEntity(ent)
		net.WriteUInt(itemID, 32)
	net.Send(ply)

	return false
end)

-- Door helpers shared by the Interact action and the PlayerUse block.
local function isDoorLikeEntity(ent)
	if (!IsValid(ent)) then return false end
	if (ent._sf2eDoorLike ~= nil) then return ent._sf2eDoorLike end
	local result = ent:IsDoor()
	if (!result) then
		local lp = ix.plugin.Get("locksystem")
		result = lp and lp.IsDSDoor and lp:IsDSDoor(ent) == true
	end
	ent._sf2eDoorLike = result == true
	return ent._sf2eDoorLike
end

function rpg.IsCombatDoorTarget(ent)
	return isDoorLikeEntity(ent)
end

function rpg.ToggleCombatDoor(door, client)
	if (!IsValid(door)) then return end
	if (door:IsDoor()) then
		door:Fire("Toggle")
	else
		if (IsValid(client)) then door:Use(client) end
		door:Fire("Toggle")
	end
end

-- E-use on doors is blocked in combat; the Interact action opens them instead.
local doorUseNotifyAt = {}
hook.Add("PlayerUse", "ixSf2eCombatDoorBlock", function(ply, ent)
	if (!IsValid(ply) or !ply:IsPlayer() or !IsValid(ent)) then return end
	if (!ply:GetNWBool("ixSf2eInCombat", false)) then return end
	if (!isDoorLikeEntity(ent)) then return end
	local now = CurTime()
	if ((doorUseNotifyAt[ply:EntIndex()] or 0) < now - 2) then
		doorUseNotifyAt[ply:EntIndex()] = now
		ply:Notify("Use the Interact action on doors while in combat.")
	end
	return false
end)

-- Prone players cannot walk outside combat; they must Stand first.
hook.Add("Move", "ixSf2eProneOocMoveBlock", function(ply, mv)
	if (!IsValid(ply) or !ply:IsPlayer() or !IsValid(mv)) then return end
	if (!ply:GetNWBool("ixSf2eProne", false)) then return end
	if (ply:GetNWBool("ixSf2eInCombat", false)) then return end
	mv:SetForwardSpeed(0)
	mv:SetSideSpeed(0)
	mv:SetUpSpeed(0)
end)

-- Lockpicking/unlocking a door in combat costs 2 Interact actions.
hook.Add("InitializedPlugins", "ixSf2eLockCombatGate", function()
	local lp = ix.plugin.Get("locksystem")
	if (!lp or !lp.SetLockState or lp._sf2eCombatWrapped) then return end
	lp._sf2eCombatWrapped = true
	local oldSetLockState = lp.SetLockState
	lp.SetLockState = function(self, lockID, bLocked, client, via, extra)
		if (bLocked == false and IsValid(client) and client:IsPlayer()
			and client:GetNWBool("ixSf2eInCombat", false)) then
			if (!rpg.SpendInteractActions(client, 2)) then
				client:Notify("Unlocking a lock in combat costs 2 Interact actions.")
				return
			end
		end
		return oldSetLockState(self, lockID, bLocked, client, via, extra)
	end
end)

----------------------------------------------------------------
-- Feat offers: consent prompts for reaction/free-action feats
----------------------------------------------------------------

util.AddNetworkString("ixSf2eFeatOffer")
util.AddNetworkString("ixSf2eFeatOfferResult")

local featOfferSeq = 0
local FEAT_OFFER_TTL = 15

-- Once-per-day feat uses, keyed by os.date so they reset at midnight.
function rpg.FeatUsedToday(char, featId)
	if (!char or !isstring(featId) or featId == "") then
		return false
	end

	local map = char.GetData and char:GetData("sf2e_feat_daily", {}) or {}

	return istable(map) and map[featId] == os.date("%Y-%m-%d")
end

function rpg.MarkFeatUsedToday(char, featId)
	if (!char or !isstring(featId) or featId == "") then
		return
	end

	local map = char.GetData and char:GetData("sf2e_feat_daily", {}) or {}

	if (!istable(map)) then
		map = {}
	end

	map[featId] = os.date("%Y-%m-%d")
	char:SetData("sf2e_feat_daily", map)
end

local featOfferHandlers = {}

local function pruneFeatOffers(ply)
	ply._sf2eFeatOffers = ply._sf2eFeatOffers or {}
	local now = CurTime()

	for id, offer in pairs(ply._sf2eFeatOffers) do
		if (now - (offer.at or 0) > FEAT_OFFER_TTL) then
			ply._sf2eFeatOffers[id] = nil

			-- Expiry counts as a decline so deferred outcomes (Aegis
			-- counteract, Selfless Embrace) still resolve.
			local handler = featOfferHandlers and featOfferHandlers[offer.kind]

			if (handler) then
				handler(ply, false, offer.data or {}, offer.serverData or {})
			end
		end
	end
end

--- Ask `ownerPly` to consent to a feat reaction. `kind` selects the server
-- handler; `data` is a table echoed back with the response.
-- Returns the offer id, or nil if the owner cannot be prompted.
function rpg.OfferFeatReaction(ownerPly, kind, data, promptText, serverData)
	if (!IsValid(ownerPly) or !ownerPly:IsPlayer() or !isstring(kind)) then
		return nil
	end

	pruneFeatOffers(ownerPly)
	featOfferSeq = featOfferSeq + 1
	local oid = "fo" .. featOfferSeq
	ownerPly._sf2eFeatOffers[oid] = {
		kind = kind,
		data = istable(data) and data or {},
		serverData = istable(serverData) and serverData or {},
		at = CurTime()
	}

	net.Start("ixSf2eFeatOffer")
		net.WriteString(oid)
		net.WriteString(kind)
		net.WriteString(tostring(promptText or "Use this feat?")
		)
		net.WriteTable(istable(data) and data or {})
	net.Send(ownerPly)

	return oid
end

-- Resolve a combatant row to its controlling player (skips CENTs).
local function featOfferController(combatant)
	if (!istable(combatant) or combatant.left or combatant.downed or combatant.observer) then
		return nil
	end

	local ent = Entity(combatant.entIndex or 0)

	if (IsValid(ent) and ent:IsPlayer()) then
		return ent
	end

	return nil
end

function rpg.RegisterFeatOfferHandler(kind, fn)
	featOfferHandlers[kind] = fn
end

net.Receive("ixSf2eFeatOfferResult", function(_, client)
	if (!IsValid(client) or !client:IsPlayer()) then
		return
	end

	local oid = net.ReadString()
	local accepted = net.ReadBool()
	client._sf2eFeatOffers = client._sf2eFeatOffers or {}
	local offer = client._sf2eFeatOffers[oid]

	if (!offer) then
		return
	end

	client._sf2eFeatOffers[oid] = nil

	local handler = featOfferHandlers[offer.kind]

	if (handler) then
		handler(client, accepted == true, offer.data or {}, offer.serverData or {})
	end
end)

--- Apply Frightened and offer Reassuring Empath to an eligible ally-owner.
-- value = frightened rating; dc = the DC of the effect that caused it.
function rpg.combat.ApplyFrightened(enc, sourceC, targetC, value, dc)
	if (!istable(targetC)) then
		return
	end

	local tEnt = Entity(targetC.entIndex or 0)

	-- Aegis of the Archon: warded allies are immune to mental frightened.
	if (enc and IsValid(tEnt) and rpg.combat.GetAegisWard and rpg.combat.GetAegisWard(enc, tEnt)) then
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return combatMsgName(targetC, viewer) .. " shrugs off the fear (Aegis ward)."
		end)
		return
	end

	targetC.conditions = targetC.conditions or {}

	local prev = tonumber(targetC.conditions.frightened) or 0

	rpg.ApplyCondition(targetC, "frightened", math.max(1, math.floor(tonumber(value) or 1)))

	if (!enc or !SERVER) then
		return
	end

	dc = math.floor(tonumber(dc) or 15)

	if (!IsValid(tEnt)) then
		return
	end

	local bestPly, bestDist

	for _, row in pairs(enc.combatants or {}) do
		if (istable(row) and row ~= targetC and !row.left and !row.observer
			and rpg.combat.GetCombatantRelation(row, targetC, enc) == "ally") then
			local ply = featOfferController(row)

			if (IsValid(ply) and combatantHasReaction(row)) then
				local oChar = ply:GetCharacter()

				if (oChar and rpg.HasFeat(oChar, "reassuring_empath")) then
					local tier = math.max(1, math.floor(tonumber(
						rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(oChar)) or 1))
					local dist = rpg.UnitsToFeet(ply:GetPos():Distance(tEnt:GetPos()))

					if (dist <= tier * 9 and (!bestDist or dist < bestDist)) then
						bestPly, bestDist = ply, dist
					end
				end
			end
		end
	end

	if (!bestPly) then
		return
	end

	rpg.OfferFeatReaction(bestPly, "reassuring_empath", {
		targetName = combatMsgName(targetC, bestPly),
		dc = dc
	}, string.format(
		"%s would become Frightened. Spend your reaction to let them attempt a Will save (DC %d)?",
		combatMsgName(targetC, bestPly), dc), {
		enc = enc,
		targetC = targetC,
		prevFrightened = prev
	})
end

rpg.RegisterFeatOfferHandler("reassuring_empath", function(client, accepted, data, sdata)
	if (!accepted) then
		return
	end

	local enc = sdata and sdata.enc
	local targetC = sdata and sdata.targetC

	if (!enc or !istable(targetC)) then
		return
	end

	local ownerC = enc.combatants and enc.combatants[client:EntIndex()]

	if (!combatantHasReaction(ownerC)) then
		client:Notify("No reaction available.")
		return
	end

	spendCombatantReaction(ownerC)

	local tEnt = Entity(targetC.entIndex or 0)
	local tChar = IsValid(tEnt) and tEnt:IsPlayer() and tEnt:GetCharacter() or nil
	local dc = math.floor(tonumber(data.dc) or 15)
	local saveMod = tChar and rpg.GetSaveModifier(tChar, "will") or 4

	saveMod = saveMod + (rpg.GetStatusPenalty and rpg.GetStatusPenalty(targetC) or 0)

	local roll, total = rpg.RollCheck(tChar or tEnt, saveMod)
	local degree = rpg.DegreeOfSuccess(roll, total, dc)

	if (IsValid(tEnt) and tEnt:IsPlayer() and rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(tEnt, "Reassuring Empath Will save", roll, total, dc, degree)
	end

	targetC.conditions = targetC.conditions or {}

	if (degree >= 2) then
		local prev = math.max(0, math.floor(tonumber(sdata.prevFrightened) or data.prevFrightened or 0))

		if (prev > 0) then
			targetC.conditions.frightened = prev
		else
			targetC.conditions.frightened = nil
		end

		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s's Reassuring Empath steady %s (Will %d vs DC %d: %s).",
				combatMsgName(ownerC, viewer), combatMsgName(targetC, viewer),
				total, dc, (rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[degree]) or "?")
		end)
	else
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s's Reassuring Empath cannot shake %s's fear (Will %d vs DC %d).",
				combatMsgName(ownerC, viewer), combatMsgName(targetC, viewer), total, dc)
		end)
	end

	if (rpg.combat.Sync) then
		rpg.combat.Sync(enc)
	end
end)

--- Selfless Embrace: once per day, an ally within 30 feet of the dying
-- combatant may spend a reaction so the dying creature instead restores 1 HP
-- and the feat owner becomes Wounded 1. Returns true when an offer deferred
-- death; the death choice resumes on decline or offer expiry.
function rpg.OfferSelflessEmbrace(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false
	end

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ply))

	if (!enc or !istable(enc.combatants)) then
		return false
	end

	if (!istable(combatant)) then
		combatant = enc.combatants[ply:EntIndex()]
	end

	if (!istable(combatant) or combatant._embraceOfferPending) then
		return istable(combatant) and combatant._embraceOfferPending == true
	end

	local bestPly, bestDist

	for _, row in pairs(enc.combatants) do
		if (istable(row) and row ~= combatant and !row.left and !row.observer
			and rpg.combat.GetCombatantRelation(row, combatant, enc) == "ally") then
			local oply = featOfferController(row)

			if (IsValid(oply) and combatantHasReaction(row)) then
				local oChar = oply:GetCharacter()

				if (oChar and rpg.HasFeat(oChar, "selfless_embrace")
					and !rpg.FeatUsedToday(oChar, "selfless_embrace")) then
					local dist = rpg.UnitsToFeet(oply:GetPos():Distance(ply:GetPos()))

					if (dist <= 30 and (!bestDist or dist < bestDist)) then
						bestPly, bestDist = oply, dist
					end
				end
			end
		end
	end

	if (!bestPly) then
		return false
	end

	local oid = rpg.OfferFeatReaction(bestPly, "selfless_embrace", {
		targetName = ply:Name()
	}, string.format(
		"%s is dying. Spend your reaction to restore them to 1 Hit Point instead? (Once per day; you become Wounded 1.)",
		ply:Name()), {
		enc = enc,
		dyingPly = ply,
		combatant = combatant
	})

	if (!oid) then
		return false
	end

	combatant._embraceOfferPending = true

	-- If the owner never answers, resume the death choice after the offer TTL.
	timer.Simple(FEAT_OFFER_TTL + 1, function()
		if (IsValid(bestPly) and bestPly._sf2eFeatOffers) then
			bestPly._sf2eFeatOffers[oid] = nil
		end

		if (!istable(combatant) or combatant._embraceOfferPending ~= true) then
			return
		end

		combatant._embraceOfferPending = nil

		if (IsValid(ply) and rpg.EnterDeathChoice) then
			rpg.EnterDeathChoice(ply, combatant, true)
		end
	end)

	return true
end

rpg.RegisterFeatOfferHandler("selfless_embrace", function(client, accepted, data, sdata)
	local enc = sdata and sdata.enc
	local target = sdata and sdata.dyingPly
	local tC = sdata and sdata.combatant

	if (istable(tC)) then
		tC._embraceOfferPending = nil
	end

	local function resumeDeath()
		if (IsValid(target) and rpg.EnterDeathChoice) then
			rpg.EnterDeathChoice(target, tC, true)
		end
	end

	if (!accepted) then
		resumeDeath()
		return
	end

	local ownerC = enc and enc.combatants and enc.combatants[client:EntIndex()]

	if (!combatantHasReaction(ownerC)) then
		client:Notify("No reaction available.")
		resumeDeath()
		return
	end

	spendCombatantReaction(ownerC)

	local oChar = client.GetCharacter and client:GetCharacter() or nil

	if (oChar) then
		rpg.MarkFeatUsedToday(oChar, "selfless_embrace")

		local wounded = (tonumber(oChar:GetData(rpg.DATA_WOUNDED, 0)) or 0) + 1
		oChar:SetData(rpg.DATA_WOUNDED, wounded)

		if (ownerC) then
			rpg.ApplyCondition(ownerC, "wounded", wounded)
		end
	end

	local tChar = IsValid(target) and target:GetCharacter() or nil

	if (tChar) then
		tChar:SetData(rpg.DATA_DYING, 0)
	end

	if (IsValid(target)) then
		target:SetNWBool("ixSf2eKnockedOut", false)
		target:SetHealth(1)

		if (rpg.ClearDyingPose) then
			rpg.ClearDyingPose(target)
		end
	end

	if (istable(tC)) then
		tC.downed = false
		tC.hp = 1
		tC.dying = 0
		tC.left = false
		rpg.RemoveCondition(tC, "dying")
		rpg.RemoveCondition(tC, "unconscious")
		rpg.RemoveCondition(tC, "blinded")

		if (rpg.ClearProne) then
			rpg.ClearProne(tC)
		end
	end

	if (enc and rpg.combat.BroadcastMsg) then
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s's Selfless Embrace pulls %s back from death (1 HP). %s is now Wounded 1.",
				combatMsgName(ownerC, viewer), IsValid(target) and target:Name() or "their ally",
				combatMsgName(ownerC, viewer))
		end)
	end

	if (enc and rpg.combat.Sync) then
		rpg.combat.Sync(enc)
	end
end)

----------------------------------------------------------------
-- Aegis of the Archon (Resonant): upgraded Mental Ward + counteract
----------------------------------------------------------------

--- Returns the ward-owner combatant row and entity when `targetEnt` stands
-- inside an Aegis-upgraded Mental Ward (ally or the owner themself).
function rpg.combat.GetAegisWard(enc, targetEnt)
	if (!enc or !IsValid(targetEnt)) then
		return nil
	end

	local tC = enc.combatants and enc.combatants[targetEnt:EntIndex()]

	for _, row in pairs(enc.combatants or {}) do
		local ward = istable(row) and row.sustained and row.sustained.mental_ward

		if (ward and ward.aegis == true and !row.left) then
			local wardEnt = Entity(row.entIndex or 0)

			if (IsValid(wardEnt)) then
				local feet = rpg.UnitsToFeet(wardEnt:GetPos():Distance(targetEnt:GetPos()))
				local radius = tonumber(ward.radiusFeet) or 60

				if (feet <= radius) then
					local covered = (targetEnt == wardEnt)
						or (istable(tC) and rpg.combat.GetCombatantRelation(row, tC, enc) == "ally")

					if (covered) then
						return row, wardEnt
					end
				end
			end
		end
	end

	return nil
end

--- Combatant-row variant for shared condition code.
function rpg.combat.IsAegisProtectedCombatant(combatant)
	local ent = istable(combatant) and Entity(combatant.entIndex or 0) or nil

	if (!IsValid(ent) or !rpg.combat.FindForEntity) then
		return false
	end

	local enc = select(1, rpg.combat.FindForEntity(ent))

	if (!enc) then
		return false
	end

	return rpg.combat.GetAegisWard(enc, ent) ~= nil
end

--- Offer the ward owner a counteract when a hostile bioresonance effect
-- resolves against a warded ally. Returns true when the outcome was deferred.
function rpg.combat.TryAegisCounteract(enc, casterC, targetEnt, spell, spellId, ctx)
	if (!enc or !SERVER or !IsValid(targetEnt) or !istable(spell) or !istable(casterC)) then
		return false
	end

	local isBio = spell.tradition == "bioresonance"

	for _, trait in ipairs(spell.traits or {}) do
		if (trait == "bioresonance") then
			isBio = true
		end
	end

	if (!isBio) then
		return false
	end

	-- Hostile = damages or saves against the target (heals/buffs on allies skip).
	local hostile = (spell.damage ~= nil) or (spell.save ~= nil and !spell.healing)

	if (!hostile) then
		return false
	end

	local wardOwnerC = rpg.combat.GetAegisWard(enc, targetEnt)

	if (!wardOwnerC) then
		return false
	end

	local ownerPly = featOfferController(wardOwnerC)

	if (!IsValid(ownerPly)) then
		return false
	end

	local oChar = ownerPly:GetCharacter()

	if (!oChar or !rpg.HasFeat(oChar, "aegis_of_the_archon")) then
		return false
	end

	if (wardOwnerC.aegisCounteractRound == (tonumber(enc.round) or 1)
		or wardOwnerC._aegisOfferPending == true) then
		return false
	end

	-- Only hostile casters trigger the ward's counteract.
	if (!rpg.combat.AreHostile(enc, casterC.allegiance, wardOwnerC.allegiance,
		{factionA = casterC.faction, factionB = wardOwnerC.faction})) then
		return false
	end

	local casterEnt = Entity(casterC.entIndex or 0)
	local srcChar = IsValid(casterEnt) and casterEnt:IsPlayer() and casterEnt:GetCharacter() or nil
	local ownerTier = math.max(1, math.floor(tonumber(
		rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(oChar)) or 1))
	local srcTier = srcChar and math.max(1, math.floor(tonumber(
		rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(srcChar)) or 1)) or 0
	local freeAction = ownerTier > srcTier

	if (!freeAction and !combatantHasReaction(wardOwnerC)) then
		return false
	end

	local tC = enc.combatants[targetEnt:EntIndex()]

	wardOwnerC._aegisOfferPending = true

	local oid = rpg.OfferFeatReaction(ownerPly, "aegis_counteract", {
		targetName = tC and combatMsgName(tC, ownerPly) or "an ally",
		spellName = spell.name or spellId,
		freeAction = freeAction
	}, string.format(
		"%s is about to affect %s with %s. Counteract it?%s",
		spell.name or spellId,
		tC and combatMsgName(tC, ownerPly) or "an ally",
		freeAction and " (Free action; advantage on the check.)" or " (Costs your reaction.)"), {
		enc = enc,
		casterC = casterC,
		targetEnt = targetEnt,
		spell = spell,
		spellId = spellId,
		ctx = ctx,
		wardOwnerC = wardOwnerC,
		freeAction = freeAction,
		ownerTier = ownerTier,
		srcTier = srcTier
	})

	if (!oid) then
		wardOwnerC._aegisOfferPending = nil
		return false
	end

	return true
end

rpg.RegisterFeatOfferHandler("aegis_counteract", function(client, accepted, data, sdata)
	local enc = sdata and sdata.enc
	local wardOwnerC = sdata and sdata.wardOwnerC

	if (istable(wardOwnerC)) then
		wardOwnerC._aegisOfferPending = nil
	end

	local function landOutcome()
		if (enc and sdata.casterC and sdata.targetEnt and sdata.spell) then
			rpg.combat.ApplySpellOutcome(enc, sdata.casterC, sdata.targetEnt,
				sdata.spell, sdata.spellId, sdata.ctx)
		end

		if (enc and rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	end

	if (!accepted) then
		landOutcome()
		return
	end

	if (!enc or !istable(wardOwnerC)) then
		return
	end

	local freeAction = sdata.freeAction == true

	if (wardOwnerC.aegisCounteractRound == (tonumber(enc.round) or 1)) then
		client:Notify("Aegis of the Archon already answered this round.")
		landOutcome()
		return
	end

	if (!freeAction) then
		if (!combatantHasReaction(wardOwnerC)) then
			client:Notify("No reaction available.")
			landOutcome()
			return
		end

		spendCombatantReaction(wardOwnerC)
	end

	wardOwnerC.aegisCounteractRound = tonumber(enc.round) or 1

	local oChar = client.GetCharacter and client:GetCharacter() or nil
	local bonus = oChar and (rpg.GetSpellcastingModifier(oChar)
		+ rpg.ProficiencyBonus(rpg.GetLevel(oChar), rpg.RANK_TRAINED)) or 0
	local dc = tonumber(sdata.ctx and sdata.ctx.dc) or 15
	local advantage = (tonumber(sdata.ownerTier) or 1) > (tonumber(sdata.srcTier) or 0)
	local roll, total = rpg.RollCheck(oChar or client, bonus, advantage and "advantage" or nil)
	local degree = rpg.DegreeOfSuccess(roll, total, dc)

	if (IsValid(client) and rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(client, "Aegis Counteract", roll, total, dc, degree)
	end

	if (degree >= 2) then
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s's Aegis of the Archon counteracts %s (Counteract %d vs DC %d: %s).",
				combatMsgName(wardOwnerC, viewer), tostring(sdata.spell and sdata.spell.name or sdata.spellId or "the effect"),
				total, dc, (rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[degree]) or "?")
		end)

		if (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	else
		rpg.combat.BroadcastMsg(enc, function(viewer)
			return string.format("%s's counteract fails against %s (Counteract %d vs DC %d).",
				combatMsgName(wardOwnerC, viewer), tostring(sdata.spell and sdata.spell.name or sdata.spellId or "the effect"),
				total, dc)
		end)
		landOutcome()
	end
end)
