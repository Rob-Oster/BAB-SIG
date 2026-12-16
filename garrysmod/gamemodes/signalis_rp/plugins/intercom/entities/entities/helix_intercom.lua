-- Loaded by Helix plugin loader from entities/entities/ (do not Register here)
ENT.Type = "anim"
ENT.PrintName = "Intercom"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.Base = "base_gmodentity"

if (SERVER) then
    function ENT:SpawnFunction(client, trace)
        local ent = ents.Create("helix_intercom")
        ent:SetPos(trace.HitPos)
        ent:SetAngles(trace.HitNormal:Angle())
        ent:Spawn()
        ent:Activate()
        return ent
    end

    function ENT:Initialize()
        self:SetModel("models/props_se/propper/power_audio_microphone_on.mdl")
        self:SetSolid(SOLID_VPHYSICS)
        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetUseType(SIMPLE_USE)

        local phys = self:GetPhysicsObject()
        if IsValid(phys) then
            phys:EnableMotion(false)
            phys:Sleep()
        end
    end

    function ENT:Use(activator)
        if not IsValid(activator) or not activator:IsPlayer() then return end

        local plugin = ix.plugin.Get("intercom")
        if plugin and plugin.OpenIntercom then
            plugin:OpenIntercom(activator)
        end
    end
end

if (CLIENT) then
    ENT.PopulateEntityInfo = true

    function ENT:OnPopulateEntityInfo(tooltip)
        local name = tooltip:AddRow("name")
        name:SetImportant()
        name:SetText("Intercom System")
        name:SizeToContents()

        local desc = tooltip:AddRowAfter("name", "description")
        desc:SetText("An intercom system designed to communicate at a facility-wide level.")
        desc:SizeToContents()
    end
end
