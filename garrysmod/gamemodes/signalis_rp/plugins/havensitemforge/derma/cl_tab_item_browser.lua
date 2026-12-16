-- item browser tab: list all ix item definitions (non-base items) and allow copying
-- them into the forge library under a new Unique ID (schema item unchanged).
-- Copy is available for schema items and forge/library items (full template clone when possible).

local PANEL = {}

function PANEL:Init()
    local scale = ix.itemforge.Scale()
    self.scale = scale
    self.theme = ix.itemforge.GetTheme()

    self.sortCol = "uniqueID"
    self.sortAsc = true
    self.searchFilter = ""
    self._lastLayoutW = 0

    -- Search → sort header → list. Per-row Spawn opens a themed popup (count + quality).
    self.searchPanel = self:Add("DPanel")
    self.searchPanel:Dock(TOP)
    self.searchPanel:SetTall(32 * scale)
    self.searchPanel:DockMargin(12 * scale, 8 * scale, 12 * scale, 4 * scale)
    self.searchPanel.Paint = function() end

    self.header = self:Add("DPanel")
    self.header:Dock(TOP)
    self.header:SetTall(36 * scale)
    self.header:DockMargin(12 * scale, 0, 12 * scale, 0)

    self.list = self:Add("DScrollPanel")
    self.list:Dock(FILL)
    self.list:DockMargin(12 * scale, 8 * scale, 12 * scale, 12 * scale)

    self.searchEntry = self.searchPanel:Add("DTextEntry")
    self.searchEntry:Dock(FILL)
    self.searchEntry:SetPlaceholderText("Search by name, ID, category...")
    self.searchEntry:SetFont(self.theme.fontSmall or "ixSmallFont")
    self.searchEntry.Paint = function(s, w, h)
        local th = ix.itemforge.GetTheme()
        draw.RoundedBox((th.inputRadius or 6) * scale, 0, 0, w, h, th.inputBg or Color(24, 26, 32))
        if s:IsEditing() or s:IsHovered() then
            local focusCol = th.inputFocus or Color(52, 100, 180)
            draw.RoundedBox((th.inputRadius or 6) * scale, 0, 0, w, h, Color(focusCol.r, focusCol.g, focusCol.b, 60))
        end
        s:DrawTextEntryText(th.inputText or color_white, th.inputFocus or color_white, th.inputPlaceholder or Color(120, 124, 140))
    end
    self.searchEntry.OnValueChange = function(s, val)
        self.searchFilter = (val and val:Trim():lower()) or ""
        self:SetData(self.data)
    end
end

-- First paint often runs before we have a real width; re-run SetData once layout settles (same idea as Item Library tab).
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

function PANEL:BuildHeader()
    self.header:Clear()
    local scale = self.scale
    local theme = self.theme
    local headerW = self:GetLayoutWidth()
    if headerW <= 0 then headerW = 1 end
    local actionW = 186 * scale
    local dataW = math.max(1, headerW - actionW)

    local cols = {
        { key = "uniqueID", label = "Unique ID", w = 0.18 },
        { key = "name", label = "Name", w = 0.20 },
        { key = "base", label = "Base", w = 0.14 },
        { key = "category", label = "Category", w = 0.16 },
        { key = "model", label = "Model", w = 0.32 },
    }

    local x = 0
    for i, col in ipairs(cols) do
        local cw = (i == #cols) and (dataW - x) or math.floor(dataW * col.w)
        local btn = self.header:Add("DButton")
        btn:SetPos(x, 0)
        btn:SetSize(cw, 36 * scale)
        btn:SetText("")
        btn.colKey = col.key
        btn.Paint = function(s, w, h)
            local hdrCol = theme.listHeaderBg or Color(50, 54, 64)
            draw.RoundedBox(0, 0, 0, w, h, hdrCol)
            local txt = col.label
            if self.sortCol == col.key then
                txt = txt .. (self.sortAsc and " ^" or " v")
            end
            draw.SimpleText(txt, theme.fontSmall or "ixSmallFont", 6, h / 2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if i ~= #cols then
                local sepCol = theme.listHeaderSeparator or Color(32, 34, 42)
                draw.RoundedBox(0, math.floor(w) - 1, 4, 1, h - 8, sepCol)
            end
        end
        btn.DoClick = function()
            if self.sortCol == col.key then
                self.sortAsc = not self.sortAsc
            else
                self.sortCol = col.key
                self.sortAsc = true
            end
            self:SetData(self.data)
        end
        x = x + cw
    end
end

function PANEL:GetModelString(item)
    if not item then return "" end
    local m = item.model
    if (not m or m == "") and item.GetModel and type(item.GetModel) == "function" then
        local ok, r = pcall(function() return item:GetModel() end)
        if ok and r then m = r end
    end
    return tostring(m or "")
end

function PANEL:GetDefinitionModelPath(def)
    if not def then return "models/props_junk/popcan01a.mdl" end
    local m = def.model
    if (not m or m == "") and def.GetModel and type(def.GetModel) == "function" then
        local ok, r = pcall(function() return def:GetModel() end)
        if ok and r then m = r end
    end
    m = tostring(m or ""):Trim()
    if m == "" or not util.IsValidModel(m) then
        m = "models/props_junk/popcan01a.mdl"
    end
    return m
end

-- Copy a browser item into the forge library as a NEW uniqueID; behavior cloned from source on register.
function PANEL:OpenCopyDialog(def)
    if not def or not def.uniqueID then return end
    if not ix.itemforge then return end
    local scale = self.scale or ix.itemforge.Scale()
    local theme = self.theme or ix.itemforge.GetTheme()
    local sourceUid = tostring(def.uniqueID)

    local function getBodygroups(it)
        if istable(it.bodygroup) and not table.IsEmpty(it.bodygroup) then return it.bodygroup end
        if it.GetBodygroups and type(it.GetBodygroups) == "function" then
            local ok, bgs = pcall(function() return it:GetBodygroups() end)
            if ok and istable(bgs) and not table.IsEmpty(bgs) then return bgs end
        end
        return nil
    end

    local function suggestId()
        local base = sourceUid .. "_copy"
        local cand = base
        local n = 1
        while (ix.item.list and ix.item.list[cand]) or (ix.itemforge.templates and ix.itemforge.templates[cand]) do
            n = n + 1
            cand = base .. n
        end
        return cand
    end

    local frame = vgui.Create("DFrame")
    frame:SetSize(420 * scale, 168 * scale)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36, 250))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 36 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        draw.SimpleText("Copy to forge library", theme.fontTitle or "ixSubTitleFont", 12 * scale, 18 * scale, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("New Unique ID (schema item stays unchanged)", theme.fontSmall or "ixSmallFont", 12 * scale, 52 * scale, theme.listTextDim or Color(160, 164, 176), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    local entry = frame:Add("DTextEntry")
    entry:SetPos(12 * scale, 72 * scale)
    entry:SetSize(frame:GetWide() - 24 * scale, 28 * scale)
    entry:SetFont(theme.fontSmall or "ixSmallFont")
    entry:SetValue(suggestId())
    entry:SetPlaceholderText("letters_numbers_underscore")
    entry.Paint = function(s, w, h)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w, h, theme.inputBg or Color(24, 26, 32))
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
    end

    local btnRow = frame:Add("DPanel")
    btnRow:SetPos(12 * scale, frame:GetTall() - 44 * scale)
    btnRow:SetSize(frame:GetWide() - 24 * scale, 32 * scale)
    btnRow.Paint = function() end

    local cancel = btnRow:Add("DButton")
    cancel:SetWide(100 * scale)
    cancel:Dock(LEFT)
    cancel:SetText("Cancel")
    cancel.DoClick = function() frame:Remove() end

    local ok = btnRow:Add("DButton")
    ok:Dock(FILL)
    ok:DockMargin(8, 0, 0, 0)
    ok:SetText("Save copy to library")
    ok.DoClick = function()
        local newId = entry:GetValue():Trim():gsub("%s+", "_")
        if newId == "" then
            LocalPlayer():Notify("Enter a Unique ID.")
            return
        end
        if newId == sourceUid then
            LocalPlayer():Notify("New ID must differ from the original.")
            return
        end
        if ix.item.list and ix.item.list[newId] then
            LocalPlayer():Notify("That Unique ID is already in use.")
            return
        end
        if ix.itemforge.templates and ix.itemforge.templates[newId] then
            LocalPlayer():Notify("The forge library already has that Unique ID.")
            return
        end

        local modelPath = self:GetDefinitionModelPath(def)

        local function callMethod(fn)
            if not fn or type(fn) ~= "function" then return nil end
            local ok, r = pcall(function() return fn(def) end)
            if ok then return r end
            return nil
        end

        --- Deep-clone a template table (vectors/angles become plain tables; ok for net + RegisterTemplate).
        local function cloneTemplateData(t)
            if not istable(t) then return nil end
            local js = util.TableToJSON(t)
            if not js or js == "" then return nil end
            local okJson, data = pcall(util.JSONToTable, js)
            if okJson and istable(data) then return data end
            return nil
        end

        local libTmpl = ix.itemforge.templates and ix.itemforge.templates[sourceUid]
        local embeddedTmpl = def.forgeTemplate
        local sourceTmpl = libTmpl or embeddedTmpl

        -- Deep-clone any stored template (library or ITEM.forgeTemplate), not only when flagged forge/library.
        local payload
        if sourceTmpl and istable(sourceTmpl) and (sourceTmpl.uniqueID or sourceTmpl.name or sourceTmpl.model) then
            payload = cloneTemplateData(sourceTmpl)
            if payload then
                payload.functions = nil
                payload.deletedAt = nil
                payload.createdBy = nil
                payload.updatedAt = nil
                payload.uniqueID = newId
                payload.copiedFrom = sourceUid
                payload.preserveExisting = false
                local baseName = payload.name or def.name or sourceUid
                payload.name = baseName .. " (copy)"
            end
        end

        if not payload then
            payload = {
                uniqueID = newId,
                copiedFrom = sourceUid,
                name = (def.name or def.uniqueID) .. " (copy)",
                description = def.description or "",
                model = modelPath,
                skin = def.skin or 0,
                width = def.width or callMethod(def.GetWidth) or 1,
                height = def.height or callMethod(def.GetHeight) or 1,
                weight = def.weight ~= nil and def.weight or callMethod(def.GetWeight),
                price = def.price or 0,
                category = def.category or "Miscellaneous",
                -- Carry over schema stack flags so the copied template behaves like the source
                -- when Helix tries to combine stacks on inventory add/pickup/spawn.
                stackable = def.stackable,
                stacklimit = def.stacklimit,
                stackconsumedonuse = def.stackconsumedonuse,
                spawnfullstack = def.spawnfullstack,
                flag = def.flag,
                quality = def.quality or callMethod(def.GetQuality),
                bodygroup = getBodygroups(def),
                iconCam = def.iconCam,
                material = def.material,
                submaterial = def.submaterial,
                color = def.color,
                attachedFunctions = {},
                hardcodedModules = {},
                base = def.base or "base_forge_item",
                invWidth = def.invWidth or callMethod(def.GetInventoryWidth),
                invHeight = def.invHeight or callMethod(def.GetInventoryHeight),
                ammoType = def.ammoType or def.ammo,
                ammoAmount = def.ammoAmount,
                ammoSound = def.ammoSound,
                ammoCapacity = def.ammoCapacity,
                keepempty = def.keepempty,
                bulletWeightMultiplier = def.bulletWeightMultiplier,
                addHunger = def.addHunger,
                addThirst = def.addThirst,
                addHealth = def.addHealth,
                addStamina = def.addStamina,
                eatSound = def.eatSound,
                longrange = def.longrange,
                walkietalkie = def.walkietalkie,
                duplex = def.duplex,
                outfitCategory = def.outfitCategory,
                armor = def.armor,
            }
        end

        for k, v in pairs(payload) do
            if v == "" then payload[k] = nil end
        end

        if not istable(payload.attachedFunctions) then
            payload.attachedFunctions = {}
        end
        if not istable(payload.hardcodedModules) then
            payload.hardcodedModules = {}
        end

        -- Weapon copies: forge templates often used base_forge_item; force weapon base + SWEP class from the source item.
        local isWep = def.isWeapon == true
            or (isstring(def.class) and def.class:sub(1, 7) == "weapon_")
        if isWep then
            payload.base = def.base or payload.base or "base_weapons"
            payload.weaponClass = def.class
            if def.weaponCategory then payload.weaponCategory = def.weaponCategory end
            payload.isWeapon = true
            if def.isGrenade ~= nil then payload.isGrenade = def.isGrenade end
        end

        net.Start("ixItemForgeSaveTemplate")
        net.WriteTable(payload)
        net.WriteBool(true)
        net.SendToServer()

        local lp = LocalPlayer()
        if IsValid(lp) and lp.Notify then
            lp:Notify("Copied " .. sourceUid .. " -> " .. newId)
        end
        frame:Remove()

        if IsValid(ix.gui.itemforge) and ix.gui.itemforge.RequestData then
            timer.Simple(0.1, function()
                if IsValid(ix.gui.itemforge) then
                    ix.gui.itemforge:RequestData()
                end
            end)
        end
    end
end

local function getSelectedComboValue(combo)
    if not IsValid(combo) or not combo.choiceByText then return nil end
    local sel = combo.GetSelected and combo:GetSelected() or nil
    if not sel or sel == "" then return nil end
    return combo.choiceByText[sel]
end

-- Themed spawn popup: quantity + optional per-instance quality + notes (server adds to your inventory).
function PANEL:OpenSpawnDialog(def)
    if not def or not def.uniqueID then return end
    local scale = self.scale or ix.itemforge.Scale()
    local theme = self.theme or ix.itemforge.GetTheme()
    local qualities = self.data and self.data.qualities or ix.itemforge.qualities or {}
    local uid = tostring(def.uniqueID)

    local defQ = def.quality
    if (defQ == nil or defQ == "") and def.GetQuality and type(def.GetQuality) == "function" then
        local ok, r = pcall(function() return def:GetQuality() end)
        if ok and r ~= nil and r ~= "" then defQ = r end
    end
    local defQStr = defQ and tostring(defQ) or nil

    -- Taller frame for multiline notes editor.
    local fw, fh = 460 * scale, 560 * scale
    local frame = vgui.Create("DFrame")
    frame:SetSize(fw, fh)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame.Paint = function(s, w, h)
        draw.RoundedBox((theme.frameRadius or 12) * scale, 0, 0, w, h, theme.frameBg or Color(28, 30, 36, 250))
        draw.RoundedBoxEx((theme.frameRadius or 12) * scale, 0, 0, w, 40 * scale, theme.sidebarBg or Color(22, 24, 30), true, true, false, false)
        draw.SimpleText("Spawn to Inventory", theme.fontTitle or "ixSubTitleFont", 12 * scale, 20 * scale - 5, theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local y0 = 48 * scale
    local pad = 12 * scale
    local function styleEntry(ent)
        ent:SetFont(theme.fontSmall or "ixSmallFont")
        ent.Paint = function(s, w2, h2)
            draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w2, h2, theme.inputBg or Color(24, 26, 32))
            s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
        end
    end

    local sub = vgui.Create("DLabel", frame)
    sub:SetPos(pad, y0)
    sub:SetSize(fw - 2 * pad, 36 * scale)
    sub:SetFont(theme.fontSmall or "ixSmallFont")
    sub:SetTextColor(theme.listText or color_white)
    sub:SetWrap(true)
    sub:SetText((def.name or uid) .. "  •  " .. uid)

    local hintH = 64 * scale
    local hint = vgui.Create("DLabel", frame)
    hint:SetPos(pad, y0 + 38 * scale)
    hint:SetSize(fw - 2 * pad, hintH)
    hint:SetFont(theme.fontTiny or theme.fontSmall or "ixSmallFont")
    hint:SetTextColor(theme.listTextDim or Color(160, 164, 176))
    hint:SetWrap(true)
    hint:SetContentAlignment(4)
    local hintParts = { "Adds to your character inventory (up to free space)." }
    if defQStr then
        hintParts[#hintParts + 1] = "Default quality ID: " .. defQStr .. "."
    end
    hint:SetText(table.concat(hintParts, " "))

    local formTop = y0 + 38 * scale + hintH + 10 * scale

    local lblCount = vgui.Create("DLabel", frame)
    lblCount:SetPos(pad, formTop + 4 * scale)
    lblCount:SetSize(120 * scale, 28 * scale)
    lblCount:SetFont(theme.fontSmall or "ixSmallFont")
    lblCount:SetTextColor(theme.listText or color_white)
    lblCount:SetText("Quantity")

    local countEntry = vgui.Create("DTextEntry", frame)
    countEntry:SetPos(pad + 124 * scale, formTop)
    countEntry:SetSize(fw - pad * 2 - 124 * scale, 30 * scale)
    countEntry:SetValue("1")
    countEntry:SetPlaceholderText("1–100")
    styleEntry(countEntry)

    local lblQ = vgui.Create("DLabel", frame)
    lblQ:SetPos(pad, formTop + 46 * scale)
    lblQ:SetSize(120 * scale, 28 * scale)
    lblQ:SetFont(theme.fontSmall or "ixSmallFont")
    lblQ:SetTextColor(theme.listText or color_white)
    lblQ:SetText("Quality")

    local qCombo = vgui.Create("DComboBox", frame)
    qCombo:SetPos(pad + 124 * scale, formTop + 42 * scale)
    qCombo:SetSize(fw - pad * 2 - 124 * scale, 30 * scale)
    qCombo:SetFont(theme.fontSmall or "ixSmallFont")
    qCombo.choiceByText = {}
    qCombo.Paint = function(s, w2, h2)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w2, h2, theme.inputBg or Color(24, 26, 32))
    end
    qCombo:AddChoice("Use item default")
    qCombo.choiceByText["Use item default"] = nil
    for id, q in pairs(qualities) do
        local label = q and (q.name or tostring(id)) or tostring(id)
        qCombo:AddChoice(label)
        qCombo.choiceByText[label] = id
    end
    qCombo:ChooseOption("Use item default")

    local notesLabelY = formTop + 88 * scale
    local lblNotes = vgui.Create("DLabel", frame)
    lblNotes:SetPos(pad, notesLabelY)
    lblNotes:SetSize(120 * scale, 24 * scale)
    lblNotes:SetFont(theme.fontSmall or "ixSmallFont")
    lblNotes:SetTextColor(theme.listText or color_white)
    lblNotes:SetText("Notes")

    -- Match the forge editor's description-style multiline input.
    local notesMinH = 120 * scale
    local notesMaxH = 260 * scale
    local notesLineH = 22 * scale
    local notesWrap = vgui.Create("DScrollPanel", frame)
    notesWrap:SetPos(pad + 124 * scale, notesLabelY)
    notesWrap:SetSize(fw - pad * 2 - 124 * scale, notesMinH + 10 * scale)
    notesWrap.Paint = function(s, w2, h2)
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w2, h2, theme.inputBg or Color(24, 26, 32))
        draw.RoundedBox((theme.inputRadius or 6) * scale, 0, 0, w2, h2, Color((theme.inputBorder or Color(70, 74, 88)).r, (theme.inputBorder or Color(70, 74, 88)).g, (theme.inputBorder or Color(70, 74, 88)).b, 80))
    end
    local notesVBar = notesWrap:GetVBar()
    if IsValid(notesVBar) then
        notesVBar:SetWide(10 * scale)
        notesVBar.Paint = function(s, w2, h2)
            draw.RoundedBox(4, 2, 0, w2 - 4, h2, Color(32, 34, 42, 220))
        end
        if IsValid(notesVBar.btnGrip) then
            notesVBar.btnGrip.Paint = function(s, w2, h2)
                draw.RoundedBox(4, 2, 2, w2 - 4, h2 - 4, theme.inputFocus or Color(52, 100, 180, 200))
            end
        end
    end

    local notesEntry = notesWrap:Add("DTextEntry")
    notesEntry:Dock(TOP)
    notesEntry:SetMultiline(true)
    notesEntry:SetTall(notesMinH)
    notesEntry:SetFont(theme.fontSmall or "ixSmallFont")
    notesEntry:SetValue("")
    notesEntry:SetPlaceholderText("Optional per-instance notes...")
    if notesEntry.SetVerticalScrollbarEnabled then notesEntry:SetVerticalScrollbarEnabled(true) end
    if notesEntry.SetEnterAllowed then notesEntry:SetEnterAllowed(true) end
    notesEntry.Paint = function(s, w2, h2)
        s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
    end

    local function resizeNotesEntry()
        if not IsValid(notesEntry) or not IsValid(notesWrap) then return end
        local text = notesEntry:GetValue() or ""
        local lineCount = 1
        for _ in string.gmatch(text, "\n") do
            lineCount = lineCount + 1
        end
        local newInnerH = math.min(notesMaxH, math.max(notesMinH, lineCount * notesLineH + 8 * scale))
        notesEntry:SetTall(newInnerH)
        notesWrap:SetTall(math.min(newInnerH + 12 * scale, notesMaxH + 24 * scale))
    end
    notesEntry.OnValueChange = function()
        resizeNotesEntry()
    end
    timer.Simple(0, function()
        if IsValid(notesEntry) then
            resizeNotesEntry()
        end
    end)

    local btnRow = vgui.Create("DPanel", frame)
    btnRow:SetPos(pad, fh - 48 * scale)
    btnRow:SetSize(fw - 2 * pad, 36 * scale)
    btnRow.Paint = function() end

    local cancel = vgui.Create("DButton", btnRow)
    cancel:SetWide(100 * scale)
    cancel:Dock(LEFT)
    cancel:SetText("")
    cancel.Paint = function(s, w2, h2)
        local col = theme.inputBg or Color(40, 44, 52)
        if s:IsHovered() then col = theme.listRowHover or Color(58, 62, 74) end
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w2, h2, col)
        draw.SimpleText("Cancel", theme.fontSmall or "ixSmallFont", w2 / 2, h2 / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    cancel.DoClick = function() frame:Remove() end

    local ok = vgui.Create("DButton", btnRow)
    ok:Dock(FILL)
    ok:DockMargin(10, 0, 0, 0)
    ok:SetText("")
    ok.Paint = function(s, w2, h2)
        local col = theme.btnPrimary or Color(52, 120, 200)
        if s:IsHovered() then col = theme.btnPrimaryHover or Color(62, 140, 220) end
        draw.RoundedBox((theme.btnRadius or 8) * scale, 0, 0, w2, h2, col)
        draw.SimpleText("Spawn into Inventory", theme.fontSmall or "ixSmallFont", w2 / 2, h2 / 2, theme.btnText or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    ok.DoClick = function()
        local countStr = "1"
        if IsValid(countEntry) and countEntry.GetValue then
            local v = countEntry:GetValue() or ""
            countStr = tostring(isstring(v) and v:Trim() or v)
            if countStr == "" then countStr = "1" end
        end
        local count = tonumber(countStr) or 1
        count = math.floor(count)
        if count < 1 then count = 1 end
        if count > 100 then count = 100 end

        local qualityID = getSelectedComboValue(qCombo)
        qualityID = (qualityID ~= nil and tostring(qualityID) ~= "") and tostring(qualityID) or ""
        local notes = ""
        if IsValid(notesEntry) and notesEntry.GetValue then
            notes = tostring(notesEntry:GetValue() or "")
        end

        net.Start("ixItemForgeSpawnItem")
        net.WriteString(uid)
        net.WriteUInt(count, 16)
        net.WriteString(qualityID)
        net.WriteString(notes)
        net.SendToServer()

        frame:Remove()
    end
end

function PANEL:SetData(data)
    data = data or {}
    self.data = data
    self.templates = data.templates or ix.itemforge.templates or {}
    self.qualities = data.qualities or ix.itemforge.qualities or {}

    self.theme = ix.itemforge.GetTheme()

    ix.itemforge.CancelBatchedPopulate(self)
    self:BuildHeader()
    self.list:Clear()

    local scale = self.scale
    local theme = self.theme

    local items = {}
    for uid, def in pairs(ix.item and ix.item.list or {}) do
        if def and uid and not def.isBase and def.uniqueID then
            table.insert(items, def)
        end
    end

    local filter = (self.searchFilter and self.searchFilter:Trim() ~= "") and self.searchFilter:Trim():lower() or nil
    if filter then
        local filtered = {}
        for _, def in ipairs(items) do
            local name = tostring(def.name or ""):lower()
            local uidStr = tostring(def.uniqueID or ""):lower()
            local cat = tostring(def.category or ""):lower()
            if name:find(filter, 1, true) or uidStr:find(filter, 1, true) or cat:find(filter, 1, true) then
                table.insert(filtered, def)
            end
        end
        items = filtered
    end

    table.sort(items, function(a, b)
        local function getVal(it, key)
            if key == "uniqueID" then return it.uniqueID
            elseif key == "name" then return it.name
            elseif key == "base" then return it.base or ""
            elseif key == "category" then return it.category or ""
            elseif key == "model" then return PANEL:GetModelString(it)
            end
            return ""
        end
        local va = getVal(a, self.sortCol)
        local vb = getVal(b, self.sortCol)
        if self.sortAsc then
            return tostring(va) < tostring(vb)
        else
            return tostring(va) > tostring(vb)
        end
    end)

    local listW = self:GetLayoutWidth()
    local actionW = 186 * scale
    local dataW = math.max(1, listW - actionW)

    local colDefs = {
        { key = "uniqueID", w = 0.18 },
        { key = "name", w = 0.20 },
        { key = "base", w = 0.14 },
        { key = "category", w = 0.16 },
        { key = "model", w = 0.32 },
    }

    local function buildRow(def, i)
        local uid = tostring(def.uniqueID)
        local row = self.list:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(52 * scale)
        row:DockMargin(0, 0, 0, 2)
        row.def = def
        local bg = (i % 2 == 0) and (theme.listRowEven or Color(38, 41, 50)) or (theme.listRowOdd or Color(44, 48, 58))
        row.Paint = function(s, w, h)
            local bb = bg
            if s:IsHovered() then bb = theme.listRowHover or Color(58, 62, 74) end
            draw.RoundedBox(4, 0, 0, w, h, bb)
        end

        local leftPart = row:Add("DPanel")
        leftPart:Dock(LEFT)
        leftPart:SetWide(dataW)
        leftPart:SetTall(52 * scale)
        leftPart.Paint = function() end
        leftPart.cols = {}
        local x = 0

        for colIdx, col in ipairs(colDefs) do
            local cw = (colIdx == #colDefs) and (dataW - x) or math.floor(dataW * col.w)
            local val = ""
            if col.key == "uniqueID" then val = uid
            elseif col.key == "name" then val = def.name or "-"
            elseif col.key == "base" then val = def.base or "-"
            elseif col.key == "category" then val = def.category or "-"
            elseif col.key == "model" then val = PANEL:GetModelString(def)
            end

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
            lbl:SetText(tostring(val ~= "" and val or "-"))
            lbl:SetFont(theme.fontSmall or "ixSmallFont")
            lbl:SetTextColor(theme.listText or color_white)
            lbl:DockMargin(6, 4, 0, 4)
            lbl:SetContentAlignment(4)
            x = x + cw
        end

        local actionWrap = row:Add("DPanel")
        actionWrap:Dock(RIGHT)
        actionWrap:SetWide(actionW)
        actionWrap:SetTall(52 * scale)
        actionWrap.Paint = function() end

        local btnH = 24 * scale
        local btnWSingle = 92 * scale
        local btnWDual = 74 * scale

        -- Spawn button (always visible)
        local spawnBtn = actionWrap:Add("DButton")
        spawnBtn:SetText("")
        spawnBtn:SetSize(btnWSingle, btnH)
        spawnBtn:Dock(RIGHT)
        spawnBtn:DockMargin(0, 0, 8 * scale, 0)
        spawnBtn.Paint = function(s, w, h)
            local colA = theme.btnPrimary or Color(52, 120, 200)
            local colB = theme.btnPrimaryHover or Color(62, 140, 220)
            draw.RoundedBox(6, 0, 0, w, h, s:IsHovered() and colB or colA)
            draw.SimpleText("Spawn", theme.fontSmall or "ixSmallFont", w / 2, h / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        spawnBtn.DoClick = function()
            self:OpenSpawnDialog(def)
        end

        -- Copy: schema items and forge/custom items (clone full template when available).
        spawnBtn:SetWide(btnWDual)
        local copyBtn = actionWrap:Add("DButton")
        copyBtn:SetText("")
        copyBtn:SetSize(btnWDual, btnH)
        copyBtn:Dock(RIGHT)
        copyBtn:DockMargin(0, 0, 4 * scale, 0)
        copyBtn.Paint = function(s, w, h)
            local colA = theme.btnPrimary or Color(52, 120, 200)
            local colB = theme.btnPrimaryHover or Color(62, 140, 220)
            draw.RoundedBox(6, 0, 0, w, h, s:IsHovered() and colB or colA)
            draw.SimpleText("Copy", theme.fontSmall or "ixSmallFont", w / 2, h / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        copyBtn.DoClick = function()
            self:OpenCopyDialog(def)
        end

        -- Keep a stable row height; per-row delayed height mutation caused visual jitter.
    end

    local function finishPopulate()
        if not IsValid(self) then return end
        self:InvalidateLayout(true)
        self.list:InvalidateLayout(true)
        local canvas = self.list.GetCanvas and self.list:GetCanvas() or self.list.Canvas
        if IsValid(canvas) then canvas:InvalidateLayout(true) end
    end

    ix.itemforge.RunBatchedPopulate(self, items, buildRow, finishPopulate, 100)

    -- If width was still a placeholder, one more pass after layout.
    if listW <= 8 then
        timer.Simple(0.05, function()
            if not IsValid(self) or not self.data then return end
            self:SetData(self.data)
        end)
    end
end

vgui.Register("ixItemForgeTabItemBrowser", PANEL, "DPanel")

