PLUGIN.name = "Noticeboard"
PLUGIN.author = "Total Refactor/Rewrite by Haven, Original by Astral"
PLUGIN.description = "A notice board."

-- Include entity file
if SERVER then
    AddCSLuaFile("entities/helix_noticeboard.lua")
end
include("entities/helix_noticeboard.lua")

-- Configuration
ix.config.Add("noticeboardConsumePaper", true, "If true, consume 1 paper when posting a notice, gain 1 when removing.", nil, {
    category = "Noticeboard"
})

ix.config.Add("noticeboardAllowWrittenPaper", true, "If true, allow consuming paper with content (with confirmation popup).", nil, {
    category = "Noticeboard"
})

-- Single entity class for all noticeboards
local NOTICEBOARD_CLASS = "helix_noticeboard"

local function dataKey(id)
    return "noticeBoardNotes" .. id
end

-- Function to update all entities for a board ID with whether they have notices
local function updateBoardEntities(boardID)
    local notes = ix.data.Get(dataKey(boardID), {})
    local hasNotices = #notes > 0
    
    -- Update all entities with this board ID
    for _, ent in ipairs(ents.FindByClass(NOTICEBOARD_CLASS)) do
        if IsValid(ent) and ent:GetBoardID() == boardID then
            ent:SetNWBool("noticeBoardHasNotices", hasNotices)
        end
    end
end

-- =========================================================
-- ===================== SERVER ============================
-- =========================================================
if (SERVER) then
    util.AddNetworkString("ixOpenNoticeUI")

    -- Entity persistence
    function PLUGIN:SaveData()
        local data = {}

        -- Save all noticeboard entities with their board IDs
        for _, ent in ipairs(ents.FindByClass(NOTICEBOARD_CLASS)) do
            if IsValid(ent) then
                local boardID = ent:GetBoardID() or 1
                if not data[boardID] then
                    data[boardID] = {}
                end
                data[boardID][#data[boardID] + 1] = { 
                    ent:GetPos(), 
                    ent:GetAngles(),
                    boardID 
                }
            end
        end

        ix.data.Set("noticeBoards", data)
    end

    function PLUGIN:LoadData()
        local data = ix.data.Get("noticeBoards", {})

        -- Dedupe: skip saved rows that duplicate a live noticeboard so repeated
        -- loads stay idempotent instead of stacking copies.
        local existing = {}

        for _, ent in ipairs(ents.FindByClass(NOTICEBOARD_CLASS)) do
            if (IsValid(ent)) then
                existing[#existing + 1] = ent:GetPos()
            end
        end

        -- Handle both old format (by entity class) and new format (by board ID)
        for key, entities in pairs(data) do
            -- Check if this is old format (key is a number representing board ID, or it's an entity class name)
            local boardID = nil
            local isOldFormat = false
            
            -- Try to determine if this is old format (entity class names like "helix_noticeboard2")
            if type(key) == "string" and (key:match("helix_noticeboard") or key:match("nut_noticeboard")) then
                -- Old format - extract board ID from class name or use key as board ID
                local numMatch = key:match("(%d+)$")
                boardID = numMatch and tonumber(numMatch) or 1
                isOldFormat = true
            elseif type(key) == "number" then
                -- New format - key is the board ID
                boardID = key
            else
                -- Try to convert key to number
                boardID = tonumber(key) or 1
            end
            
            for _, v in ipairs(entities) do
                local pos = v and v[1]
                local dup = false

                if (isvector(pos)) then
                    for _, p in ipairs(existing) do
                        if (p:DistToSqr(pos) < 256) then
                            dup = true
                            break
                        end
                    end
                end

                if (dup) then
                    continue
                end

                if (isvector(pos)) then
                    existing[#existing + 1] = pos
                end

                local ent = ents.Create(NOTICEBOARD_CLASS)
                if IsValid(ent) then
                    -- Restore board ID - check if v[3] exists (new format) or use boardID from key
                    local savedBoardID = nil
                    if v[3] then
                        -- New format with board ID in v[3]
                        savedBoardID = v[3]
                    else
                        -- Old format or no board ID saved - use boardID from key
                        savedBoardID = boardID
                    end
                    
                    ent.boardID = savedBoardID
                    
                    ent:SetPos(v[1])
                    ent:SetAngles(v[2])
                    ent:Spawn()
                    ent:PhysicsInit(SOLID_VPHYSICS)

                    -- Set board ID after spawn to ensure network vars work
                    if ent.SetBoardID then
                        ent:SetBoardID(savedBoardID)
                    end

                    local phys = ent:GetPhysicsObject()
                    if IsValid(phys) then
                        phys:EnableMotion(false)
                        phys:Sleep()
                    end
                end
            end
        end
        
        -- Update all entities with their notice status
        -- First, update all board IDs that have data
        for boardID, _ in pairs(data) do
            local numBoardID = tonumber(boardID) or 1
            updateBoardEntities(numBoardID)
        end
        
        -- Also update all existing entities to ensure they have correct status
        timer.Simple(1, function()
            for _, ent in ipairs(ents.FindByClass(NOTICEBOARD_CLASS)) do
                if IsValid(ent) then
                    local boardID = ent:GetBoardID()
                    if boardID then
                        updateBoardEntities(boardID)
                    end
                end
            end
        end)
    end

    -- ===================== DATA =====================

    -- Helper function to check if paper has content
    local function paperHasContent(item)
        if not item or not item.GetData then return false end

        if (ix.writing and ix.writing.ItemHasContent and ix.writing.ItemHasContent(item)) then
            return true
        end

        local title = item:GetData("title", "") or ""
        
        if string.len(title) > 0 then
            return true
        end

        local writtenCount = tonumber(item:GetData("writtenCount", nil))

        if writtenCount and writtenCount > 0 then
            return true
        end

        local pages = item:GetData("pages", {}) or {}
        
        if pages and #pages > 0 then
            for _, page in ipairs(pages) do
                if page then
                    local pageText = ""
                    if istable(page) then
                        pageText = page.text or ""
                    elseif isstring(page) then
                        pageText = page
                    end
                    if string.len(pageText) > 0 then
                        return true
                    end
                end
            end
        end
        
        return false
    end

    netstream.Hook("ixNoticeUpdate", function(client, boardID, index, text, owner, label)
        local key = dataKey(boardID)
        local notes = ix.data.Get(key, {})
        
        local char = client:GetCharacter()
        if not char then return end
        local clientCharID = char:GetID()

        if not notes[index] then
            -- Creating new notice - use client's character ID as owner
            notes[#notes + 1] = {
                owner = clientCharID,
                label = label,
                text = text
            }
        else
            -- Editing existing notice - verify permissions
            local noticeOwner = notes[index].owner
            if not client:IsAdmin() and noticeOwner ~= clientCharID then
                -- Non-admin trying to edit someone else's notice
                client:Notify("You can only edit your own notices.")
                return
            end
            notes[index].text = text
        end

        ix.data.Set(key, notes)
        
        -- Update entities with notice status
        updateBoardEntities(boardID)
    end)

    netstream.Hook("ixNoticeRemove", function(client, boardID, index)
        local key = dataKey(boardID)
        local notes = ix.data.Get(key, {})
        
        -- Get notice data before removing
        local notice = notes[index]
        if not notice then 
            return 
        end
        
        -- Verify permissions - non-admins can only remove their own notices
        local char = client:GetCharacter()
        if not char then return end
        local clientCharID = char:GetID()
        local noticeOwner = notice.owner
        
        if not client:IsAdmin() and noticeOwner ~= clientCharID then
            -- Non-admin trying to remove someone else's notice
            client:Notify("You can only remove your own notices.")
            return
        end
        
        local noticeTitle = notice.label or ""
        local noticeText = notice.text or ""
        
        -- Remove the notice
        table.remove(notes, index)
        ix.data.Set(key, notes)
        
        -- Update entities with notice status
        updateBoardEntities(boardID)
        
        -- Give paper back if config enabled (no admin check - everyone gets paper back)
        if ix.config.Get("noticeboardConsumePaper", true) then
            local char = client:GetCharacter()
            if char then
                local inv = char:GetInventory()
                
                -- Prepare paper data
                local paperData = {}
                if noticeTitle and noticeTitle ~= "" then
                    paperData.title = noticeTitle
                end
                
                if noticeText and noticeText ~= "" then
                    -- Split text into pages if needed (max 2 pages based on sh_paper.lua)
                    -- Pages should be stored as strings, not {text = ...} tables
                    local pages = {}
                    local maxPages = 2
                    local maxCharsPerPage = 1000 -- Approximate characters per page
                    
                    if string.len(noticeText) <= maxCharsPerPage then
                        -- Fits in one page - store as string
                        pages[1] = noticeText
                    else
                        -- Split into pages - store as strings
                        local remainingText = noticeText
                        for i = 1, maxPages do
                            if string.len(remainingText) > 0 then
                                local pageText = string.sub(remainingText, 1, maxCharsPerPage)
                                remainingText = string.sub(remainingText, maxCharsPerPage + 1)
                                pages[i] = pageText
                            end
                        end
                    end
                    
                    paperData.pages = pages
                end
                
                paperData.owner = char:GetID()
                
                -- Try to add to inventory first
                local itemID = inv:Add("paper")
                
                if itemID then
                    -- Find the item we just added by iterating through inventory
                    local item = nil
                    for _, invItem in pairs(inv:GetItems()) do
                        if invItem:GetID() == itemID and invItem.uniqueID == "paper" then
                            item = invItem
                            break
                        end
                    end
                    
                    -- If not found by ID, find the most recently added blank paper
                    if not item then
                        for _, invItem in pairs(inv:GetItems()) do
                            if invItem.uniqueID == "paper" then
                                local hasContent = paperHasContent(invItem)
                                if not hasContent then
                                    item = invItem
                                    break
                                end
                            end
                        end
                    end
                    
                    if item then
                        -- Set title first
                        if paperData.title and paperData.title ~= "" then
                            item:SetData("title", paperData.title)
                        end
                        
                        -- Set pages - try SetPages method first, then fallback to SetData
                        if paperData.pages and #paperData.pages > 0 then
                            if item.SetPages then
                                item:SetPages(paperData.pages, char)
                            else
                                item:SetData("pages", paperData.pages)
                                if paperData.owner then
                                    item:SetData("owner", paperData.owner)
                                end
                            end
                        end
                        
                        -- Save the item to persist data
                        if item.Save then
                            item:Save()
                        end
                        
                        client:Notify("You received a paper with the notice's contents.")
                    end
                else
                    -- Inventory is full or can't add, drop it on the floor
                    local spawnPos = client:GetPos() + client:GetForward() * 50 + Vector(0, 0, 10)
                    
                    ix.item.Spawn("paper", spawnPos, nil, function(spawnedItem, entity)
                        if IsValid(spawnedItem) then
                            -- Set the paper's data immediately in the callback
                            if paperData.title and paperData.title ~= "" then
                                spawnedItem:SetData("title", paperData.title)
                            end
                            
                            if paperData.pages and #paperData.pages > 0 then
                                if spawnedItem.SetPages then
                                    spawnedItem:SetPages(paperData.pages, char)
                                else
                                    spawnedItem:SetData("pages", paperData.pages)
                                    if paperData.owner then
                                        spawnedItem:SetData("owner", paperData.owner)
                                    end
                                end
                            end
                            
                            if spawnedItem.Save then
                                spawnedItem:Save()
                            end
                        end
                    end, paperData)
                    
                    client:Notify("Your inventory is full. The paper with the notice's contents was dropped on the floor.")
                end
            end
        end
    end)

    netstream.Hook("ixNoticeTakePaper", function(client, boardID, paperID)
        if not ix.config.Get("noticeboardConsumePaper", true) then 
            return 
        end
        
        local char = client:GetCharacter()
        if not char then 
            return 
        end

        local inv = char:GetInventory()
        local paperToRemove = nil
        
        -- If paperID is provided, try to find that specific paper first
        if paperID then
            for _, item in pairs(inv:GetItems()) do
                if item:GetID() == paperID and item.uniqueID == "paper" then
                    paperToRemove = item
                    break
                end
            end
        end
        
        -- If not found by ID, find by priority (blank first, then written)
        if not paperToRemove then
            local blankPaper = nil
            local writtenPaper = nil
            
            for _, item in pairs(inv:GetItems()) do
                if item.uniqueID == "paper" then
                    if not paperHasContent(item) then
                        blankPaper = item
                        break
                    elseif not writtenPaper then
                        writtenPaper = item
                    end
                end
            end
            
            paperToRemove = blankPaper or writtenPaper
        end
        
        if paperToRemove then
            -- If it's written paper and not allowed, don't remove (client should have checked, but double-check)
            if paperHasContent(paperToRemove) and not ix.config.Get("noticeboardAllowWrittenPaper", true) then
                return
            end
            
            -- Remove the paper (client already has the data)
            -- NO ADMIN CHECK - everyone consumes paper if config requires it
            paperToRemove:Remove()
            client:Notify("You used a paper to create the notice.")
        end
    end)

    netstream.Hook("ixNoticeGivePaper", function(client)
        if not ix.config.Get("noticeboardConsumePaper", true) then return end
        
        local char = client:GetCharacter()
        if not char then return end

        local inv = char:GetInventory()
        if inv:Add("paper") then
            -- Paper added successfully
        end
    end)

    function PLUGIN:OpenBoard(client, boardID)
        -- Update entities before opening (in case notices were added/removed)
        updateBoardEntities(boardID)
        
        local notes = ix.data.Get(dataKey(boardID), {})
        
        -- Add character names to notes for display
        local notesWithNames = {}
        for i, note in ipairs(notes) do
            local noteCopy = table.Copy(note)
            -- Get character name and player name from owner ID
            if note.owner then
                local char = ix.char.loaded[note.owner]
                if char then
                    local charName = char:GetName()
                    local player = char:GetPlayer()
                    if player and IsValid(player) then
                        local playerName = player:GetName()
                        noteCopy.ownerName = charName .. " (" .. playerName .. ")"
                    else
                        noteCopy.ownerName = charName
                    end
                else
                    noteCopy.ownerName = "Unknown"
                end
            end
            notesWithNames[i] = noteCopy
        end
        
        netstream.Start(client, "ixOpenNoticeUI", boardID, notesWithNames)
    end

    -- Hook to set board ID (admin only)
    netstream.Hook("ixNoticeBoardSetID", function(client, entIndex, boardID)
        if not IsValid(client) or not client:IsAdmin() then return end
        if not boardID or boardID < 1 or boardID > 512 then return end

        local ent = Entity(entIndex)
        if IsValid(ent) and ent:GetClass() == NOTICEBOARD_CLASS then
            if ent.SetBoardID then
                ent:SetBoardID(boardID)
                client:Notify("Board ID set to " .. boardID)
                
                -- Small delay to ensure client panel is closed, then reopen
                timer.Simple(0.2, function()
                    if IsValid(client) then
                        local plugin = ix.plugin.Get("noticeboard")
                        if plugin then
                            plugin:OpenBoard(client, boardID)
                        end
                    end
                end)
            end
        end
    end)


    -- Hook to get paper pages data from server
    netstream.Hook("ixNoticeGetPaperPages", function(client, paperID)
        if not paperID then return end
        
        local char = client:GetCharacter()
        if not char then return end
        
        local inv = char:GetInventory()
        local paperItem = nil
        
        -- Find the paper item
        for _, item in pairs(inv:GetItems()) do
            if item:GetID() == paperID and item.uniqueID == "paper" then
                paperItem = item
                break
            end
        end
        
        if paperItem then
            local writingPlugin = ix.plugin.Get("writing")
            local pages = writingPlugin and writingPlugin:GetWritingPages(paperItem, false)
                or paperItem:GetData("pages")
            netstream.Start(client, "ixNoticePaperPages", paperID, pages)
        end
    end)
    
    -- Hook to check notice status for tooltip
    netstream.Hook("ixNoticeBoardCheckStatus", function(client, entIndex, boardID)
        if not boardID or boardID < 1 or boardID > 512 then return end
        
        local notes = ix.data.Get(dataKey(boardID), {})
        local hasNotices = #notes > 0
        
        -- Send status back to client
        netstream.Start(client, "ixNoticeBoardStatus", entIndex, hasNotices)
    end)
end
