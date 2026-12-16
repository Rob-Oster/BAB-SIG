--[[
	Signalis dialogue-box chrome for Helix ixTooltip / entity info.
	Minimal HUD tooltips stay vanilla Helix. Accessibility options can strip CRT bits.
]]

ix.signalisMenuFX = ix.signalisMenuFX or {}

local WHITE = Color(248, 248, 244)
local PANEL = Color(22, 22, 24)
local MINIMAL_RADIAL = Material("helix/gui/radial-gradient.png")

local function EnsureColors()
	if (ix.signalisMenuFX.GetDialogueColors) then
		WHITE, PANEL = ix.signalisMenuFX.GetDialogueColors()
	end
end

local function Opt(key, default)
	if (!ix.option or !ix.option.Get) then
		return default
	end

	return ix.option.Get(key, default)
end

local function IsSolidTooltip()
	return Opt("solidHudTooltipBackground", false)
end

local function WantScanlines()
	return !Opt("disableTooltipScanlines", false)
end

local function WantBorders()
	return !Opt("disableTooltipBorders", false)
end

local function WantLightRows()
	return !Opt("disableLightenedTooltipRows", false)
end

local function FillAlpha(panel)
	if (IsSolidTooltip()) then
		return 255
	end

	local frac = IsValid(panel) and (panel.fraction or 1) or 1

	return math.floor(185 * frac)
end

local TOOLTIP_FRAME_THICK = 1

local function DrawFrameAroundFill(fx, fy, fw, fh, alpha)
	if (fw < 2 or fh < 2) then
		return TOOLTIP_FRAME_THICK
	end

	local thick = TOOLTIP_FRAME_THICK
	local wrap = math.min(20, math.max(4, math.floor(fh * 0.08)))
	local ox, oy = fx - thick, fy - thick
	local ow, oh = fw + thick * 2, fh + thick * 2
	local leg = thick + wrap

	surface.SetDrawColor(WHITE.r, WHITE.g, WHITE.b, math.floor((alpha or 255) * 0.95))
	surface.DrawRect(ox, oy, ow, thick)
	surface.DrawRect(ox, oy, thick, leg)
	surface.DrawRect(ox + ow - thick, oy, thick, leg)
	surface.DrawRect(ox, oy + oh - thick, ow, thick)
	surface.DrawRect(ox, oy + oh - leg, thick, leg)
	surface.DrawRect(ox + ow - thick, oy + oh - leg, thick, leg)

	return thick
end

local function DrawScanlines(x, y, width, height)
	if (!WantScanlines() or width < 1 or height < 1) then
		return
	end

	if (!ix.signalisMenuFX.EnsureScanlineMaterial and !ix.signalisMenuFX.PaintScanlines) then
		return
	end

	local phase = (CurTime() * 9) % 768
	local old = surface.GetAlphaMultiplier and surface.GetAlphaMultiplier() or 1
	local mat = ix.signalisMenuFX.EnsureScanlineMaterial and ix.signalisMenuFX.EnsureScanlineMaterial()

	if (surface.SetAlphaMultiplier) then
		surface.SetAlphaMultiplier(old)
	end

	if (mat) then
		local u1 = width / 1024
		local v0 = -phase / 768
		local v1 = (height - phase) / 768

		surface.SetMaterial(mat)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRectUV(x, y, width, height, 0, v0, u1, v1)
	elseif (ix.signalisMenuFX.PaintScanlines) then
		ix.signalisMenuFX.PaintScanlines(width, height, phase)
	end

	if (surface.SetAlphaMultiplier) then
		surface.SetAlphaMultiplier(old)
	end
end

local function StoreRowColor(panel, color)
	if (!color) then
		panel.backgroundColor = nil
		return
	end

	color = table.Copy(color)
	color.a = math.min(color.a or 255, 100)
	panel.backgroundColor = color
end

local function PaintHelixRowGradient(x, y, w, h, color)
	if (!color or w < 1 or h < 1) then
		return
	end

	local drawCol = Color(color.r, color.g, color.b, math.floor((color.a or 100) * 0.5))
	derma.SkinFunc("DrawImportantBackground", x, y, w, h, drawCol)
end

local function GetRowStripeIndex(panel)
	local tip = panel:GetParent()

	if (!IsValid(tip)) then
		return 0
	end

	local rows = {}

	for _, child in ipairs(tip:GetChildren()) do
		if (IsValid(child) and child.id != nil) then
			rows[#rows + 1] = child
		end
	end

	table.sort(rows, function(a, b)
		return (a:GetZPos() or 0) < (b:GetZPos() or 0)
	end)

	for i = 1, #rows do
		if (rows[i] == panel) then
			return i - 1
		end
	end

	return 0
end

local function StyleTooltipRow(panel)
	if (!IsValid(panel) or panel._signalisRowStyled) then
		return
	end

	-- Never restyle minimal-tooltip rows — keep Helix vanilla behavior.
	if (panel.bMinimal or panel.ClassName == "ixTooltipMinimalRow") then
		return
	end

	local tip = panel:GetParent()

	if (IsValid(tip) and (tip.bMinimal or tip.ClassName == "ixTooltipMinimal")) then
		return
	end

	panel._signalisRowStyled = true

	panel.PaintBackground = function(self, w, h)
		if (self.backgroundColor) then
			PaintHelixRowGradient(0, 0, w, h, self.backgroundColor)
			return
		end

		if (!WantLightRows() or GetRowStripeIndex(self) % 2 != 1) then
			return
		end

		EnsureColors()

		local parent = self:GetParent()
		local a = FillAlpha(IsValid(parent) and parent or self)

		surface.SetDrawColor(
			math.min(255, PANEL.r + 5),
			math.min(255, PANEL.g + 5),
			math.min(255, PANEL.b + 5),
			a
		)
		surface.DrawRect(0, 0, w, h)
	end

	panel.SetBackgroundColor = function(self, color)
		StoreRowColor(self, color)
	end

	panel.SetImportant = function(self)
		self:SetFont("ixSmallTitleFont")
		self:SetExpensiveShadow(1, color_black)
		self:SetBackgroundColor(ix.config.Get("color") or Color(200, 80, 50))
	end
end

local function GetFillRect(width, height)
	local thick = TOOLTIP_FRAME_THICK
	local fx, fy = thick, thick
	local fw, fh = width - thick * 2, height - thick * 2

	if (fw < 1 or fh < 1) then
		return 0, 0, width, height
	end

	return fx, fy, fw, fh
end

local function PaintChromeFill(panel, width, height, frac)
	EnsureColors()

	local fx, fy, fw, fh = GetFillRect(width, height)

	if (!IsSolidTooltip() and IsValid(panel) and ix.util and ix.util.DrawBlur) then
		ix.util.DrawBlur(panel, 1)
	end

	surface.SetDrawColor(PANEL.r, PANEL.g, PANEL.b, FillAlpha(panel))
	surface.DrawRect(fx, fy, fw, fh)
end

local function PaintChromeFrame(width, height, frac)
	if (!WantBorders()) then
		return
	end

	EnsureColors()
	frac = frac or 1

	local fx, fy, fw, fh = GetFillRect(width, height)
	DrawFrameAroundFill(fx, fy, fw, fh, math.floor(255 * frac))
end

local function PaintVanillaMinimalBackground(self, panel, width, height)
	surface.SetDrawColor(0, 0, 0, 150 * (IsValid(panel) and panel.fraction or 1))
	surface.SetMaterial(MINIMAL_RADIAL)
	surface.DrawTexturedRect(0, 0, width, height)
end

local function PatchTooltipSkin()
	local skin = derma.GetNamedSkin("helix")

	if (!skin) then
		return false
	end

	if (!skin._signalisVanillaPaintTooltipMinimalBackground) then
		local current = skin.PaintTooltipMinimalBackground

		-- Only keep it if it still looks like Helix vanilla (not our chrome fill).
		if (isfunction(current) and current != PaintChromeFill) then
			skin._signalisVanillaPaintTooltipMinimalBackground = current
		else
			skin._signalisVanillaPaintTooltipMinimalBackground = PaintVanillaMinimalBackground
		end
	end

	function skin:PaintTooltipBackground(panel, width, height)
		PaintChromeFill(panel, width, height, IsValid(panel) and panel.fraction or 1)
	end

	-- Stock Helix radial — required for "Minimal HUD tooltips".
	function skin:PaintTooltipMinimalBackground(panel, width, height)
		local vanilla = self._signalisVanillaPaintTooltipMinimalBackground

		if (isfunction(vanilla)) then
			return vanilla(self, panel, width, height)
		end

		PaintVanillaMinimalBackground(self, panel, width, height)
	end

	function skin:PaintEntityInfoBackground(panel, width, height)
		PaintChromeFill(panel, width, height, 1)
	end

	return true
end

local function ClampTooltipToScreen(panel, x, y)
	if (!IsValid(panel)) then
		return x, y
	end

	local w, h = panel:GetWide(), panel:GetTall()
	local margin = TOOLTIP_FRAME_THICK + 1

	x = math.Clamp(x, margin, math.max(margin, ScrW() - w - margin))
	y = math.Clamp(y, margin, math.max(margin, ScrH() - h - margin))

	return x, y
end

local function PatchTooltipPanel()
	local tip = vgui.GetControlTable("ixTooltip")

	if (!tip) then
		return
	end

	if (!tip._signalisVanillaInit) then
		tip._signalisVanillaInit = tip.Init
		tip._signalisVanillaAdd = tip.Add
		tip._signalisVanillaAddRow = tip.AddRow
		tip._signalisVanillaAddRowAfter = tip.AddRowAfter
		tip._signalisVanillaGetCursor = tip.GetCursorPosition
		tip._signalisVanillaPaint = tip.Paint
		tip._signalisVanillaPaintOver = tip.PaintOver
	end

	local oldInit = tip._signalisVanillaInit

	tip.Init = function(self)
		if (isfunction(oldInit)) then
			oldInit(self)
		end

		EnsureColors()
		self:SetArrowColor(WHITE)
		self.bHideArrowWhenRaised = false
	end

	local oldAdd = tip._signalisVanillaAdd

	tip.Add = function(self, className, ...)
		local panel = oldAdd(self, className, ...)

		if (IsValid(panel) and className == "ixTooltipRow") then
			StyleTooltipRow(panel)
		end

		return panel
	end

	local oldAddRow = tip._signalisVanillaAddRow

	tip.AddRow = function(self, id)
		local panel = oldAddRow(self, id)
		StyleTooltipRow(panel)
		return panel
	end

	local oldAddRowAfter = tip._signalisVanillaAddRowAfter

	tip.AddRowAfter = function(self, after, id)
		local panel = oldAddRowAfter(self, after, id)
		StyleTooltipRow(panel)
		return panel
	end

	local oldGetCursor = tip._signalisVanillaGetCursor

	tip.GetCursorPosition = function(self)
		local x, y

		if (isfunction(oldGetCursor)) then
			x, y = oldGetCursor(self)
		else
			x, y = gui.MousePos()
		end

		return ClampTooltipToScreen(self, x, y)
	end

	tip.Paint = function(self, width, height)
		-- ixTooltipMinimal overrides Paint; if we somehow land here, stay vanilla.
		if (self.bMinimal or self.ClassName == "ixTooltipMinimal") then
			if (isfunction(tip._signalisVanillaPaint)) then
				return tip._signalisVanillaPaint(self, width, height)
			end
		end

		if (self.PaintUnder) then
			self:PaintUnder()
		end

		EnsureColors()
		self.arrowColor = WHITE
		self.bRaised = LocalPlayer().IsWepRaised and LocalPlayer():IsWepRaised() or false

		if (!self.bClosing and self.bEntity and IsValid(self.entity) and self.bArrowFollowEntity) then
			local entity = self.entity
			local position = select(1, entity:GetBonePosition(entity:LookupBone("ValveBiped.Bip01_Spine") or -1)) or
				entity:LocalToWorld(entity:OBBCenter())

			position = position:ToScreen()
			self.arrowX = math.Clamp(position.x, 0, ScrW())
			self.arrowY = math.Clamp(position.y, 0, ScrH())
		end

		local frac = self.fraction or 1
		local visW = math.max(1, width * frac)

		local bCentered = Opt("centeredHudTooltips", false) or Opt("minimalTooltips", false)

		if (bCentered) then
			self.bDrawArrow = false
		end

		if (self.bDrawArrow and !bCentered and !(self.bRaised and self.bHideArrowWhenRaised)) then
			local ax, ay = self:ScreenToLocal(self.arrowX or 0, self.arrowY or 0)

			DisableClipping(true)
				surface.SetDrawColor(WHITE.r, WHITE.g, WHITE.b, math.floor(230 * frac))
				surface.DrawLine(0, 0, ax * frac, ay * frac)
				local dot = math.max(2, math.floor(ScreenScale(1.2)))
				surface.DrawRect((ax * frac) - dot * 0.5, (ay * frac) - dot * 0.5, dot, dot)
			DisableClipping(false)
		end

		PaintChromeFill(self, visW, height, frac)

		local sx, sy = self:GetPos()

		render.SetScissorRect(sx, sy, sx + visW, sy + height, true)
			for _, v in ipairs(self:GetChildren()) do
				if (IsValid(v)) then
					v:SetPaintedManually(true)

					if (!v._signalisRowStyled and v.id != nil) then
						StyleTooltipRow(v)
					end

					v:PaintManual()
				end
			end
		render.SetScissorRect(0, 0, 0, 0, false)
	end

	tip.PaintOver = function(self, width, height)
		if (self.bMinimal or self.ClassName == "ixTooltipMinimal") then
			return
		end

		local frac = self.fraction or 1
		local visW = math.max(1, width * frac)

		PaintChromeFrame(visW, height, frac)
		DrawScanlines(0, 0, visW, height)
	end
end

local function PatchMinimalPanel()
	local tip = vgui.GetControlTable("ixTooltipMinimal")
	local row = vgui.GetControlTable("ixTooltipMinimalRow")

	if (!tip) then
		return
	end

	-- Full Helix vanilla reset. Parent ixTooltip patches must not leak through BaseClass
	-- or inherited PaintOver when "Minimal HUD tooltips" is enabled.
	tip.Init = function(self)
		self.bMinimal = true
		self:CreateAnimation(1, {
			index = 1,
			target = {fraction = 1},
			easing = "outQuint",
		})
		self:SetAlpha(255)
	end

	tip.Add = function(self, className, ...)
		-- Use Helix ixTooltip.Add (pre-Signalis), then undo PaintedManually like vanilla minimal.
		local parentTbl = vgui.GetControlTable("ixTooltip")
		local vanillaAdd = parentTbl and parentTbl._signalisVanillaAdd
		local panel

		if (isfunction(vanillaAdd)) then
			panel = vanillaAdd(self, className, ...)
		else
			panel = vgui.Create(className, self)
		end

		if (IsValid(panel)) then
			panel:SetPaintedManually(false)
		end

		return panel
	end

	tip.AddRow = function(self, id)
		local panel = self:Add("ixTooltipMinimalRow")
		panel.id = id
		panel:SetZPos(#self:GetChildren() * 10)
		return panel
	end

	tip.Paint = function(self, width, height)
		if (self.PaintUnder) then
			self:PaintUnder()
		end

		derma.SkinFunc("PaintTooltipMinimalBackground", self, width, height)
	end

	tip.Think = function()
	end

	-- Empty function (not nil) so we don't inherit Signalis ixTooltip.PaintOver.
	tip.PaintOver = function()
	end

	tip.SizeToContents = function(self)
		for _, v in ipairs(self:GetChildren()) do
			if (v.bNoMinimal) then
				v:Remove()
			end
		end

		local height, width = 0, 0

		for _, v in ipairs(self:GetChildren()) do
			if (IsValid(v)) then
				if (v:GetWide() > width) then
					width = v:GetWide()
				end

				height = height + v:GetTall()
			end
		end

		self:SetSize(width, height)
		-- Helix minimal placement: below center so the aimed thing stays visible.
		self:SetPos(ScrW() * 0.5 - self:GetWide() * 0.5, ScrH() * 0.5 + (self.mousePadding or 16))

		local children = self:GetChildren()

		table.sort(children, function(a, b)
			return (a:GetZPos() or 0) < (b:GetZPos() or 0)
		end)

		local i = 1
		local count = table.Count(children)

		for _, v in ipairs(children) do
			v.ixAlpha = v.ixAlpha or 0

			v:CreateAnimation((1 / math.max(count, 1)) * i, {
				easing = "inSine",
				target = {ixAlpha = 255},
				Think = function(_, panel)
					panel:SetAlpha(panel.ixAlpha)
				end
			})

			i = i + 1
		end
	end

	if (row) then
		row.Init = function(self)
			self.bMinimal = true
			self.ixAlpha = 0
			self:SetExpensiveShadow(1, color_black)
			self:SetContentAlignment(5)
		end

		row.SetImportant = function(self)
			self:SetFont("ixMinimalTitleFont")
			self:SetBackgroundColor(ix.config.Get("color"))
		end

		row.SetBackgroundColor = function(self, color)
			color = table.Copy(color)
			color.a = math.min(color.a or 255, 100)
			self:SetTextColor(color)
			self.backgroundColor = color
		end

		row.PaintBackground = function()
		end

		-- Clear any instance-style leftovers on the class table.
		row._signalisRowStyled = nil
	end
end

local function PatchEntityTipClamp()
	if (!ix.frameworkEdits or !ix.frameworkEdits.StabilizeEntityInfoTooltip) then
		return
	end

	if (ix.frameworkEdits._signalisTipClampPatched) then
		return
	end

	local old = ix.frameworkEdits.StabilizeEntityInfoTooltip

	ix.frameworkEdits.StabilizeEntityInfoTooltip = function(tooltip)
		old(tooltip)

		if (!IsValid(tooltip) or tooltip._signalisPosGuard) then
			return
		end

		-- Minimal tips use Helix placement; don't fight them.
		if (tooltip.bMinimal or tooltip.ClassName == "ixTooltipMinimal") then
			return
		end

		tooltip._signalisPosGuard = true
		local prevThink = tooltip.Think

		tooltip.Think = function(self)
			if (isfunction(prevThink)) then
				prevThink(self)
			end

			if (self.bClosing or self.bMinimal) then
				return
			end

			local x, y = self:GetPos()
			local nx, ny = ClampTooltipToScreen(self, x, y)

			if (nx != x or ny != y) then
				self:SetPos(nx, ny)
			end
		end
	end

	ix.frameworkEdits._signalisTipClampPatched = true
end

local function ApplyPatches()
	if (!PatchTooltipSkin()) then
		return
	end

	PatchTooltipPanel()
	PatchMinimalPanel()
	PatchEntityTipClamp()
end

hook.Add("LoadFonts", "ixSignalisTooltipStyle", function()
	timer.Simple(0, ApplyPatches)
end)

hook.Add("Initialized", "ixSignalisTooltipStyle", function()
	ApplyPatches()
end)

timer.Simple(1, ApplyPatches)

ApplyPatches()
