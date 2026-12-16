if (!CLIENT) then
	return
end

ix.haven = ix.haven or {}
ix.haven.bars = ix.haven.bars or {}

local HB = ix.haven.bars
local rpg = ix.haven.rpg

HB.SLOT_HEALTH = 1
HB.SLOT_ARMOR = 2
HB.SLOT_STAMINA = 3
HB.SLOT_HUNGER = 4
HB.SLOT_THIRST = 5
HB.SLOT_EXTRA_MIN = 6

local staminaRegistered = false
local predictedStamina

local function calcStaminaOffset(client)
	if (rpg.ComputeHelixStaminaOffset) then
		local offset = rpg.ComputeHelixStaminaOffset(client)

		return hook.Run("AdjustStaminaOffset", client, offset) or offset
	end

	return 0
end

HB.UI_SCALE = 0.88

local MAT_GRAD_D = ix.util.GetMaterial("vgui/gradient-d")
local MAT_GRAD_U = ix.util.GetMaterial("vgui/gradient-u")
local HUD_FONT = "ixHavenHudBarFont"

local function hudScale()
	return math.Clamp(ScrH() / 1080, 0.72, 1.2) * (HB.UI_SCALE or 1)
end

local function havenHudFontSize()
	local size = math.max(math.floor(24 * hudScale() / (HB.UI_SCALE or 1)), 18)

	if (ix.accessibility and ix.accessibility.ScaleFontSize) then
		return ix.accessibility.ScaleFontSize(size)
	end

	return size
end

local STM_FRAC_EPS = 0.002
local BAR_LIFETIME = 5

local function optionBool(key, default)
	local value = ix.option.Get(key, default)

	return value == true or value == 1
end

local function shouldKeepBarVisible(info, bAlwaysShow)
	if (bAlwaysShow or info.visible) then
		return true
	end

	return hook.Run("ShouldBarDraw", info) == true
end

function HB.RefreshHudBars(forceLayout)
	if (IsValid(ix.gui.bars) and ix.gui.bars.UpdateBarStates) then
		ix.gui.bars:UpdateBarStates(forceLayout == true)
	end
end

local function countMountedHudBarPanels(manager)
	if (!IsValid(manager) or !manager.GetLayoutHosts) then
		return 0
	end

	local count = 0
	local seen = {}

	local function countPanel(panel)
		if (!IsValid(panel) or !panel.info or seen[panel]) then
			return
		end

		seen[panel] = true
		count = count + 1
	end

	for _, host in ipairs(manager:GetLayoutHosts()) do
		if (!IsValid(host)) then
			continue
		end

		for _, child in ipairs(host:GetChildren()) do
			countPanel(child)
		end
	end

	for _, child in ipairs(manager:GetChildren()) do
		countPanel(child)
	end

	return count
end

--- Remember the last sampled value so hiding a bar does not count as a change next frame.
local function rememberBarSample(panel, frac, info)
	if (info and info.identifier == "stm") then
		panel._havenLastBarFrac = frac
	else
		panel._havenLastBarPct = math.Round(frac * 100)
	end
end

--- Keep the visual fill position from when a bar was last shown (for smooth reveal lerps).
local function rememberRevealDisplay(panel)
	if (!IsValid(panel)) then
		return
	end

	panel._havenRevealDisplay = panel.display
end

local function restoreRevealDisplay(panel)
	if (!IsValid(panel)) then
		return
	end

	if (panel._havenRevealDisplay != nil) then
		panel.display = panel._havenRevealDisplay
	end

	panel._havenRevealDisplay = nil
end

--- True when `panel` is an active Haven HUD bar (not a stale Helix `ixInfoBar`).
local function isHavenHudBarPanel(panel)
	return IsValid(panel) and isfunction(panel.SetFraction)
end

--- Refresh the 5s show window when the value meaningfully changes.
local function barFractionChanged(panel, frac, info)
	if (info and info.identifier == "stm") then
		local prev = panel._havenLastBarFrac

		if (prev == nil or math.abs(prev - frac) > STM_FRAC_EPS) then
			panel._havenLastBarFrac = frac
			return true
		end

		return false
	end

	local pct = math.Round(frac * 100)
	local prev = panel._havenLastBarPct

	if (prev == nil or prev != pct) then
		panel._havenLastBarPct = pct
		return true
	end

	return false
end

local hudFontBuiltSize = 0
local hudFontBuiltFace = ""

local function havenHudFontFace()
	if (ix.accessibility and ix.accessibility.ResolveFonts) then
		local _, body = ix.accessibility.ResolveFonts(
			ix.config and ix.config.Get("font"),
			ix.config and ix.config.Get("genericFont")
		)

		if (isstring(body) and body != "") then
			return body
		end
	end

	return (ix.config and ix.config.Get("genericFont")) or "Roboto"
end

local function ensureHudFont(faceOverride)
	local size = havenHudFontSize()
	local face = faceOverride or havenHudFontFace()

	if (hudFontBuiltSize == size and hudFontBuiltFace == face) then
		return
	end

	hudFontBuiltSize = size
	hudFontBuiltFace = face

	surface.CreateFont(HUD_FONT, {
		font = face,
		size = size,
		extended = true,
		weight = 500,
		antialias = true,
	})
end

--- Force HUD bar font rebuild when Helix fonts / accessibility mode change.
function HB.LoadFonts(font, genericFont)
	hudFontBuiltSize = 0
	hudFontBuiltFace = ""

	-- Prefer the LoadFonts body face (already accessibility-resolved), else resolve here.
	local face = genericFont

	if (!isstring(face) or face == "") then
		face = havenHudFontFace()
	end

	ensureHudFont(face)
end

HB.SLOT_DEFS = {
	health = {
		slot = HB.SLOT_HEALTH,
		style = "animated",
		size = "small",
		color = Color(215, 58, 48),
		dimColor = Color(48, 18, 18, 220),
		title = "GESUNDHEIT",
		icon = "health",
		hideHeaderPercent = true,
		subtitle = function()
			return ""
		end,
	},
	armor = {
		slot = HB.SLOT_ARMOR,
		style = "solid",
		color = Color(108, 178, 228),
		dimColor = Color(16, 28, 42, 220),
		title = "PANZERUNG",
		icon = "armor",
		subtitle = function()
			local char = LocalPlayer():GetCharacter()

			if (!char) then
				return ""
			end

			local class = ix.class.list[char:GetClass()]

			if (class and class.name) then
				return string.upper(tostring(class.name))
			end

			return ""
		end,
	},
	stm = {
		slot = HB.SLOT_STAMINA,
		style = "animated",
		size = "large",
		color = Color(228, 198, 52),
		dimColor = Color(22, 20, 6, 235),
		title = "AUSDAUER",
		icon = "stamina",
		subtitle = function()
			return ""
		end,
	},
	hunger = {
		slot = HB.SLOT_HUNGER,
		style = "solid",
		color = Color(118, 152, 58),
		dimColor = Color(24, 30, 14, 220),
		title = "SÄTTIGUNG",
		icon = "hunger",
		subtitle = function()
			return ""
		end,
	},
	thirst = {
		slot = HB.SLOT_THIRST,
		style = "solid",
		color = Color(52, 188, 210),
		dimColor = Color(12, 32, 38, 220),
		title = "DURST",
		icon = "thirst",
		subtitle = function()
			return ""
		end,
	},
}

HB.EXTRA_STYLE = {
	style = "solid",
	color = Color(160, 168, 180),
	dimColor = Color(28, 30, 36, 220),
	title = "STATUS",
	icon = "generic",
	subtitle = function()
		return ""
	end,
}

HB.nextExtraSlot = HB.SLOT_EXTRA_MIN

function HB.GetSlotDef(identifier, priority)
	if (isstring(identifier) and HB.SLOT_DEFS[identifier]) then
		return HB.SLOT_DEFS[identifier]
	end

	local extra = table.Copy(HB.EXTRA_STYLE)
	local slot = tonumber(priority)

	if (!slot or slot < HB.SLOT_EXTRA_MIN) then
		slot = HB.nextExtraSlot
		HB.nextExtraSlot = HB.nextExtraSlot + 1
	end

	extra.slot = slot
	extra.title = isstring(identifier) and string.upper(identifier) or "STATUS"

	return extra
end

function HB.AssignBarPriority(identifier, priority)
	local def = HB.GetSlotDef(identifier, priority)

	return def.slot
end

--- Register or override a HUD bar slot (priority 1-5 reserved; 6+ stacks below).
function HB.RegisterSlot(identifier, def)
	if (!isstring(identifier) or identifier == "" or !istable(def)) then
		return
	end

	def.slot = tonumber(def.slot)
	HB.SLOT_DEFS[identifier] = def
end

--- @return number fraction 0-1
--- @return string|nil subtitle override from GetValue second return
function HB.ResolveBarValue(info)
	if (!info or !isfunction(info.GetValue) or !IsValid(LocalPlayer())) then
		return false
	end

	local ok, a, b = pcall(info.GetValue)

	if (!ok or a == false) then
		return false
	end

	return math.Clamp(tonumber(a) or 0, 0, 1), isstring(b) and b or nil
end

local function staminaMaximum()
	local client = LocalPlayer()

	if (!IsValid(client)) then
		return 100
	end

	local character = client:GetCharacter()

	if (character and rpg.ClassStaminaMaximum) then
		return rpg.ClassStaminaMaximum(character)
	end

	return 100
end

local function registerStaminaBar()
	if (staminaRegistered or !ix.plugin.Get("stamina")) then
		return
	end

	if (ix.bar.Get("stm")) then
		staminaRegistered = true
		return
	end

	staminaRegistered = true
	ix.bar.Add(function()
		local client = LocalPlayer()

		if (!IsValid(client) or !client:GetCharacter()) then
			return false
		end

		local max = staminaMaximum()

		if (max <= 0) then
			return 0
		end

		local server = tonumber(client:GetLocalVar("stm", max)) or max

		if (predictedStamina == nil) then
			predictedStamina = server
		end

		local offset = calcStaminaOffset(client)
		local current

		-- Drain: never show above server (authoritative). Regen: follow per-frame prediction
		-- (server only ticks every 0.25s; capping to server made regen look stepped).
		if (offset < 0) then
			current = math.min(predictedStamina, server)
		else
			current = math.Clamp(predictedStamina, 0, max)
		end

		return math.Clamp(current / max, 0, 1)
	end, HB.SLOT_DEFS.stm.color, HB.SLOT_STAMINA, "stm")
end

local function darken(col, factor)
	factor = factor or 0.55

	return Color(
		math.floor(col.r * factor),
		math.floor(col.g * factor),
		math.floor(col.b * factor),
		col.a or 255
	)
end

local function lighten(col, add)
	add = add or 28

	return Color(
		math.min(col.r + add, 255),
		math.min(col.g + add, 255),
		math.min(col.b + add, 255),
		col.a or 255
	)
end

local function paintGradientBox(x, y, w, h, baseCol, topCol)
	if (w <= 0 or h <= 0) then
		return
	end

	surface.SetDrawColor(baseCol)
	surface.DrawRect(x, y, w, h)

	if (MAT_GRAD_U) then
		surface.SetMaterial(MAT_GRAD_U)
		surface.SetDrawColor(topCol.r, topCol.g, topCol.b, topCol.a or 160)
		surface.DrawTexturedRect(x, y, w, h)
	end
end

local function paintBarTrack(x, y, w, h, dimCol, animated)
	local base = dimCol
	local top = lighten(Color(dimCol.r, dimCol.g, dimCol.b, dimCol.a or 220), animated and 22 or 14)

	paintGradientBox(x, y, w, h, base, top)

	surface.SetDrawColor(0, 0, 0, 50)
	surface.DrawOutlinedRect(x, y, w, h, 1)
end

local function paintSolidFill(x, y, w, h, frac, col, dimCol)
	paintBarTrack(x, y, w, h, dimCol, false)

	local fillW = math.floor(w * frac)

	if (fillW <= 0) then
		return
	end

	paintGradientBox(x, y, fillW, h, darken(col, 0.45), lighten(col, 18))

	if (MAT_GRAD_D) then
		surface.SetMaterial(MAT_GRAD_D)
		surface.SetDrawColor(0, 0, 0, 35)
		surface.DrawTexturedRect(x, y, fillW, h)
	end
end

local function paintAnimatedFill(x, y, w, h, frac, col, dimCol, large)
	paintBarTrack(x, y, w, h, dimCol, true)

	local fillW = math.max(2, math.floor(w * frac))

	if (fillW <= 0) then
		return
	end

	paintGradientBox(x, y, fillW, h, darken(col, large and 0.38 or 0.42), lighten(col, large and 32 or 22))

	local t = CurTime() * (large and 4.5 or 5.5)
	local mid = y + h * 0.5
	local amp = h * (large and 0.28 or 0.2)
	local waveCol = lighten(col, large and 55 or 40)

	surface.SetDrawColor(waveCol.r, waveCol.g, waveCol.b, large and 220 or 190)

	for px = 4, fillW - 4, large and 3 or 4 do
		local wy = mid + math.sin((px / 12) + t) * amp
		surface.DrawRect(x + px, wy, large and 3 or 2, 2)
	end

	if (large and fillW > 14) then
		local tip = math.floor(6 * hudScale())

		surface.SetDrawColor(col.r, col.g, col.b, 255)
		surface.DrawPoly({
			{x = x + fillW, y = mid},
			{x = x + fillW + tip, y = y},
			{x = x + fillW + tip, y = y + h},
		})
	end
end

local PANEL = {}

function PANEL:Init()
	self.fraction = 0
	self.display = 0
	self.lifetime = 0
	self.barText = ""
end

function PANEL:SetFraction(value)
	self.fraction = math.Clamp(tonumber(value) or 0, 0, 1)
end

function PANEL:GetFraction()
	return self.fraction
end

--- Helix `ixInfoBarManager` expects `GetID`; avoids errors if a Haven bar ends up on the core manager.
function PANEL:GetID()
	if (self.info and self.info.index) then
		return self.info.index
	end

	return 0
end

--- Helix `ixInfoBarManager:Sort` expects `GetPriority` on entries in `self.bars`.
function PANEL:GetPriority()
	if (self.info and self.info.priority) then
		return self.info.priority
	end

	if (self.def and self.def.slot) then
		return self.def.slot
	end

	return 0
end

function PANEL:SetID(index)
	if (self.info) then
		self.info.index = index
	end
end

function PANEL:SetBarText(text)
	self.barText = text or ""
end

function PANEL:SetLifetime(value)
	self.lifetime = value
end

function PANEL:GetLifetime()
	return self.lifetime
end

function PANEL:SetBarInfo(info, def)
	self.info = info
	self.def = def
end

function PANEL:Think()
	if (optionBool("alwaysShowBars", false)) then
		self.display = self.fraction
	else
		local rate = 10

		-- Stamina regen: fraction updates smoothly; slightly faster fill catch-up.
		if (self.def and self.def.slot == HB.SLOT_STAMINA and self.fraction > self.display + 0.001) then
			rate = 18
		end

		self.display = Lerp(FrameTime() * rate, self.display, self.fraction)
	end

	self.display = math.Clamp(self.display, 0, 1)
end

function PANEL:Paint(w, h)
	-- Orphan copies can keep the same `info` after remounting; only the active panel may draw.
	if (self.info and IsValid(self.info.panel) and self.info.panel != self) then
		return
	end

	local def = self.def or HB.EXTRA_STYLE
	local col = def.color or color_white
	local dim = def.dimColor or Color(20, 20, 24, 220)
	local scale = hudScale() / (HB.UI_SCALE or 1)
	local pad = math.floor(5 * scale)
	local frac = math.Clamp(self.display, 0, 1)
	local pctNum = (self.def and self.def.slot == HB.SLOT_STAMINA) and math.floor(frac * 100) or math.Round(frac * 100)
	local pct = string.format("%d%%", pctNum)
	local title = def.title or "STATUS"
	local sub = self.barText

	if (sub == "" and isfunction(def.subtitle)) then
		sub = def.subtitle(frac) or ""
	end

	local barH = def.style == "animated"
		and (def.size == "large" and math.floor(22 * scale) or math.floor(14 * scale))
		or math.floor(12 * scale)
	local headerY = pad
	local headerH = math.floor(16 * scale)
	local barY = headerY + headerH + math.floor(7 * scale)
	local barX = pad
	local barW = w - pad * 2
	local rightX = w - pad
	local subCol = Color(168, 174, 186)

	surface.SetDrawColor(8, 10, 14, 200)
	surface.DrawRect(0, 0, w, h)

	surface.SetDrawColor(col.r, col.g, col.b, 90)
	surface.DrawOutlinedRect(0, 0, w, h, 1)

	-- Optional: set `iconMaterial` on slot defs when image icons are ready.
	if (def.iconMaterial) then
		local iconSize = math.floor(20 * scale)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.SetMaterial(def.iconMaterial)
		surface.DrawTexturedRect(barX, headerY, iconSize, iconSize)
		barX = barX + iconSize + math.floor(4 * scale)
		barW = w - barX - pad
	end

	surface.SetFont(HUD_FONT)

	barH = math.min(barH, math.max(0, h - barY - pad))

	if (barW > 0 and barH > 0) then
		local sx, sy = self:LocalToScreen(barX, barY)
		local ex, ey = self:LocalToScreen(barX + barW, barY + barH)

		render.SetScissorRect(sx, sy, ex, ey, true)

		if (def.style == "animated") then
			paintAnimatedFill(barX, barY, barW, barH, frac, col, dim, def.size == "large")
		else
			paintSolidFill(barX, barY, barW, barH, frac, col, dim)
		end

		render.SetScissorRect(0, 0, 0, 0, false)
	end

	local showPct = !def.hideHeaderPercent
	local pctW = 0
	local gap = math.floor(5 * scale)
	local textRight = rightX

	-- Header text drawn after the bar so pulses/waves cannot bleed behind it.
	if (showPct) then
		draw.SimpleText(pct, HUD_FONT, rightX, headerY, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		pctW = surface.GetTextSize(pct)
		textRight = rightX - pctW - gap
	end

	local titleW = surface.GetTextSize(title)

	draw.SimpleText(title, HUD_FONT, barX, headerY, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	if (sub != "") then
		local subX = barX + titleW + gap
		local subMaxW = math.max(8, textRight - subX)
		local subClip = sub

		if (surface.GetTextSize(sub) > subMaxW) then
			while (#subClip > 0 and surface.GetTextSize(subClip .. "…") > subMaxW) do
				subClip = subClip:sub(1, -2)
			end

			subClip = subClip .. "…"
		end

		draw.SimpleText(subClip, HUD_FONT, subX, headerY, subCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end

vgui.Register("ixHavenHudBar", PANEL, "Panel")

local MANAGER = {}

function MANAGER:Init()
	ensureHudFont()

	self:SetPos(math.floor(10 * hudScale()), math.floor(10 * hudScale()))
	self:ParentToHUD()
	self.padding = math.floor(6 * hudScale())
	self.scale = hudScale()
	self.rows = {}
	self.barPanels = {}
	self._havenLayoutKey = nil

	self:BuildLayout()
	self:SyncAllBars()
end

function MANAGER:GetLayoutWidth()
	return math.floor(ScrW() * 0.29)
end

function MANAGER:BuildLayout()
	local scale = self.scale
	local totalW = self:GetLayoutWidth()
	local halfW = math.floor((totalW - self.padding) * 0.5)
	local topH = math.floor(48 * scale)
	local staminaH = math.floor(58 * scale)
	local bottomH = math.floor(48 * scale)
	local extraH = math.floor(40 * scale)

	self:SetWide(totalW)

	self.topRow = self:Add("Panel")
	self.topRow:Dock(TOP)
	self.topRow:SetTall(topH)
	self.topRow:SetWide(totalW)

	self.topLeft = self.topRow:Add("Panel")
	self.topLeft:Dock(LEFT)
	self.topLeft:SetWide(halfW)
	self.topLeft:DockMargin(0, 0, self.padding, 0)

	self.topRight = self.topRow:Add("Panel")
	self.topRight:Dock(FILL)

	self.staminaRow = self:Add("Panel")
	self.staminaRow:Dock(TOP)
	self.staminaRow:SetTall(staminaH)
	self.staminaRow:DockMargin(0, self.padding, 0, 0)

	self.bottomRow = self:Add("Panel")
	self.bottomRow:Dock(TOP)
	self.bottomRow:SetTall(bottomH)
	self.bottomRow:DockMargin(0, self.padding, 0, 0)

	self.bottomLeft = self.bottomRow:Add("Panel")
	self.bottomLeft:Dock(LEFT)
	self.bottomLeft:SetWide(halfW)
	self.bottomLeft:DockMargin(0, 0, self.padding, 0)

	self.bottomRight = self.bottomRow:Add("Panel")
	self.bottomRight:Dock(FILL)

	self.extraRow = self:Add("Panel")
	self.extraRow:Dock(TOP)
	self.extraRow:SetTall(0)
	self.extraRow:DockMargin(0, self.padding, 0, 0)

	self._layout = {
		topH = topH,
		staminaH = staminaH,
		bottomH = bottomH,
		extraH = extraH,
	}
end

function MANAGER:GetHostForSlot(slot)
	if (slot == HB.SLOT_HEALTH) then
		return self.topLeft
	elseif (slot == HB.SLOT_ARMOR) then
		return self.topRight
	elseif (slot == HB.SLOT_STAMINA) then
		return self.staminaRow
	elseif (slot == HB.SLOT_HUNGER) then
		return self.bottomLeft
	elseif (slot == HB.SLOT_THIRST) then
		return self.bottomRight
	end

	return self.extraRow
end

function MANAGER:MountBar(panel, host)
	if (!IsValid(panel) or !IsValid(host)) then
		return
	end

	local def = panel.def
	local useTopDock = def and def.slot >= HB.SLOT_EXTRA_MIN

	if (panel:GetParent() == host and panel._havenMountedHost == host and panel._havenMountedDock == (useTopDock and "top" or "fill")) then
		return
	end

	panel:SetParent(host)
	panel:DockMargin(0, 0, 0, 0)

	if (useTopDock) then
		panel:Dock(TOP)
	else
		panel:Dock(FILL)
	end

	panel._havenMountedHost = host
	panel._havenMountedDock = useTopDock and "top" or "fill"
end

local function buildLayoutKey(visible, extraCount)
	local keys = {}

	for slot = HB.SLOT_HEALTH, HB.SLOT_THIRST do
		keys[#keys + 1] = IsValid(visible[slot]) and 1 or 0
	end

	keys[#keys + 1] = extraCount or 0

	return table.concat(keys, ".")
end

function MANAGER:ApplyDynamicLayout(visible)
	visible = visible or {}

	local hasHealth = visible[HB.SLOT_HEALTH]
	local hasArmor = visible[HB.SLOT_ARMOR]
	local hasStamina = visible[HB.SLOT_STAMINA]
	local hasHunger = visible[HB.SLOT_HUNGER]
	local hasThirst = visible[HB.SLOT_THIRST]
	local stmRelocated = hasStamina and !hasHealth and !hasArmor
	local topCount = (hasHealth and 1 or 0) + (hasArmor and 1 or 0) + (stmRelocated and 1 or 0)
	local bottomCount = (hasHunger and 1 or 0) + (hasThirst and 1 or 0)
	local showTop = topCount > 0
	local showStaminaRow = hasStamina and !stmRelocated
	local showBottom = bottomCount > 0
	local extraCount = 0

	for _, info in ipairs(ix.bar.list) do
		if (info.priority and info.priority >= HB.SLOT_EXTRA_MIN and IsValid(info.panel) and info.panel:IsVisible()) then
			extraCount = extraCount + 1
		end
	end

	local layoutKey = buildLayoutKey(visible, extraCount)

	if (self._havenLayoutKey == layoutKey) then
		return
	end

	self._havenLayoutKey = layoutKey

	self.topRow:SetVisible(showTop)
	self.staminaRow:SetVisible(showStaminaRow)
	self.bottomRow:SetVisible(showBottom)

	if (showTop) then
		if (stmRelocated) then
			self.topRow:SetTall(self._layout.staminaH)
			self.topLeft:SetVisible(false)
			self.topRight:SetVisible(false)
			self:MountBar(visible[HB.SLOT_STAMINA], self.topRow)
		elseif (topCount == 1) then
			self.topRow:SetTall(self._layout.topH)
			self.topLeft:SetVisible(false)
			self.topRight:SetVisible(false)

			local panel = hasHealth and visible[HB.SLOT_HEALTH] or visible[HB.SLOT_ARMOR]

			self:MountBar(panel, self.topRow)
		else
			self.topRow:SetTall(self._layout.topH)
			self.topLeft:SetVisible(hasHealth)
			self.topRight:SetVisible(hasArmor)

			if (hasHealth) then
				self:MountBar(visible[HB.SLOT_HEALTH], self.topLeft)
			end

			if (hasArmor) then
				self:MountBar(visible[HB.SLOT_ARMOR], self.topRight)
			end
		end
	end

	if (showStaminaRow) then
		self.staminaRow:SetTall(self._layout.staminaH)
		self:MountBar(visible[HB.SLOT_STAMINA], self.staminaRow)
	end

	if (showBottom) then
		if (bottomCount == 1) then
			self.bottomRow:SetTall(self._layout.bottomH)
			self.bottomLeft:SetVisible(false)
			self.bottomRight:SetVisible(false)

			local panel = hasHunger and visible[HB.SLOT_HUNGER] or visible[HB.SLOT_THIRST]

			self:MountBar(panel, self.bottomRow)
		else
			self.bottomRow:SetTall(self._layout.bottomH)
			self.bottomLeft:SetVisible(hasHunger)
			self.bottomRight:SetVisible(hasThirst)

			if (hasHunger) then
				self:MountBar(visible[HB.SLOT_HUNGER], self.bottomLeft)
			end

			if (hasThirst) then
				self:MountBar(visible[HB.SLOT_THIRST], self.bottomRight)
			end
		end
	end

	if (extraCount > 0) then
		self.extraRow:SetTall(self._layout.extraH * extraCount + self.padding * math.max(0, extraCount - 1))
		self.extraRow:SetVisible(true)
	else
		self.extraRow:SetTall(0)
		self.extraRow:SetVisible(false)
	end

	self._havenExtraCount = extraCount
	self:SizeToChildren(false, true)
end

function MANAGER:CreateBarPanel(info)
	self:RemoveBarPanelsForIdentifier(info.identifier)

	local def = HB.GetSlotDef(info.identifier, info.priority)
	local host = self:GetHostForSlot(def.slot)

	-- Parent on the manager until MountBar places the panel (avoids orphan copies on slot hosts).
	local panel = self:Add("ixHavenHudBar")
	panel:SetVisible(false)
	panel:SetSize(self:GetWide(), self._layout.bottomH)

	panel:SetBarInfo(info, def)
	panel:SetLifetime(CurTime() + BAR_LIFETIME)
	self:MountBar(panel, host)

	if (def.slot >= HB.SLOT_EXTRA_MIN) then
		panel:SetTall(self._layout.extraH)
		panel:DockMargin(0, 0, 0, self.padding)
	end

	info.panel = panel
	info.priority = def.slot
	info.havenDef = def

	self.barPanels[#self.barPanels + 1] = panel

	return panel
end

--- Replace stale Helix `ixInfoBar` refs left on `info.panel` after core recreates `ixInfoBarManager`.
function MANAGER:EnsureBarPanel(info)
	if (!info) then
		return nil
	end

	if (isHavenHudBarPanel(info.panel)) then
		return info.panel
	end

	if (IsValid(info.panel)) then
		self:RemoveBarPanel(info.panel)
	else
		info.panel = nil
	end

	return self:CreateBarPanel(info)
end

function MANAGER:RemoveBarPanel(panel)
	if (!IsValid(panel)) then
		return
	end

	for i, p in ipairs(self.barPanels) do
		if (p == panel) then
			table.remove(self.barPanels, i)
			break
		end
	end

	if (panel.info) then
		panel.info.panel = nil
	end

	panel:Remove()
end

function MANAGER:GetLayoutHosts()
	return {
		self.topRow,
		self.topLeft,
		self.topRight,
		self.staminaRow,
		self.bottomRow,
		self.bottomLeft,
		self.bottomRight,
		self.extraRow,
	}
end

function MANAGER:RemoveBarPanelsForIdentifier(identifier)
	if (!isstring(identifier) or identifier == "") then
		return
	end

	local function removeMatch(panel)
		if (IsValid(panel) and panel.info and panel.info.identifier == identifier) then
			self:RemoveBarPanel(panel)
		end
	end

	for _, host in ipairs(self:GetLayoutHosts()) do
		if (!IsValid(host)) then
			continue
		end

		for _, child in ipairs(host:GetChildren()) do
			removeMatch(child)
		end
	end

	for _, child in ipairs(self:GetChildren()) do
		removeMatch(child)
	end
end

--- Remove every Haven HUD bar panel from layout hosts (including orphans not tracked in barPanels).
function MANAGER:RemoveAllBarPanels()
	for i = #self.barPanels, 1, -1 do
		local panel = self.barPanels[i]

		if (IsValid(panel)) then
			self:RemoveBarPanel(panel)
		else
			table.remove(self.barPanels, i)
		end
	end

	for _, host in ipairs(self:GetLayoutHosts()) do
		if (!IsValid(host)) then
			continue
		end

		for _, child in ipairs(host:GetChildren()) do
			if (IsValid(child) and child.info) then
				self:RemoveBarPanel(child)
			end
		end
	end

	for _, child in ipairs(self:GetChildren()) do
		if (IsValid(child) and child.info) then
			self:RemoveBarPanel(child)
		end
	end

	for _, info in ipairs(ix.bar.list) do
		info.panel = nil
	end

	self.barPanels = {}
	self._havenLayoutKey = nil
end

function MANAGER:SyncAllBars()
	self:RemoveAllBarPanels()

	for _, info in ipairs(ix.bar.list) do
		self:CreateBarPanel(info)
	end
end

function MANAGER:OrganizeExtras()
	-- Extra row sizing is handled inside ApplyDynamicLayout when the layout key changes.
end

function MANAGER:PulseBarLifetimes()
	local curTime = CurTime() + BAR_LIFETIME

	for _, info in ipairs(ix.bar.list) do
		local panel = self:EnsureBarPanel(info)

		if (panel) then
			panel:SetLifetime(curTime)
			panel._havenLastBarPct = nil
			panel._havenLastBarFrac = nil
		end
	end

	self._havenLayoutKey = nil
end

function MANAGER:UpdateBarStates(forceLayout)
	if (!IsValid(LocalPlayer())) then
		return
	end

	local curTime = CurTime()
	local bShouldHide = hook.Run("ShouldHideBars")
	local bAlwaysShow = optionBool("alwaysShowBars", false)
	local visible = {}

	if (self._havenLastAlwaysShow != bAlwaysShow) then
		local wasAlwaysShow = self._havenLastAlwaysShow == true

		self._havenLastAlwaysShow = bAlwaysShow
		self._havenLayoutKey = nil

		if (wasAlwaysShow and !bAlwaysShow) then
			for _, info in ipairs(ix.bar.list) do
				local panel = self:EnsureBarPanel(info)

				if (panel) then
					local frac = select(1, HB.ResolveBarValue(info))

					if (frac != false) then
						rememberBarSample(panel, frac, info)
					end

					panel:SetLifetime(0)
					panel:SetVisible(false)
				end
			end

			self:ApplyDynamicLayout({})

			return
		end

		if (!wasAlwaysShow and bAlwaysShow) then
			for _, info in ipairs(ix.bar.list) do
				local panel = self:EnsureBarPanel(info)

				if (panel) then
					panel:SetLifetime(curTime + BAR_LIFETIME)
					panel._havenLastBarPct = nil
					panel._havenLastBarFrac = nil
				end
			end
		end
	end

	for _, info in ipairs(ix.bar.list) do
		local panel = self:EnsureBarPanel(info)

		if (!panel) then
			continue
		end

		local wasVisible = panel:IsVisible()
		local frac, barText = HB.ResolveBarValue(info)

		if (bShouldHide or frac == false) then
			panel:SetVisible(false)
			panel._havenLastBarPct = nil
			panel._havenLastBarFrac = nil
			panel._havenRevealDisplay = nil
			continue
		end

		local keepVisible = shouldKeepBarVisible(info, bAlwaysShow)

		if (keepVisible) then
			panel:SetLifetime(curTime + BAR_LIFETIME)
		elseif (barFractionChanged(panel, frac, info)) then
			panel:SetLifetime(curTime + BAR_LIFETIME)
		end

		if (panel:GetLifetime() < curTime and !keepVisible) then
			if (wasVisible) then
				rememberBarSample(panel, frac, info)
				rememberRevealDisplay(panel)
			end

			panel:SetVisible(false)
			continue
		end

		if (!wasVisible) then
			self._havenLayoutKey = nil

			if (!keepVisible and !bAlwaysShow) then
				restoreRevealDisplay(panel)
			end
		end

		panel:SetVisible(true)
		panel:SetFraction(frac)
		panel:SetBarText(barText or "")

		if (info.priority) then
			visible[info.priority] = panel
		end
	end

	if (forceLayout) then
		self._havenLayoutKey = nil
	end

	self:ApplyDynamicLayout(visible)
end

function MANAGER:Think()
	local menu = (IsValid(ix.gui.characterMenu) and !ix.gui.characterMenu:IsClosing()) and ix.gui.characterMenu
		or IsValid(ix.gui.menu) and ix.gui.menu
	local menuAlpha = menu and menu.currentAlpha

	if (menuAlpha == nil and menu) then
		menuAlpha = menu:GetAlpha()
	end

	local fraction = menu and 1 - (menuAlpha or 255) / 255 or 1

	self:SetAlpha(255 * fraction)

	if (fraction == 0) then
		return
	end

	self:UpdateBarStates(false)
end

--- Helix core calls `ix.gui.bars:AddBar` during `cl_bar.lua` load; forward to Haven panels.
function MANAGER:AddBar(index, color, priority)
	local info = ix.bar.list[index]

	if (!info) then
		return nil
	end

	info.color = color or info.color
	info.priority = HB.AssignBarPriority(info.identifier, priority or info.priority)

	if (IsValid(info.panel)) then
		self:RemoveBarPanel(info.panel)
	end

	info.panel = self:CreateBarPanel(info)

	return info.panel
end

--- Drop-in for default `ixInfoBarManager:RemoveBar` when something removes by panel ref.
function MANAGER:RemoveBar(panel)
	self:RemoveBarPanel(panel)
end

vgui.Register("ixHavenBarManager", MANAGER, "Panel")

function HB.EnsureAllBarPanels()
	if (!IsValid(ix.gui.bars) or !ix.gui.bars.CreateBarPanel) then
		return false
	end

	for _, info in ipairs(ix.bar.list) do
		local def = HB.GetSlotDef(info.identifier, info.priority)

		info.priority = def.slot
		info.color = def.color or info.color

		if (!isHavenHudBarPanel(info.panel)) then
			info.panel = ix.gui.bars:CreateBarPanel(info)
		end
	end

	ix.gui.bars._havenLayoutKey = nil

	return true
end

function HB.ReplaceManager()
	if (IsValid(ix.gui.bars)) then
		ix.gui.bars:Remove()
	end

	for _, info in ipairs(ix.bar.list) do
		if (IsValid(info.panel)) then
			info.panel:Remove()
		end

		info.panel = nil
		info.priority = HB.AssignBarPriority(info.identifier, info.priority)
	end

	HB.ResortBars()
	ix.gui.bars = vgui.Create("ixHavenBarManager")

	if (IsValid(ix.gui.bars) and ix.gui.bars.SyncAllBars) then
		ix.gui.bars:SyncAllBars()
	end
end

function HB.OnBarsContextReady()
	HB.PatchBarAdd()
	registerStaminaBar()
	HB.ResortBars()

	-- Hunger/thirst used to be forced always-visible; clear stale flags on existing entries.
	for _, info in ipairs(ix.bar.list) do
		if (info.identifier == "hunger" or info.identifier == "thirst") then
			info.visible = nil
		end
	end

	if (!IsValid(ix.gui.bars) or !ix.gui.bars.CreateBarPanel) then
		HB.ReplaceManager()
	elseif (ix.gui.bars.SyncAllBars) then
		local missingPanel = false

		for _, info in ipairs(ix.bar.list) do
			if (!isHavenHudBarPanel(info.panel)) then
				missingPanel = true
				break
			end
		end

		if (missingPanel or countMountedHudBarPanels(ix.gui.bars) > #ix.bar.list) then
			ix.gui.bars:SyncAllBars()
		else
			HB.EnsureAllBarPanels()
		end
	end

	if (!IsValid(LocalPlayer())) then
		return
	end

	if (IsValid(ix.gui.bars)) then
		if (ix.gui.bars.PulseBarLifetimes) then
			ix.gui.bars:PulseBarLifetimes()
		end

		if (ix.gui.bars.UpdateBarStates) then
			ix.gui.bars:UpdateBarStates(true)
		end
	end
end

function HB.ResortBars()
	table.sort(ix.bar.list, function(a, b)
		return (a.priority or 99) < (b.priority or 99)
	end)

	for i, info in ipairs(ix.bar.list) do
		info.index = i
	end
end

function HB.PatchBarAdd()
	function ix.bar.Add(getValue, color, priority, identifier)
		if (identifier) then
			ix.bar.Remove(identifier)
		end

		local def = HB.GetSlotDef(identifier, priority)
		priority = def.slot
		color = def.color or color

		local index = #ix.bar.list + 1
		local info = {
			index = index,
			color = color,
			priority = priority,
			GetValue = getValue,
			identifier = identifier,
			panel = nil,
		}

		ix.bar.list[index] = info
		HB.ResortBars()

		if (IsValid(ix.gui.bars) and ix.gui.bars.CreateBarPanel) then
			info.panel = ix.gui.bars:CreateBarPanel(info)
			ix.gui.bars._havenLayoutKey = nil
		end

		return priority
	end

	function ix.bar.Remove(identifier)
		local bar = ix.bar.Get(identifier)

		if (!bar) then
			return
		end

		if (IsValid(ix.gui.bars) and ix.gui.bars.RemoveBarPanel) then
			ix.gui.bars:RemoveBarPanel(bar.panel)
		end

		for i, v in ipairs(ix.bar.list) do
			if (v == bar) then
				table.remove(ix.bar.list, i)
				break
			end
		end

		HB.ResortBars()
	end
end

HB.PatchBarAdd()

local function isInfoBarPanel(panel)
	return IsValid(panel) and isfunction(panel.GetID) and isfunction(panel.GetPriority)
end

local function havenHudBarsActive()
	return ix.plugin and ix.plugin.Get and ix.plugin.Get("havensrpgsystem") != nil
end

local takeoverQueued = false

--- One-shot swap to Haven manager after Helix recreates stock `ixInfoBarManager` (lua refresh / resolution).
function HB.QueueTakeover()
	if (!havenHudBarsActive() or takeoverQueued) then
		return
	end

	if (IsValid(ix.gui.bars) and ix.gui.bars:GetClassName() == "ixHavenBarManager") then
		return
	end

	takeoverQueued = true

	timer.Simple(0, function()
		takeoverQueued = false

		if (!havenHudBarsActive()) then
			return
		end

		if (IsValid(ix.gui.bars) and ix.gui.bars:GetClassName() == "ixHavenBarManager") then
			return
		end

		HB.TakeOverBars()
	end)
end

--- Harden Helix `ixInfoBarManager` (Helix re-registers this panel on lua refresh and restores vanilla Think).
function HB.PatchInfoBarManager()
	local infoMgr = vgui.GetControlTable("ixInfoBarManager")

	if (!infoMgr) then
		return
	end

	function infoMgr:PruneInvalidBars()
		if (!istable(self.bars)) then
			self.bars = {}
			return
		end

		for i = #self.bars, 1, -1 do
			if (!isInfoBarPanel(self.bars[i])) then
				if (IsValid(self.bars[i])) then
					self.bars[i]:Remove()
				end

				table.remove(self.bars, i)
			end
		end
	end

	function infoMgr:Sort()
		self:PruneInvalidBars()

		table.sort(self.bars, function(a, b)
			if (!isInfoBarPanel(a) or !isInfoBarPanel(b)) then
				return false
			end

			return (a:GetPriority() or 0) < (b:GetPriority() or 0)
		end)
	end

	function infoMgr:AddBar(index, color, priority)
		if (!IsValid(ix.gui.bars) or ix.gui.bars != self) then
			return nil
		end

		if (isfunction(ix.gui.bars.CreateBarPanel)) then
			return nil
		end

		local panel = self:Add("ixInfoBar")

		if (!isInfoBarPanel(panel)) then
			if (IsValid(panel)) then
				panel:Remove()
			end

			return nil
		end

		panel:SetSize(self:GetWide(), BAR_HEIGHT)
		panel:SetVisible(false)
		panel:SetID(index)
		panel:SetColor(color)
		panel:SetPriority(priority)

		self.bars[#self.bars + 1] = panel
		self:Sort()

		return panel
	end

	function infoMgr:Init()
		self:SetSize(ScrW() * 0.35, ScrH())
		self:SetPos(4, 4)
		self:ParentToHUD()

		self.bars = {}
		self.padding = 2

		if (havenHudBarsActive()) then
			HB.QueueTakeover()
			return
		end

		for _, v in ipairs(ix.bar.list) do
			local panel = self:AddBar(v.index, v.color, v.priority)

			if (isInfoBarPanel(panel)) then
				v.panel = panel
			else
				v.panel = nil
			end
		end
	end

	function infoMgr:Think()
		if (havenHudBarsActive() and ix.gui.bars == self and self:GetClassName() == "ixInfoBarManager") then
			HB.QueueTakeover()
			return
		end

		if (ix.gui.bars != self) then
			return
		end

		local menu = (IsValid(ix.gui.characterMenu) and !ix.gui.characterMenu:IsClosing()) and ix.gui.characterMenu
			or IsValid(ix.gui.menu) and ix.gui.menu
		local menuAlpha = menu and menu.currentAlpha

		if (menuAlpha == nil and menu) then
			menuAlpha = menu:GetAlpha()
		end

		local fraction = menu and 1 - (menuAlpha or 255) / 255 or 1

		self:SetAlpha(255 * fraction)

		if (fraction == 0) then
			return
		end

		self:PruneInvalidBars()

		local curTime = CurTime()
		local bShouldHide = hook.Run("ShouldHideBars")
		local bAlwaysShow = ix.option.Get("alwaysShowBars", false)

		for _, v in ipairs(self.bars) do
			if (!isInfoBarPanel(v)) then
				continue
			end

			local barIndex = v:GetID()
			local info = ix.bar.list[barIndex]

			if (!info or !isfunction(info.GetValue)) then
				continue
			end

			local realValue, barText = info.GetValue()

			if (bShouldHide or realValue == false) then
				v:SetVisible(false)
				continue
			end

			if (isfunction(v.GetDelta) and v:GetDelta() != realValue) then
				v:SetLifetime(curTime + 5)
			end

			if (isfunction(v.GetLifetime) and v:GetLifetime() < curTime and !info.visible and !bAlwaysShow and hook.Run("ShouldBarDraw", info) != true) then
				v:SetVisible(false)
				continue
			end

			v:SetVisible(true)

			if (isfunction(v.SetValue)) then
				v:SetValue(realValue)
			end

			if (isfunction(v.SetText)) then
				v:SetText(isstring(barText) and barText or "")
			end
		end

		if (isfunction(self.Organize)) then
			self:Organize()
		end
	end
end

--- Replace Helix default bar manager and rebuild Haven panels (safe after plugins + `ixInfoBar` exist).
function HB.TakeOverBars()
	if (!havenHudBarsActive()) then
		return
	end

	HB.PatchBarAdd()
	HB.PatchInfoBarManager()

	if (IsValid(ix.gui.bars) and ix.gui.bars:GetClassName() != "ixHavenBarManager") then
		HB.ReplaceManager()
	end
end

-- Helix `core/libs/cl_bar.lua` registers default bars before `GM:Initialize`; take over once plugins load.
hook.Add("Initialize", "HavenRpgHudBarsPatchAdd", function()
	HB.PatchInfoBarManager()
	timer.Simple(0, HB.QueueTakeover)
end)

function HB.Bootstrap()
	HB.OnBarsContextReady()
end

hook.Add("LoadFonts", "HavenRpgHudBarsFont", function(font, genericFont)
	HB.LoadFonts(font, genericFont)
end)

hook.Add("InitPostEntity", "HavenRpgHudBars", function()
	ensureHudFont()
	timer.Simple(0, HB.Bootstrap)
end)

-- Helix `GM:InitPostEntity` recreates `ixInfoBarManager`; replace it on the next tick.
hook.Add("InitPostEntity", "HavenRpgHudBarsAfterCore", function()
	ensureHudFont()
	timer.Simple(0, function()
		HB.QueueTakeover()
		HB.OnBarsContextReady()
	end)
end, 1000)

hook.Add("InitializedPlugins", "HavenRpgHudBars", function()
	timer.Simple(0, HB.OnBarsContextReady)
	-- Some plugins register bars on the same frame after this hook.
	timer.Simple(0.25, HB.OnBarsContextReady)
end)

hook.Add("CharacterLoaded", "HavenRpgHudBars", function()
	timer.Simple(0, HB.OnBarsContextReady)
end)

hook.Add("PlayerLoadedCharacter", "HavenRpgHudBars", function(client)
	if (client == LocalPlayer()) then
		timer.Simple(0, HB.OnBarsContextReady)

	end
end)

hook.Add("PostPlayerSpawn", "HavenRpgHudBars", function(client)
	if (client == LocalPlayer()) then
		timer.Simple(0, HB.OnBarsContextReady)
	end
end)

hook.Add("Think", "HavenRpgStaminaBarPredict", function()
	if (!ix.plugin.Get("stamina")) then
		return
	end

	local client = LocalPlayer()

	if (!IsValid(client) or !client:GetCharacter()) then
		return
	end

	local max = staminaMaximum()
	local server = tonumber(client:GetLocalVar("stm", max)) or max

	if (predictedStamina == nil) then
		predictedStamina = server
	end

	local offset = calcStaminaOffset(client)

	if (offset != 0) then
		offset = math.Remap(FrameTime(), 0, 0.25, 0, offset)
		predictedStamina = math.Clamp(predictedStamina + offset, 0, max)
	end
end)

hook.Add("OnLocalVarSet", "HavenRpgStaminaBarSync", function(key, value)
	if (key != "stm") then
		return
	end

	value = tonumber(value)

	if (value == nil) then
		return
	end

	if (predictedStamina == nil) then
		predictedStamina = value
		return
	end

	local max = staminaMaximum()

	-- Server is authoritative when stamina drops; do not pull prediction back up to full.
	if (value < predictedStamina - 0.5) then
		predictedStamina = value
	elseif (math.abs(predictedStamina - value) > 8) then
		predictedStamina = math.Clamp(value, 0, max)
	elseif (value > predictedStamina + 0.5) then
		-- Regen tick from server: snap up if prediction lagged; never pull down while regaining.
		predictedStamina = math.min(math.max(predictedStamina, value), max)
	end
end)

hook.Add("PlayerLoadedCharacter", "HavenRpgStaminaBarReset", function(client)
	if (client != LocalPlayer()) then
		return
	end

	timer.Simple(0.35, function()
		if (!IsValid(client) or client != LocalPlayer()) then
			return
		end

		predictedStamina = tonumber(client:GetLocalVar("stm", staminaMaximum()))
	end)
end)

hook.Add("ScreenResolutionChanged", "HavenRpgHudBars", function()
	hudFontBuiltSize = 0
	ensureHudFont()
	timer.Simple(0, function()
		HB.QueueTakeover()
		HB.OnBarsContextReady()
	end)
end)

-- Helix `cl_bar.lua` footer can recreate stock manager after this file loads on lua refresh.
timer.Simple(0, function()
	if (!havenHudBarsActive()) then
		return
	end

	HB.PatchInfoBarManager()
	HB.QueueTakeover()
end)
