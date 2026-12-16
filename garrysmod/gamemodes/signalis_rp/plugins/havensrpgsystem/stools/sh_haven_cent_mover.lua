TOOL.Tab = "Main"
TOOL.Category = "Haven's Tools"
TOOL.Name = "#tool.haven_cent_mover.name"
TOOL.Command = "gmod_tool haven_cent_mover"
TOOL.ConfigName = "haven_cent_mover"
TOOL.AddToMenu = false

TOOL.ClientConVar = {}

TOOL.Information = {
	{name = "left"},
	{name = "right"},
	{name = "reload"}
}

local function isAdmin(ply)
	return IsValid(ply) and ply:IsAdmin()
end

local function isCent(ent)
	return IsValid(ent) and ent:GetClass() == "ix_haven_cent"
end

-- CreateMove sees the real attack buttons. Tool Think's KeyDown drops them after one frame.
local mouseHeld = {left = false, right = false}

if (CLIENT) then
	hook.Add("CreateMove", "ixSf2eCentMoverMouse", function(cmd)
		mouseHeld.left = cmd:KeyDown(IN_ATTACK)
		mouseHeld.right = cmd:KeyDown(IN_ATTACK2)
	end)
end

local function buttonHeld(owner, mouseFlag, mouseEnum, inKey)
	if (mouseFlag) then
		return true
	end

	if (input.IsMouseDown(mouseEnum)) then
		return true
	end

	return IsValid(owner) and owner:KeyDown(inKey)
end

function TOOL:ClearGesture()
	self.LmbPending = nil
	self.LmbCentIndex = nil
	self.LmbTip = nil
	self.LmbOnBody = nil
	self.LmbUnpossess = nil
	self._lmbReleaseAt = nil
	self._lmbMissed = nil
	self.DragOrigin = nil
	self.DragTip = nil
	self.DragYaw = nil
	self.DragCentIndex = nil
	self._rmbReleaseAt = nil
	self._rmbMissed = nil
end

--- The click that selects this tool is still held. Do not treat it as possess or rotate.
function TOOL:Deploy()
	if (CLIENT) then
		self:ClearGesture()
		self._armAfterRelease = true
	end

	return true
end

function TOOL:Holster()
	if (CLIENT) then
		self:ClearGesture()
		self._armAfterRelease = true
	end

	return true
end

function TOOL:GetPossessedOrAimed(trace)
	local havenRpg = ix.haven and ix.haven.rpg
	local owner = self:GetOwner()

	if (havenRpg and havenRpg.GetPossessedCent) then
		local possessed = havenRpg.GetPossessedCent(owner)

		if (IsValid(possessed)) then
			return possessed
		end
	end

	if (trace and isCent(trace.Entity)) then
		return trace.Entity
	end
end

--- Aim trace. Toolgun's built-in trace only hits the physics hull, so both buttons use this.
function TOOL:AimTrace(owner)
	owner = IsValid(owner) and owner or self:GetOwner()
	local havenRpg = ix.haven and ix.haven.rpg

	if (!IsValid(owner)) then
		return nil
	end

	if (havenRpg and havenRpg.IsPossessingCent and havenRpg.IsPossessingCent(owner) and havenRpg.GetControllerEyeTrace) then
		return havenRpg.GetControllerEyeTrace(owner)
	end

	if (havenRpg and havenRpg.TraceViewForCent) then
		return havenRpg.TraceViewForCent(owner)
	end

	return util.TraceLine({
		start = owner:EyePos(),
		endpos = owner:EyePos() + owner:EyeAngles():Forward() * 32768,
		filter = owner,
		mask = MASK_SHOT
	})
end

function TOOL:GetLmbTrace()
	return self:AimTrace(self:GetOwner())
end

--- World/floor under the crosshair, ignoring the CENT so a drag doesn't stick to the hull.
function TOOL:GroundTrace(owner, ignoreEnt)
	if (!IsValid(owner)) then
		return nil
	end

	return util.TraceLine({
		start = owner:EyePos(),
		endpos = owner:EyePos() + owner:EyeAngles():Forward() * 32768,
		filter = function(ent)
			-- Return true to hit. Skip the staff body and the CENT so the line lands on the floor.
			if (ent == owner or ent == ignoreEnt) then
				return false
			end

			return true
		end,
		mask = MASK_SOLID
	})
end

function TOOL:BeginLmb(owner)
	if (self._armAfterRelease) then
		return false
	end

	if (self.LmbPending) then
		return true
	end

	local havenRpg = ix.haven and ix.haven.rpg

	if (!havenRpg or !havenRpg.RequestPossessCent) then
		return false
	end

	local trace = self:AimTrace(owner)

	if (isCent(trace and trace.Entity)) then
		self.LmbPending = true
		self.LmbCentIndex = trace.Entity:EntIndex()
		self.LmbTip = trace.HitPos
		self.LmbUnpossess = false
		return true
	end

	if (havenRpg.IsPossessingCent and havenRpg.IsPossessingCent(owner)) then
		self.LmbPending = true
		self.LmbCentIndex = 0
		self.LmbTip = trace and trace.HitPos or nil
		self.LmbUnpossess = true
		return true
	end

	return false
end

function TOOL:BeginRmb(owner)
	if (self._armAfterRelease) then
		return false
	end

	if (self.DragOrigin) then
		return true
	end

	local havenRpg = ix.haven and ix.haven.rpg
	local trace = self:AimTrace(owner)
	local cent = self:GetPossessedOrAimed(trace)

	if (!IsValid(cent) and havenRpg and havenRpg.GetPossessedCent) then
		cent = havenRpg.GetPossessedCent(owner)
	end

	if (!IsValid(cent)) then
		return false
	end

	-- Rotate in place. The crosshair only sets facing; it must not pick a new spot.
	local origin = cent:GetPos()

	self.DragOrigin = origin
	self.DragYaw = cent:GetAngles().y
	self.DragTip = origin
	self.DragCentIndex = cent:EntIndex()

	return true
end

function TOOL:LeftClick(trace)
	if (!trace) then
		return false
	end

	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	if (CLIENT and IsFirstTimePredicted()) then
		self:BeginLmb(owner)
	end

	return true
end

function TOOL:FinishLmbGesture()
	local owner = self:GetOwner()
	local havenRpg = ix.haven and ix.haven.rpg

	if (!IsValid(owner) or !havenRpg) then
		self.LmbPending = nil
		self.LmbCentIndex = nil
		self.LmbTip = nil
		self.LmbUnpossess = nil
		return
	end

	local tr = self:GetLmbTrace() or {}
	local tip = tr.HitPos or self.LmbTip
	local aimed = tr.Entity
	local cent = Entity(self.LmbCentIndex or 0)
	local unpossessOnly = self.LmbUnpossess == true

	self.LmbPending = nil
	self.LmbCentIndex = nil
	self.LmbTip = nil
	self.LmbUnpossess = nil

	if (!IsFirstTimePredicted()) then
		return
	end

	if (unpossessOnly) then
		if (havenRpg.IsPossessingCent and havenRpg.IsPossessingCent(owner) and havenRpg.RequestUnpossessCent) then
			havenRpg.RequestUnpossessCent()
		end

		return
	end

	if (!isCent(cent)) then
		return
	end

	-- Released while still aiming at that CENT → possess (or re-possess).
	if (isCent(aimed) and aimed == cent) then
		if (havenRpg.RequestPossessCent) then
			havenRpg.RequestPossessCent(cent)
		end

		return
	end

	-- Released looking elsewhere → teleport to crosshair (keep current facing).
	if (!tip) then
		notification.AddLegacy("Nothing to teleport onto.", NOTIFY_ERROR, 2)
		return
	end

	local dest = tip
	local flying = havenRpg.IsCentFlightMode and havenRpg.IsCentFlightMode(cent)

	if (!flying) then
		if (havenRpg.SnapCentGroundPos) then
			dest = havenRpg.SnapCentGroundPos(dest, cent, 0)
		end
	end

	net.Start("ixSf2eCentControllerPlace")
		net.WriteUInt(cent:EntIndex(), 16)
		net.WriteVector(dest)
		net.WriteFloat(cent:GetAngles().y)
	net.SendToServer()
end

function TOOL:RightClick(trace)
	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	if (CLIENT and IsFirstTimePredicted()) then
		self:BeginRmb(owner)
	end

	return true
end

function TOOL:Reload(trace)
	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	if (CLIENT) then
		if (!IsFirstTimePredicted()) then
			return true
		end

		local havenRpg = ix.haven and ix.haven.rpg

		if (havenRpg and havenRpg.IsPossessingCent and havenRpg.IsPossessingCent(owner) and havenRpg.RequestUnpossessCent) then
			havenRpg.RequestUnpossessCent()
		else
			-- Guard against tool Reload sending the toggle twice in one keypress.
			local now = CurTime()

			if ((self._nextBudgetNet or 0) > now) then
				return true
			end

			self._nextBudgetNet = now + 0.25
			net.Start("ixSf2eCentControllerToggleBudget")
			net.SendToServer()
		end
	end

	return true
end

function TOOL:Think()
	if (!CLIENT) then
		return
	end

	local owner = self:GetOwner()

	if (!IsValid(owner) or owner != LocalPlayer()) then
		return
	end

	-- KeyDown(IN_ATTACK) drops inside tool Think after the click frame, which erased the line.
	-- Hold until the real button has been up for a couple of frames.
	local leftDown = buttonHeld(owner, mouseHeld.left, MOUSE_LEFT, IN_ATTACK)
	local rightDown = buttonHeld(owner, mouseHeld.right, MOUSE_RIGHT, IN_ATTACK2)

	if (self._armAfterRelease) then
		if (!leftDown and !rightDown) then
			self._armAfterRelease = nil
		end

		return
	end

	-- Right-click is rotate only. A stuck attack button must not start a teleport on the same hold.
	if (rightDown and self.LmbPending and !self.LmbUnpossess) then
		self.LmbPending = nil
		self.LmbCentIndex = nil
		self.LmbTip = nil
		self.LmbOnBody = nil
		self.LmbUnpossess = nil
		self._lmbReleaseAt = nil
		self._lmbMissed = nil
	end

	-- Keep trying for the whole hold. The first toolgun trace often misses the posed mesh.
	if (leftDown and !rightDown and !self.LmbPending) then
		if (!self:BeginLmb(owner)) then
			self._lmbMissed = true
		else
			self._lmbMissed = nil
		end
	elseif (!leftDown) then
		if (self._lmbMissed) then
			notification.AddLegacy("Left-click a CENT to possess or teleport it.", NOTIFY_ERROR, 2)
		end

		self._lmbMissed = nil
	end

	if (self.LmbPending) then
		if (leftDown) then
			self._lmbReleaseAt = nil
			local cent = Entity(self.LmbCentIndex or 0)
			local tr = self:GroundTrace(owner, cent)

			if (tr and tr.HitPos) then
				self.LmbTip = tr.HitPos
			end

			local aim = self:AimTrace(owner)
			self.LmbOnBody = isCent(aim and aim.Entity) and aim.Entity == cent
		elseif (IsFirstTimePredicted() and (FrameNumber() - (self._lmbReleaseAt or FrameNumber())) >= 2) then
			self._lmbReleaseAt = nil
			self:FinishLmbGesture()
		else
			self._lmbReleaseAt = self._lmbReleaseAt or FrameNumber()
		end
	end

	if (rightDown and !self.DragOrigin) then
		if (!self:BeginRmb(owner)) then
			self._rmbMissed = true
		else
			self._rmbMissed = nil
		end
	elseif (!rightDown) then
		if (self._rmbMissed) then
			notification.AddLegacy("Aim at a CENT to place and face it.", NOTIFY_ERROR, 2)
		end

		self._rmbMissed = nil
	end

	if (self.DragOrigin) then
		if (rightDown) then
			self._rmbReleaseAt = nil
			local cent = Entity(self.DragCentIndex or 0)
			local havenRpg = ix.haven and ix.haven.rpg
			local tr

			if (isCent(cent)) then
				self.DragOrigin = cent:GetPos()
			end

			if (havenRpg and havenRpg.GetControllerEyeTrace and havenRpg.IsPossessingCent and havenRpg.IsPossessingCent(owner)) then
				tr = havenRpg.GetControllerEyeTrace(owner)
			else
				tr = self:GroundTrace(owner, cent)
			end

			local tip = (tr and tr.HitPos) or self.DragOrigin
			self.DragTip = tip

			if (tip:DistToSqr(self.DragOrigin) > 36) then
				local dir = tip - self.DragOrigin
				dir.z = 0

				if (dir:LengthSqr() > 1) then
					self.DragYaw = dir:Angle().y
				end
			end
		elseif (IsFirstTimePredicted() and (FrameNumber() - (self._rmbReleaseAt or FrameNumber())) >= 2) then
			self._rmbReleaseAt = nil
			local cent = Entity(self.DragCentIndex or 0)

			if (isCent(cent)) then
				net.Start("ixSf2eCentControllerPlace")
					net.WriteUInt(cent:EntIndex(), 16)
					net.WriteVector(cent:GetPos())
					net.WriteFloat(self.DragYaw or cent:GetAngles().y)
				net.SendToServer()
			end

			self.DragOrigin = nil
			self.DragTip = nil
			self.DragYaw = nil
			self.DragCentIndex = nil
		else
			self._rmbReleaseAt = self._rmbReleaseAt or FrameNumber()
		end
	end
end

function TOOL:DrawHUD()
	local havenRpg = ix.haven and ix.haven.rpg
	local owner = LocalPlayer()
	local cent = havenRpg and havenRpg.GetPossessedCent and havenRpg.GetPossessedCent(owner)
	local free = owner:GetNWBool("ixCentMoverIgnoreBudget", false)

	if (IsValid(cent)) then
		return
	end

	local y = ScrH() - 120

	draw.SimpleText("CENT Controller", "DermaDefaultBold", ScrW() * 0.5, y, color_white, TEXT_ALIGN_CENTER)
	draw.SimpleText(
		string.format("LMB possess / teleport  |  RMB rotate  |  R exit or toggle budget (%s)", free and "FREE" or "COMBAT"),
		"DermaDefault", ScrW() * 0.5, y + 18, Color(200, 200, 200), TEXT_ALIGN_CENTER)

	if (self.LmbPending and self.LmbTip) then
		local cent = Entity(self.LmbCentIndex or 0)
		local tip = self.LmbTip:ToScreen()
		local label = self.LmbOnBody and "Possess" or "Teleport"

		surface.SetDrawColor(200, 160, 80, 230)
		draw.SimpleText("●", "DermaDefaultBold", tip.x, tip.y, Color(200, 160, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(label, "DermaDefault", tip.x, tip.y - 14, Color(200, 160, 80), TEXT_ALIGN_CENTER)

		if (isCent(cent)) then
			local origin = cent:GetPos():ToScreen()

			if (origin.visible != false and tip.visible != false) then
				surface.DrawLine(origin.x, origin.y, tip.x, tip.y)
			end
		end
	end

	if (self.DragOrigin) then
		local origin = self.DragOrigin:ToScreen()
		local yaw = self.DragYaw or 0
		local tipWorld = self.DragOrigin + Angle(0, yaw, 0):Forward() * 64
		local tip = tipWorld:ToScreen()

		surface.SetDrawColor(88, 132, 118, 230)
		surface.DrawLine(origin.x, origin.y, tip.x, tip.y)
		draw.SimpleText("●", "DermaDefaultBold", origin.x, origin.y, Color(88, 132, 118), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(string.format("Facing %d°", math.floor(yaw)), "DermaDefault", tip.x, tip.y - 14, Color(88, 132, 118), TEXT_ALIGN_CENTER)
	end
end

if (CLIENT) then
	language.Add("tool.haven_cent_mover.name", "CENT Controller")
	language.Add("tool.haven_cent_mover.desc", "Possess CENTs and control them in combat from their perspective.")
	language.Add("tool.haven_cent_mover.left", "Release on CENT to possess; release elsewhere to teleport it there")
	language.Add("tool.haven_cent_mover.right", "Hold and aim to rotate the CENT in place")
	language.Add("tool.haven_cent_mover.reload", "Exit possession, or toggle combat Speed budget when not possessing")

	function TOOL.BuildCPanel(panel)
		panel:Help("CENT Controller")
		panel:Help("Left-click a CENT, then release on it to possess. Drag and release looking elsewhere to teleport it to your crosshair (keeps facing).")
		panel:Help("While possessing: WASD moves, look yaw turns the body, look pitch aims. LMB empty space exits possession.")
		panel:Help("Set Flying Speed in the CENT creator. While possessing, press F (or the button below) to toggle flight mode — Space/Duck for up/down, RMB place keeps air height.")
		panel:Help("In combat, use the normal action bar on the CENT's turn (Strike, Stride, etc.).")
		panel:Help("Right-click rotates the aimed CENT in place. Reload exits possession (or toggles free-move vs Speed budget when not possessing).")

		local flight = panel:Button("Toggle Flight Mode (possessed / aimed CENT)")
		flight.DoClick = function()
			local havenRpg = ix.haven and ix.haven.rpg

			if (havenRpg and havenRpg.RequestToggleCentFlight) then
				havenRpg.RequestToggleCentFlight()
			end
		end
	end
end
