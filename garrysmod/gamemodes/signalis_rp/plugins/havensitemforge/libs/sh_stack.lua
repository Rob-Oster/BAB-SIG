-- Stackable items: data key "stack" (count). Template fields: stackable, stacklimit, stackconsumedonuse.
ix.itemforge = ix.itemforge or {}

ix.itemforge.STACK_DATA_KEY = ix.itemforge.STACK_DATA_KEY or "stack"

-- Quality affects stack compatibility: same uniqueID + same quality only.
local function normalizeQuality(q)
    if q == nil or q == "" then return "" end
    return tostring(q)
end

local function getInstanceQuality(itemInst)
    if not itemInst then return "" end
    local q = nil

    if itemInst.GetData and type(itemInst.GetData) == "function" then
        q = itemInst:GetData("quality", nil)
    end
    if (q == nil or q == "") and itemInst.data and itemInst.data.quality ~= nil then
        q = itemInst.data.quality
    end
    if (q == nil or q == "") then
        local rq = rawget(itemInst, "quality")
        if rq ~= nil and rq ~= "" then
            q = rq
        end
    end
    if (q == nil or q == "") and itemInst.GetQuality and type(itemInst.GetQuality) == "function" then
        local ok, r = pcall(function() return itemInst:GetQuality() end)
        if ok and (r ~= nil and r ~= "") then
            q = r
        end
    end

    return normalizeQuality(q)
end

-- Helix schemas aren't perfectly consistent about where the per-slot stack count is stored.
-- Take the maximum across known keys (e.g. stale stack=1 while quantity=39) and return that key for SetData.
local function getInstanceStackCountAndKey(itemInst)
    if not itemInst then return 1, ix.itemforge.STACK_DATA_KEY end

    local def = itemInst.uniqueID and ix.item.list and ix.item.list[itemInst.uniqueID]

    if ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def) then
        local rounds = ix.itemforge.GetItemRoundCount and ix.itemforge.GetItemRoundCount(itemInst, def) or nil
        return math.max(math.floor(tonumber(rounds) or 0), 0), "rounds"
    end

    local keys = {
        ix.itemforge.STACK_DATA_KEY or "stack",
        "stack",
        "quantity",
        "count",
        "amount",
    }

    -- De-dupe keys while preserving order.
    local seen = {}
    local ordered = {}
    for _, k in ipairs(keys) do
        if k and not seen[k] then
            seen[k] = true
            ordered[#ordered + 1] = k
        end
    end

    local bestVal = 0
    local bestKey = ordered[1] or (ix.itemforge.STACK_DATA_KEY or "stack")

    for _, k in ipairs(ordered) do
        local v = nil
        if itemInst.GetData and type(itemInst.GetData) == "function" then
            v = itemInst:GetData(k, nil)
        elseif itemInst.data then
            v = itemInst.data[k]
        end
        v = tonumber(v)
        if v ~= nil and v >= 1 then
            v = math.floor(v)
            if v > bestVal then
                bestVal = v
                bestKey = k
            end
        end
    end

    if bestVal < 1 then
        return 1, ix.itemforge.STACK_DATA_KEY or "stack"
    end

    return bestVal, bestKey
end

function ix.itemforge.GetItemStackCountAndKey(itemInst)
    if not itemInst then
        return 1, ix.itemforge.STACK_DATA_KEY or "stack"
    end

    return getInstanceStackCountAndKey(itemInst)
end

-- CLIENT / icon display: max across known stack keys so stale duplicate keys (e.g. quantity vs stack) don't stick on-screen.
function ix.itemforge.GetDisplayStackCount(itemInst)
    if not itemInst then return 1 end
    local def = itemInst.uniqueID and ix.item.list and ix.item.list[itemInst.uniqueID]

    if def and ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(def) then
        return 1
    end

    if ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def) then
        return math.max(ix.itemforge.GetItemRoundCount and ix.itemforge.GetItemRoundCount(itemInst, def) or 0, 0)
    end

    local keys = {
        ix.itemforge.STACK_DATA_KEY or "stack",
        "stack",
        "quantity",
        "count",
        "amount",
    }
    local seen = {}
    local ordered = {}
    for _, k in ipairs(keys) do
        if k and not seen[k] then
            seen[k] = true
            ordered[#ordered + 1] = k
        end
    end
    local best = 1
    for _, k in ipairs(ordered) do
        local v = nil
        if itemInst.GetData and type(itemInst.GetData) == "function" then
            v = itemInst:GetData(k, nil)
        elseif itemInst.data then
            v = itemInst.data[k]
        end
        v = tonumber(v)
        if v and v >= 1 and v > best then
            best = math.floor(v)
        end
    end
    return best
end

function ix.itemforge.ItemDefIsStackable(itemTable)
    if not itemTable then return false end
    if ix.itemforge.ItemDefUsesStackSystem then
        return ix.itemforge.ItemDefUsesStackSystem(itemTable)
    end
    return itemTable.stackable == true or itemTable.stackable == "true" or tonumber(itemTable.stackable) == 1
end

function ix.itemforge.GetStackLimit(itemTable)
    if not itemTable then return 64 end
    if ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(itemTable) then
        return ix.itemforge.GetAmmoStackLimit and ix.itemforge.GetAmmoStackLimit(itemTable) or 1
    end
    local l = tonumber(itemTable.stacklimit)
    if not l or l < 1 then l = 64 end
    return math.min(math.floor(l), 999999)
end

function ix.itemforge.GetStackConsumedOnUse(itemTable)
    if not itemTable then return 1 end
    local c = tonumber(itemTable.stackconsumedonuse)
    if not c or c < 1 then c = 1 end
    return math.min(math.floor(c), 999999)
end

function ix.itemforge.GetItemStackCount(itemInst)
    if not itemInst then return 1 end
    local def = ix.item.list and ix.item.list[itemInst.uniqueID]
    local n = select(1, getInstanceStackCountAndKey(itemInst))
    if ix.itemforge.ItemDefIsStackable(def) then
        return n
    end
    -- Copied/preserved items may lack `stackable` on ix.item.list while instance data still stacks.
    if n > 1 then
        return n
    end
    return 1
end

-- Default stack count on new instances when spawn data omitted (vendor, loot, etc.).
function ix.itemforge.EnsureInstanceStackCount(itemInst, def)
    if not SERVER or not itemInst or not itemInst.SetData then
        return
    end

    def = def or (itemInst.uniqueID and ix.item.list and ix.item.list[itemInst.uniqueID])
    if not def or not ix.itemforge.ItemDefUsesStackSystem(def) then
        return
    end

    if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(def) then
        return
    end

    local countKey = ix.itemforge.GetItemCountDataKey(def)
    local countValue = itemInst.GetData and itemInst:GetData(countKey, nil) or nil

    if countValue ~= nil then
        local n = tonumber(countValue)
        if n ~= nil and n >= 0 then
            return
        end
    end

    local target = 1
    if ix.itemforge.GetDefaultSpawnToFullStack(def) then
        target = ix.itemforge.GetDefaultCountForItem(def)
    end

    itemInst:SetData(countKey, target)
end

-- SERVER: Helix ITEM:SetData replicates to `receivers or GetOwner()`. Container/storage inventories
-- need inv:GetReceivers() or clients viewing the container never get ixInventoryData for stack changes.
function ix.itemforge.GetInventoryReceiversForItem(itemInst)
    if not SERVER or not itemInst then return nil end
    local invID = itemInst.invID
    if invID == nil then return nil end
    local inv = ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)])
    if inv and inv.GetReceivers then
        return inv:GetReceivers()
    end
    return nil
end

--- Union of Helix inventory receiver lists (deduped players). Used when two items live in different inventories.
function ix.itemforge.MergeInventoryReceivers(...)
    if not SERVER then return nil end
    local seen = {}
    local out = {}
    for i = 1, select("#", ...) do
        local list = select(i, ...)
        if istable(list) then
            for _, ply in ipairs(list) do
                if IsValid(ply) and ply:IsPlayer() and not seen[ply] then
                    seen[ply] = true
                    out[#out + 1] = ply
                end
            end
        end
    end
    if #out == 0 then return nil end
    return out
end

--- Full inventory sync to everyone currently viewing that inventory (fixes stale container UI after stack ops).
function ix.itemforge.SyncInventoryToReceivers(invID)
    if not SERVER or invID == nil or invID == 0 then return end
    local inv = ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)])
    if not inv or not inv.GetReceivers or not inv.Sync then return end
    local recvs = inv:GetReceivers()
    if istable(recvs) and #recvs > 0 then
        inv:Sync(recvs)
    end
end

--- Total stack units of uniqueID in inventory (sum of instance stack counts).
function ix.itemforge.GetInventoryStackSum(inventory, uniqueID, onlyMain)
    if not inventory or not uniqueID then return 0 end
    local sum = 0
    for _, it in pairs(inventory:GetItems(onlyMain)) do
        if it.uniqueID == uniqueID then
            sum = sum + ix.itemforge.GetItemStackCount(it)
        end
    end
    return sum
end

-- Inherited from copied schema items: OnRun often returns true to remove the whole slot.
-- For forge stackable items, restore original OnRun then replace with a wrapper (see applyTemplateToItem).
function ix.itemforge.UnwrapInheritedStackConsumeHooks(ITEM)
    if not ITEM or not ITEM.functions then return end
    for _, entry in pairs(ITEM.functions) do
        if istable(entry) and entry._ixforgeInheritedConsumeOrig and type(entry._ixforgeInheritedConsumeOrig) == "function" then
            entry.OnRun = entry._ixforgeInheritedConsumeOrig
            entry._ixforgeInheritedConsumeOrig = nil
            entry._ixforgeInheritedConsumeWrapped = nil
        end
    end
end

-- Wrap non-forge item.functions.*.OnRun so `return true` uses stackconsumedonuse instead of removing the whole stack.
function ix.itemforge.WrapInheritedStackConsumeHooks(ITEM)
    if not ITEM or not ITEM.functions then return end
    -- Wrap regardless of template `stackable` flag.
    -- Inherited schema actions often return `true` to remove the whole slot.
    -- For copies that are stackable via instance data, we want partial consumption.

    local skipKeys = {
        drop = true,
        take = true,
    }

    for key, entry in pairs(ITEM.functions) do
        if skipKeys[key] then
        elseif not istable(entry) or type(entry.OnRun) ~= "function" then
        elseif entry._isForgeFunction then
        elseif entry._ixforgeStackMerge or entry._ixforgeSplitStack then
        elseif entry._ixforgeInheritedConsumeWrapped then
        else
        local oldOnRun = entry.OnRun
        entry._ixforgeInheritedConsumeOrig = oldOnRun
        entry._ixforgeInheritedConsumeWrapped = true
        entry.OnRun = function(item, ...)
            local r1, r2, r3, r4, r5, r6 = oldOnRun(item, ...)
            if r1 ~= true then
                return r1, r2, r3, r4, r5, r6
            end
            if not SERVER then
                return r1, r2, r3, r4, r5, r6
            end
            if not ix.itemforge.ApplyStackConsume or not ix.itemforge.GetStackConsumedOnUse then
                return true
            end
            local def = item and item.uniqueID and ix.item.list[item.uniqueID]
            local take = ix.itemforge.GetStackConsumedOnUse(def) -- defaults to 1 when def is nil
            if ix.itemforge.ApplyStackConsume(item, take) then
                return true
            end
            return false
        end
        end
    end
end

--- @return boolean shouldRemove True if the framework should remove the item (non-stack or depleted).
function ix.itemforge.ApplyStackConsume(itemInst, amount)
    if not SERVER then return true end
    amount = tonumber(amount) or 1
    if amount < 1 then return false end

    -- Consume based on the actual instance's stack count/key.
    local n, stackKey = getInstanceStackCountAndKey(itemInst)

    if n <= amount then
        return true
    end
    if not itemInst.SetData then
        -- Can't partially reduce without SetData, so treat as full consume.
        return true
    end

    local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(itemInst)
    itemInst:SetData(stackKey, n - amount, recv)
    return false
end

-- Prefer combining stackable items into existing stacks before creating new slots.
-- Returns how many stack units were actually added (0..amount).
function ix.itemforge.AddStackableToInventory(inventory, uniqueID, amount, data)
    if not inventory or not uniqueID then return 0 end
    amount = tonumber(amount) or 1
    amount = math.floor(amount)
    if amount < 1 then return 0 end

    local def = ix.item and ix.item.list and ix.item.list[uniqueID]
    local isStackable = ix.itemforge.ItemDefIsStackable(def)
    if not isStackable then
        local added = 0
        for _ = 1, amount do
            local x, y = inventory:Add(uniqueID, 1, data)
            if x == false then break end
            added = added + 1
        end
        return added
    end

    local limit = ix.itemforge.GetStackLimit(def)
    local remaining = amount
    local stackKey = ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(def) or (ix.itemforge.STACK_DATA_KEY or "stack")
    local desiredQuality = normalizeQuality(data and data.quality or nil)
    local desiredAmmo = ix.itemforge.GetAmmoType and ix.itemforge.GetAmmoType(def) or nil

    -- First: fill up existing stacks.
    if inventory.GetItems then
        for _, it in pairs(inventory:GetItems()) do
            if remaining <= 0 then break end
            local targetDef = it and it.uniqueID and ix.item.list and ix.item.list[it.uniqueID] or nil
            local sameUnique = it and it.uniqueID == uniqueID
            local compatibleAmmo = false

            if not sameUnique and it and targetDef and desiredAmmo and ix.itemforge.CanAmmoItemsStackTogether then
                compatibleAmmo = ix.itemforge.CanAmmoItemsStackTogether(targetDef, def, it, {
                    uniqueID = uniqueID,
                    GetData = function(_, key, default)
                        if not data then return default end
                        local value = data[key]
                        if value == nil then return default end
                        return value
                    end,
                    data = data or {}
                })
            end

            if it and (sameUnique or compatibleAmmo) and getInstanceQuality(it) == desiredQuality then
                local n, existingKey = getInstanceStackCountAndKey(it)
                local targetLimit = ix.itemforge.GetStackLimit(targetDef)
                local space = targetLimit - n
                if space > 0 then
                    local addThis = math.min(remaining, space)
                    if it.SetData then
                        local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(it)
                        it:SetData(existingKey, n + addThis, recv)
                    end
                    remaining = remaining - addThis
                end
            end
        end
    end

    -- Second: spawn new stacks for leftovers.
    while remaining > 0 do
        local addThis = math.min(remaining, limit)
        local newData = ix.itemforge.CopyItemData and ix.itemforge.CopyItemData(data) or {}
        newData[stackKey] = addThis
        if stackKey ~= (ix.itemforge.STACK_DATA_KEY or "stack") and newData[ix.itemforge.STACK_DATA_KEY or "stack"] == nil and not (ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def)) then
            newData[ix.itemforge.STACK_DATA_KEY or "stack"] = addThis
        end
        local x, y = inventory:Add(uniqueID, 1, newData)
        if x == false then break end
        remaining = remaining - addThis
    end

    return amount - remaining
end

-- Merge stacks when dragging one pile onto another (Helix combine: primary = drop TARGET, data[1] = DRAGGED id).
local function stackCombineOnRun(target, data)
    local dragged = data and data[1] and ix.item.instances[data[1]]
    if not target or not target.id or not dragged then
        return false
    end
    if target.id == dragged.id then return false end
    local targetDef = ix.item.list[target.uniqueID]
    local draggedDef = ix.item.list[dragged.uniqueID]
    if not ix.itemforge.ItemDefIsStackable(targetDef) then return false end
    if not ix.itemforge.ItemDefIsStackable(draggedDef) then return false end
    local sameUnique = target.uniqueID == dragged.uniqueID
    local sameAmmo = ix.itemforge.CanAmmoItemsStackTogether and ix.itemforge.CanAmmoItemsStackTogether(targetDef, draggedDef, target, dragged) or false
    if not sameUnique and not sameAmmo then
        return false
    end
    -- Quality must match so different qualities don't merge (e.g. rare vs legendary).
    if getInstanceQuality(target) ~= getInstanceQuality(dragged) then return false end

    -- Capture before Remove / slot changes (cross-inv: main + container).
    local invTarget, invDragged = target.invID, dragged.invID

    local limit = ix.itemforge.GetStackLimit(targetDef)
    local a = ix.itemforge.GetItemStackCount(target)
    local b = ix.itemforge.GetItemStackCount(dragged)
    local total = a + b
    local _, targetKey = getInstanceStackCountAndKey(target)
    local _, draggedKey = getInstanceStackCountAndKey(dragged)

    local recvT = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(target)
    local recvD = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(dragged)
    local recv = ix.itemforge.MergeInventoryReceivers and ix.itemforge.MergeInventoryReceivers(recvT, recvD) or nil
    if not recv then
        recv = recvT or recvD
    end

    if total <= limit then
        target:SetData(targetKey, total, recv)
        dragged:Remove()
    else
        target:SetData(targetKey, limit, recv)
        -- dragged stays in its own inventory; must replicate to that inv's viewers too (recv is merged).
        dragged:SetData(draggedKey, total - limit, recv)
    end

    if SERVER and ix.itemforge.SyncInventoryToReceivers then
        ix.itemforge.SyncInventoryToReceivers(invTarget)
        if invDragged ~= invTarget then
            ix.itemforge.SyncInventoryToReceivers(invDragged)
        end
    end
    return false
end

local function stackCombineOnCanRun(target, data)
    local dragged = data and data[1] and ix.item.instances[data[1]]
    if not target or not target.id or not dragged then return false end
    if target.id == dragged.id then return false end
    local targetDef = ix.item.list[target.uniqueID]
    local draggedDef = ix.item.list[dragged.uniqueID]
    local sameUnique = target.uniqueID == dragged.uniqueID
    local sameAmmo = ix.itemforge.CanAmmoItemsStackTogether and ix.itemforge.CanAmmoItemsStackTogether(targetDef, draggedDef, target, dragged) or false
    if not sameUnique and not sameAmmo then return false end
    if not ix.itemforge.ItemDefIsStackable(targetDef) then return false end
    if not ix.itemforge.ItemDefIsStackable(draggedDef) then return false end
    if getInstanceQuality(target) ~= getInstanceQuality(dragged) then return false end
    return true
end

--- Call at end of applyTemplateToItem(ITEM, t)
function ix.itemforge.SetupStackBehavior(ITEM, t)
    if not ITEM or not t then return end

    -- Schema items patched in-place (preserveExisting) often have stackable/stacklimit on ITEM while the networked
    -- forge template omits those keys. OR that in from the *schema's own fields only* (rawget) so we never inherit
    -- accidental limits/flags from Helix metatable bases on fresh forge registrations.
    -- Template `t.stackable == false` still wins (explicit non-stackable).
    local function stackDesired(tab)
        if not istable(tab) then return false end
        if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(tab) then
            return false
        end
        if ix.itemforge.ItemDefUsesStackSystem and ix.itemforge.ItemDefUsesStackSystem(tab) then return true end
        return tab.stackable == true or tab.stackable == "true" or tonumber(tab.stackable) == 1
    end

    local function stackExplicitOff(tab)
        if not istable(tab) then return false end
        return tab.stackable == false or tab.stackable == "false" or tonumber(tab.stackable) == 0
    end

    -- Same idea as IsAmmoItemDef, but only fields stored on the definition table (no __index).
    local function schemaOwnAmmoStackIntent(IT)
        if not istable(IT) then return false end
        local at = rawget(IT, "ammoType")
        if at == nil or at == "" then at = rawget(IT, "ammo") end
        if ix.itemforge.NormalizeAmmoType(at) == nil then return false end
        return rawget(IT, "ammoAmount") ~= nil or rawget(IT, "stacklimit") ~= nil
    end

    local function schemaOwnStackIntent(IT)
        if not istable(IT) then return false end
        local sb = rawget(IT, "stackable")
        if sb == true or sb == "true" or tonumber(sb) == 1 then return true end
        return schemaOwnAmmoStackIntent(IT)
    end

    local templateForbids = stackExplicitOff(t)
    local stackable = false
    if not templateForbids then
        -- t == ITEM when schema calls SetupStackBehavior(ITEM, ITEM): stackDesired(t) still sees inheritance (unchanged).
        -- t ~= ITEM on forge apply: only add schema intent from own keys, not from base metatables.
        stackable = stackDesired(t) or schemaOwnStackIntent(ITEM)
    end

    ITEM.stackable = stackable and true or false
    if stackable then
        local limitSrc = {
            ammoType = t.ammoType,
            ammo = t.ammo,
            ammoAmount = t.ammoAmount,
            stacklimit = t.stacklimit,
        }
        if limitSrc.stacklimit == nil then
            local own = rawget(ITEM, "stacklimit")
            if own ~= nil then limitSrc.stacklimit = own end
        end
        if limitSrc.ammoType == nil or limitSrc.ammoType == "" then
            local a = rawget(ITEM, "ammoType")
            if a == nil or a == "" then a = rawget(ITEM, "ammo") end
            if a ~= nil and a ~= "" then limitSrc.ammoType = a end
        end
        if limitSrc.ammo == nil or limitSrc.ammo == "" then
            local a = rawget(ITEM, "ammo")
            if a == nil or a == "" then a = rawget(ITEM, "ammoType") end
            if a ~= nil and a ~= "" then limitSrc.ammo = a end
        end
        if limitSrc.ammoAmount == nil then
            local aa = rawget(ITEM, "ammoAmount")
            if aa ~= nil then limitSrc.ammoAmount = aa end
        end

        ITEM.stacklimit = ix.itemforge.GetStackLimit(limitSrc)
        local sc = t.stackconsumedonuse
        if sc == nil then sc = rawget(ITEM, "stackconsumedonuse") end
        ITEM.stackconsumedonuse = ix.itemforge.GetStackConsumedOnUse({ stackconsumedonuse = sc })
    else
        ITEM.stacklimit = nil
        ITEM.stackconsumedonuse = nil
    end

    -- Clear previous forge stack handlers
    if ITEM.functions then
        if ITEM.functions.combine and ITEM.functions.combine._ixforgeStackMerge then
            ITEM.functions.combine = nil
        end
        if ITEM.functions.SplitStack and ITEM.functions.SplitStack._ixforgeSplitStack then
            ITEM.functions.SplitStack = nil
        end
    end

    if not stackable or ITEM.isBag then
        if ITEM._ixforgeBasePaintOverSaved then
            ITEM.PaintOver = ITEM._ixforgeBasePaintOver
            ITEM._ixforgeBasePaintOver = nil
            ITEM._ixforgeBasePaintOverSaved = false
        end
        -- Restore prior GetWeight (may be nil → Helix/weight-plugin meta).
        if ITEM._ixforgeStackWeightWrapped then
            ITEM.GetWeight = ITEM._ixforgeStackWeightSavedGetWeight
            ITEM._ixforgeStackWeightSavedGetWeight = nil
            ITEM._ixforgeStackWeightWrapped = false
        end
        return
    end

    -- Per-unit weight × stack count for generic stackables.
    -- Ammo / ammo cans already use GetAmmoItemWeight (packaging + rounds × bullet).
    -- Multiplying ITEM.weight by rounds treats carton packaging as per-round mass (e.g. 0.16×96).
    do
        local isAmmoCount = ix.itemforge.IsAmmoCountItemDef and ix.itemforge.IsAmmoCountItemDef(ITEM)

        if isAmmoCount then
            if ITEM._ixforgeStackWeightWrapped then
                ITEM._ixforgeStackWeightSavedGetWeight = nil
                ITEM._ixforgeStackWeightWrapped = false
            end

            -- Always reinstall ammo weight: packaging + rounds × bullet (not weight × rounds).
            if ix.itemforge.GetAmmoItemWeight then
                ITEM.GetWeight = function(self)
                    return ix.itemforge.GetAmmoItemWeight(self, ITEM)
                end
            end
        else
            -- GMod cannot attach fields to functions, so never mark wraps that way — and never call a
            -- previous GetWeight that might already be this stack wrap (infinite recursion).
            if not ITEM._ixforgeStackWeightWrapped then
                ITEM._ixforgeStackWeightSavedGetWeight = rawget(ITEM, "GetWeight")
            end

            ITEM.GetWeight = function(self)
                local w = nil
                if self.GetData and type(self.GetData) == "function" then
                    w = self:GetData("weight", nil)
                end
                if w == nil then
                    w = rawget(self, "weight")
                end
                if w == nil and self.uniqueID and ix.item and ix.item.list then
                    local def = ix.item.list[self.uniqueID]
                    if def then
                        w = rawget(def, "weight")
                    end
                end
                if w == nil then
                    w = self.weight
                end

                local uw = (w ~= nil and w ~= "") and tonumber(w) or nil
                if uw == nil then
                    return nil
                end

                local n = ix.itemforge.GetItemStackCount(self)
                if not n or n < 1 then
                    n = 1
                end

                return uw * n
            end
            ITEM._ixforgeStackWeightWrapped = true
        end
    end

    if SERVER and ix.itemforge.EnsureInstanceStackCount then
        local oldOnInstanced = ITEM.OnInstanced
        ITEM.OnInstanced = function(self, index, x, y, inst)
            if oldOnInstanced then
                oldOnInstanced(self, index, x, y, inst)
            end

            ix.itemforge.EnsureInstanceStackCount(self, ITEM)
        end
    end

    if not ITEM._ixforgeBasePaintOverSaved then
        ITEM._ixforgeBasePaintOver = ITEM.PaintOver
        ITEM._ixforgeBasePaintOverSaved = true
    end

    ITEM.PaintOver = function(panel, item, w, h)
        if not CLIENT then return end
        if not item then return end
        local nw, nh = tonumber(w), tonumber(h)
        if not nw or not nh then return end

        -- Helix icons keep whatever item table they were built with; networking updates `ix.item.instances[id]` in place.
        local live = item
        if item.id and ix.item.instances and ix.item.instances[item.id] then
            live = ix.item.instances[item.id]
            if live ~= item and IsValid(panel) and panel.SetItemTable then
                panel:SetItemTable(live)
                item = live
            end
        end

        local uid = live.uniqueID
        local def = uid and ix.item.list and ix.item.list[uid]
        local isAmmo = def and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def)
        local base = ITEM._ixforgeBasePaintOver
        if base and not isAmmo then
            base(panel, item, w, h)
        end
        local templ = uid and ix.itemforge.templates and ix.itemforge.templates[uid]
        local stackableDef = def and ix.itemforge.ItemDefIsStackable(def)
        local stackableTpl = templ and (templ.stackable == true or templ.stackable == "true" or tonumber(templ.stackable) == 1)

        local n = ix.itemforge.GetDisplayStackCount and ix.itemforge.GetDisplayStackCount(live) or ix.itemforge.GetItemStackCount(live)
        if not stackableDef and not stackableTpl and n <= 1 then return end

        local text = tostring(n)

        local fontCandidates = {}
        local function addFont(f)
            if type(f) ~= "string" or f == "" or f == "ixTinyFont" then return end
            for _, e in ipairs(fontCandidates) do
                if e == f then return end
            end
            fontCandidates[#fontCandidates + 1] = f
        end

        if ix.itemforge and ix.itemforge.GetTheme then
            local th = ix.itemforge.GetTheme()
            if th then
                addFont(th.fontSmall)
                addFont(th.fontTiny)
            end
        end
        addFont("ixSmallFont")
        addFont("DermaDefault")

        for _, fnt in ipairs(fontCandidates) do
            local ok = pcall(function()
                draw.SimpleTextOutlined(
                    text, fnt, nw - 3, nh - 2,
                    color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM,
                    1, Color(0, 0, 0, 220)
                )
            end)
            if ok then break end
        end
    end

    ITEM.functions = ITEM.functions or {}
    ITEM.functions.combine = {
        _ixforgeStackMerge = true,
        OnCanRun = stackCombineOnCanRun,
        OnRun = stackCombineOnRun
    }

    ITEM.functions.SplitStack = {
        name = "Split Stack",
        tip = "Move part of this stack into a new inventory slot.",
        icon = "icon16/arrow_branch.png",
        _ixforgeSplitStack = true,
        OnClick = function(itemInst)
            if CLIENT then
                local def = ix.item.list[itemInst.uniqueID]
                local n = ix.itemforge.GetItemStackCount(itemInst)
                local isAmmo = def and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def)
                if n <= 1 then
                    if not (isAmmo and ix.itemforge.CanAmmoSplitToDifferentDenomination and ix.itemforge.CanAmmoSplitToDifferentDenomination(itemInst, def, 1)) then
                        return false
                    end

                    net.Start("ixItemForgeSplitStack")
                    net.WriteUInt(itemInst.id, 32)
                    net.WriteUInt(1, 32)
                    net.SendToServer()
                    return false
                end
                Derma_StringRequest(
                    "Split Stack",
                    "How many would you like to split off? (1–" .. tostring(n - 1) .. ")",
                    "1",
                    function(str)
                        local amt = tonumber(str)
                        if not amt or amt < 1 or amt >= n then
                            if LocalPlayer().Notify then LocalPlayer():Notify("Invalid amount.") end
                            return
                        end
                        net.Start("ixItemForgeSplitStack")
                        net.WriteUInt(itemInst.id, 32)
                        net.WriteUInt(amt, 32)
                        net.SendToServer()
                    end
                )
            end
            return false
        end,
        OnCanRun = function(itemInst)
            local def = ix.item.list[itemInst.uniqueID]
            if not ix.itemforge.ItemDefIsStackable(def) then return false end

            local n = ix.itemforge.GetItemStackCount(itemInst)
            if n > 1 then
                return true
            end

            return def and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def)
                and ix.itemforge.CanAmmoSplitToDifferentDenomination
                and ix.itemforge.CanAmmoSplitToDifferentDenomination(itemInst, def, 1)
        end,
        OnRun = function()
            return false
        end
    }
end

-- ixcraft stack-aware consumption and thermo requirements live in ixcraft/meta/sh_recipe.lua + ixcraft/libs/sh_crafting.lua.
function ix.itemforge.PatchIxCraftRecipes()
end

function ix.itemforge.RegisterStackBehaviorForItems()
    if not ix.item or not ix.item.list then
        return
    end

    for _, def in pairs(ix.item.list) do
        if def and def.uniqueID and ix.itemforge.ItemDefIsStackable(def) then
            -- Never re-apply generic stack merge onto ammo cans (wipes rounds via Remove).
            if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(def) then
                continue
            end
            ix.itemforge.SetupStackBehavior(def, def)
        end
    end
end

hook.Add("InitializedPlugins", "IxForgeReapplyStackBehavior", function()
    timer.Simple(0, function()
        ix.itemforge.RegisterStackBehaviorForItems()
    end)

    timer.Simple(2, function()
        ix.itemforge.RegisterStackBehaviorForItems()
    end)
end)

hook.Add("InitializedPlugins", "IxForgeIxCraftStackPatch", function()
	timer.Simple(0, function()
		ix.itemforge.PatchIxCraftRecipes()
	end)
end)
