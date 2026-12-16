-- (Forge rich tooltip panel removed: use framework description row with stripped text to avoid layout/fps issues.)
-- Bodygroup overlay removed: use static baked icons only (exRender + CacheIconForTemplate) so icons behave like normal ones (no spin, no stuck overlay).

-- tooltip: ensure forge items always return number/nil from GetWeight (entity tooltip uses definition table)
-- Per-unit weight * stack count when the definition is forge-stackable.
local function forgeGetWeight(self)
    local w = self.GetData and self:GetData("weight", nil) or self.weight
    local uw = (w ~= nil and w ~= "") and tonumber(w) or nil
    if uw == nil then return nil end
    local def = self.uniqueID and ix.item and ix.item.list and ix.item.list[self.uniqueID]
    if ix.itemforge and ix.itemforge.ItemDefIsStackable and ix.itemforge.GetItemStackCount then
        if def and ix.itemforge.ItemDefIsStackable(def) then
            local n = ix.itemforge.GetItemStackCount(self)
            if not n or n < 1 then n = 1 end
            return uw * n
        end
    end
    return uw
end

-- Strip all forge markup to plain text for the default tooltip row (no custom panel = no layout/fps issues).
local function stripForgeDescription(str)
    if not str or str == "" then return "" end
    return str
        :gsub("{/color}", ""):gsub("{color%s+%d+%s+%d+%s+%d+%s*}", "")
        :gsub("{/b}", ""):gsub("{b%s*}", "")
        :gsub("{/hl}", ""):gsub("{hl%s+%d+%s+%d+%s+%d+%s*}", "")
        :gsub("{/sup}", ""):gsub("{sup%s*}", "")
        :gsub("{/sub}", ""):gsub("{sub%s*}", "")
        :gsub("{/s}", ""):gsub("{s%s*}", "")
        :gsub("{/gradient}", ""):gsub("{gradient%s+[^}]+}", "")
        :gsub("{/font}", ""):gsub("{font%s+[^}]+}", "")
        :gsub("[ \t]+\n", "\n")
        :gsub("\n[ \t]+", "\n")
        :Trim()
end

function PLUGIN:PopulateItemTooltip(tooltip, item)
    if not item then return end
    local uid = item.uniqueID or (item.forgeTemplate and item.forgeTemplate.uniqueID)
    local template = (uid and ix.itemforge.templates and ix.itemforge.templates[uid]) or item.forgeTemplate
    -- Forge item: ensure definition/tooltip has model, weight, quality from template when missing (fixes floor/inventory display)
    if template then
        item.isForgeItem = true
        if not item.GetWeight then item.GetWeight = forgeGetWeight end
        if not item.weight and template.weight ~= nil then item.weight = tonumber(template.weight) or nil end
        if not item.model and template.model then item.model = template.model end
        if not item.GetModel and template.model then item.GetModel = function() return item.model or template.model end end
        -- Do not copy template.quality onto the instance when data already defines an override.
        local dataQ = item.GetData and item:GetData("quality", nil) or nil
        if (dataQ == nil or dataQ == "") and item.data then
            dataQ = item.data.quality
        end
        local hasInstQ = dataQ ~= nil and dataQ ~= ""
        if not hasInstQ and rawget(item, "quality") == nil and template.quality then
            item.quality = template.quality
        end
        if not item.GetQuality then item.GetQuality = function(ix)
            local q = ix.GetData and ix:GetData("quality", nil) or (ix.data and ix.data.quality)
            if q ~= nil and q ~= "" then return tostring(q) end
            local rq = rawget(ix, "quality")
            if rq ~= nil and rq ~= "" then return tostring(rq) end
            return template and template.quality or nil
        end end
    elseif item.isForgeItem then
        item.GetWeight = forgeGetWeight
    end
    local customDesc = (ix.itemforge.ResolveCustomDescription and ix.itemforge.ResolveCustomDescription(item)) or nil
    if (customDesc == nil or customDesc == "") and item.GetData and type(item.GetData) == "function" then
        customDesc = item:GetData("customDescription", nil)
    end
    if (customDesc == nil or customDesc == "") and item.data then
        customDesc = item.data.customDescription
    end
    local forgeDescText = nil
    if isstring(customDesc) and customDesc ~= "" then
        forgeDescText = stripForgeDescription(customDesc)
    elseif template and template.description and template.description ~= "" then
        -- Only fall back to template flavor when there is no instance override.
        forgeDescText = stripForgeDescription(template.description)
    end
    if forgeDescText and forgeDescText ~= "" then
        local defaultDesc = tooltip:GetRow("description")
        if IsValid(defaultDesc) then
            defaultDesc:SetText("")
            defaultDesc:SetVisible(false)
            defaultDesc:SetTall(0)
        end
    end
    -- Must read data.quality first: schema items spawned from the browser only set instance data, not ITEM.quality / GetQuality.
    local qid = (ix.itemforge.ResolveInstanceQualityId and ix.itemforge.ResolveInstanceQualityId(item))
        or (item.GetQuality and item:GetQuality()) or item.quality or (template and template.quality) or nil
    local hasQualityRow = false
    if qid and qid ~= "" then
        local q = ix.itemforge.GetQuality(qid)
        if q then
            local row = tooltip:AddRowAfter("name", "quality")
            if row then
                hasQualityRow = true
                row:SetText(q.name or qid)
                if q.tooltipColor and (q.tooltipColor.r or q.tooltipColor[1]) then
                    local c = q.tooltipColor
                    local r = c.r or c[1] or 255
                    local g = c.g or c[2] or 255
                    local b = c.b or c[3] or 255
                    local a = c.a or c[4] or 255
                    row:SetTextColor(Color(r, g, b, a))
                end
                if q.backgroundColor and (q.backgroundColor.r or q.backgroundColor[1]) then
                    local c = q.backgroundColor
                    local r = c.r or c[1] or 60
                    local g = c.g or c[2] or 60
                    local b = c.b or c[3] or 80
                    local a = c.a or c[4] or 255
                    row:SetBackgroundColor(Color(r, g, b, a))
                end
                row:SizeToContents()
            end
        end
    end

    -- Add forge description after quality so ordering is always:
    -- name -> quality -> description -> other rows.
    if forgeDescText and forgeDescText ~= "" then
        local descRow = tooltip:GetRow("forgeDescription")
        if not IsValid(descRow) then
            descRow = tooltip:AddRowAfter(hasQualityRow and "quality" or "name", "forgeDescription")
        end
        if IsValid(descRow) then
            local anchor = tooltip:GetRow(hasQualityRow and "quality" or "name")
            if IsValid(anchor) and descRow.SetZPos then
                descRow:SetZPos(anchor:GetZPos() + 1)
            end
            descRow:SetText(forgeDescText)
            descRow:SetVisible(true)
            if descRow.SetMaxWidth then descRow:SetMaxWidth(ScrW() * 0.38) end
            if descRow.SizeToContents then descRow:SizeToContents() end
        end
    end

    -- Per-instance notes row (spawn popup "Notes"), always placed under description.
    local notes = nil
    if item.GetData and type(item.GetData) == "function" then
        notes = item:GetData("notes", nil)
    end
    if (notes == nil or notes == "") and item.data then
        notes = item.data.notes
    end
    notes = isstring(notes) and notes:Trim() or tostring(notes or ""):Trim()

    local notesRow = tooltip:GetRow("forgeInstanceNotes")
    if notes ~= "" then
        if not IsValid(notesRow) then
            local anchorKey = "name"
            if IsValid(tooltip:GetRow("forgeDescription")) then
                anchorKey = "forgeDescription"
            elseif IsValid(tooltip:GetRow("description")) then
                anchorKey = "description"
            elseif hasQualityRow and IsValid(tooltip:GetRow("quality")) then
                anchorKey = "quality"
            end
            notesRow = tooltip:AddRowAfter(anchorKey, "forgeInstanceNotes")
        end

        if IsValid(notesRow) then
            notesRow:SetText(notes)
            notesRow:SetVisible(true)
            if notesRow.SetMaxWidth then
                notesRow:SetMaxWidth(ScrW() * 0.38)
            end
            if notesRow.SizeToContents then
                notesRow:SizeToContents()
            end
        end
    elseif IsValid(notesRow) then
        notesRow:SetText("")
        notesRow:SetVisible(false)
        notesRow:SetTall(0)
    end

    -- Important: we mutate/add rows after ix.hud.PopulateItemTooltip has already sized the
    -- tooltip container once. Resize again or the panel scissor rect clips long descriptions.
    if tooltip.SizeToContents then
        tooltip:SizeToContents()
    end
end

-- Stack counts in open storage: Helix ixInventoryData only updates ix.gui["inv"..item.invID]; item.invID is often stale,
-- so we override receivers (last registration wins), heal invID, and rebind icons to ix.item.instances[id].
if CLIENT then
    ix.itemforge._pendingInventorySyncs = ix.itemforge._pendingInventorySyncs or {}
    ix.itemforge._deferredSlots = ix.itemforge._deferredSlots or {}

    -- Register a streamed forge template into ix.item.list when Helix would otherwise log "unknown item".
    function ix.itemforge.TryEnsureForgeItemDef(uniqueID)
        if not uniqueID or uniqueID == "" then return false end

        local existing = ix.item and ix.item.list and ix.item.list[uniqueID]
        if existing and existing._ixForgeStub != true then return true end
        if not (ix.itemforge.EnsureTemplateRegisteredClient or ix.itemforge.RegisterTemplateClient) then
            return false
        end

        local raw = tostring(uniqueID)
        local norm = string.gsub(raw, "%s+", "_")
        local keys = { norm }
        if raw ~= norm then keys[#keys + 1] = raw end

        local function tryRegister(t)
            if not istable(t) then return false end
            if not t.uniqueID or t.uniqueID == "" then t.uniqueID = norm end

            local knownHash = ix.itemforge._clientTemplateHash and ix.itemforge._clientTemplateHash[t.uniqueID]

            if ix.itemforge.EnsureTemplateRegisteredClient then
                ix.itemforge.EnsureTemplateRegisteredClient(t, knownHash and {knownHash = knownHash} or nil)
            else
                ix.itemforge.RegisterTemplateClient(t)
            end

            local def = ix.item and ix.item.list and ix.item.list[t.uniqueID]
            return def ~= nil and def._ixForgeStub != true
        end

        local function tryDisk(k)
            if not ix.itemforge.CacheLoadEntry then return false end

            local data = ix.itemforge.CacheLoadEntry("templates", k)
                or ix.itemforge.CacheLoadEntry("backup", k)

            if not istable(data) then return false end

            ix.itemforge.templates = ix.itemforge.templates or {}
            ix.itemforge.templates[k] = data
            return tryRegister(data)
        end

        for _, k in ipairs(keys) do
            local t = ix.itemforge.templates and ix.itemforge.templates[k]
            if not t and ix.itemforge.backup then t = ix.itemforge.backup[k] end
            if not t and ix.itemforge._pendingForgeData and ix.itemforge._pendingForgeData.templates then
                t = ix.itemforge._pendingForgeData.templates[k]
            end
            if tryRegister(t) then return true end
            if tryDisk(k) then return true end
        end

        for _, pool in ipairs({
            ix.itemforge.templates,
            ix.itemforge.backup,
            ix.itemforge._pendingForgeData and ix.itemforge._pendingForgeData.templates,
        }) do
            if pool then
                for _, t in pairs(pool) do
                    if t and t.uniqueID then
                        local tu = string.gsub(tostring(t.uniqueID), "%s+", "_")
                        if tu == norm or tostring(t.uniqueID) == raw then
                            if tryRegister(t) then return true end
                        end
                    end
                end
            end
        end

        return false
    end

    --- Last-resort placeholder so Helix ix.item.New does not ErrorNoHalt during load (real def arrives in priority_batch).
    function ix.itemforge.EnsureForgeItemStub(uniqueID)
        if not uniqueID or uniqueID == "" or not ix.item or not ix.item.list then return false end
        if ix.item.list[uniqueID] then return true end
        if ix.itemforge.TryEnsureForgeItemDef(uniqueID) then return true end

        local norm = string.gsub(tostring(uniqueID), "%s+", "_")
        ix.item.list[uniqueID] = {
            uniqueID = uniqueID,
            name = uniqueID,
            description = "",
            model = "models/props_junk/popcan01a.mdl",
            base = "base_forge_item",
            width = 1,
            height = 1,
            isForgeItem = true,
            _ixForgeStub = true,
            GetName = function() return uniqueID end,
            GetID = function(self) return self.id end,
            GetDescription = function(self) return self.description or uniqueID end,
            GetModel = function(self) return self.model or "models/props_junk/popcan01a.mdl" end,
            GetSkin = function() return 0 end,
            GetBodygroups = function() return nil end,
            GetWidth = function() return 1 end,
            GetHeight = function() return 1 end,
            GetWeight = function() return nil end,
            GetQuality = function() return nil end,
        }
        if norm ~= uniqueID and not ix.item.list[norm] then
            ix.item.list[norm] = ix.item.list[uniqueID]
        end
        return true
    end

    function ix.itemforge.ClientRequestInventoryResync()
        local lp = LocalPlayer()
        if not IsValid(lp) or not lp.GetCharacter or not lp:GetCharacter() then return end
        local now = CurTime()
        if now < (ix.itemforge._nextResyncRequest or 0) then
            -- Don't drop a needed resync during the cooldown (e.g. drop then quick pickup).
            if not ix.itemforge._resyncQueued then
                ix.itemforge._resyncQueued = true
                local wait = math.max(0.05, ix.itemforge._nextResyncRequest - now)
                timer.Create("ixItemForgeResyncQueued", wait, 1, function()
                    ix.itemforge._resyncQueued = false
                    ix.itemforge._nextResyncRequest = 0
                    ix.itemforge.ClientRequestInventoryResync()
                end)
            end
            return
        end
        ix.itemforge._nextResyncRequest = now + 2
        net.Start("ixItemForgeRequestInventoryResync")
        net.SendToServer()
    end

    function ix.itemforge.HasDeferredInventorySlots()
        local d = ix.itemforge._deferredSlots
        if not d then return false end
        for _, list in pairs(d) do
            if list and #list > 0 then return true end
        end
        return false
    end

    --- Place items that failed during an early ixInventorySync (no template on client yet).
    function ix.itemforge.RepairDeferredInventorySlots()
        local deferred = ix.itemforge._deferredSlots
        if not deferred or not ix.item or not ix.item.inventories then return false end

        local anyLeft = false
        local repaired = false

        for invId, list in pairs(deferred) do
            local inv = ix.item.inventories[invId]
            if not inv or not inv.slots or not list or #list == 0 then
                deferred[invId] = nil
                continue
            end

            local still = {}

            for _, slot in ipairs(list) do
                local x, y = slot[1], slot[2]
                local uniqueID, itemID, data = slot[3], slot[4], slot[5]
                local invW, invH = inv:GetSize()

                if x < 1 or y < 1 or x > invW or y > invH then
                    continue
                end

                inv.slots[x] = inv.slots[x] or {}

                if inv.slots[x][y] then
                    continue
                end

                if ix.itemforge.TryEnsureForgeItemDef(uniqueID) then
                    local item = ix.item.New(uniqueID, itemID)
                    if item then
                        item.data = istable(data) and data or {}
                        item.invID = invId
                        item.gridX = x
                        item.gridY = y

                        if item.ApplyGridOrientation then
                            item:ApplyGridOrientation()
                        end

                        local footprintW = item.width or 1
                        local footprintH = item.height or 1

                        if x >= 1 and y >= 1 and x <= invW and y <= invH then
                            for offsetX = 0, footprintW - 1 do
                                for offsetY = 0, footprintH - 1 do
                                    local slotX = x + offsetX
                                    local slotY = y + offsetY

                                    if slotX > invW or slotY > invH then
                                        continue
                                    end

                                    inv.slots[slotX] = inv.slots[slotX] or {}
                                    inv.slots[slotX][slotY] = item
                                end
                            end
                        end

                        repaired = true
                        continue
                    end
                end

                still[#still + 1] = slot
            end

            if #still > 0 then
                deferred[invId] = still
                anyLeft = true
            else
                deferred[invId] = nil
            end
        end

        if repaired then
            ix.itemforge.RebindClientInventoryPanels()
        end

        if anyLeft then
            ix.itemforge.ClientRequestInventoryResync()
        end

        return anyLeft
    end

    -- Helix ix.item.New / ix.item.Get fail when ix.item.list[uniqueID] is missing. Forge defs arrive chunked after
    -- CharacterLoaded inventory sync; normalize UID (spaces -> _) and register from streamed templates.
    do
        if not ix.itemforge._ItemNewBeforeForge then
            ix.itemforge._ItemNewBeforeForge = ix.item.New
        end
        local origNew = ix.itemforge._ItemNewBeforeForge

        function ix.item.New(uniqueID, id)
            if uniqueID and uniqueID ~= "" then
                ix.itemforge.TryEnsureForgeItemDef(uniqueID)
                if not (ix.item.list and ix.item.list[uniqueID]) then
                    ix.itemforge.EnsureForgeItemStub(uniqueID)
                end
            end

            -- Helix returns instances[id] when its uniqueID string matches and otherwise
            -- replaces it. A pickup can still keep the wrong definition if that string was
            -- copied onto the instance while __index still points at another item (M4A1
            -- tooltip, Morgenstern equip). Drop it so origNew builds the net uniqueID.
            local existing = id and ix.item.instances[id]
            local stock = uniqueID and ix.item.list and ix.item.list[uniqueID]

            if existing and uniqueID and uniqueID ~= "" then
                local meta = getmetatable(existing)
                local stockMismatch = stock and (not meta or meta.__index ~= stock)

                if existing.uniqueID ~= uniqueID or stockMismatch then
                    ix.item.instances[id] = nil
                end
            end

            local item = origNew(uniqueID, id)

            if item then
                ix.itemforge.RebindForgeItemInstance(item, uniqueID)
            end

            return item
        end
    end

    if ix.item and ix.item.Get then
        if not ix.itemforge._ItemGetBeforeForge then
            ix.itemforge._ItemGetBeforeForge = ix.item.Get
        end
        local origGet = ix.itemforge._ItemGetBeforeForge

        function ix.item.Get(uniqueID)
            if uniqueID and uniqueID ~= "" then
                ix.itemforge.TryEnsureForgeItemDef(uniqueID)
            end
            return origGet(uniqueID)
        end
    end

    function ix.itemforge.NormalizeForgeUniqueID(uniqueID)
        return string.gsub(tostring(uniqueID or ""), "%s+", "_")
    end

    function ix.itemforge.EnsureItemDescriptionMethod(item)
        if not item then return end

        if not isfunction(item.GetDescription) then
            item.GetDescription = function(self)
                return tostring(self.description or self.name or self.uniqueID or "")
            end
        end
    end

    function ix.itemforge.SyncClientInstanceForgeFunctions(item, template)
        if not item or not template or not template.functions then return end

        item.functions = item.functions or {}

        for key, fn in pairs(item.functions) do
            if istable(fn) and (fn._isForgeFunction or fn._isForgeHardcoded) and not template.functions[key] then
                item.functions[key] = nil
            end
        end

        for key, fn in pairs(template.functions) do
            if istable(fn) and (fn._isForgeFunction or fn._isForgeHardcoded) then
                item.functions[key] = fn
            elseif not item.functions[key] then
                item.functions[key] = fn
            end
        end
    end

    function ix.itemforge.RebindForgeItemInstance(item, authoritativeUID)
        if not item then
            return item
        end

        if authoritativeUID and authoritativeUID ~= "" then
            item.uniqueID = authoritativeUID
        end

        if not item.id or not item.uniqueID or not ix.item or not ix.item.list then
            return item
        end

        local uid = ix.itemforge.NormalizeForgeUniqueID(item.uniqueID)
        local stockItem = ix.item.list[uid] or ix.item.list[item.uniqueID]

        if not stockItem then
            ix.itemforge.EnsureItemDescriptionMethod(item)

            return item
        end

        local meta = getmetatable(item)

        if not meta or meta.__index ~= stockItem then
            -- Re-point metatable only. Never replace the instance table: icons, bag UI, and
            -- slot references keep the same object (see sh_stack PaintOver "instances[id] in place").
            setmetatable(item, {
                __index = stockItem,
                __eq = stockItem.__eq,
                __tostring = stockItem.__tostring,
            })
        end

        item.uniqueID = item.uniqueID or uid
        item.isForgeItem = item.isForgeItem ~= false and stockItem.isForgeItem == true or item.isForgeItem

        local template = ix.itemforge.templates and (ix.itemforge.templates[uid] or ix.itemforge.templates[item.uniqueID])
        if template then
            item.forgeTemplate = template
            ix.itemforge.SyncClientInstanceForgeFunctions(item, template)
        end

        ix.item.instances[item.id] = item
        ix.itemforge.EnsureItemDescriptionMethod(item)

        return item
    end

    function ix.itemforge.BindItemTooltip(icon, itemID)
        if not IsValid(icon) or not itemID then return end

        icon:SetHelixTooltip(function(tooltip)
            local inst = ix.item.instances[itemID]

            if not inst then return end

            inst = ix.itemforge.RebindForgeItemInstance(inst)
            ix.itemforge.EnsureItemDescriptionMethod(inst)
            ix.hud.PopulateItemTooltip(tooltip, inst)
        end)
    end

    function ix.itemforge.SyncInventoryIcon(icon, item, itemID)
        if not IsValid(icon) or not item then return false end

        itemID = itemID or (item.GetID and item:GetID())
        item = ix.itemforge.RebindForgeItemInstance(item)

        local itemW = math.max(tonumber(item.width) or 1, 1)
        local itemH = math.max(tonumber(item.height) or 1, 1)

        -- A size mismatch used to return false, and the callers deleted the icon.
        -- The server still had the item, so it only came back on relog. Resize instead.
        if (icon.gridW or 1) ~= itemW or (icon.gridH or 1) ~= itemH then
            local parent = icon:GetParent()
            local iconSize = (IsValid(parent) and parent.iconSize) or 64

            icon.gridW = itemW
            icon.gridH = itemH
            icon:SetSize(itemW * iconSize, itemH * iconSize)
        end

        if icon.SetItemTable then
            icon:SetItemTable(item)
        end

        local def = item.uniqueID and ix.item.list and ix.item.list[item.uniqueID]
        -- ResolveInstanceExRender already honors instance true/false, else definition.
        local wantsEx = ix.itemforge.ResolveInstanceExRender and ix.itemforge.ResolveInstanceExRender(item)
        local useInstanceIcon = wantsEx and ix.itemforge.InstanceNeedsCustomIcon
            and ix.itemforge.InstanceNeedsCustomIcon(item)

        if wantsEx then
            if def and ix.itemforge.ItemDefNeedsLiveIkon and ix.itemforge.ItemDefNeedsLiveIkon(def) then
                def.exRender = true
            end
            -- Never leave ExtraPaint nil — Haven ItemIconPaint always calls it.
            if IsValid(icon.Icon) then
                icon.Icon:SetVisible(false)
            end
            local uid = item.uniqueID
            local w = math.max(1, tonumber(item.width) or 1)
            local h = math.max(1, tonumber(item.height) or 1)
            local instCacheId = useInstanceIcon and ix.itemforge.GetInstanceIconCacheID
                and ix.itemforge.GetInstanceIconCacheID(item) or nil

            if useInstanceIcon and ix.itemforge.GetOrBakeInstanceIcon then
                ix.itemforge.GetOrBakeInstanceIcon(item, false)
            end

            icon.ExtraPaint = function(this, panelX, panelY)
                if IsValid(this.Icon) then
                    this.Icon:SetVisible(false)
                end
                if not ikon then return end

                local exIcon = false
                if useInstanceIcon and ix.itemforge.GetOrBakeInstanceIcon then
                    exIcon = ix.itemforge.GetOrBakeInstanceIcon(item, false)
                end
                if not exIcon and not useInstanceIcon then
                    exIcon = ikon:GetIcon(uid)
                end

                if exIcon then
                    local rotated = ix.item.IconShouldDrawRotated and ix.item.IconShouldDrawRotated(this, item)

                    if rotated == nil and item.GetData then
                        rotated = item:GetData("rotated", false) and true or false
                    end

                    surface.SetMaterial(exIcon)
                    surface.SetDrawColor(255, 255, 255, 255)

                    if rotated then
                        surface.DrawTexturedRectRotated(panelX * 0.5, panelY * 0.5, panelY, panelX, 90)
                    else
                        surface.DrawTexturedRect(0, 0, panelX, panelY)
                    end
                else
                    local mdl = (isfunction(item.GetModel) and item:GetModel()) or item.model
                    local cam = (item.GetData and item:GetData("iconCam", nil)) or item.iconCam
                    local paintId = instCacheId or uid
                    ikon:renderIcon(paintId, w, h, mdl, cam)
                end
            end
        else
            if rawget(item, "exRender") ~= nil or item._ixForgeForcedExRender then
                item.exRender = nil
                item._ixForgeForcedExRender = nil
            end
            -- Empty function, NOT nil (nil shadows class method and crashes Paint).
            icon.ExtraPaint = function() end
            if IsValid(icon.Icon) then
                icon.Icon:SetPaintedManually(false)
                icon.Icon:SetVisible(true)
            end
        end

        local model = ix.haven and ix.haven.GetInventoryItemModel and ix.haven.GetInventoryItemModel(item)
            or (isfunction(item.GetModel) and item:GetModel())
            or item.model
            or "models/props_junk/popcan01a.mdl"
        local skin = isfunction(item.GetSkin) and item:GetSkin() or item.skin or 0
        local bodygroups = isfunction(item.GetBodygroups) and item:GetBodygroups() or item.bodygroups

        if icon.SetModel then
            icon:SetModel(model, skin, bodygroups)
        end

        -- Sync replaces ExtraPaint. Re-wrap so plain SpawnIcons still rotate.
        if ix.item.SetupRotatedIcon then
            ix.item.SetupRotatedIcon(icon, item)
        end

        ix.itemforge.BindItemTooltip(icon, itemID)

        return true
    end

    function ix.itemforge.ResyncClientInstancesForTemplate(uid)
        uid = ix.itemforge.NormalizeForgeUniqueID(uid)

        if uid == "" or not ix.item or not ix.item.instances then
            return
        end

        for _, item in pairs(ix.item.instances) do
            if (item and item.uniqueID and ix.itemforge.NormalizeForgeUniqueID(item.uniqueID) == uid) then
                ix.itemforge.RebindForgeItemInstance(item)
                ix.itemforge.RefreshItemIconEverywhere(item.id)
            end
        end
    end

    function ix.itemforge.HealClientItemInvID(item)
        if not item or not item.id then return end
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        local char = lp.GetCharacter and lp:GetCharacter()
        if char and char.GetInventory then
            local inv = char:GetInventory()
            if inv and inv.GetItemByID and inv:GetItemByID(item.id) then
                item.invID = inv:GetID()
                return
            end
        end
        if IsValid(ix.gui.openedStorage) and IsValid(ix.gui.openedStorage.storageInventory) then
            local st = ix.gui.openedStorage.storageInventory
            local inv = st.invID and ix.item.inventories and ix.item.inventories[st.invID]
            if inv and inv.GetItemByID and inv:GetItemByID(item.id) then
                item.invID = st.invID
            end
        end
    end

    local function refreshItemIconInPanel(panel, itemId)
        if not IsValid(panel) or not panel.panels then return end
        local icon = panel.panels[itemId]
        if not IsValid(icon) then return end
        local inst = ix.item.instances[itemId]
        if not inst then return end
        inst = ix.itemforge.RebindForgeItemInstance(inst)
        ix.itemforge.SyncInventoryIcon(icon, inst, itemId)
    end

    function ix.itemforge.RefreshItemIconEverywhere(itemId)
        if not itemId then return end
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        local char = lp.GetCharacter and lp:GetCharacter()
        local mainInv = char and char.GetInventory and char:GetInventory()
        local mainInvId = mainInv and mainInv.GetID and mainInv:GetID()

        refreshItemIconInPanel(ix.gui.inv1, itemId)
        if mainInvId then
            refreshItemIconInPanel(ix.gui["inv" .. mainInvId], itemId)
        end
        if IsValid(ix.gui.openedStorage) and IsValid(ix.gui.openedStorage.storageInventory) then
            refreshItemIconInPanel(ix.gui.openedStorage.storageInventory, itemId)
            local sid = ix.gui.openedStorage.storageInventory.invID
            if sid then
                refreshItemIconInPanel(ix.gui["inv" .. sid], itemId)
            end
        end
    end

    function ix.itemforge.RefreshAllIconsInPanel(panel)
        if not IsValid(panel) or not panel.panels then return end
        for itemId, icon in pairs(panel.panels) do
            if IsValid(icon) and icon.SetItemTable and ix.item.instances[itemId] then
                icon:SetItemTable(ix.item.instances[itemId])
            end
        end
    end

    function ix.itemforge.RebindClientInventoryPanels(syncedInvId)
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        local char = lp.GetCharacter and lp:GetCharacter()
        if not char or not char.GetInventory then return end

        local mainInv = char:GetInventory()
        local mainInvId = mainInv and mainInv.GetID and mainInv:GetID()

		-- Only rebuild the inventory that actually synced. Always use the object
		-- ixInventorySet writes to. character:GetInventory() can still be the pre-sync copy,
		-- which is how a grid ends up blocking drops while only one icon (the bag) is drawn.
		local live = syncedInvId and ix.item.inventories and ix.item.inventories[syncedInvId]

		if (syncedInvId and mainInv and syncedInvId == mainInvId and IsValid(ix.gui.inv1) and live and ix.gui.inv1.SetInventory) then
			ix.gui.inv1:SetInventory(live)
		elseif (not syncedInvId and mainInv and IsValid(ix.gui.inv1) and ix.gui.inv1.SetInventory) then
			ix.gui.inv1:SetInventory(mainInv)
		end

        if syncedInvId then
            local panelKey = syncedInvId
            if mainInvId and syncedInvId == mainInvId then
                panelKey = 1
            end

            local panel = ix.gui["inv" .. panelKey]
			if IsValid(panel) and panel.SetInventory then
				local liveInv = ix.item.inventories and ix.item.inventories[syncedInvId]

				if liveInv then
					panel:SetInventory(liveInv)
				end
			end

			if ix.haven and ix.haven.ForceInventoryIcons then
				local iconPanel = ix.gui["inv" .. panelKey]

				if panelKey == 1 and IsValid(ix.gui.inv1) then
					iconPanel = ix.gui.inv1
				end

				if IsValid(iconPanel) then
					ix.haven.ForceInventoryIcons(iconPanel)
				end
			end

			ix.itemforge.RefreshAllIconsInPanel(ix.gui["inv" .. panelKey])
        end

        if IsValid(ix.gui.openedStorage) and IsValid(ix.gui.openedStorage.storageInventory) then
            local st = ix.gui.openedStorage.storageInventory
            if st.SetInventory and st.invID and ix.item.inventories and ix.item.inventories[st.invID] then
                if not syncedInvId or st.invID == syncedInvId then
                    st:SetInventory(ix.item.inventories[st.invID])
                    ix.itemforge.RefreshAllIconsInPanel(st)
                end
            end
        end
    end

    local function afterInventorySyncRefreshPanels(syncedInvId)
        ix.itemforge.RebindClientInventoryPanels(syncedInvId)
    end

    function ix.itemforge.ApplyClientInventorySync(slots, id, w, h, owner, vars)
        ix.itemforge._deferredSlots[id] = nil

        local character = owner and ix.char.loaded[owner]
        local inventory = ix.inventory.Create(w, h, id)
        inventory.slots = {}
        inventory.vars = vars

        local x, y

        for _, v in ipairs(slots) do
            x, y = v[1], v[2]

            if x < 1 or y < 1 or x > w or y > h then
                continue
            end

            inventory.slots[x] = inventory.slots[x] or {}

            local item = ix.item.New(v[3], v[4])
            if not item then
                ix.itemforge._deferredSlots[id] = ix.itemforge._deferredSlots[id] or {}
                ix.itemforge._deferredSlots[id][#ix.itemforge._deferredSlots[id] + 1] = v
                continue
            end

            item.data = {}
            if v[5] then
                item.data = v[5]
            end

            item.invID = id
            item.gridX = x
            item.gridY = y
            item = ix.itemforge.RebindForgeItemInstance(item)
            item.gridX = x
            item.gridY = y
            item.invID = id

            if item.ApplyGridOrientation then
                item:ApplyGridOrientation()
            end

            local footprintW = item.width or 1
            local footprintH = item.height or 1

            local invW, invH = inventory:GetSize()

            if x >= 1 and y >= 1 and x <= invW and y <= invH then
                for offsetX = 0, footprintW - 1 do
                    for offsetY = 0, footprintH - 1 do
                        local slotX = x + offsetX
                        local slotY = y + offsetY

                        if slotX > invW or slotY > invH then
                            continue
                        end

                        inventory.slots[slotX] = inventory.slots[slotX] or {}
                        inventory.slots[slotX][slotY] = item
                    end
                end
            end
        end

        if character then
            inventory:SetOwner(character:GetID())
            character.vars.inv = character.vars.inv or {}

            for k, v in ipairs(character:GetInventory(true)) do
                if v:GetID() == id then
                    character:GetInventory(true)[k] = inventory
                    afterInventorySyncRefreshPanels(id)
                    return
                end
            end

            table.insert(character.vars.inv, inventory)
        end

        afterInventorySyncRefreshPanels(id)
    end

    function ix.itemforge.FlushPendingInventorySyncs()
        local pending = ix.itemforge._pendingInventorySyncs
        if not pending or #pending == 0 then return end
        if not IsValid(LocalPlayer()) or not LocalPlayer():GetCharacter() then return end

        ix.itemforge._pendingInventorySyncs = {}
        for _, payload in ipairs(pending) do
            ix.itemforge.ApplyClientInventorySync(
                payload.slots,
                payload.id,
                payload.w,
                payload.h,
                payload.owner,
                payload.vars
            )
        end
    end

    hook.Add("Think", "ixItemForgeFlushPendingInvSync", function()
        if not IsValid(LocalPlayer()) or not LocalPlayer():GetCharacter() then return end

        if ix.itemforge._pendingInventorySyncs and #ix.itemforge._pendingInventorySyncs > 0 then
            ix.itemforge.FlushPendingInventorySyncs()
            ix.itemforge.RebindClientInventoryPanels()
        end

        if ix.itemforge.HasDeferredInventorySlots and ix.itemforge.HasDeferredInventorySlots() then
            local now = CurTime()
            if now >= (ix.itemforge._nextDeferredRepair or 0) then
                ix.itemforge._nextDeferredRepair = now + 0.35
                ix.itemforge.RepairDeferredInventorySlots()
            end
        end
    end)

    net.Receive("ixInventoryData", function()
        local id = net.ReadUInt(32)
        local item = ix.item.instances[id]

        if not item then return end

        local key = net.ReadString()
        local value = net.ReadType()

        item.data = item.data or {}
        item.data[key] = value

        ix.itemforge.HealClientItemInvID(item)

        if (key == "rotated" or key == "gridW" or key == "gridH") and ix.item.RefreshRotatedIcon then
            ix.item.RefreshRotatedIcon(item)
        end

        local char = LocalPlayer():GetCharacter()
        if not char then return end

        local mainInv = char.GetInventory and char:GetInventory()
        local mainInvId = mainInv and mainInv.GetID and mainInv:GetID()
        local invID = (mainInvId and item.invID == mainInvId) and 1 or item.invID
        local panel = invID and ix.gui["inv" .. invID]

        if panel and panel.panels then
            local icon = panel.panels[id]
            if IsValid(icon) then
                ix.itemforge.BindItemTooltip(icon, id)
            end
        end

        ix.itemforge.RefreshItemIconEverywhere(id)
    end)

    net.Receive("ixInventorySync", function()
        local slots = net.ReadTable()
        local id = net.ReadUInt(32)
        local w, h = net.ReadUInt(6), net.ReadUInt(6)
        local owner = net.ReadType()
        local vars = net.ReadTable()

        if not IsValid(LocalPlayer()) or not LocalPlayer():GetCharacter() then
            ix.itemforge._pendingInventorySyncs[#ix.itemforge._pendingInventorySyncs + 1] = {
                slots = slots,
                id = id,
                w = w,
                h = h,
                owner = owner,
                vars = vars,
            }
            return
        end

        ix.itemforge.ApplyClientInventorySync(slots, id, w, h, owner, vars)
    end)
end
