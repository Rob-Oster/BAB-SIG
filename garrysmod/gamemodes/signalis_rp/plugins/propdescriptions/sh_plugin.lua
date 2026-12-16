local PLUGIN = PLUGIN

PLUGIN.name = "Prop Descriptions"
PLUGIN.author = "Haven/Mara-Mara"
PLUGIN.description = "Adds tooltips with descriptions to props."

-- Supported prop classes we save/load and show tooltips for
local function IsDescPropClass(class)
    return class == "prop_physics" or class == "prop_dynamic"
end

-- Language strings
ix.lang.AddTable("english", {
    propSetName = "Set Name",
    propSetDesc = "Set Description",
    propNameSet = "Changed prop name to: %s",
    propDescSet = "Changed prop description to: %s",
    propDataRemoved = "Removed prop data."
})

-- If true: draw tooltip only when looking NEAR a described prop. If false: only when looking directly AT the prop.
ix.config.Add("drawNearDescribedProps", false, "When enabled, prop description tooltips show when you are looking near a described prop (not directly at it). When disabled, tooltips only show when looking directly at the prop.", nil, { category = "Prop Descriptions" })

-- Persistence: we do NOT use GMod persistence (SetPersistent, sbox_persist, "Make Persistent").
-- We save/load described props ourselves via SaveData/LoadData (like ix_containers, ix_items, Helix entities).
-- Tagline or subline set → saved across restarts. Neither set → normal prop, not saved unless permaprops/C menu.
if (SERVER) then
    util.AddNetworkString("ixPropDataUpdate")
else
    -- Prevent framework entity tooltip for described props so only our custom tooltip shows (no double tooltip)
    function PLUGIN:ShouldPopulateEntityInfo(entity)
        if (!IsValid(entity) or !IsDescPropClass(entity:GetClass())) then return end
        local name = entity:GetNetVar("propName")
        local desc = entity:GetNetVar("propDesc")
        if (name or desc) then return false end
    end

    -- Configuration
    local detectionRadius = 400 -- Much larger detection radius
    local proximityRadius = 50 -- How close to look near a prop to trigger tooltip
    local lastEntity = nil
    local propTooltip = nil
    local lastCheckTime = 0
    local checkInterval = 0.1 -- Check every 100ms instead of every frame
    
    local function ClearPropTooltip()
        lastEntity = nil

        if (IsValid(propTooltip)) then
            propTooltip:Remove()
            propTooltip = nil
        end
    end

    local function CanShowPropTooltip()
        -- Match framework entity tips: never sit on top of tab menu / char menu.
        if (IsValid(ix.gui.menu) and !ix.gui.menu.bClosing) then
            return false
        end

        if (IsValid(ix.gui.characterMenu) and !ix.gui.characterMenu.bClosing) then
            return false
        end

        return true
    end

    -- Hook to create our own tooltip system for props with descriptions
    hook.Add("Think", "ixPropDescriptionCustomTooltip", function()
        local client = LocalPlayer()
        if (!IsValid(client) or !client:GetCharacter()) then return end

        -- Only check periodically to reduce performance impact
        local currentTime = SysTime()
        if (currentTime - lastCheckTime < checkInterval) then return end
        lastCheckTime = currentTime

        if (!CanShowPropTooltip()) then
            ClearPropTooltip()
            return
        end

        -- Get the current entity being looked at with larger radius
        local trace = util.TraceHull({
            start = client:GetShootPos(),
            endpos = client:GetShootPos() + client:GetAimVector() * detectionRadius,
            filter = client,
            mask = MASK_SHOT_HULL
        })

        local entity = trace.Entity
        local targetPos = trace.HitPos
        local drawNear = ix.config.Get("drawNearDescribedProps", false)
        -- One prop to show, one tooltip. drawNear=YES: show when direct OR near. drawNear=NO: show only when direct.
        local propToShow = nil

        -- Direct hit on a described prop?
        if (IsValid(entity) and IsDescPropClass(entity:GetClass())) then
            local name = entity:GetNetVar("propName")
            local desc = entity:GetNetVar("propDesc")
            if (name or desc) then
                propToShow = entity -- direct hit with description: show in both modes (direct = "near" when drawNear)
            end
        end

        -- No direct described prop; in near mode only, check for a described prop near the look point
        if (!propToShow) and (drawNear) then
            local props = ents.FindInSphere(targetPos, proximityRadius)
            for _, prop in ipairs(props) do
                if (IsValid(prop) and IsDescPropClass(prop:GetClass())) then
                    local name = prop:GetNetVar("propName")
                    local desc = prop:GetNetVar("propDesc")
                    if (name or desc) then
                        propToShow = prop
                        break
                    end
                end
            end
        end

        if (propToShow) then
            if (lastEntity != propToShow) then
                lastEntity = propToShow

                if (IsValid(propTooltip)) then
                    propTooltip:Remove()
                    propTooltip = nil
                end

                propTooltip = vgui.Create(ix.option.Get("minimalTooltips", false) and "ixTooltipMinimal" or "ixTooltip")
                propTooltip:SetEntity(propToShow)
                propTooltip.ixAimEntity = propToShow

                -- Same placement / arrow rules as world entity tips (centered option, no menu bleed).
                if (ix.frameworkEdits and ix.frameworkEdits.StabilizeEntityInfoTooltip) then
                    ix.frameworkEdits.StabilizeEntityInfoTooltip(propTooltip)
                else
                    propTooltip:SetDrawArrow(false)
                    propTooltip:SetPos(
                        ScrW() * 0.5 - propTooltip:GetWide() * 0.5,
                        ScrH() * 0.5 + (propTooltip.mousePadding or 16)
                    )
                end
            end
        else
            ClearPropTooltip()
        end
    end)
    
    -- Add tooltip support for props
    function PLUGIN:PopulateEntityInfo(entity, tooltip)
        if (!IsDescPropClass(entity:GetClass())) then return end
        
        local name = entity:GetNetVar("propName")
        local desc = entity:GetNetVar("propDesc")
        
        -- Only show tooltip if prop has data
        if (name or desc) then
            if (name) then
                local row = tooltip:AddRow("name")
                row:SetImportant()
                row:SetText(name)
                row:SizeToContents()
            end
            
            if (desc) then
                local descRow = tooltip:AddRow("description")
                descRow:SetText(desc)
                descRow:SizeToContents()
            end
        end
    end
end

-- Add property menu options for setting name/desc
properties.Add("ix_propname", {
    MenuLabel = "Prop Topline",
    Order = 500,
    MenuIcon = "icon16/tag_blue.png",
    
    Filter = function(self, entity, client)
        if (!IsDescPropClass(entity:GetClass())) then return false end
        return client:IsAdmin()
    end,
    
    Action = function(self, entity)
        Derma_StringRequest("Set Prop Name", 
            "Enter a name for this prop.", 
            entity:GetNetVar("propName", ""),
            function(text)
                net.Start("ixPropDataUpdate")
                    net.WriteEntity(entity)
                    net.WriteString("propName")
                    net.WriteString(text)
                net.SendToServer()
            end)
    end
})

properties.Add("ix_propdesc", {
    MenuLabel = "Prop Subline",
    Order = 501,
    MenuIcon = "icon16/book_edit.png",
    
    Filter = function(self, entity, client)
        if (!IsDescPropClass(entity:GetClass())) then return false end
        return client:IsAdmin()
    end,
    
    Action = function(self, entity)
        Derma_StringRequest("Set Prop Description", 
            "Enter a description for this prop.", 
            entity:GetNetVar("propDesc", ""),
            function(text)
                net.Start("ixPropDataUpdate")
                    net.WriteEntity(entity)
                    net.WriteString("propDesc")
                    net.WriteString(text)
                net.SendToServer()
            end)
    end
})

if (SERVER) then
    -- Handle prop data updates from clients
    net.Receive("ixPropDataUpdate", function(len, client)
        if (!client:IsAdmin()) then return end
        
        local entity = net.ReadEntity()
        local dataType = net.ReadString()
        local value = net.ReadString()
        
        if (!IsValid(entity) or !IsDescPropClass(entity:GetClass())) then return end
        
        if (value == "") then value = nil end
        
        entity:SetNetVar(dataType, value)
        -- Persistence is handled only by our SaveData/LoadData (no SetPersistent), so props stay moveable
        client:NotifyLocalized(value and (dataType == "propName" and "propNameSet" or "propDescSet") or "propDataRemoved", value)
    end)

    -- Our own save/load only (no GMod persistence). Has tagline or subline → save and reload on restart. Neither set → omit.
    local function SerializePos(pos)
        return { pos.x, pos.y, pos.z }
    end
    local function SerializeAng(ang)
        return { ang.p, ang.y, ang.r }
    end
    local function DeserializePos(t)
        return Vector(t[1], t[2], t[3])
    end
    local function DeserializeAng(t)
        return Angle(t[1], t[2], t[3])
    end

    -- Find sizehandler child (Advanced Resizer / Prop Resizer addon) to read scale for save
    local function FindSizeHandler(ent)
        if (!IsValid(ent)) then return nil end
        for _, h in ipairs(ents.FindByClass("sizehandler")) do
            if (IsValid(h) and h:GetParent() == ent) then return h end
        end
        return nil
    end

    local describedPropsLoaded = false
    local function LoadDescribedProps()
        if (describedPropsLoaded) then return end
        describedPropsLoaded = true
        local list = ix.data.Get("propDescriptions", {}, false, false, true) or {}
        if (type(list) ~= "table") then return end
        -- Support legacy format: list might be { [map] = {...} } from old saves
        if (list[game.GetMap()]) then list = list[game.GetMap()] end
        for _, entry in ipairs(list) do
            if (!entry.model or !entry.pos or !entry.ang) then continue end
            local class = (entry.class == "prop_dynamic") and "prop_dynamic" or "prop_physics"
            local ent = ents.Create(class)
            if (!IsValid(ent)) then continue end
            ent:SetModel(entry.model)
            ent:SetPos(DeserializePos(entry.pos))
            ent:SetAngles(DeserializeAng(entry.ang))
            ent:Spawn()
            ent:Activate()
            if (entry.name) then ent:SetNetVar("propName", entry.name) end
            if (entry.desc) then ent:SetNetVar("propDesc", entry.desc) end
            if (entry.id) then ent:SetNetVar("propDescId", entry.id) end
            if (entry.color) then
                local c = entry.color
                local r = tonumber(c.r) or 255
                local g = tonumber(c.g) or 255
                local b = tonumber(c.b) or 255
                local a = tonumber(c.a) or 255
                ent:SetColor(Color(r, g, b, a))
                if (a < 255) then
                    ent:SetRenderMode(RENDERMODE_TRANSALPHA)
                end
            end
            if (entry.material and entry.material != "") then ent:SetMaterial(entry.material) end
            if (istable(entry.submaterial)) then
                for k2, v2 in pairs(entry.submaterial) do
                    if (isnumber(k2) and isstring(v2)) then
                        ent:SetSubMaterial(k2 - 1, v2)
                    end
                end
            end
            if (entry.resizer) then
                local r = entry.resizer
                -- advr format from Advanced Resizer / Prop Resizer: { px, py, pz, vx, vy, vz, dcp }
                if (istable(r) and r[1] ~= nil and r[2] ~= nil and r[3] ~= nil and r[4] ~= nil and r[5] ~= nil and r[6] ~= nil and duplicator and duplicator.StoreEntityModifier and duplicator.ApplyEntityModifiers) then
                    local advr = {
                        tonumber(r[1]) or 1, tonumber(r[2]) or 1, tonumber(r[3]) or 1,
                        tonumber(r[4]) or 1, tonumber(r[5]) or 1, tonumber(r[6]) or 1,
                        (r[7] == true or r[7] == 1)
                    }
                    duplicator.StoreEntityModifier(ent, "advr", advr)
                    local ply = player.GetByID(1)
                    if (!IsValid(ply)) then
                        local all = player.GetAll()
                        if (all and all[1]) then ply = all[1] end
                    end
                    if (IsValid(ply)) then
                        duplicator.ApplyEntityModifiers(ply, ent)
                    end
                else
                    ent:SetNetVar("propResizer", entry.resizer)
                end
            end
            if (entry.frozen) then
                local ph = ent:GetPhysicsObject()
                if (IsValid(ph) and ph.EnableMotion) then ph:EnableMotion(false) end
            end
        end
    end

    function PLUGIN:SaveData()
        local list = {}
        for _, class in ipairs({ "prop_physics", "prop_dynamic" }) do
            for _, ent in ipairs(ents.FindByClass(class)) do
                if (!IsValid(ent)) then continue end
                local name = ent:GetNetVar("propName")
                local desc = ent:GetNetVar("propDesc")
                if (!name and !desc) then continue end
                local id = ent:GetNetVar("propDescId")
                if (!id) then
                    id = string.format("%s_%d_%d_%d", game.GetMap(), ent:EntIndex(), os.time(), math.random(1, 1e9))
                    ent:SetNetVar("propDescId", id)
                end
                local frozen = false
                local ph = ent:GetPhysicsObject()
                if (IsValid(ph) and ph.IsMotionEnabled and !ph:IsMotionEnabled()) then frozen = true end
                local entry = {
                    id = id,
                    pos = SerializePos(ent:GetPos()),
                    ang = SerializeAng(ent:GetAngles()),
                    model = ent:GetModel() or "",
                    class = ent:GetClass(),
                    name = name,
                    desc = desc,
                    frozen = frozen
                }
                local c = ent:GetColor()
                local a = (c.a ~= nil) and c.a or 255
                if (c.r != 255 or c.g != 255 or c.b != 255 or a != 255) then
                    entry.color = { r = c.r, g = c.g, b = c.b, a = a }
                end
                local mat = ent:GetMaterial()
                if (mat and mat != "") then entry.material = mat end
                local materials = ent:GetMaterials()
                if (istable(materials)) then
                    local submaterial = {}
                    for k2, _ in pairs(materials) do
                        local sub = ent:GetSubMaterial(k2 - 1)
                        if (sub and sub != "") then submaterial[k2] = sub end
                    end
                    if (next(submaterial)) then entry.submaterial = submaterial end
                end
                local resizer = ent:GetNetVar("propResizer")
                if (resizer) then
                    entry.resizer = resizer
                else
                    local handler = FindSizeHandler(ent)
                    if (IsValid(handler) and isfunction(handler.GetActualPhysicsScale) and isfunction(handler.GetVisualScale)) then
                        local pstr = handler:GetActualPhysicsScale()
                        local vstr = handler:GetVisualScale()
                        if (pstr and pstr != "" and vstr and vstr != "") then
                            local ok, pv = pcall(Vector, pstr)
                            if (ok and pv) then
                                local ok2, vv = pcall(Vector, vstr)
                                if (ok2 and vv) then
                                    entry.resizer = { pv.x, pv.y, pv.z, vv.x, vv.y, vv.z, false }
                                end
                            end
                        end
                    end
                end
                list[#list + 1] = entry
            end
        end
        ix.data.Set("propDescriptions", list)
    end

    function PLUGIN:LoadData()
        LoadDescribedProps()
    end

    -- Fallback: load described props after schema init in case LoadData ran too early or wasn't called
    hook.Add("InitializeSchema", "ixPropDescriptionsLoad", function()
        timer.Simple(0.5, LoadDescribedProps)
    end)
end