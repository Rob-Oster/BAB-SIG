-- item library tab - every template, sortable by column

local PANEL = {}

function PANEL:Init()
    local scale = ix.itemforge.Scale()
    self.scale = scale
    self.theme = ix.itemforge.GetTheme()
    self.sortCol = "uniqueID"
    self.sortAsc = true
    self._lastLayoutW = 0
    self.searchFilter = ""
    -- Search above column headers (dock order: top panels first = higher on screen)
    self.searchPanel = self:Add("DPanel")
    self.searchPanel:Dock(TOP)
    self.searchPanel:SetTall(32 * scale)
    self.searchPanel:DockMargin(12 * scale, 12 * scale, 12 * scale, 4 * scale)
    self.searchPanel.Paint = function() end
    self.searchEntry = self.searchPanel:Add("DTextEntry")
    self.searchEntry:Dock(FILL)
    self.searchEntry:SetPlaceholderText("Search by name, ID, category...")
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
    self.list = self:Add("DScrollPanel")
    self.list:Dock(FILL)
    self.list:DockMargin(12 * scale, 4 * scale, 12 * scale, 12 * scale)
end

-- when we get a real width (after frame layout), re-apply SetData so columns use full width
function PANEL:OnSizeChanged(w, h)
    if type(w) == "number" and w > 0 and w ~= self._lastLayoutW and self.data then
        self._lastLayoutW = w
        timer.Simple(0, function()
            if not IsValid(self) then return end
            self:SetData(self.data)
        end)
    end
end

-- use actual panel/list width; fall back to parent so first layout works before we have our own size
function PANEL:GetLayoutWidth()
    local listW = self.list and self.list:GetWide() or 0
    if listW > 0 then return listW end
    local selfW = self:GetWide() or 0
    if selfW > 0 then return selfW - 24 * (self.scale or 1) end
    local parent = self.GetParent and self:GetParent()
    if parent and IsValid(parent) then
        local pw = parent:GetWide() or 0
        if pw > 0 then return math.max(1, pw - 24 * (self.scale or 1)) end
    end
    return 1
end

function PANEL:BuildHeader()
    self.header:Clear()
    local scale = self.scale
    local theme = self.theme
    local headerW = self:GetLayoutWidth()
    local actionW = 160 * scale
    local headerDataW = math.max(1, headerW - actionW)
    local cols = {
        { key = "uniqueID", label = "Unique ID", w = 0.17 },
        { key = "name", label = "Name", w = 0.17 },
        { key = "base", label = "Base", w = 0.12 },
        { key = "category", label = "Category", w = 0.14 },
        { key = "createdBy", label = "Creator", w = 0.17 },
        { key = "description", label = "Description", w = 0.23 },
    }
    local x = 0
    for i, col in ipairs(cols) do
        local cw = (i == #cols) and (headerDataW - x) or math.floor(headerDataW * col.w)
        local btn = self.header:Add("DButton")
        btn:SetPos(x, 0)
        btn:SetSize(cw, 36 * scale)
        btn:SetText("")
        btn.colKey = col.key
        local isLastCol = (i == #cols)
        btn.Paint = function(s, w, h)
            local hdrCol = theme.listHeaderBg or Color(50, 54, 64)
            draw.RoundedBox(0, 0, 0, w, h, hdrCol)
            local txt = col.label
            if self.sortCol == col.key then txt = txt .. (self.sortAsc and " ^" or " v") end
            draw.SimpleText(txt, theme.fontSmall or "ixSmallFont", 6, h/2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            -- column separator on the right (1px, use integer position to avoid double-draw)
            if not isLastCol then
                local sepCol = theme.listHeaderSeparator or Color(32, 34, 42)
                draw.RoundedBox(0, math.floor(w) - 1, 4, 1, h - 8, sepCol)
            end
        end
        btn.DoClick = function()
            if self.sortCol == col.key then self.sortAsc = not self.sortAsc else self.sortCol = col.key self.sortAsc = true end
            self:SetData(self.data)
        end
        x = x + cw
    end
end

function PANEL:SetData(data)
    data = data or {}
    self.data = data
    local templates = data.templates or ix.itemforge.templates or {}
    ix.itemforge.CancelBatchedPopulate(self)
    self:BuildHeader()
    self.list:Clear()
    local scale = self.scale
    local theme = self.theme
    local arr = {}
    for uid, t in pairs(templates) do
        t.uniqueID = t.uniqueID or uid
        table.insert(arr, t)
    end
    local filter = (self.searchFilter and self.searchFilter:Trim() ~= "") and self.searchFilter:Trim():lower() or nil
    if filter then
        local filtered = {}
        for _, t in ipairs(arr) do
            local name = tostring(t.name or ""):lower()
            local uidStr = tostring(t.uniqueID or ""):lower()
            local cat = tostring(t.category or ""):lower()
            local desc = tostring(t.description or ""):lower()
            local creator = ix.itemforge.ResolveCreatorLabel(self.data, t.createdBy, t.createdByName):lower()
            if name:find(filter, 1, true) or uidStr:find(filter, 1, true) or cat:find(filter, 1, true) or desc:find(filter, 1, true) or creator:find(filter, 1, true) then
                table.insert(filtered, t)
            end
        end
        arr = filtered
    end
    table.sort(arr, function(a, b)
        local va = self.sortCol == "createdBy"
            and ix.itemforge.ResolveCreatorLabel(self.data, a.createdBy, a.createdByName)
            or (a[self.sortCol] or "")
        local vb = self.sortCol == "createdBy"
            and ix.itemforge.ResolveCreatorLabel(self.data, b.createdBy, b.createdByName)
            or (b[self.sortCol] or "")
        if self.sortAsc then return tostring(va) < tostring(vb) else return tostring(va) > tostring(vb) end
    end)
    local listW = self:GetLayoutWidth()
    local actionW = 160 * scale
    local dataW = math.max(1, listW - actionW)
    local colDefs = {{key="uniqueID", w=0.17}, {key="name", w=0.17}, {key="base", w=0.12}, {key="category", w=0.14}, {key="createdBy", w=0.17}, {key="description", w=0.23}}

    local function buildRow(t, i)
        local row = self.list:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(52 * scale)
        row:DockMargin(0, 0, 0, 2)
        row.template = t
        local bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58))
        row.Paint = function(s, w, h)
            if s:IsHovered() then bg = theme.listRowHover or Color(58, 62, 74) else bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58)) end
            draw.RoundedBox(4, 0, 0, w, h, bg)
        end
        local uid = t.uniqueID or ""
        local name = t.name or "-"
        local base = t.base or "-"
        local cat = t.category or "-"
        local by = ix.itemforge.ResolveCreatorLabel(self.data, t.createdBy, t.createdByName)
        local desc = t.description or "-"
        local leftPart = row:Add("DPanel")
        leftPart:Dock(LEFT)
        leftPart:SetWide(dataW)
        leftPart:SetTall(52 * scale)
        leftPart.Paint = function() end
        leftPart.cols = {}
        local x = 0
        for colIdx, col in ipairs(colDefs) do
            local cw = (colIdx == #colDefs) and (dataW - x) or math.floor(dataW * col.w)
            local val = col.key == "uniqueID" and uid or col.key == "name" and name or col.key == "base" and base or col.key == "category" and cat or col.key == "createdBy" and by or desc
            local colPanel = leftPart:Add("DPanel")
            colPanel:Dock(LEFT)
            colPanel:SetWide(cw)
            colPanel.Paint = function() end
            table.insert(leftPart.cols, colPanel)
            local lbl = colPanel:Add("DLabel")
            lbl:Dock(TOP)
            lbl:SetWide(math.max(1, cw - 6))
            lbl:SetWrap(true)
            lbl:SetAutoStretchVertical(true)
            lbl:SetText(tostring(val))
            lbl:SetFont(theme.fontSmall or "ixSmallFont")
            lbl:SetTextColor(theme.listText or color_white)
            lbl:DockMargin(6, 4, 0, 4)
            lbl:SetContentAlignment(4)
            x = x + cw
        end
        -- Action strip: right-aligned, vertically centered button group (match Qualities tab style: 70px, RoundedBox 6)
        local actionWrap = row:Add("DPanel")
        actionWrap:Dock(RIGHT)
        actionWrap:SetWide(actionW)
        actionWrap:SetTall(52 * scale)
        actionWrap.Paint = function() end
        local btnH = 28 * scale
        local btnW = 70 * scale
        local btnGap = 8 * scale
        local btnContainer = actionWrap:Add("DPanel")
        btnContainer:SetSize(btnW + btnGap + btnW, btnH)
        btnContainer.Paint = function() end
        actionWrap.btnContainer = btnContainer
        actionWrap.PerformLayout = function(s, w, h)
            local bc = s.btnContainer
            if IsValid(bc) then
                bc:SetPos(w - bc:GetWide(), math.max(0, (h - bc:GetTall()) * 0.5))
            end
        end
        local editBtn = btnContainer:Add("DButton")
        editBtn:SetText("")
        editBtn:SetSize(btnW, btnH)
        editBtn:Dock(RIGHT)
        editBtn:DockMargin(0, 0, btnGap, 0)
        editBtn.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            if s:IsHovered() then draw.RoundedBox(6, 0, 0, w, h, theme.btnPrimaryHover or Color(62, 140, 220)) end
            draw.SimpleText("Edit", theme.fontSmall or "ixSmallFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        editBtn.DoClick = function()
            local ed = vgui.Create("ixItemForgeEditor")
            ed:SetTemplate(t)
            ed:SetCallback(function() if IsValid(ix.gui.itemforge) then ix.gui.itemforge:RequestData() end end)
        end
        local delBtn = btnContainer:Add("DButton")
        delBtn:SetText("")
        delBtn:SetSize(btnW, btnH)
        delBtn:Dock(RIGHT)
        delBtn:DockMargin(0, 0, 0, 0)
        delBtn.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.btnDanger or Color(180, 70, 70))
            if s:IsHovered() then draw.RoundedBox(6, 0, 0, w, h, theme.btnDangerHover or Color(200, 85, 85)) end
            draw.SimpleText("Delete", theme.fontSmall or "ixSmallFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        delBtn.DoClick = function()
            local name = t.name or uid
            Derma_Query(
                "Remove this template from the library?\n\nIt moves to Backup so existing items in inventories/world can keep working until you permanently delete it from Backup.\n\n"
                    .. (name ~= uid and ("\"" .. tostring(name) .. "\"") or uid),
                "Delete item",
                "Delete",
                function()
                    net.Start("ixItemForgeDeleteTemplate")
                    net.WriteString(uid)
                    net.SendToServer()
                    if IsValid(ix.gui.itemforge) then
                        ix.itemforge.templates = ix.itemforge.templates or {}
                        ix.itemforge.templates[uid] = nil
                        ix.gui.itemforge.data = ix.gui.itemforge.data or {}
                        ix.gui.itemforge.data.templates = ix.itemforge.templates
                        ix.gui.itemforge:RefreshAllTabs()
                    end
                end,
                "Cancel",
                function() end
            )
        end
        -- Keep a stable row height; per-row delayed height mutation caused visual jitter.
    end
    if not self.newBtn then
        self.newBtn = self:Add("DButton")
        self.newBtn:Dock(BOTTOM)
        self.newBtn:SetTall(44 * scale)
        self.newBtn:DockMargin(12 * scale, 8, 12 * scale, 12 * scale)
        self.newBtn:SetText("")
        self.newBtn.Paint = function(s, w, h)
            draw.RoundedBox(8, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            if s:IsHovered() then draw.RoundedBox(8, 0, 0, w, h, theme.btnPrimaryHover or Color(62, 140, 220)) end
            draw.SimpleText("Create New Item", theme.fontSmall, w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        self.newBtn.DoClick = function()
            local ed = vgui.Create("ixItemForgeEditor")
            ed:SetTemplate({})
            ed:SetCallback(function() if IsValid(ix.gui.itemforge) then ix.gui.itemforge:RequestData() end end)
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

vgui.Register("ixItemForgeTabLibrary", PANEL, "DPanel")
