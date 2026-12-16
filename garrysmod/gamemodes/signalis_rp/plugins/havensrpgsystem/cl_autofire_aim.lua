if (!CLIENT) then return end

-- Combat aim / movement previews (client):
-- Auto-Fire & Area Fire / Throw cones-bursts, Strike target confirm, Stride/Step rings.

local rpg = ix.haven.rpg
local C = (ix.haven.sf2eUI and ix.haven.sf2eUI.colors) or {}

local aiming = false
local aimMode = "auto" -- "auto" | "assault" | "area" | "gm"
local onConfirm
local onCancel
local highlighted = {}
local aimClickerWasOn = false
local aimArmedAt = 0
local coneDrawnFrame = -1
-- GM / freeform aim overrides weapon-based cone params.
local freeformAim = nil -- {shape="burst"|"cone", rangeFeet, burstFeet, coneDeg, includeDowned}

local CONE_COLOR = Color(210, 150, 40, 48)
local CONE_RING = Color(255, 200, 90, 160)
local CONE_EDGE = Color(255, 210, 100, 230)
local CONE_WALL = Color(255, 180, 70, 70)
local CONE_TICK = Color(255, 230, 150, 200)
local HIGHLIGHT = Color(255, 120, 60, 220) -- other / unmarked
local HIGHLIGHT_ALLY = Color(90, 190, 110, 230)
local HIGHLIGHT_HOSTILE = Color(230, 48, 52, 230)
local MELEE_RING = Color(220, 48, 52, 210)
local WALL_HEIGHT = 42

local function clearAim()
	aiming = false
	rpg._sf2eAutoFireAiming = false
	rpg._sf2eConeAiming = false
	rpg._sf2eGmAoeAiming = false
	aimMode = "auto"
	freeformAim = nil
	onConfirm = nil
	onCancel = nil
	highlighted = {}
	aimArmedAt = 0

	if (!aimClickerWasOn) then
		gui.EnableScreenClicker(false)
	end

	aimClickerWasOn = false
end

local function getActorEntity()
	if (rpg.GetPossessedCent) then
		local cent = rpg.GetPossessedCent(LocalPlayer())

		if (IsValid(cent)) then
			return cent
		end
	end

	return LocalPlayer()
end

local function getAimTrace()
	local actor = getActorEntity()

	if (rpg.IsPossessingCent and rpg.IsPossessingCent(LocalPlayer()) and rpg.GetCentAimTrace and IsValid(actor)) then
		return rpg.GetCentAimTrace(actor, LocalPlayer():EyeAngles())
	end

	-- Cursor up: aim where the mouse points so Alt/C aiming matches the cone.
	if (vgui.CursorVisible()) then
		return util.TraceLine({
			start = LocalPlayer():EyePos(),
			endpos = LocalPlayer():EyePos() + gui.ScreenToVector(gui.MousePos()) * 32768,
			filter = LocalPlayer()
		})
	end

	return LocalPlayer():GetEyeTrace()
end

local function getWeaponItem()
	local actor = getActorEntity()

	if (IsValid(actor) and !actor:IsPlayer() and rpg.GetCentWeaponItem) then
		return rpg.GetCentWeaponItem(actor)
	end

	if (rpg.GetEquippedWeaponItem) then
		return rpg.GetEquippedWeaponItem(LocalPlayer())
	end

	return nil
end

local function isBurstAim()
	if (istable(freeformAim)) then
		return freeformAim.shape != "cone"
	end

	if (aimMode != "area") then
		return false
	end

	local weaponItem = getWeaponItem()

	return rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem)
end

local function getConeParams()
	if (istable(freeformAim)) then
		local rangeFeet = math.max(5, math.floor(tonumber(freeformAim.rangeFeet) or 30))
		local burstFeet = math.max(0, math.floor(tonumber(freeformAim.burstFeet) or 10))
		local coneDeg = math.max(15, math.floor(tonumber(freeformAim.coneDeg) or 90))

		if (freeformAim.shape != "cone") then
			coneDeg = 360
			burstFeet = math.max(5, burstFeet)
		else
			burstFeet = 0
		end

		local units = rpg.FeetToUnits and rpg.FeetToUnits(rangeFeet) or (rangeFeet * (rpg.UNITS_PER_FOOT or 12))
		local burstUnits = rpg.FeetToUnits and rpg.FeetToUnits(burstFeet) or (burstFeet * (rpg.UNITS_PER_FOOT or 12))

		return units, coneDeg, rangeFeet, burstFeet, burstUnits
	end

	local weaponItem = getWeaponItem()
	local mode = aimMode or "auto"
	local rangeFeet, coneDeg = 30, 90

	if (rpg.combat and rpg.combat.GetFireConeParams) then
		rangeFeet, coneDeg = rpg.combat.GetFireConeParams(weaponItem, mode)
	elseif (mode == "assault" or mode == "spray") then
		rangeFeet, coneDeg = 10, 90
	elseif (mode == "auto" or mode == "automatic") then
		rangeFeet, coneDeg = 15, 90
	else
		rangeFeet, coneDeg = 30, 90
	end

	local burstFeet = 0

	if (mode == "area" and rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem)) then
		burstFeet = rpg.GetWeaponBurstRadiusFeet and rpg.GetWeaponBurstRadiusFeet(weaponItem) or 5
		coneDeg = 360
	end

	local units = rpg.FeetToUnits and rpg.FeetToUnits(rangeFeet) or (rangeFeet * (rpg.UNITS_PER_FOOT or 12))
	local burstUnits = rpg.FeetToUnits and rpg.FeetToUnits(burstFeet) or (burstFeet * (rpg.UNITS_PER_FOOT or 12))

	return units, coneDeg, rangeFeet, burstFeet, burstUnits
end

local function clampAimToThrowRange(origin, aimPos, rangeUnits)
	local delta = Vector(aimPos.x - origin.x, aimPos.y - origin.y, 0)
	local dist = delta:Length()

	if (dist <= rangeUnits or dist < 1) then
		return Vector(aimPos.x, aimPos.y, origin.z)
	end

	delta:Normalize()

	return Vector(origin.x + delta.x * rangeUnits, origin.y + delta.y * rangeUnits, origin.z)
end

local function flattenHorizontal(vec)
	local flat = Vector(vec.x, vec.y, 0)

	if (flat:LengthSqr() < 0.0001) then
		return Vector(1, 0, 0)
	end

	flat:Normalize()

	return flat
end

local function getOriginAndForward()
	local actor = getActorEntity()
	-- Floor origin: SF2E cones sit on the battle map, not at chest height.
	local origin = IsValid(actor) and actor:GetPos() or LocalPlayer():GetPos()
	origin = Vector(origin.x, origin.y, origin.z + 2)

	local tr = getAimTrace()
	local aimPos = tr.HitPos or (origin + LocalPlayer():GetAimVector() * 64)
	local forward = flattenHorizontal(aimPos - origin)

	local aimDelta = aimPos - origin

	if ((aimDelta.x * aimDelta.x + aimDelta.y * aimDelta.y) < 1) then
		local look = vgui.CursorVisible() and gui.ScreenToVector(gui.MousePos()) or LocalPlayer():GetAimVector()
		forward = flattenHorizontal(look)
	end

	return origin, forward, aimPos, tr
end

local function collectHighlighted()
	local list = {}
	local state = rpg._combatState
	local actor = getActorEntity()

	if (!istable(state) or !istable(state.combatants) or !IsValid(actor)) then
		return list
	end

	local origin, forward, aimPos = getOriginAndForward()
	local rangeUnits, coneDeg, _, _, burstUnits = getConeParams()
	local actorIdx = actor:EntIndex()
	local burst = isBurstAim()
	local center = burst and clampAimToThrowRange(origin, aimPos, rangeUnits) or nil
	local myRow = state.combatants[actorIdx]

	local includeDowned = istable(freeformAim) and freeformAim.includeDowned == true
	local gmFreeform = istable(freeformAim)

	for _, row in pairs(state.combatants) do
		if (!istable(row) or row.left == true or row.observer == true) then
			continue
		end

		if (row.downed == true and !includeDowned) then
			continue
		end

		local idx = tonumber(row.entIndex) or row.entIndex
		local ent = Entity(idx)

		if (!IsValid(ent)) then
			continue
		end

		-- Helix noclip / GM observer / possessing staff body.
		if (!gmFreeform and rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
			continue
		end

		-- Cone Auto-Fire skips self; grenade / burst includes the thrower if they stand in the blast.
		if (!burst and !gmFreeform and idx == actorIdx) then
			continue
		end

		if (burst) then
			local pos = ent:WorldSpaceCenter()
			local dx, dy = pos.x - center.x, pos.y - center.y

			if ((dx * dx + dy * dy) <= (burstUnits * burstUnits)) then
				list[#list + 1] = ent
			end
		elseif (rpg.combat.IsPointInCone(origin, forward, ent:WorldSpaceCenter(), rangeUnits, coneDeg)) then
			list[#list + 1] = ent
		end
	end

	list._viewerCombatant = myRow

	return list
end

local function haloColorForEnt(ent, viewerRow)
	local state = rpg._combatState
	local row = istable(state) and istable(state.combatants) and state.combatants[ent:EntIndex()]

	if (!istable(row) or !istable(viewerRow) or !rpg.GetCombatantRelation) then
		return HIGHLIGHT
	end

	local relation = rpg.GetCombatantRelation(viewerRow, row, state)

	if (relation == "ally") then
		return HIGHLIGHT_ALLY
	end

	if (relation == "hostile") then
		return HIGHLIGHT_HOSTILE
	end

	return HIGHLIGHT
end

local function yawDir(forwardFlat, deg)
	local ang = forwardFlat:Angle()

	ang:RotateAroundAxis(vector_up, deg)

	return ang:Forward()
end

local function floorPoint(origin, dir, dist)
	return Vector(origin.x + dir.x * dist, origin.y + dir.y * dist, origin.z)
end

local function drawArcLine(origin, forwardFlat, radius, halfDeg, segments, color)
	local prev

	for i = 0, segments do
		local deg = -halfDeg + (i / segments) * (halfDeg * 2)
		local p = floorPoint(origin, yawDir(forwardFlat, deg), radius)

		if (prev) then
			render.DrawLine(prev, p, color, false)
		end

		prev = p
	end
end

local function drawVerticalWall(a, b, height, color)
	local aTop = Vector(a.x, a.y, a.z + height)
	local bTop = Vector(b.x, b.y, b.z + height)

	render.SetColorMaterial()
	mesh.Begin(MATERIAL_QUADS, 1)
		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(a)
		mesh.AdvanceVertex()
		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(b)
		mesh.AdvanceVertex()
		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(bTop)
		mesh.AdvanceVertex()
		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(aTop)
		mesh.AdvanceVertex()
	mesh.End()

	render.DrawLine(a, aTop, CONE_EDGE, false)
	render.DrawLine(b, bTop, CONE_EDGE, false)
	render.DrawLine(aTop, bTop, ColorAlpha(CONE_EDGE, 180), false)
end

--- SF2E cone: 90° quarter-circle on the ground. Range is the radius.
local function drawCone(origin, forward, rangeUnits, coneDeg, rangeFeet)
	if (!isvector(origin) or !isvector(forward) or rangeUnits <= 0) then
		return
	end

	local forwardFlat = flattenHorizontal(forward)
	local half = (tonumber(coneDeg) or 90) * 0.5
	local segments = math.max(16, math.floor((tonumber(coneDeg) or 90) / 3))
	local tip = Vector(origin.x, origin.y, origin.z)

	render.SetColorMaterial()
	mesh.Begin(MATERIAL_TRIANGLES, segments)

	for i = 0, segments - 1 do
		local a0 = -half + (i / segments) * (half * 2)
		local a1 = -half + ((i + 1) / segments) * (half * 2)
		local p0 = floorPoint(tip, yawDir(forwardFlat, a0), rangeUnits)
		local p1 = floorPoint(tip, yawDir(forwardFlat, a1), rangeUnits)

		mesh.Color(CONE_COLOR.r, CONE_COLOR.g, CONE_COLOR.b, CONE_COLOR.a)
		mesh.Position(tip)
		mesh.AdvanceVertex()
		mesh.Color(CONE_COLOR.r, CONE_COLOR.g, CONE_COLOR.b, CONE_COLOR.a)
		mesh.Position(p0)
		mesh.AdvanceVertex()
		mesh.Color(CONE_COLOR.r, CONE_COLOR.g, CONE_COLOR.b, CONE_COLOR.a)
		mesh.Position(p1)
		mesh.AdvanceVertex()
	end

	mesh.End()

	-- Depth rings every 10 ft (and the outer radius).
	local stepFeet = 10
	local feet = tonumber(rangeFeet) or math.max(5, math.floor(rangeUnits / (rpg.UNITS_PER_FOOT or 12)))

	for ringFeet = stepFeet, feet, stepFeet do
		local radius = (rpg.FeetToUnits and rpg.FeetToUnits(ringFeet)) or (ringFeet * (rpg.UNITS_PER_FOOT or 12))
		local isOuter = ringFeet >= feet
		drawArcLine(tip, forwardFlat, radius, half, segments, isOuter and CONE_EDGE or CONE_RING)
	end

	if (feet % stepFeet != 0) then
		drawArcLine(tip, forwardFlat, rangeUnits, half, segments, CONE_EDGE)
	end

	local leftDir = yawDir(forwardFlat, -half)
	local rightDir = yawDir(forwardFlat, half)
	local leftEnd = floorPoint(tip, leftDir, rangeUnits)
	local rightEnd = floorPoint(tip, rightDir, rangeUnits)
	local midEnd = floorPoint(tip, forwardFlat, rangeUnits)

	render.DrawLine(tip, leftEnd, CONE_EDGE, false)
	render.DrawLine(tip, rightEnd, CONE_EDGE, false)
	render.DrawLine(tip, midEnd, ColorAlpha(CONE_EDGE, 170), false)

	-- Center-line ticks so the far edge reads in perspective.
	local tickLen = 10

	for ringFeet = stepFeet, feet, stepFeet do
		local radius = (rpg.FeetToUnits and rpg.FeetToUnits(ringFeet)) or (ringFeet * (rpg.UNITS_PER_FOOT or 12))
		local along = floorPoint(tip, forwardFlat, radius)
		local side = Vector(-forwardFlat.y, forwardFlat.x, 0)

		render.DrawLine(along - side * tickLen, along + side * tickLen, CONE_TICK, false)
	end

	-- Vertical rim + side walls: makes the far radius obvious without HUD text in world.
	local wallSeg = math.max(8, math.floor(segments * 0.5))

	for i = 0, wallSeg - 1 do
		local a0 = -half + (i / wallSeg) * (half * 2)
		local a1 = -half + ((i + 1) / wallSeg) * (half * 2)
		drawVerticalWall(
			floorPoint(tip, yawDir(forwardFlat, a0), rangeUnits),
			floorPoint(tip, yawDir(forwardFlat, a1), rangeUnits),
			WALL_HEIGHT,
			CONE_WALL
		)
	end

	drawVerticalWall(tip, leftEnd, WALL_HEIGHT, ColorAlpha(CONE_WALL, 50))
	drawVerticalWall(tip, rightEnd, WALL_HEIGHT, ColorAlpha(CONE_WALL, 50))

	-- Corner posts at tip and far corners.
	local postH = WALL_HEIGHT + 12

	render.DrawLine(tip, Vector(tip.x, tip.y, tip.z + postH), CONE_EDGE, false)
	render.DrawLine(leftEnd, Vector(leftEnd.x, leftEnd.y, leftEnd.z + postH), CONE_EDGE, false)
	render.DrawLine(rightEnd, Vector(rightEnd.x, rightEnd.y, rightEnd.z + postH), CONE_EDGE, false)
	render.DrawLine(midEnd, Vector(midEnd.x, midEnd.y, midEnd.z + postH + 8), CONE_TICK, false)

	-- Far-end chevron on the look axis.
	local chevron = 18
	local back = midEnd - forwardFlat * chevron
	local side = Vector(-forwardFlat.y, forwardFlat.x, 0)

	render.DrawLine(midEnd, back + side * chevron, CONE_TICK, false)
	render.DrawLine(midEnd, back - side * chevron, CONE_TICK, false)
end

local function drawBurstPreview(origin, center, throwUnits, burstUnits)
	-- Max throw / placement range around the thrower.
	drawArcLine(origin, Vector(1, 0, 0), throwUnits, 180, 48, ColorAlpha(CONE_RING, 110))

	-- Impact burst disk.
	render.SetColorMaterial()
	local segments = 28
	mesh.Begin(MATERIAL_TRIANGLES, segments)

	for i = 0, segments - 1 do
		local a0 = (i / segments) * 360
		local a1 = ((i + 1) / segments) * 360
		local p0 = floorPoint(center, yawDir(Vector(1, 0, 0), a0), burstUnits)
		local p1 = floorPoint(center, yawDir(Vector(1, 0, 0), a1), burstUnits)

		mesh.Color(CONE_COLOR.r, CONE_COLOR.g, CONE_COLOR.b, CONE_COLOR.a)
		mesh.Position(center)
		mesh.AdvanceVertex()
		mesh.Color(CONE_COLOR.r, CONE_COLOR.g, CONE_COLOR.b, CONE_COLOR.a)
		mesh.Position(p0)
		mesh.AdvanceVertex()
		mesh.Color(CONE_COLOR.r, CONE_COLOR.g, CONE_COLOR.b, CONE_COLOR.a)
		mesh.Position(p1)
		mesh.AdvanceVertex()
	end

	mesh.End()

	drawArcLine(center, Vector(1, 0, 0), burstUnits, 180, segments, CONE_EDGE)

	local wallSeg = 16

	for i = 0, wallSeg - 1 do
		local a0 = (i / wallSeg) * 360
		local a1 = ((i + 1) / wallSeg) * 360
		drawVerticalWall(
			floorPoint(center, yawDir(Vector(1, 0, 0), a0), burstUnits),
			floorPoint(center, yawDir(Vector(1, 0, 0), a1), burstUnits),
			WALL_HEIGHT,
			CONE_WALL
		)
	end

	render.DrawLine(origin, center, ColorAlpha(CONE_EDGE, 160), false)
	render.DrawLine(center, Vector(center.x, center.y, center.z + WALL_HEIGHT + 10), CONE_TICK, false)
end

local function paintConeWorld()
	if (!aiming) then
		return
	end

	local frame = FrameNumber()

	if (coneDrawnFrame == frame) then
		return
	end

	coneDrawnFrame = frame

	local origin, forward, aimPos = getOriginAndForward()
	local rangeUnits, coneDeg, rangeFeet, burstFeet, burstUnits = getConeParams()

	cam.Start3D(EyePos(), EyeAngles())
		render.SetBlend(1)
		render.SuppressEngineLighting(true)

		if (isBurstAim()) then
			local center = clampAimToThrowRange(origin, aimPos, rangeUnits)
			drawBurstPreview(origin, center, rangeUnits, burstUnits)
		else
			drawCone(origin, forward, rangeUnits, coneDeg, rangeFeet)
		end

		render.SuppressEngineLighting(false)
	cam.End3D()
end

local function clickHitsCombatWidget()
	local panel = vgui.GetHoveredPanel()

	while (IsValid(panel)) do
		-- Full-screen Alt/world clicker panels are not widgets.
		local wide = panel:GetWide()
		local tall = panel:GetTall()
		local isFullscreen = wide >= ScrW() - 2 and tall >= ScrH() - 2

		if (!isFullscreen) then
			if (panel.sf2eGlyph or panel.sf2eLabel) then
				return true
			end

			local className = panel.ClassName or (panel.GetClassName and panel:GetClassName()) or ""

			if (className == "DButton" or className == "DMenuOption" or className == "DComboBox") then
				return true
			end

			if (isfunction(panel.DoClick) and className != "DPanel" and className != "EditablePanel") then
				return true
			end
		end

		panel = panel:GetParent()
	end

	return false
end

local function confirmAim()
	if (!aiming or CurTime() < aimArmedAt) then
		return
	end

	if (vgui.CursorVisible() and clickHitsCombatWidget()) then
		return
	end

	local origin, _, aimPos, tr = getOriginAndForward()
	local rangeUnits = getConeParams()

	if (isBurstAim()) then
		aimPos = clampAimToThrowRange(origin, aimPos, rangeUnits)
	end

	local targetIndex = 0
	local hitList = {}

	for _, ent in ipairs(highlighted) do
		if (IsValid(ent)) then
			hitList[#hitList + 1] = ent
		end
	end

	if (IsValid(tr.Entity)) then
		targetIndex = tr.Entity:EntIndex()
	elseif (#hitList > 0) then
		targetIndex = hitList[1]:EntIndex()
	end

	local confirm = onConfirm

	clearAim()

	if (isfunction(confirm)) then
		confirm(targetIndex, aimPos, hitList)
	end
end

local function cancelAim()
	if (!aiming or CurTime() < aimArmedAt) then
		return
	end

	if (vgui.CursorVisible() and clickHitsCombatWidget()) then
		return
	end

	rpg.CancelAutoFireAim()
end

local function canStartMode(mode)
	local weaponItem = getWeaponItem()

	if (mode == "area") then
		local ok = (rpg.IsAreaOnlyWeapon and rpg.IsAreaOnlyWeapon(weaponItem))
			or (rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem))
			or (rpg.IsThrownGrenade and rpg.IsThrownGrenade(weaponItem))
			or (rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem))
			or (rpg.WeaponHasTrait and weaponItem and (
				rpg.WeaponHasTrait(weaponItem, "area") or rpg.WeaponHasTrait(weaponItem, "blast")
			))

		if (!ok) then
			LocalPlayer():ChatPrint("Your weapon does not support Area Fire.")
			return false
		end

		return true
	end

	if (mode == "assault" or mode == "spray") then
		if (!(rpg.IsAssaultWeapon and rpg.IsAssaultWeapon(weaponItem))) then
			LocalPlayer():ChatPrint("Your weapon does not have the assault trait.")
			return false
		end

		return true
	end

	if (!(rpg.IsAutomaticWeapon and rpg.IsAutomaticWeapon(weaponItem))) then
		LocalPlayer():ChatPrint("Your weapon does not have the automatic trait.")
		return false
	end

	return true
end

--- Begin cone / burst aiming. opts.mode = "auto" | "assault" | "area". onConfirm(targetIndex, aimPos).
function rpg.BeginConeAim(opts)
	opts = opts or {}

	local mode = "auto"

	if (opts.mode == "area") then
		mode = "area"
	elseif (opts.mode == "assault" or opts.mode == "spray") then
		mode = "assault"
	end

	if (!canStartMode(mode)) then
		return false
	end

	clearAim()
	aiming = true
	aimMode = mode
	freeformAim = nil
	rpg._sf2eAutoFireAiming = true
	rpg._sf2eConeAiming = true
	onConfirm = opts.onConfirm
	onCancel = opts.onCancel
	-- Ignore the mouse release/press that opened this from the action button.
	aimArmedAt = CurTime() + 0.18
	aimClickerWasOn = vgui.CursorVisible() == true

	if (!aimClickerWasOn) then
		gui.EnableScreenClicker(true)
	end

	return true
end

--- GM freeform area aim (no weapon required). shape = "burst" | "cone".
--- onConfirm(targetIndex, aimPos, highlightedEnts).
function rpg.BeginFreeformAreaAim(opts)
	opts = opts or {}

	clearAim()
	aiming = true
	aimMode = "gm"
	freeformAim = {
		shape = (opts.shape == "cone") and "cone" or "burst",
		rangeFeet = math.max(5, math.floor(tonumber(opts.rangeFeet) or 30)),
		burstFeet = math.max(5, math.floor(tonumber(opts.burstFeet) or 10)),
		coneDeg = math.max(15, math.floor(tonumber(opts.coneDeg) or 90)),
		includeDowned = opts.includeDowned != false
	}
	rpg._sf2eAutoFireAiming = true
	rpg._sf2eConeAiming = true
	rpg._sf2eGmAoeAiming = true
	onConfirm = opts.onConfirm
	onCancel = opts.onCancel
	aimArmedAt = CurTime() + 0.18
	aimClickerWasOn = vgui.CursorVisible() == true

	if (!aimClickerWasOn) then
		gui.EnableScreenClicker(true)
	end

	return true
end

--- Back-compat alias.
function rpg.BeginAutoFireAim(opts)
	opts = opts or {}
	opts.mode = "auto"

	return rpg.BeginConeAim(opts)
end

function rpg.CancelAutoFireAim()
	if (!aiming) then
		return
	end

	local cancel = onCancel

	clearAim()

	if (isfunction(cancel)) then
		cancel()
	end
end

function rpg.IsAutoFireAiming()
	return aiming == true
end

function rpg.IsConeAiming()
	return aiming == true
end

hook.Add("Think", "ixSf2eAutoFireAim", function()
	if (!aiming) then
		return
	end

	highlighted = collectHighlighted()
end)

-- Cursor visible (Alt, C, or our clicker): game mouse polls never see the click.
hook.Add("GUIMousePressed", "ixSf2eAutoFireAim", function(mouseCode)
	if (!aiming) then
		return
	end

	if (mouseCode == MOUSE_RIGHT) then
		cancelAim()
		return
	end

	if (mouseCode == MOUSE_LEFT) then
		confirmAim()
	end
end)

-- No cursor: still allow +attack / +attack2.
hook.Add("PlayerBindPress", "ixSf2eAutoFireAim", function(ply, bind, pressed)
	if (!aiming or ply != LocalPlayer() or !pressed) then
		return
	end

	bind = string.lower(tostring(bind or ""))

	if (string.find(bind, "attack2", 1, true)) then
		cancelAim()
		return true
	end

	if (string.find(bind, "attack", 1, true)) then
		confirmAim()
		return true
	end
end)

-- After all screenspace PP (pixelation, grain, etc.), before the action HUD.
-- Do not use PostDrawHUD — that paints over the action bar.
hook.Add("PreDrawHUD", "ixSf2eAutoFireAim", paintConeWorld)

hook.Add("PreDrawHalos", "ixSf2eAutoFireAim", function()
	if (!aiming or #highlighted <= 0) then
		return
	end

	local viewer = highlighted._viewerCombatant
		or (rpg._combatState and rpg._combatState.combatants and rpg._combatState.combatants[getActorEntity():EntIndex()])
	local byColor = {}

	for _, ent in ipairs(highlighted) do
		if (IsValid(ent)) then
			local col = haloColorForEnt(ent, viewer)
			local key = tostring(col.r) .. "," .. tostring(col.g) .. "," .. tostring(col.b)
			byColor[key] = byColor[key] or {color = col, ents = {}}
			byColor[key].ents[#byColor[key].ents + 1] = ent
		end
	end

	for _, bucket in pairs(byColor) do
		if (#bucket.ents > 0) then
			halo.Add(bucket.ents, bucket.color, 2, 2, 2, true, true)
		end
	end
end)

hook.Add("HUDPaint", "ixSf2eAutoFireAim", function()
	if (!aiming) then
		return
	end

	local _, coneDeg, rangeFeet, burstFeet = getConeParams()
	local count = #highlighted
	local y = ScrH() * 0.18
	local weaponItem = getWeaponItem()
	local title = "AUTO-FIRE"
	local detail

	if (aimMode == "gm") then
		title = "AOE EFFECT"
		if (isBurstAim()) then
			detail = string.format("%d ft place · %d ft burst · %d in blast", rangeFeet, burstFeet or 5, count)
		else
			detail = string.format("%d ft · %d° cone · %d in blast", rangeFeet, math.floor(coneDeg or 90), count)
		end
	elseif (aimMode == "area") then
		if (isBurstAim()) then
			title = (rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem)) and "THROW" or "AREA FIRE"
			detail = string.format("%d ft throw · %d ft burst · %d in blast", rangeFeet, burstFeet or 5, count)
		else
			title = "AREA FIRE"
			detail = string.format("%d ft · %d° quarter-circle · %d in blast", rangeFeet, math.floor(coneDeg or 90), count)
		end
	elseif (aimMode == "assault" or aimMode == "spray") then
		title = "SPRAY"
		detail = string.format("%d ft · %d° quarter-circle · %d in blast · DC−2", rangeFeet, math.floor(coneDeg or 90), count)
	else
		detail = string.format("%d ft · %d° quarter-circle · %d in blast", rangeFeet, math.floor(coneDeg or 90), count)
	end

	draw.SimpleText(title, "ixSf2eTitle", ScrW() * 0.5, y,
		C.gold or Color(220, 180, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(detail, "ixSf2eBody",
		ScrW() * 0.5, y + 28, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("Left click confirm · Right click cancel", "ixSf2eSmall",
		ScrW() * 0.5, y + 48, C.textDim or Color(180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("StartCommand", "ixSf2eAutoFireAim", function(ply, cmd)
	if (!aiming or ply != LocalPlayer()) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)

hook.Add("OnContextMenuOpen", "ixSf2eAutoFireAim", function()
	if (aiming) then
		rpg.CancelAutoFireAim()
	end
end)

-- ---------------------------------------------------------------------------
-- Strike aim (merged): click the action, then left click a target / right cancel.
-- ---------------------------------------------------------------------------

local strikeAiming = false
local strikeOnConfirm
local strikeOnCancel
local strikeAimPrompt = nil
local strikeClickerWasOn = false
local strikeArmedAt = 0
local strikeHovered
local STRIKE_HIGHLIGHT = Color(220, 180, 80, 230)
local STRIKE_HIGHLIGHT_ALLY = Color(90, 190, 110, 230)
local STRIKE_HIGHLIGHT_HOSTILE = Color(230, 48, 52, 230)

local function clearStrikeAim()
	strikeAiming = false
	rpg._sf2eStrikeAiming = false
	strikeOnConfirm = nil
	strikeOnCancel = nil
	strikeAimPrompt = nil
	strikeHovered = nil
	strikeArmedAt = 0

	if (!strikeClickerWasOn) then
		gui.EnableScreenClicker(false)
	end

	strikeClickerWasOn = false
end

local function strikeTargetAllowed(ent)
	if (!IsValid(ent)) then
		return false
	end

	if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
		return false
	end

	if (rpg.CanCombatTarget) then
		return rpg.CanCombatTarget(ent)
	end

	return true
end

local function getStrikeAimTrace()
	local ply = LocalPlayer()
	local useMouse = vgui.CursorVisible() == true
	local tr, ent

	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply) and rpg.GetPossessAimEntity) then
		ent, tr = rpg.GetPossessAimEntity({useMouse = true})

		if (IsValid(ent) and ent == rpg.GetPossessedCent(ply)) then
			ent = nil
		end
	else
		if (useMouse) then
			tr = util.TraceLine({
				start = ply:EyePos(),
				endpos = ply:EyePos() + gui.ScreenToVector(gui.MousePos()) * 32768,
				filter = ply
			})
		else
			tr = ply:GetEyeTrace()
		end

		ent = tr and tr.Entity
	end

	if (!strikeTargetAllowed(ent)) then
		ent = nil
	end

	-- PAC3 / no-collision models: pick combatants via standing hull + screen soft aim.
	if (!IsValid(ent) and rpg.FindCombatStrikeTarget) then
		ent, tr = rpg.FindCombatStrikeTarget(ply, {useMouse = useMouse, screenPixels = 140})

		if (!strikeTargetAllowed(ent)) then
			ent = nil
		end
	end

	return tr or {}, ent
end

local function confirmStrikeAim()
	if (!strikeAiming or CurTime() < strikeArmedAt) then
		return
	end

	if (vgui.CursorVisible() and clickHitsCombatWidget()) then
		return
	end

	local _, ent = getStrikeAimTrace()

	if (!IsValid(ent)) then
		LocalPlayer():ChatPrint("Aim at a target first.")
		return
	end

	local confirm = strikeOnConfirm

	clearStrikeAim()

	if (isfunction(confirm)) then
		confirm(ent:EntIndex())
	end
end

local function cancelStrikeAim()
	if (!strikeAiming or CurTime() < strikeArmedAt) then
		return
	end

	if (vgui.CursorVisible() and clickHitsCombatWidget()) then
		return
	end

	local cancel = strikeOnCancel

	clearStrikeAim()

	if (isfunction(cancel)) then
		cancel()
	end
end

function rpg.BeginStrikeAim(opts)
	opts = opts or {}

	clearStrikeAim()
	strikeAiming = true
	rpg._sf2eStrikeAiming = true
	strikeOnConfirm = opts.onConfirm
	strikeOnCancel = opts.onCancel
	strikeAimPrompt = isstring(opts.prompt) and opts.prompt or nil
	strikeArmedAt = CurTime() + 0.18
	strikeClickerWasOn = vgui.CursorVisible() == true

	if (!strikeClickerWasOn) then
		gui.EnableScreenClicker(true)
	end

	return true
end

function rpg.CancelStrikeAim()
	if (!strikeAiming) then
		return
	end

	cancelStrikeAim()
end

function rpg.IsStrikeAiming()
	return strikeAiming == true
end

--- Ent indices currently under Strike / Auto-Fire / GM AOE aim (for initiative card highlight).
function rpg.GetCombatAimHighlightIndices()
	local set = {}

	if (strikeAiming and IsValid(strikeHovered)) then
		set[strikeHovered:EntIndex()] = true
	end

	if (aiming) then
		for _, ent in ipairs(highlighted) do
			if (IsValid(ent)) then
				set[ent:EntIndex()] = true
			end
		end
	end

	return set
end

hook.Add("Think", "ixSf2eStrikeAim", function()
	if (!strikeAiming) then
		return
	end

	local _, ent = getStrikeAimTrace()
	strikeHovered = IsValid(ent) and ent or nil
end)

hook.Add("GUIMousePressed", "ixSf2eStrikeAim", function(mouseCode)
	if (!strikeAiming) then
		return
	end

	if (mouseCode == MOUSE_RIGHT) then
		cancelStrikeAim()
		return
	end

	if (mouseCode == MOUSE_LEFT) then
		confirmStrikeAim()
	end
end)

hook.Add("PlayerBindPress", "ixSf2eStrikeAim", function(ply, bind, pressed)
	if (!strikeAiming or ply != LocalPlayer() or !pressed) then
		return
	end

	bind = string.lower(tostring(bind or ""))

	if (string.find(bind, "attack2", 1, true)) then
		cancelStrikeAim()
		return true
	end

	if (string.find(bind, "attack", 1, true)) then
		confirmStrikeAim()
		return true
	end
end)

hook.Add("PreDrawHalos", "ixSf2eStrikeAim", function()
	if (!strikeAiming or !IsValid(strikeHovered)) then
		return
	end

	local state = rpg._combatState
	local actor = getActorEntity()
	local viewer = istable(state) and istable(state.combatants) and state.combatants[actor:EntIndex()]
	local targetRow = istable(state) and istable(state.combatants) and state.combatants[strikeHovered:EntIndex()]
	local color = STRIKE_HIGHLIGHT

	if (istable(viewer) and istable(targetRow) and rpg.GetCombatantRelation) then
		local relation = rpg.GetCombatantRelation(viewer, targetRow, state)

		if (relation == "ally") then
			color = STRIKE_HIGHLIGHT_ALLY
		elseif (relation == "hostile") then
			color = STRIKE_HIGHLIGHT_HOSTILE
		end
	end

	halo.Add({strikeHovered}, color, 2, 2, 2, true, true)
end)

hook.Add("HUDPaint", "ixSf2eStrikeAim", function()
	if (!strikeAiming) then
		return
	end

	local y = ScrH() * 0.18
	local name = IsValid(strikeHovered) and (strikeHovered:IsPlayer() and strikeHovered:Name() or strikeHovered:GetClass()) or "—"

	draw.SimpleText(strikeAimPrompt and "AIM" or "STRIKE", "ixSf2eTitle", ScrW() * 0.5, y,
		C.gold or Color(220, 180, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("Target: " .. tostring(name), "ixSf2eBody",
		ScrW() * 0.5, y + 28, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(strikeAimPrompt or "Left click confirm · Right click cancel", "ixSf2eSmall",
		ScrW() * 0.5, y + 48, C.textDim or Color(180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("StartCommand", "ixSf2eStrikeAim", function(ply, cmd)
	if (!strikeAiming or ply != LocalPlayer()) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)

hook.Add("OnContextMenuOpen", "ixSf2eStrikeAim", function()
	if (strikeAiming) then
		rpg.CancelStrikeAim()
	end
end)

-- ---------------------------------------------------------------------------
-- Stride / Step preview (merged): range rings, footprints, LMB/RMB confirm.
-- ---------------------------------------------------------------------------

local movePath = {}
local moveLastFoot
local moveDrawnFrame = -1
local moveArmedAt = 0
local moveWasPreviewing = false

local MOVE_RING = Color(90, 170, 220, 140)
local MOVE_RING_OUTER = Color(120, 200, 240, 210)
local MOVE_FOOT = Color(200, 210, 220, 180)
local MOVE_FILL = Color(70, 140, 190, 28)

local function moveActorEntity()
	if (rpg.GetPossessedCent) then
		local cent = rpg.GetPossessedCent(LocalPlayer())

		if (IsValid(cent)) then
			return cent
		end
	end

	return LocalPlayer()
end

local function moveLocalCombatant()
	local state = rpg._combatState

	if (!istable(state) or !istable(state.combatants)) then
		return nil, state
	end

	local actor = moveActorEntity()
	local idx = IsValid(actor) and actor:EntIndex() or LocalPlayer():EntIndex()

	return state.combatants[idx] or state.combatants[tostring(idx)], state
end

local function movePreviewActive(row)
	return istable(row) and row.movePreview == true
end

local function moveFeetToUnits(feet)
	return rpg.FeetToUnits and rpg.FeetToUnits(feet) or ((feet or 0) * (rpg.UNITS_PER_FOOT or 12))
end

local function drawMoveArc(origin, radius, segments, color)
	local prev
	local forward = Vector(1, 0, 0)

	for i = 0, segments do
		local deg = -180 + (i / segments) * 360
		local p = floorPoint(origin, yawDir(forward, deg), radius)

		if (prev) then
			render.DrawLine(prev, p, color, false)
		end

		prev = p
	end
end

local function drawMoveFootprint(pos, yaw)
	local ang = Angle(0, yaw, 0)
	local forward = ang:Forward()
	local right = ang:Right()
	local tip = pos + forward * 8
	local leftHeel = pos - forward * 6 - right * 5
	local rightHeel = pos - forward * 6 + right * 5

	render.DrawLine(tip, leftHeel, MOVE_FOOT, false)
	render.DrawLine(tip, rightHeel, MOVE_FOOT, false)
	render.DrawLine(leftHeel, rightHeel, MOVE_FOOT, false)
end

local function resetMovePath(startPos)
	movePath = {}
	moveLastFoot = nil

	if (isvector(startPos)) then
		movePath[1] = Vector(startPos)
		moveLastFoot = Vector(startPos)
	end
end

local function appendMovePath(pos)
	if (!isvector(pos)) then
		return
	end

	if (!moveLastFoot) then
		movePath[#movePath + 1] = Vector(pos)
		moveLastFoot = Vector(pos)
		return
	end

	if (moveLastFoot:DistToSqr(pos) < (18 * 18)) then
		return
	end

	movePath[#movePath + 1] = Vector(pos)
	moveLastFoot = Vector(pos)

	if (#movePath > 256) then
		table.remove(movePath, 1)
	end
end

local MELEE_FILL = Color(220, 48, 52, 36)
local MELEE_FILL_OTHER = Color(220, 48, 52, 28)
local MELEE_RING_OTHER = Color(220, 48, 52, 170)
local meleeDrawnFrame = -1

local function weaponClassLooksMelee(class)
	class = string.lower(tostring(class or ""))

	if (class == "" or class == "ix_hands" or class == "weapon_fists" or class == "weapon_crowbar") then
		return true
	end

	return string.find(class, "baton", 1, true)
		or string.find(class, "melee", 1, true)
		or string.find(class, "knife", 1, true)
		or string.find(class, "sword", 1, true)
		or string.find(class, "stunprod", 1, true)
		or string.find(class, "stunstick", 1, true)
end

--- Reach for an entity's current melee/unarmed weapon (fists = 5 ft). Nil if ranged / none.
local function entityMeleeReachFeet(actor)
	if (!IsValid(actor)) then
		return nil
	end

	local weaponItem
	local wep = actor:IsPlayer() and actor:GetActiveWeapon() or nil

	if (actor:IsPlayer() and rpg.GetEquippedWeaponItem) then
		weaponItem = rpg.GetEquippedWeaponItem(actor, wep)
	elseif (rpg.IsCentEntity and rpg.IsCentEntity(actor) and rpg.GetCentWeaponItem) then
		weaponItem = rpg.GetCentWeaponItem(actor)
	end

	-- SWEP link fallback when inventory resolve misses the baton / melee item.
	if (!weaponItem and IsValid(wep) and istable(wep.ixItem) and wep.ixItem.sfCombat != false) then
		weaponItem = wep.ixItem
	end

	if (weaponItem and rpg.ResolveItemSfSource) then
		weaponItem = rpg.ResolveItemSfSource(weaponItem)
	end

	if (weaponItem and rpg.ResolveWeaponCombatItem) then
		weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
	end

	local mode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem) or nil
	local cat = string.lower(tostring((weaponItem and weaponItem.weaponCategory) or ""))
	local class = IsValid(wep) and string.lower(tostring(wep:GetClass() or "")) or ""
	local isMelee = mode == "melee"
		or mode == "unarmed"
		or mode == "improvised"
		or (weaponItem and weaponItem.sfMelee == true)
		or cat == "melee"
		or weaponClassLooksMelee(class)

	-- No item + unknown SWEP: do not assume fists (other players' guns often lack ixItem).
	if (!weaponItem and IsValid(wep) and !weaponClassLooksMelee(class)) then
		return nil
	end

	-- Empty hands count as unarmed reach.
	if (!weaponItem and !IsValid(wep)) then
		isMelee = true
		mode = "unarmed"
	elseif (!mode and isMelee) then
		mode = "melee"
	elseif (!mode) then
		mode = "unarmed"
	end

	-- Guns / area weapons: no melee threat circle.
	if (mode == "ranged" or mode == "blocked_area" or !isMelee) then
		return nil
	end

	local reach = 5

	if (rpg.GetWeaponReachFeet) then
		reach = tonumber(rpg.GetWeaponReachFeet(weaponItem)) or reach
	elseif (weaponItem) then
		reach = tonumber(weaponItem.sfReach) or tonumber(weaponItem.sfRange) or reach
	end

	return math.max(5, math.floor(reach))
end

local function drawFilledDisc(origin, radius, segments, color)
	segments = math.max(12, math.floor(tonumber(segments) or 36))
	render.SetColorMaterial()
	mesh.Begin(MATERIAL_TRIANGLES, segments)

	for i = 0, segments - 1 do
		local a0 = (i / segments) * 360
		local a1 = ((i + 1) / segments) * 360
		local p0 = floorPoint(origin, yawDir(Vector(1, 0, 0), a0), radius)
		local p1 = floorPoint(origin, yawDir(Vector(1, 0, 0), a1), radius)

		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(origin)
		mesh.AdvanceVertex()
		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(p0)
		mesh.AdvanceVertex()
		mesh.Color(color.r, color.g, color.b, color.a)
		mesh.Position(p1)
		mesh.AdvanceVertex()
	end

	mesh.End()
end

local function drawMeleeReachRing(origin, radius, fillColor, ringColor)
	drawFilledDisc(origin, radius, 40, fillColor or MELEE_FILL)

	ringColor = ringColor or MELEE_RING

	-- Thick outline so it reads against the blue Stride rings / ground.
	for offset = -2, 2, 2 do
		drawMoveArc(origin, math.max(4, radius + offset), 48, ringColor)
	end
end

--- Always-on: your own melee/fists reach while in combat.
local function paintOwnMeleeReach()
	local ply = LocalPlayer()

	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eInCombat", false)) then
		return
	end

	local row = moveLocalCombatant()

	if (istable(row) and (row.left == true or row.downed == true or row.observer == true)) then
		return
	end

	local actor = moveActorEntity()
	local reach = entityMeleeReachFeet(actor)

	if (!reach) then
		return
	end

	local pos = IsValid(actor) and actor:GetPos() or ply:GetPos()
	local origin = Vector(pos.x, pos.y, pos.z + 3)

	drawMeleeReachRing(origin, moveFeetToUnits(reach), MELEE_FILL, MELEE_RING)
end

--- While Striding/Stepping: show everyone else's melee threat ranges.
local function paintOtherMeleeReaches(myActor)
	local state = rpg._combatState

	if (!istable(state) or !istable(state.combatants)) then
		return
	end

	local myIdx = IsValid(myActor) and myActor:EntIndex() or LocalPlayer():EntIndex()

	for idx, c in pairs(state.combatants) do
		if (!istable(c) or c.left == true or c.downed == true or c.observer == true) then
			continue
		end

		local entIdx = tonumber(c.entIndex) or tonumber(idx) or 0

		if (entIdx <= 0 or entIdx == myIdx) then
			continue
		end

		local ent = Entity(entIdx)

		if (!IsValid(ent)) then
			continue
		end

		local reach = entityMeleeReachFeet(ent)

		if (!reach) then
			continue
		end

		local pos = ent:GetPos()
		local origin = Vector(pos.x, pos.y, pos.z + 3)

		drawMeleeReachRing(origin, moveFeetToUnits(reach), MELEE_FILL_OTHER, MELEE_RING_OTHER)
	end
end

local function paintMovePreview()
	local row = moveLocalCombatant()

	if (!movePreviewActive(row)) then
		return
	end

	local frame = FrameNumber()

	if (moveDrawnFrame == frame) then
		return
	end

	moveDrawnFrame = frame

	local actor = moveActorEntity()
	local startPos = isvector(row.movePreviewStart) and row.movePreviewStart
		or (IsValid(actor) and actor:GetPos() or LocalPlayer():GetPos())
	local origin = Vector(startPos.x, startPos.y, startPos.z + 2)
	local budget = math.max(5, math.floor(tonumber(row.movePreviewBudget) or tonumber(row.speedFeet) or 25))
	local kind = row.movePreviewKind or "stride"
	local radius = moveFeetToUnits(kind == "step" and 5 or budget)

	-- PostDrawTranslucentRenderables already provides a 3D context — no cam.Start3D.
	render.SetBlend(1)
	render.SuppressEngineLighting(true)
	render.SetColorMaterial()

	drawFilledDisc(origin, radius, 36, MOVE_FILL)
	drawMoveArc(origin, radius, 48, MOVE_RING_OUTER)

	if (kind != "step") then
		for feet = 5, budget - 1, 5 do
			drawMoveArc(origin, moveFeetToUnits(feet), 36, MOVE_RING)
		end
	end

	-- Threat ranges of other combatants while you move.
	paintOtherMeleeReaches(actor)

	-- Passthrough-denied creatures: show the 4 ft block bubble so you can see why entry stops.
	local state = rpg._combatState
	local proxFeet = (rpg.combat and rpg.combat.PROXIMITY_BLOCK_FEET) or 4
	local proxUnits = moveFeetToUnits(proxFeet)
	local PROX_FILL = Color(220, 64, 48, 42)
	local PROX_RING = Color(230, 90, 70, 200)
	local actorIdx = IsValid(actor) and actor:EntIndex() or 0

	if (istable(state) and istable(state.combatants) and kind != "step") then
		for idx, other in pairs(state.combatants) do
			local otherIndex = tonumber(idx) or (istable(other) and tonumber(other.entIndex)) or 0

			if (!istable(other) or otherIndex <= 0 or otherIndex == actorIdx) then
				continue
			end

			if (other.left == true or other.observer == true or other.downed == true) then
				continue
			end

			local otherEnt = Entity(otherIndex)

			if (!IsValid(otherEnt)) then
				continue
			end

			local allows = (rpg.combat and rpg.combat.AllowsPassthrough and rpg.combat.AllowsPassthrough(other, otherEnt))
				or other.allowPassthrough == true
				or (otherEnt:IsPlayer() and otherEnt:GetNWBool("ixSf2eAllowPassthrough", false))

			if (allows) then
				continue
			end

			local oPos = otherEnt:GetPos()
			local oOrigin = Vector(oPos.x, oPos.y, oPos.z + 2)

			drawFilledDisc(oOrigin, proxUnits, 28, PROX_FILL)
			drawMoveArc(oOrigin, proxUnits, 40, PROX_RING)
		end
	end

	if (row.movePreviewLocked and isvector(row.movePreviewLockPos)) then
		local lock = Vector(row.movePreviewLockPos.x, row.movePreviewLockPos.y, row.movePreviewLockPos.z + 2)

		render.DrawLine(lock, Vector(lock.x, lock.y, lock.z + 48), MOVE_RING_OUTER, false)
		drawMoveArc(lock, moveFeetToUnits(math.max(5, tonumber(row.movePreviewSpeedAtLock) or 5)), 24, Color(255, 180, 80, 200))
	end

	local prev

	for i, pos in ipairs(movePath) do
		local p = Vector(pos.x, pos.y, pos.z + 2)

		if (prev) then
			render.DrawLine(prev, p, ColorAlpha(MOVE_FOOT, 120), false)

			local yaw = (p - prev):Angle().y

			if (i % 2 == 0) then
				drawMoveFootprint(p, yaw)
			end
		end

		prev = p
	end

	render.SuppressEngineLighting(false)
end

local function paintMeleeReachWorld()
	local frame = FrameNumber()

	if (meleeDrawnFrame == frame) then
		return
	end

	meleeDrawnFrame = frame

	render.SetBlend(1)
	render.SuppressEngineLighting(true)
	render.SetColorMaterial()

	-- Your reach is always visible in combat (including during Stride).
	paintOwnMeleeReach()

	render.SuppressEngineLighting(false)
end

local function sendMoveConfirm()
	net.Start("ixSf2eCombatMoveConfirm")
	net.SendToServer()
	movePath = {}
	moveLastFoot = nil
end

local function sendMoveCancel()
	local row = moveLocalCombatant()

	net.Start("ixSf2eCombatMoveCancel")
	net.SendToServer()

	if (movePreviewActive(row) and row.movePreviewLocked and isvector(row.movePreviewLockPos)) then
		local lock = row.movePreviewLockPos
		local trimmed = {}

		for _, pos in ipairs(movePath) do
			trimmed[#trimmed + 1] = pos

			if (pos:DistToSqr(lock) < (24 * 24)) then
				break
			end
		end

		movePath = trimmed
		moveLastFoot = movePath[#movePath]
	else
		resetMovePath(row and row.movePreviewStart)
	end
end

hook.Add("Think", "ixSf2eMovePreview", function()
	local row = moveLocalCombatant()
	local active = movePreviewActive(row)

	local actor = moveActorEntity()
	local actorPos = IsValid(actor) and actor:GetPos() or LocalPlayer():GetPos()

	rpg._sf2eMovePreviewing = active == true

	if (active and !moveWasPreviewing) then
		moveArmedAt = CurTime() + 0.2
		resetMovePath(row.movePreviewStart or actorPos)
	elseif (!active and moveWasPreviewing) then
		movePath = {}
		moveLastFoot = nil
	end

	moveWasPreviewing = active

	if (!active) then
		return
	end

	if (row.movePreviewLocked and isvector(row.movePreviewLockPos) and #movePath > 0) then
		local lock = row.movePreviewLockPos
		local found

		for _, pos in ipairs(movePath) do
			if (pos:DistToSqr(lock) < (36 * 36)) then
				found = true
				break
			end
		end

		if (!found) then
			movePath[#movePath + 1] = Vector(lock)
		end
	end

	if (!LocalPlayer():GetNWBool("ixSf2eAooHold", false)) then
		appendMovePath(actorPos)
	end
end)

-- World rings need a real 3D render hook; PreDrawHUD is unreliable for floor geometry.
hook.Add("PostDrawTranslucentRenderables", "ixSf2eMovePreview", function(_, skybox)
	if (skybox) then
		return
	end

	-- Own melee reach always (in combat). Stride preview also paints others' reaches.
	paintMeleeReachWorld()
	paintMovePreview()
end)

hook.Add("HUDPaint", "ixSf2eMovePreview", function()
	local row = moveLocalCombatant()

	if (!movePreviewActive(row)) then
		return
	end

	local y = ScrH() * 0.18
	local kind = (row.movePreviewKind == "step" and "STEP")
		or (row.movePreviewKind == "tumble" and "TUMBLE")
		or "STRIDE"
	local rem = math.floor(tonumber(row.speedRemaining) or 0)
	local hint = row.movePreviewLocked
		and "AoO locked · Left click confirm · Right click return to interrupt"
		or "Left click confirm · Right click cancel (refund action)"

	draw.SimpleText(kind, "ixSf2eTitle", ScrW() * 0.5, y,
		C.gold or Color(220, 180, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(string.format("%d ft remaining", rem), "ixSf2eBody",
		ScrW() * 0.5, y + 28, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(hint, "ixSf2eSmall",
		ScrW() * 0.5, y + 48, C.textDim or Color(180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("GUIMousePressed", "ixSf2eMovePreview", function(mouseCode)
	local row = moveLocalCombatant()

	if (!movePreviewActive(row) or CurTime() < moveArmedAt) then
		return
	end

	if (vgui.CursorVisible() and clickHitsCombatWidget()) then
		return
	end

	if (mouseCode == MOUSE_LEFT) then
		sendMoveConfirm()
	elseif (mouseCode == MOUSE_RIGHT) then
		sendMoveCancel()
	end
end)

hook.Add("PlayerBindPress", "ixSf2eMovePreview", function(ply, bind, pressed)
	local row = moveLocalCombatant()

	if (!movePreviewActive(row) or ply != LocalPlayer() or !pressed or CurTime() < moveArmedAt) then
		return
	end

	-- Cursor up: still confirm unless the click landed on the combat HUD widget.
	if (vgui.CursorVisible() and clickHitsCombatWidget()) then
		return
	end

	bind = string.lower(tostring(bind or ""))

	if (string.find(bind, "attack2", 1, true)) then
		sendMoveCancel()
		return true
	end

	if (string.find(bind, "attack", 1, true)) then
		sendMoveConfirm()
		return true
	end
end)

hook.Add("StartCommand", "ixSf2eMovePreview", function(ply, cmd)
	local row = moveLocalCombatant()

	if (!movePreviewActive(row) or ply != LocalPlayer()) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)

-- ---------------------------------------------------------------------------
-- Place aim: pick a ground destination (Reposition, etc.).
-- ---------------------------------------------------------------------------

local placeAiming = false
local placeOnConfirm
local placeOnCancel
local placeOriginEnt
local placeActorEnt
local placeMaxFeet = 10
local placeReachFeet = 5
local placePrompt = nil
local placeClickerWasOn = false
local placeFreeLook = false
local placeArmedAt = 0
local placeCursorPos = nil
local PLACE_RING = Color(64, 156, 255, 200)
local PLACE_OK = Color(90, 190, 110, 220)
local PLACE_BAD = Color(230, 48, 52, 220)

local function clearPlaceAim()
	placeAiming = false
	rpg._sf2ePlaceAiming = false
	placeOnConfirm = nil
	placeOnCancel = nil
	placeOriginEnt = nil
	placeActorEnt = nil
	placePrompt = nil
	placeCursorPos = nil
	placeArmedAt = 0

	if (!placeFreeLook and !placeClickerWasOn) then
		gui.EnableScreenClicker(false)
	end

	placeClickerWasOn = false
	placeFreeLook = false
end

local function getPlaceTrace()
	local ply = LocalPlayer()

	-- Free-look place: use the player's view, never a forced cursor ray.
	if (placeFreeLook or !vgui.CursorVisible()) then
		return ply:GetEyeTrace()
	end

	return util.TraceLine({
		start = ply:EyePos(),
		endpos = ply:EyePos() + gui.ScreenToVector(gui.MousePos()) * 32768,
		filter = ply
	})
end

local function clampPlacePos(rawPos)
	if (!isvector(rawPos) or !IsValid(placeOriginEnt)) then
		return nil, false
	end

	local origin = placeOriginEnt:GetPos()
	local actor = IsValid(placeActorEnt) and placeActorEnt or LocalPlayer()
	local dest = Vector(rawPos.x, rawPos.y, origin.z)
	local fromTarget = dest - origin
	fromTarget.z = 0
	local maxUnits = (rpg.FeetToUnits and rpg.FeetToUnits(placeMaxFeet)) or (placeMaxFeet * 16)

	if (fromTarget:Length() > maxUnits and fromTarget:Length() > 0) then
		fromTarget:Normalize()
		dest = origin + fromTarget * maxUnits
	end

	local fromActor = dest - actor:GetPos()
	fromActor.z = 0
	local reachUnits = ((rpg.FeetToUnits and rpg.FeetToUnits(placeReachFeet)) or (placeReachFeet * 16)) + 48

	if (fromActor:Length() > reachUnits and fromActor:Length() > 0) then
		fromActor:Normalize()
		dest = actor:GetPos() + fromActor * reachUnits
		dest.z = origin.z
	end

	local ok = (dest - origin):Length2D() <= (maxUnits + 8)
		and (dest - actor:GetPos()):Length2D() <= (reachUnits + 8)

	return dest, ok
end

function rpg.BeginPlaceAim(opts)
	opts = opts or {}

	clearPlaceAim()
	clearStrikeAim()

	placeAiming = true
	rpg._sf2ePlaceAiming = true
	placeOnConfirm = opts.onConfirm
	placeOnCancel = opts.onCancel
	placeOriginEnt = opts.originEnt
	placeActorEnt = opts.actorEnt or getActorEntity()
	placeMaxFeet = math.max(5, math.floor(tonumber(opts.maxFeet) or 10))
	placeReachFeet = math.max(5, math.floor(tonumber(opts.reachFeet) or 5))
	placePrompt = isstring(opts.prompt) and opts.prompt or nil
	placeFreeLook = opts.freeLook == true
	placeArmedAt = CurTime() + 0.18
	placeClickerWasOn = vgui.CursorVisible() == true

	-- Reposition / free-look place keeps full mouse-look; no forced screen clicker.
	if (!placeFreeLook and !placeClickerWasOn) then
		gui.EnableScreenClicker(true)
	end

	return true
end

function rpg.CancelPlaceAim()
	if (!placeAiming) then
		return
	end

	local cancel = placeOnCancel
	clearPlaceAim()

	if (isfunction(cancel)) then
		cancel()
	end
end

local function confirmPlaceAim()
	if (!placeAiming or CurTime() < placeArmedAt) then
		return
	end

	local dest, ok = clampPlacePos(placeCursorPos or (getPlaceTrace().HitPos))

	if (!ok or !isvector(dest)) then
		return
	end

	local confirm = placeOnConfirm
	clearPlaceAim()

	if (isfunction(confirm)) then
		confirm(dest)
	end
end

hook.Add("Think", "ixSf2ePlaceAim", function()
	if (!placeAiming) then
		return
	end

	local tr = getPlaceTrace()
	placeCursorPos = tr and tr.HitPos or nil
end)

hook.Add("GUIMousePressed", "ixSf2ePlaceAim", function(mouseCode)
	if (!placeAiming) then
		return
	end

	if (mouseCode == MOUSE_RIGHT) then
		rpg.CancelPlaceAim()
		return
	end

	if (mouseCode == MOUSE_LEFT) then
		confirmPlaceAim()
	end
end)

hook.Add("PlayerBindPress", "ixSf2ePlaceAim", function(ply, bind, pressed)
	if (!placeAiming or ply != LocalPlayer() or !pressed) then
		return
	end

	bind = string.lower(tostring(bind or ""))

	if (string.find(bind, "attack2", 1, true)) then
		rpg.CancelPlaceAim()
		return true
	end

	if (string.find(bind, "attack", 1, true)) then
		confirmPlaceAim()
		return true
	end
end)

hook.Add("PostDrawTranslucentRenderables", "ixSf2ePlaceAim", function()
	if (!placeAiming or !IsValid(placeOriginEnt)) then
		return
	end

	local origin = placeOriginEnt:GetPos()
	local actor = IsValid(placeActorEnt) and placeActorEnt or LocalPlayer()
	local maxUnits = (rpg.FeetToUnits and rpg.FeetToUnits(placeMaxFeet)) or (placeMaxFeet * 16)
	local reachUnits = (rpg.FeetToUnits and rpg.FeetToUnits(placeReachFeet)) or (placeReachFeet * 16)
	local dest, ok = clampPlacePos(placeCursorPos)

	render.SetColorMaterial()

	local steps = 32

	for i = 0, steps - 1 do
		local a0 = (i / steps) * math.pi * 2
		local a1 = ((i + 1) / steps) * math.pi * 2
		local p0 = origin + Vector(math.cos(a0) * maxUnits, math.sin(a0) * maxUnits, 4)
		local p1 = origin + Vector(math.cos(a1) * maxUnits, math.sin(a1) * maxUnits, 4)
		render.DrawLine(p0, p1, PLACE_RING, true)

		local r0 = actor:GetPos() + Vector(math.cos(a0) * reachUnits, math.sin(a0) * reachUnits, 4)
		local r1 = actor:GetPos() + Vector(math.cos(a1) * reachUnits, math.sin(a1) * reachUnits, 4)
		render.DrawLine(r0, r1, Color(180, 180, 180, 120), true)
	end

	if (isvector(dest)) then
		local col = ok and PLACE_OK or PLACE_BAD
		render.DrawLine(origin + Vector(0, 0, 8), dest + Vector(0, 0, 8), col, true)
		render.DrawWireframeBox(dest, Angle(0, 0, 0), Vector(-12, -12, 0), Vector(12, 12, 8), col, true)
	end
end)

hook.Add("HUDPaint", "ixSf2ePlaceAim", function()
	if (!placeAiming) then
		return
	end

	local y = ScrH() * 0.18

	draw.SimpleText("REPOSITION", "ixSf2eTitle", ScrW() * 0.5, y,
		C.gold or Color(220, 180, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	if (isstring(placePrompt) and placePrompt != "") then
		draw.SimpleText(placePrompt, "ixSf2eBody",
			ScrW() * 0.5, y + 28, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)

hook.Add("StartCommand", "ixSf2ePlaceAim", function(ply, cmd)
	if (!placeAiming or ply != LocalPlayer()) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)

-- Server offers free-look place only after a successful Reposition check.
net.Receive("ixSf2eRepositionPlace", function()
	local targetIdx = net.ReadUInt(16)
	local maxFeet = net.ReadUInt(8)
	local reachFeet = net.ReadUInt(8)
	local target = Entity(targetIdx)

	if (!IsValid(target) or !rpg.BeginPlaceAim) then
		return
	end

	rpg.BeginPlaceAim({
		originEnt = target,
		actorEnt = LocalPlayer(),
		maxFeet = math.max(5, maxFeet),
		reachFeet = math.max(5, reachFeet),
		freeLook = true,
		onConfirm = function(aimPos)
			if (!isvector(aimPos)) then
				return
			end

			net.Start("ixSf2eRepositionPlace")
			net.WriteBool(true)
			net.WriteVector(aimPos)
			net.SendToServer()
		end,
		onCancel = function()
			net.Start("ixSf2eRepositionPlace")
			net.WriteBool(false)
			net.SendToServer()
		end
	})
end)
