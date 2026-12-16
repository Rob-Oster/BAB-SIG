local PLUGIN = PLUGIN

PLUGIN.name = "Haven Icon Previewer"
PLUGIN.author = "Haven"
PLUGIN.description = "Admin /iconforge UI to frame inventory iconCam values against a real slot hatch preview."

local NET_OPEN = "ixHavenIconForgeOpen"

if (SERVER) then
	util.AddNetworkString(NET_OPEN)
end

ix.command.Add("iconforge", {
	description = "Open the inventory iconCam previewer (admin).",
	adminOnly = true,
	OnRun = function(self, client)
		if (!IsValid(client) or !client:IsAdmin()) then
			return "@noPerm"
		end

		net.Start(NET_OPEN)
		net.Send(client)
	end
})

if (CLIENT) then
	local SLOT = 64
	local PREVIEW_UID = "haven_iconforge_preview"

	local CAM_PRESETS = {
		["Helix (docs)"] = {pos = "0, 0, 60", ang = "90, 0, 0", fov = "45"},
		["Forge (side)"] = {pos = "0, 200, 0", ang = "0, 270, 0", fov = "11.25"},
		Front = {pos = "0, -200, 0", ang = "0, 90, 0", fov = "11.25"},
		Back = {pos = "0, 200, 0", ang = "0, 270, 0", fov = "11.25"},
		Left = {pos = "-200, 0, 0", ang = "0, 0, 0", fov = "11.25"},
		Right = {pos = "200, 0, 0", ang = "0, 180, 0", fov = "11.25"},
		Top = {pos = "0, 0, 200", ang = "90, 0, 0", fov = "11.25"},
		Bottom = {pos = "0, 0, -200", ang = "-90, 0, 0", fov = "11.25"},
	}

	local PRESET_ORDER = {
		"Auto (engine)", "Helix (docs)", "Forge (side)",
		"Front", "Back", "Left", "Right", "Top", "Bottom",
	}

	local function fmtNum(n)
		n = tonumber(n) or 0

		-- Assign so gsub's replacement-count return value is discarded.
		local s = string.format("%.2f", n):gsub("(%..-)0+$", "%1"):gsub("%.$", "")

		return s
	end

	-- Paths pasted from Windows / with quotes fail IsValidModel until normalized.
	local function normalizeModelPath(m)
		if (!isstring(m)) then
			return ""
		end

		m = m:Trim():gsub("\\", "/")
		m = m:gsub("^[\"'](.-)[\"']$", "%1")
		m = m:gsub("%z", "")

		return m
	end

	local function vecToString(v)
		return fmtNum(v.x) .. ", " .. fmtNum(v.y) .. ", " .. fmtNum(v.z)
	end

	local function angToString(a)
		return fmtNum(a.p) .. ", " .. fmtNum(a.y) .. ", " .. fmtNum(a.r)
	end

	local function parseVec(s)
		if (!isstring(s) or s:Trim() == "") then
			return nil
		end

		local parts = {}

		for v in string.gmatch(s, "[^,]+") do
			parts[#parts + 1] = tonumber(v:Trim())
		end

		if (#parts < 3) then
			return nil
		end

		return Vector(parts[1] or 0, parts[2] or 0, parts[3] or 0)
	end

	local function parseAng(s)
		if (!isstring(s) or s:Trim() == "") then
			return nil
		end

		local parts = {}

		for v in string.gmatch(s, "[^,]+") do
			parts[#parts + 1] = tonumber(v:Trim())
		end

		if (#parts < 3) then
			return nil
		end

		return Angle(parts[1] or 0, parts[2] or 0, parts[3] or 0)
	end

	-- Match Haven inventory occupied-slot visuals (1frameworkedits).
	local INV_BG = Color(32, 32, 32, 255)
	local INV_LINE_OCCUPIED_ALPHA = 26
	local INV_HATCH_R, INV_HATCH_G, INV_HATCH_B = 200, 48, 48
	local INV_BRACKET_LEN, INV_BRACKET_THICK = 4, 1

	local function getInvAccent(alpha)
		local color = (ix.config and ix.config.Get and ix.config.Get("color")) or Color(255, 255, 255)

		return Color(color.r, color.g, color.b, alpha or 255)
	end

	local function drawCornerBrackets(x, y, w, h, col, len, thick)
		len = len or INV_BRACKET_LEN
		thick = thick or INV_BRACKET_THICK
		surface.SetDrawColor(col)
		surface.DrawRect(x, y, len, thick)
		surface.DrawRect(x, y, thick, len)
		surface.DrawRect(x + w - len, y, len, thick)
		surface.DrawRect(x + w - thick, y, thick, len)
		surface.DrawRect(x, y + h - thick, len, thick)
		surface.DrawRect(x, y + h - len, thick, len)
		surface.DrawRect(x + w - len, y + h - thick, len, thick)
		surface.DrawRect(x + w - thick, y + h - len, thick, len)
	end

	local function drawOccupiedHatch(x, y, w, h)
		local spacing = 14
		local opacityPct = 5

		if (ix.option and ix.option.Get) then
			spacing = tonumber(ix.option.Get("inventorySlotHatchingSpacing", spacing)) or spacing
			opacityPct = tonumber(ix.option.Get("inventorySlotHatchingOpacity", opacityPct)) or opacityPct
		end

		spacing = math.Clamp(math.floor(spacing), 4, 48)
		opacityPct = math.Clamp(math.floor(opacityPct), 0, 100)

		if (opacityPct <= 0) then
			return
		end

		local alpha = math.floor(255 * (opacityPct / 100))

		surface.SetDrawColor(INV_HATCH_R, INV_HATCH_G, INV_HATCH_B, alpha)

		for pass = 0, 2 do
			local ox = pass

			for i = -h, w, spacing do
				surface.DrawLine(x + i + ox, y, x + i + h + ox, y + h)
			end
		end
	end

	--- Slot chrome under the icon (matches inventory: hatch sits on the slot, z under item).
	local function drawSlotUnderlay(x, y, w, h, gridW, gridH)
		local cellW = w / math.max(gridW, 1)
		local cellH = h / math.max(gridH, 1)
		local lineCol = getInvAccent(INV_LINE_OCCUPIED_ALPHA)

		drawOccupiedHatch(x, y, w, h)

		for gx = 0, gridW - 1 do
			for gy = 0, gridH - 1 do
				surface.SetDrawColor(lineCol)
				surface.DrawOutlinedRect(x + gx * cellW, y + gy * cellH, cellW, cellH, 1)
			end
		end
	end

	--- Outer footprint frame (editor chrome so the real icon bounds stay readable).
	local function drawSlotFrame(x, y, w, h)
		local accent = getInvAccent(255)

		surface.SetDrawColor(accent)
		surface.DrawOutlinedRect(x, y, w, h, 1)
		drawCornerBrackets(x, y, w, h, accent, INV_BRACKET_LEN, INV_BRACKET_THICK)
	end

	--- Widen preview FOV so the centered slot rect matches iconCam framing.
	local function iconToPreviewFov(iconFov, slotSize, panelSize)
		iconFov = math.max(0.01, tonumber(iconFov) or 11.25)
		slotSize = math.max(1, tonumber(slotSize) or 1)
		panelSize = math.max(slotSize, tonumber(panelSize) or slotSize)

		local ratio = panelSize / slotSize

		if (ratio <= 1.001) then
			return iconFov
		end

		return math.deg(2 * math.atan(math.tan(math.rad(iconFov) * 0.5) * ratio))
	end

	local PANEL = {}

	function PANEL:Init()
		if (IsValid(ix.gui.havenIconForge)) then
			ix.gui.havenIconForge:Remove()
		end

		ix.gui.havenIconForge = self

		self:SetTitle("Icon Forge")
		self:SetSize(math.min(720, ScrW() * 0.72), math.min(820, ScrH() * 0.9))
		self:Center()
		self:MakePopup()
		self:SetDeleteOnClose(true)

		self._gridW = 2
		self._gridH = 2
		self._exRender = false
		self._forceRender = false
		self._syncingFields = false
		self._bakePending = false
		self._exMat = nil
		self._iconFov = 11.25
		self._slotX, self._slotY, self._slotW, self._slotH = 0, 0, SLOT * 2, SLOT * 2

		-- Wide preview canvas. Paint order matches inventory:
		-- slot underlay (hatch, panel-clipped) → live model → slot overlay (bake + frame).
		self.previewHost = self:Add("DPanel")
		self.previewHost:Dock(TOP)
		self.previewHost:SetTall(380)
		self.previewHost:DockMargin(8, 4, 8, 4)
		self.previewHost.Paint = function(s, w, h)
			surface.SetDrawColor(INV_BG)
			surface.DrawRect(0, 0, w, h)
		end

		-- Exact slot-sized panel so hatch diagonals clip like real inventory slots
		-- (drawing hatch on the full host lets DrawLine spill past the box).
		self.slotUnderlay = self.previewHost:Add("DPanel")
		self.slotUnderlay:SetMouseInputEnabled(false)
		self.slotUnderlay:SetKeyboardInputEnabled(false)
		self.slotUnderlay.Paint = function(s, w, h)
			drawSlotUnderlay(0, 0, w, h, self._gridW, self._gridH)
		end

		self.model = self.previewHost:Add("DModelPanel")
		self.model:Dock(FILL)
		self.model:SetPaintBackground(false)
		self.model:SetFOV(11.25)
		self.model:SetCamPos(Vector(0, 200, 0))
		self.model:SetLookAng(Angle(0, 270, 0))
		self.model.LayoutEntity = function(_, ent)
			if (IsValid(ent)) then
				ent:SetAngles(angle_zero)
			end
		end

		self:SetupPreviewCamera(self.model)

		-- Overlay: exRender bake (covers live in the footprint) + outer frame only.
		self.slotOverlay = self.previewHost:Add("DPanel")
		self.slotOverlay:SetMouseInputEnabled(false)
		self.slotOverlay:SetKeyboardInputEnabled(false)
		self.slotOverlay.Paint = function(s, w, h)
			local hasBake = self._exRender and self._exMat and !self._exMat:IsError()

			if (hasBake) then
				-- Kill live DModelPanel under the icon rect so bake + live never stack.
				surface.SetDrawColor(INV_BG)
				surface.DrawRect(0, 0, w, h)

				-- Hatch under the bake (inventory order); this panel clips the diagonals.
				drawSlotUnderlay(0, 0, w, h, self._gridW, self._gridH)

				surface.SetMaterial(self._exMat)
				surface.SetDrawColor(255, 255, 255, 255)
				surface.DrawTexturedRect(0, 0, w, h)
			end

			drawSlotFrame(0, 0, w, h)
		end

		self.previewHost.PerformLayout = function(s, w, h)
			local wantW = self._gridW * SLOT
			local wantH = self._gridH * SLOT
			-- Leave ~28% margin so overflow past the real icon bounds is visible.
			local pad = 8
			local maxW = math.max(32, (w - pad * 2) * 0.72)
			local maxH = math.max(32, (h - pad * 2) * 0.72)
			local scale = math.min(maxW / wantW, maxH / wantH)
			local sw, sh = math.max(8, math.floor(wantW * scale)), math.max(8, math.floor(wantH * scale))
			local sx, sy = math.floor((w - sw) * 0.5), math.floor((h - sh) * 0.5)

			self._slotX, self._slotY, self._slotW, self._slotH = sx, sy, sw, sh
			self.slotUnderlay:SetPos(sx, sy)
			self.slotUnderlay:SetSize(sw, sh)
			self.slotOverlay:SetPos(sx, sy)
			self.slotOverlay:SetSize(sw, sh)
			self.slotOverlay:MoveToFront()
			self:ApplyPreviewFov()
		end

		-- Controls BELOW the preview.
		local scroll = self:Add("DScrollPanel")
		scroll:Dock(FILL)
		scroll:DockMargin(8, 0, 8, 8)

		local function addLabeledEntry(label, value, placeholder)
			local row = scroll:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(28)
			row:DockMargin(0, 0, 0, 4)
			row.Paint = function() end

			local lbl = row:Add("DLabel")
			lbl:SetText(label)
			lbl:SetWide(90)
			lbl:Dock(LEFT)
			lbl:SetContentAlignment(4)

			local entry = row:Add("DTextEntry")
			entry:Dock(FILL)
			entry:SetValue(value or "")
			entry:SetPlaceholderText(placeholder or "")

			return entry
		end

		self.modelEntry = addLabeledEntry("Model", "", "models/.../*.mdl")
		self.modelEntry.OnValueChange = function()
			if (self._syncingFields) then
				return
			end

			self:ApplyModelFromField()
		end
		self.modelEntry.OnEnter = function()
			self:ApplyModelFromField()
		end
		self.modelEntry.OnLoseFocus = function()
			self:ApplyModelFromField()
		end

		local sizeRow = scroll:Add("DPanel")
		sizeRow:Dock(TOP)
		sizeRow:SetTall(28)
		sizeRow:DockMargin(0, 0, 0, 4)
		sizeRow.Paint = function() end

		local wLbl = sizeRow:Add("DLabel")
		wLbl:SetText("Width")
		wLbl:SetWide(90)
		wLbl:Dock(LEFT)

		self.widthWang = sizeRow:Add("DNumberWang")
		self.widthWang:Dock(LEFT)
		self.widthWang:SetWide(70)
		self.widthWang:SetMinMax(1, 12)
		self.widthWang:SetDecimals(0)
		self.widthWang:SetValue(2)
		self.widthWang.OnValueChanged = function(_, val)
			self._gridW = math.Clamp(math.floor(tonumber(val) or 1), 1, 12)
			self.previewHost:InvalidateLayout(true)
			self:QueueExBake()
		end

		local hLbl = sizeRow:Add("DLabel")
		hLbl:SetText("  Height")
		hLbl:SetWide(70)
		hLbl:Dock(LEFT)

		self.heightWang = sizeRow:Add("DNumberWang")
		self.heightWang:Dock(LEFT)
		self.heightWang:SetWide(70)
		self.heightWang:SetMinMax(1, 12)
		self.heightWang:SetDecimals(0)
		self.heightWang:SetValue(2)
		self.heightWang.OnValueChanged = function(_, val)
			self._gridH = math.Clamp(math.floor(tonumber(val) or 1), 1, 12)
			self.previewHost:InvalidateLayout(true)
			self:QueueExBake()
		end

		local flagRow = scroll:Add("DPanel")
		flagRow:Dock(TOP)
		flagRow:SetTall(28)
		flagRow:DockMargin(0, 4, 0, 4)
		flagRow.Paint = function() end

		self.exCheck = flagRow:Add("DCheckBoxLabel")
		self.exCheck:SetText("exRender")
		self.exCheck:Dock(LEFT)
		self.exCheck:SetWide(110)
		self.exCheck:SetValue(false)
		self.exCheck.OnChange = function(_, checked)
			self._exRender = checked and true or false
			-- Drop any previous bake immediately so a stale first-model mat can't stick.
			self._exMat = nil
			self:QueueExBake()
			self.previewHost:InvalidateLayout(true)
		end

		self.forceCheck = flagRow:Add("DCheckBoxLabel")
		self.forceCheck:SetText("forceRender")
		self.forceCheck:Dock(LEFT)
		self.forceCheck:SetWide(120)
		self.forceCheck:DockMargin(12, 0, 0, 0)
		self.forceCheck:SetValue(false)
		self.forceCheck.OnChange = function(_, checked)
			self._forceRender = checked and true or false
			self:QueueExBake()
		end

		local hint = scroll:Add("DLabel")
		hint:Dock(TOP)
		hint:SetTall(36)
		hint:DockMargin(0, 0, 0, 4)
		hint:SetWrap(true)
		hint:SetText("LMB orbit, MMB pan, WASD move, Space/Ctrl raise/lower, Q/E roll, Scroll FOV. Outer view is wider; the framed box is the real inventory icon.")
		hint:SetTextColor(Color(180, 180, 180))

		self.posEntry = addLabeledEntry("Position", "0, 200, 0", "x, y, z")
		self.angEntry = addLabeledEntry("Angle", "0, 270, 0", "p, y, r")
		self.fovEntry = addLabeledEntry("FOV", "11.25", "e.g. 11.25")

		local rollRow = scroll:Add("DPanel")
		rollRow:Dock(TOP)
		rollRow:SetTall(28)
		rollRow:DockMargin(0, 0, 0, 4)
		rollRow.Paint = function() end

		local rollLbl = rollRow:Add("DLabel")
		rollLbl:SetText("Roll")
		rollLbl:SetWide(90)
		rollLbl:Dock(LEFT)
		rollLbl:SetContentAlignment(4)

		self.rollWang = rollRow:Add("DNumberWang")
		self.rollWang:Dock(LEFT)
		self.rollWang:SetWide(90)
		self.rollWang:SetMinMax(-180, 180)
		self.rollWang:SetDecimals(2)
		self.rollWang:SetValue(0)
		self.rollWang.OnValueChanged = function(_, val)
			if (self._syncingFields) then
				return
			end

			local look = self.model:GetLookAng()
			look.r = tonumber(val) or 0
			self.model:SetLookAng(look)
			self:SyncFieldsFromModel()
			self:QueueExBake()
		end

		local function onCamField()
			if (self._syncingFields) then
				return
			end

			self:ApplyCamFromFields()
		end

		self.posEntry.OnValueChange = onCamField
		self.angEntry.OnValueChange = onCamField
		self.fovEntry.OnValueChange = onCamField
		self.posEntry.OnEnter = onCamField
		self.angEntry.OnEnter = onCamField
		self.fovEntry.OnEnter = onCamField

		local presetRow = scroll:Add("DPanel")
		presetRow:Dock(TOP)
		presetRow:SetTall(28)
		presetRow:DockMargin(0, 6, 0, 8)
		presetRow.Paint = function() end

		local presetLbl = presetRow:Add("DLabel")
		presetLbl:SetText("Starting view")
		presetLbl:SetWide(90)
		presetLbl:Dock(LEFT)

		self.presetCombo = presetRow:Add("DComboBox")
		self.presetCombo:Dock(FILL)

		for _, name in ipairs(PRESET_ORDER) do
			self.presetCombo:AddChoice(name)
		end

		self.presetCombo.OnSelect = function(_, _, value)
			self:ApplyPreset(value)
		end

		self.presetCombo:ChooseOption("Forge (side)")

		local copyBtn = scroll:Add("DButton")
		copyBtn:Dock(TOP)
		copyBtn:SetTall(36)
		copyBtn:DockMargin(0, 8, 0, 4)
		copyBtn:SetText("Copy to Clipboard")
		copyBtn.DoClick = function()
			self:CopyIconCam()
		end

		self:ApplyPreset("Forge (side)")
		self:QueueExBake()
	end

	--- Custom camera: LMB orbit, MMB pan, WASD / Space / Ctrl / Q-E roll while hovered or capturing.
	function PANEL:SetupPreviewCamera(model)
		local frame = self
		local modelPaint = vgui.GetControlTable("DModelPanel") and vgui.GetControlTable("DModelPanel").Paint

		model.Capturing = false
		model.MouseKey = nil
		model.mx = 0
		model.my = 0
		model.OrbitPoint = vector_origin
		model.OrbitDistance = 200
		model._moveSpeed = 120
		model._rollSpeed = 55

		-- Live 3D for overflow margins / non-exRender. When a bake is ready, the
		-- slot overlay covers the footprint so the two never composite together.
		model.Paint = function(s, w, h)
			if (!IsValid(s.Entity)) then
				return
			end

			if (modelPaint) then
				modelPaint(s, w, h)
			end
		end

		local function refreshOrbit(s)
			local ent = s:GetEntity()
			local look = s:GetLookAng()
			local cam = s:GetCamPos()
			local center = vector_origin

			if (IsValid(ent)) then
				local mins, maxs = ent:GetModelBounds()

				if (mins and maxs) then
					center = (mins + maxs) * 0.5
				end
			end

			s.OrbitPoint = center
			s.OrbitDistance = math.max(1, (cam - center):Length())
			s:SetLookAng(look)
		end

		local function captureMouse(s)
			local x, y = input.GetCursorPos()
			local dx, dy = x - s.mx, y - s.my
			local cx, cy = s:LocalToScreen(s:GetWide() * 0.5, s:GetTall() * 0.5)

			input.SetCursorPos(cx, cy)
			s.mx, s.my = cx, cy

			return dx, dy
		end

		local function keyDown(code)
			return input.IsKeyDown(code)
		end

		-- Pitch/yaw only — keep roll intact so orbit/look never fights Q/E roll.
		local function applyPitchYaw(look, dp, dy)
			local roll = look.r

			look = look + Angle(dp, dy, 0)
			look.p = math.Clamp(look.p, -89.9, 89.9)
			look.r = roll

			return look
		end

		local function applyMovement(s, dt)
			local look = s:GetLookAng()
			local cam = s:GetCamPos()
			local move = Vector(0, 0, 0)
			local fine = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
			local speed = s._moveSpeed * (fine and 0.35 or 1) * dt
			local moved = false

			if (keyDown(KEY_W) or keyDown(KEY_UP)) then
				move = move + look:Forward()
			end

			if (keyDown(KEY_S) or keyDown(KEY_DOWN)) then
				move = move - look:Forward()
			end

			if (keyDown(KEY_A) or keyDown(KEY_LEFT)) then
				move = move - look:Right()
			end

			if (keyDown(KEY_D) or keyDown(KEY_RIGHT)) then
				move = move + look:Right()
			end

			-- World up/down so roll doesn't invert vertical movement.
			if (keyDown(KEY_SPACE)) then
				move = move + vector_up
			end

			if (keyDown(KEY_LCONTROL) or keyDown(KEY_RCONTROL)) then
				move = move - vector_up
			end

			if (move:LengthSqr() > 0) then
				move:Normalize()
				cam = cam + move * speed
				s.OrbitPoint = s.OrbitPoint + move * speed
				s:SetCamPos(cam)
				moved = true
			end

			-- Q/E rolls the camera only; orbit/WASD axes stay stable.
			local rollDelta = 0

			if (keyDown(KEY_Q)) then
				rollDelta = rollDelta - s._rollSpeed * (fine and 0.35 or 1) * dt
			end

			if (keyDown(KEY_E)) then
				rollDelta = rollDelta + s._rollSpeed * (fine and 0.35 or 1) * dt
			end

			if (rollDelta != 0) then
				look = s:GetLookAng()
				look.r = math.NormalizeAngle(look.r + rollDelta)
				s:SetLookAng(look)
				moved = true
			end

			return moved
		end

		model.OnMousePressed = function(s, code)
			if (code != MOUSE_LEFT and code != MOUSE_MIDDLE and code != MOUSE_RIGHT) then
				return
			end

			s:MouseCapture(true)
			s:SetCursor("none")
			s.Capturing = true
			s.MouseKey = code
			s:RequestFocus()

			local cx, cy = s:LocalToScreen(s:GetWide() * 0.5, s:GetTall() * 0.5)

			input.SetCursorPos(cx, cy)
			s.mx, s.my = cx, cy
			refreshOrbit(s)
		end

		model.OnMouseReleased = function(s, code)
			if (s.MouseKey != code) then
				return
			end

			s:MouseCapture(false)
			s:SetCursor("arrow")
			s.Capturing = false
			s.MouseKey = nil
			frame:SyncFieldsFromModel()
			frame:QueueExBake()
		end

		model.OnMouseWheeled = function(s, delta)
			-- Scroll changes the real iconCam FOV; preview FOV is derived from layout.
			local fov = math.Clamp((frame._iconFov or 11.25) - delta * 1.25, 1, 90)

			frame._iconFov = fov
			frame:ApplyPreviewFov()
			frame:SyncFieldsFromModel()
			frame:QueueExBake()

			return true
		end

		model.Think = function(s)
			local dt = FrameTime()
			local hovered = s:IsHovered() or vgui.GetHoveredPanel() == s
			local moved = false

			if (s.Capturing) then
				local dx, dy = captureMouse(s)
				local look = s:GetLookAng()
				local scale = (frame._iconFov or 11.25) / 180

				if (s.MouseKey == MOUSE_LEFT) then
					look = applyPitchYaw(look, dy * 0.5 * scale * 4, dx * -0.5 * scale * 4)
					s:SetLookAng(look)
					s:SetCamPos(s.OrbitPoint - look:Forward() * s.OrbitDistance)
					moved = true
				elseif (s.MouseKey == MOUSE_MIDDLE) then
					local panScale = s.OrbitDistance * 0.0025
					local delta = (-look:Right() * dx + look:Up() * dy) * panScale

					s:SetCamPos(s:GetCamPos() + delta)
					s.OrbitPoint = s.OrbitPoint + delta
					moved = true
				elseif (s.MouseKey == MOUSE_RIGHT) then
					look = applyPitchYaw(look, dy * 0.5 * scale * 4, dx * -0.5 * scale * 4)
					s:SetLookAng(look)
					moved = true
				end
			end

			local focus = vgui.GetKeyboardFocus()
			local typing = IsValid(focus) and (focus.ClassName == "TextEntry" or focus:GetName() == "DTextEntry" or focus.IsEditing)

			if ((s.Capturing or hovered) and !typing) then
				if (applyMovement(s, dt)) then
					moved = true
					s.OrbitDistance = math.max(1, (s:GetCamPos() - s.OrbitPoint):Length())
				end
			end

			if (moved) then
				frame:SyncFieldsFromModel()
				frame:QueueExBake()
			end
		end
	end

	function PANEL:ApplyPreviewFov()
		if (!IsValid(self.model) or !IsValid(self.previewHost)) then
			return
		end

		local iconFov = self._iconFov or 11.25
		local _, ph = self.previewHost:GetSize()
		local slotH = math.max(1, self._slotH or 1)
		-- Match vertical framing: center slot height ↔ iconCam FOV.
		self.model:SetFOV(iconToPreviewFov(iconFov, slotH, math.max(slotH, ph)))
	end

	function PANEL:SyncFieldsFromModel()
		if (!IsValid(self.model)) then
			return
		end

		self:WriteFieldsFromCam(self.model:GetCamPos(), self.model:GetLookAng(), self._iconFov or 11.25)
	end

	function PANEL:ClearPreviewModel()
		if (!IsValid(self.model)) then
			return
		end

		local ent = self.model.Entity

		if (IsValid(ent)) then
			ent:Remove()
		end

		self.model.Entity = nil
		self._exMat = nil
	end

	function PANEL:ApplyModelFromField()
		local mdl = normalizeModelPath(self.modelEntry:GetValue())

		if (mdl != self.modelEntry:GetValue()) then
			self._syncingFields = true
			self.modelEntry:SetValue(mdl)
			self._syncingFields = false
		end

		if (mdl == "") then
			self:ClearPreviewModel()
			self:QueueExBake()

			return
		end

		-- Addon/workshop models often fail IsValidModel until precached.
		if (util.PrecacheModel) then
			util.PrecacheModel(mdl)
		end

		if (!util.IsValidModel(mdl) and mdl:Right(4):lower() != ".mdl") then
			return
		end

		-- Always SetModel — GetModel() can still report the old path after a failed swap.
		self.model:SetModel(mdl)

		-- Drop the previous bake so we never keep showing another model's ikon.
		self._exMat = nil

		-- DModelPanel often finishes entity spawn on the next frame.
		timer.Create("ixHavenIconForgeModelRetry", 0.05, 1, function()
			if (!IsValid(self) or !IsValid(self.model)) then
				return
			end

			local have = normalizeModelPath(self.model:GetModel() or "")

			if (have != mdl) then
				if (util.PrecacheModel) then
					util.PrecacheModel(mdl)
				end

				self.model:SetModel(mdl)
			end

			self:QueueExBake()
		end)

		self:QueueExBake()
	end

	function PANEL:WriteFieldsFromCam(pos, ang, fov)
		self._syncingFields = true
		self.posEntry:SetValue(vecToString(pos))
		self.angEntry:SetValue(angToString(ang))
		self.fovEntry:SetValue(fmtNum(fov))

		if (IsValid(self.rollWang)) then
			self.rollWang:SetValue(ang.r or 0)
		end

		self._syncingFields = false
	end

	function PANEL:ApplyCamFromFields()
		local pos = parseVec(self.posEntry:GetValue()) or Vector(0, 200, 0)
		local ang = parseAng(self.angEntry:GetValue()) or Angle(0, 270, 0)
		local fov = tonumber(self.fovEntry:GetValue()) or 11.25

		if (fov <= 0) then
			fov = 11.25
		end

		self._iconFov = fov
		self.model:SetCamPos(pos)
		self.model:SetLookAng(ang)
		self:ApplyPreviewFov()

		if (IsValid(self.rollWang) and !self._syncingFields) then
			self._syncingFields = true
			self.rollWang:SetValue(ang.r or 0)
			self._syncingFields = false
		end

		self:QueueExBake()
	end

	function PANEL:ApplyPreset(name)
		if (name == "Auto (engine)") then
			local ent = self.model:GetEntity()

			if (IsValid(ent) and PositionSpawnIcon) then
				local tab = PositionSpawnIcon(ent, ent:GetPos(), true)

				if (tab and tab.origin and tab.angles) then
					self._iconFov = tonumber(tab.fov) or 11.25
					self.model:SetCamPos(tab.origin)
					self.model:SetLookAng(tab.angles)
					self:ApplyPreviewFov()
					self:WriteFieldsFromCam(tab.origin, tab.angles, self._iconFov)
					self:QueueExBake()

					return
				end
			end

			name = "Forge (side)"
		end

		local p = CAM_PRESETS[name]

		if (!p) then
			return
		end

		self._syncingFields = true
		self.posEntry:SetValue(p.pos)
		self.angEntry:SetValue(p.ang)
		self.fovEntry:SetValue(p.fov or "11.25")
		self._syncingFields = false
		self:ApplyCamFromFields()
	end

	function PANEL:QueueExBake()
		if (!self._exRender) then
			self._exMat = nil

			if (IsValid(self.slotOverlay)) then
				self.slotOverlay:InvalidateLayout(true)
			end

			return
		end

		self._bakePending = true

		timer.Create("ixHavenIconForgeBake", 0.12, 1, function()
			if (!IsValid(self)) then
				return
			end

			self:BakeExRender()
		end)
	end

	function PANEL:GetPreviewIconDir()
		local schemaName = (Schema and Schema.folder) or "schema"

		return "helix/icons/" .. schemaName
	end

	function PANEL:GetPreviewBakeName(bakeGen)
		local gen = bakeGen or self._bakeGen or 1
		local stamp = self._bakeStamp and self._bakeStamp[gen] or gen

		return PREVIEW_UID .. "_v" .. tostring(gen) .. "_" .. tostring(stamp)
	end

	function PANEL:GetPreviewIconPath(bakeGen)
		return self:GetPreviewIconDir() .. "/" .. self:GetPreviewBakeName(bakeGen) .. ".png"
	end

	--- GMod caches Material() by path — rewriting the same PNG never updates the texture.
	--- Each bake gets a unique path so orbit/pan/FOV changes actually show up.
	function PANEL:CleanupOldPreviewBakes(keepGen)
		local dir = self:GetPreviewIconDir()
		local files = file.Find(dir .. "/" .. PREVIEW_UID .. "_v*.png", "DATA") or {}
		local keepName = self:GetPreviewBakeName(keepGen) .. ".png"

		for _, name in ipairs(files) do
			if (name != keepName) then
				file.Delete(dir .. "/" .. name)

				if (ikon and ikon.cache) then
					ikon.cache[name:gsub("%.png$", "")] = nil
				end
			end
		end
	end

	--- ikon reuses one ClientsideModel and only SetModel(). Addon swaps often leave the
	--- previous mesh, so every bake can keep capturing the first model of the session.
	function PANEL:ResetIkonRenderEntity(mdl)
		if (!ikon) then
			return
		end

		if (IsValid(ikon.renderEntity)) then
			ikon.renderEntity:Remove()
		end

		ikon.renderEntity = nil
		ikon.renderModel = mdl
	end

	function PANEL:ApplyBakedMaterial(bakeGen)
		if (!IsValid(self) or !self._exRender) then
			return false
		end

		if (bakeGen and self._bakeGen != bakeGen) then
			return false
		end

		local bakeName = self:GetPreviewBakeName(bakeGen)
		local stablePath = self:GetPreviewIconPath(bakeGen)
		local mat

		if (file.Exists(stablePath, "DATA")) then
			if (ikon.cache) then
				ikon.cache[bakeName] = nil
			end

			mat = Material("../data/" .. stablePath, "noclamp nomips")
		elseif (ikon and ikon.GetIcon) then
			mat = ikon:GetIcon(bakeName)
		end

		if (!mat or (mat.IsError and mat:IsError())) then
			return false
		end

		self._exMat = mat
		self._bakeModel = normalizeModelPath(self.modelEntry:GetValue())
		self:CleanupOldPreviewBakes(bakeGen)

		if (IsValid(self.slotOverlay)) then
			self.slotOverlay:InvalidateLayout(true)
		end

		return true
	end

	function PANEL:BakeExRender()
		self._bakePending = false

		if (!self._exRender or !ikon or !ikon.renderIcon) then
			return
		end

		local mdl = normalizeModelPath(self.modelEntry:GetValue())

		if (mdl == "") then
			self._exMat = nil

			return
		end

		if (util.PrecacheModel) then
			util.PrecacheModel(mdl)
		end

		-- Same rule as live SetModel: addon MDLs can fail IsValidModel until mounted.
		if (!util.IsValidModel(mdl) and mdl:Right(4):lower() != ".mdl") then
			return
		end

		-- Model changed: never keep showing the previous item's bake while we wait.
		if (self._bakeModel and self._bakeModel != mdl) then
			self._exMat = nil
		end

		-- Always bake at real grid size + iconCam FOV (never the widened preview FOV).
		local pos = self.model:GetCamPos()
		local ang = self.model:GetLookAng()
		local fov = self._iconFov or tonumber(self.fovEntry:GetValue()) or 11.25
		local camInfo = {
			pos = pos,
			ang = ang,
			fov = fov,
		}

		self._bakeGen = (self._bakeGen or 0) + 1
		local bakeGen = self._bakeGen
		self._bakeStamp = self._bakeStamp or {}
		self._bakeStamp[bakeGen] = math.floor(SysTime() * 1000)
		local bakeName = self:GetPreviewBakeName(bakeGen)

		if (ikon.cache) then
			ikon.cache[bakeName] = nil
		end

		-- Force a fresh ClientsideModel so SetModel can't leave the first mesh stuck.
		self:ResetIkonRenderEntity(mdl)

		-- updateCache false + unique bake name: stable PNG Material that actually updates
		-- when the camera moves (same-path Material() is sticky in GMod).
		local result = ikon:renderIcon(bakeName, self._gridW, self._gridH, mdl, camInfo, false)

		if (result == IKON_BUSY or result == IKON_PROCESSING) then
			-- Roll back gen so the retry uses a fresh unique name.
			self._bakeGen = math.max(0, bakeGen - 1)
			self._bakeStamp[bakeGen] = nil

			timer.Create("ixHavenIconForgeBake", 0.2, 1, function()
				if (IsValid(self) and self._exRender) then
					self:BakeExRender()
				end
			end)

			return
		end

		-- Confirm ikon actually swapped; if not, destroy and retry once.
		if (IsValid(ikon.renderEntity)) then
			local have = normalizeModelPath(ikon.renderEntity:GetModel() or "")

			if (have != mdl) then
				self:ResetIkonRenderEntity(mdl)
				ikon:renderIcon(bakeName, self._gridW, self._gridH, mdl, camInfo, false)
			end
		end

		timer.Simple(0, function()
			if (!self:ApplyBakedMaterial(bakeGen)) then
				timer.Simple(0.08, function()
					self:ApplyBakedMaterial(bakeGen)
				end)
			end
		end)
	end

	function PANEL:CopyIconCam()
		local pos = self.model:GetCamPos()
		local ang = self.model:GetLookAng()
		local fov = self._iconFov or tonumber(self.fovEntry:GetValue()) or 11.25
		local str = "ITEM.iconCam = {\n"
			.. "\tpos = Vector(" .. fmtNum(pos.x) .. ", " .. fmtNum(pos.y) .. ", " .. fmtNum(pos.z) .. "),\n"
			.. "\tang = Angle(" .. fmtNum(ang.p) .. ", " .. fmtNum(ang.y) .. ", " .. fmtNum(ang.r) .. "),\n"
			.. "\tfov = " .. fmtNum(fov) .. "\n"
			.. "}"

		SetClipboardText(str)

		if (LocalPlayer().Notify) then
			LocalPlayer():Notify("iconCam copied to clipboard.")
		else
			notification.AddLegacy("iconCam copied to clipboard.", NOTIFY_GENERIC, 3)
		end
	end

	function PANEL:OnRemove()
		if (ix.gui.havenIconForge == self) then
			ix.gui.havenIconForge = nil
		end

		timer.Remove("ixHavenIconForgeBake")
		timer.Remove("ixHavenIconForgeModelRetry")
		self:CleanupOldPreviewBakes(-1)
	end

	vgui.Register("ixHavenIconForge", PANEL, "DFrame")

	ix.haven = ix.haven or {}

	function ix.haven.OpenIconForge()
		if (!IsValid(LocalPlayer()) or !LocalPlayer():IsAdmin()) then
			return
		end

		vgui.Create("ixHavenIconForge")
	end

	net.Receive(NET_OPEN, function()
		ix.haven.OpenIconForge()
	end)

	concommand.Add("ix_iconforge", function()
		if (IsValid(LocalPlayer()) and LocalPlayer():IsAdmin()) then
			ix.haven.OpenIconForge()
		end
	end)
end

