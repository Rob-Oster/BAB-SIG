-- qualities tab: list with columns + search, add/edit. nil is always an option for items.

local PANEL = {}

function PANEL:Init()
    local scale = ix.itemforge.Scale()
    self.scale = scale
    self.theme = ix.itemforge.GetTheme()
    self.searchFilter = ""
    -- Search above column headers
    self.searchPanel = self:Add("DPanel")
    self.searchPanel:Dock(TOP)
    self.searchPanel:SetTall(32 * scale)
    self.searchPanel:DockMargin(12 * scale, 12 * scale, 12 * scale, 4 * scale)
    self.searchPanel.Paint = function() end
    self.searchEntry = self.searchPanel:Add("DTextEntry")
    self.searchEntry:Dock(FILL)
    self.searchEntry:SetPlaceholderText("Search by name or ID...")
    self.searchEntry:SetFont(self.theme.fontSmall or "ixSmallFont")
    self.searchEntry.Paint = function(s, w, h)
        local th = ix.itemforge.GetTheme()
        draw.RoundedBox((th.inputRadius or 6) * scale, 0, 0, w, h, th.inputBg or Color(24, 26, 32))
        if s:IsEditing() or s:IsHovered() then
            draw.RoundedBox((th.inputRadius or 6) * scale, 0, 0, w, h, Color((th.inputFocus or Color(52, 100, 180)).r, (th.inputFocus or Color(52, 100, 180)).g, (th.inputFocus or Color(52, 100, 180)).b, 60))
        end
        s:DrawTextEntryText(th.inputText or color_white, th.inputFocus or color_white, th.inputPlaceholder or Color(120, 124, 140))
    end
    self.searchEntry.OnValueChange = function(s, val)
        self.searchFilter = (val and val:Trim():lower()) or ""
        if self.data then self:SetData(self.data) end
    end
    self.header = self:Add("DPanel")
    self.header:Dock(TOP)
    self.header:SetTall(36 * scale)
    self.header:DockMargin(12 * scale, 0, 12 * scale, 2 * scale)
    self.header.Paint = function() end
    self.list = self:Add("DScrollPanel")
    self.list:Dock(FILL)
    self.list:DockMargin(12 * scale, 4 * scale, 12 * scale, 12 * scale)
    self._lastLayoutW = 0
end

function PANEL:OnSizeChanged(w, h)
    if type(w) == "number" and w > 0 and w ~= self._lastLayoutW and self.data then
        self._lastLayoutW = w
        timer.Simple(0, function()
            if not IsValid(self) then return end
            self:SetData(self.data)
        end)
    end
end

function PANEL:GetLayoutWidth()
    local listW = self.list and self.list:GetWide() or 0
    if listW > 0 then return listW end
    local selfW = self:GetWide() or 0
    if selfW > 0 then return math.max(1, selfW - 24 * (self.scale or 1)) end
    local parent = self.GetParent and self:GetParent()
    if parent and IsValid(parent) then
        local pw = parent:GetWide() or 0
        if pw > 0 then return math.max(1, pw - 24 * (self.scale or 1)) end
    end
    return 1
end

function PANEL:SetData(data)
    data = data or {}
    self.data = data
    local qualities = data.qualities or ix.itemforge.qualities or {}
    ix.itemforge.CancelBatchedPopulate(self)
    local scale = self.scale
    local theme = self.theme
    local filter = self.searchFilter or ""
    -- filter and sort into array
    local arr = {}
    for id, q in pairs(qualities) do
        local name = tostring(q.name or id):lower()
        local idStr = tostring(id):lower()
        local creator = ix.itemforge.ResolveCreatorLabel(self.data, q.createdBy, q.createdByName):lower()
        if filter == "" or name:find(filter, 1, true) or idStr:find(filter, 1, true) or creator:find(filter, 1, true) then
            table.insert(arr, { id = id, q = q })
        end
    end
    table.sort(arr, function(a, b) return tostring(a.id):lower() < tostring(b.id):lower() end)
    -- build header
    self.header:Clear()
    local listW = self:GetLayoutWidth()
    local actionW = 148 * scale
    local dataW = math.max(1, listW - actionW)
    local colDefs = {
        { key = "id", label = "ID", w = 0.24 },
        { key = "name", label = "Name", w = 0.30 },
        { key = "creator", label = "Creator", w = 0.46 }
    }
    local x = 0
    for i, col in ipairs(colDefs) do
        local cw = (i == #colDefs) and (dataW - x) or math.floor(dataW * col.w)
        local btn = self.header:Add("DButton")
        btn:SetPos(x, 0)
        btn:SetSize(cw, 36 * scale)
        btn:SetText("")
        btn.Paint = function(s, w, h)
            draw.RoundedBox(0, 0, 0, w, h, theme.listHeaderBg or Color(50, 54, 64))
            draw.SimpleText(col.label, theme.fontSmall or "ixSmallFont", 6, h/2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        x = x + cw
    end
    self.list:Clear()

    local function buildRow(entry)
        local id, q = entry.id, entry.q
        local row = self.list:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(48 * scale)
        row:DockMargin(0, 0, 0, 4)
        row.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.cardBg or Color(40, 44, 52))
        end
        local leftPart = row:Add("DPanel")
        leftPart:Dock(LEFT)
        leftPart:SetWide(dataW)
        leftPart:SetTall(48 * scale)
        leftPart.Paint = function() end
        local creatorLabel = ix.itemforge.ResolveCreatorLabel(self.data, q.createdBy, q.createdByName)
        local xPos = 0
        for i, col in ipairs(colDefs) do
            local cw = (i == #colDefs) and (dataW - xPos) or math.floor(dataW * col.w)
            local lbl = leftPart:Add("DLabel")
            local val = col.key == "id" and tostring(id)
                or col.key == "name" and tostring(q.name or id)
                or creatorLabel
            lbl:SetText(val)
            lbl:SetFont(theme.fontSmall or "ixSmallFont")
            lbl:SetTextColor(theme.listText or color_white)
            lbl:Dock(LEFT)
            lbl:SetWide(math.max(1, cw - 6))
            lbl:DockMargin(6, 0, 0, 0)
            lbl:SetContentAlignment(4)
            xPos = xPos + cw
        end
        local editBtn = row:Add("DButton")
        editBtn:SetText("")
        editBtn:SetWide(70 * scale)
        editBtn:Dock(RIGHT)
        editBtn:DockMargin(0, 10 * scale, 8 * scale, 10 * scale)
        editBtn.Paint = function(s, w, h)
            w = w or s:GetWide() or 0
            h = h or s:GetTall() or 0
            if w <= 0 or h <= 0 then return end
            draw.RoundedBox(6, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            if s:IsHovered() then draw.RoundedBox(6, 0, 0, w, h, theme.btnPrimaryHover or Color(62, 140, 220)) end
            draw.SimpleText("Edit", theme.fontSmall or "ixSmallFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        editBtn.DoClick = function()
            local toEdit = { id = id, name = q.name, tooltipColor = q.tooltipColor, backgroundColor = q.backgroundColor }
            self:OpenQualityEditor(toEdit)
        end
        local delBtn = row:Add("DButton")
        delBtn:SetText("")
        delBtn:SetWide(70 * scale)
        delBtn:Dock(RIGHT)
        delBtn:DockMargin(0, 10 * scale, 8 * scale, 10 * scale)
        delBtn.Paint = function(s, w, h)
            w = w or s:GetWide() or 0
            h = h or s:GetTall() or 0
            if w <= 0 or h <= 0 then return end
            draw.RoundedBox(6, 0, 0, w, h, theme.btnDanger or Color(180, 70, 70))
            if s:IsHovered() then draw.RoundedBox(6, 0, 0, w, h, theme.btnDangerHover or Color(200, 85, 85)) end
            draw.SimpleText("Delete", theme.fontSmall or "ixSmallFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        delBtn.DoClick = function()
            net.Start("ixItemForgeDeleteQuality")
            net.WriteString(id)
            net.SendToServer()
            self:GetParent():GetParent():RequestData()
        end
    end
    if not self.addBtn then
        self.addBtn = self:Add("DButton")
        self.addBtn:Dock(BOTTOM)
        self.addBtn:SetTall(44 * scale)
        self.addBtn:DockMargin(12 * scale, 8, 12 * scale, 12 * scale)
        self.addBtn:SetText("")
        self.addBtn.Paint = function(s, w, h)
            draw.RoundedBox(8, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            draw.SimpleText("Add Quality", theme.fontSmall, w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        self.addBtn.DoClick = function()
            self:OpenQualityEditor({})
        end
    end

    local function finishPopulate()
        if not IsValid(self) then return end
        self:InvalidateLayout(true)
        if self.list then
            self.list:InvalidateLayout(true)
            local canvas = self.list.GetCanvas and self.list:GetCanvas() or self.list.Canvas
            if canvas and IsValid(canvas) then canvas:InvalidateLayout(true) end
        end
    end

    ix.itemforge.RunBatchedPopulate(self, arr, buildRow, finishPopulate, 100)
end

local function qualityTableToColor(c)
    if not c then return Color(255, 255, 255, 255) end
    local r = c.r or c[1] or 255
    local g = c.g or c[2] or 255
    local b = c.b or c[3] or 255
    local a = c.a or c[4] or 255
    return Color(r, g, b, a)
end

local function colorToPayload(col)
    if not col then return nil end
    return { r = col.r, g = col.g, b = col.b, a = col.a }
end

function PANEL:OpenQualityEditor(q)
    local scale = self.scale
    local theme = self.theme
    local frame = vgui.Create("DFrame")
    frame:SetSize(420 * scale, 520 * scale)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        local title = (q and q.id and q.id ~= "") and "Edit Quality" or "Add Quality"
        draw.SimpleText(title, theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local scroll = frame:Add("DScrollPanel")
    scroll:Dock(FILL)
    scroll:DockMargin(12 * scale, 48 * scale, 12 * scale, 12 * scale)
    scroll.Paint = function(s, w, h)
        draw.RoundedBox((theme.contentRadius or 10) * scale, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
    end

    frame.tooltipColor = qualityTableToColor(q.tooltipColor)
    frame.backgroundColor = qualityTableToColor(q.backgroundColor or { 60, 60, 80, 255 })

    local function addLabel(text)
        local lbl = scroll:Add("DLabel")
        lbl:Dock(TOP)
        lbl:SetText(text)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        lbl:SetTextColor(theme.listText or color_white)
        lbl:DockMargin(0, 10 * scale, 0, 2)
        return lbl
    end

    addLabel("Name")
    local nameEntry = scroll:Add("DTextEntry")
    nameEntry:Dock(TOP)
    nameEntry:SetTall(28 * scale)
    nameEntry:DockMargin(0, 0, 0, 6)
    nameEntry:SetValue(q.name or "")
    nameEntry:SetPlaceholderText("Quality name")
    nameEntry:SetFont(theme.fontSmall or "ixSmallFont")
    nameEntry.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
    end

    addLabel("ID (optional)")
    local idEntry = scroll:Add("DTextEntry")
    idEntry:Dock(TOP)
    idEntry:SetTall(28 * scale)
    idEntry:DockMargin(0, 0, 0, 6)
    idEntry:SetValue(q.id or "")
    idEntry:SetPlaceholderText("e.g. common")
    idEntry:SetFont(theme.fontSmall or "ixSmallFont")
    idEntry.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
    end

    local function openColorPicker(currentCol, onApply)
        local pick = vgui.Create("DFrame")
        pick:SetSize(280, 320)
        pick:Center()
        pick:SetTitle("Pick color")
        pick:MakePopup()
        local mixer = pick:Add("DColorMixer")
        mixer:Dock(FILL)
        mixer:DockMargin(8, 36, 8, 8)
        mixer:SetColor(currentCol or Color(255, 255, 255))
        mixer:SetAlphaBar(true)
        local ok = pick:Add("DButton")
        ok:Dock(BOTTOM)
        ok:SetTall(36)
        ok:DockMargin(8, 4, 8, 8)
        ok:SetText("Apply")
        ok.DoClick = function()
            onApply(mixer:GetColor())
            pick:Remove()
        end
    end

    addLabel("Tooltip text color")
    local tcRow = scroll:Add("DPanel")
    tcRow:Dock(TOP)
    tcRow:SetTall(32 * scale)
    tcRow:DockMargin(0, 0, 0, 6)
    tcRow.Paint = function() end
    local tcSwatch = tcRow:Add("DButton")
    tcSwatch:SetText("")
    tcSwatch:SetWide(80 * scale)
    tcSwatch:Dock(LEFT)
    tcSwatch.Paint = function(s, w, h)
        draw.RoundedBox(4, 0, 0, w, h, frame.tooltipColor or Color(255, 255, 255))
        draw.RoundedBox(4, 0, 0, w, h, Color(255, 255, 255, 80))
    end
    tcSwatch.DoClick = function()
        openColorPicker(frame.tooltipColor, function(col)
            frame.tooltipColor = col
        end)
    end
    local tcLbl = tcRow:Add("DLabel")
    tcLbl:Dock(FILL)
    tcLbl:DockMargin(8, 0, 0, 0)
    tcLbl:SetText("Click to open color picker")
    tcLbl:SetFont(theme.fontSmall or "ixSmallFont")
    tcLbl:SetTextColor(theme.listTextDim or Color(160, 164, 176))

    addLabel("Tooltip background color")
    local bgRow = scroll:Add("DPanel")
    bgRow:Dock(TOP)
    bgRow:SetTall(32 * scale)
    bgRow:DockMargin(0, 0, 0, 6)
    bgRow.Paint = function() end
    local bgSwatch = bgRow:Add("DButton")
    bgSwatch:SetText("")
    bgSwatch:SetWide(80 * scale)
    bgSwatch:Dock(LEFT)
    bgSwatch.Paint = function(s, w, h)
        draw.RoundedBox(4, 0, 0, w, h, frame.backgroundColor or Color(60, 60, 80))
        draw.RoundedBox(4, 0, 0, w, h, Color(255, 255, 255, 80))
    end
    bgSwatch.DoClick = function()
        openColorPicker(frame.backgroundColor, function(col)
            frame.backgroundColor = col
        end)
    end
    local bgLbl = bgRow:Add("DLabel")
    bgLbl:Dock(FILL)
    bgLbl:DockMargin(8, 0, 0, 0)
    bgLbl:SetText("Click to open color picker")
    bgLbl:SetFont(theme.fontSmall or "ixSmallFont")
    bgLbl:SetTextColor(theme.listTextDim or Color(160, 164, 176))

    addLabel("Tooltip preview (as on item)")
    local preview = scroll:Add("DPanel")
    preview:Dock(TOP)
    preview:SetTall(44 * scale)
    preview:DockMargin(0, 4, 0, 12)
    preview.Paint = function(s, w, h)
        local bg = frame.backgroundColor or Color(60, 60, 80, 255)
        local textCol = frame.tooltipColor or Color(255, 255, 255, 255)
        local name = (nameEntry:GetValue():Trim() ~= "") and nameEntry:GetValue():Trim() or "Quality name"
        draw.RoundedBox(4, 0, 0, w, h, bg)
        draw.SimpleText(name, theme.fontSmall or "ixSmallFont", 10 * scale, h / 2, textCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local saveBtn = frame:Add("DButton")
    saveBtn:Dock(BOTTOM)
    saveBtn:SetTall(44 * scale)
    saveBtn:DockMargin(12 * scale, 0, 12 * scale, 12 * scale)
    saveBtn:SetText("")
    saveBtn.Paint = function(s, w, h)
        local col = theme.btnPrimary or Color(52, 120, 200)
        if s:IsHovered() then col = theme.btnPrimaryHover or Color(62, 140, 220) end
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, col)
        draw.SimpleText("Save", theme.fontSmall or "ixSmallFont", w/2, h/2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    saveBtn.DoClick = function()
        local name = nameEntry:GetValue():Trim()
        if name == "" then return end
        local id = idEntry:GetValue():Trim()
        if id == "" then id = name:gsub("%s+", "_") end
        local payload = { id = id, name = name }
        payload.tooltipColor = colorToPayload(frame.tooltipColor)
        payload.backgroundColor = colorToPayload(frame.backgroundColor)
        net.Start("ixItemForgeSaveQuality")
        net.WriteTable(payload)
        net.SendToServer()
        frame:Remove()
        if IsValid(self) and self.GetParent and self:GetParent() and self:GetParent():GetParent() and IsValid(self:GetParent():GetParent()) then
            self:GetParent():GetParent():RequestData()
        end
    end
end

vgui.Register("ixItemForgeTabQualities", PANEL, "DPanel")
