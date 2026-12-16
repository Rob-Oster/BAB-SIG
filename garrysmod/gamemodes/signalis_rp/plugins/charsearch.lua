PLUGIN.name = "Character Search"
PLUGIN.author = "Haven"
PLUGIN.description = "Allows admins to search inventories directly and players to request consented searches nearby."

local pendingSearchRequests = pendingSearchRequests or {}
local activeSearches = activeSearches or {}

local function getCharacterName(client)
    local char = IsValid(client) and client:GetCharacter() or nil
    return char and char:GetName() or (IsValid(client) and client:Name() or "Unknown")
end

ix.config.Add("charSearchDistance", 100, "Maximum range in units for consent-based player inventory searches.", nil, {
    category = "Roleplay",
    data = {min = 0, max = 2000}
})

local function getConfiguredSearchDistance()
    local distance = tonumber(ix.config.Get("charSearchDistance", 100)) or 100
    distance = math.max(math.floor(distance), 0)
    return distance
end

local function isWithinRoleplaySearchDistance(client, target)
    if not IsValid(client) or not IsValid(target) then return false end
    local distance = getConfiguredSearchDistance()
    return client:GetPos():DistToSqr(target:GetPos()) <= (distance * distance)
end

local function collectAmmoSummary(target)
    local summary = {}
    local seen = {}

    for ammoID = 1, 255 do
        local ammoType = game.GetAmmoName(ammoID)
        if ammoType and ammoType ~= "" and not seen[ammoType] then
            seen[ammoType] = true
            local count = target:GetAmmoCount(ammoType)
            if count and count > 0 then
                summary[#summary + 1] = {
                    ammoType = ammoType,
                    count = count,
                }
            end
        end
    end

    table.sort(summary, function(a, b)
        return string.lower(a.ammoType) < string.lower(b.ammoType)
    end)

    return summary
end

local EQUIP_SLOT_LABELS = {
    mask = "Mask",
    mouth = "Mouth",
    back = "Back",
    arms_over = "Arms",
    belt = "Belt",
    bottom_over = "Legs",
    head = "Head",
    eyes = "Eyes",
    face = "Face",
    top_over = "Body",
    hands = "Hands",
    feet_over = "Feet",
    body = "Body",
    hat = "Head",
    bag = "Back",
}

local function formatEquipSlotLabel(category)
    if not category or category == "" then
        return "Slot"
    end

    category = string.lower(tostring(category))

    local equipPlugin = ix.plugin and ix.plugin.list and ix.plugin.list.havensequipmentpane

    if equipPlugin and equipPlugin.GetEquipmentSlotKey then
        local slotKey = equipPlugin:GetEquipmentSlotKey(category)

        if slotKey and EQUIP_SLOT_LABELS[slotKey] then
            return EQUIP_SLOT_LABELS[slotKey]
        end

        if slotKey then
            category = slotKey
        end
    end

    if EQUIP_SLOT_LABELS[category] then
        return EQUIP_SLOT_LABELS[category]
    end

    return string.gsub(category, "_", " ")
end

local function collectEquipSummary(target)
    local summary = {}

    if not IsValid(target) then
        return summary
    end

    local character = target:GetCharacter()
    local charPanel = character and character.GetCharPanel and character:GetCharPanel() or nil

    if not charPanel or not charPanel.slots then
        return summary
    end

    for category, entry in pairs(charPanel.slots) do
        local item = ix.charPanel and ix.charPanel.ResolveSlotItem and ix.charPanel.ResolveSlotItem(entry)

        if item then
            local outfitCategory = item.outfitCategory or category

            -- Light display data only (skin, colours, etc.) so the searcher's client can
            -- draw the item on the equipment pane; skip anything that is not a plain value.
            local displayData = {}

            for key, value in pairs(item.data or {}) do
                local valueType = type(value)

                if (isstring(key) and (valueType == "string" or valueType == "number" or valueType == "boolean")
                    and (valueType != "string" or #value <= 256)) then
                    displayData[key] = value
                end
            end

            summary[#summary + 1] = {
                id = item.id,
                uniqueID = item.uniqueID,
                data = displayData,
                name = (item.GetName and item:GetName()) or tostring(item.name or item.uniqueID or "Item"),
                category = outfitCategory,
                slot = formatEquipSlotLabel(outfitCategory),
            }
        end
    end

    table.sort(summary, function(a, b)
        local slotA = string.lower(tostring(a.slot or ""))
        local slotB = string.lower(tostring(b.slot or ""))

        if slotA == slotB then
            return string.lower(tostring(a.name or "")) < string.lower(tostring(b.name or ""))
        end

        return slotA < slotB
    end)

    return summary
end

local function hasPendingSearchRequest(target)
    if not IsValid(target) then return false end

    for requestID, request in pairs(pendingSearchRequests) do
        if not istable(request) then
            pendingSearchRequests[requestID] = nil
        elseif request.target == target and request.expireTime and request.expireTime >= CurTime() then
            return true
        end
    end

    return false
end

local function isPlayerBeingSearched(target)
    if not IsValid(target) then return false end

    for _, session in pairs(activeSearches) do
        if istable(session) and session.target == target and session.roleplay then
            return true
        end
    end

    return false
end

local function updateSearchState(target)
    if not IsValid(target) then return end

    target:SetNetVar("ixCharSearchPending", hasPendingSearchRequest(target))
    target:SetNetVar("ixCharSearchActive", isPlayerBeingSearched(target))
end

local function updateAllSearchStates()
    local touched = {}

    for _, request in pairs(pendingSearchRequests) do
        if istable(request) and IsValid(request.target) then
            touched[request.target] = true
        end
    end

    for _, session in pairs(activeSearches) do
        if istable(session) and IsValid(session.target) then
            touched[session.target] = true
        end
    end

    for target in pairs(touched) do
        updateSearchState(target)
    end
end

local function removeInventoryReceiverTree(inventory, viewer)
    if not inventory or not IsValid(viewer) then
        return
    end

    if inventory.RemoveReceiver then
        inventory:RemoveReceiver(viewer)
    end

    if not inventory.GetItems then
        return
    end

    for _, item in pairs(inventory:GetItems()) do
        local nested = item and item.GetInventory and item:GetInventory() or nil

        if not nested and item and item.GetData then
            local nestedID = tonumber(item:GetData("id", nil) or nil)
            nested = nestedID and ix.item.inventories[nestedID] or nil
        end

        if nested and nested != inventory then
            removeInventoryReceiverTree(nested, viewer)
        end
    end
end

--- Sync a bag inventory (and ensure it is loaded) to a searcher.
local function syncBagInventoryToViewer(viewer, bagInvID, bagItem)
    if not IsValid(viewer) or not bagInvID then
        return false
    end

    local inventory = ix.item.inventories[bagInvID]

    if inventory then
        if inventory.vars then
            inventory.vars.isBag = inventory.vars.isBag or (bagItem and bagItem.uniqueID) or true
        end

        inventory:AddReceiver(viewer)
        inventory:Sync(viewer)
        return true
    end

    if not bagItem then
        return false
    end

    local width = tonumber(bagItem.invWidth) or 4
    local height = tonumber(bagItem.invHeight) or 2
    local owner = 0

    if bagItem.GetOwner then
        local ownerPly = bagItem:GetOwner()

        if IsValid(ownerPly) and ownerPly.GetCharacter and ownerPly:GetCharacter() then
            owner = ownerPly:GetCharacter():GetID()
        end
    end

    ix.inventory.Restore(bagInvID, width, height, function(inv)
        if not inv or not IsValid(viewer) then
            return
        end

        inv.vars = inv.vars or {}
        inv.vars.isBag = bagItem.uniqueID or true

        if owner and owner != 0 then
            inv:SetOwner(owner, true)
        end

        inv:AddReceiver(viewer)
        inv:Sync(viewer)
    end)

    return true
end

local function syncNestedBagsToViewer(inventory, viewer)
    if not inventory or not IsValid(viewer) or not inventory.GetItems then
        return
    end

    for _, item in pairs(inventory:GetItems()) do
        -- Bags, containers, envelopes (isBag false), etc. — anything with a nested inv id.
        local bagInvID = item and item.GetData and tonumber(item:GetData("id", nil) or nil) or nil

        if bagInvID then
            syncBagInventoryToViewer(viewer, bagInvID, item)
        end
    end
end

local function stopSearchSession(sessionID, reason)
    local session = activeSearches[sessionID]
    if not session then return end

    activeSearches[sessionID] = nil

    local viewer = session.viewer
    local target = session.target
    local inventory = session.inventory
    local charPanel = session.charPanel

    removeInventoryReceiverTree(inventory, viewer)

    if charPanel and charPanel.RemoveReceiver and IsValid(viewer) then
        charPanel:RemoveReceiver(viewer)
    end

    if IsValid(viewer) then
        netstream.Start(viewer, "ixCharSearchStop", sessionID, reason or "")
    end

    if IsValid(target) then
        netstream.Start(target, "ixCharSearchStop", sessionID, reason or "")
        updateSearchState(target)
    end
end

local function openTargetInventory(viewer, target, roleplaySearch)
    if not IsValid(viewer) or not IsValid(target) then return false end

    local targetChar = target:GetCharacter()
    if not targetChar then return false end

    local inventory = targetChar:GetInventory()
    if not inventory then return false end

    inventory:Sync(viewer)
    inventory:AddReceiver(viewer)
    syncNestedBagsToViewer(inventory, viewer)

    local charPanel = targetChar.GetCharPanel and targetChar:GetCharPanel() or nil

    if charPanel then
        if charPanel.AddReceiver then
            charPanel:AddReceiver(viewer)
        end

        if charPanel.Sync then
            charPanel:Sync(viewer)
        end
    end

    local sessionID = string.format("search_%s_%s_%s", viewer:SteamID64() or viewer:EntIndex(), target:SteamID64() or target:EntIndex(), CurTime())

    activeSearches[sessionID] = {
        viewer = viewer,
        target = target,
        inventory = inventory,
        charPanel = charPanel,
        roleplay = roleplaySearch == true,
    }

    netstream.Start(viewer, "ixCharSearchStart", sessionID, true)
    netstream.Start(target, "ixCharSearchStart", sessionID, false, roleplaySearch == true)
    updateSearchState(target)

    -- Sync is networked; delay the open slightly so the client has the inventory table.
    -- The client also retries if the inventory is still missing.
    local ammoSummary = collectAmmoSummary(target)
    local equipSummary = collectEquipSummary(target)
    local invID = inventory:GetID()
    local targetName = targetChar:GetName()

    timer.Simple(0.05, function()
        if not IsValid(viewer) or not activeSearches[sessionID] then
            return
        end

        -- Bags finish restoring asynchronously; push them again before the UI opens.
        syncNestedBagsToViewer(inventory, viewer)
        netstream.Start(viewer, "ixViewInventory", invID, targetName, ammoSummary, sessionID, equipSummary)
    end)

    return true
end

local function sendSearchMe(client, settingKey, fallbackText)
    if not IsValid(client) then return end

    local text = fallbackText

    if client.GetInfo then
        local key = "ix" .. settingKey
        local value = tostring(client:GetInfo(key) or ""):Trim()
        if value == "" then
            return
        end

        text = value
    end

    if text and text ~= "" and ix.command and ix.command.list and ix.command.list.Me then
        ix.command.list.Me:OnRun(client, text)
    end
end

local function beginSearchConsent(requester, target)
    if not IsValid(requester) or not IsValid(target) or not target:IsPlayer() then return false end
    if requester == target then return false end
    if not isWithinRoleplaySearchDistance(requester, target) then
        requester:Notify("You are too far away to search that individual.")
        return false
    end
    if hasPendingSearchRequest(target) then
        requester:Notify("That person already has a pending search request.")
        return false
    end
    if isPlayerBeingSearched(target) then
        requester:Notify("That person is already being searched.")
        return false
    end

    local targetChar = target:GetCharacter()
    local requesterChar = requester:GetCharacter()
    if not targetChar or not requesterChar then return false end

    local requestID = string.format("%s_%s_%s", requester:SteamID64() or requester:EntIndex(), target:SteamID64() or target:EntIndex(), CurTime())
    pendingSearchRequests[requestID] = {
        requester = requester,
        target = target,
        expireTime = CurTime() + 30,
    }

    sendSearchMe(requester, "charSearchRequesterMe", "moves to search this individual thoroughly.")
    netstream.Start(target, "ixCharSearchPrompt", requestID, requester, requesterChar:GetName())
    updateSearchState(target)
    return true
end

if SERVER then
    util.AddNetworkString("ixCharSearchSyncBag")

    --- On-demand bag sync when a searcher hits View before nested bag data arrived.
    net.Receive("ixCharSearchSyncBag", function(_, client)
        if not IsValid(client) then
            return
        end

        local bagInvID = net.ReadUInt(32)
        local itemID = net.ReadUInt(32)

        if not bagInvID or bagInvID == 0 then
            return
        end

        local isSearcher = false

        for _, session in pairs(activeSearches) do
            if istable(session) and session.viewer == client then
                isSearcher = true
                break
            end
        end

        if not isSearcher then
            return
        end

        local bagItem = itemID and itemID != 0 and ix.item.instances[itemID] or nil

        if not bagItem then
            for _, item in pairs(ix.item.instances) do
                if item and item.GetData and tonumber(item:GetData("id", nil)) == bagInvID then
                    bagItem = item
                    break
                end
            end
        end

        syncBagInventoryToViewer(client, bagInvID, bagItem)
    end)

    netstream.Hook("ixCharSearchRequest", function(client, target)
        beginSearchConsent(client, target)
    end)

    netstream.Hook("ixCharSearchRespond", function(target, requestID, accepted)
        local request = pendingSearchRequests[requestID]
        pendingSearchRequests[requestID] = nil

        if not request then return end

        local requester = request.requester
        if not IsValid(target) or target ~= request.target then return end
        updateSearchState(target)
        if not IsValid(requester) then return end
        if request.expireTime < CurTime() then
            requester:Notify("That search request expired.")
            return
        end
        if not accepted then
            requester:Notify(getCharacterName(target) .. " refused the search request.")
            return
        end
        if isPlayerBeingSearched(target) then
            requester:Notify("That person is already being searched.")
            return
        end
        if not isWithinRoleplaySearchDistance(requester, target) then
            requester:Notify("You are too far away to search that individual.")
            return
        end

        sendSearchMe(target, "charSearchTargetMe", "allows themself to be searched thoroughly.")
        if not openTargetInventory(requester, target, true) then
            requester:Notify("Could not open that inventory.")
        end
    end)

    netstream.Hook("ixCharSearchStop", function(client, sessionID)
        local session = activeSearches[sessionID]
        if not session then return end
        if client ~= session.viewer and client ~= session.target then return end

        stopSearchSession(sessionID, "closed")
    end)

    --- Strip an equipped item into the target's searched inventory.
    netstream.Hook("ixCharSearchStrip", function(client, sessionID, itemID)
        local session = activeSearches[sessionID]

        if not session or session.viewer ~= client then
            return
        end

        itemID = tonumber(itemID)

        if not itemID or not IsValid(session.target) then
            return
        end

        local targetChar = session.target:GetCharacter()
        local charPanel = session.charPanel or (targetChar and targetChar.GetCharPanel and targetChar:GetCharPanel())
        local inventory = session.inventory

        if not charPanel or not inventory then
            client:Notify("Could not strip that item.")
            return
        end

        local equipped

        for _, entry in pairs(charPanel.slots or {}) do
            local item = ix.charPanel and ix.charPanel.ResolveSlotItem and ix.charPanel.ResolveSlotItem(entry)

            if item and item.id == itemID then
                equipped = item
                break
            end
        end

        if not equipped then
            client:Notify("That item is no longer equipped.")
            netstream.Start(client, "ixCharSearchEquipUpdate", sessionID, collectEquipSummary(session.target))
            return
        end

        local width = equipped.width or 1
        local height = equipped.height or 1
        local dropX, dropY, bagInv = inventory:FindEmptySlot(width, height, nil, equipped)
        local destInv = bagInv or inventory

        if not dropX or not destInv then
            client:Notify("No room in their inventory to strip that item.")
            return
        end

        local ok = charPanel:Transfer(itemID, destInv:GetID(), dropX, dropY)

        if ok == false then
            client:Notify("Could not strip that item.")
            return
        end

        netstream.Start(client, "ixCharSearchEquipUpdate", sessionID, collectEquipSummary(session.target))
    end)

    --- Strip one reserve ammo type from the target into their inventory (/ammodump rules).
    netstream.Hook("ixCharSearchStripAmmo", function(client, sessionID, ammoType)
        local session = activeSearches[sessionID]

        if not session or session.viewer ~= client then
            return
        end

        if not IsValid(session.target) or not ammoType or ammoType == "" then
            return
        end

        local dump = ix.itemforge and ix.itemforge.DumpAmmoTypeToInventory

        if not isfunction(dump) then
            client:Notify("Ammo strip is unavailable.")
            return
        end

        local normalized = ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(ammoType) or string.lower(tostring(ammoType))
        local ok, result = dump(session.target, normalized)

        if not ok then
            if result == "invalid" then
                client:Notify("Invalid ammo type.")
            else
                client:Notify("Could not strip that ammo.")
            end

            return
        end

        local moved = istable(result) and (result.moved or 0) or 0
        local dropped = istable(result) and (result.dropped or 0) or 0
        local left = istable(result) and (result.left or 0) or 0

        if moved <= 0 and dropped <= 0 and left <= 0 then
            client:Notify("They have none of that ammo reserved.")
        elseif left > 0 then
            client:Notify(string.format("Stripped ammo (%s into inventory, %s dropped, %s left on them).", moved, dropped, left))
        elseif dropped > 0 then
            client:Notify(string.format("Stripped ammo (%s into inventory, %s dropped).", moved, dropped))
        else
            client:Notify(string.format("Stripped %s rounds into their inventory.", moved))
        end

        netstream.Start(client, "ixCharSearchAmmoUpdate", sessionID, collectAmmoSummary(session.target))
    end)

    hook.Add("Think", "ixCharSearchDistanceFailSafe", function()
        local pendingChanged = false

        for requestID, request in pairs(pendingSearchRequests) do
            if not istable(request)
            or not IsValid(request.requester)
            or not IsValid(request.target)
            or (request.expireTime and request.expireTime < CurTime()) then
                if istable(request) and IsValid(request.target) then
                    updateSearchState(request.target)
                end

                pendingSearchRequests[requestID] = nil
                pendingChanged = true
            end
        end

        for sessionID, session in pairs(activeSearches) do
            if not IsValid(session.viewer) or not IsValid(session.target) then
                stopSearchSession(sessionID, "disconnect")
            elseif session.roleplay and not isWithinRoleplaySearchDistance(session.viewer, session.target) then
                stopSearchSession(sessionID, "distance")
            end
        end

        if pendingChanged then
            updateAllSearchStates()
        end
    end)

    hook.Add("PlayerDisconnected", "ixCharSearchDisconnectFailSafe", function(client)
        for requestID, request in pairs(pendingSearchRequests) do
            if istable(request) and (request.requester == client or request.target == client) then
                if IsValid(request.target) then
                    updateSearchState(request.target)
                end

                pendingSearchRequests[requestID] = nil
            end
        end

        for sessionID, session in pairs(activeSearches) do
            if session.viewer == client or session.target == client then
                stopSearchSession(sessionID, "disconnect")
            end
        end

        updateAllSearchStates()
    end)
end

do
    local COMMAND = {}
    COMMAND.arguments = {
        ix.type.string
    }
    COMMAND.adminOnly = true
    COMMAND.superAdminOnly = true

    function COMMAND:OnRun(client, targetName)
        if not client:IsSuperAdmin() then
            client:Notify("This command is restricted to superadmins!")
            return
        end

        local target = nil
        for _, ply in pairs(player.GetAll()) do
            if ply:GetCharacter() and ply:GetCharacter():GetName():lower():find(targetName:lower(), 1, true) then
                target = ply
                break
            end
        end

        if not target then
            client:Notify("Could not find character: " .. targetName)
            return
        end

        if not openTargetInventory(client, target, false) then
            client:Notify("Could not open that inventory.")
        end
    end

    ix.command.Add("CharSearch", COMMAND)
end

function PLUGIN:InitializedSchema()
    if CLIENT then
        ix.setting.Add("charSearchRequesterMe", "moves to search this individual thoroughly.", "Searcher /me text", nil, {
            category = "Roleplay"
        })
        ix.setting.Add("charSearchTargetMe", "allows themself to be searched thoroughly.", "Target /me text", nil, {
            category = "Roleplay"
        })
    end
end

function PLUGIN:GetPlayerEntityMenu(target, options)
    if not CLIENT then return end
    if not IsValid(target) or not target:IsPlayer() or target == LocalPlayer() then return end

    options["Search Individual"] = true
end

function PLUGIN:CanPlayerInteractEntity(client, entity, option, data)
    if option ~= "Search Individual" then return end
    if not IsValid(entity) or not entity:IsPlayer() then return false end
    if entity == client then return false end

    return isWithinRoleplaySearchDistance(client, entity)
end

function PLUGIN:OnPlayerOptionSelected(target, client, option)
    if option ~= "Search Individual" then return end
    if CLIENT then return end
    if not IsValid(target) or not target:IsPlayer() or not IsValid(client) then return end
    if target == client then return end

    beginSearchConsent(client, target)
end

-- Names of everything on a player's equipment pane, published as a net var so other
-- players' look-at tooltips can list what they are wearing.
if SERVER then
    local function refreshWornItemsNetVar(client)
        if not IsValid(client) then return end

        local character = client:GetCharacter()
        local charPanel = character and character.GetCharPanel and character:GetCharPanel() or nil
        local names = {}
        local seen = {}

        if charPanel and charPanel.slots then
            for _, entry in pairs(charPanel.slots) do
                local item = ix.charPanel and ix.charPanel.ResolveSlotItem and ix.charPanel.ResolveSlotItem(entry)

                if item and not seen[item.id or item] then
                    seen[item.id or item] = true
                    names[#names + 1] = (item.GetName and item:GetName()) or tostring(item.name or item.uniqueID or "Item")
                end
            end
        end

        table.sort(names, function(a, b) return string.lower(a) < string.lower(b) end)

        local text = table.concat(names, ", ")
        client:SetNetVar("ixWornItems", text != "" and text or nil)
    end

    -- Equip hooks fire before the slot table settles on unequip, so refresh next tick.
    local function queueWornRefresh(client)
        if not IsValid(client) then return end

        timer.Simple(0, function()
            refreshWornItemsNetVar(client)
        end)
    end

    function PLUGIN:CharPanelItemEquipped(client, item)
        queueWornRefresh(client)
    end

    function PLUGIN:CharPanelItemUnequipped(client, item)
        queueWornRefresh(client)
    end

    function PLUGIN:CharPanelLoaded(character)
        queueWornRefresh(character and character.GetPlayer and character:GetPlayer())
    end

    function PLUGIN:PlayerLoadedCharacter(client, character, lastChar)
        -- Replace any text left over from the previous character, then again once the
        -- equipment pane has had time to load from the database.
        queueWornRefresh(client)

        timer.Simple(2, function()
            refreshWornItemsNetVar(client)
        end)
    end
end

--- Adds the "wearing" line under the description (called from Schema:PopulateCharacterInfo).
function PLUGIN:PopulateCharacterWornInfo(client, character, tooltip)
    if not CLIENT or not IsValid(client) or not tooltip then return end

    local worn = client:GetNetVar("ixWornItems", nil)

    if not isstring(worn) or worn == "" then return end

    local row = tooltip:AddRowAfter("description", "wornItems")
    row:SetMaxWidth(ScrW() * 0.25)
    row:SetText("This person is currently wearing the following items: " .. worn)
    row:SizeToContents()
end

function PLUGIN:PopulateCharacterInfo(client, character, tooltip)
    if not CLIENT or not IsValid(client) or not character or not tooltip then return end

    local hasSearchStatusRow = false

    if client:GetNetVar("ixCharSearchPending", false) then
        local pendingRow = tooltip:AddRowAfter("name", "charsearchPending")
        pendingRow:SetBackgroundColor(Color(120, 195, 255, 255))
        pendingRow:SetText("Someone is attempting to search them.")
        pendingRow:SizeToContents()
        hasSearchStatusRow = true
    end

    if client:GetNetVar("ixCharSearchActive", false) then
        local activeRow = tooltip:AddRowAfter(hasSearchStatusRow and "charsearchPending" or "name", "charsearchActive")
        activeRow:SetBackgroundColor(Color(120, 195, 255, 255))
        activeRow:SetText("They are being searched.")
        activeRow:SizeToContents()
    end
end

if CLIENT then
    local activeSearchFrames = activeSearchFrames or {}
    local activeSearchedSessions = activeSearchedSessions or {}
    local activeSearchPrompts = activeSearchPrompts or {}
    local pendingViewRetries = pendingViewRetries or {}

    local function scrubSearchPanelsFromInv1()
        if not IsValid(ix.gui.inv1) or not istable(ix.gui.inv1.childPanels) then
            return
        end

        for i = #ix.gui.inv1.childPanels, 1, -1 do
            local child = ix.gui.inv1.childPanels[i]

            if not IsValid(child) or child.bCharSearchPanel then
                table.remove(ix.gui.inv1.childPanels, i)
            end
        end
    end

    local function cleanupSearchFrame(frame, sessionID)
        if IsValid(frame) then
            local function scrub(panel)
                if not IsValid(panel) then
                    return
                end

                if panel.bCharSearchPanel and panel.invID then
                    local key = "inv" .. tostring(panel.invID)

                    if ix.gui[key] == panel then
                        ix.gui[key] = nil
                    end
                end

                for _, child in ipairs(panel:GetChildren()) do
                    scrub(child)
                end
            end

            scrub(frame)
        end

        scrubSearchPanelsFromInv1()

        if ix.gui.charSearchFrame == frame then
            ix.gui.charSearchFrame = nil
        end

        if sessionID then
            activeSearchFrames[sessionID] = nil
        end
    end

    local function abortSearchOpen(sessionID, message)
        if message and IsValid(LocalPlayer()) then
            LocalPlayer():Notify(message)
        end

        if sessionID then
            netstream.Start("ixCharSearchStop", sessionID)
            activeSearchFrames[sessionID] = nil
        end
    end

    netstream.Hook("ixCharSearchPrompt", function(requestID, requester, requesterName)
        if not requestID or not IsValid(requester) then return end

        local promptKey = requester:SteamID64() or requester:EntIndex()
        local existingPrompt = activeSearchPrompts[promptKey]

        if IsValid(existingPrompt) then
            existingPrompt:Remove()
            activeSearchPrompts[promptKey] = nil
        end

        local prompt = Derma_Query(
            "Would you like to let " .. tostring(requesterName or requester:Name()) .. " open your inventory?",
            "Inventory Search Request",
            "Yes",
            function()
                activeSearchPrompts[promptKey] = nil
                netstream.Start("ixCharSearchRespond", requestID, true)
            end,
            "No",
            function()
                activeSearchPrompts[promptKey] = nil
                netstream.Start("ixCharSearchRespond", requestID, false)
            end
        )

        if IsValid(prompt) then
            activeSearchPrompts[promptKey] = prompt
            prompt.OnRemove = function()
                if activeSearchPrompts[promptKey] == prompt then
                    activeSearchPrompts[promptKey] = nil
                end
            end
        end
    end)

    netstream.Hook("ixCharSearchStart", function(sessionID, isViewer, roleplaySearch)
        if not sessionID then return end

        if isViewer then
            activeSearchFrames[sessionID] = activeSearchFrames[sessionID] or false
        elseif roleplaySearch then
            activeSearchedSessions[sessionID] = true
        end
    end)

    netstream.Hook("ixCharSearchStop", function(sessionID, reason)
        if not sessionID then return end

        pendingViewRetries[sessionID] = nil

        local frame = activeSearchFrames[sessionID]

        if IsValid(frame) then
            frame._ixSearchClosing = true
            frame:Close()
        end

        cleanupSearchFrame(frame, sessionID)
        activeSearchedSessions[sessionID] = nil
    end)

    hook.Add("HUDPaint", "ixCharSearchNotice", function()
        if table.IsEmpty(activeSearchedSessions) then return end

        local text = "You are currently being searched."
        draw.SimpleTextOutlined(text, "ixMediumFont", ScrW() * 0.5, ScrH() * 0.45, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(0, 0, 0, 220))
    end)

    surface.CreateFont("ixCharSearchRow", {
        font = "Roboto",
        size = 15,
        extended = true,
        weight = 500,
    })
    surface.CreateFont("ixCharSearchRowSm", {
        font = "Roboto",
        size = 13,
        extended = true,
        weight = 500,
    })
    surface.CreateFont("ixCharSearchRowXs", {
        font = "Roboto",
        size = 11,
        extended = true,
        weight = 500,
    })

    local SEARCH_ROW_FONTS = {"ixCharSearchRow", "ixCharSearchRowSm", "ixCharSearchRowXs"}

    local function wrapSearchText(text, font, maxW, maxLines)
        surface.SetFont(font)

        local words = {}

        for word in string.gmatch(tostring(text or ""), "%S+") do
            words[#words + 1] = word
        end

        if #words == 0 then
            return {""}
        end

        local lines = {}
        local current = ""
        local truncated = false

        for i = 1, #words do
            local word = words[i]
            local trial = current == "" and word or (current .. " " .. word)
            local trialW = surface.GetTextSize(trial)

            if trialW <= maxW then
                current = trial
            else
                if current != "" then
                    lines[#lines + 1] = current
                    current = word
                else
                    -- Single word longer than the row — hard-clip it.
                    local clipped = word

                    while surface.GetTextSize(clipped) > maxW and #clipped > 1 do
                        clipped = string.sub(clipped, 1, #clipped - 1)
                    end

                    lines[#lines + 1] = clipped
                    current = ""
                end

                if #lines >= maxLines then
                    truncated = (i < #words) or (current != "" and current != word)
                    current = ""
                    break
                end

                if surface.GetTextSize(current) > maxW then
                    local clipped = current

                    while surface.GetTextSize(clipped) > maxW and #clipped > 1 do
                        clipped = string.sub(clipped, 1, #clipped - 1)
                    end

                    lines[#lines + 1] = clipped
                    current = ""

                    if #lines >= maxLines then
                        truncated = i < #words
                        break
                    end
                end
            end
        end

        if current != "" and #lines < maxLines then
            lines[#lines + 1] = current
        elseif current != "" then
            truncated = true
        end

        if truncated and #lines > 0 then
            local last = lines[#lines] or ""

            while surface.GetTextSize(last .. "...") > maxW and #last > 0 do
                last = string.sub(last, 1, #last - 1)
            end

            lines[#lines] = last .. "..."
        end

        return lines
    end

    local function fitSearchRowText(title, body, maxW, maxH)
        title = tostring(title or "")
        body = tostring(body or "")
        maxW = math.max(8, math.floor(maxW or 8))
        maxH = math.max(8, math.floor(maxH or 8))

        for _, font in ipairs(SEARCH_ROW_FONTS) do
            surface.SetFont(font)
            local _, lineH = surface.GetTextSize("Ay")
            local maxLines = math.min(3, math.max(1, math.floor(maxH / math.max(lineH, 1))))

            local titleLines = wrapSearchText(title, font, maxW, 1)
            local bodyBudget = math.max(1, maxLines - #titleLines)
            local bodyLines = wrapSearchText(body, font, maxW, bodyBudget)
            local lines = {}

            for _, line in ipairs(titleLines) do
                lines[#lines + 1] = line
            end

            for _, line in ipairs(bodyLines) do
                lines[#lines + 1] = line
            end

            local totalH = #lines * lineH

            if totalH <= maxH then
                return font, lines, lineH
            end
        end

        local font = SEARCH_ROW_FONTS[#SEARCH_ROW_FONTS]
        surface.SetFont(font)
        local _, lineH = surface.GetTextSize("Ay")
        local lines = wrapSearchText(title .. " " .. body, font, maxW, 3)

        return font, lines, lineH
    end

    local function addSearchStripRow(parent, sessionID, title, body, onStrip)
        local row = parent:Add("DPanel")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, 6)
        row:SetTall(52)
        row.Paint = function(self, w, h)
            surface.SetDrawColor(25, 25, 25, 220)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(70, 70, 70, 255)
            surface.DrawOutlinedRect(0, 0, w, h)

            local stripW = IsValid(self.stripBtn) and (self.stripBtn:GetWide() + 14) or 70
            local textW = math.max(8, w - stripW - 12)
            local textH = math.max(8, h - 8)
            local font, lines, lineH = fitSearchRowText(title, body, textW, textH)
            local totalH = #lines * lineH
            local y = math.max(4, math.floor((h - totalH) * 0.5))

            surface.SetFont(font)
            surface.SetTextColor(255, 255, 255, 255)

            for _, line in ipairs(lines) do
                surface.SetTextPos(8, y)
                surface.DrawText(line)
                y = y + lineH
            end
        end

        local strip = vgui.Create("DButton", row)
        strip:Dock(RIGHT)
        strip:SetWide(56)
        strip:DockMargin(4, 8, 6, 8)
        strip:SetText("Strip")
        strip.DoClick = function()
            if onStrip then
                onStrip()
            end
        end

        row.stripBtn = strip

        return row
    end

    local function populateAmmoScroll(ammoScroll, sessionID, ammoSummary)
        if not IsValid(ammoScroll) then
            return
        end

        ammoScroll:Clear()

        ammoSummary = istable(ammoSummary) and ammoSummary or {}

        if #ammoSummary == 0 then
            local empty = ammoScroll:Add("DLabel")
            empty:Dock(TOP)
            empty:SetWrap(true)
            empty:SetAutoStretchVertical(true)
            empty:SetText("No reserve ammo.")
            return
        end

        for _, entry in ipairs(ammoSummary) do
            local ammoType = tostring(entry.ammoType or "unknown")
            local count = tostring(entry.count or 0)

            addSearchStripRow(ammoScroll, sessionID, ammoType, count .. " rounds", function()
                if not sessionID then
                    return
                end

                netstream.Start("ixCharSearchStripAmmo", sessionID, ammoType)
            end)
        end
    end

    local function populateEquipScroll(equipScroll, sessionID, equipSummary)
        if not IsValid(equipScroll) then
            return
        end

        equipScroll:Clear()

        equipSummary = istable(equipSummary) and equipSummary or {}

        if #equipSummary == 0 then
            local empty = equipScroll:Add("DLabel")
            empty:Dock(TOP)
            empty:SetWrap(true)
            empty:SetAutoStretchVertical(true)
            empty:SetText("No equipment equipped.")
            return
        end

        for _, entry in ipairs(equipSummary) do
            addSearchStripRow(
                equipScroll,
                sessionID,
                tostring(entry.slot or "Slot"),
                tostring(entry.name or "Item"),
                function()
                    if not sessionID or not entry.id then
                        return
                    end

                    netstream.Start("ixCharSearchStrip", sessionID, entry.id)
                end
            )
        end
    end

    -- Read-only copy of the character equipment pane (same art, slot layout and icons as the
    -- inventory screen). It never touches ix.gui.charPanel or the real char panel, so nothing
    -- here can equip, move or drop anything; stripping goes through ixCharSearchStrip.
    local EQUIP_PANE_BG = Material("havens/vgui/ui_main_inventory_equip.png", "noclamp")

    local function getEquipPlugin()
        return ix.plugin.Get("havensequipmentpane")
    end

    local function equipLayoutAtScale(plugin, slotKey, scale)
        local oldScale = plugin.equipmentBgScale

        plugin.equipmentBgScale = scale
        local layout = plugin:GetEquipmentSlotLayout(slotKey)
        plugin.equipmentBgScale = oldScale

        return layout
    end

    local function equipPaneSize(plugin, scale)
        return math.Round(plugin.equipmentBgNativeW * scale), math.Round(plugin.equipmentBgNativeH * scale)
    end

    local EQUIP_PANE = {}

    function EQUIP_PANE:Init()
        self.icons = {}
        self.occupied = {}
        self.slotMaterials = {}
        self.entrySignature = nil
    end

    function EQUIP_PANE:SetPaneScale(scale)
        self.paneScale = scale

        local plugin = getEquipPlugin()

        if plugin then
            self:SetSize(equipPaneSize(plugin, scale))
        end
    end

    function EQUIP_PANE:Paint(w, h)
        local plugin = getEquipPlugin()

        render.PushFilterMin(TEXFILTER.NONE)
        render.PushFilterMag(TEXFILTER.NONE)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(EQUIP_PANE_BG)
        surface.DrawTexturedRect(0, 0, w, h)

        if plugin then
            for slotKey, slotDef in pairs(plugin.equipmentSlots) do
                if not slotDef.anchor or self.occupied[slotKey] then
                    continue
                end

                local material = self.slotMaterials[slotKey]

                if material == nil then
                    local path = plugin:GetEquipmentSlotMaterialPath(slotKey)

                    material = path != "" and Material(path, "noclamp") or false

                    if material and material:IsError() then
                        material = false
                    end

                    self.slotMaterials[slotKey] = material
                end

                if material then
                    local layout = equipLayoutAtScale(plugin, slotKey, self.paneScale or 1)

                    if layout then
                        surface.SetMaterial(material)
                        surface.DrawTexturedRect(layout.x + layout.iconX, layout.y + layout.iconY, layout.iconW, layout.iconH)
                    end
                end
            end
        end

        render.PopFilterMag()
        render.PopFilterMin()
    end

    --- entries: {id, uniqueID, name, category, data}; onStrip(entry) enables right-click Strip.
    function EQUIP_PANE:SetEntries(entries, onStrip)
        local plugin = getEquipPlugin()

        for _, icon in ipairs(self.icons) do
            if IsValid(icon) then
                icon:Remove()
            end
        end

        self.icons = {}
        self.occupied = {}

        if not plugin then
            return
        end

        local scale = self.paneScale or 1

        for _, entry in ipairs(entries or {}) do
            local item = ix.item.instances[entry.id]

            if (not item or item.uniqueID != entry.uniqueID) and entry.uniqueID and ix.item.list[entry.uniqueID] then
                item = ix.item.New(entry.uniqueID, entry.id)

                if item then
                    item.data = table.Merge(item.data or {}, istable(entry.data) and entry.data or {})
                end
            end

            if not item then
                continue
            end

            local category = item.outfitCategory or entry.category
            local slotKey = plugin:GetEquipmentSlotKey(category)
            local layout = slotKey and equipLayoutAtScale(plugin, slotKey, scale)

            if not layout then
                continue
            end

            for _, occupiedKey in ipairs(plugin:GetItemOccupiedSlotKeys(item)) do
                self.occupied[occupiedKey] = true
            end

            self.occupied[slotKey] = true

            -- A plain DModelPanel: its 3D view is clipped to its own rectangle, unlike the
            -- SpawnIcon-based icons (full-body armor models spilled over the whole pane).
            local icon = vgui.Create("DModelPanel", self)

            icon:SetZPos(999)
            icon:SetSize(layout.panelW, layout.panelH)
            icon:SetPos(layout.x, layout.y)
            icon:SetModel(ix.charPanel.GetItemDisplayModel(item))
            icon:SetMouseInputEnabled(true)

            local ent = icon.Entity

            if IsValid(ent) then
                ent:SetSkin(ix.charPanel.GetItemDisplaySkin(item) or 0)

                local iconCam = item.iconCam

                if istable(iconCam) and iconCam.pos and iconCam.ang then
                    icon:SetCamPos(iconCam.pos)
                    icon:SetLookAng(iconCam.ang)
                    icon:SetFOV(iconCam.fov or 45)
                else
                    -- Frame the model's bounds from a three-quarter angle.
                    local mins, maxs = ent:GetRenderBounds()
                    local center = (mins + maxs) * 0.5
                    local radius = math.max((maxs - mins):Length() * 0.5, 1)

                    icon:SetFOV(35)
                    icon:SetLookAt(center)
                    icon:SetCamPos(center + Vector(1, 1, 0.45):GetNormalized() * radius * 2.4)
                end
            end

            icon.LayoutEntity = function() end

            local exIcon = item.exRender and ikon and ikon:GetIcon(item.uniqueID) or nil
            local basePaint = icon.Paint

            icon.Paint = function(this, w, h)
                if exIcon then
                    local bounds = {x = layout.iconX, y = layout.iconY, w = layout.iconW, h = layout.iconH}
                    local fit = math.min(bounds.w / math.max(exIcon:Width(), 1), bounds.h / math.max(exIcon:Height(), 1))
                    local texW, texH = math.floor(exIcon:Width() * fit), math.floor(exIcon:Height() * fit)

                    surface.SetMaterial(exIcon)
                    surface.SetDrawColor(color_white)
                    surface.DrawTexturedRect(bounds.x + math.floor((bounds.w - texW) * 0.5), bounds.y + math.floor((bounds.h - texH) * 0.5), texW, texH)
                else
                    basePaint(this, w, h)
                end

                local schemaColor = ix.config.Get("color") or color_white

                surface.SetDrawColor(schemaColor.r, schemaColor.g, schemaColor.b, 180)
                surface.DrawOutlinedRect(0, 0, w, h)
            end

            if icon.SetHelixTooltip then
                icon:SetHelixTooltip(function(tooltip)
                    ix.hud.PopulateItemTooltip(tooltip, item)
                end)
            end

            -- Read-only: no dragging or dropping, right-click only offers Strip.
            icon.OnMousePressed = function(this, code)
                if code != MOUSE_RIGHT or not onStrip then
                    return
                end

                local menu = DermaMenu()

                menu:AddOption("Strip", function()
                    onStrip(entry)
                end):SetImage("icon16/delete.png")

                menu:Open()
            end
            icon.OnMouseReleased = function() end

            self.icons[#self.icons + 1] = icon
        end
    end

    vgui.Register("ixCharSearchEquipPane", EQUIP_PANE, "DPanel")

    local function collectOwnEquipEntries()
        local entries = {}
        local character = LocalPlayer():GetCharacter()
        local charPanel = character and character.GetCharPanel and character:GetCharPanel() or nil

        if not charPanel or not charPanel.slots then
            return entries
        end

        for category, slotEntry in pairs(charPanel.slots) do
            local item = ix.charPanel.ResolveSlotItem(slotEntry)

            if item then
                entries[#entries + 1] = {
                    id = item.id,
                    uniqueID = item.uniqueID,
                    category = item.outfitCategory or category,
                }
            end
        end

        table.sort(entries, function(a, b)
            return a.id < b.id
        end)

        return entries
    end

    local function equipEntriesSignature(entries)
        local ids = {}

        for _, entry in ipairs(entries or {}) do
            ids[#ids + 1] = tostring(entry.id)
        end

        table.sort(ids)

        return table.concat(ids, ",")
    end

    --- Docked column with a title above a read-only equipment pane.
    local function createEquipColumn(frame, side, title, scale)
        local plugin = getEquipPlugin()

        if not plugin then
            return
        end

        local paneW, paneH = equipPaneSize(plugin, scale)

        local column = vgui.Create("DPanel", frame)
        column:Dock(side)
        column:SetWide(paneW + 16)
        column:DockMargin(side == LEFT and 0 or 8, 0, side == LEFT and 8 or 0, 0)
        column.Paint = function(_, w, h)
            surface.SetDrawColor(35, 35, 35, 245)
            surface.DrawRect(0, 0, w, h)
        end

        local label = vgui.Create("DLabel", column)
        label:Dock(TOP)
        label:DockMargin(8, 8, 8, 6)
        label:SetFont("ixMediumFont")
        label:SetText(title)
        label:SetTall(24)

        local pane = vgui.Create("ixCharSearchEquipPane", column)
        pane:SetPaneScale(scale)
        pane:Dock(TOP)
        pane:DockMargin(8, 0, 8, 0)
        pane:SetTall(paneH)

        return column, pane, paneW
    end

    --- Keeps a search grid in step with its inventory data. Moves between the two grids
    --- reparent icons optimistically and the server's Set/Remove replies don't always
    --- redraw the destination, so items could vanish from the screen while the data (and
    --- the real inventory) was correct. Only acts on a mismatch that persists for two
    --- checks, so in-flight moves are left alone.
    local function reconcileSearchGrid(panel)
        if not IsValid(panel) or not panel.invID then
            return
        end

        local inv = ix.item.inventories[panel.invID]

        if not inv or not inv.slots or not inv.GetItems then
            return
        end

        local present = {}

        for _, item in pairs(inv:GetItems(true)) do
            present[item.id] = item
        end

        panel.panels = panel.panels or {}

        local bad = false

        for id, item in pairs(present) do
            local icon = panel.panels[id]

            if not IsValid(icon) then
                bad = true
            elseif icon:GetParent() != panel and item.invID == panel.invID then
                bad = true
            end
        end

        for id, icon in pairs(panel.panels) do
            if IsValid(icon) and icon:GetParent() == panel and not present[id] then
                bad = true
            end
        end

        if not bad then
            panel._ixReconcileStrikes = 0
            return
        end

        panel._ixReconcileStrikes = (panel._ixReconcileStrikes or 0) + 1

        if panel._ixReconcileStrikes < 2 or dragndrop.IsDragging() then
            return
        end

        panel._ixReconcileStrikes = 0

        for id, icon in pairs(panel.panels) do
            if IsValid(icon) then
                local item = present[id]

                -- Stale icon (item left this inventory) or one stranded in the other grid.
                if (icon:GetParent() == panel and not item) or (item and icon:GetParent() != panel) then
                    for _, slot in ipairs(icon.slots or {}) do
                        if IsValid(slot) and slot.item == icon then
                            slot.item = nil
                        end
                    end

                    icon:Remove()
                    panel.panels[id] = nil
                end
            else
                panel.panels[id] = nil
            end
        end

        -- Rebuild adds an icon for every item that does not have one.
        panel:SetInventory(inv)
    end

    local function buildSearchFrame(inventory, targetName, ammoSummary, sessionID, equipSummary)
        if IsValid(ix.gui.charSearchFrame) then
            local old = ix.gui.charSearchFrame
            old._ixSearchClosing = true
            old:Close()
            cleanupSearchFrame(old, old._ixSearchSessionID)
        end

        local character = LocalPlayer():GetCharacter()
        local myInventory = character and character:GetInventory()

        if not myInventory then
            abortSearchOpen(sessionID, "Could not open search: your inventory is not ready.")
            return
        end

        -- Build both grids first so the window can be sized around their real width.
        -- (The divider used to hand each one half of the leftover space, which cut slots off.)
        local myInv = vgui.Create("ixInventory")
        myInv.bCharSearchPanel = true
        myInv:SetInventory(myInventory)
        myInv:SetPaintedManually(false)

        local theirInv = vgui.Create("ixInventory")
        theirInv.bCharSearchPanel = true
        theirInv:SetInventory(inventory)
        theirInv:SetPaintedManually(false)

        local myGridW = math.max(myInv:GetWide(), 200)
        local theirGridW = math.max(theirInv:GetWide(), 200)

        local equipPlugin = getEquipPlugin()
        local nativePaneW = equipPlugin and equipPlugin.equipmentBgNativeW or 301
        local screenW = ScrW() - 20
        local inventoriesW = myGridW + theirGridW + 10 + 12
        local fixedW = 260 + 8 + 20 -- ammo/equipment list + frame padding
        local paneScale

        -- Biggest pane size that still leaves both grids their full width.
        for _, candidate in ipairs({1.5, 1, 0.75, 0.5}) do
            local columnsW = 2 * (math.Round(nativePaneW * candidate) + 24)

            if inventoriesW + fixedW + columnsW <= math.min(screenW, 2400) then
                paneScale = candidate
                break
            end
        end

        paneScale = paneScale or 0.5

        local columnsW = 2 * (math.Round(nativePaneW * paneScale) + 24)
        local frameW = math.min(screenW, math.max(inventoriesW + fixedW + columnsW, 1200))

        local frame = vgui.Create("DFrame")

        frame:SetSize(frameW, math.min(ScrH() - 40, 950))
        frame:Center()
        frame:SetTitle("Searching: " .. tostring(targetName or "Unknown"))
        frame:MakePopup()
        frame._ixSearchSessionID = sessionID
        frame.bCharSearchFrame = true

        ix.gui.charSearchFrame = frame

        local closeButton = vgui.Create("DButton", frame)
        closeButton:SetText("Close")
        closeButton:Dock(BOTTOM)
        closeButton:DockMargin(0, 5, 0, 0)
        closeButton.DoClick = function()
            frame:Close()
        end

        frame.OnClose = function(self)
            cleanupSearchFrame(self, sessionID)

            if self._ixSearchClosing then return end
            if sessionID then
                netstream.Start("ixCharSearchStop", sessionID)
            end
        end

        local ammoPanel = vgui.Create("DPanel", frame)
        ammoPanel:Dock(RIGHT)
        ammoPanel:SetWide(260)
        ammoPanel:DockMargin(8, 0, 0, 0)
        ammoPanel.Paint = function(_, w, h)
            surface.SetDrawColor(35, 35, 35, 245)
            surface.DrawRect(0, 0, w, h)
        end

        local ammoTitle = vgui.Create("DLabel", ammoPanel)
        ammoTitle:Dock(TOP)
        ammoTitle:DockMargin(8, 8, 8, 6)
        ammoTitle:SetFont("ixMediumFont")
        ammoTitle:SetText("Reserve Ammo")
        ammoTitle:SetTall(24)

        local ammoScroll = vgui.Create("DScrollPanel", ammoPanel)
        ammoScroll:Dock(TOP)
        ammoScroll:SetTall(280)
        ammoScroll:DockMargin(8, 0, 8, 4)
        frame.searchAmmoScroll = ammoScroll

        populateAmmoScroll(ammoScroll, sessionID, ammoSummary)

        local equipTitle = vgui.Create("DLabel", ammoPanel)
        equipTitle:Dock(TOP)
        equipTitle:DockMargin(8, 8, 8, 6)
        equipTitle:SetFont("ixMediumFont")
        equipTitle:SetText("Equipment Slots")
        equipTitle:SetTall(24)

        local equipScroll = vgui.Create("DScrollPanel", ammoPanel)
        equipScroll:Dock(FILL)
        equipScroll:DockMargin(8, 0, 8, 8)
        frame.searchEquipScroll = equipScroll

        populateEquipScroll(equipScroll, sessionID, equipSummary)

        -- Your equipment on the left, theirs on the right (next to the ammo/equipment list).
        local myColumn, myPane, panePixelW = createEquipColumn(frame, LEFT, "Your Equipment", paneScale)
        local theirColumn, theirPane = createEquipColumn(frame, RIGHT, tostring(targetName or "Their") .. "'s Equipment", paneScale)

        if IsValid(myPane) then
            local lastSignature

            myColumn.Think = function(this)
                if (this._nextCheck or 0) > CurTime() then
                    return
                end

                this._nextCheck = CurTime() + 0.5

                local entries = collectOwnEquipEntries()
                local signature = equipEntriesSignature(entries)

                if signature != lastSignature then
                    lastSignature = signature
                    myPane:SetEntries(entries, nil)
                end
            end
        end

        if IsValid(theirPane) then
            frame.searchTheirEquipPane = theirPane
            frame.searchTheirEquipStrip = function(entry)
                if sessionID and entry and entry.id then
                    netstream.Start("ixCharSearchStrip", sessionID, entry.id)
                end
            end

            theirPane:SetEntries(equipSummary, frame.searchTheirEquipStrip)
        end

        local content = vgui.Create("DPanel", frame)
        content:Dock(FILL)
        content.Paint = nil

        local split = vgui.Create("DHorizontalDivider", content)
        split:Dock(FILL)
        split:SetLeftWidth(myGridW)
        split:SetDividerWidth(10)

        split:SetLeft(myInv)
        split:SetRight(theirInv)

        -- Register the target grid so Helix slot updates (and our multi-panel
        -- sync) can find it. Bag popups already use ix.gui["inv"..id].
        local theirInvID = inventory:GetID()
        frame._searchTheirInvID = theirInvID
        ix.gui["inv" .. theirInvID] = theirInv

        frame.searchMyInv = myInv
        frame.searchTheirInv = theirInv

        -- Invisible watcher that reconciles both grids a few times a second.
        local watcher = vgui.Create("DPanel", frame)
        watcher:SetSize(0, 0)
        watcher:SetMouseInputEnabled(false)
        watcher.Paint = nil
        watcher.Think = function(this)
            if (this._nextCheck or 0) > CurTime() then
                return
            end

            this._nextCheck = CurTime() + 0.3

            reconcileSearchGrid(myInv)
            reconcileSearchGrid(theirInv)
        end

        if sessionID then
            activeSearchFrames[sessionID] = frame
        end
    end

    local function tryOpenViewInventory(inventoryID, targetName, ammoSummary, sessionID, equipSummary, attempts)
        attempts = attempts or 0

        if sessionID and pendingViewRetries[sessionID] == false then
            return
        end

        local inventory = ix.item.inventories[inventoryID]

        if inventory and inventory.slots then
            if sessionID then
                pendingViewRetries[sessionID] = nil
            end

            buildSearchFrame(inventory, targetName, ammoSummary, sessionID, equipSummary)
            return
        end

        -- Inventory:Sync is networked; the client often receives ixViewInventory first.
        if attempts >= 30 then
            if sessionID then
                pendingViewRetries[sessionID] = nil
            end

            abortSearchOpen(sessionID, "Could not load that inventory (sync timed out). Search cancelled.")
            return
        end

        if sessionID then
            pendingViewRetries[sessionID] = true
        end

        timer.Simple(0.1, function()
            tryOpenViewInventory(inventoryID, targetName, ammoSummary, sessionID, equipSummary, attempts + 1)
        end)
    end

    netstream.Hook("ixViewInventory", function(inventoryID, targetName, ammoSummary, sessionID, equipSummary)
        tryOpenViewInventory(inventoryID, targetName, ammoSummary, sessionID, equipSummary, 0)
    end)

    netstream.Hook("ixCharSearchEquipUpdate", function(sessionID, equipSummary)
        local frame = sessionID and activeSearchFrames[sessionID]

        if not IsValid(frame) or not IsValid(frame.searchEquipScroll) then
            return
        end

        populateEquipScroll(frame.searchEquipScroll, sessionID, equipSummary)

        if IsValid(frame.searchTheirEquipPane) then
            frame.searchTheirEquipPane:SetEntries(equipSummary, frame.searchTheirEquipStrip)
        end
    end)

    netstream.Hook("ixCharSearchAmmoUpdate", function(sessionID, ammoSummary)
        local frame = sessionID and activeSearchFrames[sessionID]

        if not IsValid(frame) or not IsValid(frame.searchAmmoScroll) then
            return
        end

        populateAmmoScroll(frame.searchAmmoScroll, sessionID, ammoSummary)
    end)
end
