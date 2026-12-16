--[[
	Signalis-style LOAD PROGRESS panel.
	Replaces the Helix load-character UI presentation while keeping choose/delete netcalls.
]]

ix.signalisMenuFX = ix.signalisMenuFX or {}

-- Signalis CRT red (from reference picker).
local RED = Color(238, 23, 0)
local WHITE = Color(236, 236, 236)
local BLACK = Color(8, 8, 10)
local DIM = Color(120, 120, 120)
-- How many FILE columns are on-screen at once (Signalis shows four).
local VISIBLE_SLOTS = 4
-- Milder than main-menu eye plate so chrome stays on-screen; hits use the same K.
local LOAD_BARREL_K = 0.26

local fontsReady = false
local fontToken = 0

-- Fullscreen load plate RT (same approach as backdrop: surface bake, never PaintManual).
local LOAD_RT
local LOAD_RT_MAT
-- v3: depth buffer required so Helix-quality playermodel draws don't lose faces.
local LOAD_RT_NAME = "ixSignalisLoadRT_v3"

local function EnsureLoadRT(width, height)
	width = math.max(64, math.floor(width))
	height = math.max(64, math.floor(height))

	if (LOAD_RT and LOAD_RT:Width() == width and LOAD_RT:Height() == height and LOAD_RT_MAT) then
		return LOAD_RT, LOAD_RT_MAT
	end

	-- SEPARATE depth — MATERIAL_RT_DEPTH_NONE was why faces/hair went hollow in the RT.
	LOAD_RT = GetRenderTargetEx(
		LOAD_RT_NAME .. width .. "x" .. height,
		width,
		height,
		RT_SIZE_NO_CHANGE,
		MATERIAL_RT_DEPTH_SEPARATE,
		bit.bor(4, 8),
		0,
		IMAGE_FORMAT_RGBA8888
	)

	-- Opaque plate — translucent RT lets Helix blur / faction buttons bleed through.
	LOAD_RT_MAT = CreateMaterial(LOAD_RT_NAME .. "Mat" .. width .. "x" .. height, "UnlitGeneric", {
		["$basetexture"] = LOAD_RT:GetName(),
		["$translucent"] = "0",
		["$vertexalpha"] = "1",
		["$vertexcolor"] = "1",
		["$nolod"] = "1",
		["$ignorez"] = "1",
		["$alphatest"] = "0",
	})

	return LOAD_RT, LOAD_RT_MAT
end

local function EnsureFonts()
	local token = ScrH()

	if (fontsReady and fontToken == token) then
		return
	end

	fontsReady = true
	fontToken = token

	surface.CreateFont("ixSignalisLoadTitle", {
		font = "Courier New",
		size = math.max(18, ScreenScale(10)),
		weight = 700,
		antialias = false,
		extended = true,
	})

	surface.CreateFont("ixSignalisLoadSlot", {
		font = "Courier New",
		size = math.max(13, ScreenScale(7)),
		weight = 700,
		antialias = false,
		extended = true,
	})

	surface.CreateFont("ixSignalisLoadBody", {
		font = "Courier New",
		size = math.max(11, ScreenScale(5.5)),
		weight = 600,
		antialias = false,
		extended = true,
	})

	-- YaHei so 《》 corner brackets match the main menu (Courier lacks them).
	surface.CreateFont("ixSignalisLoadName", {
		font = "Microsoft YaHei",
		size = math.max(11, ScreenScale(5.5)),
		weight = 600,
		antialias = false,
		extended = true,
	})

	surface.CreateFont("ixSignalisLoadBtn", {
		font = "Courier New",
		size = math.max(14, ScreenScale(7.5)),
		weight = 600,
		antialias = false,
		extended = true,
	})
end

local function Spaced(text)
	local out = {}

	for i = 1, #text do
		out[#out + 1] = string.sub(text, i, i)
	end

	return table.concat(out, " ")
end

local function MeasureSpaced(text, font, spacing)
	surface.SetFont(font)
	local total, th = 0, 0

	for i = 1, #text do
		local cw, ch = surface.GetTextSize(string.sub(text, i, i))
		th = math.max(th, ch)
		total = total + cw + ((i < #text) and spacing or 0)
	end

	return total, th
end

local function GlitchActive()
	return CurTime() < (ix.signalisMenuFX.glitchUntil or 0)
end

local function GlitchX(normY)
	if (!GlitchActive()) then
		return 0
	end

	for _, band in ipairs(ix.signalisMenuFX.glitchBands or {}) do
		if (normY >= band.y and normY <= band.y + band.h) then
			return math.floor((band.offset or 0) * ScrW())
		end
	end

	return math.floor(math.sin(CurTime() * 90) * 2)
end

local function DrawSpacedRaw(text, font, x, y, color, spacing)
	surface.SetFont(font)

	for i = 1, #text do
		local ch = string.sub(text, i, i)
		local cw = surface.GetTextSize(ch)
		draw.SimpleText(ch, font, x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		x = x + cw + spacing
	end
end

local function DrawSpaced(text, font, cx, y, color, spacing)
	surface.SetFont(font)
	local total = MeasureSpaced(text, font, spacing)
	local x = cx - total * 0.5
	local strength = GlitchActive() and 2 or 1

	DrawSpacedRaw(text, font, x - strength, y, Color(255, 45, 45, (color.a or 255) * 0.28), spacing)
	DrawSpacedRaw(text, font, x + strength, y, Color(45, 140, 255, (color.a or 255) * 0.22), spacing)
	DrawSpacedRaw(text, font, x, y, color, spacing)
end

local function FormatCharId(character)
	return string.format("ID %04d", character:GetID() or 0)
end

-- Helix stores last_join_time in SQL (server-only). Plugin mirrors it to
-- GetData("lastJoinStamp") so the load plate can show it clientside.
local function GetLastJoinStamp(character)
	if (!character) then
		return nil
	end

	local raw = character:GetData("lastJoinStamp", nil)

	if (raw == nil and character.GetLastJoinTime) then
		raw = character:GetLastJoinTime()
	end

	if (raw == nil and character.GetCreateTime) then
		raw = character:GetCreateTime()
	end

	if (isstring(raw) and raw != "") then
		local y, m, d, hh, mm, ss = string.match(raw, "(%d%d%d%d)%-(%d%d)%-(%d%d)%s+(%d%d):(%d%d):?(%d%d)?")

		if (y) then
			return os.time({
				year = tonumber(y), month = tonumber(m), day = tonumber(d),
				hour = tonumber(hh), min = tonumber(mm), sec = tonumber(ss) or 0
			})
		end

		raw = tonumber(raw)
	end

	raw = tonumber(raw)

	if (raw and raw > 0) then
		return raw
	end
end

local function FormatLastLoadedDate(character)
	local stamp = GetLastJoinStamp(character)

	if (!stamp) then
		return "--/--/--"
	end

	return os.date("%y/%m/%d", stamp)
end

local function FormatLastLoadedTime(character)
	local stamp = GetLastJoinStamp(character)

	if (!stamp) then
		return "--:--:--"
	end

	return os.date("%H:%M:%S", stamp)
end

local function FormatCharName(character)
	local name = character and character:GetName() or nil

	if (isstring(name) and name != "") then
		return string.upper(name)
	end

	return "UNKNOWN"
end

-- Main-menu style corner brackets around the name.
local function WrapSignalisName(name)
	return "《" .. (name or "UNKNOWN") .. "》"
end

local function TextToChars(text)
	local chars = {}
	text = tostring(text or "")

	if (utf8 and utf8.codes) then
		for _, code in utf8.codes(text) do
			chars[#chars + 1] = utf8.char(code)
		end
	else
		for i = 1, #text do
			chars[#chars + 1] = string.sub(text, i, i)
		end
	end

	return chars
end

-- Word-aware wrap; falls back to hard character breaks for long tokens.
local function WrapTextToLines(text, font, maxW, maxLines)
	surface.SetFont(font)
	text = tostring(text or "")
	maxLines = math.max(1, maxLines or 4)

	if (select(1, surface.GetTextSize(text)) <= maxW) then
		return {text}
	end

	local chars = TextToChars(text)
	local lines = {}
	local buf = {}

	local function bufText()
		return table.concat(buf)
	end

	local function flush(force)
		if (#buf == 0 and !force) then
			return
		end

		lines[#lines + 1] = bufText()
		buf = {}
	end

	local function isBreakChar(ch)
		return ch == " " or ch == "-" or ch == "'" or ch == "·" or ch == "/"
	end

	for i = 1, #chars do
		local ch = chars[i]
		buf[#buf + 1] = ch

		if (select(1, surface.GetTextSize(bufText())) > maxW and #buf > 1) then
			table.remove(buf) -- undo overflow char

			local breakAt

			for j = #buf, 1, -1 do
				if (isBreakChar(buf[j])) then
					breakAt = j
					break
				end
			end

			local rest = {}

			if (breakAt and breakAt > 1) then
				for j = breakAt + 1, #buf do
					rest[#rest + 1] = buf[j]
				end

				while (#buf > breakAt) do
					table.remove(buf)
				end
			end

			flush()
			buf = rest
			buf[#buf + 1] = ch

			if (#lines >= maxLines) then
				buf = {}
				break
			end
		end
	end

	if (#lines < maxLines) then
		flush()
	elseif (#buf > 0 and #lines > 0) then
		-- Hard cap: keep prior lines, squeeze remainder onto last with ellipsis.
		local lastChars = TextToChars(lines[#lines] .. bufText())
		local squeezed = ""

		for i = 1, #lastChars do
			local trial = table.concat(lastChars, "", 1, i) .. "..."

			if (select(1, surface.GetTextSize(trial)) > maxW) then
				break
			end

			squeezed = table.concat(lastChars, "", 1, i)
		end

		lines[#lines] = (squeezed != "" and squeezed or lines[#lines]) .. "..."
	end

	if (#lines == 0) then
		lines[1] = text
	end

	return lines
end

local function DrawWrappedText(lines, font, cx, y, color, lineH)
	lineH = lineH or select(2, surface.GetTextSize("Ay"))

	for i, line in ipairs(lines) do
		draw.SimpleText(line, font, cx, y + (i - 1) * lineH, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end

	return #lines * lineH
end

local function PaintLoadScanlines(width, height, phase)
	if (ix.signalisMenuFX and ix.signalisMenuFX.PaintScanlines) then
		ix.signalisMenuFX.PaintScanlines(width, height, phase)
		return
	end

	phase = phase or 0
	surface.SetDrawColor(0, 0, 0, 90)

	for y = 0, height, 3 do
		surface.DrawRect(0, y + phase, width, 1)
	end

	surface.SetDrawColor(0, 0, 0, 40)

	for y = 1, height, 6 do
		surface.DrawRect(0, y + phase, width, 1)
	end
end

local function FileLabel(index)
	return string.format("FILE %02d", index)
end

-- Same idle setup Helix uses on the character carousel / ixModelPanel.
-- Schema sh_anims remaps missing idle_unarmed / bad ACT_IDLE for models like Wren.
local function ResetPreviewSequence(ent)
	if (!IsValid(ent)) then
		return
	end

	local sequence = ent:LookupSequence("idle_unarmed")

	if (sequence <= 0) then
		sequence = ent:SelectWeightedSequence(ACT_IDLE)
	end

	if (sequence > 0) then
		ent:ResetSequence(sequence)
	else
		local found = false

		for _, v in ipairs(ent:GetSequenceList()) do
			if ((string.lower(v):find("idle") or string.lower(v):find("fly")) and v != "idlenoise") then
				ent:ResetSequence(v)
				found = true
				break
			end
		end

		if (!found) then
			ent:ResetSequence(4)
		end
	end

	ent:SetIK(false)
end

local function FindHeadBone(ent)
	if (!IsValid(ent)) then
		return nil
	end

	for _, name in ipairs({
		"ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1", "head", "Head", "bip_head"
	}) do
		local bone = ent:LookupBone(name)

		if (bone) then
			return bone
		end
	end

	for i = 0, (ent:GetBoneCount() or 0) - 1 do
		local n = string.lower(ent:GetBoneName(i) or "")

		if (string.find(n, "head", 1, true)) then
			return i
		end
	end
end

local function FindHeadPos(ent)
	local bone = FindHeadBone(ent)

	if (!bone) then
		return nil
	end

	local pos = select(1, ent:GetBonePosition(bone))

	if (pos) then
		return pos
	end

	local matrix = ent:GetBoneMatrix(bone)

	if (matrix) then
		return matrix:GetTranslation()
	end
end

--[[
	Helix lighting + head camera, drawn INTO the load RT (which has a depth buffer).
	Baked before scanlines/barrel so previews get CRT FX and stay clipped in-panel.
	Selected = Helix white key; unselected filled slots = aggressive Signalis red key.
]]
local function DrawPreviewIntoRT(ent, x, y, w, h, lastPaint, selected)
	if (!IsValid(ent) or w < 4 or h < 4) then
		return RealTime()
	end

	cam.Start2D()
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(x, y, w, h)
	cam.End2D()

	-- Fresh origin each frame — Helix neck-height shifts fought the head cam.
	ent:SetPos(vector_origin)
	ent:SetAngles(Angle(0, 35, 0))
	ent:SetIK(false)
	ent:FrameAdvance((RealTime() - (lastPaint or RealTime())) * 0.5)
	ent:SetupBones()

	local headPos = FindHeadPos(ent)
	local camPos
	local camAng

	if (headPos) then
		-- Slight headroom above the bone; cam offset in head space (between too-low / too-high).
		local lookAt = headPos + Vector(0, 0, 5)
		camPos = headPos + Vector(50, 22, 7)
		camAng = (lookAt - camPos):Angle()
		camAng.p = camAng.p + 3 -- nudge aim slightly down
	else
		-- Helix carousel fallback (upper body).
		camPos = Vector(72, 0, 48)
		camAng = Angle(4, 180, 0)
	end

	render.SetScissorRect(x, y, x + w, y + h, true)
	cam.Start3D(camPos, camAng, 34, x, y, w, h, 1, 1024)
		render.SuppressEngineLighting(true)
		render.SetLightingOrigin(ent:GetPos())
		render.SetColorModulation(1, 1, 1)
		render.SetBlend(1)

		if (selected) then
			-- Exact Helix lighting recipe (ixModelPanel / carousel).
			render.SetModelLighting(0, 1.5, 1.5, 1.5)

			for i = 1, 4 do
				render.SetModelLighting(i, 0.4, 0.4, 0.4)
			end

			render.SetModelLighting(5, 0.04, 0.04, 0.04)
		else
			-- Hot Signalis red key — bright and aggressive vs the selected white plate.
			render.SetModelLighting(0, 2.2, 0.18, 0.08)

			for i = 1, 4 do
				render.SetModelLighting(i, 0.85, 0.08, 0.04)
			end

			render.SetModelLighting(5, 0.12, 0.02, 0.01)
		end

		ent:DrawModel()

		render.SuppressEngineLighting(false)
	cam.End3D()
	render.SetScissorRect(0, 0, 0, 0, false)

	return RealTime()
end

-- Thin technical frame with corner ticks (footer buttons / chrome).
local function DrawBezelRect(x, y, w, h, col, alpha)
	alpha = alpha or 255
	local tick = math.max(3, math.floor(ScreenScale(1.8)))

	surface.SetDrawColor(col.r, col.g, col.b, alpha)
	-- Outer box
	surface.DrawRect(x, y, w, 1)
	surface.DrawRect(x, y + h - 1, w, 1)
	surface.DrawRect(x, y, 1, h)
	surface.DrawRect(x + w - 1, y, 1, h)
	-- Corner ticks
	surface.DrawRect(x - 1, y, tick, 1)
	surface.DrawRect(x, y - 1, 1, tick)
	surface.DrawRect(x + w - tick + 1, y, tick, 1)
	surface.DrawRect(x + w - 1, y - 1, 1, tick)
	surface.DrawRect(x - 1, y + h - 1, tick, 1)
	surface.DrawRect(x, y + h - tick, 1, tick)
	surface.DrawRect(x + w - tick + 1, y + h - 1, tick, 1)
	surface.DrawRect(x + w - 1, y + h - tick, 1, tick)
end

local function DrawCornerBrackets(x, y, w, h, col, alpha, arm)
	alpha = alpha or 255
	arm = arm or math.max(6, ScreenScale(3))
	local t = 1

	surface.SetDrawColor(col.r, col.g, col.b, alpha)
	-- TL
	surface.DrawRect(x, y, arm, t)
	surface.DrawRect(x, y, t, arm)
	-- TR
	surface.DrawRect(x + w - arm, y, arm, t)
	surface.DrawRect(x + w - t, y, t, arm)
	-- BL
	surface.DrawRect(x, y + h - t, arm, t)
	surface.DrawRect(x, y + h - arm, t, arm)
	-- BR
	surface.DrawRect(x + w - arm, y + h - t, arm, t)
	surface.DrawRect(x + w - t, y + h - arm, t, arm)
end

local function DrawPlusGrid(width, height)
	local stepX = math.max(64, math.floor(width / 14))
	local stepY = math.max(64, math.floor(height / 8))
	local arm = math.max(2, math.floor(ScreenScale(1.4)))
	local margin = math.floor(ScreenScale(10))

	surface.SetDrawColor(DIM.r, DIM.g, DIM.b, 28)

	for y = margin, height - margin, stepY do
		for x = margin, width - margin, stepX do
			surface.DrawRect(x - arm, y, arm * 2 + 1, 1)
			surface.DrawRect(x, y - arm, 1, arm * 2 + 1)
		end
	end
end

-- ============================================================================
-- SLOT
-- ============================================================================

local SLOT = {}

function SLOT:Init()
	self:SetText("")
	self:SetCursor("hand")
	self:SetPaintBackground(false)
	self.index = 1
	self.character = nil
	self.selected = false
	self.hovered = false
	self._previewLastPaint = RealTime()

	-- Helix-style ClientsideModel (baked into the depth-enabled load RT).
	self.previewEnt = ClientsideModel("models/error.mdl", RENDERGROUP_OTHER)

	if (IsValid(self.previewEnt)) then
		self.previewEnt:SetNoDraw(true)
		self.previewEnt:SetIK(false)
	end
end

function SLOT:OnRemove()
	if (IsValid(self.previewEnt)) then
		self.previewEnt:Remove()
		self.previewEnt = nil
	end
end

function SLOT:SetCharacter(character)
	self.character = character

	local ent = self.previewEnt

	if (!IsValid(ent)) then
		return
	end

	if (character) then
		ent:SetModel(character:GetModel() or "models/error.mdl")
		ent:SetSkin(character:GetData("skin", 0))

		for i = 0, (ent:GetNumBodyGroups() - 1) do
			ent:SetBodygroup(i, 0)
		end

		local groups = character:GetData("groups", nil)

		if (istable(groups)) then
			for k, v in pairs(groups) do
				ent:SetBodygroup(k, v)
			end
		end

		ResetPreviewSequence(ent)
		ent:SetPos(vector_origin)
	else
		ent:SetModel("models/error.mdl")
		ent:SetPos(vector_origin)
	end
end

function SLOT:SetSelected(b)
	self.selected = b and true or false
end

function SLOT:OnCursorEntered()
	if (self.hovered) then
		return
	end

	self.hovered = true
	LocalPlayer():EmitSound("Helix.Rollover")
end

function SLOT:OnCursorExited()
	self.hovered = false
end

function SLOT:DoClick()
	LocalPlayer():EmitSound("Helix.Press")

	if (self.OnSelected) then
		self:OnSelected()
	end
end

function SLOT:DoDoubleClick()
	if (self.character and self.OnLoadRequested) then
		LocalPlayer():EmitSound("Helix.Press")
		self:OnLoadRequested()
	end
end

-- Drawn into the load RT (menu-bar style). `x,y` are load-panel absolute (flat / pre-barrel).
function SLOT:PaintVisual(x, y, w, h)
	EnsureFonts()

	local selected = self.selected
	local filled = self.character != nil
	local accent = selected and WHITE or RED
	-- No per-frame glitch nudge — it reads as smear when the cursor moves across slots.
	local gx = 0

	render.SetScissorRect(x, y, x + w, y + h, true)

	surface.SetDrawColor(accent.r, accent.g, accent.b, 230)
	surface.DrawOutlinedRect(x + gx, y, w, h, 1)

	-- Solid FILE header plate (white when selected, Signalis red otherwise) with knock-out text.
	local headerH = math.max(22, ScreenScale(11))
	surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
	surface.DrawRect(x + gx + 1, y + 1, w - 2, headerH)

	local spacing = math.max(1, math.floor(ScreenScale(0.8)))
	DrawSpaced(FileLabel(self.index), "ixSignalisLoadSlot", x + w * 0.5 + gx, y + 1 + (headerH - ScreenScale(7)) * 0.5, BLACK, spacing)

	local contentTop = y + headerH + ScreenScale(6)
	local pad = math.max(8, ScreenScale(4))
	local innerW = math.max(8, w - pad * 2)

	if (filled) then
		local textCol = selected and WHITE or RED
		local ty = contentTop

		-- ID on top; last-loaded date + clock underneath (Helix last_join_time via lastJoinStamp).
		draw.SimpleText(FormatCharId(self.character), "ixSignalisLoadBody", x + w * 0.5 + gx, ty, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		ty = ty + ScreenScale(7)
		draw.SimpleText(FormatLastLoadedDate(self.character), "ixSignalisLoadBody", x + w * 0.5 + gx, ty, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		ty = ty + ScreenScale(7)
		draw.SimpleText(FormatLastLoadedTime(self.character), "ixSignalisLoadBody", x + w * 0.5 + gx, ty, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		ty = ty + ScreenScale(9)

		-- Thin rule capped inside the column; vertically centered on the < > glyphs.
		local barW = math.floor(innerW * 0.62)
		local barH = math.max(2, math.floor(ScreenScale(1.1)))
		local barX = x + (w - barW) * 0.5 + gx
		local chevronGap = math.max(4, ScreenScale(3))
		surface.SetFont("ixSignalisLoadBody")
		local _, chevH = surface.GetTextSize("<")
		local barY = ty + chevH * 0.5 - barH * 0.5

		surface.SetDrawColor(textCol.r, textCol.g, textCol.b, 220)
		surface.DrawRect(barX, barY, barW, barH)
		draw.SimpleText("<", "ixSignalisLoadBody", barX - chevronGap, ty, textCol, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		draw.SimpleText(">", "ixSignalisLoadBody", barX + barW + chevronGap, ty, textCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

		ty = ty + chevH + ScreenScale(4)

		local thumbH = math.floor(h * 0.28)
		local thumbY = y + h - pad - thumbH
		local nameMaxY = thumbY - ScreenScale(4)
		surface.SetFont("ixSignalisLoadName")
		local lineH = math.max(12, select(2, surface.GetTextSize("Ay")))

		local maxNameLines = math.max(1, math.floor((nameMaxY - ty) / math.max(lineH, 1)))
		local wrapped = WrapSignalisName(FormatCharName(self.character))
		local nameLines = WrapTextToLines(wrapped, "ixSignalisLoadName", innerW - 4, maxNameLines)
		DrawWrappedText(nameLines, "ixSignalisLoadName", x + w * 0.5 + gx, ty, textCol, lineH)

		local thumbX = x + pad + gx
		local thumbW = innerW
		DrawCornerBrackets(thumbX, thumbY, thumbW, thumbH, accent, 230)

		-- Stash thumb rect for the 3D bake pass (must run outside cam.Start2D).
		self._thumbX, self._thumbY = thumbX + 2, thumbY + 2
		self._thumbW, self._thumbH = thumbW - 4, thumbH - 4
	else
		self._thumbW = nil
		local midY = y + h * 0.42
		DrawSpaced("NO DATA", "ixSignalisLoadSlot", x + w * 0.5 + gx, midY, accent, spacing)

		local thumbH = math.floor(h * 0.28)
		local thumbY = y + h - pad - thumbH
		local tw = innerW
		DrawCornerBrackets(x + pad + gx, thumbY, tw, thumbH, accent, 200)

		surface.SetDrawColor(accent.r, accent.g, accent.b, 200)
		local inset = ScreenScale(6)
		surface.DrawLine(x + pad + gx + inset, thumbY + inset, x + pad + gx + tw - inset, thumbY + thumbH - inset)
		surface.DrawLine(x + pad + gx + tw - inset, thumbY + inset, x + pad + gx + inset, thumbY + thumbH - inset)
	end

	render.SetScissorRect(0, 0, 0, 0, false)
end

function SLOT:Paint(w, h)
	-- Chrome + model are baked into the load RT; this stays a hit proxy.
	return true
end

vgui.Register("ixSignalisLoadSlot", SLOT, "DButton")

-- ============================================================================
-- FOOTER BUTTON
-- ============================================================================

local FBTN = {}

function FBTN:Init()
	self:SetText("")
	self:SetCursor("hand")
	self:SetPaintBackground(false)
	self.label = "CANCEL"
	self.hovered = false
	self.disabled = false
end

function FBTN:SetLabel(text)
	self.label = string.upper(text or "")
end

function FBTN:SetDisabled(b)
	self.disabled = b and true or false
	self:SetMouseInputEnabled(!self.disabled)
	self:SetCursor(self.disabled and "arrow" or "hand")
end

function FBTN:OnCursorEntered()
	if (self.disabled) then
		return
	end

	self.hovered = true
	LocalPlayer():EmitSound("Helix.Rollover")
end

function FBTN:OnCursorExited()
	self.hovered = false
end

function FBTN:DoClick()
	if (self.disabled) then
		return
	end

	LocalPlayer():EmitSound("Helix.Press")

	if (self.OnPressed) then
		self:OnPressed()
	end
end

function FBTN:PaintVisual(x, y, w, h)
	EnsureFonts()

	local col = self.disabled and Color(90, 40, 35) or RED
	local alpha = self.disabled and 120 or (self.hovered and 255 or 210)

	if (self.hovered and !self.disabled) then
		surface.SetDrawColor(col.r, col.g, col.b, 28)
		surface.DrawRect(x, y, w, h)
	end

	DrawBezelRect(x, y, w, h, col, alpha)

	local spacing = math.max(2, math.floor(ScreenScale(1.1)))
	local _, th = MeasureSpaced(self.label, "ixSignalisLoadBtn", spacing)
	DrawSpaced(self.label, "ixSignalisLoadBtn", x + w * 0.5, y + (h - th) * 0.5, Color(col.r, col.g, col.b, alpha), spacing)
end

function FBTN:Paint(w, h)
	-- Visuals live in the load RT; proxy stays invisible.
	return true
end

vgui.Register("ixSignalisLoadButton", FBTN, "DButton")

-- ============================================================================
-- MAIN LOAD PANEL
-- ============================================================================

local PANEL = {}

function PANEL:Init()
	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:SetVisible(false)
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)
	self:SetZPos(80)
	self.selectedIndex = 1
	self.scrollOffset = 0
	self.totalSlots = VISIBLE_SLOTS
	self.characters = {}
	self.slots = {}
	self.alphaMul = 1
	self.deleting = false
	self.scanPhase = 0

	EnsureFonts()

	self.titleBar = self:Add("Panel")
	self.titleBar:SetMouseInputEnabled(false)

	-- Layout marker only (slots parent directly to the load plate for hit warping).
	self.slotRow = self:Add("Panel")
	self.slotRow:SetMouseInputEnabled(false)

	-- Visible window only; absolute FILE indices come from scrollOffset.
	for i = 1, VISIBLE_SLOTS do
		local slot = self:Add("ixSignalisLoadSlot")
		slot.index = i
		slot.OnSelected = function(pnl)
			self:SelectSlot(pnl.fileIndex or pnl.index)
		end
		slot.OnLoadRequested = function()
			self:ConfirmLoad()
		end
		self.slots[i] = slot
	end

	self.prevArrow = self:Add("ixSignalisLoadButton")
	self.prevArrow:SetLabel("<")
	self.prevArrow.OnPressed = function()
		self:ScrollBy(-1)
	end

	self.nextArrow = self:Add("ixSignalisLoadButton")
	self.nextArrow:SetLabel(">")
	self.nextArrow.OnPressed = function()
		self:ScrollBy(1)
	end

	self.cancelBtn = self:Add("ixSignalisLoadButton")
	self.cancelBtn:SetLabel("CANCEL")
	self.cancelBtn.OnPressed = function()
		self:CloseToMain()
	end

	self.actionBtn = self:Add("ixSignalisLoadButton")
	self.actionBtn:SetLabel("BEGIN ANEW")
	self.actionBtn.OnPressed = function()
		self:OnActionPressed()
	end

	self.eraseBtn = self:Add("ixSignalisLoadButton")
	self.eraseBtn:SetLabel("ERASE")
	self.eraseBtn:SetVisible(false)
	self.eraseBtn.OnPressed = function()
		self:ConfirmErase()
	end
end

function PANEL:GetMenu()
	return self:GetParent()
end

function PANEL:GetTotalSlots()
	local maxChars = hook.Run("GetMaxPlayerCharacter", LocalPlayer()) or ix.config.Get("maxCharacters", 5)
	maxChars = math.max(1, tonumber(maxChars) or 5)
	local owned = #(ix.characters or {})

	-- Match Helix max, unless the player already owns more than that.
	return math.max(maxChars, owned)
end

function PANEL:GetVisibleCount()
	return math.min(VISIBLE_SLOTS, math.max(1, self.totalSlots or VISIBLE_SLOTS))
end

function PANEL:GetMaxScroll()
	return math.max(0, (self.totalSlots or 0) - self:GetVisibleCount())
end

function PANEL:NeedsScroll()
	return (self.totalSlots or 0) > VISIBLE_SLOTS
end

function PANEL:EnsureSelectionVisible()
	local visible = self:GetVisibleCount()
	local idx = self.selectedIndex or 1

	if (idx < self.scrollOffset + 1) then
		self.scrollOffset = math.max(0, idx - 1)
	elseif (idx > self.scrollOffset + visible) then
		self.scrollOffset = math.max(0, idx - visible)
	end

	self.scrollOffset = math.Clamp(self.scrollOffset, 0, self:GetMaxScroll())
end

function PANEL:RefreshVisibleSlots()
	local visible = self:GetVisibleCount()

	for i = 1, VISIBLE_SLOTS do
		local slot = self.slots[i]

		if (!IsValid(slot)) then
			continue
		end

		local fileIndex = self.scrollOffset + i

		if (i <= visible and fileIndex <= self.totalSlots) then
			slot:SetVisible(true)
			slot.fileIndex = fileIndex
			slot.index = fileIndex
			slot:SetCharacter(self.characters[fileIndex])
			slot:SetSelected(self.selectedIndex == fileIndex)
		else
			slot:SetVisible(false)
			slot.fileIndex = nil
			slot:SetCharacter(nil)
			slot:SetSelected(false)
		end
	end

	self:UpdateScrollArrows()
end

function PANEL:UpdateScrollArrows()
	local needs = self:NeedsScroll()

	if (IsValid(self.prevArrow)) then
		self.prevArrow:SetVisible(needs)
		self.prevArrow:SetDisabled(!needs or self.scrollOffset <= 0)
	end

	if (IsValid(self.nextArrow)) then
		self.nextArrow:SetVisible(needs)
		self.nextArrow:SetDisabled(!needs or self.scrollOffset >= self:GetMaxScroll())
	end
end

function PANEL:ScrollBy(delta)
	if (!self:NeedsScroll()) then
		return
	end

	local nextOffset = math.Clamp(self.scrollOffset + delta, 0, self:GetMaxScroll())

	if (nextOffset == self.scrollOffset) then
		return
	end

	self.scrollOffset = nextOffset
	self:RefreshVisibleSlots()
	self:InvalidateLayout()
	LocalPlayer():EmitSound("Helix.Rollover")
end

function PANEL:OnMouseWheeled(delta)
	if (!self:IsVisible()) then
		return
	end

	-- GMod: positive delta = wheel up → scroll toward earlier files.
	self:ScrollBy(delta > 0 and -1 or 1)

	return true
end

function PANEL:SelectSlot(index)
	index = math.Clamp(index or 1, 1, math.max(1, self.totalSlots or 1))
	self.selectedIndex = index
	self.eraseArmedId = nil

	if (IsValid(self.eraseBtn)) then
		self.eraseBtn:SetLabel("ERASE")
	end

	self:EnsureSelectionVisible()
	self:RefreshVisibleSlots()
	self:UpdateActionButton()
end

function PANEL:GetSelectedCharacter()
	return self.characters and self.characters[self.selectedIndex] or nil
end

function PANEL:UpdateActionButton()
	local character = self:GetSelectedCharacter()

	if (character) then
		self.actionBtn:SetLabel("CONTINUE")
		self.eraseBtn:SetVisible(true)
	else
		self.actionBtn:SetLabel("BEGIN ANEW")
		self.eraseBtn:SetVisible(false)
	end

	self:InvalidateLayout()
end

function PANEL:Populate()
	self.characters = {}

	for i = 1, #ix.characters do
		local id = ix.characters[i]
		local character = ix.char.loaded[id]

		if (character) then
			self.characters[#self.characters + 1] = character
		end
	end

	self.totalSlots = self:GetTotalSlots()
	self.scrollOffset = math.Clamp(self.scrollOffset or 0, 0, self:GetMaxScroll())

	local localCharacter = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()
	local prefer = self.selectedIndex or 1

	for i, character in ipairs(self.characters) do
		if (localCharacter and character:GetID() == localCharacter:GetID()) then
			prefer = i
			break
		end
	end

	if (prefer < 1 or prefer > self.totalSlots) then
		prefer = 1
	end

	self:SelectSlot(prefer)
end

function PANEL:Open()
	self:SetVisible(true)
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)
	self:MoveToFront()
	self:MakePopup()
	self.eraseArmedId = nil
	self:Populate()
	self:InvalidateLayout(true)

	-- Helix Panel:CreateAnimation tweens custom fields (alphaMul) fine.
	-- Cancel any in-flight close fade so we never open stuck at 0.
	self.alphaMul = 0
	self:CreateAnimation(0.35, {
		index = 1,
		target = {alphaMul = 1},
		easing = "outQuad",
		bCancelPrevious = true,
		bIgnoreConfig = true,
	})

	self:SuppressHelixLoad()

	-- Don't kick slice-glitch on load entry — it smears under the cursor.
	ix.signalisMenuFX.glitchUntil = 0
end

function PANEL:CloseToMain()
	local menu = self:GetMenu()

	self:CreateAnimation(0.25, {
		index = 1,
		target = {alphaMul = 0},
		easing = "inQuad",
		bCancelPrevious = true,
		bIgnoreConfig = true,
		OnComplete = function(_, pnl)
			if (!IsValid(pnl)) then
				return
			end

			pnl:SetVisible(false)
			pnl:SetMouseInputEnabled(false)
			pnl.alphaMul = 0

			if (IsValid(menu)) then
				if (IsValid(menu.mainPanel)) then
					menu.mainPanel:Undim()
				end

				if (IsValid(menu.signalisBar) and menu.signalisBar.SetSubmenuHidden) then
					menu.signalisBar:SetSubmenuHidden(false)
				end
			end
		end
	})
end

function PANEL:ConfirmLoad()
	local character = self:GetSelectedCharacter()

	if (!character) then
		return
	end

	local menu = self:GetMenu()
	local id = character:GetID()

	self:CreateAnimation(0.3, {
		index = 1,
		target = {alphaMul = 0},
		easing = "inQuad",
		bCancelPrevious = true,
		bIgnoreConfig = true,
		OnComplete = function(_, pnl)
			if (!IsValid(pnl)) then
				return
			end

			pnl:SetVisible(false)
			pnl.alphaMul = 0

			net.Start("ixCharacterChoose")
				net.WriteUInt(id, 32)
			net.SendToServer()

			if (IsValid(menu)) then
				-- Helix closes / transitions after choose; keep input sane.
				pnl:SetMouseInputEnabled(false)
			end
		end
	})
end

function PANEL:BeginAnew()
	local menu = self:GetMenu()
	local maximum = hook.Run("GetMaxPlayerCharacter", LocalPlayer()) or ix.config.Get("maxCharacters", 5)

	if (#ix.characters >= maximum) then
		if (IsValid(menu)) then
			menu:ShowNotice(3, L("maxCharacters"))
		end

		hook.Run("OnCharacterLimitFailure", maximum)
		return
	end

	self:SetVisible(false)
	self:SetMouseInputEnabled(false)

	if (IsValid(menu) and IsValid(menu.newCharacterPanel)) then
		menu.newCharacterPanel:SetActiveSubpanel("faction", 0)
		menu.newCharacterPanel:SlideUp()
	end
end

function PANEL:OnActionPressed()
	if (self:GetSelectedCharacter()) then
		self:ConfirmLoad()
	else
		self:BeginAnew()
	end
end

function PANEL:ConfirmErase()
	local character = self:GetSelectedCharacter()
	local menu = self:GetMenu()

	if (!character or !IsValid(menu)) then
		return
	end

	if (self.deleting) then
		return
	end

	-- Two-step: first click arms erase, second confirms.
	if (self.eraseArmedId != character:GetID()) then
		self.eraseArmedId = character:GetID()
		self.eraseBtn:SetLabel("CONFIRM?")
		menu:ShowNotice(1, L("areYouSure") or "Confirm erase?")
		return
	end

	self.deleting = true
	local id = character:GetID()
	local name = character:GetName()

	net.Start("ixCharacterDelete")
		net.WriteUInt(id, 32)
	net.SendToServer()

	menu:ShowNotice(1, L("deleteComplete", name))
	self.eraseArmedId = nil
	self.eraseBtn:SetLabel("ERASE")

	timer.Simple(0.15, function()
		if (!IsValid(self)) then
			return
		end

		self.deleting = false
		self:Populate()

		if (#ix.characters == 0) then
			self:CloseToMain()
		end
	end)
end

function PANEL:OnKeyCodePressed(key)
	if (!self:IsVisible()) then
		return
	end

	if (key == KEY_ESCAPE or key == KEY_BACKSPACE) then
		self:CloseToMain()
	elseif (key == KEY_LEFT or key == KEY_A) then
		self:SelectSlot(math.max(1, (self.selectedIndex or 1) - 1))
		LocalPlayer():EmitSound("Helix.Rollover")
	elseif (key == KEY_RIGHT or key == KEY_D) then
		self:SelectSlot(math.min(self.totalSlots or 1, (self.selectedIndex or 1) + 1))
		LocalPlayer():EmitSound("Helix.Rollover")
	elseif (key == KEY_ENTER or key == KEY_SPACE) then
		self:OnActionPressed()
	end
end

local function SetFlatRect(pnl, x, y, w, h)
	if (!IsValid(pnl)) then
		return
	end

	pnl._flatX, pnl._flatY, pnl._flatW, pnl._flatH = x, y, w, h
end

-- Screen cursor → flat RT coords (inverse of the barrel draw pass).
local function CursorToFlat(load, mx, my)
	local w, h = load:GetSize()
	w, h = math.max(w, 1), math.max(h, 1)

	local toFlat = ix.signalisMenuFX and ix.signalisMenuFX.BarrelScreenToFlat

	if (!toFlat) then
		return mx, my
	end

	local fu, fv = toFlat(mx / w, my / h, LOAD_BARREL_K)

	return fu * w, fv * h
end

local function FlatContains(pnl, fx, fy)
	if (!IsValid(pnl) or !pnl:IsVisible() or !pnl._flatW) then
		return false
	end

	return fx >= pnl._flatX and fy >= pnl._flatY
		and fx < pnl._flatX + pnl._flatW and fy < pnl._flatY + pnl._flatH
end

function PANEL:HitTest(fx, fy)
	-- Front-most interactive chrome first.
	local order = {
		self.eraseBtn, self.actionBtn, self.cancelBtn,
		self.prevArrow, self.nextArrow,
	}

	for _, pnl in ipairs(order) do
		if (FlatContains(pnl, fx, fy)) then
			return pnl, "button"
		end
	end

	for _, slot in ipairs(self.slots or {}) do
		if (FlatContains(slot, fx, fy)) then
			return slot, "slot"
		end
	end
end

function PANEL:SetHoveredTarget(target)
	if (self._hoverTarget == target) then
		return
	end

	if (IsValid(self._hoverTarget)) then
		self._hoverTarget.hovered = false
	end

	self._hoverTarget = target

	if (IsValid(target) and !target.disabled) then
		target.hovered = true
		LocalPlayer():EmitSound("Helix.Rollover")
		self:SetCursor("hand")
	else
		self:SetCursor("arrow")
	end
end

function PANEL:PerformLayout(w, h)
	EnsureFonts()

	local needsScroll = self:NeedsScroll()
	local arrowW = math.max(36, ScreenScale(16))
	local arrowGap = math.max(6, ScreenScale(3))
	local sidePad = needsScroll and (arrowW + arrowGap) or 0

	-- Extra inset so barrel warp doesn't clip chrome off the screen edges.
	local marginX = math.floor(w * 0.12)
	local top = math.floor(h * 0.16)
	local titleH = math.max(28, ScreenScale(14))
	local footerH = math.max(36, ScreenScale(16))
	local footerY = h - math.floor(h * 0.14) - footerH
	local gap = math.max(8, ScreenScale(4))
	local rowW = w - marginX * 2
	local slotAreaX = marginX + sidePad
	local slotAreaW = rowW - sidePad * 2
	local visible = self:GetVisibleCount()
	local slotW = math.floor((slotAreaW - gap * math.max(0, visible - 1)) / math.max(visible, 1))
	local slotH = math.floor(h * 0.52)
	local rowY = top + titleH + math.max(10, ScreenScale(6))

	-- Title is drawn from flat rects; panel itself is only a layout marker.
	SetFlatRect(self.titleBar, marginX, top, rowW, titleH)
	self.titleBar:SetPos(marginX, top)
	self.titleBar:SetSize(0, 0) -- never paint as a real panel (avoids skin bleed)
	self.titleBar.Paint = function() end

	-- Marker only — must not be a fullscreen skinned panel.
	self.slotRow:SetPos(0, 0)
	self.slotRow:SetSize(0, 0)
	self.slotRow:SetMouseInputEnabled(false)
	self.slotRow.Paint = function() end

	-- Children stay at flat rects but do not receive mouse — parent maps barrel→flat.
	for i, slot in ipairs(self.slots) do
		if (IsValid(slot)) then
			if (slot:IsVisible()) then
				local sx = slotAreaX + (i - 1) * (slotW + gap)
				SetFlatRect(slot, sx, rowY, slotW, slotH)
				slot:SetSize(slotW, slotH)
				slot:SetPos(sx, rowY)
				slot:SetMouseInputEnabled(false)
			else
				slot._flatW = nil
			end
		end
	end

	local arrowH = math.min(slotH, ScreenScale(48))

	if (IsValid(self.prevArrow)) then
		SetFlatRect(self.prevArrow, marginX, rowY + (slotH - arrowH) * 0.5, arrowW, arrowH)
		self.prevArrow:SetSize(arrowW, arrowH)
		self.prevArrow:SetPos(marginX, rowY + (slotH - arrowH) * 0.5)
		self.prevArrow:SetMouseInputEnabled(false)
	end

	if (IsValid(self.nextArrow)) then
		SetFlatRect(self.nextArrow, marginX + rowW - arrowW, rowY + (slotH - arrowH) * 0.5, arrowW, arrowH)
		self.nextArrow:SetSize(arrowW, arrowH)
		self.nextArrow:SetPos(marginX + rowW - arrowW, rowY + (slotH - arrowH) * 0.5)
		self.nextArrow:SetMouseInputEnabled(false)
	end

	self:UpdateScrollArrows()

	local btnGap = gap
	local eraseVisible = self.eraseBtn:IsVisible()
	local btnCount = eraseVisible and 3 or 2
	local btnW = math.floor((rowW - btnGap * (btnCount - 1)) / btnCount)

	SetFlatRect(self.cancelBtn, marginX, footerY, btnW, footerH)
	self.cancelBtn:SetSize(btnW, footerH)
	self.cancelBtn:SetPos(marginX, footerY)
	self.cancelBtn:SetMouseInputEnabled(false)

	if (eraseVisible) then
		SetFlatRect(self.eraseBtn, marginX + btnW + btnGap, footerY, btnW, footerH)
		self.eraseBtn:SetSize(btnW, footerH)
		self.eraseBtn:SetPos(marginX + btnW + btnGap, footerY)
		self.eraseBtn:SetMouseInputEnabled(false)

		SetFlatRect(self.actionBtn, marginX + (btnW + btnGap) * 2, footerY, btnW, footerH)
		self.actionBtn:SetSize(btnW, footerH)
		self.actionBtn:SetPos(marginX + (btnW + btnGap) * 2, footerY)
		self.actionBtn:SetMouseInputEnabled(false)
	else
		self.eraseBtn._flatW = nil
		SetFlatRect(self.actionBtn, marginX + btnW + btnGap, footerY, btnW, footerH)
		self.actionBtn:SetSize(btnW, footerH)
		self.actionBtn:SetPos(marginX + btnW + btnGap, footerY)
		self.actionBtn:SetMouseInputEnabled(false)
	end
end

function PANEL:SuppressHelixLoad()
	local menu = self:GetMenu()

	if (!IsValid(menu) or !IsValid(menu.loadCharacterPanel)) then
		return
	end

	local helix = menu.loadCharacterPanel
	helix:SetVisible(false)
	helix:SetAlpha(0)
	helix:SetMouseInputEnabled(false)
	helix:SetKeyboardInputEnabled(false)

	if (IsValid(helix.carousel)) then
		helix.carousel:SetVisible(false)
		helix.carousel.Paint = function() end
	end

	if (IsValid(helix.characterList)) then
		helix.characterList:SetVisible(false)
	end
end

function PANEL:Think()
	if (!self:IsVisible()) then
		return
	end

	-- Same soft crawl as the main-menu plate.
	self.scanPhase = (RealTime() * 3.2) % 6
	self:SuppressHelixLoad()

	-- Hover via barrel→flat pick (children don't receive mouse).
	local mx, my = self:CursorPos()
	local fx, fy = CursorToFlat(self, mx, my)
	local target = self:HitTest(fx, fy)
	self:SetHoveredTarget(target)
end

function PANEL:OnMousePressed(code)
	if (code != MOUSE_LEFT) then
		return
	end

	local mx, my = self:CursorPos()
	local fx, fy = CursorToFlat(self, mx, my)
	local target, kind = self:HitTest(fx, fy)

	if (!IsValid(target)) then
		return
	end

	LocalPlayer():EmitSound("Helix.Press")

	if (kind == "slot") then
		local now = CurTime()
		local same = self._lastClickSlot == target and (now - (self._lastClickTime or 0)) < 0.35
		self._lastClickSlot = target
		self._lastClickTime = now

		if (target.OnSelected) then
			target:OnSelected()
		end

		if (same and target.character and target.OnLoadRequested) then
			target:OnLoadRequested()
		end

		return
	end

	if (target.disabled) then
		return
	end

	if (target.OnPressed) then
		target:OnPressed()
	end
end

local function PaintChildVisual(pnl)
	if (!IsValid(pnl) or !pnl:IsVisible() or !pnl.PaintVisual or !pnl._flatW) then
		return
	end

	pnl:PaintVisual(pnl._flatX, pnl._flatY, pnl._flatW, pnl._flatH)
end

function PANEL:Paint(w, h)
	EnsureFonts()

	local rt, rtMat = EnsureLoadRT(w, h)
	local mul = self.alphaMul or 1

	render.PushRenderTarget(rt)
	render.Clear(0, 0, 0, 255, true, true)
	cam.Start2D()
		surface.SetAlphaMultiplier(1)
		render.SetColorModulation(1, 1, 1)

		DrawPlusGrid(w, h)

		local title = self.titleBar

		if (IsValid(title) and title._flatW) then
			local tx, ty, tw, th = title._flatX, title._flatY, title._flatW, title._flatH

			surface.SetDrawColor(RED.r, RED.g, RED.b, 255)
			surface.DrawRect(tx, ty, tw, th)

			local spacing = math.max(2, math.floor(ScreenScale(1.2)))
			DrawSpaced("LOAD PROGRESS", "ixSignalisLoadTitle", tx + tw * 0.5, ty + (th - ScreenScale(10)) * 0.5, BLACK, spacing)
		end

		for _, slot in ipairs(self.slots or {}) do
			PaintChildVisual(slot)
		end

		PaintChildVisual(self.prevArrow)
		PaintChildVisual(self.nextArrow)
		PaintChildVisual(self.cancelBtn)
		PaintChildVisual(self.actionBtn)
		PaintChildVisual(self.eraseBtn)
	cam.End2D()

	-- Helix-quality busts into the depth RT (flat space), then CRT FX wraps them.
	render.ClearDepth()

	for _, slot in ipairs(self.slots or {}) do
		if (!IsValid(slot) or !slot:IsVisible() or !slot._thumbW or !slot.character) then
			continue
		end

		if (!IsValid(slot.previewEnt)) then
			continue
		end

		slot._previewLastPaint = DrawPreviewIntoRT(
			slot.previewEnt,
			slot._thumbX, slot._thumbY, slot._thumbW, slot._thumbH,
			slot._previewLastPaint,
			slot.selected
		)
	end

	cam.Start2D()
		-- Notices under load scanlines / barrel (Helix bar is covered by this plate).
		if (ix.signalisMenuFX and ix.signalisMenuFX.PaintNotice) then
			ix.signalisMenuFX.PaintNotice(w, h)
		end

		PaintLoadScanlines(w, h, self.scanPhase or 0)

		local steps = 8

		for i = 1, steps do
			local t = i / steps
			local insetX = w * 0.35 * t * t
			local insetY = h * 0.4 * t * t
			local alpha = math.floor(8 + 18 * t)

			surface.SetDrawColor(0, 0, 0, alpha)
			surface.DrawRect(0, 0, w, math.max(1, insetY))
			surface.DrawRect(0, h - insetY, w, math.max(1, insetY))
			surface.DrawRect(0, 0, math.max(1, insetX), h)
			surface.DrawRect(w - insetX, 0, math.max(1, insetX), h)
		end
	cam.End2D()
	render.PopRenderTarget()

	-- Opaque underlay so Helix blur / selection buttons can never bleed through.
	surface.SetDrawColor(0, 0, 0, math.floor(255 * mul))
	surface.DrawRect(0, 0, w, h)

	if (ix.signalisMenuFX and ix.signalisMenuFX.DrawBarrelledChromaticMaterial) then
		ix.signalisMenuFX.DrawBarrelledChromaticMaterial(rtMat, w, h, mul, LOAD_BARREL_K)
	elseif (ix.signalisMenuFX and ix.signalisMenuFX.DrawChromaticMaterial) then
		ix.signalisMenuFX.DrawChromaticMaterial(rtMat, w, h, mul)
	else
		surface.SetMaterial(rtMat)
		surface.SetDrawColor(255, 255, 255, math.floor(255 * mul))
		surface.DrawTexturedRect(0, 0, w, h)
	end
end

function PANEL:PaintOver(w, h)
end

vgui.Register("ixSignalisCharLoad", PANEL, "EditablePanel")

-- ============================================================================
-- INSTALL
-- ============================================================================

function ix.signalisMenuFX.InstallLoadMenu(menu)
	if (!IsValid(menu)) then
		return
	end

	if (IsValid(menu.signalisLoad)) then
		menu.signalisLoad:Remove()
	end

	-- Keep Helix panel for API hooks, but never show it.
	if (IsValid(menu.loadCharacterPanel)) then
		menu.loadCharacterPanel:SetVisible(false)
		menu.loadCharacterPanel.SlideUp = function(pnl, ...)
			-- Redirect Helix callers into our Signalis load UI.
			if (IsValid(menu.signalisLoad)) then
				menu.signalisLoad:Open()
			end
		end
		menu.loadCharacterPanel.SlideDown = function()
		end
		menu.loadCharacterPanel.OnCharacterDeleted = function(_, character)
			if (IsValid(menu.signalisLoad) and menu.signalisLoad:IsVisible()) then
				menu.signalisLoad:Populate()

				if (#ix.characters == 0) then
					menu.signalisLoad:CloseToMain()
				end
			end
		end
	end

	local load = vgui.Create("ixSignalisCharLoad", menu)
	menu.signalisLoad = load
end
