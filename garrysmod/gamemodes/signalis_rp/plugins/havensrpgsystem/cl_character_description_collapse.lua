if (!CLIENT) then return end

local rpg = ix.haven.rpg
local UI = ix.haven.rpgUI
local HEADER_TALL = 40
local ANIM_SPEED = 12

local PERSISTENT_ACTION_COLOR = Color(255, 140, 0)
local EMERGENT_ACTION_COLOR = Color(255, 0, 0)
local DETAILED_DESC_COLOR = Color(210, 214, 224)

local function getDetDescPlugin()
	return ix.plugin and ix.plugin.Get("detaileddescriptions") or nil
end

local function openPersistentPrompt()
	if (rpg.OpenActionPrompt) then
		rpg.OpenActionPrompt("set_persistent_action")
	end
end

local function openEmergentPrompt()
	if (rpg.OpenActionPrompt) then
		rpg.OpenActionPrompt("set_emergent_action")
	end
end

local function openDetailedDescriptionEditor()
	local det = getDetDescPlugin()

	if (det and det.OpenEditDetailedDescription) then
		det:OpenEditDetailedDescription()
	elseif (IsValid(LocalPlayer())) then
		ix.command.Send("CharDetDesc")
	end
end

local function runOrigSizeToContents(desc)
	if (!IsValid(desc)) then
		return
	end

	local fn = desc._havenOrigSizeToContents

	if (!fn) then
		return
	end

	if (desc._havenMeasuring) then
		return
	end

	desc._havenMeasuring = true
	fn(desc)
	desc._havenMeasuring = false
end

local function measureLabel(label, wrapWide)
	if (!IsValid(label) or !label:IsVisible()) then
		return 0
	end

	local padX = 16
	local w = math.max(120, (wrapWide or label:GetWide()) - padX)

	label:SetWide(w)
	label:SetTextInset(16, 4)
	label:SetWrap(true)
	label:SetAutoStretchVertical(true)
	label:SizeToContentsY()
	label:SetTall(label:GetTall() + 8)

	return label:GetTall()
end

local function measureDescription(desc, wrapWide)
	if (!IsValid(desc)) then
		return 0
	end

	local padX = 16
	local w = math.max(120, (wrapWide or desc:GetWide()) - padX)

	desc:SetWide(w)
	desc:SetTextInset(16, 8)
	desc.bWrap = false
	runOrigSizeToContents(desc)

	return desc:GetTall()
end

local function measureDescriptionBody(wrap)
	if (!IsValid(wrap) or !IsValid(wrap.contentBox)) then
		return 0
	end

	local height = 0

	for _, child in ipairs(wrap.contentBox:GetChildren()) do
		if (IsValid(child) and child:IsVisible()) then
			local _, top, _, bottom = child:GetDockMargin()
			height = height + child:GetTall() + top + bottom
		end
	end

	return math.max(height, 1)
end

local function styleActionLine(label, color, font)
	if (!IsValid(label)) then
		return
	end

	label:SetFont(font or "ixSf2eSmallBold")
	label:SetTextColor(color)
	label:SetContentAlignment(5)
	label:SetWrap(true)
	label:SetAutoStretchVertical(true)

	if (label.SetPaintBackground) then
		label:SetPaintBackground(false)
	end
end

local function styleDetailedLine(label, font)
	if (!IsValid(label)) then
		return
	end

	label:SetFont(font or "ixSf2eBody")
	label:SetTextColor(DETAILED_DESC_COLOR)
	label:SetContentAlignment(8)
	label:SetWrap(true)
	label:SetAutoStretchVertical(true)

	if (label.SetPaintBackground) then
		label:SetPaintBackground(false)
	end
end

local syncWrapBodyHeight

local function clearImageRow(wrap)
	if (!IsValid(wrap) or !IsValid(wrap.imageRow)) then
		return
	end

	if (IsValid(wrap.imageHost)) then
		wrap.imageHost:Remove()
		wrap.imageHost = nil
	end

	wrap.imageRow:Clear()
	wrap.imageRow:SetVisible(false)
	wrap.imageRow:SetTall(0)
	wrap.imageRow:DockMargin(0, 0, 0, 0)
end

local function syncDetailedDescription(wrap, character)
	if (!IsValid(wrap)) then
		return
	end

	local det = getDetDescPlugin()
	local text = ""
	local url = nil

	if (character) then
		text = character:GetData("textDetDescData", nil) or ""
		url = character:GetData("textDetDescDataURL", nil)
	end

	local showText = false

	if (det and det.IsDetailedDescriptionTextEmpty) then
		showText = !det:IsDetailedDescriptionTextEmpty(text)
	else
		showText = isstring(text) and string.Trim(text) != "" and text != "No detailed description found."
	end

	if (IsValid(wrap.detailedLine)) then
		wrap.detailedLine:SetVisible(showText)
		styleDetailedLine(wrap.detailedLine, "ixSf2eBody")

		if (showText) then
			wrap.detailedLine:SetText(text)
		end
	end

	local showImage = false
	local normalized = nil

	if (det and det.IsValidDescriptionImageURL) then
		local valid, norm = det:IsValidDescriptionImageURL(url)
		showImage = valid and true or false
		normalized = norm
	end

	if (!showImage) then
		clearImageRow(wrap)
		wrap._havenImageURL = nil
	elseif (IsValid(wrap.imageRow) and det and det.CreateDescriptionImagePanel) then
		-- Reuse the existing DHTML host when the URL has not changed.
		if (wrap._havenImageURL == normalized and IsValid(wrap.imageHost)) then
			wrap.imageRow:SetVisible(true)
		else
			clearImageRow(wrap)

			local boxWide = math.max(120, wrap:GetWide())
			local maxW = math.min(
				math.floor(ix.option.Get("detDescImageMaxWidth", 128) or 128),
				math.max(64, boxWide - 32)
			)

			wrap.imageRow:SetVisible(true)
			wrap.imageRow:DockMargin(0, 6, 0, 8)
			wrap.imageRow:SetTall(math.min(maxW, 64) + 12)
			wrap.imageRow:SetMouseInputEnabled(true)
			wrap.imageRow:SetCursor("hand")
			wrap._havenImageURL = normalized

			local host = det:CreateDescriptionImagePanel(wrap.imageRow, normalized, maxW, function(w, h)
				if (!IsValid(wrap) or !IsValid(wrap.imageRow)) then
					return
				end

				wrap.imageRow:SetTall(h + 12)

				if (IsValid(wrap.imageHost)) then
					wrap.imageHost:SetPos(
						math.floor((wrap.imageRow:GetWide() - wrap.imageHost:GetWide()) * 0.5),
						math.floor((wrap.imageRow:GetTall() - wrap.imageHost:GetTall()) * 0.5)
					)
				end

				if (wrap.expanded) then
					syncWrapBodyHeight(wrap)
				end
			end)

			wrap.imageHost = host

			wrap.imageRow.PerformLayout = function(me, w, h)
				if (IsValid(wrap.imageHost)) then
					wrap.imageHost:SetPos(
						math.floor((w - wrap.imageHost:GetWide()) * 0.5),
						math.floor((h - wrap.imageHost:GetTall()) * 0.5)
					)
				end
			end

			wrap.imageRow.OnMousePressed = function(_, code)
				if (code == MOUSE_LEFT) then
					openDetailedDescriptionEditor()
				end
			end
		end
	end
end

local function syncActionLines(wrap, character)
	if (!IsValid(wrap)) then
		return
	end

	local emergentText = ""
	local persistentText = ""

	if (character) then
		emergentText = rpg.GetActionPromptText(character, rpg.DATA_EMERGENT_ACTION)
		persistentText = rpg.GetActionPromptText(character, rpg.DATA_PERSISTENT_ACTION)
	end

	local font = "ixSf2eSmallBold"

	if (IsValid(wrap.desc) and wrap.desc.GetFont) then
		font = wrap.desc:GetFont() or font
	end

	if (IsValid(wrap.emergentLine)) then
		local show = isstring(emergentText) and emergentText != ""
		wrap.emergentLine:SetVisible(show)
		styleActionLine(wrap.emergentLine, EMERGENT_ACTION_COLOR, font)

		if (show) then
			wrap.emergentLine:SetText(emergentText)
		end
	end

	if (IsValid(wrap.persistentLine)) then
		local show = isstring(persistentText) and persistentText != ""
		wrap.persistentLine:SetVisible(show)
		styleActionLine(wrap.persistentLine, PERSISTENT_ACTION_COLOR, font)

		if (show) then
			wrap.persistentLine:SetText(persistentText)
		end
	end

	syncDetailedDescription(wrap, character)
end

local function layoutContentBox(wrap)
	if (!IsValid(wrap) or !IsValid(wrap.contentBox)) then
		return
	end

	local wrapWide = wrap:GetWide()
	local boxWide = math.max(120, wrapWide)

	wrap.contentBox:SetWide(boxWide)

	if (IsValid(wrap.emergentLine) and wrap.emergentLine:IsVisible()) then
		measureLabel(wrap.emergentLine, boxWide)
		wrap.emergentLine:DockMargin(0, 8, 0, 0)
	end

	if (IsValid(wrap.persistentLine) and wrap.persistentLine:IsVisible()) then
		local top = (IsValid(wrap.emergentLine) and wrap.emergentLine:IsVisible()) and 2 or 8
		measureLabel(wrap.persistentLine, boxWide)
		wrap.persistentLine:DockMargin(0, top, 0, 0)
	end

	if (IsValid(wrap.desc)) then
		local hasActions = (IsValid(wrap.emergentLine) and wrap.emergentLine:IsVisible())
			or (IsValid(wrap.persistentLine) and wrap.persistentLine:IsVisible())
		wrap.desc:DockMargin(0, hasActions and 4 or 0, 0, 0)
		measureDescription(wrap.desc, boxWide)
	end

	if (IsValid(wrap.detailedLine) and wrap.detailedLine:IsVisible()) then
		measureLabel(wrap.detailedLine, boxWide)
		wrap.detailedLine:DockMargin(0, 6, 0, 0)
	end

	if (IsValid(wrap.imageRow) and wrap.imageRow:IsVisible() and IsValid(wrap.imageHost)) then
		wrap.imageHost:SetPos(
			math.floor((wrap.imageRow:GetWide() - wrap.imageHost:GetWide()) * 0.5),
			math.floor((wrap.imageRow:GetTall() - wrap.imageHost:GetTall()) * 0.5)
		)
	end

	wrap.contentBox:SetTall(measureDescriptionBody(wrap))
end

syncWrapBodyHeight = function(wrap)
	if (!IsValid(wrap) or !wrap.expanded) then
		return
	end

	layoutContentBox(wrap)
	wrap.bodyTall = IsValid(wrap.contentBox) and wrap.contentBox:GetTall() or 0
	wrap.targetTall = HEADER_TALL + wrap.bodyTall

	if (IsValid(wrap.body)) then
		wrap.body:SetTall(wrap.bodyTall)
	end
end

local function setExpanded(wrap, expanded)
	if (!IsValid(wrap)) then
		return
	end

	wrap.expanded = expanded and true or false

	if (wrap.expanded) then
		syncWrapBodyHeight(wrap)
	else
		wrap.bodyTall = 0
	end

	wrap.targetTall = HEADER_TALL + wrap.bodyTall

	if (IsValid(wrap.body)) then
		wrap.body:SetVisible(wrap.expanded)
	end
end

local function toggleExpanded(wrap)
	setExpanded(wrap, !wrap.expanded)
end

local function setupCollapsibleDescription(panel)
	if (!IsValid(panel) or !IsValid(panel.description) or IsValid(panel.havenDescCollapsible)) then
		return
	end

	ix.gui.characterInfo = panel

	local desc = panel.description
	local accent = UI.Accent()

	local toRedock = {}

	for _, child in ipairs(panel:GetChildren()) do
		if (child == desc or child == panel.time or child == panel.name) then
			continue
		end

		if (child:GetDock() == TOP) then
			toRedock[#toRedock + 1] = child
			child:Dock(NODOCK)
		end
	end

	desc:Dock(NODOCK)

	local wrap = panel:Add("EditablePanel")
	wrap:Dock(TOP)
	wrap:DockMargin(0, 0, 0, 8)
	wrap:SetTall(HEADER_TALL)
	wrap.expanded = false
	wrap.targetTall = HEADER_TALL
	wrap.bodyTall = 0
	wrap.desc = desc
	panel.havenDescCollapsible = wrap

	local header = wrap:Add("DButton")
	header:Dock(TOP)
	header:SetTall(HEADER_TALL)
	header:SetText("")
	header:SetCursor("hand")

	local headerLabel = L("description") or "Description"
	if (headerLabel:sub(1, 1) == "@") then
		headerLabel = L(headerLabel:sub(2)) or "Description"
	end

	header.Paint = function(me, w, h)
		draw.RoundedBox(4, 0, 0, w, h, Color(24, 28, 36, 240))
		surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
		surface.DrawRect(0, 0, 4, h)

		local arrow = wrap.expanded and "▼" or "▶"
		draw.SimpleText(arrow, "ixSf2eSubheader", 12, h * 0.5, Color(232, 228, 224), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(headerLabel, "ixSf2eSubheader", 32, h * 0.5, Color(236, 232, 228), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	header.DoClick = function()
		toggleExpanded(wrap)
	end

	local body = wrap:Add("Panel")
	body:Dock(TOP)
	body:SetTall(0)
	body:SetVisible(false)
	wrap.body = body

	local contentBox = body:Add("Panel")
	contentBox:Dock(TOP)
	contentBox:SetTall(0)
	contentBox.Paint = function(me, w, h)
		surface.SetDrawColor(0, 0, 0, 150)
		surface.DrawRect(0, 0, w, h)
	end
	wrap.contentBox = contentBox

	local descFont = (desc.GetFont and desc:GetFont()) or "ixSf2eSmallBold"

	local emergentLine = contentBox:Add("DLabel")
	emergentLine:Dock(TOP)
	emergentLine:SetVisible(false)
	emergentLine:SetMouseInputEnabled(true)
	emergentLine:SetCursor("hand")
	styleActionLine(emergentLine, EMERGENT_ACTION_COLOR, descFont)
	emergentLine.OnMousePressed = function(_, code)
		if (code == MOUSE_LEFT) then
			openEmergentPrompt()
		end
	end
	wrap.emergentLine = emergentLine

	local persistentLine = contentBox:Add("DLabel")
	persistentLine:Dock(TOP)
	persistentLine:SetVisible(false)
	persistentLine:SetMouseInputEnabled(true)
	persistentLine:SetCursor("hand")
	styleActionLine(persistentLine, PERSISTENT_ACTION_COLOR, descFont)
	persistentLine.OnMousePressed = function(_, code)
		if (code == MOUSE_LEFT) then
			openPersistentPrompt()
		end
	end
	wrap.persistentLine = persistentLine

	desc:SetParent(contentBox)
	desc:Dock(TOP)
	desc:DockMargin(0, 0, 0, 0)
	desc:SetVisible(true)
	desc:SetMouseInputEnabled(true)

	-- Keep menu open; local RequestString + scheduled refresh updates the dropdown.
	desc.OnMousePressed = function(this, code)
		if (code == MOUSE_LEFT) then
			if (rpg.OpenPhysicalDescriptionPrompt) then
				rpg.OpenPhysicalDescriptionPrompt()
			else
				ix.command.Send("CharDesc")
			end
		end
	end

	-- Parent box owns the black fill; keep desc text-only.
	desc.Paint = function() end

	if (!desc._havenOrigSizeToContents) then
		desc._havenOrigSizeToContents = desc.SizeToContents
	end

	desc.SizeToContents = function(this)
		runOrigSizeToContents(this)

		if (IsValid(wrap) and wrap.expanded and !this._havenMeasuring) then
			syncWrapBodyHeight(wrap)
		end
	end

	local detailedLine = contentBox:Add("DLabel")
	detailedLine:Dock(TOP)
	detailedLine:SetVisible(false)
	detailedLine:SetMouseInputEnabled(true)
	detailedLine:SetCursor("hand")
	styleDetailedLine(detailedLine, "ixSf2eBody")
	detailedLine.OnMousePressed = function(_, code)
		if (code == MOUSE_LEFT) then
			openDetailedDescriptionEditor()
		end
	end
	wrap.detailedLine = detailedLine

	local imageRow = contentBox:Add("DPanel")
	imageRow:Dock(TOP)
	imageRow:SetTall(0)
	imageRow:SetVisible(false)
	imageRow:SetPaintBackground(false)
	wrap.imageRow = imageRow

	for _, child in ipairs(toRedock) do
		if (IsValid(child)) then
			child:Dock(TOP)
		end
	end

	function wrap:Think()
		local target = self.targetTall or HEADER_TALL
		local cur = self:GetTall()

		if (math.abs(cur - target) > 0.5) then
			self:SetTall(Lerp(FrameTime() * ANIM_SPEED, cur, target))
			self._havenNeedsParentLayout = true
		elseif (cur != target) then
			self:SetTall(target)
			self._havenNeedsParentLayout = true
		end

		if (math.abs(self:GetTall() - target) < 1 and self._havenNeedsParentLayout and IsValid(self:GetParent())) then
			self._havenNeedsParentLayout = false
			self:GetParent():InvalidateLayout(true)
		end

		if (IsValid(self.body)) then
			local showBody = self.expanded or cur > HEADER_TALL + 1
			self.body:SetVisible(showBody)

			if (showBody) then
				self.body:SetTall(math.max(0, cur - HEADER_TALL))
			else
				self.body:SetTall(0)
			end
		end
	end

	function wrap:OnSizeChanged(w, h)
		if (self.expanded) then
			syncWrapBodyHeight(self)
		end
	end

	syncActionLines(wrap, LocalPlayer():GetCharacter())

	setExpanded(wrap, false)
end

hook.Add("CreateCharacterInfoCategory", "ixHavenRpgCollapseDescription", function(panel)
	setupCollapsibleDescription(panel)
end, -50)

hook.Add("UpdateCharacterInfoCategory", "ixHavenRpgCollapseDescription", function(panel, character)
	if (!IsValid(panel) or !IsValid(panel.havenDescCollapsible)) then
		return
	end

	local wrap = panel.havenDescCollapsible

	if (IsValid(wrap.desc) and character) then
		syncActionLines(wrap, character)
		wrap.desc:SetText(character:GetDescription())

		if (wrap.expanded) then
			syncWrapBodyHeight(wrap)
		end
	end
end)
