AddCSLuaFile()

local PLUGIN = PLUGIN

ENT.Type = "anim"
ENT.PrintName = "Deadlock"
ENT.Category = "Helix - Locks"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.PhysgunDisable = true
ENT.bNoPersist = true

function ENT:SetupDataTables()
    self:NetworkVar("String", 0, "LockID")

    if (SERVER) then
        self:NetworkVarNotify("LockID", self.OnLockIDChanged)
    end
end

if (SERVER) then
    -- position helper, similar to ix_padlock
    function ENT:GetLockPosition(target, normal)
        if (not IsValid(target)) then return target:GetPos(), target:GetAngles() end

        if (PLUGIN and PLUGIN.IsContainerEntity and PLUGIN:IsContainerEntity(target)) then
            local ang = target:GetAngles()
            normal = normal or ang
            local mins, maxs = target:OBBMins(), target:OBBMaxs()
            local position = target:LocalToWorld(Vector(maxs.x * 0.85, 0, maxs.z * 0.5))
            ang:RotateAroundAxis(ang:Up(), 90)
            return position, ang
        end

        local index = target:LookupBone("handle")
        local position = target:GetPos()
        normal = normal or target:GetForward():Angle()

        if (index and index >= 1) then
            position = target:GetBonePosition(index)
        end

        position = position + normal:Forward() * 3.25
        if (target:GetClass() == "prop_door_rotating") then
            position = position + normal:Up() * -2
        end

        normal:RotateAroundAxis(normal:Forward(), 180)
        normal:RotateAroundAxis(normal:Right(), 180)

        return position, normal
    end

    function ENT:SetTarget(target, position, angles)
        if (not IsValid(target)) then return end
        if (PLUGIN and PLUGIN.IsValidLockTarget and not PLUGIN:IsValidLockTarget(target)) then return end

        self.door = target
        self.doorPartner = nil
        target:DeleteOnRemove(self)
        target.ixDeadlock = self

        self:SetPos(position)
        self:SetAngles(angles)

        -- Parenting to physics movers (equipment lockers) often breaks across saves / long moves.
        -- Follow the target in Think using local space instead.
        self.ixContainerAttach = (PLUGIN and PLUGIN.IsContainerEntity and PLUGIN:IsContainerEntity(target)) == true
        if (self.ixContainerAttach) then
            self:SetParent(nil)
            self:SetMoveType(MOVETYPE_NONE)
            local physObj = self:GetPhysicsObject()
            if (IsValid(physObj)) then
                physObj:Sleep()
                physObj:EnableMotion(false)
            end
        else
            self:SetParent(target)
        end

        if (PLUGIN and PLUGIN.OnDeadlockTransformChanged) then
            PLUGIN:OnDeadlockTransformChanged(self:GetLockID(), target, position, angles)
        end
    end

    function ENT:SetDoor(door, position, angles)
        self:SetTarget(door, position, angles)
    end

    function ENT:Initialize()
        self:SetModel("models/props_wasteland/prison_padlock001a.mdl")
        self:SetSolid(SOLID_VPHYSICS)
        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        self:SetUseType(SIMPLE_USE)

        self.nextUseTime = 0
    end

    function ENT:Think()
        if (not self.ixContainerAttach) then
            return
        end

        local door = self.door
        if (not IsValid(door)) then
            return
        end

        local lockID = self:GetLockID()
        local data = (PLUGIN and lockID ~= "" and PLUGIN.locks and PLUGIN.locks[lockID]) or nil

        local lp, la = nil, nil
        if (data and data.doorLocalPos) then
            lp = data.doorLocalPos
            la = data.doorLocalAng
        end

        if (istable(lp)) then
            lp = Vector(tonumber(lp.x or lp[1]) or 0, tonumber(lp.y or lp[2]) or 0, tonumber(lp.z or lp[3]) or 0)
        end

        if (istable(la)) then
            la = Angle(tonumber(la.p or la[1]) or 0, tonumber(la.y or la[2]) or 0, tonumber(la.r or la[3]) or 0)
        end

        if (lp and la) then
            self:SetPos(door:LocalToWorld(lp))
            self:SetAngles(door:LocalToWorldAngles(la))
        end

        self:NextThink(CurTime() + 0.1)

        return true
    end

    function ENT:UpdateTransmitState()
        return TRANSMIT_PVS
    end

    function ENT:OnRemove()
        if (IsValid(self)) then
            self:SetParent(nil)
        end

        if (IsValid(self.door)) then
            self.door.ixDeadlock = nil
        end

        if (IsValid(self.doorPartner)) then
            self.doorPartner.ixDeadlock = nil
        end

        if (not ix.shuttingDown and self.bShouldBreak) then
            local newProp = ents.Create("prop_physics")
            newProp:SetPos(self:GetPos())
            newProp:SetAngles(self:GetAngles())
            newProp:SetModel("models/props_wasteland/prison_padlock001b.mdl")
            newProp:SetSkin(self:GetSkin())
            newProp:Spawn()

            if (math.random() < 0.5) then
                newProp:EmitSound("physics/metal/metal_box_break1.wav")
            else
                newProp:EmitSound("physics/metal/metal_box_break2.wav")
            end

            timer.Simple(15, function()
                if (IsValid(newProp)) then
                    newProp:Remove()
                end
            end)
        end
    end

    function ENT:OnTakeDamage(dmgInfo)
        if (not PLUGIN or not PLUGIN.OnDeadlockDamaged) then return end

        PLUGIN:OnDeadlockDamaged(self:GetLockID(), dmgInfo)
    end

    function ENT:Use(client)
        if (self.nextUseTime > CurTime()) then
            return
        end

        self.nextUseTime = CurTime() + 0.5

        if (PLUGIN and PLUGIN.OnDeadlockUsed) then
            PLUGIN:OnDeadlockUsed(client, self)
        end
    end
else
    ENT.PopulateEntityInfo = true

    function ENT:OnPopulateEntityInfo(tooltip)
        local lockID = self:GetLockID()
        if (not lockID or lockID == "") then return end

        local text = tooltip:AddRow("name")
        text:SetImportant()
        text:SetText("Deadlock")
        text:SizeToContents()
    end

    function ENT:Draw()
        self:DrawModel()
    end
end


