-- functions tab: code building blocks, add/edit with real lua

local PANEL = {}

function PANEL:Init()
    self.scale = ix.itemforge.Scale()
    self.theme = ix.itemforge.GetTheme()
    self._lastLayoutW = 0
    self.header = self:Add("DPanel")
    self.header:Dock(TOP)
    self.header:SetTall(36 * self.scale)
    self.header:DockMargin(12 * self.scale, 12 * self.scale, 12 * self.scale, 4 * self.scale)
    self.header.Paint = function() end
    self.list = self:Add("DScrollPanel")
    self.list:Dock(FILL)
    self.list:DockMargin(12 * self.scale, 0, 12 * self.scale, 12 * self.scale)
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
    return 1
end

function PANEL:SetData(data)
    data = data or {}
    self.data = data
    local funcs = data.functions or ix.itemforge.functions or {}
    ix.itemforge.CancelBatchedPopulate(self)
    self.header:Clear()
    self.list:Clear()
    local scale = self.scale
    local theme = self.theme
    local arr = {}
    for id, fn in pairs(funcs) do
        arr[#arr + 1] = { id = id, fn = fn }
    end
    table.sort(arr, function(a, b)
        return tostring(a.id):lower() < tostring(b.id):lower()
    end)

    local listW = self:GetLayoutWidth()
    local actionW = 148 * scale
    local dataW = math.max(1, listW - actionW)
    local colDefs = {
        { key = "name", label = "Name", w = 0.28 },
        { key = "id", label = "ID", w = 0.24 },
        { key = "creator", label = "Creator", w = 0.48 },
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
            draw.SimpleText(col.label, theme.fontSmall or "ixSmallFont", 6, h / 2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        x = x + cw
    end

    local function buildRow(entry)
        local id, fn = entry.id, entry.fn
        local row = self.list:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(48 * scale)
        row:DockMargin(0, 0, 0, 4)
        row.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.cardBg or Color(40, 44, 52))
        end
        local creatorLabel = ix.itemforge.ResolveCreatorLabel(self.data, fn.createdBy, fn.createdByName)
        local leftPart = row:Add("DPanel")
        leftPart:Dock(LEFT)
        leftPart:SetWide(dataW)
        leftPart:SetTall(48 * scale)
        leftPart.Paint = function() end
        local xPos = 0
        for i, col in ipairs(colDefs) do
            local cw = (i == #colDefs) and (dataW - xPos) or math.floor(dataW * col.w)
            local lbl = leftPart:Add("DLabel")
            local val = col.key == "name" and tostring(fn.name or id)
                or col.key == "id" and tostring(id)
                or creatorLabel
            lbl:SetText(val)
            lbl:SetFont(theme.fontSmall or "ixSmallFont")
            lbl:SetTextColor(theme.listText or color_white)
            lbl:Dock(LEFT)
            lbl:DockMargin(12 * scale, 0, 0, 0)
            lbl:SetWide(math.max(1, cw - 12 * scale))
            lbl:SetContentAlignment(4)
            xPos = xPos + cw
        end
        local editBtn = row:Add("DButton")
        editBtn:SetText("")
        editBtn:SetWide(70 * scale)
        editBtn:Dock(RIGHT)
        editBtn:DockMargin(0, 10 * scale, 8 * scale, 10 * scale)
        editBtn.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            draw.SimpleText("Edit", theme.fontSmall, w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        editBtn.DoClick = function()
            local toEdit = {
                id = fn.id or id,
                name = fn.name,
                tip = fn.tip,
                icon = fn.icon,
                code = fn.code,
            }
            self:OpenFunctionEditor(toEdit)
        end
        local delBtn = row:Add("DButton")
        delBtn:SetText("")
        delBtn:SetWide(70 * scale)
        delBtn:Dock(RIGHT)
        delBtn:DockMargin(0, 10 * scale, 8 * scale, 10 * scale)
        delBtn.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.btnDanger or Color(180, 70, 70))
            draw.SimpleText("Delete", theme.fontSmall, w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        delBtn.DoClick = function()
            net.Start("ixItemForgeDeleteFunction")
            net.WriteString(id)
            net.SendToServer()
            self:GetParent():GetParent():RequestData()
        end
    end
    if not self.addFnBtn then
        self.addFnBtn = self:Add("DButton")
        self.addFnBtn:Dock(BOTTOM)
        self.addFnBtn:SetTall(44 * scale)
        self.addFnBtn:DockMargin(12 * scale, 8, 12 * scale, 12 * scale)
        self.addFnBtn:SetText("")
        self.addFnBtn.Paint = function(s, w, h)
            draw.RoundedBox(8, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            draw.SimpleText("Add Function", theme.fontSmall, w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        self.addFnBtn.DoClick = function()
            self:OpenFunctionEditor({})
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

function PANEL:OpenFunctionEditor(fn)
    local scale = self.scale
    local theme = self.theme
    local frame = vgui.Create("DFrame")
    frame:SetSize(560 * scale, 520 * scale)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        local title = (fn and fn.id and fn.id ~= "") and "Edit Function" or "Add Function"
        draw.SimpleText(title, theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local scroll = frame:Add("DScrollPanel")
    scroll:Dock(FILL)
    scroll:DockMargin(12 * scale, 48 * scale, 12 * scale, 12 * scale)
    scroll.Paint = function(s, w, h)
        draw.RoundedBox((theme.contentRadius or 10) * scale, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
    end

    local function styledEntry(ent)
        ent.Paint = function(s, w, h)
            draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
            if s:IsEditing() or s:IsHovered() then
                draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, Color((theme.inputFocus or Color(52, 100, 180)).r, (theme.inputFocus or Color(52, 100, 180)).g, (theme.inputFocus or Color(52, 100, 180)).b, 60))
            end
            s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
        end
        return ent
    end

    local function addLabel(text)
        local lbl = scroll:Add("DLabel")
        lbl:Dock(TOP)
        lbl:SetText(text)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        lbl:SetTextColor(theme.listText or color_white)
        lbl:DockMargin(0, 10 * scale, 0, 2)
        return lbl
    end

    local isEdit = fn and fn.id and fn.id ~= ""
    addLabel("Function ID")
    local idEntry = scroll:Add("DTextEntry")
    idEntry:Dock(TOP)
    idEntry:SetTall(28 * scale)
    idEntry:DockMargin(0, 0, 0, 6)
    idEntry:SetValue(isEdit and tostring(fn.id) or "")
    idEntry:SetPlaceholderText("e.g. my_custom_use (unique, no spaces)")
    idEntry:SetFont(theme.fontSmall or "ixSmallFont")
    styledEntry(idEntry)
    if isEdit then
        idEntry:SetEnabled(false)
        idEntry:SetMouseInputEnabled(false)
        idEntry:SetTooltip("Function ID cannot be changed after creation.")
    end

    addLabel("Display Name")
    local nameEntry = scroll:Add("DTextEntry")
    nameEntry:Dock(TOP)
    nameEntry:SetTall(28 * scale)
    nameEntry:DockMargin(0, 0, 0, 6)
    nameEntry:SetValue(fn.name or "")
    nameEntry:SetPlaceholderText("e.g. eat, drink")
    nameEntry:SetFont(theme.fontSmall or "ixSmallFont")
    styledEntry(nameEntry)

    addLabel("Tip / Description")
    local tipEntry = scroll:Add("DTextEntry")
    tipEntry:Dock(TOP)
    tipEntry:SetTall(28 * scale)
    tipEntry:DockMargin(0, 0, 0, 6)
    tipEntry:SetValue(fn.tip or "")
    tipEntry:SetPlaceholderText("Shown in menu")
    tipEntry:SetFont(theme.fontSmall or "ixSmallFont")
    styledEntry(tipEntry)

    addLabel("Icon Path")
    local iconEntry = scroll:Add("DTextEntry")
    iconEntry:Dock(TOP)
    iconEntry:SetTall(28 * scale)
    iconEntry:DockMargin(0, 0, 0, 6)
    iconEntry:SetValue(fn.icon or "icon16/cog.png")
    iconEntry:SetPlaceholderText("icon16/cog.png")
    iconEntry:SetFont(theme.fontSmall or "ixSmallFont")
    styledEntry(iconEntry)

    addLabel("Lua Code")
    local codeWrap = scroll:Add("DScrollPanel")
    codeWrap:Dock(TOP)
    codeWrap:SetTall(320 * scale)
    codeWrap:DockMargin(0, 0, 0, 12 * scale)
    codeWrap.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, Color((theme.inputBorder or Color(70, 74, 88)).r, (theme.inputBorder or Color(70, 74, 88)).g, (theme.inputBorder or Color(70, 74, 88)).b, 80))
    end
    local codeVBar = codeWrap:GetVBar()
    if IsValid(codeVBar) then
        codeVBar:SetWide(10 * scale)
        codeVBar.Paint = function(s, w, h)
            draw.RoundedBox(4, 2, 0, w - 4, h, Color(32, 34, 42, 220))
        end
        if IsValid(codeVBar.btnGrip) then
            codeVBar.btnGrip.Paint = function(s, w, h)
                draw.RoundedBox(4, 2, 2, w - 4, h - 4, theme.inputFocus or Color(52, 100, 180, 200))
            end
        end
    end
    local codeEntry = codeWrap:Add("DTextEntry")
    codeEntry:Dock(TOP)
    codeEntry:SetMultiline(true)
    codeEntry:SetTall(320 * scale)
    codeEntry:SetValue(fn.code or "-- e.g.\nNotify('Used!')\nreturn true -- consume")
    codeEntry:SetFont(theme.fontSmall or "ixSmallFont")
    if codeEntry.SetVerticalScrollbarEnabled then codeEntry:SetVerticalScrollbarEnabled(true) end
    if codeEntry.SetEnterAllowed then codeEntry:SetEnterAllowed(true) end
    codeEntry.Paint = function(s, w, h)
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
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
        if name == "" then
            if LocalPlayer().Notify then LocalPlayer():Notify("Display name is required.") end
            return
        end
        local payload = {
            name = name,
            tip = tipEntry:GetValue():Trim(),
            icon = iconEntry:GetValue():Trim(),
            code = codeEntry:GetValue() or ""
        }
        if isEdit then
            payload.existingId = fn.id
        else
            local nid = idEntry:GetValue():Trim():gsub("%s+", "_")
            if nid == "" then
                if LocalPlayer().Notify then LocalPlayer():Notify("Function ID is required.") end
                return
            end
            local funcs = ix.itemforge.functions or {}
            if funcs[nid] then
                if LocalPlayer().Notify then LocalPlayer():Notify("That function ID is already in use.") end
                return
            end
            payload.id = nid
        end
        net.Start("ixItemForgeSaveFunction")
        net.WriteTable(payload)
        net.SendToServer()
        frame:Remove()
        if IsValid(self) and self.GetParent and self:GetParent():GetParent() and IsValid(self:GetParent():GetParent()) then
            self:GetParent():GetParent():RequestData()
        end
    end
end

vgui.Register("ixItemForgeTabFunctions", PANEL, "DPanel")
