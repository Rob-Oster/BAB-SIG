-- create/edit item form. saves to library and persists across restarts.

local PANEL = {}

-- Paths pasted from Windows or with quotes may fail IsValidModel / SetModel until normalized.
local function ixForgeNormalizeModelPath(m)
    if m == nil then return "" end
    m = tostring(m):Trim():gsub("\\", "/")
    if m == "" then return "" end
    m = m:gsub("^[\"'](.-)[\"']$", "%1")
    m = m:gsub("%z", "")
    return m
end

function PANEL:Init()
    self.scale = ix.itemforge.Scale()
    self.theme = ix.itemforge.GetTheme()
    self.template = {}
    self.callback = nil
    self.formBuilt = false
    self:SetSize(700 * self.scale, 720 * self.scale)
    self:Center()
    self:SetTitle("")
    self:SetDraggable(true)
    self:ShowCloseButton(true)
    self:MakePopup()
end

function PANEL:SetTemplate(t)
    self.template = t or {}
    if not self.formBuilt then
        self:BuildForm()
        self.formBuilt = true
    end
end

function PANEL:SetCallback(fn)
    self.callback = fn
end

function PANEL:BuildForm()
    local scale = self.scale
    local theme = self.theme
    local t = self.template
    local scroll = self:Add("DScrollPanel")
    self._ixforgeFormScroll = scroll
    scroll:Dock(FILL)
    scroll:DockMargin(12, 44 * scale, 12, 12)
    scroll.Paint = function(s, w, h)
        draw.RoundedBox(theme.contentRadius or 10, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
    end

    local fields = {}
    local rowLabelW = 120 * scale
    local function styledTextEntry(ent)
        ent.Paint = function(s, w, h)
            local bg = theme.inputBg or Color(24, 26, 32)
            local border = theme.inputBorder or Color(70, 74, 88)
            if s:IsEditing() or s:IsHovered() then border = theme.inputFocus or Color(52, 100, 180, 200) end
            local r = (theme.inputRadius or 6) * scale
            draw.RoundedBox(r, 0, 0, w, h, bg)
            draw.RoundedBox(r, 0, 0, w, h, Color(border.r, border.g, border.b, 80))
            s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
        end
        return ent
    end
    local function addRow(label, key, default, isNum)
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(36 * scale)
        row:DockMargin(0, 0, 0, 4)
        row.Paint = function() end
        local lbl = row:Add("DLabel")
        lbl:SetText(label)
        lbl:SetWide(rowLabelW)
        lbl:Dock(LEFT)
        lbl:SetTextColor(theme.listText or color_white)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        local rawVal = t[key]
        local displayVal = (rawVal ~= nil and rawVal ~= "") and tostring(rawVal) or (default or "")
        local ent = row:Add("DTextEntry")
        ent:Dock(FILL)
        ent:DockMargin(8, 0, 0, 0)
        ent:SetValue(displayVal)
        ent:SetFont(theme.fontSmall or "ixSmallFont")
        ent.key = key
        ent.isNum = isNum
        styledTextEntry(ent)
        fields[key] = ent
        return ent
    end
    local function addToggleRow(label, key, default)
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(36 * scale)
        row:DockMargin(0, 0, 0, 4)
        row.Paint = function() end
        local lbl = row:Add("DLabel")
        lbl:SetText(label)
        lbl:SetWide(rowLabelW)
        lbl:Dock(LEFT)
        lbl:SetTextColor(theme.listText or color_white)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        local wrap = row:Add("DPanel")
        wrap:Dock(FILL)
        wrap:DockMargin(8, 0, 0, 0)
        wrap.Paint = function() end
        local boxSize = math.floor(20 * scale)
        local btn = wrap:Add("DButton")
        btn:SetText("")
        btn:SetSize(boxSize, boxSize)
        btn:Dock(LEFT)
        btn:DockMargin(0, math.max(0, math.floor((36 * scale - boxSize) / 2)), math.floor(10 * scale), 0)
        btn._ixChecked = default and true or false
        btn.isBool = true
        btn.GetChecked = function(s) return s._ixChecked end
        btn.SetChecked = function(s, on) s._ixChecked = on and true or false end
        btn.Paint = function(s, w, h)
            local r = math.max(3, math.floor(4 * scale))
            local box = theme.inputBg or Color(32, 36, 44)
            local border = theme.listHeaderSeparator or Color(60, 64, 76)
            if s._ixChecked then
                box = theme.btnPrimary or Color(52, 120, 200)
                border = theme.btnPrimaryHover or Color(72, 150, 230)
            elseif s:IsHovered() then
                box = theme.listRowHover or Color(48, 52, 62)
            end
            draw.RoundedBox(r, 0, 0, w, h, box)
            surface.SetDrawColor(border)
            surface.DrawOutlinedRect(0, 0, w, h)
            if s._ixChecked then
                draw.SimpleText("✓", theme.fontSmall or "ixSmallFont", w / 2, h / 2 - 1, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end
        btn.DoClick = function(s)
            s:SetChecked(not s:GetChecked())
        end
        fields[key] = btn
        return row, btn
    end
    local managedBaseFieldKeys = {}
    local baseConfigDefs = {
        { key = "invWidth", label = "Interior Width", default = "4", isNum = true, bases = { base_bags = true, base_containers = true } },
        { key = "invHeight", label = "Interior Height", default = "4", isNum = true, bases = { base_bags = true, base_containers = true } },
        { key = "ammoType", label = "Ammo Type", default = "", bases = { base_ammo = true } },
        { key = "ammoAmount", label = "Ammo Amount", default = "0", isNum = true, bases = { base_ammo = true } },
        { key = "ammoSound", label = "Ammo Sound", default = "", bases = { base_ammo = true } },
        { key = "ammoCapacity", label = "Max Stored Rounds", default = "1000", isNum = true, bases = { base_ammocan = true } },
        { key = "keepempty", label = "Keep Empty Container", type = "bool", default = true, bases = { base_ammocan = true } },
        { key = "bulletWeightMultiplier", label = "Bullet Weight Multiplier", default = "1", isNum = true, bases = { base_ammocan = true } },
        { key = "weaponClass", label = "Weapon Class", default = "", bases = { base_weapons = true } },
        { key = "weaponCategory", label = "Weapon Category", default = "", bases = { base_weapons = true } },
        { key = "isGrenade", label = "Grenade Weapon", type = "bool", default = t.isGrenade == true or t.isGrenade == "true" or tonumber(t.isGrenade) == 1, bases = { base_weapons = true } },
        { key = "addHunger", label = "Add Hunger", default = "0", isNum = true, bases = { base_food = true, base_drinkable = true, base_medical = true } },
        { key = "addThirst", label = "Add Thirst", default = "0", isNum = true, bases = { base_food = true, base_drinkable = true, base_medical = true } },
        { key = "addHealth", label = "Add Health", default = "0", isNum = true, bases = { base_food = true, base_drinkable = true, base_medical = true } },
        { key = "addStamina", label = "Add Stamina", default = "0", isNum = true, bases = { base_food = true, base_drinkable = true, base_medical = true } },
        { key = "eatSound", label = "Consume Sound", default = "", bases = { base_food = true, base_drinkable = true, base_medical = true } },
        { key = "longrange", label = "Long Range", type = "bool", default = t.longrange == true or t.longrange == "true" or tonumber(t.longrange) == 1, bases = { base_radios = true } },
        { key = "walkietalkie", label = "Walkie Talkie", type = "bool", default = t.walkietalkie == true or t.walkietalkie == "true" or tonumber(t.walkietalkie) == 1, bases = { base_radios = true } },
        { key = "duplex", label = "Duplex", type = "bool", default = t.duplex == true or t.duplex == "true" or tonumber(t.duplex) == 1, bases = { base_radios = true } },
        { key = "outfitCategory", label = "Outfit Category", default = "", bases = { base_outfit = true, base_pacoutfit = true } },
        { key = "armor", label = "Armor", default = "0", isNum = true, bases = { base_outfit = true, base_pacoutfit = true } },
    }
    self.baseConfigDefs = baseConfigDefs
    self.baseConfigFieldKeys = managedBaseFieldKeys
    self.baseConfigRows = {}
    for _, def in ipairs(baseConfigDefs) do
        managedBaseFieldKeys[def.key] = true
    end
    addRow("Unique ID", "uniqueID", ""):SetPlaceholderText("no_spaces")
    addRow("Name", "name", "")
    local descLblRow = scroll:Add("DPanel")
    descLblRow:Dock(TOP)
    descLblRow:SetTall(22 * scale)
    descLblRow:DockMargin(0, 0, 0, 2)
    descLblRow.Paint = function() end
    local descHdr = descLblRow:Add("DLabel")
    descHdr:SetText("Description")
    descHdr:Dock(LEFT)
    descHdr:SetWide(rowLabelW)
    descHdr:SetFont(theme.fontSmall or "ixSmallFont")
    descHdr:SetTextColor(theme.listText or color_white)

    local descMinH = 96 * scale
    local descMaxH = 320 * scale
    local descLineH = 22 * scale
    local descWrap = scroll:Add("DScrollPanel")
    descWrap:Dock(TOP)
    descWrap:SetTall(descMinH + 8 * scale)
    descWrap:DockMargin(0, 0, 0, 6 * scale)
    descWrap.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, Color((theme.inputBorder or Color(70, 74, 88)).r, (theme.inputBorder or Color(70, 74, 88)).g, (theme.inputBorder or Color(70, 74, 88)).b, 80))
    end
    local descVBar = descWrap:GetVBar()
    if IsValid(descVBar) then
        descVBar:SetWide(10 * scale)
        descVBar.Paint = function(s, w, h)
            draw.RoundedBox(4, 2, 0, w - 4, h, Color(32, 34, 42, 220))
        end
        local grip = descVBar.btnGrip
        if IsValid(grip) then
            grip.Paint = function(s, w, h)
                draw.RoundedBox(4, 2, 2, w - 4, h - 4, theme.inputFocus or Color(52, 100, 180, 200))
            end
        end
    end

    local descEnt = descWrap:Add("DTextEntry")
    descEnt:Dock(TOP)
    descEnt:SetMultiline(true)
    descEnt:SetFont(theme.fontSmall or "ixSmallFont")
    descEnt:SetTall(descMinH)
    local rawDesc = t.description
    local displayDesc = (rawDesc ~= nil and rawDesc ~= "") and tostring(rawDesc) or ""
    descEnt:SetValue(displayDesc)
    descEnt:SetPlaceholderText("Forge tooltip + blank lines / paragraphs. Tags: {color r g b}...{/color}, {b}...{/b}, {hl r g b}...{/hl}")
    if descEnt.SetVerticalScrollbarEnabled then descEnt:SetVerticalScrollbarEnabled(true) end
    if descEnt.SetEnterAllowed then descEnt:SetEnterAllowed(true) end
    descEnt.Paint = function(s, w, h)
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
    end
    local function resizeDescEntry()
        local text = descEnt:GetValue() or ""
        local lineCount = 1
        for _ in string.gmatch(text, "\n") do lineCount = lineCount + 1 end
        local newInnerH = math.min(descMaxH, math.max(descMinH, lineCount * descLineH + 8 * scale))
        descEnt:SetTall(newInnerH)
        descWrap:SetTall(math.min(newInnerH + 12 * scale, descMaxH + 24 * scale))
        if descWrap.InvalidateLayout then descWrap:InvalidateLayout(true) end
    end
    descEnt.OnValueChange = function() resizeDescEntry() end
    timer.Simple(0, function()
        if IsValid(descEnt) then resizeDescEntry() end
    end)
    fields["description"] = descEnt
    addRow("Model", "model", "models/props_junk/popcan01a.mdl")
    addRow("Skin", "skin", "0", true)
    addRow("Material", "material", "")
    addRow("Width", "width", "1", true)
    addRow("Height", "height", "1", true)
    addRow("Weight", "weight", "")
    -- World entity size (advresizer-style). Blank = unset. Whole fills axes not overridden by X/Y/Z.
    addRow("Whole Scale", "wholescale", "")
    addRow("X Scale", "xscale", "")
    addRow("Y Scale", "yscale", "")
    addRow("Z Scale", "zscale", "")
    addRow("Price", "price", "0", true)
    addRow("Category", "category", "Miscellaneous")
    addRow("Flag", "flag", "")

    -- base dropdown (scrollable, same style as quality)
    local baseList = { "base_forge_item" }
    if ix.itemforge and ix.itemforge.GetBases and type(ix.itemforge.GetBases) == "function" then
        local extra = ix.itemforge.GetBases()
        if extra then for _, b in ipairs(extra) do if b and not table.HasValue(baseList, b) then table.insert(baseList, b) end end end
    end
    table.sort(baseList)
    local baseRow = scroll:Add("DPanel")
    baseRow:Dock(TOP)
    baseRow:SetTall(36 * scale)
    baseRow:DockMargin(0, 0, 0, 4)
    baseRow.Paint = function() end
    local baseLbl = baseRow:Add("DLabel")
    baseLbl:SetText("Base")
    baseLbl:SetWide(rowLabelW)
    baseLbl:Dock(LEFT)
    baseLbl:SetTextColor(theme.listText or color_white)
    baseLbl:SetFont(theme.fontSmall or "ixSmallFont")
    self.baseCombo = baseRow:Add("DComboBox")
    self.baseCombo:Dock(FILL)
    self.baseCombo:DockMargin(8, 0, 0, 0)
    self.baseCombo:SetFont(theme.fontSmall or "ixSmallFont")
    self.baseCombo.Paint = function(s, w, h)
        local bg = theme.inputBg or Color(24, 26, 32)
        if not s:IsEnabled() then
            bg = Color(math.floor(bg.r * 0.55 + 28), math.floor(bg.g * 0.55 + 28), math.floor(bg.b * 0.55 + 28))
        end
        local r = (theme.inputRadius or 6) * scale
        draw.RoundedBox(r, 0, 0, w, h, bg)
    end
    local initialBase = t.base and t.base ~= "" and t.base or "base_forge_item"
    self.baseCombo.choiceByText = {}
    for _, b in ipairs(baseList) do
        self.baseCombo:AddChoice(b)
        self.baseCombo.choiceByText[b] = b
    end
    self.baseCombo._ixSelectedValue = initialBase
    self.baseCombo:ChooseOption(initialBase)
    -- Copied-from templates keep the source item's base; do not allow changing weapon vs generic, etc.
    local baseLocked = t.copiedFrom and t.copiedFrom ~= ""
    if baseLocked then
        self.baseCombo:SetEnabled(false)
        self.baseCombo:SetMouseInputEnabled(false)
        if self.baseCombo.SetTextColor then
            self.baseCombo:SetTextColor(theme.listTextDim or Color(120, 122, 130))
        end
        baseLbl:SetTextColor(theme.listTextDim or Color(120, 122, 128))
        baseRow:SetTooltip("Base matches the item you copied from and cannot be changed.")
    end
    local baseConfigHeader = scroll:Add("DLabel")
    baseConfigHeader:Dock(TOP)
    baseConfigHeader:SetTall(20 * scale)
    baseConfigHeader:DockMargin(0, 0, 0, 4)
    baseConfigHeader:SetText("")
    baseConfigHeader:SetFont(theme.fontSmall or "ixSmallFont")
    baseConfigHeader:SetTextColor(theme.listText or color_white)
    self.baseConfigHeader = baseConfigHeader
    for _, def in ipairs(baseConfigDefs) do
        local row
        if def.type == "bool" then
            row = addToggleRow(def.label, def.key, def.default)
        else
            addRow(def.label, def.key, def.default, def.isNum)
            row = fields[def.key]:GetParent()
        end
        self.baseConfigRows[def.key] = row
    end
    local baseConfigRowH = 36 * scale
    local function refreshBaseConfigRows(baseID)
        local anyVisible = false
        for _, def in ipairs(baseConfigDefs) do
            local row = self.baseConfigRows[def.key]
            local show = row and def.bases and def.bases[baseID] == true
            if IsValid(row) then
                row:SetVisible(show)
                row:SetTall(show and baseConfigRowH or 0)
                row:DockMargin(0, 0, 0, show and 4 or 0)
            end
            if show then
                anyVisible = true
            end
        end
        if IsValid(baseConfigHeader) then
            baseConfigHeader:SetVisible(anyVisible)
            baseConfigHeader:SetTall(anyVisible and 20 * scale or 0)
            baseConfigHeader:DockMargin(0, 0, 0, anyVisible and 4 or 0)
        end
        if IsValid(scroll) then
            scroll:InvalidateLayout(true)
            local cv = scroll.GetCanvas and scroll:GetCanvas()
            if IsValid(cv) then cv:InvalidateLayout(true) end
        end
    end
    self.baseCombo.OnSelect = function(combo, _, value)
        combo._ixSelectedValue = value
        refreshBaseConfigRows(value)
    end
    timer.Simple(0, function()
        if not IsValid(self.baseCombo) then return end
        local selectedBase = self.baseCombo._ixSelectedValue
            or (self.baseCombo.GetText and self.baseCombo:GetText())
            or t.base
            or "base_forge_item"
        refreshBaseConfigRows(selectedBase)
    end)

    -- quality dropdown (nil + all qualities)
    local qRow = scroll:Add("DPanel")
    qRow:Dock(TOP)
    qRow:SetTall(36 * scale)
    qRow:DockMargin(0, 0, 0, 4)
    qRow.Paint = function() end
    local qLbl = qRow:Add("DLabel")
    qLbl:SetText("Quality")
    qLbl:SetWide(rowLabelW)
    qLbl:Dock(LEFT)
    qLbl:SetTextColor(theme.listText or color_white)
    qLbl:SetFont(theme.fontSmall or "ixSmallFont")
    self.qualityCombo = qRow:Add("DComboBox")
    self.qualityCombo:Dock(FILL)
    self.qualityCombo:DockMargin(8, 0, 0, 0)
    self.qualityCombo:SetFont(theme.fontSmall or "ixSmallFont")
    self.qualityCombo.Paint = function(s, w, h)
        local bg = theme.inputBg or Color(24, 26, 32)
        local r = (theme.inputRadius or 6) * scale
        draw.RoundedBox(r, 0, 0, w, h, bg)
    end
    self.qualityCombo.choiceByText = { ["(none)"] = nil }
    self.qualityCombo:AddChoice("(none)")
    for id, q in pairs(ix.itemforge.qualities or {}) do
        local name = q.name or id
        self.qualityCombo:AddChoice(name)
        self.qualityCombo.choiceByText[name] = id
    end
    -- prefill: use template.quality or item definition quality (id or name)
    local qualityId = t.quality
    if (qualityId == nil or qualityId == "") and t.uniqueID and ix.item and ix.item.list and ix.item.list[t.uniqueID] then
        qualityId = ix.item.list[t.uniqueID].quality
    end
    qualityId = (qualityId ~= nil and qualityId ~= "") and tostring(qualityId) or nil
    if qualityId then
        local q = ix.itemforge.GetQuality(qualityId)
        local optionText = q and (q.name or qualityId) or qualityId
        if not self.qualityCombo.choiceByText[optionText] then
            self.qualityCombo:AddChoice(optionText)
            self.qualityCombo.choiceByText[optionText] = qualityId
        end
        local combo = self.qualityCombo
        local targetText = optionText
        for _ = 1, 3 do
            timer.Simple((_ - 1) * 0.02, function()
                if IsValid(combo) then combo:ChooseOption(targetText) end
            end)
        end
    else
        local combo = self.qualityCombo
        timer.Simple(0, function() if IsValid(combo) then combo:ChooseOption("(none)") end end)
    end

    -- Stackable items (forge-managed: combine / split / stack count on icon / ixcraft consumption)
    local stackOuter = scroll:Add("DPanel")
    stackOuter:Dock(TOP)
    stackOuter:SetTall(36 * scale)
    stackOuter:DockMargin(0, 4, 0, 4)
    stackOuter.Paint = function() end
    local stackLbl = stackOuter:Add("DLabel")
    stackLbl:SetText("Stackable")
    stackLbl:SetWide(rowLabelW)
    stackLbl:Dock(LEFT)
    stackLbl:SetTextColor(theme.listText or color_white)
    stackLbl:SetFont(theme.fontSmall or "ixSmallFont")
    local stackChkWrap = stackOuter:Add("DPanel")
    stackChkWrap:Dock(FILL)
    stackChkWrap:DockMargin(8, 0, 0, 0)
    stackChkWrap.Paint = function() end
    local function boolOrDefault(v, defaultValue)
        if v == nil then return defaultValue end
        if v == true or v == false then return v end
        if v == 1 or v == "1" or v == "true" then return true end
        if v == 0 or v == "0" or v == "false" then return false end
        return defaultValue
    end
    local stackDefault = t.stackable == true or t.stackable == "true" or tonumber(t.stackable) == 1
    local spawnFullDefault = boolOrDefault(t.spawnfullstack, true)
    local stackSz = math.floor(20 * scale)
    local stackToggle = stackChkWrap:Add("DButton")
    stackToggle:SetText("")
    stackToggle:SetSize(stackSz, stackSz)
    stackToggle:Dock(LEFT)
    stackToggle:DockMargin(0, math.max(0, math.floor((36 * scale - stackSz) / 2)), math.floor(10 * scale), 0)
    -- SetDepressSound is not defined on all GMod / VGUI builds.
    if stackToggle.SetDepressSound then
        stackToggle:SetDepressSound("")
    end
    stackToggle._ixChecked = stackDefault
    stackToggle.GetChecked = function(s) return s._ixChecked end
    stackToggle.SetChecked = function(s, on)
        s._ixChecked = on and true or false
    end
    stackToggle.Paint = function(s, w, h)
        local pad = math.max(1, math.floor(scale))
        local r = math.max(3, math.floor(4 * scale))
        local box = theme.inputBg or Color(32, 36, 44)
        local border = theme.listHeaderSeparator or Color(60, 64, 76)
        if s._ixChecked then
            box = theme.btnPrimary or Color(52, 120, 200)
            border = theme.btnPrimaryHover or Color(72, 150, 230)
        elseif s:IsHovered() then
            box = theme.listRowHover or Color(48, 52, 62)
        end
        draw.RoundedBox(r, 0, 0, w, h, box)
        surface.SetDrawColor(border)
        surface.DrawOutlinedRect(0, 0, w, h)
        if s._ixChecked then
            local f = theme.fontSmall or "ixSmallFont"
            draw.SimpleText("✓", f, w / 2, h / 2 - pad, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
    stackToggle.DoClick = function(s)
        s._ixChecked = not s._ixChecked
    end
    self.stackCheck = stackToggle
    self.stackLimitRow = scroll:Add("DPanel")
    self.stackLimitRow:Dock(TOP)
    self.stackLimitRow:SetTall(36 * scale)
    self.stackLimitRow:DockMargin(0, 0, 0, 4)
    self.stackLimitRow.Paint = function() end
    local limLbl = self.stackLimitRow:Add("DLabel")
    limLbl:SetText("Stack Limit")
    limLbl:SetWide(rowLabelW)
    limLbl:Dock(LEFT)
    limLbl:SetTextColor(theme.listText or color_white)
    limLbl:SetFont(theme.fontSmall or "ixSmallFont")
    local limEnt = self.stackLimitRow:Add("DTextEntry")
    limEnt:Dock(FILL)
    limEnt:DockMargin(8, 0, 0, 0)
    limEnt:SetFont(theme.fontSmall or "ixSmallFont")
    limEnt:SetValue(tostring((t.stacklimit ~= nil and tonumber(t.stacklimit)) and tonumber(t.stacklimit) or 64))
    limEnt:SetPlaceholderText("Max per stack")
    styledTextEntry(limEnt)
    limEnt.isNum = true
    fields.stacklimit = limEnt

    self.stackConsumeRow = scroll:Add("DPanel")
    self.stackConsumeRow:Dock(TOP)
    self.stackConsumeRow:SetTall(36 * scale)
    self.stackConsumeRow:DockMargin(0, 0, 0, 8)
    self.stackConsumeRow.Paint = function() end
    local useLbl = self.stackConsumeRow:Add("DLabel")
    useLbl:SetText("Consumed on use")
    useLbl:SetWide(rowLabelW)
    useLbl:Dock(LEFT)
    useLbl:SetTextColor(theme.listText or color_white)
    if useLbl.SetTooltip then useLbl:SetTooltip("Stack units removed each time a forge function consumes this item (e.g. on use).") end
    useLbl:SetFont(theme.fontSmall or "ixSmallFont")
    local useEnt = self.stackConsumeRow:Add("DTextEntry")
    useEnt:Dock(FILL)
    useEnt:DockMargin(8, 0, 0, 0)
    useEnt:SetFont(theme.fontSmall or "ixSmallFont")
    useEnt:SetValue(tostring((t.stackconsumedonuse ~= nil and tonumber(t.stackconsumedonuse)) and tonumber(t.stackconsumedonuse) or 1))
    useEnt:SetPlaceholderText("Per use")
    styledTextEntry(useEnt)
    useEnt.isNum = true
    fields.stackconsumedonuse = useEnt

    self.stackSpawnFullRow = scroll:Add("DPanel")
    self.stackSpawnFullRow:Dock(TOP)
    self.stackSpawnFullRow:SetTall(44 * scale)
    self.stackSpawnFullRow:DockMargin(0, 0, 0, 8)
    self.stackSpawnFullRow.Paint = function() end
    local spawnLbl = self.stackSpawnFullRow:Add("DLabel")
    spawnLbl:SetText("Default Spawn to Full Stack?")
    spawnLbl:SetWide(rowLabelW)
    spawnLbl:Dock(LEFT)
    spawnLbl:SetWrap(true)
    if spawnLbl.SetAutoStretchVertical then spawnLbl:SetAutoStretchVertical(true) end
    if spawnLbl.SetEllipses then spawnLbl:SetEllipses(false) end
    spawnLbl:SetContentAlignment(4)
    spawnLbl:SetTextColor(theme.listText or color_white)
    spawnLbl:SetFont(theme.fontSmall or "ixSmallFont")
    local spawnWrap = self.stackSpawnFullRow:Add("DPanel")
    spawnWrap:Dock(FILL)
    spawnWrap:DockMargin(8, 0, 0, 0)
    spawnWrap.Paint = function() end
    local spawnToggle = spawnWrap:Add("DButton")
    spawnToggle:SetText("")
    spawnToggle:SetSize(stackSz, stackSz)
    spawnToggle:Dock(LEFT)
    spawnToggle:DockMargin(0, math.max(0, math.floor((44 * scale - stackSz) / 2)), math.floor(10 * scale), 0)
    if spawnToggle.SetDepressSound then
        spawnToggle:SetDepressSound("")
    end
    spawnToggle._ixChecked = spawnFullDefault
    spawnToggle.GetChecked = function(s) return s._ixChecked end
    spawnToggle.Paint = stackToggle.Paint
    spawnToggle.DoClick = function(s)
        s._ixChecked = not s._ixChecked
    end
    self.spawnFullStackCheck = spawnToggle

    local stackRowH = 36 * scale
    local function refreshStackOpts()
        local on = IsValid(self.stackCheck) and self.stackCheck:GetChecked() or false
        -- Hidden dock children often still reserve height in Derma; collapse them fully.
        if IsValid(self.stackLimitRow) then
            self.stackLimitRow:SetVisible(on)
            self.stackLimitRow:SetTall(on and stackRowH or 0)
            self.stackLimitRow:DockMargin(0, 0, 0, on and 4 * scale or 0)
        end
        if IsValid(self.stackConsumeRow) then
            self.stackConsumeRow:SetVisible(on)
            self.stackConsumeRow:SetTall(on and stackRowH or 0)
            self.stackConsumeRow:DockMargin(0, 0, 0, on and 8 * scale or 0)
        end
        if IsValid(self.stackSpawnFullRow) then
            self.stackSpawnFullRow:SetVisible(on)
            self.stackSpawnFullRow:SetTall(on and stackRowH or 0)
            self.stackSpawnFullRow:DockMargin(0, 0, 0, on and 8 * scale or 0)
        end
        local sc = self._ixforgeFormScroll
        if IsValid(sc) then
            sc:InvalidateLayout(true)
            local cv = sc.GetCanvas and sc:GetCanvas()
            if IsValid(cv) then cv:InvalidateLayout(true) end
        end
    end
    refreshStackOpts()
    stackOuter._ixforgeLastStack = stackDefault
    stackOuter.Think = function(s)
        if not IsValid(self.stackCheck) then return end
        local c = self.stackCheck:GetChecked()
        if s._ixforgeLastStack ~= c then
            s._ixforgeLastStack = c
            refreshStackOpts()
        end
    end

    -- bodygroup: table of [name or index] = value; click to add, X to remove
    self.bodygroupList = {}
    if istable(t.bodygroup) then
        for k, v in pairs(t.bodygroup) do
            self.bodygroupList[k] = tonumber(v) or v
        end
    end
    local bgRow = scroll:Add("DPanel")
    bgRow:Dock(TOP)
    bgRow:SetTall(100 * scale)
    bgRow:DockMargin(0, 0, 0, 8)
    bgRow.Paint = function() end
    local bgLbl = bgRow:Add("DLabel")
    bgLbl:SetText("Bodygroup")
    bgLbl:SetWide(rowLabelW)
    bgLbl:Dock(LEFT)
    bgLbl:SetTextColor(theme.listText or color_white)
    bgLbl:SetFont(theme.fontSmall or "ixSmallFont")
    local bgContainer = bgRow:Add("DPanel")
    bgContainer:Dock(FILL)
    bgContainer:DockMargin(8, 0, 0, 0)
    bgContainer.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, Color((theme.inputBorder or Color(70, 74, 88)).r, (theme.inputBorder or Color(70, 74, 88)).g, (theme.inputBorder or Color(70, 74, 88)).b, 80))
    end
    self.bodygroupContainer = bgContainer
    local function openBodygroupPicker()
        local modelVal = (self.fields and self.fields.model and IsValid(self.fields.model)) and self.fields.model:GetValue():Trim() or (t.model or "")
        if modelVal == "" then
            LocalPlayer():Notify("Set a model first to choose bodygroups.")
            return
        end
        if not util.IsValidModel(modelVal) then
            LocalPlayer():Notify("Invalid model.")
            return
        end
        local ent = ClientsideModel(modelVal, RENDERGROUP_OPAQUE)
        if not IsValid(ent) then
            LocalPlayer():Notify("Could not load model.")
            return
        end
        local groups = ent:GetBodyGroups() or {}
        ent:Remove()
        local already = {}
        for k in pairs(self.bodygroupList) do
            already[k] = true
        end
        local available = {}
        for _, data in ipairs(groups) do
            if data and (data.id ~= nil or data.name) then
                local num = (data.num and data.num > 0) and data.num or 1
                if num > 1 then
                    local id = data.id
                    local name = (data.name and data.name ~= "") and data.name or ("[" .. tostring(id) .. "]")
                    if not already[id] and not already[name] then
                        table.insert(available, { id = id, name = name, num = num })
                    end
                end
            end
        end
        if #available == 0 then
            LocalPlayer():Notify("No more bodygroups to add, or model has none.")
            return
        end
        table.sort(available, function(a, b) return (a.name or a.id):lower() < (b.name or b.id):lower() end)
        local pickW, pickH = 360 * scale, 400 * scale
        local pick = vgui.Create("DFrame")
        pick:SetSize(pickW, pickH)
        pick:Center()
        pick:SetTitle("")
        pick:SetDraggable(true)
        pick:ShowCloseButton(true)
        pick:MakePopup()
        pick.Paint = function(s, w, h)
            draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
            draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
            draw.SimpleText("Add bodygroup", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local scr = pick:Add("DScrollPanel")
        scr:SetPos(12 * scale, 48 * scale)
        scr:SetSize(pickW - 24 * scale, pickH - 48 * scale - 12 * scale)
        scr.Paint = function(s, w, h)
            draw.RoundedBox((theme.contentRadius or 10) * scale, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
        end
        for i, data in ipairs(available) do
            local d = data
            local p = scr:Add("DButton")
            p:SetText("")
            p:Dock(TOP)
            p:SetTall(36 * scale)
            p:DockMargin(4, 2, 4, 0)
            local bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58))
            p.Paint = function(s2, w, h)
                if s2:IsHovered() then bg = theme.listRowHover or Color(58, 62, 74) else bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58)) end
                draw.RoundedBox(4, 0, 0, w, h, bg)
                draw.SimpleText(d.name .. " (0–" .. (d.num - 1) .. ")", theme.fontSmall or "ixSmallFont", 10 * scale, h / 2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            p.DoClick = function()
                local numOpts = math.max(1, d.num)
                local rows = math.ceil(numOpts / 4)
                local valH = 36 * scale + 12 + rows * (28 * scale + 2) + 12
                valH = math.min(valH, 320 * scale)
                local valMenu = vgui.Create("DFrame")
                valMenu:SetSize(260 * scale, valH)
                valMenu:Center()
                valMenu:SetTitle("")
                valMenu:SetDraggable(true)
                valMenu:ShowCloseButton(true)
                valMenu:MakePopup()
                valMenu.Paint = function(s, w, h)
                    draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
                    draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 36 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
                    draw.SimpleText("Value for " .. d.name, theme.fontSmall or "ixSmallFont", 12 * scale, 18 * scale, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                end
                for v = 0, numOpts - 1 do
                    local val = v
                    local btn = valMenu:Add("DButton")
                    btn:SetText(tostring(val))
                    btn:SetPos(12 * scale + (val % 4) * (60 * scale + 4), 44 * scale + math.floor(val / 4) * (28 * scale + 2))
                    btn:SetSize(60 * scale, 28 * scale)
                    btn:SetFont(theme.fontSmall or "ixSmallFont")
                    btn.Paint = function(s2, w, h)
                        local col = theme.btnPrimary or Color(52, 120, 200)
                        if s2:IsHovered() then col = theme.btnPrimaryHover or Color(62, 140, 220) end
                        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, col)
                        draw.SimpleText(tostring(val), theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    end
                    btn.DoClick = function()
                        local key = (d.name and d.name:match("^%[%d+%]$")) and d.id or d.name
                        self.bodygroupList[key] = val
                        self:RefreshBodygroupList()
                        valMenu:Remove()
                        pick:Remove()
                    end
                end
            end
        end
    end
    local function refreshBodygroupList()
        if not IsValid(self.bodygroupContainer) then return end
        self.bodygroupContainer:Clear()
        local theme = self.theme or ix.itemforge.GetTheme()
        local scale = self.scale or ix.itemforge.Scale()
        local list = self.bodygroupList or {}
        local function addPickerTrigger()
            local row = self.bodygroupContainer:Add("DButton")
            row:SetText("")
            row:Dock(TOP)
            row:SetTall(28 * scale)
            row:DockMargin(4, 4, 4, 0)
            row.Paint = function(s, w, h)
                local border = theme.inputBorder or Color(70, 74, 88)
                if s:IsHovered() then border = theme.inputFocus or Color(52, 100, 180, 200) end
                draw.RoundedBox(4, 0, 0, w, h, Color(border.r, border.g, border.b, 60))
                draw.SimpleText("+ Click to add bodygroup", theme.fontSmall or "ixSmallFont", 10 * scale, h / 2, theme.listTextDim or Color(160, 164, 176), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            row.DoClick = openBodygroupPicker
        end
        addPickerTrigger()
        for key, val in pairs(list) do
            local k, v = key, val
            local row = self.bodygroupContainer:Add("DPanel")
            row:Dock(TOP)
            row:SetTall(26 * scale)
            row:DockMargin(4, 2, 4, 0)
            row.Paint = function() end
            local lbl = row:Add("DLabel")
            lbl:SetText(tostring(k) .. " = " .. tostring(v))
            lbl:Dock(LEFT)
            lbl:SetWide(220 * scale)
            lbl:DockMargin(6 * scale, 0, 0, 0)
            lbl:SetTextColor(theme.listText or color_white)
            lbl:SetFont(theme.fontSmall or "ixSmallFont")
            local remBtn = row:Add("DButton")
            remBtn:SetText("")
            remBtn:SetWide(26 * scale)
            remBtn:Dock(RIGHT)
            remBtn:SetFont(theme.fontSmall or "ixSmallFont")
            remBtn.Paint = function(s2, w, h)
                local col = theme.inputBg or Color(24, 26, 32)
                if s2:IsHovered() then col = theme.btnDanger or Color(180, 70, 70) end
                draw.RoundedBox(4, 0, 0, w, h, col)
                draw.SimpleText("✕", theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            remBtn.DoClick = function()
                self.bodygroupList[k] = nil
                self:RefreshBodygroupList()
            end
            row.DoClick = function()
                openBodygroupPicker()
            end
            row:SetCursor("hand")
        end
    end
    self.RefreshBodygroupList = function()
        refreshBodygroupList()
        if self.UpdateIconPreview then self:UpdateIconPreview() end
    end
    refreshBodygroupList()

    -- Submaterial: table [index] = material path (like bodygroups; submaterial overrides material per index)
    self.submaterialList = {}
    if istable(t.submaterial) then
        for k, v in pairs(t.submaterial) do
            self.submaterialList[tostring(k)] = isstring(v) and v or tostring(v)
        end
    end
    local smLbl = scroll:Add("DLabel")
    smLbl:Dock(TOP)
    smLbl:SetText("Submaterial")
    smLbl:SetFont(theme.fontSmall or "ixSmallFont")
    smLbl:DockMargin(0, 12, 0, 4)
    smLbl:SetTextColor(theme.listText or color_white)
    local smContainer = scroll:Add("DPanel")
    smContainer:Dock(TOP)
    smContainer:SetTall(120 * scale)
    smContainer:DockMargin(0, 0, 0, 4)
    smContainer.Paint = function() end
    self.submaterialContainer = smContainer
    local function openSubmaterialPicker()
        local model = (self.fields and self.fields.model and self.fields.model.GetValue) and self.fields.model:GetValue():Trim() or ""
        if not model or model == "" or not util.IsValidModel(model) then
            LocalPlayer():Notify("Set a model first to choose submaterials.")
            return
        end
        local ent = ClientsideModel(model, RENDERGROUP_OTHER)
        if not IsValid(ent) then
            LocalPlayer():Notify("Could not load model for submaterials.")
            return
        end
        ent:SetNoDraw(true)
        local mats = ent:GetMaterials()
        ent:Remove()
        if not mats or #mats == 0 then
            LocalPlayer():Notify("Model has no submaterials.")
            return
        end
        local pickW, pickH = 420 * scale, 380 * scale
        local pick = vgui.Create("DFrame")
        pick:SetSize(pickW, pickH)
        pick:Center()
        pick:SetTitle("")
        pick:SetDraggable(true)
        pick:ShowCloseButton(true)
        pick:MakePopup()
        pick.Paint = function(s, w, h)
            draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
            draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
            draw.SimpleText("Set submaterial", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local scrollP = pick:Add("DScrollPanel")
        scrollP:SetPos(12 * scale, 48 * scale)
        scrollP:SetSize(pickW - 24 * scale, pickH - 120 * scale)
        scrollP.Paint = function(s, w, h)
            draw.RoundedBox((theme.contentRadius or 10) * scale, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
        end
        for i = 0, #mats - 1 do
            local idx = i
            local row = scrollP:Add("DPanel")
            row:Dock(TOP)
            row:SetTall(36 * scale)
            row:DockMargin(0, 0, 0, 2)
            row.Paint = function() end
            local lbl = row:Add("DLabel")
            lbl:SetText(tostring(idx) .. ": " .. (mats[idx + 1] or "?"))
            lbl:Dock(LEFT)
            lbl:SetWide(200 * scale)
            lbl:DockMargin(6 * scale, 0, 0, 0)
            lbl:SetTextColor(theme.listText or color_white)
            lbl:SetFont(theme.fontSmall or "ixSmallFont")
            local entPath = row:Add("DTextEntry")
            entPath:Dock(FILL)
            entPath:DockMargin(8, 4, 8, 4)
            entPath:SetPlaceholderText("material path")
            entPath:SetFont(theme.fontSmall or "ixSmallFont")
            entPath:SetValue(self.submaterialList[tostring(idx)] or "")
            entPath.Paint = function(s, w, h)
                draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
                s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
            end
            entPath.OnValueChange = function(s, val)
                local v = val:Trim()
                if v == "" then self.submaterialList[tostring(idx)] = nil else self.submaterialList[tostring(idx)] = v end
                if self.RefreshSubmaterialList then self:RefreshSubmaterialList() end
                if self.UpdateIconPreview then self:UpdateIconPreview() end
            end
        end
        local doneBtn = pick:Add("DButton")
        doneBtn:SetPos(12 * scale, pickH - 52 * scale)
        doneBtn:SetSize(100 * scale, 36 * scale)
        doneBtn:SetText("Done")
        doneBtn.DoClick = function() pick:Remove() end
    end
    local function refreshSubmaterialList()
        if not IsValid(self.submaterialContainer) then return end
        self.submaterialContainer:Clear()
        local list = self.submaterialList or {}
        local hasAny = false
        for k, v in pairs(list) do
            if v and v ~= "" then hasAny = true break end
        end
        if not hasAny then
            local row = self.submaterialContainer:Add("DButton")
            row:SetText("")
            row:Dock(TOP)
            row:SetTall(28 * scale)
            row:DockMargin(4, 2, 4, 0)
            row.Paint = function(s, w, h)
                draw.RoundedBox(4, 0, 0, w, h, theme.listRowOdd or Color(44, 48, 58))
                draw.SimpleText("+ Click to add submaterial", theme.fontSmall or "ixSmallFont", 10 * scale, h / 2, theme.listTextDim or Color(160, 164, 176), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            row.DoClick = openSubmaterialPicker
            row:SetCursor("hand")
        else
            for k, v in pairs(list) do
                if v and v ~= "" then
                    local key, val = k, v
                    local row = self.submaterialContainer:Add("DPanel")
                    row:Dock(TOP)
                    row:SetTall(26 * scale)
                    row:DockMargin(4, 2, 4, 0)
                    row.Paint = function() end
                    local lbl = row:Add("DLabel")
                    lbl:SetText(tostring(key) .. " = " .. tostring(val))
                    lbl:Dock(LEFT)
                    lbl:SetWide(280 * scale)
                    lbl:DockMargin(6 * scale, 0, 0, 0)
                    lbl:SetTextColor(theme.listText or color_white)
                    lbl:SetFont(theme.fontSmall or "ixSmallFont")
                    local remBtn = row:Add("DButton")
                    remBtn:SetText("")
                    remBtn:SetWide(26 * scale)
                    remBtn:Dock(RIGHT)
                    remBtn.Paint = function(s2, w, h)
                        local col = theme.inputBg or Color(24, 26, 32)
                        if s2:IsHovered() then col = theme.btnDanger or Color(180, 70, 70) end
                        draw.RoundedBox(4, 0, 0, w, h, col)
                        draw.SimpleText("✕", theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    end
                    remBtn.DoClick = function()
                        self.submaterialList[key] = nil
                        self:RefreshSubmaterialList()
                    end
                    row.DoClick = openSubmaterialPicker
                    row:SetCursor("hand")
                end
            end
        end
    end
    self.RefreshSubmaterialList = function()
        refreshSubmaterialList()
        if self.UpdateIconPreview then self:UpdateIconPreview() end
    end
    refreshSubmaterialList()

    -- Color: optional tint for world model and icon
    self.colorValue = nil
    if istable(t.color) and (t.color.r or t.color[1] ~= nil) then
        self.colorValue = {
            r = t.color.r or t.color[1] or 255,
            g = t.color.g or t.color[2] or 255,
            b = t.color.b or t.color[3] or 255,
            a = t.color.a or t.color[4] or 255,
        }
    end
    local colorLbl = scroll:Add("DLabel")
    colorLbl:Dock(TOP)
    colorLbl:SetText("Color")
    colorLbl:SetFont(theme.fontSmall or "ixSmallFont")
    colorLbl:DockMargin(0, 12, 0, 4)
    colorLbl:SetTextColor(theme.listText or color_white)
    local colorRow = scroll:Add("DPanel")
    colorRow:Dock(TOP)
    colorRow:SetTall(36 * scale)
    colorRow:DockMargin(0, 0, 0, 4)
    colorRow.Paint = function() end
    local colorPreview = colorRow:Add("DPanel")
    colorPreview:SetWide(80 * scale)
    colorPreview:Dock(LEFT)
    colorPreview:DockMargin(0, 0, 8, 0)
    colorPreview.Paint = function(s, w, h)
        local c = self.colorValue
        local col = c and Color(c.r or 255, c.g or 255, c.b or 255, c.a or 255) or Color(255, 255, 255, 255)
        draw.RoundedBox(4, 0, 0, w, h, col)
        draw.RoundedBox(4, 0, 0, w, h, Color(0, 0, 0, 80))
    end
    local colorBtn = colorRow:Add("DButton")
    colorBtn:SetText("Pick color")
    colorBtn:Dock(LEFT)
    colorBtn:SetWide(90 * scale)
    colorBtn.DoClick = function()
        local picker = vgui.Create("DFrame")
        picker:SetSize(280 * scale, 200 * scale)
        picker:Center()
        picker:SetTitle("")
        picker:SetDraggable(true)
        picker:ShowCloseButton(true)
        picker:MakePopup()
        picker.Paint = function(s, w, h)
            draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
        end
        local mixer = picker:Add("DColorMixer")
        mixer:Dock(FILL)
        mixer:DockMargin(8, 8, 8, 8)
        mixer:SetColor(self.colorValue and Color(self.colorValue.r or 255, self.colorValue.g or 255, self.colorValue.b or 255, self.colorValue.a or 255) or Color(255, 255, 255, 255))
        mixer.ValueChanged = function(_, col)
            self.colorValue = { r = col.r, g = col.g, b = col.b, a = col.a }
            if self.UpdateIconPreview then self:UpdateIconPreview() end
        end
        local clearBtn = picker:Add("DButton")
        clearBtn:SetText("Clear color")
        clearBtn:Dock(BOTTOM)
        clearBtn:DockMargin(8, 0, 8, 8)
        clearBtn.DoClick = function()
            self.colorValue = nil
            if self.UpdateIconPreview then self:UpdateIconPreview() end
            picker:Remove()
        end
    end
    local clearColorBtn = colorRow:Add("DButton")
    clearColorBtn:SetText("Clear")
    clearColorBtn:Dock(LEFT)
    clearColorBtn:DockMargin(4, 0, 0, 0)
    clearColorBtn:SetWide(50 * scale)
    clearColorBtn.DoClick = function()
        self.colorValue = nil
        if self.UpdateIconPreview then self:UpdateIconPreview() end
    end

    -- Icon camera: pos, ang, fov for inventory icon rendering
    local iconCamLbl = scroll:Add("DLabel")
    iconCamLbl:Dock(TOP)
    iconCamLbl:SetText("Icon camera")
    iconCamLbl:SetFont(theme.fontSmall or "ixSmallFont")
    iconCamLbl:DockMargin(0, 12, 0, 4)
    iconCamLbl:SetTextColor(theme.listText or color_white)
    local ic = t.iconCam or {}
    local function parseVec(s)
        if not s or s:Trim() == "" then return nil end
        local parts = {}
        for v in string.gmatch(s, "[^,]+") do parts[#parts + 1] = tonumber(v:Trim()) end
        if #parts >= 3 then return Vector(parts[1] or 0, parts[2] or 0, parts[3] or 0) end
        return nil
    end
    local function parseAng(s)
        if not s or s:Trim() == "" then return nil end
        local parts = {}
        for v in string.gmatch(s, "[^,]+") do parts[#parts + 1] = tonumber(v:Trim()) end
        if #parts >= 3 then return Angle(parts[1] or 0, parts[2] or 0, parts[3] or 0) end
        return nil
    end
    local hasSavedCam = ic and (ic.pos or ic.ang or ic.fov or ic.cam_pos or ic.cam_ang or ic.cam_fov)
    local posStr = ic.pos and (tostring(ic.pos.x or ic.pos[1]) .. ", " .. tostring(ic.pos.y or ic.pos[2]) .. ", " .. tostring(ic.pos.z or ic.pos[3])) or (ic.cam_pos and tostring(ic.cam_pos)) or ""
    local angStr = ic.ang and (tostring(ic.ang.p or ic.ang[1]) .. ", " .. tostring(ic.ang.y or ic.ang[2]) .. ", " .. tostring(ic.ang.r or ic.ang[3])) or (ic.cam_ang and tostring(ic.cam_ang)) or ""
    local fovStr = (ic.fov or ic.cam_fov) and tostring(ic.fov or ic.cam_fov) or ""
    -- Auto (engine) uses PositionSpawnIcon defaults from the current model.
    local camPresets = {
        ["Helix (docs)"] = { pos = "0, 0, 60", ang = "90, 0, 0", fov = "45" },
        ["Forge (side)"] = { pos = "0, 200, 0", ang = "0, 270, 0", fov = "11.25" },
        Front = { pos = "0, -200, 0", ang = "0, 90, 0", fov = "11.25" },
        Back = { pos = "0, 200, 0", ang = "0, 270, 0", fov = "11.25" },
        Left = { pos = "-200, 0, 0", ang = "0, 0, 0", fov = "11.25" },
        Right = { pos = "200, 0, 0", ang = "0, 180, 0", fov = "11.25" },
        Top = { pos = "0, 0, 200", ang = "90, 0, 0", fov = "11.25" },
        Bottom = { pos = "0, 0, -200", ang = "-90, 0, 0", fov = "11.25" },
    }
    local PRESET_CUSTOM = "Custom (saved)"
    local presetOrder = {
        "Auto (engine)", "Helix (docs)", "Forge (side)",
        "Front", "Back", "Left", "Right", "Top", "Bottom",
        PRESET_CUSTOM,
    }
    local function fmtCamNumber(n)
        n = tonumber(n) or 0
        return string.format("%.2f", n):gsub("(%..-)0+$", "%1"):gsub("%.$", "")
    end
    local function camVecToString(v)
        return fmtCamNumber(v.x or v[1]) .. ", " .. fmtCamNumber(v.y or v[2]) .. ", " .. fmtCamNumber(v.z or v[3])
    end
    local function camAngToString(a)
        return fmtCamNumber(a.p or a[1]) .. ", " .. fmtCamNumber(a.y or a[2]) .. ", " .. fmtCamNumber(a.r or a[3])
    end
    local function computeEngineCameraDefaults()
        local pos, ang, fov
        local ent = IsValid(self.iconPreview) and self.iconPreview.Entity or nil
        if IsValid(ent) and PositionSpawnIcon then
            local tab = PositionSpawnIcon(ent, ent:GetPos(), true)
            if tab and tab.origin and tab.angles then
                pos = tab.origin
                ang = tab.angles
                fov = tonumber(tab.fov)
            end
        end
        pos = pos or Vector(0, 200, 0)
        ang = ang or Angle(0, 270, 0)
        fov = (fov and fov > 0) and fov or 11.25
        return camVecToString(pos), camAngToString(ang), fmtCamNumber(fov)
    end
    -- One field per row (full width entry) so narrow windows / scaled UIs don't clip labels.
    local camLblW = math.max(120 * scale, 96)
    local function iconCamFieldRow(labelText, val, ph)
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(36 * scale)
        row:DockMargin(0, 0, 0, 4)
        row.Paint = function() end
        local lbl = row:Add("DLabel")
        lbl:SetText(labelText)
        lbl:SetWide(camLblW)
        lbl:Dock(LEFT)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        lbl:SetTextColor(theme.listText or color_white)
        lbl:SetContentAlignment(4)
        if lbl.SetEllipses then lbl:SetEllipses(false) end
        local ent = row:Add("DTextEntry")
        ent:Dock(FILL)
        ent:DockMargin(8, 0, 0, 0)
        ent:SetValue(val)
        ent:SetPlaceholderText(ph)
        ent:SetFont(theme.fontSmall or "ixSmallFont")
        ent.OnValueChange = function() if self.UpdateIconPreview then self:UpdateIconPreview() end end
        styledTextEntry(ent)
        return ent
    end
    self.iconCamPosEntry = iconCamFieldRow("Position", posStr, "x, y, z")
    self.iconCamAngEntry = iconCamFieldRow("Angle", angStr, "p, y, r (pitch, yaw, roll)")
    self.iconCamFovEntry = iconCamFieldRow("FOV", fovStr, "e.g. 11.25")

    local presetRow = scroll:Add("DPanel")
    presetRow:Dock(TOP)
    presetRow:SetTall(36 * scale)
    presetRow:DockMargin(0, 4 * scale, 0, 4)
    presetRow.Paint = function() end
    local presetLbl = presetRow:Add("DLabel")
    presetLbl:SetText("Starting view")
    presetLbl:SetWide(100 * scale)
    presetLbl:Dock(LEFT)
    presetLbl:SetFont(theme.fontSmall or "ixSmallFont")
    presetLbl:SetTextColor(theme.listText or color_white)
    self.iconCamPresetCombo = presetRow:Add("DComboBox")
    self.iconCamPresetCombo:Dock(LEFT)
    self.iconCamPresetCombo:SetWide(160 * scale)
    self.iconCamPresetCombo:DockMargin(4, 0, 0, 0)
    self.iconCamPresetCombo:SetFont(theme.fontSmall or "ixSmallFont")
    for _, name in ipairs(presetOrder) do
        self.iconCamPresetCombo:AddChoice(name)
    end
    local function applyPreset(name)
        if name == "Auto (engine)" then
            local pPos, pAng, pFov = computeEngineCameraDefaults()
            if self.iconCamPosEntry and self.iconCamPosEntry.SetValue then self.iconCamPosEntry:SetValue(pPos) end
            if self.iconCamAngEntry and self.iconCamAngEntry.SetValue then self.iconCamAngEntry:SetValue(pAng) end
            if self.iconCamFovEntry and self.iconCamFovEntry.SetValue then self.iconCamFovEntry:SetValue(pFov) end
            if self.UpdateIconPreview then self:UpdateIconPreview() end
            return
        end
        if name == PRESET_CUSTOM then
            if self.UpdateIconPreview then self:UpdateIconPreview() end
            return
        end
        local p = camPresets[name]
        if not p then return end
        if self.iconCamPosEntry and self.iconCamPosEntry.SetValue then self.iconCamPosEntry:SetValue(p.pos) end
        if self.iconCamAngEntry and self.iconCamAngEntry.SetValue then self.iconCamAngEntry:SetValue(p.ang) end
        if self.iconCamFovEntry and self.iconCamFovEntry.SetValue then self.iconCamFovEntry:SetValue(p.fov or "11.25") end
        if self.UpdateIconPreview then self:UpdateIconPreview() end
    end
    self.iconCamPresetCombo.OnSelect = function(combo, index, value)
        applyPreset(value)
    end
    local defaultPreset = "Auto (engine)"
    if hasSavedCam then
        defaultPreset = nil
        for _, name in ipairs(presetOrder) do
            if name ~= "Auto (engine)" and name ~= PRESET_CUSTOM then
                local p = camPresets[name]
                if p and p.pos == posStr and p.ang == angStr and (fovStr == "" or tostring(p.fov) == tostring(fovStr)) then
                    defaultPreset = name
                    break
                end
            end
        end
        defaultPreset = defaultPreset or PRESET_CUSTOM
    end
    self.iconCamPresetCombo:ChooseOption(defaultPreset or "Auto (engine)")

    -- Preview: rendered icon with current model, skin, bodygroups, iconCam
    local prevLbl = scroll:Add("DLabel")
    prevLbl:Dock(TOP)
    prevLbl:SetText("Icon preview")
    prevLbl:SetFont(theme.fontSmall or "ixSmallFont")
    prevLbl:DockMargin(0, 8, 0, 4)
    prevLbl:SetTextColor(theme.listText or color_white)
    local prevPanel = scroll:Add("DPanel")
    prevPanel:Dock(TOP)
    prevPanel:SetTall(100 * scale)
    prevPanel:DockMargin(0, 0, 0, 8)
    prevPanel._slotW = 1
    prevPanel._slotH = 1
    prevPanel.Paint = function(s, w, h)
        draw.RoundedBox(4, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
    end
    -- Size and center the preview so its aspect ratio matches the item (same as baked icon w*64 x h*64)
    prevPanel.PerformLayout = function(s, pw, ph)
        local slotW = math.max(tonumber(s._slotW) or 1, 0.25)
        local slotH = math.max(tonumber(s._slotH) or 1, 0.25)
        local aspect = slotW / slotH
        local vw, vh
        if aspect >= (pw / ph) then
            vw = pw
            vh = pw / aspect
        else
            vh = ph
            vw = ph * aspect
        end
        local ip = s.iconPreview
        if IsValid(ip) then
            ip:SetPos((pw - vw) * 0.5, (ph - vh) * 0.5)
            ip:SetSize(vw, vh)
        end
    end
    self.iconPreview = prevPanel:Add("DModelPanel")
    prevPanel.iconPreview = self.iconPreview
    self.iconPreviewPanel = prevPanel
    self.iconPreview:SetSize(64 * scale, 64 * scale)
    self.iconPreview:SetMouseInputEnabled(false)
    self.iconPreview:SetAmbientLight(Color(120, 120, 120))
    self.iconPreview:SetDirectionalLight(BOX_TOP, Color(255, 255, 255), 0.8)
    self.iconPreview:SetDirectionalLight(BOX_FRONT, Color(180, 180, 180), 0.3)
    -- Store static camera so we can re-apply every layout and prevent DModelPanel's default rotation
    self.iconPreview._staticCamPos = Vector(0, 200, 0)
    self.iconPreview._staticCamAng = Angle(0, 270, 0)
    self.iconPreview._staticFOV = 11.25
    self.iconPreview.PerformLayout = function(s, w, h)
        if s.BaseClass and s.BaseClass.PerformLayout then s.BaseClass.PerformLayout(s, w, h) end
        -- Re-apply static camera every frame so the panel doesn't rotate (matches true icon draw)
        if s._staticCamPos then s:SetCamPos(s._staticCamPos) end
        if s._staticCamAng then s:SetLookAng(s._staticCamAng) end
        if s._staticFOV and s._staticFOV > 0 then s:SetFOV(s._staticFOV) end
    end
    -- DModelPanel's default LayoutEntity slowly rotates the entity; override to keep it static like the true icon.
    -- Re-apply skin, material, submaterial, color every frame so the panel doesn't override them.
    -- For color to show, wrap DrawModel so we set render.SetColorModulation (many models ignore entity:SetColor).
    local editorRef = self
    self.iconPreview.LayoutEntity = function(s, ent)
        if IsValid(ent) then
            ent:SetAngles(Angle(0, 0, 0))
            local skin = 0
            if editorRef.fields and editorRef.fields.skin and editorRef.fields.skin.GetValue then
                skin = tonumber(editorRef.fields.skin:GetValue():Trim()) or 0
            end
            ent:SetSkin(skin)
            local mat = (editorRef.fields and editorRef.fields.material and editorRef.fields.material.GetValue) and editorRef.fields.material:GetValue():Trim() or nil
            local submat = editorRef.submaterialList and not table.IsEmpty(editorRef.submaterialList) and editorRef.submaterialList or nil
            ix.itemforge.ApplyMaterialSubmaterialColor(ent, mat, submat, editorRef.colorValue)
            -- One-time DrawModel wrap so preview respects color (render modulation; read color each draw so clearing works)
            if not ent._forgeColorDrawWrapped then
                ent._forgeColorDrawWrapped = true
                local oldDraw = ent.DrawModel
                ent.DrawModel = function(e)
                    local c = editorRef.colorValue
                    if c and (c.r ~= nil or c[1] ~= nil) then
                        local r = (c.r or c[1] or 255) / 255
                        local g = (c.g or c[2] or 255) / 255
                        local b = (c.b or c[3] or 255) / 255
                        render.SetColorModulation(r, g, b)
                    end
                    oldDraw(e)
                    render.SetColorModulation(1, 1, 1)
                end
            end
            if s.RunAnimation then s:RunAnimation() end
        end
    end
    function self:UpdateIconPreview()
        if not IsValid(self.iconPreview) then return end
        -- Match preview viewport aspect ratio to item slot size (same as baked icon: w*64 x h*64)
        local slotW = 1
        local slotH = 1
        if self.fields and self.fields.width and self.fields.width.GetValue then
            slotW = math.max(tonumber(self.fields.width:GetValue():Trim()) or 1, 0.25)
        end
        if self.fields and self.fields.height and self.fields.height.GetValue then
            slotH = math.max(tonumber(self.fields.height:GetValue():Trim()) or 1, 0.25)
        end
        if self.iconPreviewPanel then
            self.iconPreviewPanel._slotW = slotW
            self.iconPreviewPanel._slotH = slotH
            self.iconPreviewPanel:InvalidateLayout(true)
        end
        local model = ""
        if self.fields and self.fields.model and self.fields.model.GetValue then
            model = ixForgeNormalizeModelPath(self.fields.model:GetValue())
        end
        if model == "" and self.template and self.template.model then
            model = ixForgeNormalizeModelPath(self.template.model)
        end
        if model ~= "" and util and util.PrecacheModel then
            util.PrecacheModel(model)
        end
        if model == "" or not util.IsValidModel(model) then
            model = "models/props_junk/popcan01a.mdl"
        end

        -- DModelPanel often instantiates Entity on the next frame; a full second pass fixes wrong/stuck meshes.
        local modelChanged = (self._forgePreviewModelCache ~= model)
        self._forgePreviewModelCache = model
        self.iconPreview:SetModel(model)
        if modelChanged then
            self._forgePreviewRetries = 0
            timer.Simple(0, function()
                if not IsValid(self) or not self.UpdateIconPreview then return end
                self:UpdateIconPreview()
            end)
            timer.Simple(0.12, function()
                if not IsValid(self) or not self.UpdateIconPreview then return end
                local ip = self.iconPreview
                local e = IsValid(ip) and ip.Entity or nil
                if not IsValid(e) then
                    self:UpdateIconPreview()
                    return
                end
                local want = ixForgeNormalizeModelPath(model)
                local have = ixForgeNormalizeModelPath(e:GetModel() or "")
                if want ~= "" and have ~= want then
                    self:UpdateIconPreview()
                end
            end)
        end

        local skin = 0
        if self.fields and self.fields.skin and self.fields.skin.GetValue then
            skin = tonumber(self.fields.skin:GetValue():Trim()) or 0
        end
        self.iconPreview:SetSkin(skin)
        local ent = self.iconPreview.Entity
        if not IsValid(ent) then
            self._forgePreviewRetries = (self._forgePreviewRetries or 0) + 1
            if self._forgePreviewRetries < 24 then
                timer.Simple(0.06, function()
                    if IsValid(self) and self.UpdateIconPreview then self:UpdateIconPreview() end
                end)
            end
        else
            self._forgePreviewRetries = 0
        end
        if IsValid(ent) then
            ent:SetSkin(skin)
            local bg = self.bodygroupList or {}
            for k, v in pairs(bg) do
                local idx = isnumber(k) and k or (ent.FindBodygroupByName and ent:FindBodygroupByName(tostring(k)))
                if idx ~= nil and idx >= 0 then ent:SetBodygroup(idx, tonumber(v) or 0) end
            end
            local mat = (self.fields and self.fields.material and self.fields.material.GetValue) and self.fields.material:GetValue():Trim() or nil
            local submat = self.submaterialList and not table.IsEmpty(self.submaterialList) and self.submaterialList or nil
            local col = self.colorValue
            ix.itemforge.ApplyMaterialSubmaterialColor(ent, mat, submat, col)
            if ent.SetPlaybackRate then ent:SetPlaybackRate(0) end
            if ent.ResetSequence then
                local seq = ent:SelectWeightedSequence(ACT_IDLE)
                if seq <= 0 then seq = (ent.LookupSequence and ent:LookupSequence("idle_unarmed")) or 0 end
                if seq > 0 then ent:ResetSequence(seq); if ent.SetCycle then ent:SetCycle(0) end end
            end
        end
        -- Always read and apply camera from Pos/Ang/FOV entries so preview updates when numbers change
        local pos, ang, fov
        if self.iconCamPosEntry and self.iconCamPosEntry.GetValue then
            pos = parseVec(self.iconCamPosEntry:GetValue())
        end
        if self.iconCamAngEntry and self.iconCamAngEntry.GetValue then
            ang = parseAng(self.iconCamAngEntry:GetValue())
        end
        if self.iconCamFovEntry and self.iconCamFovEntry.GetValue then
            local s = self.iconCamFovEntry:GetValue()
            fov = s and s ~= "" and tonumber(s:Trim()) or nil
        end
        -- Match Helix / ikon: when pos+ang empty, use PositionSpawnIcon (true 3/4 "spawn menu" framing).
        if not pos and not ang and IsValid(ent) and PositionSpawnIcon then
            local tab = PositionSpawnIcon(ent, ent:GetPos(), true)
            if tab and tab.origin and tab.angles then
                pos = tab.origin
                ang = tab.angles
                if (not fov or fov <= 0) and tab.fov and tab.fov > 0 then
                    fov = tab.fov
                end
            end
        end
        pos = pos or Vector(0, 200, 0)
        ang = ang or Angle(0, 270, 0)
        fov = (fov and fov > 0) and fov or 11.25
        self.iconPreview._staticCamPos = pos
        self.iconPreview._staticCamAng = ang
        self.iconPreview._staticFOV = fov
        self.iconPreview:SetCamPos(pos)
        self.iconPreview:SetLookAng(ang)
        self.iconPreview:SetFOV(fov)
        if IsValid(self.iconPreview) then self.iconPreview:InvalidateLayout(true) end
    end
    self:UpdateIconPreview()
    timer.Simple(0.05, function() if IsValid(self) and self.UpdateIconPreview then self:UpdateIconPreview() end end)
    timer.Simple(0.25, function() if IsValid(self) and self.UpdateIconPreview then self:UpdateIconPreview() end end)
    -- Real-time preview: update when model or skin changes (bodygroups use RefreshBodygroupList which already calls UpdateIconPreview)
    if self.fields and self.fields.model then
        self.fields.model.OnValueChange = function() if self.UpdateIconPreview then self:UpdateIconPreview() end end
    end
    if self.fields and self.fields.skin then
        self.fields.skin.OnValueChange = function() if self.UpdateIconPreview then self:UpdateIconPreview() end end
    end
    if self.fields and self.fields.material then
        self.fields.material.OnValueChange = function() if self.UpdateIconPreview then self:UpdateIconPreview() end end
    end
    if self.fields and self.fields.width then
        self.fields.width.OnValueChange = function() if self.UpdateIconPreview then self:UpdateIconPreview() end end
    end
    if self.fields and self.fields.height then
        self.fields.height.OnValueChange = function() if self.UpdateIconPreview then self:UpdateIconPreview() end end
    end
    local previewTid = "ixForgeIconPreview_" .. tostring(self)
    timer.Create(previewTid, 0.35, 0, function()
        if not IsValid(self) then timer.Remove(previewTid) return end
        if self.UpdateIconPreview then self:UpdateIconPreview() end
    end)

    -- attached functions
    local fnLbl = scroll:Add("DLabel")
    fnLbl:Dock(TOP)
    fnLbl:SetText("Attached Functions")
    fnLbl:SetFont(theme.fontSmall or "ixSmallFont")
    fnLbl:DockMargin(0, 12, 0, 4)
    fnLbl:SetTextColor(theme.listText or color_white)
    self.fnList = scroll:Add("DPanel")
    self.fnList:Dock(TOP)
    self.fnList:SetTall(120 * scale)
    self.fnList:DockMargin(0, 0, 0, 8)
    self.fnList.Paint = function(s, w, h)
        draw.RoundedBox(4, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
    end
    self.attachedFunctions = t.attachedFunctions or {}
    self:RefreshFnList()

    -- hardcoded modules (landmine, etc.) — stored in template.hardcodedModules (JSON-safe)
    do
        local hc = t.hardcodedModules
        self.hardcodedModules = {}
        if istable(hc) and next(hc) ~= nil then
            local js = util.TableToJSON(hc)
            if js and js ~= "" then
                local ok, copy = pcall(util.JSONToTable, js)
                if ok and istable(copy) then self.hardcodedModules = copy end
            end
        end
    end

    local hcLbl = scroll:Add("DLabel")
    hcLbl:Dock(TOP)
    hcLbl:SetText("Hardcoded Functions")
    hcLbl:SetFont(theme.fontSmall or "ixSmallFont")
    hcLbl:DockMargin(0, 8, 0, 4)
    hcLbl:SetTextColor(theme.listText or color_white)
    self.hcList = scroll:Add("DPanel")
    self.hcList:Dock(TOP)
    self.hcList:SetTall(140 * scale)
    self.hcList:DockMargin(0, 0, 0, 8)
    self.hcList.Paint = function(s, w, h)
        draw.RoundedBox(4, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
    end
    self:RefreshHcList()

    local addHcBtn = scroll:Add("DButton")
    addHcBtn:Dock(TOP)
    addHcBtn:SetTall(32 * scale)
    addHcBtn:DockMargin(0, 0, 0, 8)
    addHcBtn:SetText("")
    addHcBtn.Paint = function(s, w, h)
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
        if s:IsHovered() then draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, theme.btnPrimaryHover or Color(62, 140, 220)) end
        draw.SimpleText("Add Hardcoded Module", theme.fontSmall or "ixSmallFont", w/2, h/2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    addHcBtn.DoClick = function()
        local ids = ix.itemforge.GetHardcodedModuleIds and ix.itemforge.GetHardcodedModuleIds() or { "landmine" }
        local list = {}
        for _, mid in ipairs(ids) do
            local title = ix.itemforge.GetHardcodedModuleTitle and ix.itemforge.GetHardcodedModuleTitle(mid) or mid
            table.insert(list, { id = mid, name = title })
        end
        table.sort(list, function(a, b) return (a.name or a.id):lower() < (b.name or b.id):lower() end)
        local pickW, pickH = 380 * scale, 420 * scale
        local pick = vgui.Create("DFrame")
        pick:SetSize(pickW, pickH)
        pick:Center()
        pick:SetTitle("")
        pick:SetDraggable(true)
        pick:ShowCloseButton(true)
        pick:MakePopup()
        pick.Paint = function(s, w, h)
            draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
            draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
            draw.SimpleText("Add Hardcoded Module", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local search = pick:Add("DTextEntry")
        search:SetPos(12 * scale, 48 * scale)
        search:SetSize(pickW - 24 * scale, 28 * scale)
        search:SetPlaceholderText("Search by name or id...")
        search:SetFont(theme.fontSmall or "ixSmallFont")
        search.Paint = function(s, w, h)
            draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
            s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
        end
        local scroll = pick:Add("DScrollPanel")
        scroll:SetPos(12 * scale, 84 * scale)
        scroll:SetSize(pickW - 24 * scale, pickH - 96 * scale)
        scroll.Paint = function(s, w, h)
            draw.RoundedBox((theme.contentRadius or 10) * scale, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
        end
        local function buildList(filter)
            filter = (filter or ""):Trim():lower()
            scroll:Clear()
            local idx = 0
            for _, row in ipairs(list) do
                local show = filter == "" or (row.name and row.name:lower():find(filter, 1, true)) or (row.id and tostring(row.id):lower():find(filter, 1, true))
                if show then
                    idx = idx + 1
                    local i = idx
                    local r = row
                    local mid = r.id
                    local p = scroll:Add("DButton")
                    p:SetText("")
                    p:Dock(TOP)
                    p:SetTall(36 * scale)
                    p:DockMargin(0, 0, 0, 2)
                    local bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58))
                    p.Paint = function(s2, w2, h2)
                        if s2:IsHovered() then bg = theme.listRowHover or Color(58, 62, 74) else bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58)) end
                        draw.RoundedBox(4, 0, 0, w2, h2, bg)
                        draw.SimpleText(r.name or r.id, theme.fontSmall or "ixSmallFont", 10 * scale, h2 / 2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    end
                    p.DoClick = function()
                        if mid == "landmine" and ix.itemforge.FORGE_LANDMINE_DEFAULTS then
                            local opts = {}
                            for k, v in pairs(ix.itemforge.FORGE_LANDMINE_DEFAULTS) do
                                opts[k] = v
                            end
                            table.insert(self.hardcodedModules, { moduleId = "landmine", options = opts })
                        elseif mid == "image_viewer" and ix.itemforge.FORGE_IMAGE_VIEWER_DEFAULTS then
                            local opts = {}
                            for k, v in pairs(ix.itemforge.FORGE_IMAGE_VIEWER_DEFAULTS) do
                                opts[k] = v
                            end
                            table.insert(self.hardcodedModules, { moduleId = "image_viewer", options = opts })
                        elseif mid == "document_viewer" and ix.itemforge.FORGE_DOCUMENT_VIEWER_DEFAULTS then
                            local opts = {}
                            for k, v in pairs(ix.itemforge.FORGE_DOCUMENT_VIEWER_DEFAULTS) do
                                opts[k] = v
                            end
                            table.insert(self.hardcodedModules, { moduleId = "document_viewer", options = opts })
                        else
                            table.insert(self.hardcodedModules, { moduleId = mid, options = {} })
                        end
                        self:RefreshHcList()
                        pick:Remove()
                    end
                end
            end
        end
        buildList("")
        search.OnValueChange = function(s, val) buildList(val) end
    end

    local addFnBtn = scroll:Add("DButton")
    addFnBtn:Dock(TOP)
    addFnBtn:SetTall(32 * scale)
    addFnBtn:DockMargin(0, 0, 0, 8)
    addFnBtn:SetText("")
    addFnBtn.Paint = function(s, w, h)
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, theme.btnPrimary or Color(52, 120, 200))
        if s:IsHovered() then draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, theme.btnPrimaryHover or Color(62, 140, 220)) end
        draw.SimpleText("Add Function", theme.fontSmall or "ixSmallFont", w/2, h/2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    addFnBtn.DoClick = function()
        local funcs = ix.itemforge.functions or {}
        local list = {}
        for id, fn in pairs(funcs) do
            table.insert(list, { id = id, name = fn.name or id, tip = fn.tip or fn.name or id })
        end
        table.sort(list, function(a, b) return (a.name or a.id):lower() < (b.name or b.id):lower() end)
        local pickW, pickH = 380 * scale, 420 * scale
        local pick = vgui.Create("DFrame")
        pick:SetSize(pickW, pickH)
        pick:Center()
        pick:SetTitle("")
        pick:SetDraggable(true)
        pick:ShowCloseButton(true)
        pick:MakePopup()
        pick.Paint = function(s, w, h)
            draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
            draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
            draw.SimpleText("Add Function", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        local search = pick:Add("DTextEntry")
        search:SetPos(12 * scale, 48 * scale)
        search:SetSize(pickW - 24 * scale, 28 * scale)
        search:SetPlaceholderText("Search by name or id...")
        search:SetFont(theme.fontSmall or "ixSmallFont")
        search.Paint = function(s, w, h)
            draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
            s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
        end
        local scroll = pick:Add("DScrollPanel")
        scroll:SetPos(12 * scale, 84 * scale)
        scroll:SetSize(pickW - 24 * scale, pickH - 96 * scale)
        scroll.Paint = function(s, w, h)
            draw.RoundedBox((theme.contentRadius or 10) * scale, 0, 0, w, h, theme.contentBg or Color(32, 35, 42))
        end
        local function buildList(filter)
            filter = (filter or ""):Trim():lower()
            scroll:Clear()
            local idx = 0
            for _, row in ipairs(list) do
                local show = filter == "" or (row.name and row.name:lower():find(filter, 1, true)) or (row.id and tostring(row.id):lower():find(filter, 1, true))
                if show then
                    idx = idx + 1
                    local i = idx
                    local r = row
                    local p = scroll:Add("DButton")
                    p:SetText("")
                    p:Dock(TOP)
                    p:SetTall(36 * scale)
                    p:DockMargin(0, 0, 0, 2)
                    local bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58))
                    p.Paint = function(s2, w, h)
                        if s2:IsHovered() then bg = theme.listRowHover or Color(58, 62, 74) else bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58)) end
                        draw.RoundedBox(4, 0, 0, w, h, bg)
                        draw.SimpleText(r.name or r.id, theme.fontSmall or "ixSmallFont", 10 * scale, h/2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    end
                    p.DoClick = function()
                        table.insert(self.attachedFunctions, { functionId = r.id, options = {} })
                        self:RefreshFnList()
                        pick:Remove()
                    end
                end
            end
        end
        buildList("")
        search.OnValueChange = function(s, val) buildList(val) end
    end

    -- buttons
    local btnRow = self:Add("DPanel")
    btnRow:Dock(BOTTOM)
    btnRow:SetTall(52 * scale)
    btnRow:DockMargin(12, 0, 12, 12)
    btnRow.Paint = function() end
    local saveBtn = btnRow:Add("DButton")
    saveBtn:SetText("")
    saveBtn:SetWide(140 * scale)
    saveBtn:Dock(LEFT)
    saveBtn:DockMargin(0, 0, 8, 0)
    saveBtn.Paint = function(s, w, h)
        local col = theme.btnPrimary or Color(52, 120, 200)
        if s:IsHovered() then col = theme.btnPrimaryHover or Color(62, 140, 220) end
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, col)
        draw.SimpleText("Save item", theme.fontSmall or "ixSmallFont", w/2, h/2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    saveBtn.DoClick = function()
        self:Save(true)
    end
    local delBtn = btnRow:Add("DButton")
    delBtn:SetText("")
    delBtn:SetWide(80 * scale)
    delBtn:Dock(RIGHT)
    delBtn.Paint = function(s, w, h)
        local col = theme.btnDanger or Color(180, 70, 70)
        if s:IsHovered() then col = theme.btnDangerHover or Color(200, 85, 85) end
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w, h, col)
        draw.SimpleText("Delete", theme.fontSmall or "ixSmallFont", w/2, h/2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    delBtn.DoClick = function()
        if not self.template.uniqueID then return end
        net.Start("ixItemForgeDeleteTemplate")
        net.WriteString(self.template.uniqueID)
        net.SendToServer()
        self:Remove()
        if self.callback then self.callback() end
    end
    if not self.template.uniqueID then delBtn:SetVisible(false) end

    self.fields = fields
end

function PANEL:Paint(w, h)
    local theme = self.theme or ix.itemforge.GetTheme()
    local scale = self.scale or ix.itemforge.Scale()
    local radius = (theme.frameRadius or 12) * scale
    local pad = (theme.framePadding or 24) * scale
    draw.RoundedBox(radius, 0, 0, w, h, theme.frameBg or Color(28, 30, 36, 250))
    draw.RoundedBoxEx(radius, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
    local title = (self.template and self.template.uniqueID and self.template.uniqueID ~= "") and "Edit item" or "Create New Item"
    draw.SimpleText(title, theme.fontTitle or "ixSubTitleFont", pad, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function PANEL:OpenLandmineOptionsEditor(entry)
    if not entry or tostring(entry.moduleId or entry.id or "") ~= "landmine" then return end
    entry.options = entry.options or {}
    local theme = self.theme or ix.itemforge.GetTheme()
    local scale = self.scale or ix.itemforge.Scale()
    local fr = vgui.Create("DFrame")
    fr:SetSize(420 * scale, 520 * scale)
    fr:Center()
    fr:SetTitle("")
    fr:SetDraggable(true)
    fr:ShowCloseButton(true)
    fr:MakePopup()
    fr.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        draw.SimpleText("Landmine options", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    local scroll = fr:Add("DScrollPanel")
    scroll:SetPos(12 * scale, 48 * scale)
    scroll:SetSize(fr:GetWide() - 24 * scale, fr:GetTall() - 100 * scale)

    local o = entry.options
    local rows = {
        { k = "armLabel", lbl = "Arm menu text", def = "Arm" },
        { k = "disarmLabel", lbl = "Disarm menu text", def = "Disarm" },
        { k = "proximityRange", lbl = "Proximity range (uu, when Proximity = Yes)", def = "128", num = true },
        { k = "contactRadius", lbl = "Step radius (uu, when Proximity = No)", def = "56", num = true },
        { k = "blastDamage", lbl = "Blast damage", def = "100", num = true },
        { k = "blastRadius", lbl = "Damage radius (uu)", def = "200", num = true },
        { k = "physicsRadius", lbl = "Physics push radius (uu, blank = damage radius)", def = "", num = true },
        { k = "blastMagnitude", lbl = "Blast magnitude / shake", def = "120", num = true },
        { k = "effectScale", lbl = "Explosion effect scale", def = "1", num = true },
        { k = "armSound", lbl = "Arm sound path (optional)", def = "" },
        { k = "disarmSound", lbl = "Disarm sound path (optional)", def = "" },
        { k = "explodeSound", lbl = "Explosion sound path (optional)", def = "" },
    }

    local y = 0
    local proximityRow = scroll:Add("DPanel")
    proximityRow:SetPos(0, y)
    proximityRow:SetSize(scroll:GetWide(), 28 * scale)
    proximityRow.Paint = function() end
    local pl = proximityRow:Add("DLabel")
    pl:SetPos(0, 0)
    pl:SetSize(200 * scale, 28 * scale)
    pl:SetText("Proximity trigger")
    pl:SetFont(theme.fontSmall or "ixSmallFont")
    pl:SetTextColor(theme.listText or color_white)
    local pcombo = proximityRow:Add("DComboBox")
    pcombo:SetPos(210 * scale, 2 * scale)
    pcombo:SetSize(scroll:GetWide() - 210 * scale, 24 * scale)
    pcombo:AddChoice("No")
    pcombo:AddChoice("Yes")
    if pcombo.SetText then
        pcombo:SetText(o.proximity and "Yes" or "No")
    elseif pcombo.ChooseOption then
        pcombo:ChooseOption(o.proximity and "Yes" or "No")
    end
    y = y + 32 * scale

    local entries = {}
    for _, r in ipairs(rows) do
        local row = scroll:Add("DPanel")
        row:SetPos(0, y)
        row:SetSize(scroll:GetWide(), 28 * scale)
        row.Paint = function() end
        local lab = row:Add("DLabel")
        lab:SetPos(0, 0)
        lab:SetSize(200 * scale, 28 * scale)
        lab:SetText(r.lbl)
        lab:SetFont(theme.fontSmall or "ixSmallFont")
        lab:SetTextColor(theme.listText or color_white)
        local ent = row:Add("DTextEntry")
        ent:SetPos(210 * scale, 2 * scale)
        ent:SetSize(scroll:GetWide() - 210 * scale, 24 * scale)
        ent:SetFont(theme.fontSmall or "ixSmallFont")
        local cur = o[r.k]
        if cur == nil then
            ent:SetText(r.def)
        elseif r.num then
            ent:SetText(tostring(cur))
        else
            ent:SetText(tostring(cur))
        end
        entries[r.k] = ent
        y = y + 32 * scale
    end

    local ok = fr:Add("DButton")
    ok:SetPos(12 * scale, fr:GetTall() - 44 * scale)
    ok:SetSize(120 * scale, 32 * scale)
    ok:SetText("OK")
    ok.DoClick = function()
        local pv = pcombo.GetText and pcombo:GetText() or pcombo:GetValue()
        o.proximity = pv == "Yes"
        for _, r in ipairs(rows) do
            local e = entries[r.k]
            if IsValid(e) then
                local s = e:GetValue():Trim()
                if r.num then
                    if s == "" and r.k == "physicsRadius" then
                        o[r.k] = nil
                    else
                        o[r.k] = tonumber(s) or tonumber(r.def) or 0
                    end
                else
                    o[r.k] = s
                end
            end
        end
        fr:Remove()
    end
end

function PANEL:OpenImageViewerOptionsEditor(entry)
    if not entry or tostring(entry.moduleId or entry.id or "") ~= "image_viewer" then return end
    entry.options = entry.options or {}
    local theme = self.theme or ix.itemforge.GetTheme()
    local scale = self.scale or ix.itemforge.Scale()
    local fr = vgui.Create("DFrame")
    fr:SetSize(460 * scale, 640 * scale)
    fr:Center()
    fr:SetTitle("")
    fr:SetDraggable(true)
    fr:ShowCloseButton(true)
    fr:MakePopup()
    fr.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        draw.SimpleText("Image Viewer options", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    local scroll = fr:Add("DScrollPanel")
    scroll:SetPos(12 * scale, 48 * scale)
    scroll:SetSize(fr:GetWide() - 24 * scale, fr:GetTall() - 100 * scale)

    local o = entry.options

    local function addTextRow(lbl, key, def, tall)
        tall = tall or 28
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(tall * scale)
        row:DockMargin(0, 0, 0, 4 * scale)
        row.Paint = function() end
        local lab = row:Add("DLabel")
        lab:SetPos(0, 0)
        lab:SetSize(200 * scale, tall * scale)
        lab:SetText(lbl)
        lab:SetFont(theme.fontSmall or "ixSmallFont")
        lab:SetTextColor(theme.listText or color_white)
        local ent = row:Add("DTextEntry")
        ent:SetPos(210 * scale, 2 * scale)
        ent:SetSize(scroll:GetWide() - 210 * scale, math.max(22, tall - 4) * scale)
        ent:SetFont(theme.fontSmall or "ixSmallFont")
        ent:SetMultiline(tall > 28)
        local cur = o[key]
        if cur == nil then
            ent:SetText(def or "")
        else
            ent:SetText(tostring(cur))
        end
        return ent
    end

    local function addYesNoRow(lbl, key, defaultYes)
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(28 * scale)
        row:DockMargin(0, 0, 0, 4 * scale)
        row.Paint = function() end
        local lab = row:Add("DLabel")
        lab:SetPos(0, 0)
        lab:SetSize(200 * scale, 28 * scale)
        lab:SetText(lbl)
        lab:SetFont(theme.fontSmall or "ixSmallFont")
        lab:SetTextColor(theme.listText or color_white)
        local combo = row:Add("DComboBox")
        combo:SetPos(210 * scale, 2 * scale)
        combo:SetSize(scroll:GetWide() - 210 * scale, 24 * scale)
        combo:AddChoice("No")
        combo:AddChoice("Yes")
        local on = o[key]
        if on == nil then on = defaultYes end
        if on == true or on == 1 or on == "1" or on == "true" then
            if combo.SetText then combo:SetText("Yes") elseif combo.ChooseOption then combo:ChooseOption("Yes") end
        else
            if combo.SetText then combo:SetText("No") elseif combo.ChooseOption then combo:ChooseOption("No") end
        end
        return combo
    end

    local eUse = addTextRow("Use / menu text", "useText", "Image Viewer", 28)
    local eIcon = addTextRow("Icon (icon16/...)", "icon", "icon16/picture_go.png", 28)

    local urlLblRow = scroll:Add("DPanel")
    urlLblRow:Dock(TOP)
    urlLblRow:SetTall(22 * scale)
    urlLblRow:DockMargin(0, 0, 0, 2 * scale)
    urlLblRow.Paint = function() end
    local urlHdr = urlLblRow:Add("DLabel")
    urlHdr:SetText("Image URLs (comma-separated)")
    urlHdr:SetPos(0, 0)
    urlHdr:SetSize(200 * scale, 22 * scale)
    urlHdr:SetFont(theme.fontSmall or "ixSmallFont")
    urlHdr:SetTextColor(theme.listText or color_white)

    local urlMinH = 128 * scale
    local urlMaxH = 320 * scale
    local urlLineH = 22 * scale
    local urlWrap = scroll:Add("DScrollPanel")
    urlWrap:Dock(TOP)
    urlWrap:SetTall(urlMinH + 8 * scale)
    urlWrap:DockMargin(0, 0, 0, 6 * scale)
    urlWrap.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, Color((theme.inputBorder or Color(70, 74, 88)).r, (theme.inputBorder or Color(70, 74, 88)).g, (theme.inputBorder or Color(70, 74, 88)).b, 80))
    end
    local urlVBar = urlWrap:GetVBar()
    if IsValid(urlVBar) then
        urlVBar:SetWide(10 * scale)
        urlVBar.Paint = function(s, w, h)
            draw.RoundedBox(4, 2, 0, w - 4, h, Color(32, 34, 42, 220))
        end
        local urlGrip = urlVBar.btnGrip
        if IsValid(urlGrip) then
            urlGrip.Paint = function(s, w, h)
                draw.RoundedBox(4, 2, 2, w - 4, h - 4, theme.inputFocus or Color(52, 100, 180, 200))
            end
        end
    end

    local urlEnt = urlWrap:Add("DTextEntry")
    urlEnt:Dock(TOP)
    urlEnt:SetMultiline(true)
    urlEnt:SetFont(theme.fontSmall or "ixSmallFont")
    urlEnt:SetTall(urlMinH)
    local rawUrls = o.imageUrls
    urlEnt:SetValue((rawUrls ~= nil and rawUrls ~= "") and tostring(rawUrls) or "")
    urlEnt:SetPlaceholderText("https://example.com/a.png, https://...")
    if urlEnt.SetVerticalScrollbarEnabled then urlEnt:SetVerticalScrollbarEnabled(true) end
    if urlEnt.SetEnterAllowed then urlEnt:SetEnterAllowed(true) end
    urlEnt.Paint = function(s, w, h)
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
    end
    local function resizeUrlEntry()
        local text = urlEnt:GetValue() or ""
        local lineCount = 1
        for _ in string.gmatch(text, "\n") do lineCount = lineCount + 1 end
        local newInnerH = math.min(urlMaxH, math.max(urlMinH, lineCount * urlLineH + 8 * scale))
        urlEnt:SetTall(newInnerH)
        urlWrap:SetTall(math.min(newInnerH + 12 * scale, urlMaxH + 24 * scale))
        if urlWrap.InvalidateLayout then urlWrap:InvalidateLayout(true) end
        if scroll.InvalidateLayout then scroll:InvalidateLayout(true) end
    end
    urlEnt.OnValueChange = function() resizeUrlEntry() end
    timer.Simple(0, function()
        if IsValid(urlEnt) then resizeUrlEntry() end
    end)
    local eUrls = urlEnt

    local cStretch = addYesNoRow("Stretch image to fill viewer?", "stretchToFill", false)
    local eViewSnd = addTextRow("View sound path", "viewSound", "", 28)
    local cViewLocal = addYesNoRow("Play view sound locally only?", "viewSoundLocal", false)
    local eViewRange = addTextRow("View sound range (uu, non-local)", "viewSoundRange", "300", 28)
    local eExitSnd = addTextRow("Exit / close sound path", "exitSound", "", 28)
    local cExitLocal = addYesNoRow("Play exit sound locally only?", "exitSoundLocal", false)
    local eExitRange = addTextRow("Exit sound range (uu, non-local)", "exitSoundRange", "300", 28)

    local help = scroll:Add("DLabel")
    help:Dock(TOP)
    help:SetTall(56 * scale)
    help:DockMargin(0, 4 * scale, 0, 4 * scale)
    help:SetText("Fit (No): large images shrink to the image area; small ones stay natural size; controls never cover the picture. Stretch (Yes): fills the area (may distort).")
    help:SetFont(theme.fontTiny or theme.fontSmall or "ixSmallFont")
    help:SetTextColor(theme.listTextDim or Color(160, 164, 176))
    if help.SetWrap then help:SetWrap(true) end

    local ok = fr:Add("DButton")
    ok:SetPos(12 * scale, fr:GetTall() - 44 * scale)
    ok:SetSize(120 * scale, 32 * scale)
    ok:SetText("OK")
    ok.DoClick = function()
        if IsValid(eUse) then o.useText = eUse:GetValue():Trim() end
        if IsValid(eIcon) then o.icon = eIcon:GetValue():Trim() end
        if IsValid(eUrls) then o.imageUrls = eUrls:GetValue() end
        if IsValid(eViewSnd) then o.viewSound = eViewSnd:GetValue():Trim() end
        if IsValid(eExitSnd) then o.exitSound = eExitSnd:GetValue():Trim() end
        if IsValid(eViewRange) then o.viewSoundRange = tonumber(eViewRange:GetValue()) or 300 end
        if IsValid(eExitRange) then o.exitSoundRange = tonumber(eExitRange:GetValue()) or 300 end
        local pv = cViewLocal.GetText and cViewLocal:GetText() or cViewLocal:GetValue()
        o.viewSoundLocal = pv == "Yes"
        pv = cExitLocal.GetText and cExitLocal:GetText() or cExitLocal:GetValue()
        o.exitSoundLocal = pv == "Yes"
        pv = cStretch.GetText and cStretch:GetText() or cStretch:GetValue()
        o.stretchToFill = pv == "Yes"
        fr:Remove()
    end
end

function PANEL:OpenDocumentViewerOptionsEditor(entry)
    if not entry or tostring(entry.moduleId or entry.id or "") ~= "document_viewer" then return end
    entry.options = entry.options or {}
    local theme = self.theme or ix.itemforge.GetTheme()
    local scale = self.scale or ix.itemforge.Scale()
    local fr = vgui.Create("DFrame")
    fr:SetSize(460 * scale, 520 * scale)
    fr:Center()
    fr:SetTitle("")
    fr:SetDraggable(true)
    fr:ShowCloseButton(true)
    fr:MakePopup()
    fr.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        draw.SimpleText("Document Viewer options", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 1, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    local scroll = fr:Add("DScrollPanel")
    scroll:SetPos(12 * scale, 48 * scale)
    scroll:SetSize(fr:GetWide() - 24 * scale, fr:GetTall() - 100 * scale)

    local o = entry.options

    local function addTextRow(lbl, key, def, tall)
        tall = tall or 28
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(tall * scale)
        row:DockMargin(0, 0, 0, 4 * scale)
        row.Paint = function() end
        local lab = row:Add("DLabel")
        lab:SetPos(0, 0)
        lab:SetSize(200 * scale, tall * scale)
        lab:SetText(lbl)
        lab:SetFont(theme.fontSmall or "ixSmallFont")
        lab:SetTextColor(theme.listText or color_white)
        local ent = row:Add("DTextEntry")
        ent:SetPos(210 * scale, 2 * scale)
        ent:SetSize(scroll:GetWide() - 210 * scale, math.max(22, tall - 4) * scale)
        ent:SetFont(theme.fontSmall or "ixSmallFont")
        ent:SetMultiline(tall > 28)
        local cur = o[key]
        if cur == nil then
            ent:SetText(def or "")
        else
            ent:SetText(tostring(cur))
        end
        return ent
    end

    local function addYesNoRow(lbl, key, defaultYes)
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(28 * scale)
        row:DockMargin(0, 0, 0, 4 * scale)
        row.Paint = function() end
        local lab = row:Add("DLabel")
        lab:SetPos(0, 0)
        lab:SetSize(200 * scale, 28 * scale)
        lab:SetText(lbl)
        lab:SetFont(theme.fontSmall or "ixSmallFont")
        lab:SetTextColor(theme.listText or color_white)
        local combo = row:Add("DComboBox")
        combo:SetPos(210 * scale, 2 * scale)
        combo:SetSize(scroll:GetWide() - 210 * scale, 24 * scale)
        combo:AddChoice("No")
        combo:AddChoice("Yes")
        local on = o[key]
        if on == nil then on = defaultYes end
        if on == true or on == 1 or on == "1" or on == "true" then
            if combo.SetText then combo:SetText("Yes") elseif combo.ChooseOption then combo:ChooseOption("Yes") end
        else
            if combo.SetText then combo:SetText("No") elseif combo.ChooseOption then combo:ChooseOption("No") end
        end
        return combo
    end

    local eUse = addTextRow("Use / menu text", "useText", "Document Viewer", 28)
    local eIcon = addTextRow("Icon (icon16/...)", "icon", "icon16/page_white_world.png", 28)
    local eUrl = addTextRow("Webpage URL", "webUrl", "", 28)
    local cStretch = addYesNoRow("Stretch webpage to fill viewer?", "stretchToFill", true)
    local eViewSnd = addTextRow("View sound path", "viewSound", "", 28)
    local cViewLocal = addYesNoRow("Play view sound locally only?", "viewSoundLocal", false)
    local eViewRange = addTextRow("View sound range (uu, non-local)", "viewSoundRange", "300", 28)
    local eExitSnd = addTextRow("Exit / close sound path", "exitSound", "", 28)
    local cExitLocal = addYesNoRow("Play exit sound locally only?", "exitSoundLocal", false)
    local eExitRange = addTextRow("Exit sound range (uu, non-local)", "exitSoundRange", "300", 28)

    local ok = fr:Add("DButton")
    ok:SetPos(12 * scale, fr:GetTall() - 44 * scale)
    ok:SetSize(120 * scale, 32 * scale)
    ok:SetText("OK")
    ok.DoClick = function()
        if IsValid(eUse) then o.useText = eUse:GetValue():Trim() end
        if IsValid(eIcon) then o.icon = eIcon:GetValue():Trim() end
        if IsValid(eUrl) then o.webUrl = eUrl:GetValue():Trim() end
        if IsValid(eViewSnd) then o.viewSound = eViewSnd:GetValue():Trim() end
        if IsValid(eExitSnd) then o.exitSound = eExitSnd:GetValue():Trim() end
        if IsValid(eViewRange) then o.viewSoundRange = tonumber(eViewRange:GetValue()) or 300 end
        if IsValid(eExitRange) then o.exitSoundRange = tonumber(eExitRange:GetValue()) or 300 end
        local pv = cViewLocal.GetText and cViewLocal:GetText() or cViewLocal:GetValue()
        o.viewSoundLocal = pv == "Yes"
        pv = cExitLocal.GetText and cExitLocal:GetText() or cExitLocal:GetValue()
        o.exitSoundLocal = pv == "Yes"
        pv = cStretch.GetText and cStretch:GetText() or cStretch:GetValue()
        o.stretchToFill = pv == "Yes"
        fr:Remove()
    end
end

function PANEL:RefreshHcList()
    if not IsValid(self.hcList) then return end
    self.hcList:Clear()
    local scale = self.scale
    local theme = self.theme
    for i, entry in ipairs(self.hardcodedModules or {}) do
        local idx = i
        local mid = tostring(entry.moduleId or entry.id or "?")
        local title = ix.itemforge.GetHardcodedModuleTitle and ix.itemforge.GetHardcodedModuleTitle(mid) or mid
        local row = self.hcList:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(30 * scale)
        row:DockMargin(4, 2, 4, 0)
        row.Paint = function() end
        local remBtn = row:Add("DButton")
        remBtn:SetText("")
        remBtn:SetWide(26 * scale)
        remBtn:Dock(RIGHT)
        remBtn.Paint = function(s2, w, h)
            local col = theme.inputBg or Color(24, 26, 32)
            if s2:IsHovered() then col = theme.btnDanger or Color(180, 70, 70) end
            draw.RoundedBox(4, 0, 0, w, h, col)
            draw.SimpleText("✕", theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        remBtn.DoClick = function()
            table.remove(self.hardcodedModules, idx)
            self:RefreshHcList()
        end
        local optBtn = row:Add("DButton")
        optBtn:SetText("")
        optBtn:SetWide(72 * scale)
        optBtn:Dock(RIGHT)
        optBtn:DockMargin(0, 0, 4, 0)
        optBtn.Paint = function(s2, w, h)
            draw.RoundedBox(4, 0, 0, w, h, theme.listRowEven or Color(38, 41, 50))
            draw.SimpleText("Options", theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.listText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        optBtn.DoClick = function()
            if mid == "landmine" then
                self:OpenLandmineOptionsEditor(entry)
            elseif mid == "image_viewer" then
                self:OpenImageViewerOptionsEditor(entry)
            elseif mid == "document_viewer" then
                self:OpenDocumentViewerOptionsEditor(entry)
            end
        end
        local lbl = row:Add("DLabel")
        lbl:SetText(title .. "  (#" .. i .. ")")
        lbl:Dock(FILL)
        lbl:DockMargin(4, 0, 6, 0)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        lbl:SetTextColor(theme.listText or color_white)
        lbl:SetContentAlignment(4)
    end
end

function PANEL:RefreshFnList()
    self.fnList:Clear()
    local scale = self.scale
    local theme = self.theme
    for i, entry in ipairs(self.attachedFunctions) do
        local fn = ix.itemforge.GetFunction(entry.functionId)
        local name = fn and (fn.name or entry.functionId) or entry.functionId
        local row = self.fnList:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(28 * scale)
        row:DockMargin(4, 2, 4, 0)
        row.Paint = function() end
        local remBtn = row:Add("DButton")
        remBtn:SetText("")
        remBtn:SetWide(26 * scale)
        remBtn:Dock(RIGHT)
        remBtn:SetFont(theme.fontSmall or "ixSmallFont")
        remBtn.Paint = function(s2, w, h)
            local col = theme.inputBg or Color(24, 26, 32)
            if s2:IsHovered() then col = theme.btnDanger or Color(180, 70, 70) end
            draw.RoundedBox(4, 0, 0, w, h, col)
            draw.SimpleText("✕", theme.fontSmall or "ixSmallFont", w / 2, h / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        remBtn.DoClick = function()
            table.remove(self.attachedFunctions, i)
            self:RefreshFnList()
        end
        local lbl = row:Add("DLabel")
        lbl:SetText(name)
        lbl:Dock(FILL)
        lbl:DockMargin(0, 0, 6, 0)
        lbl:SetFont(theme.fontSmall or "ixSmallFont")
        lbl:SetTextColor(theme.listText or color_white)
        lbl:SetContentAlignment(4)
        if lbl.SetEllipses then
            lbl:SetEllipses(false)
        end
    end
end

function PANEL:Save(saveToLibrary)
    local t = {}
    for key, ent in pairs(self.fields or {}) do
        if IsValid(ent) then
            if key == "description" then
                t[key] = ent:GetValue() or ""
            elseif ent.isBool then
                t[key] = ent:GetChecked() and true or false
            else
                local v = ent:GetValue():Trim()
                if ent.isNum then t[key] = tonumber(v) or 0 else t[key] = v end
            end
        end
    end
    t.uniqueID = (t.uniqueID or ""):gsub("%s+", "_")
    if t.uniqueID == "" then
        LocalPlayer():Notify("Unique ID is required")
        return
    end
    if self.template.copiedFrom and self.template.copiedFrom ~= "" then
        t.base = (self.template.base and self.template.base ~= "") and self.template.base or "base_forge_item"
    else
        local selectedBase = self.baseCombo and (
            self.baseCombo._ixSelectedValue
            or (self.baseCombo.GetText and self.baseCombo:GetText())
            or initialBase
        ) or initialBase
        selectedBase = isstring(selectedBase) and selectedBase:Trim() or ""
        t.base = selectedBase ~= "" and selectedBase or "base_forge_item"
    end
    for key in pairs(self.baseConfigFieldKeys or {}) do
        t[key] = nil
    end
    for _, def in ipairs(self.baseConfigDefs or {}) do
        if def.bases and def.bases[t.base] and IsValid(self.fields[def.key]) then
            local ent = self.fields[def.key]
            if ent.isBool then
                t[def.key] = ent:GetChecked() and true or false
            else
                local raw = ent:GetValue() and ent:GetValue():Trim() or ""
                if def.isNum then
                    t[def.key] = tonumber(raw) or 0
                else
                    t[def.key] = raw
                end
            end
        end
    end
    if t.base == "base_weapons" then
        t.isWeapon = true
    else
        t.isWeapon = nil
    end
    -- weight must be number or nil only (weight plugin expects number)
    t.weight = tonumber(t.weight) or nil
    -- World scales: number or nil (blank clears). Do not coerce empty → 0.
    for _, key in ipairs({ "wholescale", "xscale", "yscale", "zscale" }) do
        local n = tonumber(t[key])
        t[key] = n
    end
    -- Quality: only override when a valid option is selected; otherwise
    -- keep whatever the template already had so editing other fields
    -- doesn't silently clear quality.
    local selText = self.qualityCombo and self.qualityCombo:GetSelected()
    local selectedId = (self.qualityCombo and self.qualityCombo.choiceByText and selText)
        and self.qualityCombo.choiceByText[selText]
        or nil
    if selectedId ~= nil then
        t.quality = selectedId
    else
        t.quality = self.template.quality
    end
    t.bodygroup = nil
    if self.bodygroupList and not table.IsEmpty(self.bodygroupList) then
        t.bodygroup = {}
        for k, v in pairs(self.bodygroupList) do
            t.bodygroup[k] = v
        end
    end
    t.material = (self.fields and self.fields.material and self.fields.material.GetValue) and self.fields.material:GetValue():Trim() or nil
    if t.material == "" then t.material = nil end
    t.submaterial = nil
    if self.submaterialList and not table.IsEmpty(self.submaterialList) then
        t.submaterial = {}
        for k, v in pairs(self.submaterialList) do
            if v and v ~= "" then t.submaterial[tonumber(k) or k] = v end
        end
    end
    t.color = self.colorValue
    -- Icon camera: parse pos, ang, fov from entries (optional)
    t.iconCam = nil
    if self.iconCamPosEntry and self.iconCamPosEntry.GetValue then
        local posStr = self.iconCamPosEntry:GetValue():Trim()
        local angStr = self.iconCamAngEntry and self.iconCamAngEntry:GetValue() and self.iconCamAngEntry:GetValue():Trim() or ""
        local fovStr = self.iconCamFovEntry and self.iconCamFovEntry:GetValue() and self.iconCamFovEntry:GetValue():Trim() or ""
        local function parseVec(s)
            if not s or s == "" then return nil end
            local parts = {}
            for v in string.gmatch(s, "[^,]+") do parts[#parts + 1] = tonumber(v:Trim()) end
            if #parts >= 3 then return Vector(parts[1] or 0, parts[2] or 0, parts[3] or 0) end
            return nil
        end
        local function parseAng(s)
            if not s or s == "" then return nil end
            local parts = {}
            for v in string.gmatch(s, "[^,]+") do parts[#parts + 1] = tonumber(v:Trim()) end
            if #parts >= 3 then return Angle(parts[1] or 0, parts[2] or 0, parts[3] or 0) end
            return nil
        end
        local pos, ang, fov = parseVec(posStr), parseAng(angStr), tonumber(fovStr)
        if pos or ang or (fov and fov > 0) then
            t.iconCam = {}
            if pos then t.iconCam.pos = pos end
            if ang then t.iconCam.ang = ang end
            if fov and fov > 0 then t.iconCam.fov = fov end
        end
    end
    t.attachedFunctions = self.attachedFunctions
    t.hardcodedModules = self.hardcodedModules or {}
    local stackOn = IsValid(self.stackCheck) and self.stackCheck:GetChecked() or false
    t.stackable = stackOn and true or false
    local spawnFullStackOn = IsValid(self.spawnFullStackCheck) and self.spawnFullStackCheck:GetChecked()
    if spawnFullStackOn == nil then
        spawnFullStackOn = boolOrDefault(self.template and self.template.spawnfullstack, true)
    end
    t.spawnfullstack = spawnFullStackOn and true or false
    if stackOn then
        local lim = self.fields.stacklimit and IsValid(self.fields.stacklimit) and tonumber(self.fields.stacklimit:GetValue():Trim()) or 64
        local use = self.fields.stackconsumedonuse and IsValid(self.fields.stackconsumedonuse) and tonumber(self.fields.stackconsumedonuse:GetValue():Trim()) or 1
        t.stacklimit = (lim and lim >= 1) and lim or 64
        t.stackconsumedonuse = (use and use >= 1) and use or 1
    else
        t.stacklimit = nil
        t.stackconsumedonuse = nil
    end
    if self.template.copiedFrom and self.template.copiedFrom ~= "" then
        t.copiedFrom = self.template.copiedFrom
    end
    t.createdBy = self.template.createdBy or (LocalPlayer().SteamID and LocalPlayer():SteamID()) or "unknown"
    t.updatedAt = os.time()
    net.Start("ixItemForgeSaveTemplate")
    net.WriteTable(t)
    net.WriteBool(saveToLibrary)
    net.SendToServer()
    local cb = self.callback
    self:Remove()
    if cb then
        timer.Simple(0.05, function()
            if cb then cb() end
        end)
    end
end

vgui.Register("ixItemForgeEditor", PANEL, "DFrame")
