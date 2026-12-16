local PANEL = {}

AccessorFunc(PANEL, "itemID", "ItemID", FORCE_NUMBER)

local maxLength = ix.functionality and ix.functionality.TITLE_MAX or 32
local minLength = ix.functionality and ix.functionality.TITLE_MIN or 3

function PANEL:Init()
	if (IsValid(ix.gui.itemRename)) then
		ix.gui.itemRename:Remove()
	end

	self:SetSize(420, 180)
	self:Center()
	self:SetBackgroundBlur(true)
	self:SetDeleteOnClose(true)
	self:SetTitle("Set Title")

	self.saveButton = self:Add("DButton")
	self.saveButton:Dock(BOTTOM)
	self.saveButton:DockMargin(0, 4, 0, 0)
	self.saveButton:SetText("Save")
	self.saveButton.DoClick = function()
		local txt = string.Trim(self.text:GetValue())

		if (string.len(txt) < minLength) then
			ix.util.Notify("The title is too short.")
			return
		end

		if (string.len(txt) > maxLength) then
			ix.util.Notify("The title is too long. Max " .. maxLength .. " characters.")
			return
		end

		netstream.Start("ixFunctionalitySetTitle", self.itemID, txt)
		self:Close()
	end

	self.text = self:Add("DTextEntry")
	self.text:SetMultiline(false)
	self.text:SetEditable(true)
	self.text:Dock(FILL)
	self.text:SetFont("ixMenuButtonFont")

	self.text.OnTextChanged = function()
		local text = self.text:GetValue()

		if (text:len() > maxLength) then
			local newText = text:sub(1, maxLength)

			self.text:SetValue(newText)
			self.text:SetText(newText)
			self.text:SetCaretPos(newText:len())
			surface.PlaySound("common/talk.wav")
		end
	end

	self:MakePopup()
	ix.gui.itemRename = self
end

vgui.Register("ixItemRename", PANEL, "DFrame")
