
function Schema:PopulateCharacterInfo(client, character, tooltip)
	if (client:IsRestricted()) then
		local panel = tooltip:AddRowAfter("name", "ziptie")
		panel:SetBackgroundColor(derma.GetColor("Warning", tooltip))
		panel:SetText(L("tiedUp"))
		panel:SizeToContents()

	elseif (client:GetNetVar("tying")) then
		local panel = tooltip:AddRowAfter("name", "ziptie")
		panel:SetBackgroundColor(derma.GetColor("Warning", tooltip))
		panel:SetText(L("beingTied"))
		panel:SizeToContents()

	elseif (client:GetNetVar("untying")) then
		local panel = tooltip:AddRowAfter("name", "ziptie")
		panel:SetBackgroundColor(derma.GetColor("Warning", tooltip))
		panel:SetText(L("beingUntied"))
		panel:SizeToContents()
	end

	-- Plugin `PopulateCharacterInfo` runs *before* this schema hook. Returning true below
	-- skips GM + leftover hook.Add callbacks, so extra look-at rows must be added here.
	hook.Run("PopulateCharacterLookInfo", client, character, tooltip)

	local descriptionLimit = math.Clamp(ix.config.Get("characterTooltipDescriptionMax") or 512, 1, 2048)
	local descriptionText = character:GetDescription()
	local descLen = descriptionText:utf8len()

	if (descLen > descriptionLimit) then
		if (descriptionLimit < 4) then
			descriptionText = descriptionText:utf8sub(1, descriptionLimit)
		else
			descriptionText = string.format("%s...", descriptionText:utf8sub(1, descriptionLimit - 3))
		end
	end

	if (descriptionText != "") then
		local description = tooltip:AddRow("description")
		description:SetMaxWidth(ScrW() * 0.25)
		description:SetText(descriptionText)
		description:SizeToContents()
	end

	-- Equipment line under the description (no background colour).
	hook.Run("PopulateCharacterWornInfo", client, character, tooltip)

	return true
end

function Schema:FinishChat()
	--netstream.Start("PlayerFinishChat")
end

function Schema:CanPlayerJoinClass(client, class, info)
	return false
end

local COLOR_BLACK_WHITE = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1.5,
	["$pp_colour_colour"] = 0,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0
}

function Schema:RenderScreenspaceEffects()
	local colorModify = {}
	colorModify["$pp_colour_colour"] = 0.9
	colorModify["$pp_colour_mulr"] = 0.07
	colorModify["$pp_colour_brightness"] = 0
	colorModify["$pp_colour_contrast"] = 1
	DrawColorModify(colorModify)
end

-- creates labels in the status screen
function Schema:CreateCharacterInfo(panel)
	if (LocalPlayer():Team() == FACTION_GESTALT) then
		panel.cid = panel:Add("ixListRow")
		panel.cid:SetList(panel.list)
		panel.cid:Dock(TOP)
		panel.cid:DockMargin(0, 0, 0, 8)
	end

	-- TODO
	if (LocalPlayer():Team() == FACTION_REPLIKA) then
		panel.cid = panel:Add("ixListRow")
		panel.cid:SetList(panel.list)
		panel.cid:Dock(TOP)
		panel.cid:DockMargin(0, 0, 0, 8)
	end
end

-- populates labels in the status screen
function Schema:UpdateCharacterInfo(panel)
	if (LocalPlayer():Team() == FACTION_GESTALT or LocalPlayer():Team() == FACTION_REPLIKA) then
		panel.cid:SetLabelText(L("citizenid"))
		panel.cid:SetText(string.format("##%s", LocalPlayer():GetCharacter():GetData("cid") or "UNKNOWN"))
		panel.cid:SizeToContents()
	end
end

function Schema:BuildBusinessMenu(panel)
	local bHasItems = false

	for k, _ in pairs(ix.item.list) do
		if (hook.Run("CanPlayerUseBusiness", LocalPlayer(), k) != false) then
			bHasItems = true
			break
		end
	end

	return bHasItems
end

function Schema:PopulateHelpMenu(tabs)
	tabs["voices"] = function(container)
		local classes = {}

		for k, v in pairs(Schema.voices.classes) do
			if (v.condition(LocalPlayer())) then
				classes[#classes + 1] = k
			end
		end

		if (#classes < 1) then
			local info = container:Add("DLabel")
			info:SetFont("ixSmallFont")
			info:SetText("You do not have access to any voice lines!")
			info:SetContentAlignment(5)
			info:SetTextColor(color_white)
			info:SetExpensiveShadow(1, color_black)
			info:Dock(TOP)
			info:DockMargin(0, 0, 0, 8)
			info:SizeToContents()
			info:SetTall(info:GetTall() + 16)

			info.Paint = function(_, width, height)
				surface.SetDrawColor(ColorAlpha(derma.GetColor("Error", info), 160))
				surface.DrawRect(0, 0, width, height)
			end

			return
		end

		table.sort(classes, function(a, b)
			return a < b
		end)

		for _, class in ipairs(classes) do
			local category = container:Add("Panel")
			category:Dock(TOP)
			category:DockMargin(0, 0, 0, 8)
			category:DockPadding(8, 8, 8, 8)
			category.Paint = function(_, width, height)
				surface.SetDrawColor(Color(0, 0, 0, 66))
				surface.DrawRect(0, 0, width, height)
			end

			local categoryLabel = category:Add("DLabel")
			categoryLabel:SetFont("ixMediumLightFont")
			categoryLabel:SetText(class:upper())
			categoryLabel:Dock(FILL)
			categoryLabel:SetTextColor(color_white)
			categoryLabel:SetExpensiveShadow(1, color_black)
			categoryLabel:SizeToContents()
			category:SizeToChildren(true, true)

			for command, info in SortedPairs(self.voices.stored[class]) do
				local title = container:Add("DLabel")
				title:SetFont("ixMediumLightFont")
				title:SetText(command:upper())
				title:Dock(TOP)
				title:SetTextColor(ix.config.Get("color"))
				title:SetExpensiveShadow(1, color_black)
				title:SizeToContents()

				local description = container:Add("DLabel")
				description:SetFont("ixSmallFont")
				description:SetText(info.text)
				description:Dock(TOP)
				description:SetTextColor(color_white)
				description:SetExpensiveShadow(1, color_black)
				description:SetWrap(true)
				description:SetAutoStretchVertical(true)
				description:SizeToContents()
				description:DockMargin(0, 0, 0, 8)
			end
		end
	end
end

netstream.Hook("PlaySound", function(sound)
	surface.PlaySound(sound)
end)

-- ARC9 steals +menu_context (C) even when customize is locked for Helix guns,
-- which blocks the normal context menu / hotbar / party UI. Never eat C here.
local havenARC9ContextPatched = false

local function havenPatchARC9ContextBind()
	if (havenARC9ContextPatched) then
		return true
	end

	local pressHooks = hook.GetTable()["PlayerBindPress"]
	local old = pressHooks and pressHooks["ARC9_Binds"]

	if (!isfunction(old)) then
		return false
	end

	hook.Remove("PlayerBindPress", "ARC9_Binds")

	hook.Add("PlayerBindPress", "ARC9_Binds", function(ply, bind, pressed, code)
		if (bind == "+menu_context") then
			local wpn = IsValid(ply) and ply:GetActiveWeapon() or NULL

			-- Close customize if somehow open; never block Helix C-menu.
			if (IsValid(wpn) and wpn.ARC9 and wpn.GetCustomize and wpn:GetCustomize() and wpn.ToggleCustomize) then
				wpn:ToggleCustomize(false)
			end

			return
		end

		return old(ply, bind, pressed, code)
	end)

	havenARC9ContextPatched = true

	return true
end

hook.Add("InitPostEntity", "ixHavenARC9ContextMenu", function()
	-- ARC9 registers binds on load; retry a few times in case of load order.
	havenPatchARC9ContextBind()

	timer.Create("ixHavenARC9ContextMenuRetry", 1, 8, function()
		if (havenPatchARC9ContextBind()) then
			timer.Remove("ixHavenARC9ContextMenuRetry")
		end
	end)
end)
