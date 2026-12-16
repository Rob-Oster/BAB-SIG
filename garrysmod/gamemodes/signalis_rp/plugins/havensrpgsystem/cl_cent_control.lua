if (!CLIENT) then
	return
end

local rpg = ix.haven.rpg

function rpg.RequestPossessCent(cent)
	if (!rpg.IsCentEntity(cent)) then
		return
	end

	if (IsFirstTimePredicted and !IsFirstTimePredicted()) then
		return
	end

	net.Start("ixSf2eCentPossess")
		net.WriteUInt(cent:EntIndex(), 16)
	net.SendToServer()
end

function rpg.RequestUnpossessCent()
	if (IsFirstTimePredicted and !IsFirstTimePredicted()) then
		return
	end

	net.Start("ixSf2eCentUnpossess")
	net.SendToServer()
end

function rpg.RequestToggleCentRaise()
	if (IsFirstTimePredicted and !IsFirstTimePredicted()) then
		return
	end

	if (!rpg.IsPossessingCent(LocalPlayer())) then
		return
	end

	net.Start("ixSf2eCentToggleRaise")
	net.SendToServer()
end

function rpg.RequestToggleCentFlight(cent)
	cent = cent or rpg.GetPossessedCent(LocalPlayer())

	if (!IsValid(cent) and rpg.GetAimedCent) then
		cent = rpg.GetAimedCent(LocalPlayer())
	end

	if (!rpg.IsCentEntity(cent)) then
		return
	end

	if (IsFirstTimePredicted and !IsFirstTimePredicted()) then
		return
	end

	net.Start("ixSf2eCentControllerToggleFlight")
		net.WriteUInt(cent:EntIndex(), 16)
	net.SendToServer()
end

local function possessKeyBlocked()
	return gui.IsConsoleVisible() or IsValid(vgui.GetKeyboardFocus())
end

hook.Add("PlayerButtonDown", "ixSf2ePossessCentKeys", function(ply, button)
	if (ply != LocalPlayer() or !IsFirstTimePredicted()) then
		return
	end

	if (!rpg.IsPossessingCent(ply) or possessKeyBlocked()) then
		return
	end

	if (button == KEY_F) then
		rpg.RequestToggleCentFlight()
	end
end)

-- Leave possession = noclip key (usually V). Blocks the engine toggle so we don't race Observer.
hook.Add("PlayerBindPress", "ixSf2ePossessNoclipLeave", function(ply, bind, pressed)
	if (!pressed or ply != LocalPlayer()) then
		return
	end

	if (!rpg.IsPossessingCent(ply) or possessKeyBlocked()) then
		return
	end

	if (bind == "noclip" or string.find(bind, "noclip", 1, true)) then
		rpg.RequestUnpossessCent()
		return true
	end
end)

--- Aim entity while possessing (from CENT eyes along local view / mouse).
function rpg.GetPossessAimEntity(opts)
	local ply = LocalPlayer()
	local cent = rpg.GetPossessedCent(ply)

	if (!IsValid(cent)) then
		local tr = ply:GetEyeTrace()

		return tr.Entity, tr
	end

	opts = opts or {}
	local ang = ply:EyeAngles()

	-- Strike / engage with screen clicker: aim where the mouse points from CENT eyes.
	if (opts.useMouse != false and vgui.CursorVisible()) then
		local mx, my = gui.MousePos()

		if (mx and my) then
			ang = gui.ScreenToVector(mx, my):Angle()
		end
	end

	local tr = rpg.GetCentAimTrace(cent, ang)
	local ent = tr.Entity

	if (ent == cent or ent == ply) then
		ent = nil
	end

	if (IsValid(ent) and rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
		ent = nil
	end

	-- Soft cone when the hard trace only hits world / self (common for unarmed FP).
	if (!IsValid(ent) and rpg.FindEngageAimTarget) then
		local soft = select(1, rpg.FindEngageAimTarget(ply, opts))

		if (IsValid(soft) and soft != cent and soft != ply
			and !(rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(soft))) then
			ent = soft
		end
	end

	return ent, tr
end

-- Predict CENT motion locally at Helix walk/run so CalcView isn't waiting on lag.
hook.Add("Think", "ixSf2ePossessCentPredict", function()
	local ply = LocalPlayer()

	if (!IsValid(ply) or !rpg.IsPossessingCent(ply) or !rpg.TickPossessedCent) then
		return
	end

	local cent = rpg.GetPossessedCent(ply)
	local remaining

	if (IsValid(cent) and istable(rpg._combatState) and istable(rpg._combatState.combatants)) then
		local idx = cent:EntIndex()
		local row = rpg._combatState.combatants[idx] or rpg._combatState.combatants[tostring(idx)]
		remaining = row and tonumber(row.speedRemaining) or nil
	end

	ply.ixSf2ePredictSpeedRemaining = remaining
	rpg.TickPossessedCent(ply, FrameTime(), {predict = true})
end)

-- Snap local view to the CENT's look once when possession starts (auto-possess / tool).
hook.Add("Think", "ixSf2ePossessCentSnapLook", function()
	local ply = LocalPlayer()

	if (!IsValid(ply)) then
		return
	end

	local idx = ply:GetNWInt("ixSf2ePossessCent", 0)

	if (idx == (ply._ixSf2ePossessLookIdx or 0)) then
		return
	end

	ply._ixSf2ePossessLookIdx = idx

	if (idx <= 0) then
		return
	end

	local cent = Entity(idx)

	if (!IsValid(cent) or !(rpg.IsCentEntity and rpg.IsCentEntity(cent))) then
		return
	end

	local look = (rpg.GetCentLookAngles and rpg.GetCentLookAngles(cent))
		or Angle(0, cent:GetAngles().y, 0)

	ply:SetEyeAngles(look)
	ply.ixSf2ePossessAng = look
end)

hook.Add("CalcView", "ixSf2ePossessCentView", function(ply, origin, angles, fov)
	if (!IsValid(ply) or ply != LocalPlayer()) then
		return
	end

	local cent = rpg.GetPossessedCent(ply)

	if (!IsValid(cent)) then
		return
	end

	local eye = rpg.GetCentEyePos(cent)

	return {
		origin = eye,
		angles = angles,
		fov = fov,
		drawviewer = false
	}
end)

-- Become the CENT: never draw the staff body (local or other clients).
hook.Add("ShouldDrawLocalPlayer", "ixSf2ePossessHideBody", function(ply)
	if (rpg.IsPossessingCent(ply) or (IsValid(ply) and ply:GetNWBool("ixSf2ePossessHidden", false))) then
		return false
	end
end)

hook.Add("PrePlayerDraw", "ixSf2ePossessHideBody", function(ply)
	if (rpg.IsPossessingCent(ply) or (IsValid(ply) and ply:GetNWBool("ixSf2ePossessHidden", false))) then
		return true
	end
end)

-- Helix entity tooltip uses a short hull from ShootPos; while possessing that always
-- lands on your own CENT and sticks the nameplate / Start Combat tip forever.
hook.Add("ShouldPopulateEntityInfo", "ixSf2ePossessNoSelfTooltip", function(ent)
	local ply = LocalPlayer()
	local cent = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)

	if (IsValid(cent) and ent == cent) then
		return false
	end
end)

hook.Add("Think", "ixSf2ePossessClearSelfTooltip", function()
	local ply = LocalPlayer()
	local cent = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)
	local panel = ix.gui and ix.gui.entityInfo

	if (!IsValid(cent) or !IsValid(panel)) then
		return
	end

	if (panel.GetEntity and panel:GetEntity() == cent) or panel.entity == cent then
		panel:Remove()
	end
end)

hook.Add("HUDPaint", "ixSf2ePossessHint", function()
	-- Combat HUD already covers controls; tips only clutter under the initiative rail.
	if (LocalPlayer():GetNWBool("ixSf2eInCombat", false)) then
		return
	end

	local cent = rpg.GetPossessedCent(LocalPlayer())

	if (!IsValid(cent)) then
		return
	end

	local name = cent.GetCentName and cent:GetCentName() or "CENT"
	local free = LocalPlayer():GetNWBool("ixCentMoverIgnoreBudget", false)
	local canFly = rpg.CentCanFly and rpg.CentCanFly(cent)
	local flying = rpg.IsCentFlightMode and rpg.IsCentFlightMode(cent)
	local raised = rpg.IsCentWepRaised and rpg.IsCentWepRaised(cent)
	local y = 72

	draw.SimpleText("YOU ARE: " .. name, "DermaDefaultBold", ScrW() * 0.5, y, Color(220, 190, 120), TEXT_ALIGN_CENTER)
	draw.SimpleText(
		string.format(
			"WASD move  |  hold R to %s  |  V leave  |  budget %s%s",
			raised and "lower" or "raise",
			free and "FREE" or "COMBAT",
			canFly and (flying and "  |  F flight ON" or "  |  F flight OFF") or ""
		),
		"DermaDefault", ScrW() * 0.5, y + 18, Color(180, 180, 180), TEXT_ALIGN_CENTER)
	draw.SimpleText("Say /me /it /w /y /scream speak as this CENT",
		"DermaDefault", ScrW() * 0.5, y + 36, Color(160, 160, 160), TEXT_ALIGN_CENTER)

	if (raised) then
		draw.SimpleText("Raised: left click a player/CENT to start combat as this unit",
			"DermaDefault", ScrW() * 0.5, y + 54, Color(200, 160, 80), TEXT_ALIGN_CENTER)
	end
end)
