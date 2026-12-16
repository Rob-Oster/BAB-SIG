-- Shared combat movement lock: server authority + client prediction.
-- Without the client side, SetupMove only zeroes on the server and the local
-- player jitters while prediction thinks they can still walk.
--
-- World move rate in combat is Helix walkSpeed on BOTH realms (no sprint / stamina
-- runSpeed divergence). SF2e Speed is only the Stride budget in feet.

local rpg = ix.haven.rpg

local function zeroMove(mv)
	if (!mv) then
		return
	end

	mv:SetMaxClientSpeed(0)
	mv:SetMaxSpeed(0)
	mv:SetForwardSpeed(0)
	mv:SetSideSpeed(0)
	mv:SetUpSpeed(0)

	local vel = mv:GetVelocity()

	mv:SetVelocity(Vector(0, 0, math.min(0, vel.z)))
end

local function helixWalkSpeed(ply)
	if (rpg.ComputeWalkSpeed) then
		return rpg.ComputeWalkSpeed(IsValid(ply) and ply:GetCharacter() or nil)
	end

	return math.max(75, math.Round(tonumber(ix.config.Get("walkSpeed", 130)) or 130))
end

local function combatantFromClientState(ply)
	local payload = rpg._combatState

	if (!istable(payload) or payload.status == rpg.COMBAT_STATUS.ENDED or payload.status == "ended") then
		return nil, nil
	end

	if (!istable(payload.order) or #payload.order == 0) then
		return nil, nil
	end

	local me = ply:EntIndex()
	local row = payload.combatants and (payload.combatants[me] or payload.combatants[tostring(me)])

	if (!istable(row) or row.left == true) then
		return nil, nil
	end

	return payload, row
end

function rpg.combat.SyncSpeedRemainingNW(ply, feet)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return 0
	end

	feet = math.max(0, tonumber(feet) or 0)

	if (!SERVER) then
		return 0
	end

	-- Bump a generation with the value. The encounter sync can arrive before this
	-- NW2 update; the client must not treat the previous 0 as the new budget.
	local gen = ply:GetNW2Int("ixSf2eSpeedGen", 0) + 1

	if (gen > 65535) then
		gen = 1
	end

	ply:SetNW2Float("ixSf2eSpeedRem", feet)
	ply:SetNW2Int("ixSf2eSpeedGen", gen)

	return gen
end

--- Returns "freeze", "move", or nil (not locked / not in combat).
--- Second/third returns are the combatant and encounter (server) or payload (client).
function rpg.combat.GetMoveLockState(ply)
	if (!IsValid(ply)) then
		return nil
	end

	if (CLIENT) then
		-- Prediction only needs the local player.
		if (ply != LocalPlayer()) then
			return nil
		end

		local payload, row = combatantFromClientState(ply)

		if (!payload) then
			-- Sync lag: NW still says combat → freeze so we never predict a walk.
			if (ply:GetNWBool("ixSf2eInCombat", false)) then
				return "freeze"
			end

			return nil
		end

		if (row.observer == true) then
			return nil, row, payload
		end

		if (payload.paused or row.aooHold == true or ply:GetNWBool("ixSf2eAooHold", false)) then
			return "freeze", row, payload
		end

		local currentIndex = payload.order[payload.turnIndex]
		currentIndex = tonumber(currentIndex) or currentIndex

		if (currentIndex != ply:EntIndex()) then
			return "freeze", row, payload
		end

		-- Prefer authoritative NW budget when present so multi-pass prediction
		-- can't drain a local-only copy ahead of the server.
		local nwRem = ply:GetNW2Float("ixSf2eSpeedRem", -1)
		local remaining = tonumber(row.speedRemaining) or 0
		local nwGen = ply:GetNW2Int("ixSf2eSpeedGen", 0)
		local syncGen = tonumber(row.speedGen) or 0

		if (nwRem >= 0 and !(syncGen > 0 and nwGen < syncGen)) then
			-- Same generation: NW is the cap so prediction cannot outrun the server.
			-- An older NW of 0 is the pre-Stride value and must not erase the sync.
			remaining = math.min(remaining, nwRem)
			row.speedRemaining = remaining
		end

		if (remaining <= 0) then
			return "freeze", row, payload
		end

		return "move", row, payload
	end

	if (!ply:GetNWBool("ixSf2eInCombat", false)) then
		return nil
	end

	local enc = rpg.combat.Get(ply:GetNWInt("ixSf2eCombatId", 0))

	if (!enc or enc.paused) then
		return "freeze"
	end

	local c = enc.combatants[ply:EntIndex()]
	local cur = rpg.combat.Current(enc)

	if (c and c.observer) then
		return nil, c, enc
	end

	if (!c or !cur or cur.entIndex != c.entIndex) then
		return "freeze", c, enc
	end

	if (c.aooHold == true) then
		return "freeze", c, enc
	end

	if ((c.speedRemaining or 0) <= 0) then
		return "freeze", c, enc
	end

	return "move", c, enc
end

function rpg.combat.ZeroMove(mv)
	zeroMove(mv)
end

hook.Add("SetupMove", "ixSf2eCombatMoveBudget", function(ply, mv, cmd)
	local state = rpg.combat.GetMoveLockState(ply)

	if (state == nil) then
		return
	end

	if (state == "freeze") then
		zeroMove(mv)
		return
	end

	-- Force Helix walk on client + server. Stamina / runSpeed must not diverge prediction.
	local walk = helixWalkSpeed(ply)

	mv:SetMaxClientSpeed(walk)
	mv:SetMaxSpeed(walk)
end)

hook.Add("StartCommand", "ixSf2eCombatMoveKeys", function(ply, cmd)
	local state = rpg.combat.GetMoveLockState(ply)

	if (state == "freeze") then
		cmd:ClearMovement()
		cmd:SetForwardMove(0)
		cmd:SetSideMove(0)
		cmd:SetUpMove(0)
		cmd:RemoveKey(IN_SPEED)

		-- PAC / noclip can bypass SetupMove; keep players on the grid until they Stride.
		if (SERVER and ply:GetMoveType() == MOVETYPE_NOCLIP and !ply:InVehicle()) then
			ply:SetMoveType(MOVETYPE_WALK)
		end

		return
	end

	if (state == "move") then
		-- Combat strides are walk-paced; sprint would desync Helix stamina runSpeed.
		cmd:RemoveKey(IN_SPEED)
	end
end)

-- Extra prediction belt: after engine move calc, force zero if locked.
hook.Add("Move", "ixSf2eCombatMoveFreeze", function(ply, mv)
	if (rpg.combat.GetMoveLockState(ply) == "freeze") then
		zeroMove(mv)
	end
end)

--- Creatures block entry within this many feet unless they allow passthrough or you Tumble Through.
rpg.combat.PROXIMITY_BLOCK_FEET = 4

local function flatDist2D(a, b)
	if (!a or !b) then
		return 0
	end

	local dx = a.x - b.x
	local dy = a.y - b.y

	return math.sqrt(dx * dx + dy * dy)
end

local function pushOutOfRadius(fromPos, blockerPos, radiusUnits)
	local delta = Vector(fromPos.x - blockerPos.x, fromPos.y - blockerPos.y, 0)

	if (delta:LengthSqr() < 0.001) then
		delta = Vector(1, 0, 0)
	else
		delta:Normalize()
	end

	return Vector(blockerPos.x + delta.x * radiusUnits, blockerPos.y + delta.y * radiusUnits, fromPos.z)
end

--- Returns true when the combatant permits others through their space.
function rpg.combat.AllowsPassthrough(combatant, ent)
	if (istable(combatant) and combatant.allowPassthrough == true) then
		return true
	end

	if (IsValid(ent) and ent:IsPlayer() and ent:GetNWBool("ixSf2eAllowPassthrough", false)) then
		return true
	end

	return false
end

--- While inside a successfully tumbled creature's 4 ft bubble, movement costs double.
function rpg.combat.GetTumbleDifficultMult(mover, pos)
	if (!istable(mover) or mover.movePreviewKind != "tumble") then
		return 1
	end

	local idx = tonumber(mover.tumbleDifficultIdx)

	if (!idx) then
		return 1
	end

	local other = Entity(idx)

	if (!IsValid(other)) then
		return 1
	end

	local limit = rpg.FeetToUnits and rpg.FeetToUnits(rpg.combat.PROXIMITY_BLOCK_FEET) or 64

	if (flatDist2D(pos, other:GetPos()) <= limit + 8) then
		return 2
	end

	return 1
end

--- Shared proximity clamp for Stride / Step / Tumble. Server may roll Tumble checks.
--- Returns adjusted position when blocked, or nil when the move is fine.
--- Step ignores passthrough bubbles. Being already inside never traps you: only new entry is gated.
function rpg.combat.ResolveProximityMove(encOrPayload, mover, moverEnt, oldPos, newPos, opts)
	opts = opts or {}

	if (!istable(mover) or !IsValid(moverEnt) or !oldPos or !newPos) then
		return nil
	end

	-- Step is a careful 5 ft adjust: ignore creature passthrough bubbles entirely.
	if (mover.movePreviewKind == "step") then
		return nil
	end

	local combatants = encOrPayload and encOrPayload.combatants

	if (!istable(combatants)) then
		return nil
	end

	local limit = rpg.FeetToUnits and rpg.FeetToUnits(rpg.combat.PROXIMITY_BLOCK_FEET or 4) or 64
	local tumbling = mover.movePreviewKind == "tumble"
	mover.tumbleResolved = mover.tumbleResolved or {}

	for idx, other in pairs(combatants) do
		local otherIndex = tonumber(idx) or (istable(other) and tonumber(other.entIndex)) or 0

		if (!istable(other) or otherIndex <= 0 or otherIndex == mover.entIndex) then
			continue
		end

		if (other.left == true or other.observer == true or other.downed == true) then
			continue
		end

		local otherEnt = Entity(otherIndex)

		if (!IsValid(otherEnt)) then
			continue
		end

		local otherPos = otherEnt:GetPos()
		local distNew = flatDist2D(newPos, otherPos)
		local distOld = flatDist2D(oldPos, otherPos)

		if (distNew >= limit) then
			if (mover.tumbleDifficultIdx == otherIndex and distNew > limit + 16) then
				mover.tumbleDifficultIdx = nil
			end

			continue
		end

		-- Already inside (or started the action inside): never trap. Allow leave / stay.
		-- Tumble Through still tracks difficult terrain while inside a resolved bubble.
		if (distOld < limit) then
			if (rpg.combat.AllowsPassthrough(other, otherEnt)) then
				continue
			end

			if (tumbling and mover.tumbleResolved[otherIndex] == "ok") then
				mover.tumbleDifficultIdx = otherIndex
			end

			continue
		end

		-- Newly entering the 4 ft bubble (was outside, now inside).
		if (rpg.combat.AllowsPassthrough(other, otherEnt)) then
			continue
		end

		if (!tumbling) then
			return pushOutOfRadius(newPos, otherPos, limit)
		end

		local resolved = mover.tumbleResolved[otherIndex]

		if (resolved == "ok") then
			mover.tumbleDifficultIdx = otherIndex
			continue
		end

		if (resolved == "fail") then
			return pushOutOfRadius(newPos, otherPos, limit)
		end

		-- First attempt this Tumble Through: server rolls Acrobatics vs Reflex DC.
		if (opts.rollTumble == true and SERVER and isfunction(opts.onTumbleCheck)) then
			local ok = opts.onTumbleCheck(other, otherEnt, otherIndex)

			if (ok) then
				mover.tumbleResolved[otherIndex] = "ok"
				mover.tumbleDifficultIdx = otherIndex
				continue
			end

			mover.tumbleResolved[otherIndex] = "fail"
			mover.speedRemaining = 0
			mover.movePreview = nil
			mover.movePreviewKind = nil
			mover.strideProvokes = false

			return pushOutOfRadius(oldPos, otherPos, limit)
		end

		-- Client prediction while tumbling: allow entry (DT) until the server confirms or snaps back.
		if (CLIENT and tumbling) then
			mover.tumbleDifficultIdx = otherIndex
			continue
		end

		return pushOutOfRadius(newPos, otherPos, limit)
	end

	return nil
end

hook.Add("PlayerTick", "ixSf2eCombatMoveSpend", function(ply, mv)
	-- Client prediction re-simulates ticks; only spend once per predicted command.
	if (CLIENT and !IsFirstTimePredicted()) then
		return
	end

	local state, c, encOrPayload = rpg.combat.GetMoveLockState(ply)

	if (state != "move" or !c) then
		return
	end

	local oldPos = c._proxPos or ply:GetPos()
	local newPos = ply:GetPos()

	if (oldPos:DistToSqr(newPos) >= 4) then
		local adjusted

		if (SERVER) then
			adjusted = rpg.combat.ResolveProximityMove(encOrPayload, c, ply, oldPos, newPos, {
				rollTumble = true,
				onTumbleCheck = function(other, otherEnt, otherIndex)
					if (rpg.combat.TryTumbleThroughCheck) then
						return rpg.combat.TryTumbleThroughCheck(encOrPayload, c, ply, other, otherEnt)
					end

					return false
				end
			})
		else
			adjusted = rpg.combat.ResolveProximityMove(encOrPayload, c, ply, oldPos, newPos, {
				rollTumble = false
			})
		end

		if (isvector(adjusted)) then
			ply:SetPos(adjusted)
			ply:SetLocalVelocity(vector_origin)
			ply:SetVelocity(vector_origin)
			newPos = adjusted
			zeroMove(mv)
		end
	end

	c._proxPos = newPos

	local vel = ply:GetVelocity():Length2D()

	if (vel <= 10) then
		return
	end

	-- Use tick interval so prediction passes share the same dt as the server tick.
	local dt = engine.TickInterval()
	local feet = rpg.UnitsToFeet(vel * dt)
	local terrainMult = 1

	if (rpg.GetTerrainMoveMult) then
		terrainMult = math.max(1, rpg.GetTerrainMoveMult(ply:GetPos()) or 1)
	end

	local tumbleMult = rpg.combat.GetTumbleDifficultMult and rpg.combat.GetTumbleDifficultMult(c, newPos) or 1
	feet = feet * math.max(terrainMult, 1) * math.max(tumbleMult, 1)
	local before = tonumber(c.speedRemaining) or 0

	c.speedRemaining = math.max(0, before - feet)

	if (SERVER) then
		rpg.combat.SyncSpeedRemainingNW(ply, c.speedRemaining)
	end

	if (c.speedRemaining <= 0) then
		zeroMove(mv)

		if (IsValid(ply)) then
			ply:SetLocalVelocity(Vector(0, 0, math.min(0, ply:GetVelocity().z)))
		end
	end

	-- Server keeps clients in sync; client mutates local payload for prediction only.
	if (SERVER and encOrPayload and encOrPayload.combatants) then
		local floorNow = math.floor(c.speedRemaining)
		local floorBefore = math.floor(before)

		if (floorNow != floorBefore or c.speedRemaining <= 0) then
			if (!c._nextSpeedSync or CurTime() >= c._nextSpeedSync or c.speedRemaining <= 0) then
				c._nextSpeedSync = CurTime() + 0.12

				if (rpg.combat.Sync) then
					rpg.combat.Sync(encOrPayload)
				end
			end
		end
	end
end)
