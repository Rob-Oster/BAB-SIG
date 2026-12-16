-- main forge frame: left tabs (library, qualities, backup, functions), content area, scaling + theme
-- loaded last so tab panels exist when we vgui.Create them

local PANEL = {}

ix.itemforge = ix.itemforge or {}
ix.itemforge.creatorNames = ix.itemforge.creatorNames or {}
ix.itemforge.listBatchSize = ix.itemforge.listBatchSize or 100

function ix.itemforge.ResolveCreatorLabel(data, creatorID, createdByName)
    local sid = tostring(creatorID or ""):Trim()
    if sid == "" then
        return createdByName or "-"
    end

    local name = createdByName
    if not name or name == "" then
        local map = (data and data.creatorNames) or ix.itemforge.creatorNames or {}
        name = map[sid]
    end

    if name and name ~= "" then
        return name .. " (" .. sid .. ")"
    end

    return sid
end

function ix.itemforge.CancelBatchedPopulate(panel)
    if not IsValid(panel) then return end
    panel._ixforgeBatchToken = (panel._ixforgeBatchToken or 0) + 1
end

function ix.itemforge.RunBatchedPopulate(panel, entries, buildRow, onDone, batchSize)
    if not IsValid(panel) then return end

    panel._ixforgeBatchToken = (panel._ixforgeBatchToken or 0) + 1
    local token = panel._ixforgeBatchToken
    local size = tonumber(batchSize) or ix.itemforge.listBatchSize or 100
    if size < 1 then size = 100 end

    local total = #entries
    local index = 1

    local function step()
        if not IsValid(panel) or panel._ixforgeBatchToken ~= token then return end

        local last = math.min(index + size - 1, total)
        for i = index, last do
            buildRow(entries[i], i)
        end
        index = last + 1

        if index <= total then
            timer.Simple(0, step)
        elseif onDone then
            onDone()
        end
    end

    if total == 0 then
        if onDone then onDone() end
        return
    end

    step()
end

-- Collapse repeated SetData calls into one next-frame application per panel.
function ix.itemforge.QueuePanelSetData(panel, data)
    if not IsValid(panel) or not panel.SetData then return end
    panel._ixforgeQueuedData = data
    panel._ixforgeSetDataToken = (panel._ixforgeSetDataToken or 0) + 1
    local token = panel._ixforgeSetDataToken
    timer.Simple(0, function()
        if not IsValid(panel) then return end
        if panel._ixforgeSetDataToken ~= token then return end
        local d = panel._ixforgeQueuedData or {}
        panel._ixforgeQueuedData = nil
        panel:SetData(d)
    end)
end

function PANEL:Init()
    local scale = ix.itemforge.Scale()
    local theme = ix.itemforge.GetTheme()
    self.theme = theme
    self.scale = scale
    local w = math.min(ScrW() * 0.85, 1400 * scale)
    local h = math.min(ScrH() * 0.88, 900 * scale)
    self:SetSize(w, h)
    self:Center()
    self:SetTitle("")
    self:SetDraggable(true)
    self:ShowCloseButton(true)
    self:MakePopup()

    local pad = (theme.framePadding or 24) * scale
    local radius = (theme.frameRadius or 12) * scale
    local sidebarW = 180 * scale

    -- sidebar with 4 tabs
    self.sidebar = self:Add("DPanel")
    self.sidebar:Dock(LEFT)
    self.sidebar:SetWide(sidebarW)
    self.sidebar.Paint = function(s, w, h)
        local th = s:GetParent().theme
        draw.RoundedBoxEx(radius, 0, 0, w, h, th.sidebarBg or Color(22, 24, 30), true, false, true, false)
    end

    self.tabs = {}
    local tabNames = {
        { id = "library", label = "Item Library" },
        { id = "qualities", label = "Qualities" },
        { id = "backup", label = "Backup" },
        { id = "functions", label = "Functions" },
        { id = "browser", label = "Item Browser" },
    }
    for i, tab in ipairs(tabNames) do
        local btn = self.sidebar:Add("DButton")
        btn:Dock(TOP)
        btn:SetTall(44 * scale)
        btn:DockMargin(8, 8, 8, 0)
        btn:SetText("")
        btn.tabId = tab.id
        btn.Paint = function(s, w, h)
            local th = s:GetParent():GetParent().theme
            local r = (th.tabRadius or 8) * (s:GetParent():GetParent().scale or 1)
            local col = th.tabIdle
            if s:IsHovered() then col = th.tabHover end
            if s:GetParent():GetParent().activeTab == tab.id then col = th.tabActive end
            draw.RoundedBox(r, 0, 0, w, h, col)
            local textCol = (s:GetParent():GetParent().activeTab == tab.id) and (th.tabTextActive or color_white) or (th.tabText or color_white)
            draw.SimpleText(tab.label, th.fontSmall or "ixSmallFont", w/2, h/2, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        btn.DoClick = function()
            self:SwitchTab(tab.id)
        end
        self.tabs[tab.id] = btn
    end

    -- content area
    self.content = self:Add("DPanel")
    self.content:Dock(FILL)
    self.content:DockMargin(0, 0, 0, 0)
    self.content.Paint = function(s, w, h)
        local th = s:GetParent().theme
        draw.RoundedBoxEx(th.contentRadius or 10, 0, 0, w, h, th.contentBg or Color(32, 35, 42), false, true, true, false)
    end

    self.activeTab = "library"
    self.tabPanels = {}
    -- create the default tab immediately so content area has list, columns, and buttons from first frame
    self:SwitchTab(self.activeTab)
    timer.Simple(0, function()
        if not IsValid(self) then return end
        self:InvalidateLayout(true)
        if self.content and IsValid(self.content) then self.content:InvalidateLayout(true) end
        if self.tabPanels[self.activeTab] and IsValid(self.tabPanels[self.activeTab]) then
            self.tabPanels[self.activeTab]:InvalidateLayout(true)
        end
    end)
end

-- refresh every existing tab with current data (so Qualities/Library etc all show data when tab is opened)
function PANEL:RefreshAllTabs()
    local d = self.data or {}
    for id, p in pairs(self.tabPanels or {}) do
        if IsValid(p) and p.SetData then
            ix.itemforge.QueuePanelSetData(p, d)
        end
    end
end

function PANEL:SwitchTab(id)
    self.activeTab = id
    for _, p in pairs(self.tabPanels) do
        if IsValid(p) then p:SetVisible(false) end
    end
    if not self.tabPanels[id] then
        if id == "library" then
            self.tabPanels[id] = vgui.Create("ixItemForgeTabLibrary", self.content)
        elseif id == "qualities" then
            self.tabPanels[id] = vgui.Create("ixItemForgeTabQualities", self.content)
        elseif id == "backup" then
            self.tabPanels[id] = vgui.Create("ixItemForgeTabBackup", self.content)
        elseif id == "functions" then
            self.tabPanels[id] = vgui.Create("ixItemForgeTabFunctions", self.content)
        elseif id == "browser" then
            self.tabPanels[id] = vgui.Create("ixItemForgeTabItemBrowser", self.content)
        end
        if self.tabPanels[id] then
            self.tabPanels[id]:Dock(FILL)
            ix.itemforge.QueuePanelSetData(self.tabPanels[id], self.data or {})
        end
    end
    if self.tabPanels[id] then
        self.tabPanels[id]:SetVisible(true)
        ix.itemforge.QueuePanelSetData(self.tabPanels[id], self.data or {})
        -- force layout so list/columns/buttons get real dimensions on first show
        local tab = self.tabPanels[id]
        timer.Simple(0, function()
            if not IsValid(self) or not IsValid(tab) then return end
            tab:InvalidateLayout(true)
            if self.content and IsValid(self.content) then self.content:InvalidateLayout(true) end
            self:InvalidateLayout(true)
        end)
    end
end

function PANEL:RequestData()
    net.Start("ixItemForgeRequestData")
    net.SendToServer()
end

function PANEL:ReceiveData(data)
    data = data or {}
    self.data = data
    ix.itemforge.templates = data.templates or {}
    ix.itemforge.backup = data.backup or {}
    ix.itemforge.qualities = data.qualities or {}
    ix.itemforge.functions = data.functions or {}
    ix.itemforge.creatorNames = data.creatorNames or ix.itemforge.creatorNames or {}
    self:SwitchTab(self.activeTab)
    -- next frame: refresh every tab with new data and force full layout (lists, columns, buttons all size correctly)
    timer.Simple(0, function()
        if not IsValid(self) then return end
        self:RefreshAllTabs()
        self:InvalidateLayout(true)
        if self.content and IsValid(self.content) then self.content:InvalidateLayout(true) end
        if self.tabPanels and self.tabPanels[self.activeTab] and IsValid(self.tabPanels[self.activeTab]) then
            self.tabPanels[self.activeTab]:InvalidateLayout(true)
        end
    end)
end

function PANEL:RefreshBackupTab()
    self.data = self.data or {}
    self.data.backup = ix.itemforge.backup
    if self.tabPanels and self.tabPanels.backup and IsValid(self.tabPanels.backup) then
        self.tabPanels.backup:SetData(self.data)
    end
end

function PANEL:RefreshQualitiesTab()
    self.data = self.data or {}
    self.data.qualities = ix.itemforge.qualities
    if self.tabPanels and self.tabPanels.qualities and IsValid(self.tabPanels.qualities) then
        self.tabPanels.qualities:SetData(self.data)
    end
end

function PANEL:RefreshFunctionsTab()
    self.data = self.data or {}
    self.data.functions = ix.itemforge.functions
    if self.tabPanels and self.tabPanels.functions and IsValid(self.tabPanels.functions) then
        self.tabPanels.functions:SetData(self.data)
    end
end

function PANEL:Paint(w, h)
    local theme = self.theme or ix.itemforge.GetTheme()
    local scale = self.scale or ix.itemforge.Scale()
    local radius = (theme.frameRadius or 12) * scale
    draw.RoundedBox(radius, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
    -- title bar area
    draw.SimpleText("Item Forge", theme.fontTitle or "ixSubTitleFont", 24 * scale, 14 * scale, theme.frameTitle or color_white)
end

vgui.Register("ixItemForgeFrame", PANEL, "DFrame")
