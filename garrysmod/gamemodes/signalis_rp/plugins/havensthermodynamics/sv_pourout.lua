if not SERVER then
    return
end

util.AddNetworkString("ixThermoPourOut")

local POUR_SOUND = "player/footsteps/slosh1.wav"

function ix.thermo.PlayerCanOperateItem(ply, item)
    if not IsValid(ply) or not item then
        return false
    end

    local char = ply.GetCharacter and ply:GetCharacter()
    if not char then
        return false
    end

    local entity = item.GetEntity and item:GetEntity() or nil
    if IsValid(entity) and entity:GetPos():Distance(ply:GetPos()) <= 150 then
        return true
    end

    local nid = item.id
    local invID = item.invID
    local inv = ix.item.inventories and (ix.item.inventories[invID] or ix.item.inventories[tostring(invID)])
    local inInv = false

    if inv and inv.GetItemByID then
        inInv = (inv:GetItemByID(nid) == item) or (inv:GetItemByID(tostring(nid)) == item)
    end

    if not inInv then
        return false
    end

    local charInv = char.GetInventory and char:GetInventory()
    if charInv and inv.GetID and charInv.GetID and inv:GetID() == charInv:GetID() then
        return true
    end

    local invOwner = inv.owner
    if invOwner and char.GetID and invOwner == char:GetID() then
        return true
    end

    if inv.GetReceivers then
        local receivers = inv:GetReceivers()
        if istable(receivers) and receivers[ply] then
            return true
        end
    end

    if inv.OnCheckAccess and inv:OnCheckAccess(ply) then
        return true
    end

    return false
end

function ix.thermo.PourOutContainer(item, ply)
    if not item or not ix.thermo.IsThermoContainer(item) then
        return false
    end

    if not ix.thermo.ItemCanPourOut(item) or ix.thermo.GetCurrentVolume(item) <= 0 then
        return false
    end

    if IsValid(ply) and not ix.thermo.PlayerCanOperateItem(ply, item) then
        return false
    end

    local substance = ix.thermo.GetStoredSubstance(item)
    local emptied = ix.thermo.GetCurrentVolume(item)
    local ok = ix.thermo.ApplyFluidState(item, {
        currentlyStored = nil,
        currentVolume = 0,
        pressure = ix.thermo.GetCurrentPressure(item),
    })

    if ok == false then
        return false
    end

    local actor = ply or item.player
    if IsValid(actor) then
        actor:EmitSound(POUR_SOUND, 75, 100, CHAN_BODY)
        local nm = substance and substance.name or "fluid"
        actor:Notify(string.format("You poured out %.2f L of %s.", emptied, nm))
    end

    hook.Run("OnThermoPouredOut", actor, item, substance, emptied)
    return false
end

net.Receive("ixThermoPourOut", function(_, ply)
    if not IsValid(ply) then
        return
    end

    local id = net.ReadUInt(32)
    local item = ix.item.instances[id]
    if not item then
        return
    end

    item.player = ply
    ix.thermo.PourOutContainer(item, ply)
end)
