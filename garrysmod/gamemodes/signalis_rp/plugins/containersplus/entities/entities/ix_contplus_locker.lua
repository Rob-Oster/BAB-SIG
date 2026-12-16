
ENT.Type = "anim"
ENT.PrintName = "Equipment Locker"
ENT.Category = "Helix: Containers"
ENT.Spawnable = true
ENT.bNoPersist = true
ENT.enable2d3d = false
ENT.Model = "models/kali/props/cases/hard case b.mdl"

function ENT:SetupDataTables()
    self:NetworkVar("Int", 0, "ID")
    self:NetworkVar("Bool", 0, "Locked")
    self:NetworkVar("String", 0, "DisplayName")
    self:NetworkVar("Int", 1, "LockerState")
end

if SERVER then
    function ENT:Initialize()
        local defId = self.ixLockerDefId or "hard_case_b"
        self:SetNWString("ixLockerDefId", defId)

        local def = ix.contplus.GetLockerDef(defId)
        local modelPath = (def and def.model) or self.Model or ENT.Model

        if modelPath and modelPath ~= "" then
            self:SetModel(modelPath)
        end

        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetSolid(SOLID_VPHYSICS)
        self:SetUseType(SIMPLE_USE)
        self.receivers = {}
        self.Sessions = self.Sessions or {}
        self.PasswordAttempts = self.PasswordAttempts or {}
        -- Spawn visually/manually "open" (unlatched lid) when there is no mechanical seal. Persisted lockers
        -- overwrite this in LoadLockers after Spawn() via SetLockerState(savedState).
        self:SetLockerState(ix.contplus.LOCKER_STATE_UNLATCHED)

        if self.ixLockerFromPersistence or (self:GetID() and self:GetID() > 0 and self.ixLockerSetupDone) then
            self.ixLockerFromPersistence = nil
            ix.contplus.InitializeLockerEntity(self, defId)
        else
            ix.contplus.SetupNewLockerEntity(self, defId)
        end
    end

    function ENT:SetInventory(inventory)
        if inventory then
            self:SetID(inventory:GetID())
        end
    end

    function ENT:GetInventory()
        return ix.item.inventories[self:GetID()]
    end

    function ENT:OpenInventory(activator)
        if ix.contplus.SendLockerUIMenu then
            ix.contplus.SendLockerUIMenu(self, activator)
        end
    end

    function ENT:OnRemove()
        -- Drawer and anchor inventories live in MySQL and are keyed by save data.
        -- Deleting rows here wiped lockers on map reload / pickup / physics cleanup.
        if not ix.shuttingDown and not self.ixIsSafe and ix.entityDataLoaded then
            hook.Run("ContainerRemoved", self, self:GetInventory())
        end
    end

    function ENT:Use(activator)
        if not IsValid(activator) or not activator:IsPlayer() then return end
        if (activator.ixNextOpen or 0) >= CurTime() then return end
        activator.ixNextOpen = CurTime() + 0.5

        local character = activator:GetCharacter()
        if not character then return end

        if ix.contplus.IsLockerAccessLocked(self, activator) then
            if self:GetLocked() and self.password and self.password ~= "" then
                self:EmitSound("doors/default_locked.wav")
                net.Start("ixContainerPassword")
                    net.WriteEntity(self)
                net.Send(activator)
                return
            end

            local lockPlugin = ix.plugin.Get("doorlocks") or ix.plugin.Get("locksystem")
            if lockPlugin and lockPlugin.OpenLockMenu then
                local lock = lockPlugin:GetDoorLock(self, lockPlugin.lockTypes.DIGILOCK)
                    or lockPlugin:GetDoorLock(self, lockPlugin.lockTypes.DEADLOCK)
                if lock then
                    lockPlugin:OpenLockMenu(activator, self, lock, lock.type == lockPlugin.lockTypes.DEADLOCK)
                end
            end
            return
        end

        if ix.contplus.SendLockerUIMenu then
            ix.contplus.SendLockerUIMenu(self, activator)
        else
            net.Start("ixContplusLockerOpenMenu")
                net.WriteEntity(self)
                net.WriteUInt(math.Clamp(self:GetLockerState(), 0, 31), 8)
            net.Send(activator)
        end
    end

else
    ENT.PopulateEntityInfo = true

    local COLOR_LOCKED = Color(200, 38, 19, 200)
    local COLOR_UNLOCKED = Color(135, 211, 124, 200)

    function ENT:OnPopulateEntityInfo(tooltip)
        local desc = self:GetNWString("ixContplusDesc", "")
        local bLocked = self:GetLocked()

        surface.SetFont("ixIconsSmall")
        local iconText = bLocked and "P" or "Q"
        local iconWidth = surface.GetTextSize(iconText)

        if tooltip:IsMinimal() then
            local icon = tooltip:AddRow("icon")
            icon:SetFont("ixIconsSmall")
            icon:SetTextColor(bLocked and COLOR_LOCKED or COLOR_UNLOCKED)
            icon:SetText(iconText)
            icon:SizeToContents()
        end

        local title = tooltip:AddRow("name")
        title:SetImportant()
        title:SetText(self:GetDisplayName())
        title:SetBackgroundColor(ix.config.Get("color"))

        local textInset = iconWidth + 8
        title:SetTextInset(textInset, 0)
        title:SizeToContents()
        title:SetTextInset(textInset, 0)

        if not tooltip:IsMinimal() then
            title.Paint = function(panel, width, height)
                panel:PaintBackground(width, height)
                surface.SetFont("ixIconsSmall")
                surface.SetTextColor(bLocked and COLOR_LOCKED or COLOR_UNLOCKED)
                surface.SetTextPos(4, height * 0.5 - 8)
                surface.DrawText(iconText)
            end
        end

        if desc ~= "" then
            local description = tooltip:AddRow("description")
            description:SetText(desc)
            description:SizeToContents()
        end
    end
end
