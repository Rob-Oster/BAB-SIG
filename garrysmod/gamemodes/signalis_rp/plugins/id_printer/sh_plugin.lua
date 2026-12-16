local PLUGIN = PLUGIN
PLUGIN.name = "ID Printer"
PLUGIN.author = "Haven"
PLUGIN.description = "Adds a dropped ID printer item that can print replacement ID cards for nearby characters."

PLUGIN.PRINT_RADIUS = 256
PLUGIN.PRINT_SOUND = "ambient/machines/keyboard7_clicks_enter.wav"
PLUGIN.SPAWN_YAW_OFFSET = 90
PLUGIN.SPAWN_FLAT_ROTATION = 90
PLUGIN.MAX_TEXT_LEN = 48

-- Must match the bodygroup *name* on the ID card model (Hammer / context menu: Body Groups → … → department row).
-- If printing does not change department visuals, open the model in the spawnmenu and copy the exact subgroup name here.
PLUGIN.ID_CARD_DEPARTMENT_BODYGROUP_NAME = "Departament"

-- Order and indices match the model’s department submenu (0 = first option).
PLUGIN.departments = {
    {label = "Standard", index = 0},
    {label = "Medical", index = 1},
    {label = "Kitchen", index = 2},
    {label = "Storage", index = 3},
    {label = "Engineer", index = 4},
    {label = "Mining", index = 5},
    {label = "Protektor", index = 6},
    {label = "Investigation", index = 7},
    {label = "Administration", index = 8},
    {label = "Notfal", index = 9},
    {label = "Centcom", index = 10},
    {label = "Civiladm", index = 11}
}

ix.config.Add("idPrinterCanPrintOwn", false, "Whether players can print their own ID cards using the ID printer.", nil, {
    category = "ID Printer"
})

ix.config.Add("idPrinterCanPrintOthers", true, "Whether players can print other players' ID cards using the ID printer.", nil, {
    category = "ID Printer"
})

PLUGIN.classPrintProfiles = {
    ADLR = {itemID = "id_adlr", skin = 13, includeCharId = true},
    EULR = {itemID = "id_eulr", skin = 1, includeCharId = true},
    KLBR = {itemID = "id_klbr", skin = 11, includeCharId = true},
    KNCR = {itemID = "id_kncr", skin = 12, includeCharId = true},
    LSTR = {itemID = "id_lstr", skin = 6, includeCharId = true},
    STAR = {itemID = "id_star", skin = 5, includeCharId = true},
    STCR = {itemID = "id_stcr", skin = 8, includeCharId = true},
    SAPR = {itemID = "id_sapr", skin = 18, includeCharId = true},
    ALKR = {itemID = "id_alkr", skin = 17, includeCharId = true},
    MNHR = {itemID = "id_card", skin = 4, includeCharId = true},
    ARAR = {itemID = "id_arar", skin = 3, includeCharId = true},
    TUBR = {itemID = "id_tubr", skin = 19, includeCharId = true},
    ABTR = {itemID = "id_abtr", skin = 13, includeCharId = true},
    SPTR = {itemID = "id_sptr", skin = 11, includeCharId = true},
    WRNR = {itemID = "id_wrnr", skin = 13, includeCharId = true},
    SGLR = {itemID = "id_sglr", skin = 11, includeCharId = true},
    FKLR = {itemID = "id_fklr", skin = 7, includeCharId = true},
    STCRI = {itemID = "id_stcr", skin = 6, includeCharId = true},
    EULRI = {itemID = "id_eulr", skin = 5, includeCharId = true},
    ADLRI = {itemID = "id_adlr", skin = 8, includeCharId = true}
}

PLUGIN.printableCardIDs = {
    id_card = true,
    id_adlr = true,
    id_eulr = true,
    id_klbr = true,
    id_kncr = true,
    id_lstr = true,
    id_star = true,
    id_stcr = true,
    id_sapr = true,
    id_alkr = true,
    id_mnhr = true,
    id_arar = true,
    id_tubr = true,
    id_abtr = true,
    id_sptr = true,
    id_wrnr = true,
    id_sglr = true,
    id_fklr = true
}

function PLUGIN:GetPrintProfile(character)
    if (not character) then
        return nil
    end

    local classTable
    if (character.vars and character.vars.class) then
        classTable = ix.class.GetClass(character.vars.class)
    elseif (character.GetClass) then
        classTable = ix.class.GetClass(character:GetClass())
    end

    if (classTable and classTable.shortName) then
        local profile = self.classPrintProfiles[string.upper(classTable.shortName)]
        if (profile and ix.item.list[profile.itemID]) then
            return table.Copy(profile)
        end

        local guessedID = "id_" .. string.lower(tostring(classTable.shortName))
        if (ix.item.list[guessedID]) then
            return {
                itemID = guessedID,
                skin = ix.item.list[guessedID].skin or 0,
                includeCharId = true
            }
        end
    end

    local faction = ix.faction.indices[character:GetFaction() or -1]
    if (faction and faction.name and string.find(string.lower(faction.name), "gestalt", 1, true)) then
        return {
            itemID = "id_card",
            skin = 0,
            includeCharId = false
        }
    end

    return nil
end

function PLUGIN:ExtractCharacterNickname(characterName)
    if (not isstring(characterName) or characterName == "") then
        return nil
    end

    local nickname = string.match(characterName, "'([^']+)'")
    if (nickname and nickname ~= "") then
        return nickname
    end

    return nil
end

function PLUGIN:StripNicknameFromCharacterName(characterName)
    if (not isstring(characterName) or characterName == "") then
        return characterName or ""
    end

    local stripped = characterName

    if (string.find(stripped, "'.*' ")) then
        stripped = string.gsub(stripped, "'.*' ", "")
    elseif (string.find(stripped, " '.*'")) then
        stripped = string.gsub(stripped, " '.*'", "")
    else
        stripped = string.gsub(stripped, "%s*'[^']+'%s*", " ")
    end

    stripped = string.Trim(string.gsub(stripped, "%s+", " "))
    return stripped
end

function PLUGIN:GetDepartmentCount()
    return istable(self.departments) and #self.departments or 0
end

-- Bodygroup value for the ID model’s department subgroup (Ultimate Itemforge: ITEM.bodygroup-style table).
function PLUGIN:GetDepartmentBodygroupTable(modelBodygroupIndex)
    local name = self.ID_CARD_DEPARTMENT_BODYGROUP_NAME
    if (not isstring(name) or name == "") then
        return nil
    end

    local idx = math.floor(tonumber(modelBodygroupIndex) or 0)
    if (idx < 0) then
        idx = 0
    end

    return {[name] = idx}
end

if (SERVER) then
    util.AddNetworkString("ixIDPrinterOpenMenu")
    util.AddNetworkString("ixIDPrinterRequestPrint")

    function PLUGIN:GetIssuedDate()
        local date = os.date("*t")
        local signalisYear = (date and date.year and (date.year - 1948)) or 0
        return string.format("%02d/%02d/%04d", date.day or 1, date.month or 1, signalisYear)
    end

    function PLUGIN:ResolvePrinterItem(printerEntity, hintedItemID)
        if (not IsValid(printerEntity) or printerEntity:GetClass() ~= "ix_item") then
            return nil
        end

        local item

        if (hintedItemID) then
            item = ix.item.instances[hintedItemID] or ix.item.instances[tostring(hintedItemID)]
        end

        if (not item and printerEntity.ixItemID) then
            item = ix.item.instances[printerEntity.ixItemID] or ix.item.instances[tostring(printerEntity.ixItemID)]
        end

        if (not item and printerEntity.GetItem and isfunction(printerEntity.GetItem)) then
            item = printerEntity:GetItem()
        end

        if (not item and ix.item.instances) then
            for _, inst in pairs(ix.item.instances) do
                if (inst and IsValid(inst.entity) and inst.entity == printerEntity) then
                    item = inst
                    break
                end
            end
        end

        if (not item or item.uniqueID ~= "id_printer") then
            return nil
        end

        return item
    end

    function PLUGIN:ApplyPrintedCardData(itemInstance, printData)
        if (not itemInstance or not itemInstance.SetData) then
            return false
        end

        itemInstance:SetData("issued", printData.issued)
        itemInstance:SetData("name", printData.name)
        itemInstance:SetData("skin", printData.skin)
        itemInstance:SetData("printedByIDPrinter", true)

        if (printData.charId != nil) then
            itemInstance:SetData("charId", printData.charId)
        end

        if (printData.knownAliases != nil) then
            itemInstance:SetData("knownAliases", printData.knownAliases)
        else
            itemInstance:SetData("knownAliases", nil)
        end

        if (printData.rank != nil) then
            itemInstance:SetData("rank", printData.rank)
        end

        if (printData.organization != nil) then
            itemInstance:SetData("organization", printData.organization)
        end

        if (istable(printData.bodygroup)) then
            itemInstance:SetData("bodygroup", printData.bodygroup)
            itemInstance.bodygroup = table.Copy(printData.bodygroup)
        else
            itemInstance:SetData("bodygroup", nil)
            itemInstance.bodygroup = nil
        end

        if (isstring(printData.departmentLabel) and printData.departmentLabel ~= "") then
            itemInstance:SetData("departmentLabel", printData.departmentLabel)
        else
            itemInstance:SetData("departmentLabel", nil)
        end

        if (itemInstance.Save) then
            itemInstance:Save()
        end

        return true
    end

    function PLUGIN:ApplyItemforgeBodygroupsToEntity(entity, itemInstance)
        if (not IsValid(entity) or not itemInstance) then
            return
        end

        local def = itemInstance.uniqueID and ix.item.list[itemInstance.uniqueID]
        local bg = (def and istable(def.bodygroup) and def.bodygroup) or (itemInstance.GetBodygroups and itemInstance:GetBodygroups() or itemInstance.bodygroup or {})

        if (istable(bg) and not table.IsEmpty(bg)) then
            for k, v in pairs(bg) do
                local idx = isnumber(k) and k or (entity.FindBodygroupByName and entity:FindBodygroupByName(tostring(k)))
                if (idx ~= nil and idx >= 0) then
                    entity:SetBodygroup(idx, tonumber(v) or 0)
                end
            end
        end
    end

    function PLUGIN:HydratePrintedCardBodygroup(itemInstance)
        if (not itemInstance or not itemInstance.GetData or not itemInstance.uniqueID or not self.printableCardIDs[itemInstance.uniqueID]) then
            return
        end

        local fromData = itemInstance:GetData("bodygroup", nil)
        if (istable(fromData) and next(fromData)) then
            itemInstance.bodygroup = table.Copy(fromData)
        end
    end

    function PLUGIN:HydrateInventoryBodygroups(inventory)
        if (not inventory or not inventory.GetItems) then
            return
        end

        for _, itemInstance in pairs(inventory:GetItems()) do
            self:HydratePrintedCardBodygroup(itemInstance)
        end
    end

    hook.Add("CharacterLoaded", "ixIDPrinterHydrateCardBodygroups", function(character)
        local plugin = ix.plugin.Get("id_printer")
        if (not plugin or not character or not character.GetInventory) then
            return
        end

        local inv = character:GetInventory()
        if (inv) then
            plugin:HydrateInventoryBodygroups(inv)
        end
    end)

    function PLUGIN:GetNearbyPrintableCharacters(printerEntity, radius)
        local results = {}

        for _, entity in ipairs(ents.FindInSphere(printerEntity:GetPos(), radius)) do
            if (IsValid(entity) and entity:IsPlayer()) then
                local character = entity:GetCharacter()
                if (character) then
                    local profile = self:GetPrintProfile(character)
                    if (profile) then
                        results[#results + 1] = {
                            charID = character:GetID(),
                            name = character:GetName()
                        }
                    end
                end
            end
        end

        table.sort(results, function(a, b)
            return string.lower(a.name) < string.lower(b.name)
        end)

        return results
    end

    function PLUGIN:GetPrinterDropPosition(printerEntity, client)
        local center = printerEntity:WorldSpaceCenter()
        local forward = printerEntity:GetForward()

        if (math.abs(forward.z) > 0.8 and IsValid(client)) then
            forward = client:GetForward()
            forward.z = 0
            forward:Normalize()
        end

        local angledForward = forward:Angle()
        angledForward:RotateAroundAxis(vector_up, self.SPAWN_YAW_OFFSET)
        local correctedForward = angledForward:Forward()

        local ejectPos = center + (correctedForward * 20) + Vector(0, 0, 6)
        local endPos = center + (correctedForward * 28) + Vector(0, 0, 6)

        local blockedTrace = util.TraceHull({
            start = ejectPos,
            endpos = endPos,
            mins = Vector(-6, -6, 0),
            maxs = Vector(6, 6, 10),
            mask = MASK_SOLID
        })

        if (blockedTrace.StartSolid or blockedTrace.Hit) then
            return nil
        end

        return ejectPos, angledForward
    end

    function PLUGIN:OpenPrinterMenu(client, item)
        if (not IsValid(client) or not item) then
            return
        end

        if (not IsValid(item.entity)) then
            client:Notify("The printer must be placed on the ground.")
            return
        end

        local printerEntity = item.entity
        local radius = self.PRINT_RADIUS

        if (client:GetPos():DistToSqr(printerEntity:GetPos()) > (radius * radius)) then
            client:Notify("You are too far away from the ID printer.")
            return
        end

        local targets = self:GetNearbyPrintableCharacters(printerEntity, radius)
        if (#targets == 0) then
            client:Notify("No printable characters were found nearby.")
            return
        end

        net.Start("ixIDPrinterOpenMenu")
            net.WriteUInt(item.id or item:GetID(), 32)
            net.WriteEntity(printerEntity)
            net.WriteUInt(#targets, 8)
            for _, data in ipairs(targets) do
                net.WriteUInt(data.charID, 32)
                net.WriteString(data.name)
            end
        net.Send(client)
    end

    net.Receive("ixIDPrinterRequestPrint", function(_, client)
        if (not IsValid(client)) then
            return
        end

        local plugin = ix.plugin.Get("id_printer")
        if (not plugin) then
            client:Notify("ID printer plugin is unavailable.")
            return
        end

        local itemID = net.ReadUInt(32)
        local printerEntity = net.ReadEntity()
        local targetCharID = net.ReadUInt(32)
        local knownAliasesInput = string.Trim(net.ReadString() or "")
        local rankInput = string.Trim(net.ReadString() or "")
        local organizationInput = string.Trim(net.ReadString() or "")
        local departmentIndex = net.ReadUInt(4)

        local item = plugin:ResolvePrinterItem(printerEntity, itemID)
        if (not item or not IsValid(printerEntity)) then
            client:Notify("That printer is no longer available.")
            return
        end

        local radius = plugin.PRINT_RADIUS

        if (client:GetPos():DistToSqr(printerEntity:GetPos()) > (radius * radius)) then
            client:Notify("You are too far away from the ID printer.")
            return
        end

        local targetPlayer
        for _, entity in ipairs(ents.FindInSphere(printerEntity:GetPos(), radius)) do
            if (IsValid(entity) and entity:IsPlayer()) then
                local character = entity:GetCharacter()
                if (character and character:GetID() == targetCharID) then
                    targetPlayer = entity
                    break
                end
            end
        end

        if (not IsValid(targetPlayer)) then
            client:Notify("That target is no longer within range.")
            return
        end

        local targetCharacter = targetPlayer:GetCharacter()
        if (not targetCharacter) then
            client:Notify("Target character is invalid.")
            return
        end

        local clientCharacter = client:GetCharacter()
        if (not clientCharacter) then
            client:Notify("Your character is invalid.")
            return
        end

        local isPrintingOwnCard = (clientCharacter:GetID() == targetCharacter:GetID())
        if (isPrintingOwnCard and not ix.config.Get("idPrinterCanPrintOwn", false)) then
            client:Notify("Printing your own ID card is currently disabled.")
            return
        end

        if ((not isPrintingOwnCard) and not ix.config.Get("idPrinterCanPrintOthers", true)) then
            client:Notify("Printing other people's ID cards is currently disabled.")
            return
        end

        local profile = plugin:GetPrintProfile(targetCharacter)
        if (not profile) then
            client:Notify("No ID template exists for that character.")
            return
        end

        local itemIDToPrint = profile.itemID
        if (not ix.item.list[itemIDToPrint]) then
            client:Notify("The ID template item could not be found.")
            return
        end

        if (#knownAliasesInput > plugin.MAX_TEXT_LEN) then
            knownAliasesInput = string.sub(knownAliasesInput, 1, plugin.MAX_TEXT_LEN)
        end

        if (#rankInput > plugin.MAX_TEXT_LEN) then
            rankInput = string.sub(rankInput, 1, plugin.MAX_TEXT_LEN)
        end

        if (#organizationInput > plugin.MAX_TEXT_LEN) then
            organizationInput = string.sub(organizationInput, 1, plugin.MAX_TEXT_LEN)
        end

        local issuedDate = plugin:GetIssuedDate()

        local printData = {
            skin = profile.skin or 0,
            name = plugin:StripNicknameFromCharacterName(targetCharacter:GetName()),
            issued = issuedDate,
            printedByIDPrinter = true
        }

        if (profile.includeCharId) then
            printData.charId = targetCharacter:GetID()
        end

        if (knownAliasesInput ~= "") then
            printData.knownAliases = knownAliasesInput
        end

        if (rankInput ~= "") then
            printData.rank = rankInput
        end

        if (organizationInput ~= "") then
            printData.organization = organizationInput
        end

        local deptCount = plugin:GetDepartmentCount()
        if (deptCount > 0) then
            if (departmentIndex >= deptCount) then
                departmentIndex = 0
            end

            local deptRow = plugin.departments[departmentIndex + 1]
            local bgIndex = deptRow and deptRow.index or departmentIndex
            printData.bodygroup = plugin:GetDepartmentBodygroupTable(bgIndex)
            printData.departmentLabel = deptRow and deptRow.label or nil
        end

        local spawnPos, spawnAng = plugin:GetPrinterDropPosition(printerEntity, client)
        if (not spawnPos) then
            client:Notify("ID printing failed: no valid space in front of the printer.")
            return
        end

        if (spawnAng) then
            local flattenedAng = Angle(spawnAng.p, spawnAng.y, spawnAng.r)
            flattenedAng:RotateAroundAxis(flattenedAng:Right(), plugin.SPAWN_FLAT_ROTATION)
            spawnAng = flattenedAng
        end

        ix.item.Spawn(itemIDToPrint, spawnPos, function(spawnedItem, spawnedEntity)
            local worldEntity = spawnedEntity
            local spawnedInstance

            if (not IsValid(worldEntity) and IsValid(spawnedItem)) then
                worldEntity = spawnedItem
            end

            if (istable(spawnedItem) and spawnedItem.SetData) then
                spawnedInstance = spawnedItem
            elseif (istable(spawnedEntity) and spawnedEntity.SetData) then
                spawnedInstance = spawnedEntity
            end

            if (not spawnedInstance and isnumber(spawnedItem)) then
                spawnedInstance = ix.item.instances[spawnedItem] or ix.item.instances[tostring(spawnedItem)]
            elseif (not spawnedInstance and isnumber(spawnedEntity)) then
                spawnedInstance = ix.item.instances[spawnedEntity] or ix.item.instances[tostring(spawnedEntity)]
            end

            if (not spawnedInstance and IsValid(worldEntity) and worldEntity.ixItemID) then
                spawnedInstance = ix.item.instances[worldEntity.ixItemID] or ix.item.instances[tostring(worldEntity.ixItemID)]
            end

            local applied = plugin:ApplyPrintedCardData(spawnedInstance, printData)

            if (IsValid(worldEntity)) then
                worldEntity:SetPos(spawnPos)
                if (spawnAng) then
                    worldEntity:SetAngles(spawnAng)
                end

                if (spawnedInstance) then
                    plugin:ApplyItemforgeBodygroupsToEntity(worldEntity, spawnedInstance)
                end

                local physObj = worldEntity:GetPhysicsObject()
                if (IsValid(physObj)) then
                    physObj:Wake()
                end
            else
                client:Notify("ID printing failed: world entity was not created.")
                return
            end

            local function resolveInstanceFromEntity()
                if (spawnedInstance and spawnedInstance.SetData) then
                    return spawnedInstance
                end

                if (IsValid(worldEntity) and worldEntity.ixItemID) then
                    return ix.item.instances[worldEntity.ixItemID] or ix.item.instances[tostring(worldEntity.ixItemID)]
                end
            end

            if (not applied) then
                timer.Simple(0, function()
                    local delayed = resolveInstanceFromEntity()
                    if (delayed) then
                        plugin:ApplyPrintedCardData(delayed, printData)
                        if (IsValid(worldEntity)) then
                            plugin:ApplyItemforgeBodygroupsToEntity(worldEntity, delayed)
                        end
                    end
                end)
            end

            timer.Simple(0.2, function()
                local delayed = resolveInstanceFromEntity()
                if (delayed) then
                    plugin:ApplyPrintedCardData(delayed, printData)
                    if (IsValid(worldEntity)) then
                        plugin:ApplyItemforgeBodygroupsToEntity(worldEntity, delayed)
                    end
                end
            end)
        end, spawnAng, printData)

        for _, entity in ipairs(ents.FindInSphere(printerEntity:GetPos(), radius)) do
            if (IsValid(entity) and entity:IsPlayer()) then
                entity:EmitSound(plugin.PRINT_SOUND, 70, 100, 1)
            end
        end

        client:Notify("Printed ID card for " .. targetCharacter:GetName() .. ".")
    end)
else
    function PLUGIN:SetupCardTooltipOverrides()
        if (SERVER or not istable(ix.item.list)) then
            return
        end

        local plugin = self

        for uniqueID, itemTable in pairs(ix.item.list) do
            if (plugin.printableCardIDs[uniqueID] and not itemTable._idPrinterDescriptionWrapped) then
                itemTable._idPrinterDescriptionWrapped = true
                local oldGetDescription = itemTable.GetDescription

                itemTable.GetDescription = function(item, ...)
                    local desc = oldGetDescription and oldGetDescription(item, ...) or item.description or ""

                    if (not item:GetData("printedByIDPrinter", false)) then
                        return desc
                    end

                    local knownAliases = item:GetData("knownAliases", nil)
                    if (knownAliases and knownAliases ~= "") then
                        desc = desc .. "\nKnown Aliases: " .. tostring(knownAliases)
                    end

                    local rank = item:GetData("rank", nil)
                    if (rank and rank ~= "") then
                        desc = desc .. "\nRank: " .. tostring(rank)
                    end

                    local organization = item:GetData("organization", nil)
                    if (organization and organization ~= "") then
                        desc = desc .. "\nOrganization: " .. tostring(organization)
                    end

                    local departmentLabel = item:GetData("departmentLabel", nil)
                    if (departmentLabel and departmentLabel ~= "") then
                        desc = desc .. "\nDepartment: " .. tostring(departmentLabel)
                    end

                    return desc
                end
            end

        end
    end

    function PLUGIN:InitializedPlugins()
        self:SetupCardTooltipOverrides()

        timer.Simple(1, function()
            local plugin = ix and ix.plugin and ix.plugin.Get and ix.plugin.Get("id_printer")
            if (plugin and plugin.SetupCardTooltipOverrides) then
                plugin:SetupCardTooltipOverrides()
            end
        end)
    end

    net.Receive("ixIDPrinterOpenMenu", function()
        local itemID = net.ReadUInt(32)
        local printerEntity = net.ReadEntity()
        local count = net.ReadUInt(8)

        local entries = {}
        for i = 1, count do
            entries[i] = {
                charID = net.ReadUInt(32),
                name = net.ReadString()
            }
        end

        local frame = vgui.Create("DFrame")
        frame:SetTitle("Print ID Card")
        frame:SetSize(380, 268)
        frame:Center()
        frame:MakePopup()

        local combo = vgui.Create("DComboBox", frame)
        combo:Dock(TOP)
        combo:DockMargin(8, 8, 8, 0)
        combo:SetValue("Select nearby character...")

        for _, entry in ipairs(entries) do
            combo:AddChoice(entry.name, entry.charID)
        end

        local deptCombo = vgui.Create("DComboBox", frame)
        deptCombo:Dock(TOP)
        deptCombo:DockMargin(8, 8, 8, 0)
        deptCombo:SetValue("Department")

        local pluginRef = ix and ix.plugin and ix.plugin.Get and ix.plugin.Get("id_printer")
        local deptList = pluginRef and istable(pluginRef.departments) and pluginRef.departments or {}
        for i, dept in ipairs(deptList) do
            if (dept and dept.label) then
                deptCombo:AddChoice(dept.label, i - 1)
            end
        end

        if (#deptList > 0) then
            deptCombo:ChooseOptionID(1)
        end

        local knownAliasesEntry = vgui.Create("DTextEntry", frame)
        knownAliasesEntry:Dock(TOP)
        knownAliasesEntry:DockMargin(8, 8, 8, 0)
        knownAliasesEntry:SetPlaceholderText("Known Aliases (optional)")

        local rankEntry = vgui.Create("DTextEntry", frame)
        rankEntry:Dock(TOP)
        rankEntry:DockMargin(8, 8, 8, 0)
        rankEntry:SetPlaceholderText("Rank (optional)")

        local organizationEntry = vgui.Create("DTextEntry", frame)
        organizationEntry:Dock(TOP)
        organizationEntry:DockMargin(8, 6, 8, 0)
        organizationEntry:SetPlaceholderText("Organization (optional)")

        local printButton = vgui.Create("DButton", frame)
        printButton:Dock(BOTTOM)
        printButton:DockMargin(8, 8, 8, 8)
        printButton:SetText("Print ID Card")

        function printButton:DoClick()
            local _, selectedCharID = combo:GetSelected()
            if (not selectedCharID) then
                LocalPlayer():Notify("Select a character first.")
                return
            end

            local _, deptIdx = deptCombo:GetSelected()
            if (deptIdx == nil) then
                deptIdx = 0
            end

            net.Start("ixIDPrinterRequestPrint")
                net.WriteUInt(itemID, 32)
                net.WriteEntity(printerEntity)
                net.WriteUInt(selectedCharID, 32)
                net.WriteString(knownAliasesEntry:GetValue() or "")
                net.WriteString(rankEntry:GetValue() or "")
                net.WriteString(organizationEntry:GetValue() or "")
                net.WriteUInt(deptIdx, 4)
            net.SendToServer()

            frame:Close()
        end
    end)
end
