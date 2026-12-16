local PLUGIN = PLUGIN

local BROKEN_ICON = Material("icon16/picture.png", "smooth")
local TOOLTIP_ANIM_TIME = 1 -- matches helix/gamemode/core/derma/cl_tooltip.lua

local function HtmlEscapeAttr(s)
	s = tostring(s or "")
	s = s:gsub("&", "&amp;")
	s = s:gsub("\"", "&quot;")
	s = s:gsub("<", "&lt;")
	s = s:gsub(">", "&gt;")

	return s
end

--- CSS uses max-width only so images are not forced up to the cap.
local function BuildImageHTML(url, maxW)
	local safe = HtmlEscapeAttr(url)
	maxW = math.floor(tonumber(maxW) or 128)

	return [[<!DOCTYPE html><html><head><meta charset="utf-8"><style>
html,body{margin:0;padding:0;overflow:hidden;background:transparent;}
img{max-width:]] .. maxW .. [[px;width:auto;height:auto;display:block;}
</style></head><body><img src="]] .. safe .. [["
onload="if(window.gmod&&gmod.imageSize){gmod.imageSize(this.naturalWidth,this.naturalHeight);}"
onerror="document.body.innerHTML='';if(window.gmod&&gmod.imageError){gmod.imageError();}">
</body></html>]]
end

local function FitImageSize(natW, natH, maxW)
	natW = math.max(1, tonumber(natW) or 1)
	natH = math.max(1, tonumber(natH) or 1)
	maxW = math.max(16, math.floor(tonumber(maxW) or 128))

	local w, h = natW, natH

	if (w > maxW) then
		local scale = maxW / w
		w = maxW
		h = math.max(1, math.floor(natH * scale + 0.5))
	end

	local maxH = math.floor(ScrH() * 0.45)

	if (h > maxH) then
		local scale = maxH / h
		h = maxH
		w = math.max(1, math.floor(w * scale + 0.5))
	end

	return w, h
end

-- Existing examine / edit UI (unchanged presentation).
net.Receive("ixOpenDetailedDescriptions", function()
	local client = net.ReadEntity()
	local textEntryData = net.ReadString()
	local textEntryDataURL = net.ReadString()

	local Frame = vgui.Create("DFrame")
	Frame:Center()
	Frame:SetPos(Frame:GetPos() - 150, 250, 0)
	Frame:SetSize(350, 500)
	Frame:SetTitle("Detailed Description - " .. (IsValid(client) and client:Name() or "Unknown"))
	Frame:MakePopup()

	local List = vgui.Create("DListView", Frame)
	List:Dock(FILL)
	List:DockMargin(0, 0, 0, 5)
	List:SetMultiSelect(false)

	local textEntry = vgui.Create("DTextEntry", List)
	textEntry:Dock(FILL)
	textEntry:DockMargin(0, 0, 0, 0)
	textEntry:SetMultiline(true)
	textEntry:SetVerticalScrollbarEnabled(true)
	textEntry:SetText(textEntryData)

	local DButton = vgui.Create("DButton", List)

	if (textEntryDataURL == "No detailed description found.") then
		DButton:SetDisabled(true)
	else
		DButton:SetTextColor(Color(0, 0, 0, 255))
	end

	DButton:SetText("View Reference Picture")
	DButton:Dock(BOTTOM)
	DButton:DockMargin(0, 0, 0, 0)

	DButton.DoClick = function()
		gui.OpenURL(textEntryDataURL)
	end
end)

--- Whether detailed description text is considered empty / unset.
function PLUGIN:IsDetailedDescriptionTextEmpty(text)
	text = isstring(text) and string.Trim(text) or ""

	return text == "" or text == "No detailed description found."
end

--- Whether a reference URL is considered empty / unset.
function PLUGIN:IsDetailedDescriptionURLEmpty(url)
	url = isstring(url) and string.Trim(url) or ""

	return url == "" or url == "Reference Image URL" or url == "No detailed description found."
end

--- True if the character has either detailed text or a usable/configured reference URL.
function PLUGIN:CharacterHasDetailedDescriptionSet(character)
	if (!character) then
		return false
	end

	local text = character:GetData("textDetDescData", nil)
	local url = character:GetData("textDetDescDataURL", nil)

	if (!self:IsDetailedDescriptionTextEmpty(text)) then
		return true
	end

	if (!self:IsDetailedDescriptionURLEmpty(url)) then
		return true
	end

	return false
end

--- Opens the edit detailed-description frame (same UI as CharDetDesc).
-- @realm client
-- @string|nil callingClientSteamName defaults to LocalPlayer Steam name
function PLUGIN:OpenEditDetailedDescription(callingClientSteamName)
	callingClientSteamName = tostring(callingClientSteamName or (IsValid(LocalPlayer()) and LocalPlayer():SteamName() or ""))

	local Frame = vgui.Create("DFrame")
	Frame:Center()
	Frame:SetPos(Frame:GetPos() - 150, 250, 0)
	Frame:SetSize(350, 500)
	Frame:SetTitle("Edit Detailed Description")
	Frame:MakePopup()

	local List = vgui.Create("DListView", Frame)
	List:Dock(FILL)
	List:DockMargin(0, 0, 0, 5)
	List:SetMultiSelect(false)

	local textEntry = vgui.Create("DTextEntry", List)
	textEntry:Dock(FILL)
	textEntry:DockMargin(0, 0, 0, 0)
	textEntry:SetMultiline(true)
	textEntry:SetVerticalScrollbarEnabled(true)

	local character = LocalPlayer():GetCharacter()

	if (character and character:GetData("textDetDescData")) then
		textEntry:SetText(character:GetData("textDetDescData"))
	end

	local DButton = vgui.Create("DButton", List)
	DButton:DockMargin(0, 0, 0, 0)
	DButton:Dock(BOTTOM)
	DButton:SetText("Save")
	DButton:SetTextColor(Color(0, 0, 0, 255))

	local textEntryURL = vgui.Create("DTextEntry", List)
	textEntryURL:Dock(BOTTOM)
	textEntryURL:DockMargin(0, 0, 0, 0)
	textEntryURL:SetValue("Reference Image URL")

	if (character and character:GetData("textDetDescDataURL")) then
		textEntryURL:SetValue(character:GetData("textDetDescDataURL"))
		textEntryURL:SetText(character:GetData("textDetDescDataURL"))
	end

	DButton.DoClick = function()
		local text = textEntry:GetValue()
		local url = textEntryURL:GetValue()
		local trimmedURL = string.Trim(tostring(url or ""))

		net.Start("ixEditDetailedDescriptions")
			net.WriteString(url)
			net.WriteString(text)
			net.WriteString(callingClientSteamName)
		net.SendToServer()
		Frame:Remove()

		-- Optimistic client data so Set/Unset + Description dropdown update immediately.
		if (character) then
			character.vars = character.vars or {}
			character.vars.data = character.vars.data or {}
			character.vars.data.textDetDescData = text

			if (trimmedURL == "" or trimmedURL == "Reference Image URL") then
				character.vars.data.textDetDescDataURL = nil
			else
				character.vars.data.textDetDescDataURL = trimmedURL
			end
		end

		local rpg = ix.haven and ix.haven.rpg

		if (rpg and rpg.ScheduleYouTabRefresh) then
			rpg.ScheduleYouTabRefresh()
		elseif (rpg and rpg.RefreshYouTabCharacterInfo) then
			rpg.RefreshYouTabCharacterInfo()
			timer.Simple(0.2, rpg.RefreshYouTabCharacterInfo)
			timer.Simple(0.55, rpg.RefreshYouTabCharacterInfo)
		end
	end
end

net.Receive("ixSetDetailedDescriptions", function()
	local callingClientSteamName = net.ReadString()
	PLUGIN:OpenEditDetailedDescription(callingClientSteamName)
end)

function PLUGIN:GetPlayerEntityMenu(client, options)
	options["Examine"] = true
end

-- Faceclaim tooltip support -------------------------------------------------

local activeFaceclaim

local function DestroyFaceclaim()
	if (IsValid(activeFaceclaim)) then
		activeFaceclaim:Remove()
	end

	activeFaceclaim = nil
end

-- Returns: shouldAttach, urlOrNil, useBrokenIcon
local function ViewerCanSeeTargetImage(targetClient)
	if (!ix.option.Get("detDescShowImages", true)) then
		return false, nil, false
	end

	if (!IsValid(targetClient)) then
		return false, nil, false
	end

	local viewer = LocalPlayer():GetCharacter()
	local targetChar = targetClient:GetCharacter()

	if (!viewer or !targetChar) then
		return false, nil, false
	end

	if (!PLUGIN:CanViewerSeeDescriptionImage(viewer, targetChar:GetID())) then
		return false, nil, false
	end

	local url = targetClient:GetNetVar("detDescImg")
	local err = targetClient:GetNetVar("detDescImgErr")

	if (isstring(url) and url != "" and PLUGIN:IsValidDescriptionImageURL(url)) then
		return true, url, false
	end

	if (err) then
		return true, nil, true
	end

	return false, nil, false
end

local function CreateBrokenIconPanel(parent, size)
	local panel = parent:Add("DPanel")
	panel:SetSize(size, size)
	panel:SetPaintBackground(false)

	panel.Paint = function(_, w, h)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.SetMaterial(BROKEN_ICON)
		local iw, ih = 16, 16
		surface.DrawTexturedRect((w - iw) * 0.5, (h - ih) * 0.5, iw, ih)
	end

	return panel
end

--- Creates a DHTML image that sizes to the asset (capped by maxW), preserving aspect ratio.
-- onSized(w, h) is called once natural size is known (or on error fallback).
local function CreateHTMLImage(parent, url, maxW, onSized)
	local placeholder = math.min(maxW, 64)
	local host = parent:Add("DPanel")
	host:SetSize(placeholder, placeholder)
	host:SetPaintBackground(false)

	local html = host:Add("DHTML")
	html:Dock(FILL)
	html:SetMouseInputEnabled(false)

	local sized = false

	local function applySize(natW, natH)
		if (sized or !IsValid(host)) then
			return
		end

		sized = true
		local w, h = FitImageSize(natW, natH, maxW)
		host:SetSize(w, h)

		if (isfunction(onSized)) then
			onSized(w, h)
		end
	end

	html:AddFunction("gmod", "imageSize", function(natW, natH)
		applySize(natW, natH)
	end)

	html:AddFunction("gmod", "imageError", function()
		applySize(16, 16)
	end)

	html:SetHTML(BuildImageHTML(url, maxW))

	-- Fallback if the JS bridge never fires.
	timer.Simple(2.5, function()
		if (IsValid(host) and !sized) then
			applySize(maxW, maxW)
		end
	end)

	return host, html
end

--- Public wrapper for YOU-tab / roster image previews.
-- @realm client
function PLUGIN:CreateDescriptionImagePanel(parent, url, maxW, onSized)
	return CreateHTMLImage(parent, url, maxW, onSized)
end

--- Style 1: floating panel to the right of the name row.
-- Waits for the tooltip reveal to finish, then fades/reveals the image sequentially.
local function AttachStyle1Faceclaim(tooltip, url, useBroken)
	DestroyFaceclaim()

	local maxW = math.floor(ix.option.Get("detDescImageMaxWidth", 128))
	local panel = vgui.Create("DPanel")
	activeFaceclaim = panel
	panel:SetSize(math.min(maxW, 64), math.min(maxW, 64))
	panel:SetDrawOnTop(true)
	panel:SetMouseInputEnabled(false)
	panel:SetPaintBackground(false)
	panel:SetAlpha(0)
	panel._tooltip = tooltip
	panel._reveal = 0
	panel._started = false

	local function onSized(w, h)
		if (IsValid(panel)) then
			panel:SetSize(w, h)
		end
	end

	if (useBroken) then
		local icon = CreateBrokenIconPanel(panel, 16)
		icon:Dock(FILL)
		onSized(24, 24)
	else
		local host = select(1, CreateHTMLImage(panel, url, maxW, onSized))
		host:Dock(FILL)
	end

	panel.Think = function(self)
		local tip = self._tooltip

		if (!IsValid(tip) or tip.bClosing) then
			self:Remove()

			if (activeFaceclaim == self) then
				activeFaceclaim = nil
			end

			return
		end

		local nameRow = tip.GetRow and tip:GetRow("name")

		if (!IsValid(nameRow)) then
			self:SetVisible(false)
			return
		end

		self:SetVisible(true)

		local nx, ny = nameRow:LocalToScreen(0, 0)
		local nw = nameRow:GetWide()
		self:SetPos(nx + nw + 20, ny)

		-- Sequential: only begin image reveal after the tooltip has finished opening.
		if (!self._started and (tip.fraction or 0) >= 0.98) then
			self._started = true
			self:CreateAnimation(TOOLTIP_ANIM_TIME * 0.55, {
				target = {_reveal = 1},
				easing = "outQuint",
			})
		end

		self:SetAlpha(math.floor(255 * (self._reveal or 0)))
	end

	panel.Paint = function(self, w, h)
		-- Left-to-right reveal on the image itself (after the tooltip has already opened).
		local px, py = self:LocalToScreen(0, 0)
		local edge = px + w * (self._reveal or 0)
		render.SetScissorRect(px, py, edge, py + h, true)
	end

	panel.PaintOver = function()
		render.SetScissorRect(0, 0, 0, 0, false)
	end
end

--- Style 2 / minimal: real tooltip row centered under other rows.
local function AttachStyle2Faceclaim(tooltip, url, useBroken)
	local maxW = math.floor(ix.option.Get("detDescImageMaxWidth", 128))

	local row = tooltip:Add("Panel")
	row.id = "detDescImage"
	row:Dock(TOP)
	row:SetTall(useBroken and 24 or math.min(maxW, 64) + 8)
	row:SetWide(math.max(maxW + 16, tooltip:GetWide()))
	row:SetZPos(9999)
	row.Paint = function() end

	local inner

	local function resizeRow(w, h)
		if (!IsValid(row)) then
			return
		end

		row:SetTall(h + 8)
		row:SetWide(math.max(w + 16, tooltip:GetWide()))

		if (IsValid(inner)) then
			inner:SetPos(math.floor((row:GetWide() - inner:GetWide()) * 0.5), math.floor((row:GetTall() - inner:GetTall()) * 0.5))
		end

		if (IsValid(tooltip) and tooltip.SizeToContents) then
			tooltip:SizeToContents()
		end
	end

	if (useBroken) then
		inner = CreateBrokenIconPanel(row, 16)
		inner:SetSize(16, 16)
		resizeRow(16, 16)
	else
		inner = select(1, CreateHTMLImage(row, url, maxW, resizeRow))
	end

	row.PerformLayout = function(self, w, h)
		if (IsValid(inner)) then
			inner:SetPos(math.floor((w - inner:GetWide()) * 0.5), math.floor((h - inner:GetTall()) * 0.5))
		end
	end
end

function PLUGIN:PopulateCharacterInfo(client, character, tooltip)
	local shouldAttach, url, useBroken = ViewerCanSeeTargetImage(client)

	if (!shouldAttach) then
		return
	end

	local minimal = tooltip.IsMinimal and tooltip:IsMinimal()
	local style = math.floor(ix.option.Get("detDescImageStyle", 1))

	-- Style 2 must be a real row before SizeToContents; style 1 is external and deferred.
	if (minimal or style == 2) then
		AttachStyle2Faceclaim(tooltip, url, useBroken)
		return
	end

	timer.Simple(0, function()
		if (!IsValid(tooltip) or !IsValid(client)) then
			return
		end

		AttachStyle1Faceclaim(tooltip, url, useBroken)
	end)
end

function PLUGIN:OnRemove()
	DestroyFaceclaim()
end

--- Opens the stock detailed-description frame from roster data (no entity required).
-- @realm client
-- @string titleName
-- @string detDesc
-- @string imageURL
function PLUGIN:OpenDetailedDescriptionFrame(titleName, detDesc, imageURL)
	if (!isstring(detDesc) or detDesc == "") then
		detDesc = L("detDescNoDetailed")
	end

	imageURL = imageURL or ""
	local hasImage = PLUGIN:IsValidDescriptionImageURL(imageURL)

	local Frame = vgui.Create("DFrame")
	Frame:Center()
	Frame:SetPos(Frame:GetPos() - 150, 250, 0)
	Frame:SetSize(350, 500)
	Frame:SetTitle("Detailed Description - " .. tostring(titleName or L("unknown")))
	Frame:MakePopup()

	local List = vgui.Create("DListView", Frame)
	List:Dock(FILL)
	List:DockMargin(0, 0, 0, 5)
	List:SetMultiSelect(false)

	local textEntry = vgui.Create("DTextEntry", List)
	textEntry:Dock(FILL)
	textEntry:DockMargin(0, 0, 0, 0)
	textEntry:SetMultiline(true)
	textEntry:SetVerticalScrollbarEnabled(true)
	textEntry:SetText(detDesc)

	local DButton = vgui.Create("DButton", List)

	if (!hasImage) then
		DButton:SetDisabled(true)
	else
		DButton:SetTextColor(Color(0, 0, 0, 255))
	end

	DButton:SetText("View Reference Picture")
	DButton:Dock(BOTTOM)
	DButton:DockMargin(0, 0, 0, 0)

	DButton.DoClick = function()
		if (hasImage) then
			gui.OpenURL(imageURL)
		end
	end
end

--- Lightweight in-game image viewer for roster / faceclaim preview.
-- @realm client
-- @string url
function PLUGIN:OpenDescriptionImageViewer(url)
	if (!PLUGIN:IsValidDescriptionImageURL(url)) then
		LocalPlayer():NotifyLocalized("detDescNoImage")
		return
	end

	local maxW = math.min(ScrW() * 0.5, math.floor(ix.option.Get("detDescImageMaxWidth", 128) * 3))
	maxW = math.max(maxW, 256)

	local Frame = vgui.Create("DFrame")
	Frame:SetSize(maxW + 16, maxW + 40)
	Frame:Center()
	Frame:SetTitle(L("detDescViewImage"))
	Frame:MakePopup()

	local html = Frame:Add("DHTML")
	html:Dock(FILL)
	html:DockMargin(8, 8, 8, 8)

	html:AddFunction("gmod", "imageSize", function(natW, natH)
		if (!IsValid(Frame)) then
			return
		end

		local w, h = FitImageSize(natW, natH, maxW)
		Frame:SetSize(w + 16, h + 40)
		Frame:Center()
	end)

	html:SetHTML(BuildImageHTML(url, maxW))
end
