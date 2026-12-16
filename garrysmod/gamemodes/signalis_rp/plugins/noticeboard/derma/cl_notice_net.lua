netstream.Hook("ixOpenNoticeUI", function(boardID, notes)
    local panelName = "noticeBoard" .. boardID

    if not vgui.GetControlTable(panelName) then
        ErrorNoHalt("[Noticeboard] Missing panel: " .. panelName .. "\n")
        return
    end

    -- If panel is already open, check if we need to recreate it
    if IsValid(PLUGIN and PLUGIN.currentPanel) then
        local existingPanel = PLUGIN.currentPanel
        
        -- If boardID changed, we need to recreate with the new panel type
        if existingPanel.boardID ~= boardID then
            existingPanel:Remove()
            -- Create new panel with correct boardID
            local pnl = vgui.Create(panelName)
            if not PLUGIN then PLUGIN = {} end
            PLUGIN.currentPanel = pnl
            pnl:populate(notes)
            return
        else
            -- Same boardID, just refresh the data
            existingPanel:populate(notes)
            return
        end
    end

    -- Panel not open, create new one
    local pnl = vgui.Create(panelName)
    if not PLUGIN then PLUGIN = {} end
    PLUGIN.currentPanel = pnl
    pnl:populate(notes)
end)

-- Hook for receiving paper when removing notice
netstream.Hook("ixNoticeGivePaper", function()
    -- Paper is automatically added by server, just notify user
    LocalPlayer():Notify("You received a paper.")
end)

-- Hook for receiving paper pages data from server
netstream.Hook("ixNoticePaperPages", function(paperID, pages)
    -- Call the callback if it exists
    if paperID and PLUGIN and PLUGIN.pendingPaperCallbacks and PLUGIN.pendingPaperCallbacks[paperID] then
        PLUGIN.pendingPaperCallbacks[paperID](pages)
        PLUGIN.pendingPaperCallbacks[paperID] = nil  -- Clear callback
    end
end)

-- Hook for receiving notice status from server
netstream.Hook("ixNoticeBoardStatus", function(entIndex, hasNotices)
    -- Call the callback if it exists
    if entIndex and PLUGIN and PLUGIN.noticeStatusCallbacks and PLUGIN.noticeStatusCallbacks[entIndex] then
        PLUGIN.noticeStatusCallbacks[entIndex](hasNotices)
        PLUGIN.noticeStatusCallbacks[entIndex] = nil  -- Clear callback
    end
    
    -- Also update the entity's network variable for caching
    local ent = Entity(entIndex)
    if IsValid(ent) then
        ent:SetNWBool("noticeBoardHasNotices", hasNotices)
    end
end)