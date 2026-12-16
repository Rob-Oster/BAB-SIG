
local PLUGIN = PLUGIN
local PANEL = {}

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

AccessorFunc(PANEL, "bEditable", "Editable", FORCE_BOOL)
AccessorFunc(PANEL, "itemID", "ItemID", FORCE_NUMBER)

PANEL.page = 1
PANEL.pages = {}
PANEL.maxPages = 1
PANEL.startFromPage0 = false

function PANEL:GetFirstPage()
	return self.startFromPage0 and 0 or 1
end

function PANEL:GetLastPage()
	if (self.startFromPage0) then
		return math.max(0, (tonumber(self.maxPages) or 1) - 1)
	end

	return math.max(1, tonumber(self.maxPages) or 1)
end

function PANEL:SaveCurrentPage()
	self.pages[self.page] = self.text:GetValue()
end

function PANEL:LoadPage(page)
	self.text:SetValue(self.pages[page] or "")
end

function PANEL:UpdatePageEntry()
	if (!IsValid(self.pageEntry)) then
		return
	end

	self.pageEntry:SetText(tostring(self.page))
end

function PANEL:GoToPage(page)
	page = math.floor(tonumber(page) or self.page)
	page = math.Clamp(page, self:GetFirstPage(), self:GetLastPage())

	if (page == self.page) then
		self:UpdatePageEntry()

		return
	end

	self:SaveCurrentPage()
	self.page = page
	self:LoadPage(page)
	self:UpdatePageEntry()
end

function PANEL:Init()
	if (IsValid(PLUGIN.panel)) then
		PLUGIN.panel:Remove()
	end

	self:SetSize(1400, 800)
	self:Center()
	self:SetBackgroundBlur(true)
	self:SetDeleteOnClose(true)
	self:SetTitle("Edit paper text")

	self.close = self:Add("DButton")
	self.close:Dock(BOTTOM)
	self.close:DockMargin(0, 8, 0, 0)
	self.close:SetTall(48)
	self.close:SetText(L("close"))
	self.close:SetFont("SignalisDocumentsFontMedium")
	self.close.DoClick = function()
		if (self.bEditable) then
			self:SaveCurrentPage()
			-- Copy so netstream cannot clear our panel table mid-send.
			netstream.Start("ixWritingEdit", self.itemID, table.Copy(self.pages or {}))
		end

		self:Close()
	end

	local panel = self:Add("DPanel")
	panel:Dock(FILL)

	local bW = 96

	local pagePanel = panel:Add("DPanel")
	pagePanel:SetHeight(bW)
	pagePanel:Dock(BOTTOM)
	pagePanel.Paint = function(this, w, h)
		surface.SetDrawColor(0, 0, 0, 80)
		surface.DrawRect(0, 0, w, h)
	end

	local pageLabel = pagePanel:Add("DLabel")
	pageLabel:SetText("Page:")
	pageLabel:SetFont("SignalisDocumentsFontMedium")
	pageLabel:SizeToContents()
	pageLabel:SetContentAlignment(5)

	self.pageEntry = pagePanel:Add("DTextEntry")
	self.pageEntry:SetFont("SignalisDocumentsFontMedium")
	self.pageEntry:SetNumeric(true)
	self.pageEntry:SetUpdateOnType(true)
	self.pageEntry:SetText("1")
	self.pageEntry.OnEnter = function(entry)
		self:GoToPage(entry:GetText())
	end
	self.pageEntry.OnChange = function(entry)
		if (shouldAutoJumpPage(entry:GetText(), self:GetFirstPage(), self:GetLastPage())) then
			self:GoToPage(entry:GetText())
		end
	end
	self.pageEntry.OnLoseFocus = function(entry)
		self:GoToPage(entry:GetText())
	end

	local buttonPageLeft = pagePanel:Add("DButton")
	buttonPageLeft:SetText("")
	buttonPageLeft:SetSize(bW, bW)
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
	buttonPageLeft.DoClick = function()
		if (self.page > self:GetFirstPage()) then
			self:GoToPage(self.page - 1)
		end
	end

	local buttonPageRight = pagePanel:Add("DButton")
	buttonPageRight:SetText("")
	buttonPageRight:SetSize(bW, bW)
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
	buttonPageRight.DoClick = function()
		if (self.page >= self:GetLastPage()) then
			return
		end

		if (string.len(self.text:GetValue()) > 0) then
			self:GoToPage(self.page + 1)
		end
	end

	pagePanel.PerformLayout = function(this, w, h)
		buttonPageLeft:SetSize(bW, h)

		local centerW = math.min(220, w - bW * 2 - 24)
		local centerX = w / 2 - centerW / 2
		local labelW = pageLabel:GetWide()
		local entryW = math.max(64, centerW - labelW - 8)

		pageLabel:SetPos(centerX, h / 2 - pageLabel:GetTall() / 2)
		self.pageEntry:SetSize(entryW, 32)
		self.pageEntry:SetPos(centerX + labelW + 8, h / 2 - 16)

		buttonPageRight:SetSize(bW, h)
	end

	self.text = panel:Add("DTextEntry")
	self.text:SetMultiline(true)
	self.text:SetEditable(false)
	self.text:SetDisabled(true)
	self.text:SetFont("SignalisDocumentsFontSmall")
	self.text:SetPaintBackground(false)
	self.text:Dock(FILL)
	self.text:SetTextColor(color_white)

	self.text.OnTextChanged = function()
		local text = self.text:GetValue()

		if (text:len() > PLUGIN.maxLength) then
			local newText = text:sub(1, PLUGIN.maxLength)

			self.text:SetValue(newText)
			self.text:SetText(newText)
			self.text:SetCaretPos(newText:len())

			surface.PlaySound("common/talk.wav")
		end
	end

	self:MakePopup()

	self.bEditable = false
	PLUGIN.panel = self
end

function PANEL:SetEditable(bValue)
	bValue = tobool(bValue)

	if (bValue == self.bEditable) then
		return
	end

	if (bValue) then
		self.close:SetText(L("save"))
		self.text:SetEditable(true)
		self.text:SetDisabled(false)
	else
		self.close:SetText(L("close"))
		self.text:SetEditable(false)
		self.text:SetDisabled(true)
	end

	self.bEditable = bValue
end

function PANEL:SetText(text)
	self.text:SetValue(text)
	self.pages[self.page] = text
end

function PANEL:SetPages(pages)
	self.pages = istable(pages) and table.Copy(pages) or {}
	self.page = self:GetFirstPage()
	self:LoadPage(self.page)
	self:UpdatePageEntry()
end

function PANEL:OnRemove()
	PLUGIN.panel = nil
end

vgui.Register("ixPaperEdit", PANEL, "DFrame")
