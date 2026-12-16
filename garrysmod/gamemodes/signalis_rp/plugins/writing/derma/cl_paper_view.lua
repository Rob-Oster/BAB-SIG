
local PLUGIN = PLUGIN
local PANEL = {}

AccessorFunc(PANEL, "itemID", "ItemID", FORCE_NUMBER)

PANEL.page = 1
PANEL.pages = {}

local function splitLines(lines, maxSize)
	surface.SetFont("SignalisDocumentsFontMedium")

	local newLines = {}

	for k,v in pairs(lines) do
		local words = string.Split(v, " ")
		local line = ""

		for k2, v2 in pairs(words) do
			local lineW, lineH = surface.GetTextSize(line .. v2)
			if lineW > maxSize then
				table.insert(newLines, line)
				line = ""
			end
			line = line .. v2 .. " "
		end

		table.insert(newLines, line)
	end
	return newLines
end

local turnPageSound = "eternalis/signalis_ui/page_turn.wav"

local function writingPageHasContent(content)
	if (isstring(content)) then
		return content:Trim() != ""
	end

	return istable(content)
end

local function getLastContentPageIndex(pages, startFromPage0)
	local startIndex = startFromPage0 and 0 or 1
	local highest = startIndex - 1

	for idx, content in pairs(pages or {}) do
		local numIdx = tonumber(idx)

		if (numIdx and numIdx >= startIndex and writingPageHasContent(content)) then
			highest = math.max(highest, numIdx)
		end
	end

	if (highest < startIndex) then
		return startIndex
	end

	return highest
end

local function getDisplayedPageCount(pages, startFromPage0)
	local lastIndex = getLastContentPageIndex(pages, startFromPage0)

	if (startFromPage0) then
		return math.max(1, lastIndex + 1)
	end

	return math.max(1, lastIndex)
end

local nextPageTurn = 0

local function shouldAutoJumpPage(text, firstPage, lastPage)
	local page = tonumber(text)

	if (!page or tostring(page) != text) then
		return false
	end

	page = math.floor(page)

	if (page < firstPage or page > lastPage) then
		return false
	end

	local maxLen = #tostring(lastPage)

	if (#text >= maxLen) then
		return true
	end

	return page * (10 ^ (maxLen - #text)) > lastPage
end

local function formatPageNumber(page)
	page = tonumber(page) or 0

	if (page < 10) then
		return "0" .. tostring(page)
	end

	return tostring(page)
end

function PANEL:GetFirstPage()
	return self.startFromPage0 and 0 or 1
end

function PANEL:GetLastPage()
	return getLastContentPageIndex(self.pages, self.startFromPage0)
end

function PANEL:GetDisplayedMaxPages()
	return getDisplayedPageCount(self.pages, self.startFromPage0)
end

-- Internal page indices match the on-screen numbers (0..n-1 when startFromPage0).
function PANEL:GetDisplayPage()
	return self.page
end

function PANEL:GetDisplayLastPage()
	return self:GetLastPage()
end

function PANEL:UpdatePageEntry()
	if (!IsValid(self.pageEntry)) then
		return
	end

	self.pageEntry:SetText(tostring(self:GetDisplayPage()))
	self.pageMaxLabel:SetText(" / " .. formatPageNumber(self:GetLastPage()))
end

function PANEL:GoToPage(rawPage, bFromEntry)
	local page = math.floor(tonumber(rawPage) or self.page)

	page = math.Clamp(page, self:GetFirstPage(), self:GetLastPage())

	if (page == self.page) then
		self:UpdatePageEntry()

		return
	end

	if (nextPageTurn >= CurTime()) then
		self:UpdatePageEntry()

		return
	end

	self.page = page
	surface.PlaySound(turnPageSound)
	nextPageTurn = CurTime() + 0.3
	self:UpdateBackgroundAlpha()

	if (self.RefreshPage) then
		self:RefreshPage()
	end

	self:UpdatePageEntry()
end

function PANEL:UpdateBackgroundAlpha()
	if (!IsValid(self.img_bg)) then
		return
	end

	local alpha = self.page > 0 and 10 or 255

	self.img_bg:SetImageColor(Color(255, 255, 255, alpha))
end

function PANEL:OpenToFirstPage()
	self.page = self:GetFirstPage()
	self:UpdateBackgroundAlpha()

	if (self.RefreshPage) then
		self:RefreshPage()
	end

	self:UpdatePageEntry()
end

function PANEL:Init()
	if (IsValid(PLUGIN.panel)) then
		PLUGIN.panel:Remove()
	end

	nextPageTurn = 0

	self:SetSize(ScrW(), ScrH())
	self:Center()
	self:SetBackgroundBlur(true)
	self:SetDeleteOnClose(true)
	self:ShowCloseButton(false)
	self:SetDraggable(false)
	self:SetTitle(L("paper"))
	self.Paint = function(this, w, h)
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
	end

	local img_bg = vgui.Create("DImage", self)
	self.img_bg = img_bg
	img_bg:SetSize(ScrW(), ScrH())
	img_bg:SetImageColor(Color(255, 255, 255, 255))

	surface.SetFont("SignalisDocumentsFontBig")
	local fW, fH = surface.GetTextSize("< 000 / 000 >")

	local pW = fW * 1.25
	local pH = fH * 1.1

	self.close = self:Add("DButton")
	self.close:Dock(BOTTOM)
	self.close:SetHeight(pH)
	self.close:DockPadding(0, pH / 12, 0, pH / 12)
	self.close:SetText(L("close"))
	self.close:SetFont("SignalisDocumentsFontMedium")
	self.close.DoClick = function()
		self:Close()
	end

	local pagePanel = self:Add("DPanel")
	pagePanel:SetSize(pW, pH)
	pagePanel:SetPos(ScrW() / 2 - (pW / 2), ScrH() - (ScrH() / 6) - pH + 4)
	pagePanel.Paint = function() end

	local buttonPageLeft = pagePanel:Add("DButton")
	buttonPageLeft:SetText("")
	buttonPageLeft:SetSize(pH, pH)
	buttonPageLeft:Dock(LEFT)
	buttonPageLeft.Paint = function(this, w, h)
		if (self.page > self:GetFirstPage()) then
			draw.TextShadow({
				text = "<",
				font = "SignalisDocumentsFontBig",
				pos = {w / 2, h / 2},
				xalign = TEXT_ALIGN_CENTER,
				yalign = TEXT_ALIGN_CENTER,
				color = color_white
			}, 1, 255)
		end
	end

	local buttonPageRight = pagePanel:Add("DButton")
	buttonPageRight:SetText("")
	buttonPageRight:SetSize(pH, pH)
	buttonPageRight:Dock(RIGHT)
	buttonPageRight.Paint = function(this, w, h)
		if (self.page < self:GetLastPage()) then
			draw.TextShadow({
				text = ">",
				font = "SignalisDocumentsFontBig",
				pos = {w / 2, h / 2},
				xalign = TEXT_ALIGN_CENTER,
				yalign = TEXT_ALIGN_CENTER,
				color = color_white
			}, 1, 255)
		end
	end

	self.pageEntry = pagePanel:Add("DTextEntry")
	self.pageEntry:SetFont("SignalisDocumentsFontBig")
	self.pageEntry:SetNumeric(true)
	self.pageEntry:SetUpdateOnType(true)
	self.pageEntry:SetPaintBackground(false)
	self.pageEntry:SetTextColor(color_white)

	self.pageMaxLabel = pagePanel:Add("DLabel")
	self.pageMaxLabel:SetFont("SignalisDocumentsFontBig")
	self.pageMaxLabel:SetTextColor(color_white)
	self.pageMaxLabel:SetText(" / 00")

	self.pageEntry.OnEnter = function(entry)
		self:GoToPage(entry:GetText(), true)
	end

	self.pageEntry.OnChange = function(entry)
		if (shouldAutoJumpPage(entry:GetText(), self:GetFirstPage(), self:GetLastPage())) then
			self:GoToPage(entry:GetText(), true)
		end
	end

	self.pageEntry.OnLoseFocus = function(entry)
		self:GoToPage(entry:GetText(), true)
	end

	pagePanel.PerformLayout = function(this, w, h)
		buttonPageLeft:SetSize(pH, h)
		buttonPageRight:SetSize(pH, h)

		self.pageMaxLabel:SizeToContents()

		local entryW = math.max(48, math.floor(w * 0.18))
		local centerW = entryW + self.pageMaxLabel:GetWide()
		local centerX = w / 2 - centerW / 2

		self.pageEntry:SetSize(entryW, h - 8)
		self.pageEntry:SetPos(centerX, 4)

		self.pageMaxLabel:SetPos(centerX + entryW, h / 2 - self.pageMaxLabel:GetTall() / 2)
	end

	local tW = ScrW() * 0.65
	local tH = ScrH() * 0.5

	if ScrW() < 1600 then
		tW = ScrW() * 0.8
		tH = ScrH() * 0.6
	end

	self.scrollpanel = self:Add("DScrollPanel")
	self.scrollpanel:SetPos(ScrW() / 2 - (tW / 2), ScrH() / 2 - (tH / 2))
	self.scrollpanel:SetSize(tW, tH)

	local textPanels = {}
	local function populatePages()
		for k,v in pairs(textPanels) do
			v:Remove()
		end

		if self.pages[self.page] then
			local textHeight = ScreenScaleH(15) * 1.1

			if isstring(self.pages[self.page]) then
				local preparedLines = string.Split(self.pages[self.page], "\n")
				preparedLines = splitLines(preparedLines, tW)

				for k,v in ipairs(preparedLines) do
					local textPanel = self.scrollpanel:Add("DPanel")
					textPanel:SetSize(tW, textHeight)
					textPanel:Dock(TOP)
					textPanel.Paint = function(this, w, h)
						draw.TextShadow({
							text = v,
							font = "SignalisDocumentsFontMedium",
							pos = {8, h / 2},
							xalign = TEXT_ALIGN_LEFT,
							yalign = TEXT_ALIGN_CENTER,
							color = color_white
						}, 1, 255)
					end
					table.insert(textPanels, textPanel)
					self.scrollpanel:AddItem(textPanel)
				end
			end

			if istable(self.pages[self.page]) then
				local posY = 8
				for k, v in pairs(self.pages[self.page]) do
					local txt = ""
					local clr = color_white
					local xalign = TEXT_ALIGN_LEFT

					if isstring(v) then
						txt = v
					end

					if istable(v) then
						txt = v[1]
						if v[2] then
							clr = v[2]
						end
						if v[3] then
							xalign = v[3]
						end
					end

					local preparedLines = string.Split(txt, "\n")
					preparedLines = splitLines(preparedLines, tW)

					for i, v2 in ipairs(preparedLines) do
						local textPanel = self.scrollpanel:Add("DPanel")
						textPanel:SetSize(tW, textHeight)
						textPanel:Dock(TOP)
						textPanel.Paint = function(this, w, h)
							local posX = 8
							if xalign == TEXT_ALIGN_CENTER then
								posX = w / 2
							end
							draw.TextShadow({
								text = v2,
								font = "SignalisDocumentsFontMedium",
								pos = {posX, h / 2},
								xalign = xalign,
								yalign = TEXT_ALIGN_CENTER,
								color = color_white
							}, 1, 255)
						end
						table.insert(textPanels, textPanel)
						self.scrollpanel:AddItem(textPanel)
					end
				end
			end
		end
	end

	buttonPageLeft.DoClick = function()
		if (nextPageTurn < CurTime() and self.page > self:GetFirstPage()) then
			self:GoToPage(self.page - 1, false)
		end
	end

	buttonPageRight.DoClick = function()
		if (nextPageTurn < CurTime() and self.page < self:GetLastPage()) then
			self:GoToPage(self.page + 1, false)
		end
	end

	self.RefreshPage = populatePages

	self:MakePopup()
	PLUGIN.panel = self
end

function PANEL:OnRemove()
	PLUGIN.panel = nil
end

vgui.Register("ixPaperView", PANEL, "DFrame")
