ITEM.name = "Night Vision"
ITEM.description = "Night vision goggles."
ITEM.category = "Clothing"
ITEM.model = "models/arctic_nvgs/nvg_pvs14.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_outfit"
ITEM.outfitCategory = "nvg"
ITEM.equippedNotify = "nvgAlreadyEquipped"
ITEM.nvgShortName = ""

local function GetNightVisionPlugin()
    return ix.plugin.Get("havensnightvision")
end

local function IsSameGoggle(item, client, plugin)
    local goggleID = plugin:GetGoggleID(item.nvgShortName)

    if not goggleID then
        return false
    end

    return client:GetNWInt("nvg", 0) == goggleID, goggleID
end

function ITEM:CanEquipOutfit()
    local plugin = GetNightVisionPlugin()
    local client = self.player

    if not plugin or not IsValid(client) then
        return false
    end

    if SERVER and not plugin:IsAddonReady() then
        client:NotifyLocalized("nvgAddonMissing")
        return false
    end

    local inventory = client:GetCharacter() and client:GetCharacter():GetInventory()

    if not inventory then
        return false
    end

    for invItem, _ in inventory:Iter() do
        if invItem.id == self.id then
            continue
        end

        if invItem.base == "base_nightvision" and invItem:GetData("equip", false) then
            client:NotifyLocalized("nvgAlreadyEquipped")
            return false
        end
    end

    return true
end

function ITEM:OnEquipped()
    local plugin = GetNightVisionPlugin()
    local client = self.player

    if not plugin or not IsValid(client) then
        return
    end

    if plugin:AssignNightVision(client, self.nvgShortName) then
        plugin:ForceClearClientFX(client)
        plugin:EmitEquipNoise(client)
    end
end

function ITEM:OnUnequipped()
    local plugin = GetNightVisionPlugin()
    local client = self.player

    if not plugin or not IsValid(client) then
        return
    end

    local isSame, goggleID = IsSameGoggle(self, client, plugin)

    if not isSame then
        return
    end

    local wasDown = client:GetNWBool("nvg_on", false)
    local delay = 0

    if wasDown then
        plugin:ToggleNightVision(client, false)
        delay = plugin:GetToggleDelay(goggleID, false)
    end

    local clearDelay = math.max(delay, 1.5) + 0.1

    timer.Simple(clearDelay, function()
        if not IsValid(client) then
            return
        end

        plugin:ForceClearClientFX(client)
        plugin:ClearNightVision(client, goggleID)
        plugin:EmitEquipNoise(client)
    end)
end

ITEM.functions.FlipDown = {
    name = "Flip Down",
    tip = "Flip the night vision down.",
    icon = "icon16/arrow_down.png",
    OnRun = function(item)
        local plugin = GetNightVisionPlugin()
        local client = item.player

        if not plugin or not IsValid(client) then
            return false
        end

        local isSame = IsSameGoggle(item, client, plugin)

        if not isSame then
            client:NotifyLocalized("nvgWrongDevice")
            return false
        end

        if client:GetNWBool("nvg_on", false) then
            client:NotifyLocalized("nvgAlreadyDown")
            return false
        end

        plugin:ToggleNightVision(client, true)
        return false
    end,
    OnCanRun = function(item)
        local plugin = GetNightVisionPlugin()
        local client = item.player

        if not plugin or not IsValid(client) then
            return false
        end

        local isSame = IsSameGoggle(item, client, plugin)

        return not IsValid(item.entity)
            and item:GetData("equip", false) == true
            and isSame
            and not client:GetNWBool("nvg_on", false)
    end
}

ITEM.functions.FlipUp = {
    name = "Flip Up",
    tip = "Flip the night vision up.",
    icon = "icon16/arrow_up.png",
    OnRun = function(item)
        local plugin = GetNightVisionPlugin()
        local client = item.player

        if not plugin or not IsValid(client) then
            return false
        end

        local isSame = IsSameGoggle(item, client, plugin)

        if not isSame then
            client:NotifyLocalized("nvgWrongDevice")
            return false
        end

        if not client:GetNWBool("nvg_on", false) then
            client:NotifyLocalized("nvgAlreadyUp")
            return false
        end

        plugin:ToggleNightVision(client, false)

        local _, goggleID = IsSameGoggle(item, client, plugin)
        local delay = plugin:GetToggleDelay(goggleID, false)

        timer.Simple(delay + 0.15, function()
            if not IsValid(client) then
                return
            end

            plugin:ForceClearClientFX(client)
        end)

        timer.Simple(delay + 0.3, function()
            if not IsValid(client) then
                return
            end

            plugin:ForceClearClientFX(client)
        end)

        return false
    end,
    OnCanRun = function(item)
        local plugin = GetNightVisionPlugin()
        local client = item.player

        if not plugin or not IsValid(client) then
            return false
        end

        local isSame = IsSameGoggle(item, client, plugin)

        return not IsValid(item.entity)
            and item:GetData("equip", false) == true
            and isSame
            and client:GetNWBool("nvg_on", false)
    end
}
