PLUGIN.name = "Weight"
PLUGIN.author = "Vex"
PLUGIN.description = "Allows for weight to be added to items."

ix.weight = ix.weight or {}

ix.lang.AddTable("english", {
	optImperial = "Use Imperial units",
})

ix.config.Add("maxWeight", 20, "The maximum weight in Kilograms someone can carry in their inventory.", nil, {
	data = {min = 1, max = 100},
	category = "Weight"
})

ix.config.Add("maxOverWeight", 10, "The maximum amount of weight in Kilograms they can go over their weight limit, this should be less than maxWeight to prevent issues.", nil, {
	data = {min = 1, max = 100},
	category = "Weight"
})

ix.util.Include("sh_meta.lua")
ix.util.Include("sv_plugin.lua")

function ix.weight.WeightString(weight, imperial)
	if (imperial) then
		if (weight < 0.453592) then -- Filthy imperial system; Why do I allow their backwards thinking?
			return math.Round(weight * 35.274, 2).." oz"
		else
			return math.Round(weight * 2.20462, 2).." lbs"
		end
	else
		if (weight < 1) then -- The superior units of measurement.
			return math.Round(weight * 1000, 2).." g"
		else
			return math.Round(weight, 2).." kg"
		end
	end
end

function ix.weight.BaseWeight(character)
	local base = ix.config.Get("maxWeight", 30)

	if not character then
		return base
	end

	local className = character.vars and character.vars.class
	local class = (ix.class and ix.class.GetClass and className) and ix.class.GetClass(className) or nil

	if class and class.add_max_weight then
		base = base + class.add_max_weight
	end

	return base
end

function ix.weight.CanCarry(weight, carry, character) -- Calculate if you are able to carry something.
	local max = ix.weight.BaseWeight(character) + ix.config.Get("maxOverWeight", 20)



	return (weight + carry) <= max
end

if (CLIENT) then
	ix.option.Add("imperial", ix.type.bool, false, {
		category = "Weight"
	})

	local WEIGHT_BAR_SEGMENTS = 10
	local WEIGHT_BAR_GAP = 3
	local WEIGHT_BAR_HEIGHT = 24
	local WEIGHT_BAR_INSET_X = 4
	local WEIGHT_BAR_FONT = "ixWeightBarFont"
	local WEIGHT_FOOTER_TOP_GAP = 2
	local WEIGHT_LABEL_BAR_GAP = 2
	local WEIGHT_FOOTER_BOTTOM_PAD = 4
	local WEIGHT_BAR_OVER_COLOR = Color(100, 185, 255)
	local weightBarFontReady = false

	ix.weight.WEIGHT_BAR_OVER_COLOR = WEIGHT_BAR_OVER_COLOR

	local function GetInventoryBarWidth(panel)
		if (panel.gridW and panel.iconSize) then
			return panel.gridW * panel.iconSize, WEIGHT_BAR_INSET_X
		end

		local panelW = panel:GetWide()

		return panelW - WEIGHT_BAR_INSET_X * 2, WEIGHT_BAR_INSET_X
	end

	local function GetWeightLabelHeight()
		local font = weightBarFontReady and WEIGHT_BAR_FONT or "ixGenericFont"

		surface.SetFont(font)

		local _, textH = surface.GetTextSize("Ay")

		return math.max(textH + 4, 16)
	end

	local function PaintWeightLabel(pw, ph, carry, maxWeight)
		local imperial = ix.option.Get("imperial", false)
		local schemaColor = ix.config.Get("color")
		local carryColor = carry > maxWeight and WEIGHT_BAR_OVER_COLOR or schemaColor
		local carryText, maxText

		if (imperial) then
			carryText = math.Round(carry * 2.20462, 2) .. " lbs"
			maxText = math.Round(maxWeight * 2.20462, 2) .. " lbs"
		else
			carryText = math.Round(carry, 2) .. " kg"
			maxText = maxWeight .. " kg"
		end

		local sep = " / "
		local font = weightBarFontReady and WEIGHT_BAR_FONT or "ixGenericFont"

		surface.SetFont(font)

		local carryW = surface.GetTextSize(carryText)
		local sepW = surface.GetTextSize(sep)
		local maxW = surface.GetTextSize(maxText)
		local totalW = carryW + sepW + maxW
		local _, textH = surface.GetTextSize("Ay")
		local startX = math.max(0, math.floor((pw - totalW) * 0.5))
		local textY = math.max(0, math.floor((ph - textH) * 0.5))

		surface.SetTextColor(carryColor.r, carryColor.g, carryColor.b, carryColor.a)
		surface.SetTextPos(startX, textY)
		surface.DrawText(carryText)

		surface.SetTextColor(schemaColor.r, schemaColor.g, schemaColor.b, schemaColor.a)
		surface.SetTextPos(startX + carryW, textY)
		surface.DrawText(sep)
		surface.SetTextPos(startX + carryW + sepW, textY)
		surface.DrawText(maxText)
	end

	function ix.weight.PaintSegmentedBar(w, h, carry, maxWeight, schemaColor)
		maxWeight = math.max(maxWeight or 0, 0.001)
		schemaColor = schemaColor or ix.config.Get("color")

		local gap = WEIGHT_BAR_GAP
		local segments = WEIGHT_BAR_SEGMENTS
		local totalGap = gap * (segments - 1)
		local segW = math.floor((w - totalGap) / segments)
		local segH = h - 4
		local segY = 2
		local filled = math.Clamp(math.ceil((carry / maxWeight) * segments), 0, segments)
		local overSegments = 0

		if (carry > maxWeight) then
			overSegments = math.Clamp(math.ceil(((carry - maxWeight) / maxWeight) * segments), 1, segments)
			filled = segments
		end

		for i = 1, segments do
			local x = (i - 1) * (segW + gap)

			if (i <= filled) then
				local col = schemaColor

				if (overSegments > 0 and i <= overSegments) then
					col = WEIGHT_BAR_OVER_COLOR
				end

				surface.SetDrawColor(col)
				surface.DrawRect(x, segY, segW, segH)
			else
				surface.SetDrawColor(schemaColor)
				surface.DrawOutlinedRect(x, segY, segW, segH)
			end
		end
	end

	function ix.weight.BuildInventoryBar(panel, character)
		if (!IsValid(panel) or !character or !ix.weight.BaseWeight) then
			return
		end

		if (IsValid(panel._havenWeightLabel)) then
			panel._havenWeightLabel:Remove()
		end

		if (IsValid(panel._havenWeightBar)) then
			panel._havenWeightBar:Remove()
		end

		local maxWeight = ix.weight.BaseWeight(character)
		local labelHeight = GetWeightLabelHeight()
		local topPad = panel:GetPadding(2) or 5
		local gridBottom = topPad + panel.gridH * panel.iconSize
		local footerTop = gridBottom + WEIGHT_FOOTER_TOP_GAP
		local barW, barX = GetInventoryBarWidth(panel)
		local labelY = footerTop
		local barY = footerTop + labelHeight + WEIGHT_LABEL_BAR_GAP
		local requiredHeight = footerTop + labelHeight + WEIGHT_LABEL_BAR_GAP
			+ WEIGHT_BAR_HEIGHT + WEIGHT_FOOTER_BOTTOM_PAD

		panel:SetTall(requiredHeight)

		local labelPanel = panel:Add("DPanel")
		labelPanel:SetPos(barX, labelY)
		labelPanel:SetSize(barW, labelHeight)
		labelPanel:SetMouseInputEnabled(false)
		labelPanel.Paint = function(_, pw, ph)
			PaintWeightLabel(pw, ph, character:GetData("carry", 0), ix.weight.BaseWeight(character))
		end
		panel._havenWeightLabel = labelPanel

		local weightPanel = panel:Add("DPanel")
		weightPanel:SetPos(barX, barY)
		weightPanel:SetSize(barW, WEIGHT_BAR_HEIGHT)
		weightPanel:SetMouseInputEnabled(false)
		weightPanel.Paint = function(_, pw, ph)
			local carry = character:GetData("carry", 0)

			ix.weight.PaintSegmentedBar(pw, ph, carry, ix.weight.BaseWeight(character), ix.config.Get("color"))
		end
		panel._havenWeightBar = weightPanel

	end

	function ix.weight.RefreshOpenInventoryBar()
		local panel = ix.gui.inv1

		if (!IsValid(panel) or !panel.gridH or !panel.iconSize) then
			return
		end

		local client = LocalPlayer()

		if (!IsValid(client) or !client.GetCharacter) then
			return
		end

		local character = client:GetCharacter()

		if (!character) then
			return
		end

		ix.weight.BuildInventoryBar(panel, character)
	end

	hook.Add("CharacterLoaded", "ixWeightRefreshInventoryBar", function()
		timer.Simple(0.15, function()
			if (ix.haven and ix.haven.invShell and ix.haven.invShell.RequestInventoryTabSetup and IsValid(ix.gui.havenInventoryShell) and IsValid(ix.gui.inv1)) then
				ix.haven.invShell.RequestInventoryTabSetup({
					shell = ix.gui.havenInventoryShell,
					panel = ix.gui.inv1,
					character = LocalPlayer():GetCharacter(),
					container = ix.gui.havenInventoryShell.menuContainer,
				})
				return
			end

			ix.weight.RefreshOpenInventoryBar()
		end)
	end)

	function PLUGIN:LoadFonts(font)
		surface.CreateFont(WEIGHT_BAR_FONT, {
			font = font or "Roboto Th",
			size = math.max(ScreenScale(7), 11),
			extended = true,
			weight = 400,
		})

		weightBarFontReady = true
	end

	function PLUGIN:PopulateItemTooltip(tooltip, item)
		local weight = item:GetWeight()

		if (weight) then
			local row = tooltip:AddRowAfter("description", "weight")
			-- ixTooltip orders rows by ascending ZPos (smaller = higher on the tooltip). Forge often hides the
			-- stock "description" row, so anchoring only to description leaves weight at default Z (~description+1)
			-- and thermo rows (added later) sort below it. Anchor to the first valid row then jump past other hooks.
			local anchor = tooltip:GetRow("description")

			if (!IsValid(anchor)) then
				anchor = tooltip:GetRow("forgeDescription")
			end

			if (!IsValid(anchor)) then
				anchor = tooltip:GetRow("name")
			end

			if (IsValid(anchor) and row.SetZPos) then
				row:SetZPos(anchor:GetZPos() + 2000)
			end
			row:SetText(ix.weight.WeightString(weight, ix.option.Get("imperial", false)))
			row:SetExpensiveShadow(1, color_black)
			row:SizeToContents()
		end
	end

	-- Inventory tab layout is owned by the Haven equipment pane plugin.
	-- Weight only supplies BuildInventoryBar via ix.weight.BuildInventoryBar.
end
