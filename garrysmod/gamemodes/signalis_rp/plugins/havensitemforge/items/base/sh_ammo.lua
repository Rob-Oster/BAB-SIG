-- Base for stackable ammo items. ITEM.ammo / ITEM.ammoType must match the engine ammo name passed to
-- GiveAmmo (game.AddAmmoType name), e.g. 8x22mm, 762x51mm. ITEM.ammoAmount / stacklimit = max rounds
-- per inventory slot; instance count lives in data "rounds".
ITEM.name = "Ammo Base"
ITEM.model = "models/Items/BoxSRounds.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.ammo = "pistol"
ITEM.ammoAmount = 30
ITEM.description = "A Box that contains %s rounds."
ITEM.category = "Ammunition"
ITEM.useSound = "items/ammo_pickup.wav"
ITEM.spawnfullstack = true

local function fallbackAmmoType(item)
    local ammoType = item.ammoType or item.ammo
    ammoType = tostring(ammoType or ""):Trim()
    if ammoType == "" then return "pistol" end
    return string.lower(ammoType)
end

local function fallbackAmmoLimit(item)
    local limit = tonumber(item.stacklimit or item.ammoAmount) or 1
    limit = math.floor(limit)
    if limit < 1 then limit = 1 end
    return limit
end

local function fallbackRounds(item)
    local rounds = item.GetData and item:GetData("rounds", item.ammoAmount) or item.ammoAmount
    rounds = math.floor(tonumber(rounds) or fallbackAmmoLimit(item))
    if rounds < 0 then rounds = 0 end
    return rounds
end

if ix.itemforge and ix.itemforge.ApplyAmmoBaseBehavior then
    ix.itemforge.ApplyAmmoBaseBehavior(ITEM)
    -- ApplyAmmoBaseBehavior registers ammo; suppress Helix base_ammo OnRegistered (nil self.ammo on forge items).
    ITEM.OnRegistered = nil
else
    function ITEM:GetDescription()
        local rounds = fallbackRounds(self)
        if isstring(self.description) and self.description:find("%s", 1, true) then
            return Format(self.description, rounds)
        end
        return tostring(self.description or "") .. "\nRounds: " .. tostring(rounds)
    end

    function ITEM:GetWeight()
        return tonumber(self.weight) or 0
    end

    ITEM.functions = ITEM.functions or {}
    ITEM.functions.use = {
        name = "Load",
        tip = "useTip",
        icon = "icon16/add.png",
        _isForgeFunction = true,
        _ixforgeAmmoLoad = true,
        OnRun = function(item)
            local client = item.player
            if not IsValid(client) then return false end

            local rounds = fallbackRounds(item)
            if rounds <= 0 then
                return true
            end

            local ammoType = fallbackAmmoType(item)
            local given = client:GiveAmmo(rounds, ammoType, true)
            given = math.floor(tonumber(given) or 0)
            if given <= 0 then
                return false
            end

            client:EmitSound(item.ammoSound or item.useSound or "items/ammo_pickup.wav", 110)

            if given >= rounds then
                return true
            end

            if SERVER and item.SetData then
                item:SetData("rounds", rounds - given)
            end

            return false
        end,
    }

    function ITEM:OnInstanced(index, x, y)
        if not self.SetData then return end

        local rounds = tonumber(self:GetData("rounds", nil))
        if rounds == nil then
            self:SetData("rounds", fallbackAmmoLimit(self))
        elseif rounds < 0 then
            self:SetData("rounds", 0)
        end
    end

    function ITEM:OnRegistered()
        self.ammo = fallbackAmmoType(self)
        self.ammoType = self.ammo
        self.stacklimit = fallbackAmmoLimit(self)
        self.ammoAmount = self.stacklimit

        if ix.ammo then
            ix.ammo.Register(self.ammo)
        end
    end
end
