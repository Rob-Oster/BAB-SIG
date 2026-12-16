if (CLIENT) then
	local PLUGIN = PLUGIN

	ix.buildmode = ix.buildmode or {}
	ix.buildmode.client = ix.buildmode.client or {}

	local state = ix.buildmode.client

	state.active = false
	state.recipeID = nil
	state.ghost = nil
	state.ghostParts = nil -- extra wireframe parts (turret / yaw) for multi-model builds
	state.ang = Angle(0, 0, 0)
	state.manualOffset = Vector(0, 0, 0)
	state.freeze = ix.buildmode.DEFAULT_FREEZE
	state.objectSnap = ix.buildmode.DEFAULT_OBJECT_SNAP
	state.snapIndex = ix.buildmode.DEFAULT_SNAP_INDEX
	state.savedWeapon = nil

	ix.option.Add("buildmodeAxisArrows", ix.type.bool, false, {
		category = "buildMode",
	})

	-- Direct key polling (ULib blocks RunConsoleCommand("bind", ...)).
	local keyHeld = {}
	local BUILDMODE_BLOCK_KEYS = {
		[KEY_PAD_8] = true,
		[KEY_PAD_2] = true,
		[KEY_PAD_4] = true,
		[KEY_PAD_6] = true,
		[KEY_PAD_7] = true,
		[KEY_PAD_9] = true,
		[KEY_PAD_1] = true,
		[KEY_PAD_3] = true,
		[KEY_PAD_0] = true,
		[KEY_HOME] = true,
		[KEY_PAGEUP] = true,
		[KEY_END] = true,
		[KEY_PAGEDOWN] = true,
		[KEY_INSERT] = true,
		[KEY_UP] = true,
		[KEY_DOWN] = true,
		[KEY_LEFT] = true,
		[KEY_RIGHT] = true,
	}
	local BUILDMODE_BLOCK_BIND_NAMES = {
		["kp_uparrow"] = true,
		["kp_downarrow"] = true,
		["kp_leftarrow"] = true,
		["kp_rightarrow"] = true,
		["kp_home"] = true,
		["kp_pgup"] = true,
		["kp_end"] = true,
		["kp_pgdn"] = true,
		["kp_ins"] = true,
		["home"] = true,
		["pgup"] = true,
		["pgdn"] = true,
		["end"] = true,
		["ins"] = true,
		["insert"] = true,
		["uparrow"] = true,
		["downarrow"] = true,
		["leftarrow"] = true,
		["rightarrow"] = true,
	}

	local function resetKeyHeld()
		keyHeld = {}
	end

	local function isShiftDown()
		return input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
	end

	local function isAltDown()
		return input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)
	end

	local function isCtrlDown()
		return input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
	end

	--- Returns move step in Hammer units when shift is held, or nil for rotation binds.
	function ix.buildmode.GetTranslateStep()
		if (!isShiftDown()) then
			return nil
		end

		if (isShiftDown() and isCtrlDown() and isAltDown()) then
			return 10
		end

		if (isShiftDown() and isAltDown()) then
			return 1
		end

		return 0.1
	end

	local function getSnapDegrees()
		return ix.buildmode.ROTATION_SNAPS[state.snapIndex] or 0
	end

	local function snapAngleComponent(value, snap)
		if (!snap or snap <= 0) then
			return value
		end

		return math.Round(value / snap) * snap
	end

	local function applyRotationSnap(ang)
		local snap = getSnapDegrees()

		if (snap <= 0) then
			return ang
		end

		return Angle(
			snapAngleComponent(ang.p, snap),
			snapAngleComponent(ang.y, snap),
			snapAngleComponent(ang.r, snap)
		)
	end

	local GHOST_COLOR = Color(0, 255, 255, 180)

	local function styleGhostEnt(ent, skin)
		if (!IsValid(ent)) then
			return
		end

		if (skin != nil) then
			ent:SetSkin(skin)
		end

		ent:SetNoDraw(false)
		ent:SetMaterial("models/wireframe")
		ent:DrawShadow(false)
		ent:SetColor(GHOST_COLOR)
		ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
	end

	local function destroyGhostParts()
		if (istable(state.ghostParts)) then
			for _, part in ipairs(state.ghostParts) do
				if (IsValid(part.ent)) then
					part.ent:Remove()
				end
			end
		end

		state.ghostParts = nil
	end

	local function destroyGhost()
		destroyGhostParts()

		if (IsValid(state.ghost)) then
			state.ghost:Remove()
		end

		state.ghost = nil
	end

	local function createGhostPart(model, skin)
		local ent = ClientsideModel(model)

		if (!IsValid(ent)) then
			return nil
		end

		styleGhostEnt(ent, skin)

		return ent
	end

	--- Hull + optional yaw/turret wireframes so facing is obvious for emplacements.
	local function syncGhostParts(hull, recipe)
		local def = ix.emplacement and ix.emplacement.GetDefByRecipe and ix.emplacement.GetDefByRecipe(recipe)

		if (!def or !isstring(def.turretModel) or def.turretModel == "") then
			destroyGhostParts()
			return
		end

		local skin = ix.buildmode.GetBuildSkin(recipe)
		local wantYaw = isstring(def.yawModel) and def.yawModel != ""
		local needRebuild = !istable(state.ghostParts)

		if (!needRebuild) then
			for _, part in ipairs(state.ghostParts) do
				if (!IsValid(part.ent)) then
					needRebuild = true
					break
				end
			end
		end

		if (needRebuild) then
			destroyGhostParts()
			state.ghostParts = {}

			if (wantYaw) then
				local yawEnt = createGhostPart(def.yawModel, skin)

				if (IsValid(yawEnt)) then
					state.ghostParts[#state.ghostParts + 1] = {
						role = "yaw",
						ent = yawEnt,
					}
				end
			end

			local turretEnt = createGhostPart(def.turretModel, skin)

			if (IsValid(turretEnt)) then
				state.ghostParts[#state.ghostParts + 1] = {
					role = "turret",
					ent = turretEnt,
				}
			end
		end

		local hullPos, hullAng = hull:GetPos(), hull:GetAngles()
		local parentPos, parentAng = hullPos, hullAng

		for _, part in ipairs(state.ghostParts) do
			if (!IsValid(part.ent)) then
				continue
			end

			if (part.role == "yaw") then
				local localPos = def.yawPos or vector_origin
				local worldPos, worldAng = LocalToWorld(localPos, angle_zero, hullPos, hullAng)
				part.ent:SetPos(worldPos)
				part.ent:SetAngles(worldAng)
				parentPos, parentAng = worldPos, worldAng
			elseif (part.role == "turret") then
				local localPos = def.turretPos or vector_origin
				local worldPos, worldAng = LocalToWorld(localPos, angle_zero, parentPos, parentAng)
				part.ent:SetPos(worldPos)
				part.ent:SetAngles(worldAng)
			end
		end
	end

	local function ensureGhost(recipe)
		local model = ix.buildmode.GetBuildModel(recipe)

		if (IsValid(state.ghost)) then
			if (state.ghost:GetModel() != model) then
				state.ghost:SetModel(model)
				destroyGhostParts()
			end

			if (state.oreBodygroup != nil and ix.ore and ix.ore.ApplyGhostBodygroup) then
				ix.ore.ApplyGhostBodygroup(state.ghost, state.oreBodygroup)
			end

			return state.ghost
		end

		local ghost = ClientsideModel(model)

		if (!IsValid(ghost)) then
			return nil
		end

		styleGhostEnt(ghost, ix.buildmode.GetBuildSkin(recipe))
		-- ClientsideModel: only the placing player sees this; it never participates in collisions.

		state.ghost = ghost
		destroyGhostParts()

		if (state.oreBodygroup != nil and ix.ore and ix.ore.ApplyGhostBodygroup) then
			ix.ore.ApplyGhostBodygroup(ghost, state.oreBodygroup)
		end

		return ghost
	end

	local function findObjectSnap(ghostPos, ghostAng, recipe)
		if (!state.objectSnap) then
			return nil, nil
		end

		local bestPos, bestAng, bestDist = nil, nil, 48 * 48

		for _, ent in ipairs(ents.FindInSphere(ghostPos, 96)) do
			if (!IsValid(ent) or ent == LocalPlayer()) then
				continue
			end

			local points = ent.ixBuildSnapPoints

			if (!istable(points) and ent.GetClass and ent:GetClass() == "ix_build_site") then
				local rid = ent.GetRecipeID and ent:GetRecipeID() or ""
				local other = ix.buildmode.GetRecipe(rid)
				points = other and ix.buildmode.GetRecipeSnapPoints(other) or nil
			end

			if (!istable(points)) then
				continue
			end

			local entPos = ent:GetPos()
			local entAng = ent:GetAngles()

			for _, point in ipairs(points) do
				local localPos = point.pos or point[1] or Vector()
				local localAng = point.ang or point[2] or Angle()
				local worldPos = LocalToWorld(localPos, Angle(0, 0, 0), entPos, entAng)
				local dist = ghostPos:DistToSqr(worldPos)

				if (dist < bestDist) then
					bestDist = dist
					bestPos = worldPos
					bestAng = entAng + localAng
				end
			end
		end

		return bestPos, bestAng
	end

	--- Offset so the model's OBB face sits on the hit surface (floor, ceiling, or wall).
	local function getSurfaceSitOffset(ghost, ang, hitNormal)
		local mins, maxs = ghost:OBBMins(), ghost:OBBMaxs()
		local corners = {
			Vector(mins.x, mins.y, mins.z),
			Vector(mins.x, mins.y, maxs.z),
			Vector(mins.x, maxs.y, mins.z),
			Vector(mins.x, maxs.y, maxs.z),
			Vector(maxs.x, mins.y, mins.z),
			Vector(maxs.x, mins.y, maxs.z),
			Vector(maxs.x, maxs.y, mins.z),
			Vector(maxs.x, maxs.y, maxs.z),
		}
		local minProj = math.huge

		for i = 1, #corners do
			local corner = Vector(corners[i])
			corner:Rotate(ang)
			minProj = math.min(minProj, corner:Dot(hitNormal))
		end

		return -hitNormal * minProj
	end

	local function updateGhost()
		if (!state.active) then
			return
		end

		local recipe = ix.buildmode.GetRecipe(state.recipeID)

		if (!recipe) then
			ix.buildmode.Exit()
			return
		end

		local ghost = ensureGhost(recipe)

		if (!IsValid(ghost)) then
			return
		end

		local ply = LocalPlayer()
		local tr = util.TraceLine({
			start = ply:EyePos(),
			endpos = ply:EyePos() + ply:GetAimVector() * ix.buildmode.PLACE_DISTANCE,
			filter = {ply, ghost},
			mask = MASK_SOLID,
		})

		local pos = tr.HitPos
		local ang = applyRotationSnap(Angle(state.ang.p, state.ang.y, state.ang.r))
		local hasManualOffset = state.manualOffset:LengthSqr() > 0.0001

		-- Sit the OBB against the hit surface (floor, ceiling, wall) while mostly upright.
		if (!hasManualOffset and tr.Hit and math.abs(state.ang.p) < 0.1 and math.abs(state.ang.r) < 0.1) then
			ang = applyRotationSnap(Angle(0, state.ang.y, 0))
			pos = pos + getSurfaceSitOffset(ghost, ang, tr.HitNormal)
		end

		local snapPos, snapAng = findObjectSnap(pos, ang, recipe)

		if (snapPos) then
			pos = snapPos
			ang = applyRotationSnap(snapAng or ang)
		end

		pos = pos + state.manualOffset

		ghost:SetPos(pos)
		ghost:SetAngles(ang)
		syncGhostParts(ghost, recipe)
		state.placePos = pos
		state.placeAng = ang
	end

	function ix.buildmode.IsActive()
		return state.active == true
	end

	function ix.buildmode.Enter(recipeID)
		local recipe = ix.buildmode.GetRecipe(recipeID)

		if (!recipe) then
			return false
		end

		if (state.active) then
			ix.buildmode.Exit(true)
		end

		local ply = LocalPlayer()
		local wep = ply:GetActiveWeapon()

		state.savedWeapon = IsValid(wep) and wep:GetClass() or nil
		state.active = true
		state.recipeID = recipeID
		state.ang = Angle(0, ply:EyeAngles().y, 0)
		state.manualOffset = Vector(0, 0, 0)
		state.freeze = ix.buildmode.DEFAULT_FREEZE
		state.objectSnap = ix.buildmode.DEFAULT_OBJECT_SNAP
		state.snapIndex = ix.buildmode.DEFAULT_SNAP_INDEX
		state.oreBodygroup = nil

		if (ix.ore and (
			(ix.ore.IsOreRecipe and ix.ore.IsOreRecipe(recipe))
			or (ix.ore.IsOreRecipeID and ix.ore.IsOreRecipeID(recipeID))
			or (istable(recipe.build) and recipe.build.isOre)
		)) then
			state.oreBodygroup = (ix.ore.RollGhostBodygroup and ix.ore.RollGhostBodygroup()) or math.random(0, 2)
		end

		net.Start("ixBuildModeEnter")
			net.WriteString(recipeID)
		net.SendToServer()

		local ghost = ensureGhost(recipe)

		if (IsValid(ghost) and state.oreBodygroup != nil and ix.ore and ix.ore.ApplyGhostBodygroup) then
			ix.ore.ApplyGhostBodygroup(ghost, state.oreBodygroup)
		end

		resetKeyHeld()
		notification.AddLegacy("Build mode active! See on-screen controls (Numpad defaults).", NOTIFY_GENERIC, 5)

		return true
	end

	function ix.buildmode.Exit(silent)
		destroyGhost()
		state.active = false
		state.recipeID = nil
		state.placePos = nil
		state.placeAng = nil
		state.manualOffset = Vector(0, 0, 0)
		resetKeyHeld()

		if (!silent) then
			net.Start("ixBuildModeCancel")
			net.SendToServer()
		end
	end

	function ix.buildmode.Place()
		if (!state.active or !state.placePos or !state.placeAng) then
			return
		end

		net.Start("ixBuildModePlace")
			net.WriteString(state.recipeID or "")
			net.WriteVector(state.placePos)
			net.WriteAngle(state.placeAng)
			net.WriteBool(state.freeze == true)
			net.WriteUInt(math.Clamp(math.floor(tonumber(state.oreBodygroup) or 0), 0, 2), 2)
		net.SendToServer()

		ix.buildmode.Exit(true)
	end

	local function adjustAngle(axis, sign)
		if (!state.active) then
			return
		end

		local snap = getSnapDegrees()
		local step = (snap > 0) and snap or ix.buildmode.ROTATION_STEP_FREE

		if (axis == "p") then
			state.ang.p = state.ang.p + step * sign
		elseif (axis == "y") then
			state.ang.y = state.ang.y + step * sign
		elseif (axis == "r") then
			state.ang.r = state.ang.r + step * sign
		end

		state.ang = applyRotationSnap(state.ang)
	end

	local function resolveTranslateAmount(arg)
		local custom = tonumber(arg)

		if (custom and custom > 0) then
			return custom
		end

		return ix.buildmode.GetTranslateStep() or 0.1
	end

	local function translateGhost(direction, arg)
		if (!state.active) then
			return
		end

		local step = resolveTranslateAmount(arg)
		local forward = ix.buildmode.WORLD_FORWARD
		local right = ix.buildmode.WORLD_RIGHT
		local up = ix.buildmode.WORLD_UP
		local delta = Vector()

		if (direction == "forward") then
			delta = forward * step
		elseif (direction == "back") then
			delta = forward * -step
		elseif (direction == "left") then
			delta = right * -step
		elseif (direction == "right") then
			delta = right * step
		elseif (direction == "up") then
			delta = up * step
		elseif (direction == "down") then
			delta = up * -step
		end

		state.manualOffset = state.manualOffset + delta
	end

	local function cycleRotationSnap()
		if (!state.active) then
			return
		end

		state.snapIndex = (state.snapIndex % #ix.buildmode.ROTATION_SNAPS) + 1
		local snap = getSnapDegrees()
		LocalPlayer():Notify("Build rotation snap: " .. (snap > 0 and (snap .. "°") or "OFF"))
		state.ang = applyRotationSnap(state.ang)
	end

	local function toggleObjectSnap()
		if (!state.active) then
			return
		end

		state.objectSnap = not state.objectSnap
		LocalPlayer():Notify("Build object snap: " .. (state.objectSnap and "ON" or "OFF"))
	end

	local function toggleFreeze()
		if (!state.active) then
			return
		end

		state.freeze = not state.freeze
		LocalPlayer():Notify("Build freeze: " .. (state.freeze and "ON" or "OFF"))
	end

	local function canPollKeys()
		if (gui.IsConsoleVisible() or gui.IsGameUIVisible()) then
			return false
		end

		local focus = vgui.GetKeyboardFocus()

		if (IsValid(focus) and focus:GetClassName():find("TextEntry", 1, true)) then
			return false
		end

		return true
	end

	local function keyPressed(key)
		if (!isnumber(key)) then
			return false
		end

		if (!canPollKeys()) then
			keyHeld[key] = input.IsKeyDown(key)
			return false
		end

		local down = input.IsKeyDown(key)
		local pressed = down and !keyHeld[key]
		keyHeld[key] = down

		return pressed
	end

	-- Treat alias keys (numpad 3 vs PgDn) as one press so Shift+PgDn cannot also toggle snap.
	local function groupPressed(keys)
		if (!canPollKeys()) then
			for i = 1, #keys do
				local key = keys[i]

				if (isnumber(key)) then
					keyHeld[key] = input.IsKeyDown(key)
				end
			end

			return false
		end

		local pressed = false

		for i = 1, #keys do
			local key = keys[i]

			if (isnumber(key) and input.IsKeyDown(key) and !keyHeld[key]) then
				pressed = true
			end
		end

		for i = 1, #keys do
			local key = keys[i]

			if (isnumber(key)) then
				keyHeld[key] = input.IsKeyDown(key)
			end
		end

		return pressed
	end

	local function handleBuildModeKeys()
		local translating = isShiftDown()
		local step = translating and (ix.buildmode.GetTranslateStep() or 0.1) or nil

		-- Numpad 8 / 2 (or arrow keys if NumLock is off): pitch, or shift+move forward/back
		if (groupPressed({KEY_PAD_8, KEY_UP})) then
			if (step) then
				translateGhost("forward", step)
			else
				adjustAngle("p", -1)
			end
		end

		if (groupPressed({KEY_PAD_2, KEY_DOWN})) then
			if (step) then
				translateGhost("back", step)
			else
				adjustAngle("p", 1)
			end
		end

		if (groupPressed({KEY_PAD_4, KEY_LEFT})) then
			if (step) then
				translateGhost("left", step)
			else
				adjustAngle("y", -1)
			end
		end

		if (groupPressed({KEY_PAD_6, KEY_RIGHT})) then
			if (step) then
				translateGhost("right", step)
			else
				adjustAngle("y", 1)
			end
		end

		-- Numpad 7 / Home: roll left (never translate)
		if (groupPressed({KEY_PAD_7, KEY_HOME})) then
			if (!translating) then
				adjustAngle("r", -1)
			end
		end

		-- Numpad 9 / PgUp: roll, or shift+move up (never both)
		if (groupPressed({KEY_PAD_9, KEY_PAGEUP})) then
			if (step) then
				translateGhost("up", step)
			else
				adjustAngle("r", 1)
			end
		end

		-- Numpad 1 / End: rotation snap cycle
		if (groupPressed({KEY_PAD_1, KEY_END})) then
			if (!translating) then
				cycleRotationSnap()
			end
		end

		-- Numpad 3 / PgDn: object snap, or shift+move down (never both)
		if (groupPressed({KEY_PAD_3, KEY_PAGEDOWN})) then
			if (step) then
				translateGhost("down", step)
			else
				toggleObjectSnap()
			end
		end

		-- Numpad 0 / Insert: freeze toggle
		if (groupPressed({KEY_PAD_0, KEY_INSERT})) then
			if (!translating) then
				toggleFreeze()
			end
		end
	end

	-- Legacy / direct console bindables
	concommand.Add("buildmodepitchadd", function() adjustAngle("p", 1) end)
	concommand.Add("buildmodepitchsubtract", function() adjustAngle("p", -1) end)
	concommand.Add("buildmodeyawadd", function() adjustAngle("y", 1) end)
	concommand.Add("buildmodeyawsubtract", function() adjustAngle("y", -1) end)
	concommand.Add("buildmoderolladd", function() adjustAngle("r", 1) end)
	concommand.Add("buildmoderollsubtract", function() adjustAngle("r", -1) end)
	concommand.Add("buildmodefreezetoggle", toggleFreeze)
	concommand.Add("buildmodebuild", function() ix.buildmode.Place() end)
	concommand.Add("buildmodesnaprotationcycle", cycleRotationSnap)
	concommand.Add("buildmodetoggleobjectsnap", toggleObjectSnap)
	concommand.Add("buildmodecancel", function()
		if (state.active) then
			ix.buildmode.Exit()
			LocalPlayer():Notify("Build mode cancelled.")
		end
	end)

	concommand.Add("buildmodetranslateforward", function(_, _, args) translateGhost("forward", args[1]) end)
	concommand.Add("buildmodetranslateback", function(_, _, args) translateGhost("back", args[1]) end)
	concommand.Add("buildmodetranslateleft", function(_, _, args) translateGhost("left", args[1]) end)
	concommand.Add("buildmodetranslateright", function(_, _, args) translateGhost("right", args[1]) end)
	concommand.Add("buildmodetranslateup", function(_, _, args) translateGhost("up", args[1]) end)
	concommand.Add("buildmodetranslatedown", function(_, _, args) translateGhost("down", args[1]) end)

	-- Numpad defaults: rotation unless shift is held, then view-relative translation.
	concommand.Add("buildmodekpup", function()
		local step = ix.buildmode.GetTranslateStep()

		if (step) then
			translateGhost("forward", step)
		else
			adjustAngle("p", -1)
		end
	end)

	concommand.Add("buildmodekpdown", function()
		local step = ix.buildmode.GetTranslateStep()

		if (step) then
			translateGhost("back", step)
		else
			adjustAngle("p", 1)
		end
	end)

	concommand.Add("buildmodekpleft", function()
		local step = ix.buildmode.GetTranslateStep()

		if (step) then
			translateGhost("left", step)
		else
			adjustAngle("y", -1)
		end
	end)

	concommand.Add("buildmodekpright", function()
		local step = ix.buildmode.GetTranslateStep()

		if (step) then
			translateGhost("right", step)
		else
			adjustAngle("y", 1)
		end
	end)

	concommand.Add("buildmodehome", function()
		adjustAngle("r", -1)
	end)

	concommand.Add("buildmodepgup", function()
		if (isShiftDown()) then
			translateGhost("up", ix.buildmode.GetTranslateStep() or 0.1)
		else
			adjustAngle("r", 1)
		end
	end)

	concommand.Add("buildmodepgdn", function()
		if (isShiftDown()) then
			translateGhost("down", ix.buildmode.GetTranslateStep() or 0.1)
		else
			toggleObjectSnap()
		end
	end)

	hook.Add("Think", "ixBuildModeThink", function()
		if (!state.active) then
			destroyGhost()
			resetKeyHeld()
			return
		end

		handleBuildModeKeys()
		updateGhost()
	end)

	hook.Add("PlayerBindPress", "ixBuildModeBinds", function(ply, bind, pressed, code)
		if (!state.active) then
			return
		end

		bind = string.lower(string.Trim(bind or ""))

		if (bind == "+attack2" or bind:find("attack2", 1, true)) then
			if (pressed) then
				ix.buildmode.Exit()
				ply:Notify("Build mode cancelled.")
			end

			return true
		end

		if (bind == "+attack" or bind:find("+attack", 1, true)) then
			if (pressed) then
				ix.buildmode.Place()
			end

			return true
		end

		if (isnumber(code) and BUILDMODE_BLOCK_KEYS[code]) then
			return true
		end

		if (BUILDMODE_BLOCK_BIND_NAMES[bind]) then
			return true
		end
	end)

	hook.Add("HUDPaint", "ixBuildModeHUD", function()
		if (!state.active) then
			return
		end

		local recipe = ix.buildmode.GetRecipe(state.recipeID)
		local name = recipe and (recipe.GetName and recipe:GetName() or recipe.name) or "?"
		local snap = getSnapDegrees()
		local moveStep = ix.buildmode.GetTranslateStep()
		local moveLabel = moveStep and (moveStep .. " u") or "off"
		local offsetText = string.format("%.1f u", state.manualOffset:Length())

		local lines = {
			"BUILDING: " .. tostring(name),
			string.format("Freeze [Ins]: %s   |   Object snap [PgDn]: %s   |   Rot snap [End]: %s",
				state.freeze and "ON" or "OFF",
				state.objectSnap and "ON" or "OFF",
				snap > 0 and (snap .. "°") or "OFF"),
			string.format("Manual offset: %s   |   Move step (Shift held): %s", offsetText, moveLabel),
			"Pitch [Num↑/↓]   Yaw [Num←/→]   Roll [Home/PgUp]",
			"Move F/B/L/R/U/D [Shift+Num] on world axes (X/Y/Z)",
			"Move 0.1u [Shift]   1u [Shift+Alt]   10u [Shift+Ctrl+Alt]",
			"Place [LMB / buildmodebuild]   Cancel [RMB / buildmodecancel]",
		}

		local y = ScrH() - 24 - (#lines * 22)

		for _, line in ipairs(lines) do
			draw.SimpleTextOutlined(line, "ixMediumFont", ScrW() * 0.5, y, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, 1, color_black)
			y = y + 22
		end
	end)

	hook.Add("PostDrawTranslucentRenderables", "ixBuildModeAxisArrows", function(depth, skybox)
		if (skybox or !state.active or !state.placePos) then
			return
		end

		if (!ix.option.Get("buildmodeAxisArrows", false)) then
			return
		end

		local pos = state.placePos
		local len = ix.buildmode.AXIS_ARROW_LENGTH or 42
		local ao = 3
		local forward = ix.buildmode.WORLD_FORWARD
		local right = ix.buildmode.WORLD_RIGHT
		local up = ix.buildmode.WORLD_UP
		local colF = Color(255, 60, 60)
		local colR = Color(60, 220, 60)
		local colU = Color(60, 140, 255)

		local function drawArrow(dir, color)
			local tip = pos + dir * len
			local side = dir:Cross(up)

			if (side:LengthSqr() < 0.001) then
				side = dir:Cross(forward)
			end

			side:Normalize()
			local wing = dir:Cross(side)
			wing:Normalize()

			render.DrawLine(pos, tip, color, true)
			render.DrawLine(tip, tip - dir * ao + side * ao, color, true)
			render.DrawLine(tip, tip - dir * ao - side * ao, color, true)
			render.DrawLine(tip, tip - dir * ao + wing * ao, color, true)
			render.DrawLine(tip, tip - dir * ao - wing * ao, color, true)
		end

		drawArrow(forward, colF)
		drawArrow(right, colR)
		drawArrow(up, colU)

		local eye = EyeAngles()

		cam.Start3D2D(pos + forward * (len + 4), Angle(0, eye.y - 90, 90), 0.12)
			draw.SimpleTextOutlined("F", "DermaLarge", 0, 0, colF, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
		cam.End3D2D()

		cam.Start3D2D(pos + right * (len + 4), Angle(0, eye.y - 90, 90), 0.12)
			draw.SimpleTextOutlined("R", "DermaLarge", 0, 0, colR, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
		cam.End3D2D()

		cam.Start3D2D(pos + up * (len + 4), Angle(0, eye.y - 90, 90), 0.12)
			draw.SimpleTextOutlined("U", "DermaLarge", 0, 0, colU, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
		cam.End3D2D()
	end)

	net.Receive("ixBuildModeStart", function()
		local recipeID = net.ReadString()
		ix.buildmode.Enter(recipeID)
	end)

	net.Receive("ixBuildModeForceExit", function()
		ix.buildmode.Exit(true)
	end)
end
