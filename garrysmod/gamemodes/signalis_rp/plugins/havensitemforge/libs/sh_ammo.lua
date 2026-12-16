ix.itemforge = ix.itemforge or {}

-- Per-round projectile mass (kg) for dynamic weight when ITEM.weight is packaging-only.
-- Canonical caliber IDs match game.AddAmmoType / SWEP.Primary.Ammo; legacy keys kept for older saves.
local DEFAULT_BULLET_WEIGHTS = {
    pistol = 0.005,
    ["357"] = 0.009,
    smg1 = 0.005,
    ar2 = 0.006,
    buckshot = 0.04,
    sniperround = 0.012,
    xbowbolt = 0.08,
    rpg_round = 0.8,
    grenade = 0.35,
    smg1_grenade = 0.25,
    -- Canonical (weapon / item ammo field)
    ["8x22mm"] = 0.004,
    ["10x20mm"] = 0.005,
    ["12x41mmsr"] = 0.007,
    ["665x35mm"] = 0.0105,
    ["762x51mm"] = 0.012,
    ["185x70mmflechette"] = 0.038,
    ["185x70mmbuckshot"] = 0.042,
    ["185x70mmslug"] = 0.045,
    ["185x70mmsabotslug"] = 0.044,
    ["185x70mmdragonsbreath"] = 0.04,
    ["185x70mmexplosiveslug"] = 0.055,
    ["185x70mmhollowpointslug"] = 0.044,
    ["265x80mml"] = 0.075,
    ["265x100mmhe"] = 0.095,
    ["44x537mmheat"] = 0.65,
    ["16x80mm"] = 0.045,
    ["16x80mmapfsds"] = 0.048,
    ["16x80mmheiap"] = 0.052,
    ["16x80mmslug"] = 0.05,
    -- Legacy aliases
    ammo10mm = 0.005,
    ammo12mm = 0.007,
    ammo127x108mm = 0.02,
    ammo762mmr = 0.012,
    ammo762mm = 0.012,
    ammo762x51mm = 0.012,
    ammo8mm = 0.004,
    ammolaser = 0.002,
    ammotype41 = 0.006,
    ammostun = 0.03,
    ammoflare = 0.075,
    flechette12g = 0.038,
    nitro16mm = 0.045,
    idontknow = 0.004,
    ["26.5x100mm"] = 0.095,
    ["26.5x100mmhe"] = 0.095,
}

local STACK_KEYS = {
    "stack",
    "quantity",
    "count",
    "amount",
}

local function normalizeBool(v, default)
    if v == nil then return default end
    if v == true or v == false then return v end
    if v == 1 or v == "1" or v == "true" then return true end
    if v == 0 or v == "0" or v == "false" then return false end
    return default
end

function ix.itemforge.NormalizeAmmoType(ammoType)
    ammoType = tostring(ammoType or ""):Trim()
    if ammoType == "" then return nil end
    return string.lower(ammoType)
end

-- Human-readable labels for UI (ammo cans, tooltips). Keys are normalized engine ammo names.
-- Mirrors ARC9 uplp localization where applicable; extend via ix.itemforge.AMMO_TYPE_DISPLAY_NAMES.
ix.itemforge.AMMO_TYPE_DISPLAY_NAMES = ix.itemforge.AMMO_TYPE_DISPLAY_NAMES or {}
do
    local defaults = {
        ["8x22mm"] = "8×22mm",
        ["10x20mm"] = "10×20mm",
        ["12x41mmsr"] = "12×41mm Semi-Rimmed",
        ["665x35mm"] = "6.65×35mm",
        ["762x51mm"] = "7.62×51mm",
        ["16x80mm"] = "16×80mm FMJ",
        ["16x80mmapfsds"] = "16×80mm APFSDS",
        ["16x80mmheiap"] = "16×80mm HEIAP",
        ["16x80mmslug"] = "16×80mm Slug",
        ["185x70mmflechette"] = "18.5×70mm Flechette",
        ["185x70mmbuckshot"] = "18.5×70mm Buckshot",
        ["185x70mmdragonsbreath"] = "18.5×70mm Drachenatem",
        ["185x70mmexplosiveslug"] = "18.5×70mm Explosive Slug",
        ["185x70mmhollowpointslug"] = "18.5×70mm Hollowpoint Slug",
        ["185x70mmsabotslug"] = "18.5×70mm Sabot Slug",
        ["185x70mmslug"] = "18.5×70mm Slug",
        ["265x80mml"] = "26.5×80mm Leucht",
        ["265x100mmhe"] = "26.5×100mm HE",
        ["44x537mmheat"] = "44×537mm HEAT",
        -- Legacy / other engine names players might stash in cans
        ["nitro16mm"] = "16×80mm FMJ",
        ["ammo8mm"] = "8×22mm",
        ["ammo10mm"] = "10×20mm",
        ["ammo12mm"] = "12×41mm Semi-Rimmed",
        ["ammo762mm"] = "7.62×51mm",
        ["ammo762x51mm"] = "7.62×51mm",
        ["ammoflare"] = "26.5×80mm Leucht",
        ["flechette12g"] = "18.5×70mm Flechette",
        ["ammolaser"] = "Mining laser cell",
        ["ammostun"] = "Stun baton cell",
        ["ammotype41"] = "7.62×39mm (Type 41)",
        ["ammo357"] = ".357 Magnum",
    }
    for k, v in pairs(defaults) do
        if ix.itemforge.AMMO_TYPE_DISPLAY_NAMES[k] == nil then
            ix.itemforge.AMMO_TYPE_DISPLAY_NAMES[k] = v
        end
    end
end

function ix.itemforge.GetAmmoTypeDisplayLabel(ammoType)
    local key = ix.itemforge.NormalizeAmmoType(ammoType)
    if not key then
        return "unassigned"
    end
    local label = ix.itemforge.AMMO_TYPE_DISPLAY_NAMES[key]
    if isstring(label) and label ~= "" then
        return label
    end
    return key
end

local function getItemBaseID(itemTable)
    if not istable(itemTable) then return nil end

    local baseID = rawget(itemTable, "base")
    if isstring(baseID) and baseID ~= "" then
        return baseID
    end

    if type(itemTable.GetBase) == "function" then
        local ok, value = pcall(itemTable.GetBase, itemTable)
        if ok and isstring(value) and value ~= "" then
            return value
        end
    end

    local mt = getmetatable(itemTable)
    local idx = mt and mt.__index
    if istable(idx) and idx ~= itemTable then
        return getItemBaseID(idx)
    end

    return nil
end

function ix.itemforge.IsAmmoPackDef(itemTable)
    if not istable(itemTable) then return false end
    if getItemBaseID(itemTable) == "base_ammo_pack" then
        return true
    end
    return ix.itemforge.IsAmmoSealedPack and ix.itemforge.IsAmmoSealedPack(itemTable) or false
end

function ix.itemforge.IsAmmoItemDef(itemTable)
    if not istable(itemTable) then return false end
    -- Sealed packs are not loose round stacks (no Load / stack overlays).
    if ix.itemforge.IsAmmoPackDef(itemTable) then
        return false
    end

    local baseID = getItemBaseID(itemTable)
    if baseID == "base_ammo" then
        return true
    end

    local ammoType = rawget(itemTable, "ammoType")
    if ammoType == nil or ammoType == "" then
        ammoType = rawget(itemTable, "ammo")
    end

    local amount = rawget(itemTable, "ammoAmount")
    local limit = rawget(itemTable, "stacklimit")

    return ix.itemforge.NormalizeAmmoType(ammoType) ~= nil and (tonumber(amount) ~= nil or tonumber(limit) ~= nil)
end

function ix.itemforge.IsAmmoContainerDef(itemTable)
    if not istable(itemTable) then return false end
    return getItemBaseID(itemTable) == "base_ammocan"
end

function ix.itemforge.IsAmmoCountItemDef(itemTable)
    return ix.itemforge.IsAmmoItemDef(itemTable)
        or ix.itemforge.IsAmmoContainerDef(itemTable)
        or ix.itemforge.IsAmmoPackDef(itemTable)
end

function ix.itemforge.GetAmmoType(itemTable)
    if not istable(itemTable) then return nil end
    local ammoType = rawget(itemTable, "ammoType")
    if ammoType == nil or ammoType == "" then
        ammoType = rawget(itemTable, "ammo")
    end
    if ammoType == nil or ammoType == "" then
        ammoType = itemTable.ammoType or itemTable.ammo
    end
    return ix.itemforge.NormalizeAmmoType(ammoType)
end

function ix.itemforge.GetAmmoContainerCapacity(itemTable)
    if not istable(itemTable) then return 0 end
    local cap = tonumber(itemTable.ammoCapacity)
    if cap == nil then
        cap = tonumber(itemTable.ammoAmount)
    end
    cap = math.floor(cap or 0)
    if cap < 0 then cap = 0 end
    return cap
end

-- How many rounds an ammo can holds for a given caliber size (base capacity × size mult).
-- Unknown/empty type uses multiplier 1 (base capacity). Does not truncate existing overfill.
function ix.itemforge.GetAmmoContainerCapacityMultiplier(ammoTypeOrSize)
    local sizeTag = ammoTypeOrSize
    if isstring(ammoTypeOrSize) and ammoTypeOrSize ~= "" then
        local lower = string.lower(ammoTypeOrSize)
        if ix.itemforge.AMMO_SIZES and ix.itemforge.AMMO_SIZES[lower] then
            sizeTag = lower
        elseif ix.itemforge.GetAmmoSizeTag then
            sizeTag = ix.itemforge.GetAmmoSizeTag(ammoTypeOrSize)
        end
    elseif istable(ammoTypeOrSize) then
        sizeTag = ix.itemforge.GetAmmoSizeTag and ix.itemforge.GetAmmoSizeTag(ammoTypeOrSize)
    end

    local sizeDef = sizeTag and ix.itemforge.AMMO_SIZES and ix.itemforge.AMMO_SIZES[sizeTag]
    local mult = sizeDef and tonumber(sizeDef.canMult)
    if mult == nil then
        mult = 1
    end
    if mult < 0 then mult = 0 end
    return mult
end

function ix.itemforge.GetAmmoContainerEffectiveCapacity(itemTable, ammoType)
    local base = ix.itemforge.GetAmmoContainerCapacity(itemTable)
    if base <= 0 then return 0 end
    local mult = ix.itemforge.GetAmmoContainerCapacityMultiplier(ammoType)
    return math.max(math.floor(base * mult), 0)
end

-- Remaining room that can still be added. Over-capacity loads yield 0 (never negative / never truncate).
function ix.itemforge.GetAmmoContainerFreeSpace(itemInst, itemTable, ammoType)
    itemTable = itemTable or itemInst
    local current = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
    if ammoType == nil or ammoType == "" then
        ammoType = ix.itemforge.GetStoredAmmoType(itemInst, itemTable)
    end
    local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity(itemTable, ammoType)
    return math.max(capacity - current, 0)
end

function ix.itemforge.GetAmmoContainerBulletWeightMultiplier(itemTable)
    local mul = tonumber(itemTable and itemTable.bulletWeightMultiplier)
    if mul == nil then
        mul = tonumber(itemTable and itemTable.bulletweightmultiplier)
    end
    mul = mul or 1
    if mul < 0 then mul = 0 end
    return mul
end

function ix.itemforge.ShouldKeepEmptyAmmoContainer(itemTable)
    if not ix.itemforge.IsAmmoContainerDef(itemTable) then return false end
    return normalizeBool(itemTable.keepempty, true)
end

function ix.itemforge.GetStoredAmmoType(itemInst, itemTable)
    itemTable = itemTable or itemInst
    if not ix.itemforge.IsAmmoContainerDef(itemTable) then
        local stored = nil

        if itemInst and itemInst.GetData and type(itemInst.GetData) == "function" then
            stored = itemInst:GetData("storedAmmoType", nil)

            if stored == nil or stored == "" then
                stored = itemInst:GetData("ammoType", nil)
            end

            if stored == nil or stored == "" then
                stored = itemInst:GetData("ammo", nil)
            end
        elseif itemInst and itemInst.data then
            stored = itemInst.data.storedAmmoType or itemInst.data.ammoType or itemInst.data.ammo
        end

        stored = ix.itemforge.NormalizeAmmoType(stored)
        return stored or ix.itemforge.GetAmmoType(itemTable)
    end

    local rounds = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
    local stored = nil

    if itemInst and itemInst.GetData and type(itemInst.GetData) == "function" then
        stored = itemInst:GetData("storedAmmoType", nil)
    elseif itemInst and itemInst.data then
        stored = itemInst.data.storedAmmoType
    end

    stored = ix.itemforge.NormalizeAmmoType(stored)
    if stored and rounds > 0 then
        return stored
    end

    -- For ammo containers, type is runtime-only state tracked on the instance.
    -- Do not fall back to template/item defaults here.
    return nil
end

function ix.itemforge.GetAmmoStackLimit(itemTable)
    if not istable(itemTable) then return 1 end

    -- Resolve packaging from size tags / multipliers directly.
    -- Do not call GetAmmoPackCapacity here: that can fall back into this function.
    local pack = rawget(itemTable, "ammoPack") or itemTable.ammoPack
    if pack ~= nil and pack ~= "" and ix.itemforge.GetAmmoLooseStackLimit then
        local loose = ix.itemforge.GetAmmoLooseStackLimit(itemTable)
        local boxMult = math.max(math.floor(tonumber(ix.itemforge.AMMO_PACK_BOX_MULT) or 5), 1)
        local cartonMult = math.max(math.floor(tonumber(ix.itemforge.AMMO_PACK_CARTON_MULT) or 5), 1)
        pack = string.lower(tostring(pack))
        if pack == "box" then
            return math.min(math.floor(loose * boxMult), 999999)
        end
        if pack == "carton" then
            return math.min(math.floor(loose * boxMult * cartonMult), 999999)
        end
        if pack == "loose" then
            return math.min(math.floor(loose), 999999)
        end
    end

    local limit = tonumber(itemTable.stacklimit)
    if not limit or limit < 1 then
        limit = tonumber(itemTable.ammoAmount)
    end

    limit = math.floor(tonumber(limit) or 1)
    if limit < 1 then limit = 1 end
    return math.min(limit, 999999)
end

function ix.itemforge.GetAmmoLoadMax(itemTable)
    if not istable(itemTable) then return nil end

    local candidates = {
        itemTable.maxAmmo,
        itemTable.maxammo,
        itemTable.ammoLoadMax,
        itemTable.loadmaxammo,
        itemTable.maxLoad,
        itemTable.maxload,
    }

    for _, value in ipairs(candidates) do
        value = tonumber(value)
        if value and value >= 0 then
            return math.floor(value)
        end
    end

    return nil
end

function ix.itemforge.GetAmmoBulletWeight(itemTable, ammoType)
    if istable(itemTable) then
        local custom = tonumber(itemTable.bulletweight)
        if custom and custom >= 0 then
            return custom
        end
    end

    ammoType = ix.itemforge.NormalizeAmmoType(ammoType or ix.itemforge.GetAmmoType(itemTable))
    if not ammoType then return 0 end

    local explicit = DEFAULT_BULLET_WEIGHTS[ammoType]
    if explicit ~= nil then
        return explicit
    end

    if ammoType:find("12g", 1, true) or ammoType:find("shot", 1, true) then return 0.04 end
    if ammoType:find("127", 1, true) or ammoType:find("50", 1, true) then return 0.02 end
    if ammoType:find("762", 1, true) then return 0.012 end
    if ammoType:find("357", 1, true) then return 0.009 end
    if ammoType:find("12mm", 1, true) then return 0.007 end
    if ammoType:find("10mm", 1, true) then return 0.005 end
    if ammoType:find("8mm", 1, true) then return 0.004 end
    if ammoType:find("laser", 1, true) then return 0.002 end

    return 0
end

function ix.itemforge.ShouldKeepEmptyAmmoItem(itemTable)
    if not ix.itemforge.IsAmmoItemDef(itemTable) then return false end
    if normalizeBool(itemTable.keepempty, false) == true then return true end
    if normalizeBool(itemTable.bulkcontainer, false) == true then return true end
    if normalizeBool(itemTable.isAmmoCanister, false) == true then return true end
    return false
end

function ix.itemforge.GetItemCountDataKey(itemTable)
    if ix.itemforge.IsAmmoCountItemDef(itemTable) then
        return "rounds"
    end

    return ix.itemforge.STACK_DATA_KEY or "stack"
end

function ix.itemforge.ItemDefUsesStackSystem(itemTable)
    if not istable(itemTable) then return false end
    -- Sealed boxes/cartons hold rounds but are not stackable inventory piles.
    if ix.itemforge.IsAmmoSealedPack and ix.itemforge.IsAmmoSealedPack(itemTable) then
        return false
    end
    -- Ammo cans track rounds in item data; never treat them as mergeable stacks.
    -- (Stack-merge would Remove() one can while only bumping "stack", deleting thousands of rounds.)
    if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(itemTable) then
        return false
    end
    if ix.itemforge.IsAmmoCountItemDef(itemTable) then return true end
    return itemTable.stackable == true or itemTable.stackable == "true" or tonumber(itemTable.stackable) == 1
end

function ix.itemforge.GetDefaultSpawnToFullStack(itemTable)
    if not ix.itemforge.ItemDefUsesStackSystem(itemTable) then return false end
    -- Ammo cans/crates stay empty until filled; never spawn pre-filled as "unassigned".
    if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(itemTable) then
        return false
    end
    return normalizeBool(itemTable.spawnfullstack, true)
end

function ix.itemforge.GetDefaultCountForItem(itemTable)
    if not ix.itemforge.ItemDefUsesStackSystem(itemTable) then return 1 end
    if ix.itemforge.IsAmmoItemDef(itemTable) then
        return ix.itemforge.GetAmmoStackLimit(itemTable)
    end
    if ix.itemforge.IsAmmoContainerDef(itemTable) then
        return ix.itemforge.GetAmmoContainerCapacity(itemTable)
    end

    local limit = tonumber(itemTable.stacklimit)
    limit = math.floor(limit or 1)
    if limit < 1 then limit = 1 end
    return math.min(limit, 999999)
end

function ix.itemforge.CopyItemData(data)
    if not istable(data) then return {} end

    local copy = {}
    for k, v in pairs(data) do
        copy[k] = v
    end

    return copy
end

local EXTRA_AMMO_COUNT_KEYS = {
    "rounds",
    "mags_ammo",
    "magsAmmo",
    "ammoCount",
    "ammocount",
    "ammo_count",
    "roundCount",
    "roundcount",
    "round_count",
    "loadedRounds",
    "loadedrounds",
    "loaded_rounds",
    "loadedAmmo",
    "loadedammo",
    "loaded_ammo",
    "magCount",
    "magcount",
    "mag_count",
    "magazine",
    "magazineCount",
    "magazinecount",
    "magazine_count",
    "clip",
    "clip1",
    "bullets",
    "count",
    "amount",
}

function ix.itemforge.GetExplicitAmmoRoundCount(itemTable, data, includeLegacy)
    local def = itemTable
    if not def or not ix.itemforge.IsAmmoItemDef(def) then
        return nil
    end

    local out = istable(data) and data or {}
    local key = ix.itemforge.GetItemCountDataKey(def)
    local candidates = {
        out.rounds,
        out[key],
    }

    for _, extraKey in ipairs(EXTRA_AMMO_COUNT_KEYS) do
        candidates[#candidates + 1] = out[extraKey]
    end

    if includeLegacy then
        for _, legacyKey in ipairs(STACK_KEYS) do
            candidates[#candidates + 1] = out[legacyKey]
        end
    end

    for _, value in ipairs(candidates) do
        local n = tonumber(value)
        if n ~= nil then
            return math.max(math.floor(n), 0)
        end
    end

    return nil
end

function ix.itemforge.PrepareStackSpawnData(uniqueID, data, options)
    local def = ix.item and ix.item.list and ix.item.list[uniqueID]
    if not def then
        return data
    end

    local out = ix.itemforge.CopyItemData(data)
    local opts = istable(options) and options or {}
    local allowFullStack = opts.allowFullStack == true
    local preserveExplicitCount = out._ixforgePreserveCount == true
    out._ixforgePreserveCount = nil
    local key = ix.itemforge.GetItemCountDataKey(def)

    -- Never auto-fill ammo containers on spawn (avoids "full of unassigned").
    if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(def) then
        if out[key] == nil and out.rounds == nil then
            out.rounds = 0
        end
        out.storedAmmoType = out.storedAmmoType or nil
        return out
    end

    local legacyCount = nil

    if not preserveExplicitCount and out[key] == nil then
        local hasLegacyCount = false
        for _, legacyKey in ipairs(STACK_KEYS) do
            if out[legacyKey] ~= nil then
                hasLegacyCount = true
                legacyCount = out[legacyKey]
                break
            end
        end

        if not hasLegacyCount and allowFullStack and ix.itemforge.GetDefaultSpawnToFullStack(def) then
            out[key] = ix.itemforge.GetDefaultCountForItem(def)
        end
    end

    if ix.itemforge.IsAmmoItemDef(def) then
        local explicitRounds = ix.itemforge.GetExplicitAmmoRoundCount(def, out, true)
        if explicitRounds ~= nil then
            out.rounds = explicitRounds
        elseif allowFullStack and ix.itemforge.GetDefaultSpawnToFullStack(def) then
            out.rounds = ix.itemforge.GetDefaultCountForItem(def)
        end

        if out.rounds ~= nil and out.rounds < 0 then
            out.rounds = 0
        end
    end

    return out
end

function ix.itemforge.ResolveAmmoSpawnUniqueID(uniqueID, data, options)
    local def = ix.item and ix.item.list and ix.item.list[uniqueID]
    if not def or not ix.itemforge.IsAmmoItemDef(def) then
        return uniqueID
    end

    local opts = istable(options) and options or {}
    if opts.allowFullStack == true then
        return uniqueID
    end

    local explicitRounds = ix.itemforge.GetExplicitAmmoRoundCount(def, data, true)

    if explicitRounds == nil then
        return uniqueID
    end

    explicitRounds = math.max(math.floor(explicitRounds), 0)
    local ammoType = ix.itemforge.GetAmmoType(def)
    if not ammoType then
        return uniqueID
    end

    local plan = ix.itemforge.BuildAmmoDenominationPlan(ix.itemforge.GetAmmoItemDefinitions(ammoType), explicitRounds)
    if not istable(plan) or #plan ~= 1 then
        return uniqueID
    end

    local entry = plan[1]
    if not entry or math.floor(tonumber(entry.rounds) or 0) ~= explicitRounds then
        return uniqueID
    end

    return entry.uniqueID or uniqueID
end

function ix.itemforge.GetItemRoundCount(itemInst, itemTable)
    itemTable = itemTable or (itemInst and itemInst.uniqueID and ix.item.list and ix.item.list[itemInst.uniqueID]) or itemTable
    if not ix.itemforge.IsAmmoCountItemDef(itemTable) then return nil end

    local rounds

    if itemInst and itemInst.GetData and type(itemInst.GetData) == "function" then
        rounds = itemInst:GetData("rounds", nil)
    elseif itemInst and itemInst.data then
        rounds = itemInst.data.rounds
    end

    rounds = tonumber(rounds)
    if rounds == nil then
        if ix.itemforge.IsAmmoContainerDef(itemTable) then
            rounds = 0
        elseif ix.itemforge.IsAmmoPackDef(itemTable) then
            rounds = ix.itemforge.GetAmmoPackCapacity and ix.itemforge.GetAmmoPackCapacity(itemTable) or (tonumber(itemTable.ammoAmount) or 1)
        elseif ix.itemforge.GetDefaultSpawnToFullStack and ix.itemforge.GetDefaultSpawnToFullStack(itemTable) then
            rounds = ix.itemforge.GetDefaultCountForItem and ix.itemforge.GetDefaultCountForItem(itemTable) or ix.itemforge.GetAmmoStackLimit(itemTable)
        else
            rounds = 1
        end
    end

    rounds = math.floor(rounds or 0)
    if rounds < 0 then rounds = 0 end
    return rounds
end

function ix.itemforge.GetAmmoPackDescription(itemInst, itemTable)
    itemTable = itemTable or itemInst
    return tostring(itemTable and itemTable.description or "")
end

function ix.itemforge.GetAmmoDescription(itemInst, itemTable)
    itemTable = itemTable or itemInst
    if ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(itemTable) then
        return ix.itemforge.GetAmmoPackDescription(itemInst, itemTable)
    end

    local rounds = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
    local description = itemTable and itemTable.description or ""

    if isstring(description) and description:find("%s", 1, true) then
        return Format(description, rounds)
    end

    return tostring(description or "") .. "\nRounds: " .. tostring(rounds)
end

function ix.itemforge.GetAmmoContainerDescription(itemInst, itemTable)
    itemTable = itemTable or itemInst
    local rounds = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
    local ammoType = ix.itemforge.GetStoredAmmoType(itemInst, itemTable)
    local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity
        and ix.itemforge.GetAmmoContainerEffectiveCapacity(itemTable, ammoType)
        or ix.itemforge.GetAmmoContainerCapacity(itemTable)
    local ammoLabel
    if rounds <= 0 then
        ammoLabel = "empty"
        rounds = 0
    elseif ammoType then
        ammoLabel = ix.itemforge.GetAmmoTypeDisplayLabel(ammoType)
    else
        ammoLabel = "unknown"
    end
    local description = tostring(itemTable and itemTable.description or "")

    if description:find("%%s") then
        local ok, formatted = pcall(string.format, description, ammoLabel, rounds, capacity)
        if ok and isstring(formatted) then
            return formatted
        end
    end

    return string.format("Ammo: %s\nStored: %s/%s", ammoLabel, rounds, capacity)
end

function ix.itemforge.GetAmmoItemWeight(itemInst, itemTable)
    itemTable = itemTable or itemInst
    local containerWeight = tonumber(itemTable and itemTable.weight or 0) or 0
    local ammoType = ix.itemforge.GetStoredAmmoType(itemInst, itemTable)
    local bulletWeight = ix.itemforge.GetAmmoBulletWeight(itemTable, ammoType) or 0
    if ix.itemforge.IsAmmoContainerDef(itemTable) then
        bulletWeight = bulletWeight * ix.itemforge.GetAmmoContainerBulletWeightMultiplier(itemTable)
    end
    local rounds = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
    if ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(itemTable) then
        rounds = ix.itemforge.GetAmmoPackCapacity and ix.itemforge.GetAmmoPackCapacity(itemTable) or rounds
    end
    local total = containerWeight + rounds * bulletWeight

    -- Sealed box/carton: weight is a function of unit bullet mass (with pack savings).
    if ix.itemforge.GetAmmoPackWeightMultiplier and ix.itemforge.IsAmmoSealedPack and ix.itemforge.IsAmmoSealedPack(itemTable) then
        local packRounds = ix.itemforge.GetAmmoPackCapacity and ix.itemforge.GetAmmoPackCapacity(itemTable) or rounds
        return packRounds * bulletWeight * ix.itemforge.GetAmmoPackWeightMultiplier(itemTable)
    end

    if ix.itemforge.GetAmmoPackWeightMultiplier and rawget(itemTable, "ammoPack") then
        return total * ix.itemforge.GetAmmoPackWeightMultiplier(itemTable)
    end

    return total
end

function ix.itemforge.ApplyAmmoBaseBehavior(ITEM)
    if not istable(ITEM) then return end
    -- Sealed boxes/cartons use ApplyAmmoPackBehavior (base_ammo_pack).
    if ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(ITEM) then
        if ix.itemforge.ApplyAmmoPackBehavior then
            ix.itemforge.ApplyAmmoPackBehavior(ITEM)
        end
        return
    end
    if not ix.itemforge.IsAmmoItemDef(ITEM) then return end

    local oldOnInstanced = rawget(ITEM, "OnInstanced")

    ITEM.spawnfullstack = ITEM.spawnfullstack ~= false
    ITEM.ammo = ix.itemforge.GetAmmoType(ITEM) or "pistol"
    ITEM.ammoType = ITEM.ammo
    ITEM.stacklimit = ix.itemforge.GetAmmoStackLimit(ITEM)
    ITEM.ammoAmount = ITEM.stacklimit
    if ITEM.ammoPack == nil then
        ITEM.ammoPack = "loose"
    end

    ITEM.GetDescription = function(self)
        return ix.itemforge.GetAmmoDescription(self, ITEM)
    end

    ITEM.GetWeight = function(self)
        return ix.itemforge.GetAmmoItemWeight(self, ITEM)
    end

    ITEM.GetModel = function(self)
        if ix.itemforge.GetAmmoLooseModel and (ITEM.singleModel or ITEM.stackModel) then
            return ix.itemforge.GetAmmoLooseModel(self, ITEM) or self.model or ITEM.model
        end
        return self.model or ITEM.model
    end

    ITEM.functions = ITEM.functions or {}
    ITEM.functions.use = {
        name = "Load",
        tip = "useTip",
        icon = "icon16/add.png",
        _isForgeFunction = true,
        _ixforgeAmmoLoad = true,
        OnCanRun = function(item)
            if ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(ITEM) then
                return false
            end
            return true
        end,
        OnRun = function(item)
            local client = item.player
            if not IsValid(client) then return false end

            local rounds = ix.itemforge.GetItemRoundCount(item, ITEM) or 0
            if rounds <= 0 then
                if SERVER and not ix.itemforge.ShouldKeepEmptyAmmoItem(ITEM) then
                    return true
                end

                return false
            end

            local ammoType = ix.itemforge.GetAmmoType(ITEM)
            if not ammoType then return false end

            local loadMax = ix.itemforge.GetAmmoLoadMax(ITEM)
            local toGive = rounds

            if loadMax ~= nil then
                local reserve = client:GetAmmoCount(ammoType)
                local allowed = math.max(loadMax - reserve, 0)
                toGive = math.min(toGive, allowed)
            end

            if toGive <= 0 then
                return false
            end

            local given = client:GiveAmmo(toGive, ammoType, true)
            given = math.floor(tonumber(given) or 0)
            if given <= 0 then
                return false
            end

            client:EmitSound(item.ammoSound or item.useSound or "items/ammo_pickup.wav", 110)

            if given >= rounds then
                return true
            end

            if SERVER and item.SetData then
                local remaining = rounds - given
                local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
                item:SetData("rounds", remaining, recv)
            end

            return false
        end,
    }

    ITEM.functions.consolidate = {
        name = "Consolidate",
        tip = "Convert this ammo into the next larger denomination and pull in matching rounds.",
        icon = "icon16/arrow_up.png",
        _isForgeFunction = true,
        _ixforgeAmmoConsolidate = true,
        OnCanRun = function(item)
            if not ix.itemforge.IsAmmoItemDef(ITEM) then return false end
            return ix.itemforge.GetAmmoConsolidationTarget(item, ITEM) ~= nil
        end,
        OnRun = function(item)
            if CLIENT then return false end

            local invID = item.invID
            local inv = ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)])
            if not inv then return false end

            local targetDef = ix.itemforge.GetAmmoConsolidationTarget(item, ITEM)
            if not targetDef then return false end

            local ammoType = ix.itemforge.GetAmmoType(ITEM)
            local quality = ix.itemforge.GetInstanceQualityId(item)
            local targetRounds = ix.itemforge.GetItemRoundCount(item, ITEM) or 0
            local donors = {}

            for _, other in pairs(inv:GetItems() or {}) do
                if other ~= item then
                    local otherDef = ix.item.list[other.uniqueID]
                    if otherDef and ix.itemforge.IsAmmoItemDef(otherDef) and ix.itemforge.GetAmmoType(otherDef) == ammoType then
                        local otherQuality = ix.itemforge.GetInstanceQualityId(other)
                        if otherQuality == quality then
                            donors[#donors + 1] = {
                                item = other,
                                rounds = ix.itemforge.GetItemRoundCount(other, otherDef) or 0,
                                limit = ix.itemforge.GetAmmoStackLimit(otherDef),
                            }
                        end
                    end
                end
            end

            table.sort(donors, function(a, b)
                if a.rounds == b.rounds then
                    return a.limit < b.limit
                end

                return a.rounds < b.rounds
            end)

            for _, donor in ipairs(donors) do
                if targetRounds >= targetDef.limit then break end
                if donor.rounds > 0 then
                    local take = math.min(donor.rounds, targetDef.limit - targetRounds)
                    donor.taken = take
                    targetRounds = targetRounds + take
                end
            end

            if targetRounds <= 0 then return false end
            if targetDef.uniqueID == item.uniqueID and targetRounds <= (ix.itemforge.GetItemRoundCount(item, ITEM) or 0) then
                return false
            end

            local data = {
                rounds = targetRounds,
                _ixforgePreserveCount = true,
            }
            if quality ~= "" then
                data.quality = quality
            end

            local replacingSelf = targetDef.uniqueID == item.uniqueID
            local x, y = true, true

            if not replacingSelf then
                x, y = inv:Add(targetDef.uniqueID, 1, data)
                if x == false then
                    if item.player and item.player.Notify then
                        item.player:Notify("No room for the consolidated ammo item.")
                    end
                    return false
                end
            end

            for _, donor in ipairs(donors) do
                local taken = math.floor(tonumber(donor.taken) or 0)
                if taken > 0 and donor.item and donor.item.SetData then
                    local left = math.max(donor.rounds - taken, 0)
                    if left <= 0 and not ix.itemforge.ShouldKeepEmptyAmmoItem(ix.item.list[donor.item.uniqueID]) then
                        donor.item:Remove()
                    else
                        local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(donor.item) or nil
                        donor.item:SetData("rounds", left, recv)
                    end
                end
            end

            if replacingSelf then
                local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
                item:SetData("rounds", targetRounds, recv)
            else
                item:Remove()
            end
            return false
        end,
    }

    -- Loose rounds pack into boxes only (boxes pack into cartons).
    ITEM.functions.PackCarton = nil
    ITEM.functions.Unpack = nil
    ITEM.functions.PackBox = {
        name = "Pack Box",
        tip = "Seal a full loose stack into a box (5 seconds).",
        icon = "icon16/package.png",
        _isForgeFunction = true,
        _ixforgeAmmoPackBox = true,
        OnCanRun = function(item)
            if ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(ITEM) then
                return false
            end
            local ammoType = ix.itemforge.GetAmmoType(ITEM)
            return ammoType and ix.itemforge.GetAmmoPackItemDef and ix.itemforge.GetAmmoPackItemDef(ammoType, "box") ~= nil
        end,
        OnRun = function(item)
            local client = item.player
            if not IsValid(client) then return false end
            if SERVER and ix.itemforge.BeginPackLooseAmmo then
                ix.itemforge.BeginPackLooseAmmo(client, ix.itemforge.GetAmmoType(ITEM), "box")
            end
            return false
        end,
    }

    if ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(ITEM) then
        local name = tostring(ITEM.name or "")
        if not name:find("%(DEPRECATED%)", 1, false) and not name:find("DEPRECATED", 1, true) then
            ITEM.name = name .. " (DEPRECATED)"
        end
        ITEM.category = "DEPRECATED"
        ITEM.ammoDeprecated = true
        ITEM.functions.use = nil
        ITEM.functions.PackBox = nil
        ITEM.functions.PackCarton = nil
        ITEM.functions.consolidate = nil
    end

    ITEM.OnInstanced = function(self, index, x, y, inst)
        if oldOnInstanced and type(oldOnInstanced) == "function" then
            oldOnInstanced(self, index, x, y, inst)
        end

        if not self.SetData then return end

        local rawRounds = self:GetData("rounds", nil)
        local rounds = tonumber(rawRounds)
        if rounds == nil then
            local target = 1
            if ix.itemforge.GetDefaultSpawnToFullStack and ix.itemforge.GetDefaultSpawnToFullStack(ITEM) then
                target = ix.itemforge.GetDefaultCountForItem and ix.itemforge.GetDefaultCountForItem(ITEM) or ITEM.stacklimit or ITEM.ammoAmount or 1
            end
            self:SetData("rounds", math.max(math.floor(tonumber(target) or 1), 0))
        elseif rounds < 0 then
            self:SetData("rounds", 0)
        end
    end

    if ix.ammo and ITEM.ammo and ITEM.ammo ~= "" then
        ix.ammo.Register(ITEM.ammo)
    end

    if ix.itemforge.SetupStackBehavior then
        ix.itemforge.SetupStackBehavior(ITEM, ITEM)
    end

    if ITEM._forgeFnKeys then
        local found = false
        for _, key in ipairs(ITEM._forgeFnKeys) do
            if key == "use" then
                found = true
                break
            end
        end
        if not found then
            ITEM._forgeFnKeys[#ITEM._forgeFnKeys + 1] = "use"
        end

        local foundConsolidate = false
        for _, key in ipairs(ITEM._forgeFnKeys) do
            if key == "Consolidate" then
                foundConsolidate = true
                break
            end
        end
        if not foundConsolidate then
            ITEM._forgeFnKeys[#ITEM._forgeFnKeys + 1] = "Consolidate"
        end

        local foundPackBox = false
        for _, key in ipairs(ITEM._forgeFnKeys) do
            if key == "PackBox" then
                foundPackBox = true
                break
            end
        end
        if not foundPackBox then
            ITEM._forgeFnKeys[#ITEM._forgeFnKeys + 1] = "PackBox"
        end
    end
end

function ix.itemforge.ApplyAmmoPackBehavior(ITEM)
    if not istable(ITEM) then return end

    local oldOnInstanced = rawget(ITEM, "OnInstanced")
    local packTier = ix.itemforge.GetAmmoPackTier and ix.itemforge.GetAmmoPackTier(ITEM) or "box"
    local isBox = packTier == "box"

    ITEM.stackable = false
    ITEM.spawnfullstack = ITEM.spawnfullstack ~= false
    ITEM.ammo = ix.itemforge.GetAmmoType(ITEM) or ITEM.ammo or "pistol"
    ITEM.ammoType = ITEM.ammo
    ITEM.ammoPack = packTier
    ITEM.ammoAmount = ix.itemforge.GetAmmoPackCapacity and ix.itemforge.GetAmmoPackCapacity(ITEM) or tonumber(ITEM.ammoAmount) or 1
    ITEM.stacklimit = nil

    -- Kill Helix ammo overlays / load UI if anything inherited them.
    ITEM.PaintOver = nil
    ITEM.functions = ITEM.functions or {}
    ITEM.functions.use = nil
    ITEM.functions.consolidate = nil
    ITEM.functions.combine = nil
    ITEM.functions.SplitStack = nil
    ITEM.functions.PackBox = nil
    if not isBox then
        ITEM.functions.PackCarton = nil
    end

    ITEM.GetDescription = function(self)
        return ix.itemforge.GetAmmoPackDescription(self, ITEM)
    end

    ITEM.GetWeight = function(self)
        return ix.itemforge.GetAmmoItemWeight(self, ITEM)
    end

    ITEM.functions.Unpack = {
        name = "Unpack",
        tip = isBox and "Open this box into loose rounds (5 seconds)." or "Open this carton into boxes (5 seconds).",
        icon = "icon16/package_go.png",
        _isForgeFunction = true,
        _ixforgeAmmoUnpack = true,
        OnCanRun = function(item)
            return true
        end,
        OnRun = function(item)
            local client = item.player
            if not IsValid(client) then return false end
            if SERVER and ix.itemforge.BeginUnpackAmmoPack then
                ix.itemforge.BeginUnpackAmmoPack(client, item)
            end
            return false
        end,
    }

    if isBox then
        ITEM.functions.PackCarton = {
            name = "Pack Carton",
            tip = "Seal 5 boxes into a carton (5 seconds).",
            icon = "icon16/package_add.png",
            _isForgeFunction = true,
            _ixforgeAmmoPackCarton = true,
            OnCanRun = function(item)
                local ammoType = ix.itemforge.GetAmmoType(ITEM)
                return ammoType and ix.itemforge.GetAmmoPackItemDef and ix.itemforge.GetAmmoPackItemDef(ammoType, "carton") ~= nil
            end,
            OnRun = function(item)
                local client = item.player
                if not IsValid(client) then return false end
                if SERVER and ix.itemforge.BeginPackBoxesIntoCarton then
                    ix.itemforge.BeginPackBoxesIntoCarton(client, ix.itemforge.GetAmmoType(ITEM))
                end
                return false
            end,
        }
    else
        ITEM.functions.PackCarton = nil
    end

    ITEM.OnInstanced = function(self, index, x, y, inst)
        if oldOnInstanced and type(oldOnInstanced) == "function" then
            oldOnInstanced(self, index, x, y, inst)
        end
        if not self.SetData then return end
        local cap = ix.itemforge.GetAmmoPackCapacity and ix.itemforge.GetAmmoPackCapacity(ITEM) or tonumber(ITEM.ammoAmount) or 1
        local rounds = tonumber(self:GetData("rounds", nil))
        if rounds == nil or rounds <= 0 then
            self:SetData("rounds", math.max(math.floor(cap), 1))
        end
    end

    if ix.ammo and ITEM.ammo and ITEM.ammo ~= "" then
        ix.ammo.Register(ITEM.ammo)
    end

    -- Do not SetupStackBehavior: sealed packs must not get stack count overlays.
end
function ix.itemforge.CanAmmoItemsStackTogether(targetDef, draggedDef, targetItem, draggedItem)
    if ix.itemforge.IsAmmoSealedPack and (ix.itemforge.IsAmmoSealedPack(targetDef) or ix.itemforge.IsAmmoSealedPack(draggedDef)) then
        return false
    end
    -- Cans use their own combine (pour rounds in). Never stack-merge can↔can or can↔loose.
    if ix.itemforge.IsAmmoContainerDef and (
        ix.itemforge.IsAmmoContainerDef(targetDef) or ix.itemforge.IsAmmoContainerDef(draggedDef)
    ) then
        return false
    end
    if ix.itemforge.IsDeprecatedAmmoItem and (ix.itemforge.IsDeprecatedAmmoItem(targetDef) or ix.itemforge.IsDeprecatedAmmoItem(draggedDef)) then
        return false
    end

    local targetAmmo = ix.itemforge.GetStoredAmmoType(targetItem, targetDef or targetItem)
    local draggedAmmo = ix.itemforge.GetStoredAmmoType(draggedItem, draggedDef or draggedItem)

    if not targetAmmo or not draggedAmmo then
        return false
    end

    if not targetAmmo or targetAmmo ~= draggedAmmo then
        return false
    end

    return true
end

function ix.itemforge.GetAmmoItemDefinitions(ammoType)
    ammoType = ix.itemforge.NormalizeAmmoType(ammoType)
    if not ammoType or not ix.item or not ix.item.list then return {} end

    local defs = {}
    local hasPackagingLoose = false

    for uniqueID, itemTable in pairs(ix.item.list) do
        if not ix.itemforge.IsAmmoItemDef(itemTable) then
            continue
        end
        if ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(itemTable) then
            continue
        end
        if ix.itemforge.IsAmmoSealedPack and ix.itemforge.IsAmmoSealedPack(itemTable) then
            continue
        end

        local itemAmmoType = ix.itemforge.GetAmmoType(itemTable)
        if itemAmmoType and itemAmmoType == ammoType then
            if rawget(itemTable, "ammoPack") == "loose" or itemTable.ammoPack == "loose" then
                hasPackagingLoose = true
            end
            defs[#defs + 1] = {
                uniqueID = uniqueID,
                itemTable = itemTable,
                ammoType = itemAmmoType,
                limit = ix.itemforge.GetAmmoStackLimit(itemTable),
            }
        end
    end

    -- Once packaging loose SKUs exist for this caliber, ignore leftover legacy mid-size SKUs.
    if hasPackagingLoose then
        local filtered = {}
        for _, entry in ipairs(defs) do
            local pack = entry.itemTable and (rawget(entry.itemTable, "ammoPack") or entry.itemTable.ammoPack)
            if pack == "loose" then
                filtered[#filtered + 1] = entry
            end
        end
        defs = filtered
    end

    table.sort(defs, function(a, b)
        if a.limit == b.limit then
            return tostring(a.uniqueID) < tostring(b.uniqueID)
        end

        return a.limit > b.limit
    end)

    return defs
end

function ix.itemforge.BuildAmmoDenominationPlan(defs, remaining)
    if not istable(defs) or #defs == 0 then return {} end

    local plan = {}
    local remainder = math.max(math.floor(tonumber(remaining) or 0), 0)

    for _, entry in ipairs(defs) do
        if remainder <= 0 then break end

        local fullStacks = math.floor(remainder / entry.limit)
        if fullStacks > 0 then
            for _ = 1, fullStacks do
                plan[#plan + 1] = {
                    uniqueID = entry.uniqueID,
                    ammoType = entry.ammoType,
                    rounds = entry.limit,
                    limit = entry.limit,
                    itemTable = entry.itemTable,
                }
            end
            remainder = remainder - fullStacks * entry.limit
        end
    end

    if remainder > 0 then
        local smallestFit = nil

        for i = #defs, 1, -1 do
            local entry = defs[i]
            if entry.limit >= remainder then
                smallestFit = entry
                break
            end
        end

        smallestFit = smallestFit or defs[#defs]

        plan[#plan + 1] = {
            uniqueID = smallestFit.uniqueID,
            ammoType = smallestFit.ammoType,
            rounds = remainder,
            limit = smallestFit.limit,
            itemTable = smallestFit.itemTable,
        }
    end

    return plan
end

function ix.itemforge.CanAmmoSplitToDifferentDenomination(itemInst, itemTable, amount)
    itemTable = itemTable or itemInst
    if not ix.itemforge.IsAmmoItemDef(itemTable) then return false end

    local ammoType = ix.itemforge.GetAmmoType(itemTable)
    local amt = math.max(math.floor(tonumber(amount) or 0), 0)
    if not ammoType or amt <= 0 then return false end

    local defs = ix.itemforge.GetAmmoItemDefinitions(ammoType)
    local plan = ix.itemforge.BuildAmmoDenominationPlan(defs, amt)
    if not istable(plan) or #plan == 0 then return false end

    if #plan > 1 then
        return true
    end

    local entry = plan[1]
    if not entry then return false end

    return tostring(entry.uniqueID or "") ~= tostring((itemInst and itemInst.uniqueID) or itemTable.uniqueID or "")
end

function ix.itemforge.GetNextHigherAmmoDefinition(itemTable)
    if not istable(itemTable) then return nil end

    local ammoType = ix.itemforge.GetAmmoType(itemTable)
    local defs = ix.itemforge.GetAmmoItemDefinitions(ammoType)
    local currentLimit = ix.itemforge.GetAmmoStackLimit(itemTable)
    for i = #defs, 1, -1 do
        local entry = defs[i]
        if entry.limit > currentLimit then
            return entry
        end
    end

    return nil
end

function ix.itemforge.GetInstanceQualityId(itemInst)
    if not itemInst then return "" end
    if ix.itemforge.ResolveInstanceQualityId then
        return tostring(ix.itemforge.ResolveInstanceQualityId(itemInst) or "")
    end

    local q = nil
    if itemInst.GetData and type(itemInst.GetData) == "function" then
        q = itemInst:GetData("quality", nil)
    end
    if (q == nil or q == "") and itemInst.data and itemInst.data.quality ~= nil then
        q = itemInst.data.quality
    end
    if (q == nil or q == "") then
        q = rawget(itemInst, "quality")
    end

    return q ~= nil and tostring(q) or ""
end

function ix.itemforge.GetAmmoConsolidationTarget(itemInst, itemTable)
    itemTable = itemTable or itemInst
    if not istable(itemTable) then return nil end

    local ammoType = ix.itemforge.GetAmmoType(itemTable)
    if not ammoType then return nil end

    local defs = ix.itemforge.GetAmmoItemDefinitions(ammoType)
    local currentLimit = ix.itemforge.GetAmmoStackLimit(itemTable)
    local currentRounds = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
    local quality = ix.itemforge.GetInstanceQualityId(itemInst)
    local invID = itemInst and itemInst.invID
    local inv = invID and ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)]) or nil
    local hasDonors = false

    if inv and inv.GetItems then
        for _, other in pairs(inv:GetItems() or {}) do
            if other ~= itemInst then
                local otherDef = other and other.uniqueID and ix.item.list and ix.item.list[other.uniqueID] or nil
                if otherDef and ix.itemforge.IsAmmoItemDef(otherDef) and ix.itemforge.GetAmmoType(otherDef) == ammoType then
                    if ix.itemforge.GetInstanceQualityId(other) == quality then
                        local otherRounds = ix.itemforge.GetItemRoundCount(other, otherDef) or 0
                        if otherRounds > 0 then
                            hasDonors = true
                            break
                        end
                    end
                end
            end
        end
    end

    local candidate = nil
    for i = #defs, 1, -1 do
        local entry = defs[i]
        if entry.limit > currentLimit then
            candidate = entry
            break
        end
    end

    if candidate then
        return candidate
    end

    if hasDonors and currentRounds < currentLimit then
        return {
            uniqueID = itemTable.uniqueID or (itemInst and itemInst.uniqueID),
            ammoType = ammoType,
            limit = currentLimit,
            itemTable = itemTable,
        }
    end

    if hasDonors then
        for _, entry in ipairs(defs) do
            if entry.limit == currentLimit and entry.uniqueID ~= (itemTable.uniqueID or (itemInst and itemInst.uniqueID)) then
                return entry
            end
        end
    end

    return nil
end

function ix.itemforge.AddAmmoDenominationPlanToInventory(inventory, plan, quality)
    if not inventory or not istable(plan) then return 0 end

    local added = 0
    for _, entry in ipairs(plan) do
        local rounds = math.max(math.floor(tonumber(entry and entry.rounds) or 0), 0)
        local uniqueID = entry and entry.uniqueID
        if uniqueID and rounds > 0 then
            local data = {
                rounds = rounds,
                _ixforgePreserveCount = true,
            }
            if quality ~= nil and quality ~= "" then
                data.quality = tostring(quality)
            end

            local x, y = inventory:Add(uniqueID, 1, data)
            if x == false then
                break
            end

            added = added + rounds
        end
    end

    return added
end

function ix.itemforge.SpawnAmmoDenominationPlanAtPosition(position, plan, quality)
    if not position or not istable(plan) then return 0 end

    local spawned = 0
    local dropOffsets = {
        Vector(0, 0, 0),
        Vector(16, 0, 0),
        Vector(-16, 0, 0),
        Vector(0, 16, 0),
        Vector(0, -16, 0),
    }

    for index, entry in ipairs(plan) do
        local rounds = math.max(math.floor(tonumber(entry and entry.rounds) or 0), 0)
        local uniqueID = entry and entry.uniqueID

        if uniqueID and rounds > 0 then
            local data = {
                rounds = rounds,
                _ixforgePreserveCount = true,
            }
            if quality ~= nil and quality ~= "" then
                data.quality = tostring(quality)
            end

            local offset = dropOffsets[((index - 1) % #dropOffsets) + 1]
            ix.item.Spawn(uniqueID, position + offset, nil, nil, data)
            spawned = spawned + rounds
        end
    end

    return spawned
end

--- Helix log for ammo-can round changes (unpack / consolidate / pour / admin).
function ix.itemforge.LogAmmoContainerAction(client, action, item, beforeRounds, afterRounds, extra)
    if not SERVER or not ix.log then return end

    beforeRounds = math.max(math.floor(tonumber(beforeRounds) or 0), 0)
    afterRounds = math.max(math.floor(tonumber(afterRounds) or 0), 0)
    action = tostring(action or "unknown")
    extra = istable(extra) and extra or {}

    local itemID = item and (item.id or item.GetID and item:GetID()) or "?"
    local itemName = "?"
    if item then
        if item.GetName and type(item.GetName) == "function" then
            itemName = tostring(item:GetName() or item.name or item.uniqueID or "?")
        else
            itemName = tostring(item.name or item.uniqueID or "?")
        end
    end

    local ammoType = extra.ammoType
    if (ammoType == nil or ammoType == "") and item and ix.itemforge.GetStoredAmmoType then
        ammoType = ix.itemforge.GetStoredAmmoType(item, itemTable or item)
    end
    ammoType = tostring(ammoType or extra.ammoType or "none")

    local detail = tostring(extra.detail or "")
    local delta = afterRounds - beforeRounds

    if IsValid(client) and client:IsPlayer() and ix.log.Add then
        ix.log.Add(client, "ammoContainerAction", action, itemName, itemID, beforeRounds, afterRounds, delta, ammoType, detail)
    elseif ix.log.AddRaw then
        ix.log.AddRaw(string.format(
            "[AmmoContainer] %s on '%s' (#%s): %d -> %d (%+d) type=%s%s",
            action, itemName, tostring(itemID), beforeRounds, afterRounds, delta, ammoType,
            detail ~= "" and (" " .. detail) or ""
        ))
    end
end

function ix.itemforge.UnpackAmmoContainerAmount(item, itemTable, client, requestedAmount)
    if not item or not itemTable or not IsValid(client) then return false, "invalid" end

    local char = client:GetCharacter()
    local inventory = char and char:GetInventory()
    if not inventory then return false, "noinv" end

    local rounds = ix.itemforge.GetItemRoundCount(item, itemTable) or 0
    local ammoType = ix.itemforge.GetStoredAmmoType(item, itemTable)
    if rounds <= 0 or not ammoType then return false, "empty" end

    local amount = math.floor(tonumber(requestedAmount) or 0)
    if amount < 1 or amount > rounds then
        return false, "range"
    end

    local defs = ix.itemforge.GetAmmoItemDefinitions(ammoType)
    local plan = ix.itemforge.BuildAmmoDenominationPlan(defs, amount)
    local quality = ix.itemforge.GetInstanceQualityId(item)
    local added = ix.itemforge.AddAmmoDenominationPlanToInventory(inventory, plan, quality)
    local remainingToUnpack = math.max(amount - added, 0)

    if added <= 0 and remainingToUnpack >= amount then
        return false, "failed"
    end

    local consumed = amount - remainingToUnpack
    local itemRemaining = math.max(rounds - consumed, 0)
    local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil

    if itemRemaining <= 0 then
        if ix.itemforge.ShouldKeepEmptyAmmoContainer(itemTable) then
            item:SetData("rounds", 0, recv)
            item:SetData("storedAmmoType", nil, recv)
        else
            item:Remove()
        end
    else
        item:SetData("rounds", itemRemaining, recv)
    end

    ix.itemforge.LogAmmoContainerAction(client, "unpack", item, rounds, itemRemaining, {
        ammoType = ammoType,
        detail = string.format("requested=%d added=%d", amount, added),
    })

    return true, {
        added = added,
        dropped = 0,
        unpacked = math.max(rounds - itemRemaining, 0),
        leftInContainer = itemRemaining,
    }
end

function ix.itemforge.ConsolidateAmmoContainer(item, itemTable, client)
    if not item or not itemTable or not IsValid(client) then return false, "invalid" end

    local char = client:GetCharacter()
    local inventory = char and char:GetInventory()
    if not inventory then return false, "noinv" end

    local currentRounds = ix.itemforge.GetItemRoundCount(item, itemTable) or 0
    local storedType = ix.itemforge.GetStoredAmmoType(item, itemTable)
    local donorsByType = {}
    local totalsByType = {}

    for _, other in pairs(inventory:GetItems() or {}) do
        if other ~= item then
            local otherDef = ix.item.list[other.uniqueID]
            -- Loose ammo (base_ammo) and sealed packs (base_ammo_pack) both donate rounds.
            local isDonor = otherDef and (
                ix.itemforge.IsAmmoItemDef(otherDef)
                or (ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(otherDef))
            )
            if isDonor and not (ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(otherDef)) then
                local otherType = ix.itemforge.GetStoredAmmoType(other, otherDef)
                local otherRounds = ix.itemforge.GetItemRoundCount(other, otherDef) or 0

                if otherType and otherRounds > 0 and (not storedType or otherType == storedType) then
                    donorsByType[otherType] = donorsByType[otherType] or {}
                    donorsByType[otherType][#donorsByType[otherType] + 1] = {
                        item = other,
                        def = otherDef,
                        rounds = otherRounds,
                    }
                    totalsByType[otherType] = (totalsByType[otherType] or 0) + otherRounds
                end
            end
        end
    end

    local chosenType = storedType
    if not chosenType then
        local bestTotal = 0

        for ammoType, total in pairs(totalsByType) do
            if total > bestTotal then
                chosenType = ammoType
                bestTotal = total
            end
        end
    end

    if not chosenType or not donorsByType[chosenType] or #donorsByType[chosenType] == 0 then
        return false, "nomatch"
    end

    -- Capacity depends on caliber size; over-capacity existing loads simply have 0 free space.
    local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity(itemTable, chosenType)
    local space = math.max(capacity - currentRounds, 0)
    if space <= 0 then return false, "full" end

    local donors = donorsByType[chosenType]
    table.sort(donors, function(a, b)
        if a.rounds == b.rounds then
            return tostring(a.item.id or 0) < tostring(b.item.id or 0)
        end

        return a.rounds > b.rounds
    end)

    local moved = 0
    for _, donor in ipairs(donors) do
        if moved >= space then break end

        local take = math.min(donor.rounds, space - moved)
        if take > 0 then
            donor.taken = take
            moved = moved + take
        end
    end

    if moved <= 0 then
        return false, "nomatch"
    end

    local recvItem = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
    item:SetData("rounds", currentRounds + moved, recvItem)
    item:SetData("storedAmmoType", chosenType, recvItem)

    for _, donor in ipairs(donors) do
        local taken = math.max(math.floor(tonumber(donor.taken) or 0), 0)
        if taken > 0 then
            local left = math.max(donor.rounds - taken, 0)

            if left <= 0 then
                local keepEmpty = ix.itemforge.ShouldKeepEmptyAmmoItem and ix.itemforge.ShouldKeepEmptyAmmoItem(donor.def)
                if ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(donor.def) then
                    keepEmpty = false
                end
                if not keepEmpty then
                    donor.item:Remove()
                else
                    local recvDonor = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(donor.item) or nil
                    donor.item:SetData("rounds", 0, recvDonor)
                end
            else
                local recvDonor = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(donor.item) or nil
                donor.item:SetData("rounds", left, recvDonor)
            end
        end
    end

    local filled = currentRounds + moved
    ix.itemforge.LogAmmoContainerAction(client, "consolidate", item, currentRounds, filled, {
        ammoType = chosenType,
        detail = string.format("moved=%d capacity=%d", moved, capacity),
    })

    return true, {
        moved = moved,
        ammoType = chosenType,
        filled = filled,
        capacity = capacity,
    }
end

local function getMenuAmmoContainerInstance(item)
    if item and item.id and item.uniqueID then
        return item
    end

    if not CLIENT then return item end

    local ent = nil
    if ix.menu and IsValid(ix.menu.panel) and ix.menu.panel.GetEntity then
        ent = ix.menu.panel:GetEntity()
    end

    if not IsValid(ent) then
        ent = item and item.entity
    end

    if not IsValid(ent) or not ent.ixItemID or not ix.item or not ix.item.instances then
        return item
    end

    return ix.item.instances[ent.ixItemID] or ix.item.instances[tostring(ent.ixItemID)] or item
end

function ix.itemforge.ApplyAmmoContainerBehavior(ITEM)
    if not istable(ITEM) or not ix.itemforge.IsAmmoContainerDef(ITEM) then return end

    -- Ammo containers track rounds via item data, not generic stack item behavior.
    ITEM.stackable = false
    ITEM.spawnfullstack = false

    local oldOnInstanced = rawget(ITEM, "OnInstanced")
    ITEM.OnInstanced = function(self, index, x, y, inst)
        if oldOnInstanced and type(oldOnInstanced) == "function" then
            oldOnInstanced(self, index, x, y, inst)
        end
        if not self.SetData then return end

        local stored = self:GetData("storedAmmoType", nil)
        local rounds = tonumber(self:GetData("rounds", nil))
        -- Fix spawn/auto-fill leftovers that had capacity rounds with no ammo type ("unassigned").
        if (stored == nil or stored == "") and rounds ~= nil and rounds > 0 then
            self:SetData("rounds", 0)
        elseif rounds == nil then
            self:SetData("rounds", 0)
        elseif rounds < 0 then
            self:SetData("rounds", 0)
        end
    end

    ITEM.GetDescription = function(self)
        return ix.itemforge.GetAmmoContainerDescription(self, ITEM)
    end

    ITEM.GetWeight = function(self)
        return ix.itemforge.GetAmmoItemWeight(self, ITEM)
    end

    ITEM.functions = ITEM.functions or {}
    ITEM.functions.Unpack = {
        name = "Unpack",
        tip = "Unpack stored rounds into your inventory.",
        icon = "icon16/package_go.png",
        _isForgeFunction = true,
        _ixforgeAmmoContainerUnpack = true,
        OnCanRun = function(item)
            local actualItem = getMenuAmmoContainerInstance(item)
            return (ix.itemforge.GetItemRoundCount(actualItem, ITEM) or 0) > 0
        end,
        OnClick = function(item)
            if CLIENT then
                local actualItem = getMenuAmmoContainerInstance(item)
                local current = ix.itemforge.GetItemRoundCount(actualItem, ITEM) or 0

                -- World-item menus can sometimes reach OnClick before the client has a reliable
                -- live item instance; allow the normal server OnRun path to prompt instead.
                if not actualItem or not actualItem.id or current <= 0 then
                    return true
                end

                Derma_StringRequest(
                    "Unpack Ammo",
                    "How many rounds would you like to unpack? (1-" .. tostring(current) .. ")",
                    tostring(current),
                    function(str)
                        local amount = math.floor(tonumber(str) or 0)
                        if amount < 1 or amount > current then
                            LocalPlayer():Notify("Invalid unpack amount.")
                            return
                        end

                        net.Start("ixItemForgeUnpackAmmoContainer")
                            net.WriteUInt(actualItem.id, 32)
                            net.WriteUInt(amount, 32)
                        net.SendToServer()
                    end
                )

                return false
            end
        end,
        OnRun = function(item)
            if CLIENT then return false end

            local client = item.player
            if not IsValid(client) then return false end

            local rounds = ix.itemforge.GetItemRoundCount(item, ITEM) or 0
            if rounds <= 0 then return false end

            net.Start("ixItemForgePromptUnpackAmmoContainer")
                net.WriteUInt(item.id, 32)
                net.WriteUInt(rounds, 32)
            net.Send(client)

            return false
        end,
    }

    ITEM.functions.combine = {
        _ixforgeStackMerge = true,
        OnCanRun = function(target, data)
            local dragged = data and data[1] and ix.item.instances[data[1]]
            if not target or not dragged or target.id == dragged.id then return false end

            local targetDef = ix.item.list[target.uniqueID]
            local draggedDef = ix.item.list[dragged.uniqueID]
            if not ix.itemforge.IsAmmoContainerDef(targetDef) then return false end
            local isDonor = ix.itemforge.IsAmmoItemDef(draggedDef)
                or (ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(draggedDef))
            if not isDonor then return false end
            if ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(draggedDef) then
                return false
            end

            local targetRounds = ix.itemforge.GetItemRoundCount(target, targetDef) or 0
            local draggedRounds = ix.itemforge.GetItemRoundCount(dragged, draggedDef) or 0
            if draggedRounds <= 0 then return false end

            local storedType = ix.itemforge.GetStoredAmmoType(target, targetDef)
            local draggedType = ix.itemforge.GetStoredAmmoType(dragged, draggedDef)
            if not draggedType then return false end
            if storedType and storedType ~= draggedType and targetRounds > 0 then
                return false
            end

            local fillType = storedType or draggedType
            local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity(targetDef, fillType)
            return targetRounds < capacity
        end,
        OnRun = function(target, data)
            local dragged = data and data[1] and ix.item.instances[data[1]]
            if not target or not dragged or target.id == dragged.id then return false end

            local targetDef = ix.item.list[target.uniqueID]
            local draggedDef = ix.item.list[dragged.uniqueID]
            local isDonor = draggedDef and (
                ix.itemforge.IsAmmoItemDef(draggedDef)
                or (ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(draggedDef))
            )
            if not ix.itemforge.IsAmmoContainerDef(targetDef) or not isDonor then
                return false
            end
            if ix.itemforge.IsDeprecatedAmmoItem and ix.itemforge.IsDeprecatedAmmoItem(draggedDef) then
                return false
            end

            local targetRounds = ix.itemforge.GetItemRoundCount(target, targetDef) or 0
            local draggedRounds = ix.itemforge.GetItemRoundCount(dragged, draggedDef) or 0
            local draggedType = ix.itemforge.GetStoredAmmoType(dragged, draggedDef)
            if not draggedType then return false end

            local storedType = ix.itemforge.GetStoredAmmoType(target, targetDef)
            local fillType = (targetRounds > 0 and storedType) or draggedType
            local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity(targetDef, fillType)
            local space = math.max(capacity - targetRounds, 0)
            local moved = math.min(space, draggedRounds)
            if moved <= 0 then return false end

            local recvT = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(target)
            local recvD = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(dragged)
            local recv = ix.itemforge.MergeInventoryReceivers and ix.itemforge.MergeInventoryReceivers(recvT, recvD) or recvT or recvD

            target:SetData("rounds", targetRounds + moved, recv)
            target:SetData("storedAmmoType", draggedType, recv)

            local left = math.max(draggedRounds - moved, 0)
            local keepEmpty = ix.itemforge.ShouldKeepEmptyAmmoItem and ix.itemforge.ShouldKeepEmptyAmmoItem(draggedDef)
            if ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(draggedDef) then
                keepEmpty = false
            end
            if left <= 0 and not keepEmpty then
                dragged:Remove()
            else
                dragged:SetData("rounds", left, recv)
            end

            if SERVER then
                local actor = target.player or dragged.player
                ix.itemforge.LogAmmoContainerAction(actor, "pour", target, targetRounds, targetRounds + moved, {
                    ammoType = draggedType,
                    detail = string.format("moved=%d from #%s left=%d", moved, tostring(dragged.id or "?"), left),
                })
            end

            return false
        end,
    }

    ITEM.functions.Consolidate = {
        name = "Consolidate",
        tip = "Pull matching loose ammo, boxes, and cartons from your inventory into this container.",
        icon = "icon16/arrow_in.png",
        _isForgeFunction = true,
        _ixforgeAmmoContainerConsolidate = true,
        OnCanRun = function(item)
            local actualItem = getMenuAmmoContainerInstance(item)
            local current = ix.itemforge.GetItemRoundCount(actualItem, ITEM) or 0
            local storedType = ix.itemforge.GetStoredAmmoType(actualItem, ITEM)
            -- Empty cans can always try (type chosen during consolidate). Filled cans use size-scaled cap.
            if not storedType or current <= 0 then
                return true
            end
            local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity(ITEM, storedType)
            return current < capacity
        end,
        OnRun = function(item)
            if CLIENT then return false end

            local client = item.player
            if not IsValid(client) then return false end

            local ok, result = ix.itemforge.ConsolidateAmmoContainer(item, ITEM, client)
            if not ok then
                if result == "full" then
                    client:Notify("That ammo container is already full.")
                elseif result == "nomatch" then
                    client:Notify("You have no matching loose ammo to consolidate.")
                else
                    client:Notify("Could not consolidate ammo.")
                end

                return false
            end

            client:Notify("Consolidated " .. tostring(result.moved or 0) .. " rounds into the ammo container.")
            return false
        end,
    }

    if ITEM.functions.SplitStack and ITEM.functions.SplitStack._ixforgeSplitStack then
        ITEM.functions.SplitStack = nil
    end
end

if (SERVER) then
    hook.Add("InitializedPlugins", "ixItemForgeAmmoContainerLogType", function()
        if not ix.log or not ix.log.AddType then return end

        ix.log.AddType("ammoContainerAction", function(client, action, itemName, itemID, beforeRounds, afterRounds, delta, ammoType, detail)
            local who = IsValid(client) and client:Name() or "unknown"
            local extra = (detail and detail ~= "") and (" | " .. tostring(detail)) or ""
            return string.format(
                "%s ammo-can %s '%s' (#%s): %s -> %s (%+d) type=%s%s",
                who,
                tostring(action or "?"),
                tostring(itemName or "?"),
                tostring(itemID or "?"),
                tostring(beforeRounds or 0),
                tostring(afterRounds or 0),
                tonumber(delta) or 0,
                tostring(ammoType or "none"),
                extra
            )
        end, FLAG_WARNING)
    end)
end
