util.AddNetworkString("ixOpenNoticeUI")

-- Configuration
ix.config.Add("noticeboardConsumePaper", true, "If true, consume 1 paper when posting a notice, gain 1 when removing.", nil, {
    category = "Noticeboard"
})

ix.config.Add("noticeboardAllowWrittenPaper", true, "If true, allow consuming paper with content (with confirmation popup).", nil, {
    category = "Noticeboard"
})

local boards = {
    [1] = "helix_noticeboard",
    [2] = "helix_noticeboard2",
    [3] = "helix_noticeboard3",
    [4] = "helix_noticeboard4",
    [5] = "helix_noticeboard5",
    [6] = "helix_noticeboard6"
}

local function key(id)
    return "noticeBoardNotes" .. id
end

function PLUGIN:SaveData()
    local data = {}

    for id, class in pairs(boards) do
        data[id] = {}
        for _, ent in ipairs(ents.FindByClass(class)) do
            data[id][#data[id] + 1] = { ent:GetPos(), ent:GetAngles() }
        end
    end

    ix.data.Set("noticeBoards", data)
end

function PLUGIN:LoadData()
    local data = ix.data.Get("noticeBoards", {})

    for id, class in pairs(boards) do
        for _, v in ipairs(data[id] or {}) do
            local ent = ents.Create(class)
            ent:SetPos(v[1])
            ent:SetAngles(v[2])
            ent:Spawn()
            ent:PhysicsInit(SOLID_VPHYSICS)
            
            -- Freeze the physics object to prevent falling
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                phys:EnableMotion(false)
                phys:Sleep()
            end
        end
    end
end

netstream.Hook("ixNoticeUpdate", function(client, boardID, index, text, owner, label)
    local notes = ix.data.Get(key(boardID), {})
    
    -- If creating a new notice (not editing), check if paper is required
    if not notes[index] then
        local consumePaper = ix.config.Get("noticeboardConsumePaper", true)
        
        -- Only check paper requirement if not admin and config requires it
        if not client:IsAdmin() and consumePaper then
            local char = client:GetCharacter()
            if not char then return end
            
            local inv = char:GetInventory()
            local hasPaper = false
            
            for _, item in pairs(inv:GetItems()) do
                if item.uniqueID == "paper" then
                    hasPaper = true
                    break
                end
            end
            
            if not hasPaper then
                client:Notify("You need paper to create a notice.")
                return
            end
        end
    end

    if not notes[index] then
        notes[#notes + 1] = { owner = owner, label = label, text = text }
    else
        notes[index].text = text
    end

    ix.data.Set(key(boardID), notes)
end)

netstream.Hook("ixNoticeRemove", function(client, boardID, index)
    local notes = ix.data.Get(key(boardID), {})
    
    -- Get notice data before removing
    local notice = notes[index]
    if not notice then return end
    
    local noticeTitle = notice.label or ""
    local noticeText = notice.text or ""
    
    -- Remove the notice
    table.remove(notes, index)
    ix.data.Set(key(boardID), notes)
    
    -- Give paper back if config enabled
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
            
            -- Check if item exists
            if not ix.item.list["paper"] then
                ErrorNoHalt("[Noticeboard] Paper item 'paper' not found in item registry!\n")
                -- Still try to drop it on the floor
                local spawnPos = client:GetPos() + client:GetForward() * 50 + Vector(0, 0, 10)
                ix.item.Spawn("paper", spawnPos, nil, function(spawnedItem, entity)
                    if IsValid(spawnedItem) then
                        if paperData.title then
                            spawnedItem:SetData("title", paperData.title)
                        end
                        if paperData.pages then
                            spawnedItem:SetData("pages", paperData.pages)
                        end
                        if paperData.owner then
                            spawnedItem:SetData("owner", paperData.owner)
                        end
                    end
                end, paperData)
                client:Notify("The paper with the notice's contents was dropped on the floor.")
                return
            end
            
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
                    
                    -- Use SetPages method if available (from sh_writing.lua) - this also sets owner
                    if item.SetPages and paperData.pages and #paperData.pages > 0 then
                        item:SetPages(paperData.pages, char)
                    elseif paperData.pages and #paperData.pages > 0 then
                        item:SetData("pages", paperData.pages)
                        if paperData.owner then
                            item:SetData("owner", paperData.owner)
                        end
                    end
                    
                    -- Save the item to persist data
                    if item.Save then
                        item:Save()
                    end
                    
                    client:Notify("You received a paper with the notice's contents.")
                end
            else
                -- Inventory might be full or there's another issue, drop it on the floor
                local spawnPos = client:GetPos() + client:GetForward() * 50 + Vector(0, 0, 10)
                
                ix.item.Spawn("paper", spawnPos, nil, function(spawnedItem, entity)
                    if IsValid(spawnedItem) then
                        -- Set the paper's data immediately in the callback
                        if paperData.title and paperData.title ~= "" then
                            spawnedItem:SetData("title", paperData.title)
                        end
                        
                        if paperData.pages and #paperData.pages > 0 then
                            spawnedItem:SetData("pages", paperData.pages)
                        end
                        
                        if paperData.owner then
                            spawnedItem:SetData("owner", paperData.owner)
                        end
                    end
                end, paperData)
                
                client:Notify("The paper with the notice's contents was dropped on the floor.")
            end
        end
    end
    end
end)

-- Helper function to check if paper has content
local function paperHasContent(item)
    if not item or not item.GetData then return false end
    local title = item:GetData("title", "") or ""
    local pages = item:GetData("pages", {}) or {}
    
    if string.len(title) > 0 then
        return true
    end
    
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

-- Helper function to get paper content
local function getPaperContent(item)
    if not item or not item.GetData then return "", "" end
    local title = item:GetData("title", "") or ""
    local pages = item:GetData("pages", {}) or {}
    local text = ""
    
    -- Combine all pages if they exist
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
                    text = text .. (text ~= "" and "\n\n" or "") .. pageText
                end
            end
        end
    end
    return title, text
end

netstream.Hook("ixNoticeTakePaper", function(client, boardID, paperID)
    if not ix.config.Get("noticeboardConsumePaper", true) then return end
    
    local char = client:GetCharacter()
    if not char then return end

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

function PLUGIN:OpenBoard(client, id)
    netstream.Start(client, "ixOpenNoticeUI", id, ix.data.Get(key(id), {}))
end
