local PANEL = {}

function PANEL:Init()
    self:SetSize(400, 200)
    self:Center()
    self:MakePopup()
    self:SetTitle("Intercom")
    self:SetSkin("Default")

    self.entry = self:Add("DTextEntry")
    self.entry:SetMultiline(true)
    self.entry:Dock(TOP)
    self.entry:DockMargin(8, 8, 8, 8)
    self.entry:SetTall(100)
    self.entry:SetPlaceholderText("Enter your facility-wide message...")

    self.sendBtn = self:Add("DButton")
    self.sendBtn:Dock(BOTTOM)
    self.sendBtn:DockMargin(8, 0, 8, 8)
    self.sendBtn:SetTall(32)
    self.sendBtn:SetText("Send")

    self.sendBtn.DoClick = function()
        local text = self.entry:GetValue()
        if not text or string.Trim(text) == "" then
            LocalPlayer():Notify("You must enter a message.")
            return
        end
        net.Start("ixIntercomSendMessage")
        net.WriteString(string.Trim(text))
        net.SendToServer()
        self:Remove()
    end
end

vgui.Register("ixIntercomPanel", PANEL, "DFrame")
