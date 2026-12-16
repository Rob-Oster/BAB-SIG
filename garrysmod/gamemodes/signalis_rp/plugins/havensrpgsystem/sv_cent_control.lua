if (!SERVER) then
	return
end

util.AddNetworkString("ixSf2eCentPossess")
util.AddNetworkString("ixSf2eCentUnpossess")
util.AddNetworkString("ixSf2eCentControllerPlace")
util.AddNetworkString("ixSf2eCentControllerToggleBudget")
util.AddNetworkString("ixSf2eCentControllerToggleFlight")
util.AddNetworkString("ixSf2eCentToggleRaise")

local rpg = ix.haven.rpg

local possessorsByCent = {} -- [centIndex] = player

local function clearPossessorMap(ply)
	for idx, controller in pairs(possessorsByCent) do
		if (controller == ply) then
			possessorsByCent[idx] = nil
		end
	end
end

local function possessNetReady(ply, key, cooldown)
	cooldown = cooldown or 0.2
	key = key or "ixSf2ePossessNetAt"

	if (!IsValid(ply)) then
		return false
	end

	local nextAt = ply[key] or 0

	if (CurTime() < nextAt) then
		return false
	end

	ply[key] = CurTime() + cooldown

	return true
end

local function applyPossessBodyHide(ply)
	if (!IsValid(ply)) then
		return
	end

	if (ply._havenPossessHideApplied != true) then
		ply._havenPossessPrevNoDraw = ply:GetNoDraw()
		ply._havenPossessPrevRender = ply:GetRenderMode()
		ply._havenPossessPrevColor = ply:GetColor()
		ply._havenPossessPrevMove = ply:GetMoveType()
		ply._havenPossessPrevSolid = ply:GetSolid()
		ply._havenPossessHideApplied = true
	end

	ply:SetNoDraw(true)
	ply:DrawShadow(false)
	ply:SetRenderMode(RENDERMODE_NONE)
	ply:SetColor(Color(255, 255, 255, 0))
	ply:SetMoveType(MOVETYPE_NONE)
	ply:SetSolid(SOLID_NONE)
	ply:DrawViewModel(false)
	ply:SetNWBool("ixSf2ePossessHidden", true)
end

--- Toolgun / active weapon while possessing still eats LMB. Stash and force hands.
local function holsterPossessWeapons(ply)
	if (!IsValid(ply)) then
		return
	end

	local active = ply:GetActiveWeapon()

	if (IsValid(active) and active:GetClass() != "ix_hands") then
		ply._havenPossessPrevWep = active:GetClass()
	elseif (!ply._havenPossessPrevWep) then
		ply._havenPossessPrevWep = "ix_hands"
	end

	if (!ply:HasWeapon("ix_hands")) then
		ply:Give("ix_hands")
	end

	local hands = ply:GetWeapon("ix_hands")

	-- Defer the swap a tick so ARC9 Holster/KillTimer isn't racing an uninitialized SWEP.
	timer.Simple(0, function()
		if (!IsValid(ply) or !rpg.IsPossessingCent or !rpg.IsPossessingCent(ply)) then
			return
		end

		if (IsValid(hands)) then
			ply:SetActiveWeapon(hands)
		elseif (ply:HasWeapon("ix_hands")) then
			ply:SelectWeapon("ix_hands")
		end

		ply:DrawViewModel(false)
	end)
end

local function restorePossessWeapons(ply)
	if (!IsValid(ply)) then
		return
	end

	local prev = ply._havenPossessPrevWep
	ply._havenPossessPrevWep = nil

	timer.Simple(0, function()
		if (!IsValid(ply)) then
			return
		end

		if (!isstring(prev) or prev == "" or prev == "ix_hands") then
			if (ply:HasWeapon("ix_hands")) then
				ply:SelectWeapon("ix_hands")
			end

			return
		end

		if (ply:HasWeapon(prev)) then
			ply:SelectWeapon(prev)
		elseif (ply:HasWeapon("ix_hands")) then
			ply:SelectWeapon("ix_hands")
		end
	end)
end

local function observerForceTimerName(ply)
	return "ixSf2eForceObserver_" .. (ply:SteamID64() or tostring(ply:EntIndex()))
end

local function cancelObserverForce(ply)
	if (!IsValid(ply)) then
		return
	end

	ply._havenForceObserverUntil = 0
	timer.Remove(observerForceTimerName(ply))
end

--- Match Helix observer.lua PlayerNoClip(true). Helix "Observer" == MOVETYPE_NOCLIP + hide.
--- soft=true: only repair movetype/hide if something snapped us back to walk — never teleport/zero vel.
local function applyHelixObserverEnter(ply, pos, ang, soft)
	if (!IsValid(ply)) then
		return
	end

	if (!soft) then
		if (isvector(pos)) then
			ply:SetPos(pos)
		end

		if (ang) then
			ply:SetEyeAngles(ang)
		end

		ply:SetVelocity(vector_origin)
	end

	-- Only seed return point once so re-asserts do not chase the camera.
	if (!istable(ply.ixObsData)) then
		ply.ixObsData = {
			Vector(isvector(pos) and pos or ply:GetPos()),
			Angle(ang or ply:EyeAngles())
		}
	end

	if (ply:GetMoveType() != MOVETYPE_NOCLIP) then
		ply:SetMoveType(MOVETYPE_NOCLIP)
	end

	ply:SetNoDraw(true)
	ply:SetNotSolid(true)
	ply:DrawShadow(false)
	ply:AddEffects(EF_NOSHADOW)
	ply:GodEnable()
	ply:SetNoTarget(true)
	ply:SetRenderMode(RENDERMODE_NONE)
	ply:SetColor(Color(255, 255, 255, 0))

	if (ply.DrawWorldModel) then
		ply:DrawWorldModel(false)
	end

	if (ply._havenObserverHooked != true) then
		ply._havenObserverHooked = true
		hook.Run("OnPlayerObserve", ply, true)
	end
end

--- Always Observer after leaving a CENT. Never ConCommand("noclip") — that toggles and races.
local function enterObserverAfterUnpossess(ply, nearCent)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	if (hook.Run("CanPlayerEnterObserver", ply) == false) then
		return
	end

	local ang = ply:EyeAngles()
	local pos = IsValid(nearCent) and (nearCent:GetPos() + Vector(40, 0, 24)) or ply:GetPos()
	local timerName = observerForceTimerName(ply)

	ply._havenObserverHooked = nil
	ply.ixObsData = nil
	-- Brief window only — soft reasserts must not lock movement.
	ply._havenForceObserverUntil = CurTime() + 0.45

	applyHelixObserverEnter(ply, pos, ang, false)

	timer.Create(timerName, 0.05, 9, function()
		if (!IsValid(ply)) then
			timer.Remove(timerName)
			return
		end

		if ((ply._havenForceObserverUntil or 0) < CurTime()) then
			timer.Remove(timerName)
			return
		end

		-- Already possessing again — stop fighting the CENT hide.
		if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply)) then
			cancelObserverForce(ply)
			return
		end

		-- Soft: keep Observer flags if pill restore snapped to walk; do not pin position.
		if (ply:GetMoveType() != MOVETYPE_NOCLIP or !ply:GetNoDraw() or !istable(ply.ixObsData)) then
			applyHelixObserverEnter(ply, nil, nil, true)
		end
	end)
end

local function restorePossessBody(ply, nearCent)
	if (!IsValid(ply)) then
		return
	end

	ply:SetNWBool("ixSf2ePossessHidden", false)

	-- Clear possess-hide bookkeeping; observer entry below owns draw / movetype.
	ply._havenPossessHideApplied = nil
	ply._havenPossessPrevNoDraw = nil
	ply._havenPossessPrevRender = nil
	ply._havenPossessPrevColor = nil
	ply._havenPossessPrevMove = nil
	ply._havenPossessPrevSolid = nil

	ply:SetRenderMode(RENDERMODE_NORMAL)
	ply:SetColor(Color(255, 255, 255, 255))

	restorePossessWeapons(ply)

	-- Always leave possession in Helix Observer (noclip).
	enterObserverAfterUnpossess(ply, nearCent)
end

--- Called from pill_ent_cent:OnRemove so noclip / pk_pill_restore stay in sync.
function rpg.OnCentPillControllerRemoved(ply, cent)
	if (!IsValid(ply)) then
		return
	end

	ply.ixSf2eCentPill = nil

	local idx = ply:GetNWInt("ixSf2ePossessCent", 0)

	if (idx != 0 and IsValid(cent) and idx == cent:EntIndex()) then
		ply:SetNWInt("ixSf2ePossessCent", 0)
	elseif (idx != 0 and !IsValid(cent)) then
		ply:SetNWInt("ixSf2ePossessCent", 0)
	end

	clearPossessorMap(ply)
	ply:SetViewEntity(NULL)
	restorePossessBody(ply, cent)

	if (IsValid(cent)) then
		cent._centPossessVel = nil

		if (rpg.PlantCentFeet) then
			rpg.PlantCentFeet(cent)
		end
	end
end

function rpg.UnpossessCent(ply, silent)
	if (!IsValid(ply)) then
		return false
	end

	local idx = ply:GetNWInt("ixSf2ePossessCent", 0)
	local cent = rpg.GetPossessedCent(ply)
	local pill = IsValid(ply.ixSf2eCentPill) and ply.ixSf2eCentPill
		or (pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply))

	if (idx == 0 and !IsValid(cent) and !IsValid(pill)) then
		-- Not actually possessing — do not force Observer (PossessCent calls this first).
		clearPossessorMap(ply)
		return false
	end

	ply:SetNWInt("ixSf2ePossessCent", 0)
	clearPossessorMap(ply)
	ply:SetViewEntity(NULL)
	ply.ixSf2eCentPill = nil

	if (IsValid(cent)) then
		cent._centPossessVel = nil
	end

	-- Release Parakeet controller (hides/freezes body like a phys pill).
	-- Mark so OnRemove does not re-enter PlantCentFeet / map clears.
	if (IsValid(pill) and pill:GetClass() == "pill_ent_cent") then
		pill._havenUnpossessing = true
		pill.notDead = true
		pill:Remove()
	elseif (pk_pills and pk_pills.restoreCent) then
		pk_pills.restoreCent(ply)
	end

	restorePossessBody(ply, cent)

	if (IsValid(cent) and rpg.PlantCentFeet) then
		rpg.PlantCentFeet(cent)
	end

	if (!silent and possessNetReady(ply, "ixSf2ePossessNotifyAt", 0.35)) then
		ply:Notify("Left CENT possession.")
	end

	return true
end

function rpg.SetCentWepRaised(cent, raised)
	if (!rpg.IsCentEntity(cent)) then
		return false
	end

	cent:SetNWBool("ixCentWepRaised", raised == true)

	if (cent.PlayCentAnimSlot and rpg.ResolveCentAnimSlot) then
		cent:PlayCentAnimSlot(rpg.ResolveCentAnimSlot(cent), true)
	end

	return true
end

function rpg.ToggleCentWepRaised(ply, cent)
	if (!IsValid(ply) or !rpg.IsCentEntity(cent)) then
		return false
	end

	local nextState = !cent:GetNWBool("ixCentWepRaised", false)
	rpg.SetCentWepRaised(cent, nextState)

	if (possessNetReady(ply, "ixSf2eRaiseNotifyAt", 0.35)) then
		local armed = rpg.CentHasWeapon and rpg.CentHasWeapon(cent)
		local inCombat = (cent.GetCombatId and cent:GetCombatId() or 0) > 0
		ply:Notify(nextState
			and (armed and "CENT gun raised (combat idle)." or "CENT combat stance (unarmed).")
			or (armed and (inCombat and "CENT gun lowered (still in combat)." or "CENT gun lowered (passive idle).")
				or (inCombat and "CENT passive stance (still in combat)." or "CENT passive idle.")))
	end

	return true
end

function rpg.PossessCent(ply, cent)
	if (!IsValid(ply) or !ply:IsAdmin() or !rpg.IsCentEntity(cent)) then
		return false, "invalid"
	end

	if (rpg.IsCentDead and rpg.IsCentDead(cent)) then
		return false, "dead"
	end

	local idx = cent:EntIndex()
	local other = possessorsByCent[idx]

	if (IsValid(other) and other != ply) then
		return false, "busy"
	end

	-- Already on this CENT — treat as no-op (toggle-off is handled by the net receiver).
	if (rpg.GetPossessedCent(ply) == cent) then
		return true
	end

	-- Drop any previous possession (this admin or another CENT).
	rpg.UnpossessCent(ply, true)
	-- Unpossess may have started an Observer force window — kill it before we hide as the CENT.
	cancelObserverForce(ply)

	possessorsByCent[idx] = ply
	ply:SetNWInt("ixSf2ePossessCent", idx)
	cent._centPossessVel = Vector(0, 0, 0)
	-- Do NOT SetViewEntity(cent): the engine copies full EyeAngles (incl. pitch)
	-- onto the view entity and tips the whole model. CalcView handles the camera.

	-- Match the CENT's look so auto-possess / takeovers don't start facing the wrong way.
	local look = (rpg.GetCentLookAngles and rpg.GetCentLookAngles(cent))
		or Angle(0, cent:GetAngles().y, 0)

	ply:SetEyeAngles(look)
	ply.ixSf2ePossessAng = look

	if (rpg.ApplyPossessAimVisuals) then
		rpg.ApplyPossessAimVisuals(cent, look)
	end

	-- Become the CENT: hide staff body, freeze it on the CENT, no viewmodel.
	applyPossessBodyHide(ply)
	holsterPossessWeapons(ply)
	ply:SetPos(cent:GetPos())

	-- Re-assert after pos/pill setup (some paths reset view angles).
	timer.Simple(0, function()
		if (!IsValid(ply) or rpg.GetPossessedCent(ply) != cent) then
			return
		end

		ply:SetEyeAngles(look)
		ply.ixSf2ePossessAng = look
	end)

	-- Parakeet pill controller: phys-pill body lock + drive tick + PVS follow.
	if (pk_pills and pk_pills.applyCent) then
		local ctrl = pk_pills.applyCent(ply, cent)

		if (IsValid(ctrl)) then
			ply.ixSf2eCentPill = ctrl
		else
			ply.ixSf2eCentPill = nil
		end
	else
		ply.ixSf2eCentPill = nil
	end

	-- Re-apply hide / hands after pill mapEnt (pill init used to force DrawViewModel on).
	applyPossessBodyHide(ply)
	holsterPossessWeapons(ply)

	if (rpg.BindSpeakCent) then
		rpg.BindSpeakCent(ply, cent)
	end

	-- Possession = you ARE this CENT in combat: observer as your body, fighter HUD/actions as the CENT.
	local enc = rpg.combat and rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(cent))

	if (enc and enc.status != (rpg.COMBAT_STATUS and rpg.COMBAT_STATUS.ENDED)) then
		if (rpg.combat.SetObserver) then
			rpg.combat.SetObserver(enc, ply, true)
		end

		ply:SetNWBool("ixSf2eInCombat", true)
		ply:SetNWInt("ixSf2eCombatId", enc.id or 0)

		local character = ply:GetCharacter()

		if (character) then
			character:SetData("sf2e_combat_id", enc.id or 0)
		end

		if (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	end

	if (possessNetReady(ply, "ixSf2ePossessNotifyAt", 0.5)) then
		local name = cent.GetCentName and cent:GetCentName() or "the CENT"
		local tip = "You are " .. name .. ". WASD move; R raise/lower; V leave; F flight."

		if (enc) then
			tip = tip .. " Combat: you control this CENT's turns."
		end

		ply:Notify(tip)
	end

	return true
end

net.Receive("ixSf2eCentPossess", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	if (!possessNetReady(client, "ixSf2ePossessToggleAt", 0.2)) then
		return
	end

	local ent = Entity(net.ReadUInt(16))

	if (!rpg.IsCentEntity(ent)) then
		client:Notify("Aim at a CENT.")
		return
	end

	if (rpg.GetPossessedCent(client) == ent) then
		rpg.UnpossessCent(client, true)
		return
	end

	local ok, err = rpg.PossessCent(client, ent)

	if (!ok) then
		if (err == "busy") then
			client:Notify("Another admin is already controlling that CENT.")
		else
			client:Notify("Could not possess that CENT.")
		end
	end
end)

net.Receive("ixSf2eCentUnpossess", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	if (!possessNetReady(client, "ixSf2ePossessToggleAt", 0.2)) then
		return
	end

	rpg.UnpossessCent(client, false)
end)

-- pk_pill_restore concommand calls the module-local restore(), not pk_pills.restore.
-- Rebind the concommand so V / momo exit hits UnpossessCent for CENT pills.
local function wrapPillRestoreForCent()
	if (!pk_pills or pk_pills._havenCentRestoreWrapped) then
		return false
	end

	if (isfunction(pk_pills.restore)) then
		local oldRestore = pk_pills.restore

		pk_pills.restore = function(ply, breakout)
			if (IsValid(ply) and pk_pills.getMappedEnt) then
				local ent = pk_pills.getMappedEnt(ply)

				if (IsValid(ent) and ent:GetClass() == "pill_ent_cent" and rpg.UnpossessCent) then
					rpg.UnpossessCent(ply, true)
					return true
				end
			end

			return oldRestore(ply, breakout)
		end
	end

	concommand.Add("pk_pill_restore", function(ply)
		if (!IsValid(ply)) then
			return
		end

		local ent = pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply)

		if (IsValid(ent) and ent:GetClass() == "pill_ent_cent" and rpg.UnpossessCent) then
			rpg.UnpossessCent(ply, true)
			return
		end

		if (isfunction(pk_pills.restore)) then
			pk_pills.restore(ply)
		end
	end)

	pk_pills._havenCentRestoreWrapped = true
	return true
end

hook.Add("InitPostEntity", "ixSf2eWrapPillRestoreCent", function()
	if (wrapPillRestoreForCent()) then
		return
	end

	-- pk_pills may load after gamemode InitPostEntity.
	timer.Create("ixSf2eWrapPillRestoreCentRetry", 1, 30, function()
		if (wrapPillRestoreForCent()) then
			timer.Remove("ixSf2eWrapPillRestoreCentRetry")
		end
	end)
end)
-- While we are forcing Observer after leave, block the noclip key from toggling it back off.
hook.Add("PlayerNoClip", "ixSf2ePossessObserverForce", function(ply, state)
	if (!IsValid(ply)) then
		return
	end

	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply)) then
		-- Leave via noclip key: unpossess + allow entering Observer.
		if (state == true) then
			rpg.UnpossessCent(ply, false)
			return true
		end

		return false
	end

	local untilAt = tonumber(ply._havenForceObserverUntil) or 0

	if (untilAt > CurTime() and state == false) then
		return false
	end
end)

net.Receive("ixSf2eCentToggleRaise", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	if (!possessNetReady(client, "ixSf2eRaiseToggleAt", 0.2)) then
		return
	end

	local cent = rpg.GetPossessedCent(client)

	if (!IsValid(cent)) then
		return
	end

	rpg.ToggleCentWepRaised(client, cent)
end)

-- Hold R while possessing = Helix-style raise/lower on the CENT (not the staff body / not exit).
hook.Add("KeyPress", "ixSf2ePossessCentRaise", function(ply, key)
	if (!IsValid(ply) or key != IN_RELOAD or !rpg.IsPossessingCent(ply)) then
		return
	end

	local steamId = ply:SteamID()
	local sid = ply:SteamID64() or tostring(ply:EntIndex())
	local raiseTime = tonumber(ix.config.Get("weaponRaiseTime", 1)) or 1

	local function blockHelixRaise()
		timer.Remove("ixToggleRaise" .. steamId)
	end

	blockHelixRaise()
	-- Helix GM:KeyPress may recreate the timer after this hook; strip it next tick too.
	timer.Simple(0, blockHelixRaise)

	timer.Create("ixSf2eCentRaise" .. sid, raiseTime, 1, function()
		if (!IsValid(ply) or !rpg.IsPossessingCent(ply)) then
			return
		end

		local cent = rpg.GetPossessedCent(ply)

		if (IsValid(cent)) then
			rpg.ToggleCentWepRaised(ply, cent)
		end
	end)
end)

hook.Add("KeyRelease", "ixSf2ePossessCentRaise", function(ply, key)
	if (!IsValid(ply) or key != IN_RELOAD) then
		return
	end

	timer.Remove("ixToggleRaise" .. ply:SteamID())
	timer.Remove("ixSf2eCentRaise" .. (ply:SteamID64() or tostring(ply:EntIndex())))
end)

function rpg.ToggleCentMoverBudget(client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return false
	end

	-- Tool Reload often double-fires; without this you get free-move ON then budget ON in one press.
	if (!possessNetReady(client, "ixSf2eBudgetToggleAt", 0.25)) then
		return false
	end

	local nextState = !client:GetNWBool("ixCentMoverIgnoreBudget", false)

	client:SetNWBool("ixCentMoverIgnoreBudget", nextState)
	client:Notify(nextState
		and "CENT free-move ON (ignore combat Speed budget)."
		or "CENT combat Speed budget ON.")

	return true
end

net.Receive("ixSf2eCentControllerToggleBudget", function(_, client)
	rpg.ToggleCentMoverBudget(client)
end)

function rpg.SetCentFlightMode(cent, enabled, notifyPly)
	if (!rpg.IsCentEntity(cent)) then
		return false
	end

	enabled = enabled == true

	if (enabled and !rpg.CentCanFly(cent)) then
		if (IsValid(notifyPly)) then
			notifyPly:Notify("This CENT has no Flying Speed set.")
		end

		cent:SetNWBool("ixCentFlightMode", false)
		return false
	end

	cent:SetNWBool("ixCentFlightMode", enabled)

	if (!enabled) then
		local grounded = rpg.SnapCentGroundPos(cent:GetPos(), cent, 0)
		cent:SetPos(grounded)

		local phys = cent:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:EnableMotion(false)
			phys:Wake()
			phys:Sleep()
		end
	end

	-- Combat Stride budget uses walking vs flying speed depending on mode.
	if (rpg.combat and rpg.combat.FindForEntity) then
		local enc, combatant = rpg.combat.FindForEntity(cent)

		if (enc and combatant and !combatant.left) then
			local sheet = cent.GetCombatSheet and cent:GetCombatSheet() or {}
			local nextFeet = enabled
				and (tonumber(sheet.flyingSpeed) or rpg.GetCentFlyingSpeed(cent) or 0)
				or (tonumber(sheet.speed) or 25)

			combatant.speedFeet = math.max(0, nextFeet)
			-- Don't invent leftover budget; clamp any remaining to the new cap.
			combatant.speedRemaining = math.min(tonumber(combatant.speedRemaining) or 0, combatant.speedFeet)

			if (rpg.combat.Sync) then
				rpg.combat.Sync(enc)
			end
		end
	end

	if (IsValid(notifyPly)) then
		notifyPly:Notify(enabled
			and ("Flight mode ON (Flying Speed " .. tostring(rpg.GetCentFlyingSpeed(cent)) .. " ft).")
			or "Flight mode OFF (grounded).")
	end

	return true
end

function rpg.ToggleCentFlightMode(cent, notifyPly)
	if (!rpg.IsCentEntity(cent)) then
		return false
	end

	return rpg.SetCentFlightMode(cent, !cent:GetNWBool("ixCentFlightMode", false), notifyPly)
end

net.Receive("ixSf2eCentControllerToggleFlight", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local idx = net.ReadUInt(16)
	local cent = rpg.GetPossessedCent(client)

	if (!IsValid(cent)) then
		cent = Entity(idx)
	end

	if (!rpg.IsCentEntity(cent)) then
		client:Notify("Possess a CENT (or aim one) to toggle flight.")
		return
	end

	rpg.ToggleCentFlightMode(cent, client)
end)

--- Shared placement helper (drag-place from the tool).
function rpg.PlaceCentControlled(client, ent, dest, yaw, ignoreBudget)
	if (!IsValid(client) or !client:IsAdmin() or !rpg.IsCentEntity(ent)) then
		return false
	end

	local startPos = ent:GetPos()
	local flying = rpg.IsCentFlightMode(ent)
	local flat = dest - startPos

	flat.z = 0

	-- Right-click rotate sends the CENT's own position. Do not move them for that.
	if (flat:LengthSqr() <= 64) then
		ent:SetAngles(Angle(0, yaw or ent:GetAngles().y, 0))
		return true
	end
	ignoreBudget = ignoreBudget or client:GetNWBool("ixCentMoverIgnoreBudget", false)
	local enc, combatant

	if (rpg.combat and rpg.combat.FindForEntity) then
		enc, combatant = rpg.combat.FindForEntity(ent)
	end

	if (!ignoreBudget and enc and combatant and !combatant.left) then
		if (combatant.aooHold) then
			client:Notify("Offering attack of opportunity...")
			return false
		end

		local remaining = math.max(0, tonumber(combatant.speedRemaining) or 0)
		local maxUnits = rpg.FeetToUnits(remaining)
		local delta = dest - startPos
		local move = flying and delta or Vector(delta.x, delta.y, 0)
		local dist = move:Length()

		if (maxUnits <= 0) then
			client:Notify("No movement budget (toggle free-move).")

			-- Place/face always applies look yaw; pitch tip is possession-only.
			ent:SetAngles(Angle(0, yaw, 0))

			return false
		end

		if (dist > maxUnits and dist > 0) then
			move = move:GetNormalized() * maxUnits
			dest = startPos + move
			dist = maxUnits
		end

		if (combatant.strideProvokes and rpg.combat.OfferAttacksOfOpportunity) then
			local haltPos = rpg.combat.OfferAttacksOfOpportunity(enc, combatant, startPos, dest)

			if (haltPos) then
				client:Notify("Offering attack of opportunity...")
				return false
			end
		end

		combatant.speedRemaining = math.max(0, remaining - rpg.UnitsToFeet(dist))

		if (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	end

	if (flying) then
		-- Keep requested air position; only a tiny lift so the origin isn't in the brush.
		dest = Vector(dest.x, dest.y, dest.z)
	else
		dest = rpg.SnapCentGroundPos(dest, ent, 0)
	end

	ent:SetPos(dest)
	ent:SetAngles(Angle(0, yaw, 0))

	local phys = ent:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
		phys:Wake()
		phys:Sleep()
	end

	return true
end

net.Receive("ixSf2eCentControllerPlace", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local ent = Entity(net.ReadUInt(16))
	local dest = net.ReadVector()
	local yaw = net.ReadFloat()

	rpg.PlaceCentControlled(client, ent, dest, yaw)
end)

-- Keep old mover nets working for one cycle.
net.Receive("ixSf2eCentMoverToggleBudget", function(_, client)
	rpg.ToggleCentMoverBudget(client)
end)

net.Receive("ixSf2eCentMoverMove", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local ent = Entity(net.ReadUInt(16))
	local dest = net.ReadVector()
	local yaw = net.ReadFloat()

	rpg.PlaceCentControlled(client, ent, dest, yaw)
end)

hook.Add("Think", "ixSf2ePossessCentMove", function()
	for _, ply in ipairs(player.GetAll()) do
		local cent = rpg.GetPossessedCent(ply)

		if (!IsValid(cent)) then
			if (IsValid(ply) and (ply:GetNWInt("ixSf2ePossessCent", 0) != 0 or ply:GetNWBool("ixSf2ePossessHidden", false))) then
				rpg.UnpossessCent(ply, true)
			end
		else
			-- Stay invisible / glued to the CENT (Helix and other addons love resetting NoDraw).
			applyPossessBodyHide(ply)
			ply:SetPos(cent:GetPos())

			-- Keep toolgun unequipped for the whole possession.
			local wep = ply:GetActiveWeapon()

			if (!IsValid(wep) or wep:GetClass() != "ix_hands") then
				holsterPossessWeapons(ply)
			end

			-- When a pill_ent_cent controller exists it owns the drive tick.
			local pill = IsValid(ply.ixSf2eCentPill) and ply.ixSf2eCentPill
				or (pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply))

			if (IsValid(pill) and pill:GetClass() == "pill_ent_cent") then
				ply.ixSf2eCentPill = pill
			else
				rpg.TickPossessedCent(ply, FrameTime())
			end
		end
	end
end)

-- While possessing you are the CENT — no weapon swaps back to the toolgun.
hook.Add("PlayerSwitchWeapon", "ixSf2ePossessBlockSwitch", function(ply, _, newWep)
	if (!IsValid(ply) or !rpg.IsPossessingCent(ply)) then
		return
	end

	if (IsValid(newWep) and newWep:GetClass() == "ix_hands") then
		return
	end

	return true
end)

-- Hands are holstered for possession; do not punch the CENT you're inside of.
hook.Add("CanPlayerThrowPunch", "ixSf2ePossessNoPunch", function(ply)
	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply)) then
		return false
	end
end)

hook.Add("PlayerDisconnected", "ixSf2ePossessCleanup", function(ply)
	rpg.UnpossessCent(ply, true)
end)

hook.Add("PlayerDeath", "ixSf2ePossessCleanup", function(ply)
	rpg.UnpossessCent(ply, true)
end)
