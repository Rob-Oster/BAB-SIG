-- templates: load/save, backup, register/unregister. all on-the-fly so no restarts needed.
-- libs load before sh_plugin so ensure namespace exists
ix.itemforge = ix.itemforge or {}
ix.itemforge.templates = ix.itemforge.templates or {}
ix.itemforge.backup = ix.itemforge.backup or {}

local FILE_TEMPLATES = "itemforge/templates.json"
local FILE_BACKUP = "itemforge/backup.json"
local FORGE_BASE = "base_forge_item"

-- base has to exist or we're screwed (helix loads it from items/base/)
local function getBase(baseID)
    baseID = baseID or FORGE_BASE
    return ix.item.base and ix.item.base[baseID] or nil
end

--- Helix calls base OnRegistered during ix.item.Register before forge template fields exist.
--- Inherited base_ammo OnRegistered would ix.ammo.Register(nil) and error.
local function registerForgeItem(uid, baseID)
    local baseTable = getBase(baseID)
    local savedOnRegistered

    if baseTable and (baseID == "base_ammo" or baseID == "base_ammocan") and baseTable.OnRegistered then
        savedOnRegistered = baseTable.OnRegistered
        baseTable.OnRegistered = nil
    end

    local ITEM = ix.item.Register(uid, baseID, false, nil, true)

    if baseTable and savedOnRegistered then
        baseTable.OnRegistered = savedOnRegistered
    end

    if ITEM then
        ITEM.OnRegistered = nil
    end

    return ITEM
end

local TEMPLATE_BASE_FIELD_KEYS = {
    "invWidth",
    "invHeight",
    "ammoType",
    "ammoAmount",
    "ammoSound",
    "ammoCapacity",
    "keepempty",
    "bulletWeightMultiplier",
    "addHunger",
    "addThirst",
    "addHealth",
    "addStamina",
    "eatSound",
    "weaponClass",
    "weaponCategory",
    "isWeapon",
    "isGrenade",
    "longrange",
    "walkietalkie",
    "duplex",
    "outfitCategory",
    "armor",
}

local function cleanString(v)
    if v == nil then return nil end
    v = tostring(v):Trim()
    return v ~= "" and v or nil
end

local function cleanNumber(v, minValue)
    if v == nil or v == "" then return nil end
    v = tonumber(v)
    if not v then return nil end
    if minValue ~= nil and v < minValue then
        v = minValue
    end
    return v
end

local function cleanBool(v)
    if v == nil then return nil end
    if v == true or v == false then return v end
    if v == 1 or v == "1" or v == "true" then return true end
    if v == 0 or v == "0" or v == "false" then return false end
    return nil
end

local function normalizeTemplateBaseFields(t)
    if not istable(t) then return end

    local raw = {}
    for _, key in ipairs(TEMPLATE_BASE_FIELD_KEYS) do
        raw[key] = t[key]
    end
    raw.ammo = t.ammo
    raw.class = t.class

    for _, key in ipairs(TEMPLATE_BASE_FIELD_KEYS) do
        t[key] = nil
    end

    local baseID = t.base and tostring(t.base) or FORGE_BASE

    if baseID == "base_bags" or baseID == "base_containers" then
        t.invWidth = cleanNumber(raw.invWidth, 1)
        t.invHeight = cleanNumber(raw.invHeight, 1)
    elseif baseID == "base_ammo" then
        t.ammoType = cleanString(raw.ammoType or raw.ammo)
        t.ammoAmount = cleanNumber(raw.ammoAmount, 0)
        t.ammoSound = cleanString(raw.ammoSound)
    elseif baseID == "base_ammocan" then
        -- Ammo can ammo type is runtime state (what players loaded into it), not an editor-configurable template field.
        t.ammoType = nil
        t.ammo = nil
        t.ammoCapacity = cleanNumber(raw.ammoCapacity or raw.ammoAmount, 0)
        t.keepempty = cleanBool(raw.keepempty)
        t.bulletWeightMultiplier = cleanNumber(raw.bulletWeightMultiplier, 0)
    elseif baseID == "base_food" or baseID == "base_drinkable" or baseID == "base_medical" then
        t.addHunger = cleanNumber(raw.addHunger)
        t.addThirst = cleanNumber(raw.addThirst)
        t.addHealth = cleanNumber(raw.addHealth)
        t.addStamina = cleanNumber(raw.addStamina)
        t.eatSound = cleanString(raw.eatSound)
    elseif baseID == "base_weapons" then
        t.weaponClass = cleanString(raw.weaponClass or raw.class)
        t.weaponCategory = cleanString(raw.weaponCategory)
        t.isGrenade = cleanBool(raw.isGrenade)
        t.isWeapon = true
    elseif baseID == "base_radios" then
        t.longrange = cleanBool(raw.longrange) or false
        t.walkietalkie = cleanBool(raw.walkietalkie) or false
        t.duplex = cleanBool(raw.duplex) or false
    elseif baseID == "base_outfit" or baseID == "base_pacoutfit" then
        t.outfitCategory = cleanString(raw.outfitCategory)
        t.armor = cleanNumber(raw.armor, 0)
    end
end

local function ensureAmmoTemplateSafeForRegister(t, uid)
    if not istable(t) then return end
    local baseID = t.base and tostring(t.base) or FORGE_BASE
    if baseID ~= "base_ammo" and baseID ~= "base_ammocan" then return end

    local ammoType = cleanString(t.ammoType or t.ammo)
    local ammoAmount = cleanNumber(t.ammoAmount, 0)
    local stacklimit = cleanNumber(t.stacklimit, 1)
    local ammoSound = cleanString(t.ammoSound)
    if not ammoType and uid and ix.item and ix.item.list and ix.item.list[uid] then
        local existing = ix.item.list[uid]
        ammoType = cleanString(existing.ammoType or existing.ammo)
        ammoAmount = ammoAmount or cleanNumber(existing.ammoAmount, 0)
        stacklimit = stacklimit or cleanNumber(existing.stacklimit, 1)
        ammoSound = ammoSound or cleanString(existing.ammoSound)
    end
    if not ammoType then
        ammoType = "pistol"
    end
    if ammoAmount == nil then
        ammoAmount = stacklimit
    end
    if ammoAmount == nil then
        ammoAmount = 30
    end

    if baseID == "base_ammo" then
        t.ammoType = ammoType
        t.ammo = ammoType
        t.ammoAmount = ammoAmount
        t.stacklimit = stacklimit or ammoAmount
        t.ammoSound = ammoSound
        if t.spawnfullstack == nil then
            t.spawnfullstack = true
        end
    else
        -- Ammo type for cans must come from in-world loading, never from template defaults.
        t.ammoType = nil
        t.ammo = nil
        t.ammoCapacity = cleanNumber(t.ammoCapacity or ammoAmount, 0) or 0
        t.keepempty = cleanBool(t.keepempty)
        t.bulletWeightMultiplier = cleanNumber(t.bulletWeightMultiplier, 0) or 1
    end
end

local function applyTemplateBaseFields(item, t)
    if not item or not t then return end

    local oldBase = item.base
    local oldAmmo = item.ammo
    local oldAmmoType = item.ammoType
    local oldAmmoAmount = item.ammoAmount
    local oldAmmoSound = item.ammoSound
    local oldIsBag = item.isBag

    if item._forgeOldGetInventory == nil then
        item._forgeOldGetInventory = item.GetInventory
    end
    if item._forgeOldGetInventoryID == nil then
        item._forgeOldGetInventoryID = item.GetInventoryID
    end
    if item._forgeOldGetInventoryWidth == nil then
        item._forgeOldGetInventoryWidth = item.GetInventoryWidth
    end
    if item._forgeOldGetInventoryHeight == nil then
        item._forgeOldGetInventoryHeight = item.GetInventoryHeight
    end
    if item._forgeOldGetInvSize == nil then
        item._forgeOldGetInvSize = item.GetInvSize
    end

    item.invWidth = nil
    item.invHeight = nil
    item.ammo = nil
    item.ammoType = nil
    item.ammoAmount = nil
    item.ammoSound = nil
    item.ammoCapacity = nil
    item.keepempty = nil
    item.bulletWeightMultiplier = nil
    item.addHunger = nil
    item.addThirst = nil
    item.addHealth = nil
    item.addStamina = nil
    item.eatSound = nil
    item.class = nil
    item.weaponCategory = nil
    item.isWeapon = nil
    item.isGrenade = nil
    item.longrange = nil
    item.walkietalkie = nil
    item.duplex = nil
    item.outfitCategory = nil
    item.armor = nil
    item.isBag = nil
    item.GetInventory = item._forgeOldGetInventory
    item.GetInventoryID = item._forgeOldGetInventoryID
    item.GetInventoryWidth = item._forgeOldGetInventoryWidth
    item.GetInventoryHeight = item._forgeOldGetInventoryHeight
    item.GetInvSize = item._forgeOldGetInvSize

    local baseID = t.base and tostring(t.base) or FORGE_BASE

    if baseID == "base_bags" or baseID == "base_containers" then
        item.invWidth = cleanNumber(t.invWidth, 1)
        item.invHeight = cleanNumber(t.invHeight, 1)
        item.isBag = true
        item.GetInventoryID = function(self)
            if self.GetData and type(self.GetData) == "function" then
                return self:GetData("id")
            end
            return self.data and self.data.id or nil
        end
        item.GetInventory = function(self)
            local invID = self:GetInventoryID()
            if invID == nil then return nil end
            return ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)]) or nil
        end
        item.GetInventoryWidth = function(self)
            return cleanNumber(self.invWidth, 1) or 1
        end
        item.GetInventoryHeight = function(self)
            return cleanNumber(self.invHeight, 1) or 1
        end
        item.GetInvSize = function(self)
            return self:GetInventoryWidth(), self:GetInventoryHeight()
        end
    elseif baseID == "base_ammo" then
        local ammoType = cleanString(t.ammoType or t.ammo or oldAmmoType or oldAmmo)
        item.ammo = ammoType
        item.ammoType = ammoType
        item.ammoAmount = cleanNumber(t.ammoAmount, 0)
            or cleanNumber(oldAmmoAmount, 0)
        item.ammoSound = cleanString(t.ammoSound)
            or cleanString(oldAmmoSound)
    elseif baseID == "base_ammocan" then
        item.ammo = nil
        item.ammoType = nil
        item.ammoCapacity = cleanNumber(t.ammoCapacity or t.ammoAmount, 0) or 0
        item.keepempty = cleanBool(t.keepempty)
        if item.keepempty == nil then
            item.keepempty = true
        end
        item.bulletWeightMultiplier = cleanNumber(t.bulletWeightMultiplier, 0) or 1
    elseif baseID == "base_food" or baseID == "base_drinkable" or baseID == "base_medical" then
        item.addHunger = cleanNumber(t.addHunger)
        item.addThirst = cleanNumber(t.addThirst)
        item.addHealth = cleanNumber(t.addHealth)
        item.addStamina = cleanNumber(t.addStamina)
        item.eatSound = cleanString(t.eatSound)
    elseif baseID == "base_weapons" then
        item.class = cleanString(t.weaponClass)
        item.weaponCategory = cleanString(t.weaponCategory)
        item.isWeapon = t.isWeapon ~= false
        item.isGrenade = cleanBool(t.isGrenade)
    elseif baseID == "base_radios" then
        item.longrange = cleanBool(t.longrange) or false
        item.walkietalkie = cleanBool(t.walkietalkie) or false
        item.duplex = cleanBool(t.duplex) or false
    elseif baseID == "base_outfit" or baseID == "base_pacoutfit" then
        item.outfitCategory = cleanString(t.outfitCategory)
        item.armor = cleanNumber(t.armor, 0)
    end

    if oldBase == "base_ammo" and baseID ~= "base_ammo" and istable(item.functions) then
        local useFn = item.functions.use
        if istable(useFn) and useFn.name == "Load" then
            item.functions.use = nil
        end
    end

    if oldIsBag == true and item.isBag ~= true and item.invID and ix.inventory and ix.inventory.instances then
        local inv = ix.inventory.instances[item.invID]
        if inv then
            inv.w = inv.w or 1
            inv.h = inv.h or 1
        end
    end
end

-- Copy schema/forged item *behavior* onto a newly registered forge item (same hooks/methods as source).
-- Visuals/metadata still come from the template via applyTemplateToItem afterward.
function ix.itemforge.ApplyCopiedItemBehavior(destITEM, sourceUID)
    if not destITEM or not sourceUID or sourceUID == "" then return end
    sourceUID = tostring(sourceUID)
    local src = ix.item and ix.item.list and ix.item.list[sourceUID]
    if not src or src == destITEM then return end

    for k, v in pairs(src) do
        if type(v) == "function" and k ~= "__index" then
            -- Never copy source OnInstanced; it can mutate inventory/container state in ways
            -- that don't belong on generic copied items and has been implicated in bad inv sync.
            if k == "OnInstanced" or k == "OnRegistered" then
                continue
            end
            destITEM[k] = v
        end
    end

    if istable(src.functions) then
        destITEM.functions = destITEM.functions or {}
        for fk, fentry in pairs(src.functions) do
            if not (istable(fentry) and (fentry._isForgeFunction or fentry._isForgeHardcoded)) then
                destITEM.functions[fk] = fentry
            end
        end
    end

    if istable(src.hooks) then
        destITEM.hooks = destITEM.hooks or {}
        for hk, hf in pairs(src.hooks) do
            destITEM.hooks[hk] = hf
        end
    end
    if istable(src.postHooks) then
        destITEM.postHooks = destITEM.postHooks or {}
        for hk, hf in pairs(src.postHooks) do
            destITEM.postHooks[hk] = hf
        end
    end
end

-- forClient: UI-only stubs (no sandbox RunFunction on client / no-op OnRun).
local function buildFunctionsFromAttached(t, forClient)
    local out = {}
    local attached = t.attachedFunctions or {}
    for i, entry in ipairs(attached) do
        local fid = entry.functionId or entry.id
        local opts = entry.options or {}
        local fn = ix.itemforge.GetFunction(fid)
        if fn and fn.name then
            local key = fid .. "_" .. i
            out[key] = {
                name = fn.name,
                tip = fn.tip or fn.name,
                icon = fn.icon or "icon16/cog.png",
                -- Mark as forge-managed so instances can clean up stale
                -- actions when templates change.
                _isForgeFunction = true,
                _forgeFunctionId = fid,
                OnRun = forClient and function()
                    return false
                end or function(item)
                    local ply = item.player
                    if SERVER and ply and IsValid(ply) then
                        local consume = ix.itemforge.RunFunction(fid, item, ply, opts)
                        if not consume then return false end
                        if ix.itemforge.ApplyStackConsume then
                            local def = ix.item.list[item.uniqueID]
                            local take = ix.itemforge.GetStackConsumedOnUse(def)
                            if ix.itemforge.ApplyStackConsume(item, take) then
                                return true
                            end
                            return false
                        end
                        return true
                    end
                    return false
                end,
                OnCanRun = function(item)
                    return true
                end
            }
        end
    end
    return out
end

local function buildFullTemplateFunctions(t, forClient)
    local out = buildFunctionsFromAttached(t, forClient)
    if ix.itemforge.AppendHardcodedFunctions then
        ix.itemforge.AppendHardcodedFunctions(out, t, forClient == true)
    end
    return out
end

-- SERVER: keep existing item instances in sync with their template's
-- attached forge functions and template-driven properties (size, quality, etc.)
-- so saved changes apply retroactively without respawn.
if SERVER then
    local function resyncInstanceFunctions(item, template)
        if not item or not template or not template.functions then return end

        item.functions = item.functions or {}
        local tmplFns = template.functions

        -- Remove forge-managed functions that no longer exist on template.
        for key, fn in pairs(item.functions) do
            if istable(fn) and (fn._isForgeFunction or fn._isForgeHardcoded) and not tmplFns[key] then
                item.functions[key] = nil
            end
        end

        -- Add or refresh forge functions from template. Hardcoded/attached entries embed options in closures;
        -- without replacing existing keys, saves would not update arm/disarm labels, sounds, or RunFunction behavior.
        for key, fn in pairs(tmplFns) do
            if istable(fn) and (fn._isForgeFunction or fn._isForgeHardcoded) then
                item.functions[key] = fn
            elseif not item.functions[key] then
                item.functions[key] = fn
            end
        end
    end

    -- Apply template-driven properties to an instance so size, quality, name, etc. update retroactively.
    local function resyncInstanceProperties(item, template)
        if not item or not template then return end
        item.name = template.name or item.name
        item.description = template.description or item.description
        item.model = template.model or item.model
        item.skin = tonumber(template.skin) or 0
        item.width = template.width and tonumber(template.width) or 1
        item.height = template.height and tonumber(template.height) or 1

        -- Instance gridW/gridH and rotation replace the template size. Applying
        -- after the stamp keeps a personalized or flipped item from snapping back.
        if (item.ApplyGridOrientation and item.GetData) then
            local gridW = item:GetData("gridW", nil)
            local gridH = item:GetData("gridH", nil)
            local rotated = item:GetData("rotated", false)

            if ((gridW ~= nil and gridW ~= "") or (gridH ~= nil and gridH ~= "") or rotated) then
                item:ApplyGridOrientation()
            end
        end
        item.weight = tonumber(template.weight) or nil
        -- Preserve per-instance quality overrides stored in item.data.quality.
        -- (Template edits should remain the default for instances that didn't override.)
        local overrideQuality = nil
        if item.GetData and type(item.GetData) == "function" then
            overrideQuality = item:GetData("quality", nil)
        elseif item.data then
            overrideQuality = item.data.quality
        end
        if overrideQuality == nil or overrideQuality == "" then
            item.quality = template.quality
        end
    item.bodygroup = istable(template.bodygroup) and template.bodygroup or nil
    item.material = isstring(template.material) and template.material ~= "" and template.material or nil
    item.submaterial = istable(template.submaterial) and template.submaterial or nil
    item.color = istable(template.color) and template.color or nil
    item.wholescale = tonumber(template.wholescale)
    item.xscale = tonumber(template.xscale)
    item.yscale = tonumber(template.yscale)
    item.zscale = tonumber(template.zscale)
    item.iconCam = template.iconCam
    item.exRender = true
    item.forgeTemplate = template
    applyTemplateBaseFields(item, template)
        if item.isBag == true and item.invID and ix.inventory and ix.inventory.instances then
            local inv = ix.inventory.instances[item.invID]
            if inv then
                inv.w = cleanNumber(item.invWidth, 1) or inv.w or 1
                inv.h = cleanNumber(item.invHeight, 1) or inv.h or 1
            end
        end
        if item.SetData and type(item.SetData) == "function" then
            if item.weight ~= nil then item:SetData("weight", item.weight) end
        end
    end

    function ix.itemforge.ResyncInstancesForTemplate(uid)
        if not uid or not ix.item or not ix.item.instances then return end
        -- Keys in ix.itemforge.templates use RegisterTemplate normalization (spaces -> _).
        uid = string.gsub(tostring(uid), "%s+", "_")

        local template = ix.itemforge.templates and ix.itemforge.templates[uid]
        if not template then return end

        local function normItemUid(it)
            if not it or not it.uniqueID then return "" end
            return string.gsub(tostring(it.uniqueID), "%s+", "_")
        end

        for _, item in pairs(ix.item.instances) do
            if item then
                local nInst = normItemUid(item)
                local nFt = item.forgeTemplate and normItemUid(item.forgeTemplate) or ""
                if nInst == uid or nFt == uid then
                    resyncInstanceProperties(item, template)
                    resyncInstanceFunctions(item, template)
                end
            end
        end
    end
end

-- Re-register any templates that reference a given function id.
-- This is used when a forge function is renamed/edited/deleted so
-- existing item definitions pick up the change.
function ix.itemforge.RebuildTemplatesUsingFunction(funcId)
    if not funcId or not ix.itemforge.templates then return end
    funcId = tostring(funcId)

    for _, t in pairs(ix.itemforge.templates) do
        local attached = t.attachedFunctions or {}

        for _, entry in ipairs(attached) do
            local fid = tostring(entry.functionId or entry.id or "")

            if fid == funcId then
                if SERVER then
                    ix.itemforge.RegisterTemplate(t)
                else
                    ix.itemforge.RegisterTemplateClient(t)
                end

                break
            end
        end
    end
end

-- Re-register all forge templates (used client-side when the full
-- functions table is synced so button labels/icons stay in sync).
function ix.itemforge.RebuildAllTemplates()
    if not ix.itemforge.templates then return end

    for _, t in pairs(ix.itemforge.templates) do
        if t and t.uniqueID then
            if SERVER then
                ix.itemforge.RegisterTemplate(t)
                if ix.itemforge.SyncTemplateToClients then
                    ix.itemforge.SyncTemplateToClients(t)
                end
            else
                ix.itemforge.RegisterTemplateClient(t)
            end
        end
    end
end

-- Apply material, submaterial table, and color to an entity (world, icon render, preview).
-- Submaterial keys are indices (number); values are material paths. Submaterial overrides material per index.
function ix.itemforge.ApplyMaterialSubmaterialColor(ent, material, submaterial, color)
    if not IsValid(ent) then return end
    if isstring(material) and material ~= "" then ent:SetMaterial(material) end
    if istable(submaterial) then
        for k, v in pairs(submaterial) do
            local idx = tonumber(k)
            if idx ~= nil and idx >= 0 and isstring(v) and v ~= "" then
                ent:SetSubMaterial(idx, v)
            end
        end
    end
    if isfunction(IsColor) and IsColor(color) then
        ent:SetColor(Color(color.r, color.g, color.b, 255))
    elseif istable(color) and (color.r ~= nil or color[1] ~= nil) then
        local r = color.r ~= nil and color.r or color[1] or 255
        local g = color.g ~= nil and color.g or color[2] or 255
        local b = color.b ~= nil and color.b or color[3] or 255
        local a = color.a ~= nil and color.a or color[4] or 255
        ent:SetColor(Color(r, g, b, a))
    end
end

-- apply template data to a registered ITEM (server or client)
local function applyTemplateToItem(ITEM, t)
    normalizeTemplateBaseFields(t)
    -- Reset inherited-function wrappers so re-applying a template doesn't nest wrappers.
    if ix.itemforge.UnwrapInheritedStackConsumeHooks then
        ix.itemforge.UnwrapInheritedStackConsumeHooks(ITEM)
    end

    -- Preserve gameplay functionality by wrapping existing functions instead of overwriting them.
    if ITEM._forgeOldGetWeight == nil then
        ITEM._forgeOldGetWeight = ITEM.GetWeight
    end
    if ITEM._forgeOldOnInstanced == nil then
        ITEM._forgeOldOnInstanced = ITEM.OnInstanced
    end
    if ITEM._forgeOldGetQuality == nil then
        ITEM._forgeOldGetQuality = ITEM.GetQuality
    end
    local oldGetWeight = ITEM._forgeOldGetWeight
    local oldOnInstanced = ITEM._forgeOldOnInstanced
    local oldGetQuality = ITEM._forgeOldGetQuality

    ITEM.name = t.name or "Unnamed"
    ITEM.description = t.description or ""
    ITEM.model = t.model or "models/props_junk/popcan01a.mdl"
    ITEM.skin = t.skin or 0
    ITEM.bodygroup = istable(t.bodygroup) and t.bodygroup or nil
    ITEM.material = isstring(t.material) and t.material ~= "" and t.material or nil
    ITEM.submaterial = istable(t.submaterial) and t.submaterial or nil
    ITEM.color = istable(t.color) and t.color or nil
    ITEM.wholescale = tonumber(t.wholescale)
    ITEM.xscale = tonumber(t.xscale)
    ITEM.yscale = tonumber(t.yscale)
    ITEM.zscale = tonumber(t.zscale)
    ITEM.width = t.width and tonumber(t.width) or 1
    ITEM.height = t.height and tonumber(t.height) or 1
    -- weight must be number or nil so other plugins (e.g. weight) can compare/display safely
    -- Only override ITEM.weight when the template explicitly provides a weight.
    if t.weight ~= nil then
        ITEM.weight = tonumber(t.weight) or nil
    end

    -- SF2e combat fields (required for forged weapons/armor)
    if t.sfCombat ~= nil then ITEM.sfCombat = t.sfCombat and true or false end
    if t.sfCategory ~= nil then ITEM.sfCategory = t.sfCategory end
    if t.sfGroup ~= nil then ITEM.sfGroup = t.sfGroup end
    if t.sfDamage ~= nil then ITEM.sfDamage = t.sfDamage end
    if t.sfDamageType ~= nil then ITEM.sfDamageType = t.sfDamageType end
    if t.sfTraits ~= nil then ITEM.sfTraits = istable(t.sfTraits) and t.sfTraits or {} end
    if t.sfRange ~= nil then ITEM.sfRange = tonumber(t.sfRange) end
    if t.sfReload ~= nil then ITEM.sfReload = tonumber(t.sfReload) end
    if t.sfBulk ~= nil then ITEM.sfBulk = tonumber(t.sfBulk) end
    if t.sfHands ~= nil then ITEM.sfHands = tonumber(t.sfHands) end
    if t.sfMelee ~= nil then ITEM.sfMelee = t.sfMelee and true or false end
    if t.sfMagazine ~= nil then ITEM.sfMagazine = tonumber(t.sfMagazine) end
    if t.sfExpend ~= nil then ITEM.sfExpend = tonumber(t.sfExpend) end
    if t.sfAreaExpend ~= nil then ITEM.sfAreaExpend = tonumber(t.sfAreaExpend) end
    if t.sfGrenade ~= nil then ITEM.sfGrenade = t.sfGrenade and true or false end
    if t.sfBayonet ~= nil then ITEM.sfBayonet = t.sfBayonet and true or false end
    if t.sfBurstRadius ~= nil then ITEM.sfBurstRadius = tonumber(t.sfBurstRadius) end
    if t.sfReach ~= nil then ITEM.sfReach = tonumber(t.sfReach) end
    if t.sfBayonetDamage ~= nil then ITEM.sfBayonetDamage = t.sfBayonetDamage end
    if t.sfBayonetDamageType ~= nil then ITEM.sfBayonetDamageType = t.sfBayonetDamageType end
    if t.sfHardness ~= nil then ITEM.sfHardness = tonumber(t.sfHardness) end
    if t.sfArmorCategory ~= nil then ITEM.sfArmorCategory = t.sfArmorCategory end
    if t.sfAcBonus ~= nil then ITEM.sfAcBonus = tonumber(t.sfAcBonus) end
    if t.sfDexCap ~= nil then ITEM.sfDexCap = tonumber(t.sfDexCap) end
    if t.sfCheckPenalty ~= nil then ITEM.sfCheckPenalty = tonumber(t.sfCheckPenalty) end
    if t.sfSpeedPenalty ~= nil then ITEM.sfSpeedPenalty = tonumber(t.sfSpeedPenalty) end
    if t.sfStrength ~= nil then
        local rpg = ix.haven and ix.haven.rpg
        if (rpg and rpg.NormalizeSfStrengthRequirement) then
            ITEM.sfStrength = rpg.NormalizeSfStrengthRequirement(t.sfStrength)
        else
            ITEM.sfStrength = tonumber(t.sfStrength)
        end
    end
    if t.sfDamageBonus ~= nil then ITEM.sfDamageBonus = tonumber(t.sfDamageBonus) end
    if t.sfAttackBonus ~= nil then ITEM.sfAttackBonus = tonumber(t.sfAttackBonus) end
    if t.sfSpeedBonus ~= nil then ITEM.sfSpeedBonus = tonumber(t.sfSpeedBonus) end
    -- Broken / incomplete forged weapons: quiet 0d0 bludgeoning placeholder instead of ErrorNoHalt.
    if ITEM.isWeapon and ITEM.sfCombat ~= false then
        if not ITEM.sfCategory or ITEM.sfCategory == "" then
            ITEM.sfCategory = "advanced"
        end

        if not ITEM.sfDamage or ITEM.sfDamage == "" then
            ITEM.sfDamage = "0d0"
        end

        if not ITEM.sfDamageType or ITEM.sfDamageType == "" then
            ITEM.sfDamageType = "bludgeoning"
        end
    end
    do
        local rpg = ix.haven and ix.haven.rpg
        if (rpg and rpg.EnsureItemSfFields) then
            rpg.EnsureItemSfFields(ITEM)
        end
    end
    -- Wrap GetWeight: if template provides weight, use it; otherwise defer to schema logic.
    -- Unit weight only — SetupStackBehavior multiplies by stack count for all stackables.
    ITEM._ixforgeStackWeightUnitGet = nil
    ITEM._ixforgeStackWeightSavedGetWeight = nil
    ITEM._ixforgeStackWeightWrapped = false
    ITEM.GetWeight = function(self)
        local uw = nil
        if t.weight ~= nil then
            local tw = tonumber(t.weight) or nil
            uw = (tw ~= nil and tw ~= "") and tonumber(tw) or nil
        elseif oldGetWeight and type(oldGetWeight) == "function" then
            local w = oldGetWeight(self)
            uw = (w ~= nil and w ~= "") and tonumber(w) or nil
        else
            local w = self.GetData and self:GetData("weight", nil) or self.weight
            uw = (w ~= nil and w ~= "") and tonumber(w) or nil
        end
        if uw == nil then return nil end
        return uw
    end
    ITEM.price = t.price or 0
    ITEM.category = t.category or "Miscellaneous"
    ITEM.flag = t.flag
    ITEM.quality = t.quality
    applyTemplateBaseFields(ITEM, t)
    -- Resolve quality for tooltips / UI: per-instance data.quality overrides template ITEM.quality
    -- (preserveExisting schema items metatable-mask instance data if we only read self.quality).
    ITEM.GetQuality = function(self)
        local q = nil
        if self.GetData and type(self.GetData) == "function" then
            q = self:GetData("quality", nil)
        end
        if (q == nil or q == "") and istable(self.data) then
            q = self.data.quality
        end
        if q ~= nil and q ~= "" then
            return tostring(q)
        end
        local rq = rawget(self, "quality")
        if rq ~= nil and rq ~= "" then
            return tostring(rq)
        end
        if oldGetQuality and type(oldGetQuality) == "function" then
            local oq = oldGetQuality(self)
            if oq ~= nil and oq ~= "" then
                return oq
            end
        end
        return t.quality
    end
    -- Apply per-instance quality overrides from item.data.quality.
    -- Inventory:Add passes `data` into ix.item.Instance -> item.data,
    -- and ix.item.Instance calls OnInstanced(index,x,y,item).
    -- Wrap OnInstanced: run original schema behavior first, then apply per-instance quality override.
    ITEM.OnInstanced = function(self, index, x, y, inst)
        if oldOnInstanced and type(oldOnInstanced) == "function" then
            oldOnInstanced(self, index, x, y, inst)
        end
        local q = nil
        if self.GetData and type(self.GetData) == "function" then
            q = self:GetData("quality", nil)
        elseif self.data then
            q = self.data.quality
        end
        if q ~= nil and q ~= "" then
            self.quality = tostring(q)
        end
        if ix.itemforge and ix.itemforge.ItemDefUsesStackSystem and ix.itemforge.ItemDefUsesStackSystem(t) and self.SetData then
            local countKey = ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(t) or (ix.itemforge.STACK_DATA_KEY or "stack")
            local countValue = self:GetData(countKey, nil)
            local defaultCount = ix.itemforge.GetDefaultCountForItem and ix.itemforge.GetDefaultCountForItem(t) or 1

            if countValue == nil then
                -- Ammo containers start empty by default; stored ammo is runtime-loaded.
                if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(t) then
                    self:SetData(countKey, 0)
                else
                    self:SetData(countKey, defaultCount)
                end
            else
                local n = tonumber(countValue)
                if not n or n < 0 then
                    if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(t) then
                        self:SetData(countKey, 0)
                    else
                        self:SetData(countKey, defaultCount)
                    end
                end
            end
        end
    end
    ITEM.iconCam = t.iconCam
    ITEM.exRender = true -- use Helix icon rendering with iconCam for correct alignment/rotation
    ITEM.isForgeItem = true
    ITEM.uniqueID = t.uniqueID
    ITEM.forgeTemplate = t
    -- Keep framework's drop/take (lowercase), but fully own which forge
    -- functions are attached so removing modules/etc. actually clears
    -- old actions instead of leaving stale ones.
    ITEM.functions = ITEM.functions or {}
    -- Remove previously added forge functions.
    if ITEM._forgeFnKeys then
        for _, key in ipairs(ITEM._forgeFnKeys) do
            ITEM.functions[key] = nil
        end
    end
    ITEM._forgeFnKeys = {}
    -- Add current forge functions from this template.
    for k, v in pairs(t.functions or {}) do
        ITEM.functions[k] = v
        ITEM._forgeFnKeys[#ITEM._forgeFnKeys + 1] = k
    end

    if ix.itemforge.SetupStackBehavior then
        ix.itemforge.SetupStackBehavior(ITEM, t)
    end

    if t.base == "base_ammo" and ix.itemforge.ApplyAmmoBaseBehavior then
        ix.itemforge.ApplyAmmoBaseBehavior(ITEM)
    elseif t.base == "base_ammo_pack" and ix.itemforge.ApplyAmmoPackBehavior then
        ix.itemforge.ApplyAmmoPackBehavior(ITEM)
    elseif t.base == "base_ammocan" and ix.itemforge.ApplyAmmoContainerBehavior then
        ix.itemforge.ApplyAmmoContainerBehavior(ITEM)
    end

    -- Per-instance notes (data.notes) are appended below normal description.
    -- This is runtime-only instance metadata and does not alter template description.
    if ITEM._forgeNotesWrapped and ITEM._forgeNotesBaseGetDescription then
        ITEM.GetDescription = ITEM._forgeNotesBaseGetDescription
    end
    ITEM._forgeNotesBaseGetDescription = ITEM.GetDescription
    ITEM._forgeNotesWrapped = true
    local baseGetDescription = ITEM._forgeNotesBaseGetDescription
    ITEM.GetDescription = function(self, ...)
        local desc = nil
        if baseGetDescription and type(baseGetDescription) == "function" then
            desc = baseGetDescription(self, ...)
        end
        if desc == nil then
            desc = self.description or ""
        end
        desc = tostring(desc or "")

        local notes = nil
        if self.GetData and type(self.GetData) == "function" then
            notes = self:GetData("notes", nil)
        elseif self.data then
            notes = self.data.notes
        end
        if notes == nil then
            notes = rawget(self, "notes")
        end
        notes = isstring(notes) and notes:Trim() or tostring(notes or ""):Trim()
        if notes == "" then
            return desc
        end

        if desc == "" then
            return "Notes: " .. notes
        end

        return desc .. "\n\nNotes: " .. notes
    end

    -- Copied schema actions (Eat, etc.) return true = remove slot. For stackable forge items, honor stackconsumedonuse.
    if ix.itemforge.WrapInheritedStackConsumeHooks then
        ix.itemforge.WrapInheritedStackConsumeHooks(ITEM)
    end

    if ix.itemforge.ApplyHardcodedWorldHooks then
        ix.itemforge.ApplyHardcodedWorldHooks(ITEM, t)
    end

    if SERVER and ix.itemforge.SetupForgeLanguageTutorBehavior then
        ix.itemforge.SetupForgeLanguageTutorBehavior(ITEM, t)
    end

    if ix.itemforge.InjectPersonalizeFunction then
        ix.itemforge.InjectPersonalizeFunction(ITEM)
    end

    -- After notes wrap so customDescription still wins on world/inventory tooltips.
    if ix.itemforge.InjectPersonalizeDescription then
        ix.itemforge.InjectPersonalizeDescription(ITEM)
    end
end

-- register one template into ix.item.list (server or client)
function ix.itemforge.RegisterTemplate(t)
    if not t or not t.uniqueID then return end
    normalizeTemplateBaseFields(t)
    local uid = string.gsub(tostring(t.uniqueID), "%s+", "_")
    t.uniqueID = uid
    ensureAmmoTemplateSafeForRegister(t, uid)
    local targetBase = t.base and t.base ~= "" and tostring(t.base) or FORGE_BASE

    -- Migration/auto-detect:
    -- If this template doesn't specify preserveExisting but an item with the same uid already exists,
    -- assume it was indexed from an existing schema item and patch in-place.
    if t.preserveExisting == nil and ix.item and ix.item.list and ix.item.list[uid] and ix.item.list[uid].isForgeItem ~= true then
        t.preserveExisting = true
    end

    if t.preserveExisting == true and ix.item and ix.item.list and ix.item.list[uid] then
        local existing = ix.item.list[uid]
        if existing.base and existing.base ~= targetBase then
            t.preserveExisting = false
        end
    end

    -- Preserve existing schema-defined gameplay functions by patching in-place.
    if t.preserveExisting == true and ix.item and ix.item.list and ix.item.list[uid] then
        t.functions = buildFullTemplateFunctions(t, false)
        applyTemplateToItem(ix.item.list[uid], t)
        if SERVER and ix.itemforge.ResyncInstancesForTemplate then
            ix.itemforge.ResyncInstancesForTemplate(uid)
        end
        return
    end

    -- When copying from a weapon, keep the weapon item base (not base_forge_item) so Equip/Give use the right SWEP.
    if t.copiedFrom and t.copiedFrom ~= "" and ix.item and ix.item.list then
        local src = ix.item.list[t.copiedFrom]
        if src and src.isWeapon then
            local wantBase = src.base or "base_weapons"
            if getBase(wantBase) and (not t.base or t.base == "" or t.base == FORGE_BASE) then
                t.base = wantBase
            end
        end
    end

    local baseID = t.base and t.base ~= "" and t.base or FORGE_BASE
    if not getBase(baseID) then
        -- Fallback to the forge base so item registration doesn't hard-fail.
        baseID = FORGE_BASE
    end
    if not getBase(baseID) then
        ErrorNoHalt("[ItemForge] Base " .. tostring(baseID) .. " not found. Is items/base/sh_forge_item.lua loaded?\n")
        return
    end
    if ix.item and ix.item.list and ix.item.list[uid] and ix.item.list[uid].isForgeItem == true and ix.item.list[uid].base ~= baseID then
        ix.item.list[uid] = nil
    end
    local funcs = buildFullTemplateFunctions(t, false)
    t.functions = funcs
    local ITEM = registerForgeItem(uid, baseID)
    if not ITEM then return end
    if t.copiedFrom and t.copiedFrom ~= "" and tostring(t.copiedFrom) ~= uid then
        ix.itemforge.ApplyCopiedItemBehavior(ITEM, t.copiedFrom)
    end
    applyTemplateToItem(ITEM, t)
    -- base_weapons defaults class to weapon_pistol on the metatable; override from the real source weapon.
    if t.copiedFrom and t.copiedFrom ~= "" and tostring(t.copiedFrom) ~= uid and ix.item and ix.item.list then
        local src = ix.item.list[t.copiedFrom]
        if src and src.isWeapon then
            if src.class then ITEM.class = src.class end
            if src.weaponCategory then ITEM.weaponCategory = src.weaponCategory end
            ITEM.isWeapon = true
            if src.isGrenade ~= nil then ITEM.isGrenade = src.isGrenade end
        end
    end
    ITEM.width = t.width and tonumber(t.width) or 1
    ITEM.height = t.height and tonumber(t.height) or 1

    -- Also update any already-spawned instances on the server so newly
    -- added/removed forge functions work immediately.
    if SERVER and ix.itemforge.ResyncInstancesForTemplate then
        ix.itemforge.ResyncInstancesForTemplate(uid)
    end
end

-- client-side register (same but no RunFunction - that's server only)
--- Register a forge template on the client, skipping work when content hash is unchanged.
-- Critical for retry/reconnect: warm disk hydrate must not re-apply thousands of defs.
-- @return boolean true if registration ran
function ix.itemforge.EnsureTemplateRegisteredClient(t, opts)
    if not CLIENT or not t then
        return false
    end

    opts = istable(opts) and opts or {}
    normalizeTemplateBaseFields(t)

    local uid = string.gsub(tostring(t.uniqueID or ""), "%s+", "_")

    if uid == "" then
        return false
    end

    t.uniqueID = uid
    ix.itemforge._clientTemplateHash = ix.itemforge._clientTemplateHash or {}

    -- Prefer caller-provided index/merkle hash — re-hashing thousands of templates freezes reconnects.
    local hash = opts.knownHash and tostring(opts.knownHash) or ""

    if hash == "" and ix.itemforge.HashForgeValue then
        hash = tostring(ix.itemforge.HashForgeValue(t) or "")
    end

    local existing = ix.item and ix.item.list and ix.item.list[uid]
    local already = existing and existing.isForgeItem == true
        and existing._ixForgeStub != true
        and ix.itemforge._clientTemplateHash[uid] ~= nil
        and hash ~= ""
        and ix.itemforge._clientTemplateHash[uid] == hash

    if already and opts.force != true then
        ix.itemforge.templates = ix.itemforge.templates or {}
        ix.itemforge.templates[uid] = t
        return false
    end

    ix.itemforge.RegisterTemplateClient(t)

    if hash ~= "" then
        ix.itemforge._clientTemplateHash[uid] = hash
    end

    return true
end

function ix.itemforge.RegisterTemplateClient(t)
    if not t or not t.uniqueID then return end
    normalizeTemplateBaseFields(t)
    local uid = string.gsub(tostring(t.uniqueID), "%s+", "_")
    t.uniqueID = uid
    ensureAmmoTemplateSafeForRegister(t, uid)
    local targetBase = t.base and t.base ~= "" and tostring(t.base) or FORGE_BASE

    -- Migration/auto-detect on client.
    if t.preserveExisting == nil and ix.item and ix.item.list and ix.item.list[uid] and ix.item.list[uid].isForgeItem ~= true then
        t.preserveExisting = true
    end

    if t.preserveExisting == true and ix.item and ix.item.list and ix.item.list[uid] then
        local existing = ix.item.list[uid]
        if existing.base and existing.base ~= targetBase then
            t.preserveExisting = false
        end
    end

    -- Preserve existing schema-defined functionality by patching in-place.
    if t.preserveExisting == true and ix.item and ix.item.list and ix.item.list[uid] then
        t.functions = buildFullTemplateFunctions(t, true)
        applyTemplateToItem(ix.item.list[uid], t)

        if ix.itemforge.ResyncClientInstancesForTemplate then
            ix.itemforge.ResyncClientInstancesForTemplate(uid)
        end

        return
    end

    if t.copiedFrom and t.copiedFrom ~= "" and ix.item and ix.item.list then
        local src = ix.item.list[t.copiedFrom]
        if src and src.isWeapon then
            local wantBase = src.base or "base_weapons"
            if getBase(wantBase) and (not t.base or t.base == "" or t.base == FORGE_BASE) then
                t.base = wantBase
            end
        end
    end

    local baseID = t.base and t.base ~= "" and t.base or FORGE_BASE
    if not getBase(baseID) then
        baseID = FORGE_BASE
    end
    if not getBase(baseID) then return end
    if ix.item and ix.item.list and ix.item.list[uid] and ix.item.list[uid]._ixForgeStub then
        ix.item.list[uid] = nil
    end
    if ix.item and ix.item.list and ix.item.list[uid] and ix.item.list[uid].isForgeItem == true and ix.item.list[uid].base ~= baseID then
        ix.item.list[uid] = nil
    end
    local funcs = buildFullTemplateFunctions(t, true)
    t.functions = funcs
    local ITEM = registerForgeItem(uid, baseID)
    if not ITEM then return end
    if t.copiedFrom and t.copiedFrom ~= "" and tostring(t.copiedFrom) ~= uid then
        ix.itemforge.ApplyCopiedItemBehavior(ITEM, t.copiedFrom)
    end
    applyTemplateToItem(ITEM, t)
    if t.copiedFrom and t.copiedFrom ~= "" and tostring(t.copiedFrom) ~= uid and ix.item and ix.item.list then
        local src = ix.item.list[t.copiedFrom]
        if src and src.isWeapon then
            if src.class then ITEM.class = src.class end
            if src.weaponCategory then ITEM.weaponCategory = src.weaponCategory end
            ITEM.isWeapon = true
            if src.isGrenade ~= nil then ITEM.isGrenade = src.isGrenade end
        end
    end
    ITEM.width = t.width and tonumber(t.width) or 1
    ITEM.height = t.height and tonumber(t.height) or 1

    if ix.itemforge.ResyncClientInstancesForTemplate then
        ix.itemforge.ResyncClientInstancesForTemplate(uid)
    end
end

-- Legacy data/ file load (fallback when DB unavailable, or client unused path).
function ix.itemforge._LoadTemplatesFromDisk()
    ix.itemforge.templates = ix.itemforge.templates or {}
    if file.Exists(FILE_TEMPLATES, "DATA") then
        local js = file.Read(FILE_TEMPLATES, "DATA")
        if js then
            local ok, data = pcall(util.JSONToTable, js)
            if ok and data then
                for uid, t in pairs(data) do
                    t.weight = tonumber(t.weight) or nil
                    ix.itemforge.templates[tostring(uid)] = t
                end
            end
        end
    end
end

-- load all templates from data (client / tools only; server uses database in sv_itemforge_storage)
function ix.itemforge.LoadTemplates()
    if SERVER then return end
    ix.itemforge._LoadTemplatesFromDisk()
end

function ix.itemforge.SaveTemplates()
    if not ix.itemforge.templates then return end
    if ix.itemforge.InvalidateForgeCacheTree then
        ix.itemforge.InvalidateForgeCacheTree()
    end
    if SERVER and ix.itemforge.PersistTemplates then
        ix.itemforge.PersistTemplates()
        return
    end
    file.Write(FILE_TEMPLATES, util.TableToJSON(ix.itemforge.templates))
end

-- save one template (add or update)
function ix.itemforge.SaveTemplate(t)
    ix.itemforge.templates = ix.itemforge.templates or {}
    local uid = t.uniqueID and string.gsub(tostring(t.uniqueID), "%s+", "_") or nil
    if not uid or uid == "" then return end
    t.uniqueID = uid
    normalizeTemplateBaseFields(t)

    -- Keep description within cap using UTF-8-safe helpers first (GMod provides string.utf8*).
    do
        local maxC = ix.itemforge.GetTemplateDescriptionMaxChars and ix.itemforge.GetTemplateDescriptionMaxChars() or 8192
        if isstring(t.description) and maxC > 0 then
            local text = t.description
            local utf8len = (string and string.utf8len) or (utf8 and utf8.len)
            local utf8sub = (string and string.utf8sub) or (utf8 and utf8.sub)
            local len = utf8len and utf8len(text) or #text
            if len and len > maxC then
                t.description = utf8sub and utf8sub(text, 1, maxC) or string.sub(text, 1, maxC)
            end
        end
    end

    -- Persist preserveExisting across editor saves. The editor doesn't always send it,
    -- so inherit from the existing stored template or from the currently registered item's forgeTemplate.
    if t.preserveExisting == nil then
        local prev = ix.itemforge.templates and ix.itemforge.templates[uid]
        if prev and prev.preserveExisting ~= nil then
            t.preserveExisting = prev.preserveExisting
        else
            local itm = ix.item and ix.item.list and ix.item.list[uid]
            local ft = itm and itm.forgeTemplate
            if ft and ft.preserveExisting ~= nil then
                t.preserveExisting = ft.preserveExisting
            end
        end
    end

    do
        local existing = ix.item and ix.item.list and ix.item.list[uid]
        local targetBase = t.base and t.base ~= "" and tostring(t.base) or FORGE_BASE
        if t.preserveExisting == true and existing and existing.base and existing.base ~= targetBase then
            t.preserveExisting = false
        end
    end

    -- Keep copy lineage when re-saving from editor without resending copiedFrom.
    if t.copiedFrom == nil then
        local prev = ix.itemforge.templates and ix.itemforge.templates[uid]
        if prev and prev.copiedFrom ~= nil and prev.copiedFrom ~= "" then
            t.copiedFrom = prev.copiedFrom
        end
    end

    t.weight = tonumber(t.weight) or nil
    t.spawnfullstack = cleanBool(t.spawnfullstack)
    if t.spawnfullstack == nil then
        local prev = ix.itemforge.templates and ix.itemforge.templates[uid]
        if prev and prev.spawnfullstack ~= nil then
            t.spawnfullstack = cleanBool(prev.spawnfullstack)
        end
    end
    -- Editor may omit hardcodedModules on older builds; keep previous library entry.
    if t.hardcodedModules == nil then
        local prev = ix.itemforge.templates and ix.itemforge.templates[uid]
        if prev and istable(prev.hardcodedModules) then
            t.hardcodedModules = prev.hardcodedModules
        else
            t.hardcodedModules = {}
        end
    end
    -- Editor may omit weapon metadata; keep SWEP linkage for weapon copies.
    do
        local prev = ix.itemforge.templates and ix.itemforge.templates[uid]
        if prev then
            if targetBase ~= "base_ammocan" then
                if t.ammoType == nil and prev.ammoType ~= nil then t.ammoType = prev.ammoType end
                if t.ammo == nil and prev.ammo ~= nil then t.ammo = prev.ammo end
            else
                t.ammoType = nil
                t.ammo = nil
            end
            if t.ammoAmount == nil and prev.ammoAmount ~= nil then t.ammoAmount = prev.ammoAmount end
            if t.ammoSound == nil and prev.ammoSound ~= nil then t.ammoSound = prev.ammoSound end
            if t.weaponClass == nil and prev.weaponClass ~= nil then t.weaponClass = prev.weaponClass end
            if t.weaponCategory == nil and prev.weaponCategory ~= nil then t.weaponCategory = prev.weaponCategory end
            if t.isWeapon == nil and prev.isWeapon ~= nil then t.isWeapon = prev.isWeapon end
            if t.isGrenade == nil and prev.isGrenade ~= nil then t.isGrenade = prev.isGrenade end
            if (t.base == nil or t.base == "") and prev.base then t.base = prev.base end
        end
    end
    normalizeTemplateBaseFields(t)
    ensureAmmoTemplateSafeForRegister(t, uid)
    ix.itemforge.templates[uid] = t
    ix.itemforge.SaveTemplates()
    ix.itemforge.RegisterTemplate(t)
    if SERVER and ix.itemforge.RefreshHardcodedWorldEntitiesForTemplate then
        ix.itemforge.RefreshHardcodedWorldEntitiesForTemplate(uid)
    end
end

-- delete = remove from templates, add to backup, unregister
function ix.itemforge.DeleteTemplate(uid)
    uid = tostring(uid)
    local t = ix.itemforge.templates and ix.itemforge.templates[uid]
    if not t then return end
    ix.itemforge.backup = ix.itemforge.backup or {}
    t.deletedAt = os.time()
    ix.itemforge.backup[uid] = t
    ix.itemforge.templates[uid] = nil
    ix.itemforge.SaveTemplates()
    ix.itemforge.SaveBackup()
    if ix.item.list and ix.item.list[uid] then
        -- For preserved (indexed) templates, do not remove the original schema item.
        if t.preserveExisting ~= true then
            ix.item.list[uid] = nil
        end
    end
end

function ix.itemforge._LoadBackupFromDisk()
    ix.itemforge.backup = ix.itemforge.backup or {}
    if file.Exists(FILE_BACKUP, "DATA") then
        local js = file.Read(FILE_BACKUP, "DATA")
        if js then
            local ok, data = pcall(util.JSONToTable, js)
            if ok and data then
                for uid, t in pairs(data) do
                    t.weight = tonumber(t.weight) or nil
                    ix.itemforge.backup[tostring(uid)] = t
                end
            end
        end
    end
end

-- backup load/save
function ix.itemforge.LoadBackup()
    if SERVER then return end
    ix.itemforge._LoadBackupFromDisk()
end

function ix.itemforge.SaveBackup()
    if not ix.itemforge.backup then return end
    if ix.itemforge.InvalidateForgeCacheTree then
        ix.itemforge.InvalidateForgeCacheTree()
    end
    if SERVER and ix.itemforge.PersistBackup then
        ix.itemforge.PersistBackup()
        return
    end
    file.Write(FILE_BACKUP, util.TableToJSON(ix.itemforge.backup))
end

-- restore from backup
function ix.itemforge.RestoreFromBackup(uid)
    uid = tostring(uid)
    local t = ix.itemforge.backup and ix.itemforge.backup[uid]
    if not t then return end
    t.deletedAt = nil
    ix.itemforge.templates = ix.itemforge.templates or {}
    ix.itemforge.templates[uid] = t
    ix.itemforge.backup[uid] = nil
    ix.itemforge.SaveTemplates()
    ix.itemforge.SaveBackup()
    ix.itemforge.RegisterTemplate(t)
    local ruid = string.gsub(tostring(t.uniqueID or uid), "%s+", "_")
    if SERVER and ix.itemforge.RefreshHardcodedWorldEntitiesForTemplate then
        ix.itemforge.RefreshHardcodedWorldEntitiesForTemplate(ruid)
    end
end

-- permanent delete from backup
function ix.itemforge.PermanentDeleteFromBackup(uid)
    uid = tostring(uid)
    if ix.itemforge.backup then
        ix.itemforge.backup[uid] = nil
        ix.itemforge.SaveBackup()
    end
end

-- sync to clients (server only)
if SERVER then
    util.AddNetworkString("ixItemForgeSyncTemplate")
    util.AddNetworkString("ixItemForgeSyncDelete")
    util.AddNetworkString("ixItemForgeSyncRestore")
    util.AddNetworkString("ixItemForgeSyncBackupList")
    util.AddNetworkString("ixItemForgeSyncQualities")
    util.AddNetworkString("ixItemForgeSyncFunctions")
    util.AddNetworkString("ixItemForgeSyncTableChunk")

    local function ixforgeTemplateSendSize(send)
        return ix.itemforge.EstimateTableNetBytes(send)
    end

    local function forgeTemplateNetBudget()
        return ix.itemforge.GetForgeNetPayloadBudget()
    end

    local function stripTemplateForNet(t)
        local send = {}
        if type(t) == "table" then
            for k, v in pairs(t) do
                if type(v) ~= "function" then
                    send[k] = v
                end
            end
            send.functions = nil
        else
            send = t
        end
        return send
    end

    local function ixforgeTableJsonSize(tbl)
        return ix.itemforge.EstimateTableNetBytes(tbl)
    end

    --- Large backup / qualities / functions tables: one net.WriteTable per broadcast can overflow the reliable buffer.
    local function broadcastForgeTableChunked(mode, fullTable, smallNetName)
        fullTable = fullTable or {}
        local tableBudget = forgeTemplateNetBudget()
        if ixforgeTableJsonSize(fullTable) <= tableBudget then
            ix.itemforge.SendToNetReadyClients(function(ply)
                net.Start(smallNetName)
                net.WriteTable(fullTable)
                net.Send(ply)
            end)
            return
        end
        local chunks = ix.itemforge.SplitMapForNet(fullTable, tableBudget, ixforgeTableJsonSize)
        local chunkDelay = ix.itemforge.GetForgeStreamDelay("aux")
        for idx, ch in ipairs(chunks) do
            timer.Simple((idx - 1) * chunkDelay, function()
                ix.itemforge.SendToNetReadyClients(function(ply)
                    net.Start("ixItemForgeSyncTableChunk")
                    net.WriteUInt(mode, 8)
                    net.WriteBool(idx > 1)
                    net.WriteBool(idx == #chunks)
                    net.WriteTable(ch)
                    net.Send(ply)
                end)
            end)
        end
    end

    --- One net message per ready player, staggered, so a single huge template never hits everyone's reliable buffer at once.
    local function broadcastTemplateTableStaggered(netName, uid, send)
        local n = 0
        for _, ply in ipairs(player.GetAll()) do
            if (!IsValid(ply) or !ix.itemforge.IsClientNetReady(ply)) then
                continue
            end

            n = n + 1
            local delay = (n - 1) * 0.04
            timer.Simple(delay, function()
                if not IsValid(ply) or !ix.itemforge.IsClientNetReady(ply) then return end
                net.Start(netName)
                if uid and uid ~= "" then
                    net.WriteString(uid)
                end
                net.WriteTable(send)
                net.Send(ply)
            end)
        end
    end

    function ix.itemforge.SyncTemplateToClients(t)
        local send = stripTemplateForNet(t)
        if ixforgeTemplateSendSize(send) > forgeTemplateNetBudget() then
            broadcastTemplateTableStaggered("ixItemForgeSyncTemplate", nil, send)
            return
        end
        ix.itemforge.SendToNetReadyClients(function(ply)
            net.Start("ixItemForgeSyncTemplate")
            net.WriteTable(send)
            net.Send(ply)
        end)
    end

    function ix.itemforge.SyncDeleteToClients(uid)
        ix.itemforge.SendToNetReadyClients(function(ply)
            net.Start("ixItemForgeSyncDelete")
            net.WriteString(uid)
            net.Send(ply)
        end)
    end

    function ix.itemforge.SyncRestoreToClients(uid)
        local t = ix.itemforge.templates and ix.itemforge.templates[uid]
        if not t then return end
        local send = stripTemplateForNet(t)
        if ixforgeTemplateSendSize(send) > forgeTemplateNetBudget() then
            broadcastTemplateTableStaggered("ixItemForgeSyncRestore", uid, send)
            return
        end
        ix.itemforge.SendToNetReadyClients(function(ply)
            net.Start("ixItemForgeSyncRestore")
            net.WriteString(uid)
            net.WriteTable(send)
            net.Send(ply)
        end)
    end

    function ix.itemforge.SyncBackupListToClients()
        broadcastForgeTableChunked(1, ix.itemforge.backup or {}, "ixItemForgeSyncBackupList")
    end

    function ix.itemforge.SyncQualitiesToClients()
        broadcastForgeTableChunked(2, ix.itemforge.qualities or {}, "ixItemForgeSyncQualities")
    end

    function ix.itemforge.SyncFunctionsToClients()
        broadcastForgeTableChunked(3, ix.itemforge.functions or {}, "ixItemForgeSyncFunctions")
    end
end