AddCSLuaFile()

ENT = {}
ENT.Type = "anim"
ENT.PrintName = "Noticeboard"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.Base = "base_gmodentity"

if (SERVER) then
    function ENT:Initialize()
        self:SetModel("models/signalis/furniture/sig_noticeboard_2.mdl")
        self:SetSolid(SOLID_VPHYSICS)
        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetUseType(SIMPLE_USE)

        -- Default board ID is 1 if not set
        local boardID = self.boardID or 1
        self:SetBoardID(boardID)
        
        -- Initialize notice status
        local plugin = ix.plugin.Get("noticeboard")
        if plugin then
            local key = "noticeBoardNotes" .. boardID
            local notes = ix.data.Get(key, {})
            local hasNotices = #notes > 0
            self:SetNWBool("noticeBoardHasNotices", hasNotices)
        end

        local phys = self:GetPhysicsObject()
        if IsValid(phys) then
            phys:EnableMotion(false)
            phys:Sleep()
        end
    end

    -- Store board ID in entity data
    function ENT:SetBoardID(id)
        self:SetNWInt("noticeBoardID", id)
        self.boardID = id
        
        -- Update notice status when board ID changes
        local plugin = ix.plugin.Get("noticeboard")
        if plugin then
            local key = "noticeBoardNotes" .. id
            local notes = ix.data.Get(key, {})
            self:SetNWBool("noticeBoardHasNotices", #notes > 0)
        end
    end

    function ENT:GetBoardID()
        return self:GetNWInt("noticeBoardID", self.boardID or 1)
    end

    function ENT:Use(activator)
        if not IsValid(activator) or not activator:IsPlayer() then return end

        local plugin = ix.plugin.Get("noticeboard")
        if plugin then
            local boardID = self:GetBoardID()
            -- Update notice status before opening (in case it changed)
            local key = "noticeBoardNotes" .. boardID
            local notes = ix.data.Get(key, {})
            self:SetNWBool("noticeBoardHasNotices", #notes > 0)
            
            plugin:OpenBoard(activator, boardID)
        end
    end

end

if (CLIENT) then
    ENT.PopulateEntityInfo = true
    
    function ENT:OnPopulateEntityInfo(tooltip)
        local name = tooltip:AddRow("name")
        name:SetImportant()
        name:SetText("Noticeboard")
        name:SizeToContents()
        
        -- Request fresh notice status from server every time tooltip is shown
        local boardID = self:GetNWInt("noticeBoardID", 1)
        local entIndex = self:EntIndex()
        
        -- Request status from server
        netstream.Start("ixNoticeBoardCheckStatus", entIndex, boardID)
        
        -- Store callback for when server responds
        if not PLUGIN then PLUGIN = {} end
        if not PLUGIN.noticeStatusCallbacks then PLUGIN.noticeStatusCallbacks = {} end
        
        PLUGIN.noticeStatusCallbacks[entIndex] = function(hasNotices)
            -- Update network variable for caching
            self:SetNWBool("noticeBoardHasNotices", hasNotices)
        end
        
        -- Check current cached value (will be updated by server response for next time)
        local cachedHasNotices = self:GetNWBool("noticeBoardHasNotices", false)
        if cachedHasNotices then
            local desc = tooltip:AddRowAfter("name", "description")
            desc:SetText("There appears to be something posted here.")
            desc:SizeToContents()
        end
    end
end

scripted_ents.Register(ENT, "helix_noticeboard")

