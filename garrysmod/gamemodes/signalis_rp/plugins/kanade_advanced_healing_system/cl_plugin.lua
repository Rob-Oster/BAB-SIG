function ShowAdvancedHealingMenu()
end

hook.Add("HUDDrawTargetID", "AdvancedHealingSystem_HUDDrawTargetID", function()
    if not ix.config.Get("AdvancedHealingSystemEnabled", true) then
        return
    end

    local client = LocalPlayer()

    local tr = util.TraceLine({
        start = LocalPlayer():EyePos(),
        endpos = LocalPlayer():EyePos() + EyeAngles():Forward() * 70,
        --filter = client
    })

    local entity = tr.Entity
end)