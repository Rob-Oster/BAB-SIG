PLUGIN.name = "Haven's Night Vision"
PLUGIN.author = "Amara"
PLUGIN.description = "Converts Arctic NVG entities into Helix outfit items."

ix.lang.AddTable("english", {
    nvgAlreadyEquipped = "You already have night vision equipped.",
    nvgAddonMissing = "Night vision addon support is unavailable on this server.",
    nvgWrongDevice = "You are not currently wearing this night vision device.",
    nvgAlreadyDown = "Your night vision is already flipped down.",
    nvgAlreadyUp = "Your night vision is already flipped up.",
    optShowOwnLoweredNVGToOthers = "Show your NVGs to other players",
    optShowOwnLoweredNVGToOthersHelp = "If disabled, other players will not see your worn NVG model (up or down) when server allows client preference."
})

ix.config.Add("nvgAllowClientLoweredModelVisibility", true,
    "Allow players to decide whether other players can see their worn NVG model.", nil, {
        category = "Night Vision"
    }
)

ix.option.Add("showOwnLoweredNVGToOthers", ix.type.bool, true, {
    category = "Night Vision",
    description = "optShowOwnLoweredNVGToOthersHelp",
    bNetworked = true
})

if SERVER then
    hook.Add("PlayerInitialSpawn", "ixNightVision_InitVisibilityPref", function(client)
        client:SetNWBool("ixShowOwnLoweredNVGToOthers", true)
    end)

    local nextSync = 0
    hook.Add("Think", "ixNightVision_SyncVisibilityPref", function()
        if CurTime() < nextSync then
            return
        end

        nextSync = CurTime() + 1

        for _, client in ipairs(player.GetAll()) do
            if not IsValid(client) then
                continue
            end

            local value = ix.option.Get(client, "showOwnLoweredNVGToOthers", true)
            client:SetNWBool("ixShowOwnLoweredNVGToOthers", value and true or false)
        end
    end)
end

function PLUGIN:IsAddonReady()
    if SERVER then
        return isfunction(ArcticNVGs_SetPlayerGoggles) and istable(ArcticNVGs_ShortNameToID)
    end

    -- Client does not have ArcticNVGs_SetPlayerGoggles (server-only),
    -- so readiness here is based on shared NVG definitions.
    return istable(ArcticNVGs) and istable(ArcticNVGs_ShortNameToID)
end

function PLUGIN:GetGoggleID(shortName)
    if not self:IsAddonReady() then
        return nil
    end

    return ArcticNVGs_ShortNameToID[shortName]
end

function PLUGIN:GetToggleDelay(goggleID, goingDown)
    if not istable(ArcticNVGs) then
        return 0
    end

    local data = ArcticNVGs[goggleID]

    if not data then
        return 0
    end

    if goingDown then
        return tonumber(data.EquipDelay) or 0
    end

    return tonumber(data.UnequipDelay) or 0
end

function PLUGIN:AssignNightVision(client, shortName)
    if not IsValid(client) then
        return false
    end

    if not self:IsAddonReady() then
        client:NotifyLocalized("nvgAddonMissing")
        return false
    end

    local goggleID = self:GetGoggleID(shortName)

    if not goggleID then
        return false
    end

    ArcticNVGs_SetPlayerGoggles(client, shortName)
    client:SetNWBool("nvg_on", false)

    return true
end

function PLUGIN:ClearNightVision(client, expectedID)
    if not IsValid(client) then
        return
    end

    if expectedID and client:GetNWInt("nvg", 0) != expectedID then
        return
    end

    client:SetNWBool("nvg_on", false)
    client:SetNWInt("nvg", 0)
end

function PLUGIN:ToggleNightVision(client, shouldBeDown)
    if not IsValid(client) then
        return false
    end

    local goggleID = client:GetNWInt("nvg", 0)
    local hasNVG = goggleID != 0

    if not hasNVG then
        return false
    end

    local isDown = client:GetNWBool("nvg_on", false)

    if shouldBeDown == isDown then
        return false
    end

    client:ConCommand("arc_vm_nvg")

    -- Keep network state authoritative for Helix-side logic even if the addon
    -- misses/loses its own net toggle under heavy timing/race conditions.
    local delay = self:GetToggleDelay(goggleID, shouldBeDown) + 0.1

    timer.Simple(delay, function()
        if not IsValid(client) then
            return
        end

        if client:GetNWInt("nvg", 0) != goggleID then
            return
        end

        client:SetNWBool("nvg_on", shouldBeDown)
    end)

    return true
end

function PLUGIN:EmitEquipNoise(client)
    if not IsValid(client) then
        return
    end

    local filter = RecipientFilter()
    local origin = client:GetPos()

    for _, listener in ipairs(player.GetAll()) do
        if not IsValid(listener) then
            continue
        end

        if listener:GetPos():DistToSqr(origin) <= (200 * 200) then
            filter:AddPlayer(listener)
        end
    end

    if filter:GetCount() > 0 then
        client:EmitSound("uh/pickup/armor.wav", 75, 100, 1, CHAN_AUTO, 0, 0, filter)
    end
end

if SERVER then
    util.AddNetworkString("ixNightVisionForceDisable")
end

function PLUGIN:ForceClearClientFX(client)
    if not IsValid(client) then
        return
    end

    client:SetNWBool("nvg_on", false)

    if SERVER then
        net.Start("ixNightVisionForceDisable")
        net.Send(client)
    end
end

if CLIENT then
    local flipUpOffset = Vector(0, 1.5, 1.5)
    local flipUpAngle = Angle(-58, 0, 0)
    local arcticLoweredHookWrapped = false
    local neutralColor = {
        ["$pp_colour_addr"] = 0,
        ["$pp_colour_addg"] = 0,
        ["$pp_colour_addb"] = 0,
        ["$pp_colour_brightness"] = 0,
        ["$pp_colour_contrast"] = 1,
        ["$pp_colour_colour"] = 1,
        ["$pp_colour_mulr"] = 0,
        ["$pp_colour_mulg"] = 0,
        ["$pp_colour_mulb"] = 0
    }

    local function ShouldBeOff(client)
        if not IsValid(client) then
            return false
        end

        return client:GetNWInt("nvg", 0) == 0 or not client:GetNWBool("nvg_on", false)
    end

    local function ShouldHideAnyNVGForTarget(target)
        local client = LocalPlayer()

        if not IsValid(client) or not IsValid(target) then
            return false
        end

        if target == client then
            return false
        end

        if not ix.config.Get("nvgAllowClientLoweredModelVisibility", true) then
            return false
        end

        return target:GetNWBool("ixShowOwnLoweredNVGToOthers", true) == false
    end

    local function RemoveRaisedModel(client)
        if IsValid(client.ixNightVisionRaisedModel) then
            client.ixNightVisionRaisedModel:Remove()
        end

        client.ixNightVisionRaisedModel = nil
        client.ixNightVisionRaisedPath = nil
    end

    hook.Add("PostPlayerDraw", "ixNightVision_DrawRaisedModel", function(client)
        if not IsValid(client) then
            return
        end

        if ShouldHideAnyNVGForTarget(client) then
            RemoveRaisedModel(client)
            return
        end

        if client == LocalPlayer() and not client:ShouldDrawLocalPlayer() then
            return
        end

        local goggleID = client:GetNWInt("nvg", 0)

        if goggleID == 0 then
            RemoveRaisedModel(client)
            return
        end

        if client:GetNWBool("nvg_on", false) then
            RemoveRaisedModel(client)
            return
        end

        if not istable(ArcticNVGs) then
            RemoveRaisedModel(client)
            return
        end

        local data = ArcticNVGs[goggleID]
        local modelPath = data and data.Model

        if not modelPath then
            RemoveRaisedModel(client)
            return
        end

        if not IsValid(client.ixNightVisionRaisedModel) or client.ixNightVisionRaisedPath != modelPath then
            RemoveRaisedModel(client)

            local model = ClientsideModel(modelPath)

            if not IsValid(model) then
                return
            end

            model:SetNoDraw(true)
            client.ixNightVisionRaisedModel = model
            client.ixNightVisionRaisedPath = modelPath
        end

        local attID = client:LookupAttachment("eyes")
        local attachment = attID and attID > 0 and client:GetAttachment(attID) or nil

        if not attachment then
            return
        end

        local baseOffset = (data.Offset or vector_origin) + (ArcticNVGs_GlobalOffsetPosition or Vector(-4, 0, -2))
        local baseAngle = (data.OffsetAngle or angle_zero) + (ArcticNVGs_GlobalOffsetAngle or angle_zero)
        local pos, ang = LocalToWorld(baseOffset + flipUpOffset, baseAngle + flipUpAngle, attachment.Pos, attachment.Ang)

        client.ixNightVisionRaisedModel:SetPos(pos)
        client.ixNightVisionRaisedModel:SetAngles(ang)
        client.ixNightVisionRaisedModel:DrawModel()
    end)

    hook.Add("EntityRemoved", "ixNightVision_CleanupRaisedModel", function(ent)
        if IsValid(ent) and ent:IsPlayer() then
            RemoveRaisedModel(ent)
        end
    end)

    net.Receive("ixNightVisionForceDisable", function()
        ArcticNVGs_Enabled = false
        ArcticNVGs_Inactive = false
        ArcticNVGs_Fade = 0

        if ArcticNVGs_Lamp then
            ArcticNVGs_Lamp:Remove()
            ArcticNVGs_Lamp = nil
        end
    end)

    hook.Add("RenderScreenspaceEffects", "zzz_ixNightVision_ForceNeutralColor", function()
        local client = LocalPlayer()

        if not ShouldBeOff(client) then
            return
        end

        -- Safety neutralizer for the known addon desync where color modify
        -- can remain active after flip-up/unequip.
        DrawColorModify(neutralColor)
    end)

    hook.Add("Think", "ixNightVision_WrapLoweredDrawHook", function()
        if arcticLoweredHookWrapped then
            return
        end

        local hooks = hook.GetTable()
        local postPlayerDraw = hooks and hooks.PostPlayerDraw
        local original = postPlayerDraw and postPlayerDraw.ArcticNVGs_PostPlayerDraw

        if not isfunction(original) then
            return
        end

        hook.Remove("PostPlayerDraw", "ArcticNVGs_PostPlayerDraw")
        hook.Add("PostPlayerDraw", "ArcticNVGs_PostPlayerDraw", function(target, ...)
            if ShouldHideAnyNVGForTarget(target) then
                return
            end

            return original(target, ...)
        end)

        arcticLoweredHookWrapped = true
        hook.Remove("Think", "ixNightVision_WrapLoweredDrawHook")
    end)
end
