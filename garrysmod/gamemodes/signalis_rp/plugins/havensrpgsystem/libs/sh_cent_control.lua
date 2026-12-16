-- Shared CENT possession helpers (staff control a CENT from its perspective).

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.centControl = rpg.centControl or {}

function rpg.IsCentEntity(ent)
	return IsValid(ent) and ent:GetClass() == "ix_haven_cent"
end

function rpg.GetPossessedCentIndex(ply)
	if (!IsValid(ply)) then
		return 0
	end

	return tonumber(ply:GetNWInt("ixSf2ePossessCent", 0)) or 0
end

function rpg.GetPossessedCent(ply)
	local idx = rpg.GetPossessedCentIndex(ply)

	if (idx <= 0) then
		return nil
	end

	local ent = Entity(idx)

	if (rpg.IsCentEntity(ent)) then
		return ent
	end
end

function rpg.IsPossessingCent(ply)
	return IsValid(rpg.GetPossessedCent(ply))
end

--- Local AABB that covers the reference model plus posed hands/head/feet.
--- Reference bounds miss the gun and outstretched arms; the physics hull is often just the torso.
function rpg.GetCentAimBounds(ent)
	local mins, maxs = Vector(-16, -16, 0), Vector(16, 16, 72)

	if (IsValid(ent)) then
		local bmin, bmax = ent:GetModelBounds()

		if (isvector(bmin) and isvector(bmax) and bmax:DistToSqr(bmin) > 64) then
			mins, maxs = Vector(bmin), Vector(bmax)
		end

		-- Bone positions stay at the origin until the client pose is built.
		if (CLIENT and ent.SetupBones) then
			ent:SetupBones()
		end

		local origin, angles = ent:GetPos(), ent:GetAngles()

		local function expand(localPos, pad)
			if (!isvector(localPos)) then
				return
			end

			mins.x = math.min(mins.x, localPos.x - pad)
			mins.y = math.min(mins.y, localPos.y - pad)
			mins.z = math.min(mins.z, localPos.z - pad)
			maxs.x = math.max(maxs.x, localPos.x + pad)
			maxs.y = math.max(maxs.y, localPos.y + pad)
			maxs.z = math.max(maxs.z, localPos.z + pad)
		end

		-- Hitboxes are the actual body volumes (head, chest, arms, legs).
		if (ent.GetHitBoxCount and ent.GetHitBoxBounds and ent.GetHitBoxBone and ent.GetBoneMatrix) then
			local count = ent:GetHitBoxCount(0) or 0

			for i = 0, count - 1 do
				local hmin, hmax = ent:GetHitBoxBounds(i, 0)
				local bone = ent:GetHitBoxBone(i, 0)
				local matrix = bone and ent:GetBoneMatrix(bone)

				if (isvector(hmin) and isvector(hmax) and matrix) then
					local bonePos, boneAng = matrix:GetTranslation(), matrix:GetAngles()

					for _, corner in ipairs({
						Vector(hmin.x, hmin.y, hmin.z),
						Vector(hmax.x, hmin.y, hmin.z),
						Vector(hmin.x, hmax.y, hmin.z),
						Vector(hmax.x, hmax.y, hmin.z),
						Vector(hmin.x, hmin.y, hmax.z),
						Vector(hmax.x, hmin.y, hmax.z),
						Vector(hmin.x, hmax.y, hmax.z),
						Vector(hmax.x, hmax.y, hmax.z)
					}) do
						local world = LocalToWorld(corner, angle_zero, bonePos, boneAng)
						expand(WorldToLocal(world, angle_zero, origin, angles), 6)
					end
				end
			end
		end

		for _, name in ipairs({
			"ValveBiped.Bip01_Head1",
			"ValveBiped.Bip01_L_Hand",
			"ValveBiped.Bip01_R_Hand",
			"ValveBiped.Bip01_L_Forearm",
			"ValveBiped.Bip01_R_Forearm",
			"ValveBiped.Bip01_L_Calf",
			"ValveBiped.Bip01_R_Calf",
			"ValveBiped.Bip01_L_Foot",
			"ValveBiped.Bip01_R_Foot",
			"ValveBiped.Bip01_Pelvis"
		}) do
			local id = ent.LookupBone and ent:LookupBone(name)

			if (!id) then
				continue
			end

			local bonePos = ent.GetBonePosition and ent:GetBonePosition(id)

			if (!isvector(bonePos) or bonePos:DistToSqr(origin) < 4) then
				continue
			end

			expand(WorldToLocal(bonePos, angle_zero, origin, angles), 14)
		end
	end

	return mins, maxs
end

--- Eye trace that hits a CENT's posed body, not only the physics hull.
function rpg.TraceViewForCent(ply, dist)
	if (!IsValid(ply)) then
		return nil
	end

	dist = dist or 32768
	local startPos = ply:EyePos()
	local dir = ply:EyeAngles():Forward()
	local tr = util.TraceLine({
		start = startPos,
		endpos = startPos + dir * dist,
		filter = ply,
		mask = MASK_SHOT
	})

	if (rpg.IsCentEntity(tr.Entity)) then
		return tr
	end

	local bestEnt, bestPos, bestFrac
	local reach = dir * dist

	for _, ent in ipairs(ents.FindByClass("ix_haven_cent")) do
		if (!IsValid(ent)) then
			continue
		end

		local mins, maxs = rpg.GetCentAimBounds(ent)
		local hitPos, _, frac = util.IntersectRayWithOBB(startPos, reach, ent:GetPos(), ent:GetAngles(), mins, maxs)

		if (hitPos and frac and frac >= 0 and frac <= 1 and (!bestFrac or frac < bestFrac)) then
			-- Don't select a CENT behind a wall. Ignore a nearer hit that is the CENT's own tiny hull.
			local blocked = tr.Hit and !rpg.IsCentEntity(tr.Entity) and frac > (tr.Fraction or 1) + 0.02

			if (!blocked) then
				bestEnt = ent
				bestPos = hitPos
				bestFrac = frac
			end
		end
	end

	if (IsValid(bestEnt)) then
		return {
			Entity = bestEnt,
			HitPos = bestPos,
			Hit = true,
			Fraction = bestFrac,
			StartPos = startPos
		}
	end

	return tr
end

function rpg.GetCentFlyingSpeed(cent)
	if (!IsValid(cent)) then
		return 0
	end

	local speed = tonumber(cent.SheetFlyingSpeed)

	if (speed == nil and cent.GetCombatSheet) then
		local sheet = cent:GetCombatSheet()
		speed = sheet and sheet.flyingSpeed
	end

	if (speed == nil) then
		speed = cent:GetNWInt("ixCentFlyingSpeed", 0)
	end

	return math.max(0, math.floor(tonumber(speed) or 0))
end

function rpg.CentCanFly(cent)
	return rpg.GetCentFlyingSpeed(cent) > 0
end

function rpg.IsCentFlightMode(cent)
	return IsValid(cent) and cent:GetNWBool("ixCentFlightMode", false) == true and rpg.CentCanFly(cent)
end

--- When flying: tip the whole model with look pitch (up/down). Grounded models never do this.
function rpg.CentRotatePitchWhenFlying(cent)
	if (!IsValid(cent)) then
		return true
	end

	if (cent.SheetRotatePitchWhenFlying != nil) then
		return cent.SheetRotatePitchWhenFlying != false
	end

	-- Legacy field name from the first pass (meant pitch / up-down, not yaw).
	if (cent.SheetRotateYawWhenFlying != nil) then
		return cent.SheetRotateYawWhenFlying != false
	end

	if (cent.GetCombatSheet) then
		local sheet = cent:GetCombatSheet()

		if (sheet) then
			if (sheet.rotateWholeModelPitchWhenFlying != nil) then
				return sheet.rotateWholeModelPitchWhenFlying != false
			end

			if (sheet.rotateWholeModelYawWhenFlying != nil) then
				return sheet.rotateWholeModelYawWhenFlying != false
			end
		end
	end

	if (cent:GetNWBool("ixCentRotatePitchFly", true) == false) then
		return false
	end

	return cent:GetNWBool("ixCentRotateYawFly", true) != false
end

-- Alias kept for older callers.
rpg.CentRotateYawWhenFlying = rpg.CentRotatePitchWhenFlying

--- How far above the ground the entity origin must sit so the feet rest on the floor.
--- Bone-based: collision/model bounds include empty space under the mesh and leave CENTs hovering.
function rpg.GetCentFootOffset(ent)
	if (!IsValid(ent)) then
		return 0
	end

	if (ent.SetupBones) then
		ent:SetupBones()
	end

	local originZ = ent:GetPos().z
	local lowest

	for _, name in ipairs({
		"ValveBiped.Bip01_L_Toe0",
		"ValveBiped.Bip01_R_Toe0",
		"ValveBiped.Bip01_L_Foot",
		"ValveBiped.Bip01_R_Foot"
	}) do
		local id = ent.LookupBone and ent:LookupBone(name)

		if (!id) then
			continue
		end

		local pos = ent.GetBonePosition and ent:GetBonePosition(id)

		if (!isvector(pos)) then
			continue
		end

		local z = pos.z - originZ

		if (!lowest or z < lowest) then
			lowest = z
		end
	end

	if (lowest) then
		-- Origin Z = ground - (foot Z relative to origin).
		return -lowest
	end

	return 0
end

--- Legacy helper. Possess walk no longer lifts; kept for callers that still pass a pad.
function rpg.GetCentMoveLift(ent)
	return 0
end

function rpg.PlantCentFeet(cent)
	if (!IsValid(cent)) then
		return
	end

	cent._centMoveLifted = nil

	if (cent.SetMoveType) then
		cent:SetMoveType(MOVETYPE_NONE)
	end

	if (rpg.IsCentFlightMode and rpg.IsCentFlightMode(cent)) then
		return
	end

	if (rpg.SnapCentGroundPos) then
		cent:SetPos(rpg.SnapCentGroundPos(cent:GetPos(), cent, 0))
	end

	local phys = cent:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
		phys:SetPos(cent:GetPos())
		phys:SetAngles(cent:GetAngles())
		phys:Wake()
		phys:Sleep()
	end
end

--- Snap a world position down onto solid ground under XY (ignores the CENT itself).
--- Used so place/face never parks the model on a torso HitPos.
--- `lift` defaults to 0 — extra padding used to float CENTs a few units.
function rpg.SnapCentGroundPos(pos, filterEnt, lift)
	if (!isvector(pos)) then
		return pos
	end

	if (lift == nil) then
		lift = 0
	else
		lift = tonumber(lift) or 0
	end

	local filter = filterEnt
	local start = Vector(pos.x, pos.y, pos.z + 64)
	local tr = util.TraceLine({
		start = start,
		endpos = Vector(pos.x, pos.y, pos.z - 256),
		filter = filter,
		mask = MASK_SOLID
	})

	if (!tr.Hit) then
		tr = util.TraceLine({
			start = Vector(pos.x, pos.y, pos.z + 512),
			endpos = Vector(pos.x, pos.y, pos.z - 1024),
			filter = filter,
			mask = MASK_SOLID
		})
	end

	if (!tr.Hit) then
		return Vector(pos.x, pos.y, pos.z + lift)
	end

	local foot = rpg.GetCentFootOffset(filterEnt)

	return Vector(tr.HitPos.x, tr.HitPos.y, tr.HitPos.z + foot + lift)
end

--- Eye height used for CENT camera / aim traces.
function rpg.GetCentEyePos(cent)
	if (!IsValid(cent)) then
		return vector_origin
	end

	local att = cent:LookupAttachment("eyes")

	if (att and att > 0) then
		local data = cent:GetAttachment(att)

		if (data and data.Pos) then
			return data.Pos
		end
	end

	local bone = cent:LookupBone("ValveBiped.Bip01_Head1")

	if (bone) then
		local pos = cent:GetBonePosition(bone)

		if (pos) then
			return pos
		end
	end

	return cent:GetPos() + Vector(0, 0, 64)
end

--- Look angles the CENT is currently facing (body yaw + aim pitch / eyes).
-- Used when possessing so the GM inherits what the CENT was looking at.
function rpg.GetCentLookAngles(cent)
	if (!IsValid(cent)) then
		return Angle(0, 0, 0)
	end

	local yaw = cent:GetAngles().y
	local storedPitch = tonumber(cent:GetNW2Float("ixCentWeaponPitch", 0)) or 0
	local pitch = storedPitch

	local att = cent:LookupAttachment("eyes")

	if (att and att > 0) then
		local data = cent:GetAttachment(att)

		if (data and data.Ang) then
			yaw = data.Ang.y

			-- Eyes pitch when the head is posed; otherwise keep possess-stored aim pitch.
			if (math.abs(data.Ang.p) > 0.5 or math.abs(storedPitch) < 0.05) then
				pitch = data.Ang.p
			end
		end
	end

	return Angle(math.Clamp(pitch, -89, 89), yaw, 0)
end

--- Aim filter: ignore the CENT, its controller body, and the pill controller.
--- Traces that start inside the head mesh otherwise report the CENT as the hit.
function rpg.GetCentAimFilter(cent, extra)
	local filter = {cent}

	if (istable(extra)) then
		for _, ent in ipairs(extra) do
			if (IsValid(ent)) then
				filter[#filter + 1] = ent
			end
		end
	elseif (IsValid(extra)) then
		filter[#filter + 1] = extra
	end

	if (IsValid(cent)) then
		for _, ply in ipairs(player.GetAll()) do
			if (rpg.GetPossessedCent and rpg.GetPossessedCent(ply) == cent) then
				filter[#filter + 1] = ply

				local pill = IsValid(ply.ixSf2eCentPill) and ply.ixSf2eCentPill
					or (pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply))

				if (IsValid(pill)) then
					filter[#filter + 1] = pill
				end
			end
		end
	end

	return filter
end

--- Aim trace from a CENT using the controller's view angles.
function rpg.GetCentAimTrace(cent, ang, dist)
	if (!IsValid(cent)) then
		return {}
	end

	ang = ang or Angle(0, cent:GetAngles().y, 0)
	dist = tonumber(dist) or 32768

	local origin = rpg.GetCentEyePos(cent)
	local forward = ang:Forward()
	-- Nudge out of the skull so MASK_SHOT does not startsolid on the CENT.
	local startPos = origin + forward * 12
	local tr = util.TraceLine({
		start = startPos,
		endpos = origin + forward * dist,
		filter = rpg.GetCentAimFilter(cent),
		mask = MASK_SHOT
	})

	if (IsValid(tr.Entity) and tr.Entity == cent) then
		tr.Entity = NULL
		tr.Hit = tr.HitWorld == true
	end

	return tr
end

--- Eye trace for staff tools: from the possessed CENT's eyes when controlling, else normal player trace.
function rpg.GetControllerEyeTrace(ply, dist)
	if (!IsValid(ply)) then
		return {}
	end

	local cent = rpg.GetPossessedCent(ply)

	if (IsValid(cent)) then
		return rpg.GetCentAimTrace(cent, ply:EyeAngles(), dist)
	end

	return ply:GetEyeTrace()
end

--- World move rate while possessing: Helix walk/run as a base, biased by the CENT's sheet.
--- SF2e Speed / Flying Speed remain combat budgets (feet), not Source u/s.
function rpg.GetPossessWorldSpeed(ply, sprinting)
	local walk = 130
	local run = 225

	if (rpg.ComputeWalkSpeed) then
		walk = rpg.ComputeWalkSpeed(IsValid(ply) and ply:GetCharacter() or nil)
	else
		walk = math.max(75, math.Round(tonumber(ix.config.Get("walkSpeed", 130)) or 130))
	end

	if (rpg.ComputeRunSpeed) then
		run = rpg.ComputeRunSpeed(IsValid(ply) and ply:GetCharacter() or nil)
	else
		run = math.max(walk + 10, math.Round(tonumber(ix.config.Get("runSpeed", 225)) or 225))
	end

	-- Bias toward the CENT's chassis: slow lumbering frames vs quick scouts.
	local cent = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)
	local sheetSpeed = 25

	if (IsValid(cent)) then
		sheetSpeed = tonumber(cent.SheetSpeed) or sheetSpeed

		if (rpg.IsCentFlightMode and rpg.IsCentFlightMode(cent)) then
			sheetSpeed = math.max(sheetSpeed, tonumber(cent.SheetFlyingSpeed) or 0)
		end
	end

	-- 25 ft is the "normal" CENT pace. Clamp so extremes still feel driveable.
	local chassis = math.Clamp(sheetSpeed / 25, 0.7, 1.45)
	walk = math.max(70, math.Round(walk * chassis))
	run = math.max(walk + 15, math.Round(run * chassis))

	if (sprinting) then
		return run
	end

	return walk
end

--- Acceleration / brake for possess drive. Heavier frames feel less snappy.
function rpg.GetPossessDriveFeel(ply, cent, flying)
	local accel = flying and 10 or 14
	local brake = flying and 12 or 18
	local sheetSpeed = tonumber(IsValid(cent) and cent.SheetSpeed) or 25
	local chassis = math.Clamp(sheetSpeed / 25, 0.7, 1.45)

	-- Slower sheet = heavier: lower accel, stronger brake (stops sooner, starts slower).
	accel = accel * (0.65 + (chassis * 0.35))
	brake = brake * (1.35 - (chassis * 0.35))

	return accel, brake
end

function rpg.ApplyPossessAimVisuals(cent, ang)
	if (!IsValid(cent) or !ang) then
		return
	end

	local flying = rpg.IsCentFlightMode(cent)
	local pitch = math.Clamp(ang.p or 0, -70, 70)

	if (flying and rpg.CentRotatePitchWhenFlying(cent)) then
		cent:SetAngles(Angle(pitch, ang.y, 0))
	else
		cent:SetAngles(Angle(0, ang.y, 0))
	end

	-- Clientside weapon draw reads this for aim pitch while possessed.
	if (flying and rpg.CentRotatePitchWhenFlying(cent)) then
		cent:SetNW2Float("ixCentWeaponPitch", 0)
	else
		cent:SetNW2Float("ixCentWeaponPitch", pitch)
	end
end

--- Pill-style velocity damp (phys drive feel) for MOVETYPE_NONE CENTs.
local function dampPossessVelocity(current, target, rate, dt)
	dt = math.min(math.max(dt or FrameTime(), 0), 0.05)
	rate = math.max(0.1, tonumber(rate) or 12)

	return LerpVector(1 - math.exp(-rate * dt), current or vector_origin, target or vector_origin)
end

--- Shared possess step. `opts.predict` = client prediction (no combat budget mutation).
--- Uses Parakeet-style velocity damping so movement isn't a raw per-frame SetPos teleport.
function rpg.ApplyPossessMove(ply, cent, forward, side, up, ang, frameTime, opts)
	if (!IsValid(ply) or !IsValid(cent) or !ang) then
		return false
	end

	opts = opts or {}
	local predict = opts.predict == true
	local flying = rpg.IsCentFlightMode(cent)
	local wish

	if (flying) then
		wish = ang:Forward() * forward + ang:Right() * side + Vector(0, 0, 1) * up
	else
		local flat = Angle(0, ang.y, 0)
		wish = flat:Forward() * forward + flat:Right() * side
		wish.z = 0
	end

	local hasWish = wish:LengthSqr() >= 1

	if (hasWish) then
		wish:Normalize()
	else
		wish = vector_origin
	end

	local sprinting = ply.ixSf2ePossessSprint == true
	local unitsPerSecond = rpg.GetPossessWorldSpeed(ply, sprinting)
	local targetVel = wish * unitsPerSecond
	local feelAccel, feelBrake = rpg.GetPossessDriveFeel(ply, cent, flying)
	local accel = tonumber(opts.accel) or feelAccel
	local brake = tonumber(opts.brake) or feelBrake

	frameTime = math.max(0, tonumber(frameTime) or FrameTime())
	cent._centPossessVel = dampPossessVelocity(
		cent._centPossessVel,
		hasWish and targetVel or vector_origin,
		hasWish and accel or brake,
		frameTime
	)

	local vel = cent._centPossessVel or vector_origin

	if (vel:LengthSqr() < 4) then
		cent._centPossessVel = vector_origin

		if (!flying) then
			rpg.PlantCentFeet(cent)
		end

		rpg.ApplyPossessAimVisuals(cent, ang)
		return false
	end

	-- Combat: SF2e Speed / Flying Speed is remaining budget in feet, not velocity.
	local enc, combatant

	if (!predict and rpg.combat and rpg.combat.FindForEntity) then
		enc, combatant = rpg.combat.FindForEntity(cent)
	end

	local ignoreBudget = ply:GetNWBool("ixCentMoverIgnoreBudget", false)
	local inCombatMove = (!predict) and enc and combatant and !combatant.left and !ignoreBudget

	if (inCombatMove) then
		local remaining = math.max(0, tonumber(combatant.speedRemaining) or 0)

		if (remaining <= 0) then
			cent._centPossessVel = vector_origin

			if (!flying) then
				rpg.PlantCentFeet(cent)
			end

			rpg.ApplyPossessAimVisuals(cent, ang)
			return false
		end
	elseif (predict) then
		-- Client: if combat HUD shows no budget left and free-move is off, don't predict drift.
		local remaining = tonumber(ply.ixSf2ePredictSpeedRemaining)

		if (remaining != nil and remaining <= 0 and !ignoreBudget) then
			local inCombat = IsValid(cent) and (cent.GetCombatId and cent:GetCombatId() or 0) > 0

			if (inCombat) then
				cent._centPossessVel = vector_origin

				if (!flying) then
					rpg.PlantCentFeet(cent)
				end

				rpg.ApplyPossessAimVisuals(cent, ang)
				return false
			end
		end
	end

	local step = vel * frameTime
	local startPos = cent:GetPos()
	local dest = startPos + step

	if (inCombatMove) then
		local remaining = math.max(0, tonumber(combatant.speedRemaining) or 0)
		local maxUnits = rpg.FeetToUnits(remaining)
		local dist = step:Length()

		if (dist > maxUnits) then
			if (dist > 0) then
				step = step * (maxUnits / dist)
			else
				step = vector_origin
			end

			dest = startPos + step
			dist = maxUnits
			cent._centPossessVel = vector_origin
		end

		combatant.speedRemaining = math.max(0, remaining - rpg.UnitsToFeet(dist))

		if (!combatant._nextSpeedSync or CurTime() >= combatant._nextSpeedSync) then
			combatant._nextSpeedSync = CurTime() + 0.15

			if (rpg.combat.Sync) then
				rpg.combat.Sync(enc)
			end
		end
	end

	if (!flying) then
		-- Stay planted on the ground (no walk-lift). NOCLIP only for the SetPos step.
		cent:SetMoveType(MOVETYPE_NOCLIP)
		dest = rpg.SnapCentGroundPos(dest, cent, 0)
	end

	cent:SetPos(dest)
	rpg.ApplyPossessAimVisuals(cent, ang)

	local phys = cent:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
		phys:SetPos(cent:GetPos())
		phys:SetAngles(cent:GetAngles())

		if (!predict) then
			phys:Wake()
			phys:Sleep()
		end
	end

	return true
end

local function normalizePossessWish(value)
	value = tonumber(value) or 0

	if (math.abs(value) > 1) then
		value = value / 10000
	end

	return math.Clamp(value, -1, 1)
end

function rpg.TickPossessedCent(ply, frameTime, opts)
	if (!IsValid(ply)) then
		return
	end

	local cent = rpg.GetPossessedCent(ply)

	if (!IsValid(cent)) then
		return
	end

	local ang = ply.ixSf2ePossessAng or ply:EyeAngles()
	local f = normalizePossessWish(ply.ixSf2ePossessWishF)
	local s = normalizePossessWish(ply.ixSf2ePossessWishS)
	local u = math.Clamp(tonumber(ply.ixSf2ePossessWishU) or 0, -1, 1)

	rpg.ApplyPossessMove(ply, cent, f, s, u, ang, frameTime, opts)
end

hook.Add("StartCommand", "ixSf2ePossessCentCmd", function(ply, cmd)
	if (!IsValid(ply) or !rpg.IsPossessingCent(ply)) then
		return
	end

	-- Buttons, not move floats. Clearing the floats on the client used to reach the server as zero,
	-- so the CENT's wish was empty and possess walking never ran.
	local forward = 0
	local side = 0

	if (cmd:KeyDown(IN_FORWARD)) then
		forward = forward + 1
	end

	if (cmd:KeyDown(IN_BACK)) then
		forward = forward - 1
	end

	if (cmd:KeyDown(IN_MOVELEFT)) then
		side = side - 1
	end

	if (cmd:KeyDown(IN_MOVERIGHT)) then
		side = side + 1
	end

	ply.ixSf2ePossessWishF = forward
	ply.ixSf2ePossessWishS = side
	ply.ixSf2ePossessWishU = (cmd:KeyDown(IN_JUMP) and 1 or 0) - (cmd:KeyDown(IN_DUCK) and 1 or 0)
	ply.ixSf2ePossessSprint = cmd:KeyDown(IN_SPEED)
	ply.ixSf2ePossessAng = cmd:GetViewAngles()

	if (SERVER) then
		cmd:ClearMovement()
		cmd:SetForwardMove(0)
		cmd:SetSideMove(0)
		cmd:SetUpMove(0)
		cmd:RemoveKey(IN_JUMP)
		cmd:RemoveKey(IN_DUCK)
		cmd:RemoveKey(IN_SPEED)
	end
end)

hook.Add("SetupMove", "ixSf2ePossessFreezeBody", function(ply, mv)
	if (rpg.IsPossessingCent(ply)) then
		mv:SetMaxClientSpeed(0)
		mv:SetMaxSpeed(0)
		mv:SetForwardSpeed(0)
		mv:SetSideSpeed(0)
		mv:SetUpSpeed(0)
		mv:SetVelocity(Vector(0, 0, math.min(0, mv:GetVelocity().z)))
	end
end)

--- Synthetic SF weapon table for CENT Strikes when no item row exists.
function rpg.GetCentWeaponItem(cent)
	if (!IsValid(cent) or !cent.GetCombatSheet) then
		return nil
	end

	local sheet = cent:GetCombatSheet() or {}
	local weapons = istable(sheet.weapons) and sheet.weapons or {}

	for _, entry in ipairs(weapons) do
		if (istable(entry) and (entry.sfDamage or entry.damage)) then
			return {
				sfDamage = entry.sfDamage or entry.damage or "1d8",
				sfDamageType = entry.sfDamageType or entry.damageType or "piercing",
				sfTraits = entry.sfTraits or entry.traits or {},
				sfRange = tonumber(entry.sfRange or entry.range) or 30,
				sfMelee = entry.sfMelee == true or entry.melee == true,
				sfCategory = entry.sfCategory or entry.category or "martial",
				sfCombat = true,
				class = entry.class or sheet.weaponClass or ""
			}
		end
	end

	local class = sheet.weaponClass or ""
	local ranged = isstring(class) and class != "" and !string.find(string.lower(class), "melee")

	return {
		sfDamage = "1d8",
		sfDamageType = "piercing",
		sfTraits = {},
		sfRange = ranged and 60 or 5,
		sfMelee = !ranged,
		sfCategory = "martial",
		sfCombat = true,
		class = class
	}
end
