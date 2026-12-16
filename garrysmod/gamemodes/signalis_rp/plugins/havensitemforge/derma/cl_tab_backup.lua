-- backup tab - recently binned templates, restore or nuke for good

local PANEL = {}

function PANEL:Init()
    self.scale = ix.itemforge.Scale()
    self.theme = ix.itemforge.GetTheme()
    self.list = self:Add("DScrollPanel")
    self.list:Dock(FILL)
    self.list:DockMargin(12 * self.scale, 12 * self.scale, 12 * self.scale, 12 * self.scale)
end

function PANEL:SetData(data)
    local d = (data ~= nil and data) or {}
    self.data = d
    -- use frame data first, then global (updated by ReceiveData / SyncBackupList)
    local backup = (d.backup and type(d.backup) == "table") and d.backup or (ix.itemforge.backup or {})
    ix.itemforge.CancelBatchedPopulate(self)
    self.list:Clear()
    local scale = self.scale
    local theme = self.theme

    local arr = {}
    for uid, t in pairs(backup) do
        arr[#arr + 1] = { uid = uid, template = t }
    end
    table.sort(arr, function(a, b)
        return tostring(a.uid):lower() < tostring(b.uid):lower()
    end)

    local function buildRow(entry)
        local uid, t = entry.uid, entry.template
        local row = self.list:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(52 * scale)
        row:DockMargin(0, 0, 0, 4)
        row.Paint = function(s, w, h)
            draw.RoundedBox(6, 0, 0, w, h, theme.cardBg or Color(40, 44, 52))
        end
        local lbl = row:Add("DLabel")
        lbl:SetText((t.name or uid) .. " (" .. (t.uniqueID or uid) .. ")")
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        lbl:SetTextColor(theme.listText or color_white)
        lbl:Dock(LEFT)
        lbl:DockMargin(12 * scale, 0, 0, 0)
        lbl:SetWide(300 * scale)
        local restoreBtn = row:Add("DButton")
        restoreBtn:SetText("")
        restoreBtn:SetWide(80 * scale)
        restoreBtn:Dock(RIGHT)
        restoreBtn:DockMargin(0, 10 * scale, 8 * scale, 10 * scale)
        restoreBtn.Paint = function(s, w, h)
            w = w or s:GetWide() or 0
            h = h or s:GetTall() or 0
            if w <= 0 or h <= 0 then return end
            draw.RoundedBox(6, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
            draw.SimpleText("Restore", theme.fontSmall or "ixSmallFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        restoreBtn.DoClick = function()
            net.Start("ixItemForgeRestoreTemplate")
            net.WriteString(uid)
            net.SendToServer()
            self:GetParent():GetParent():RequestData()
        end
        local permBtn = row:Add("DButton")
        permBtn:SetText("")
        -- Wide enough for "Delete forever" at fontSmall (90*scale clipped the label)
        permBtn:SetWide(158 * scale)
        permBtn:Dock(RIGHT)
        permBtn:DockMargin(0, 10 * scale, 8 * scale, 10 * scale)
        permBtn.Paint = function(s, w, h)
            w = w or s:GetWide() or 0
            h = h or s:GetTall() or 0
            if w <= 0 or h <= 0 then return end
            draw.RoundedBox(6, 0, 0, w, h, theme.btnDanger or Color(180, 70, 70))
            local font = theme.fontSmall or "ixSmallFont"
            draw.SimpleText("Delete forever", font, w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        permBtn.DoClick = function()
            net.Start("ixItemForgePermanentDeleteBackup")
            net.WriteString(uid)
            net.SendToServer()
            self:GetParent():GetParent():RequestData()
        end
    end

    local function finishPopulate()
        if not IsValid(self) then return end
        if #arr == 0 then
            local empty = self.list:Add("DLabel")
            empty:Dock(TOP)
            empty:DockMargin(12 * scale, 24 * scale, 12 * scale, 0)
            empty:SetText("No deleted items. Deleted templates appear here and can be restored so existing instances in the world keep working.")
            empty:SetFont(theme.fontSmall or "ixSmallFont")
            empty:SetTextColor(theme.listTextDim or Color(160, 164, 176))
            empty:SetWrap(true)
            empty:SetAutoStretchVertical(true)
            empty:SetContentAlignment(4)
        end
        self:InvalidateLayout(true)
    end

    if #arr == 0 then
        finishPopulate()
    else
        ix.itemforge.RunBatchedPopulate(self, arr, buildRow, finishPopulate, 100)
    end

end

vgui.Register("ixItemForgeTabBackup", PANEL, "DPanel")
