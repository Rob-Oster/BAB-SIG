local PLUGIN = PLUGIN

PLUGIN.name = "Intercom"
PLUGIN.author = "Haven"
PLUGIN.description = "An intercom system for server-wide announcements."

-- Entity from entities/entities/helix_intercom.lua
if SERVER then
    AddCSLuaFile("derma/cl_intercom.lua")
end

if CLIENT then
    include("derma/cl_intercom.lua")
    net.Receive("ixIntercomOpenUI", function()
        if IsValid(ix.gui.intercom) then ix.gui.intercom:Remove() end
        ix.gui.intercom = vgui.Create("ixIntercomPanel")
    end)
    net.Receive("ixIntercomSound", function()
        local path = net.ReadString()
        if path and path ~= "" then sound.Play(path, LocalPlayer():GetPos()) end
    end)
end

if SERVER then
    local INTERCOM_CLASS = "helix_intercom"
    local INTERCOM_USE_DISTANCE = 512 -- units; must be this close to an intercom to send
    util.AddNetworkString("ixIntercomOpenUI")
    util.AddNetworkString("ixIntercomSound")
    util.AddNetworkString("ixIntercomSendMessage")

    function PLUGIN:OpenIntercom(client)
        if not IsValid(client) or not client:IsPlayer() then return end
        net.Start("ixIntercomOpenUI")
        net.Send(client)
    end

    net.Receive("ixIntercomSendMessage", function(_, client)
        if not IsValid(client) then return end
        local text = net.ReadString()
        if not text or string.Trim(text) == "" then
            client:Notify("You must enter a message.")
            return
        end
        -- Must be within range of an intercom entity to send
        local pos = client:GetPos()
        local inRange = false
        for _, ent in ipairs(ents.FindByClass(INTERCOM_CLASS)) do
            if IsValid(ent) and pos:Distance(ent:GetPos()) <= INTERCOM_USE_DISTANCE then
                inRange = true
                break
            end
        end
        if not inRange then
            client:Notify("You must be near an intercom to send a message.")
            return
        end
        text = string.Trim(text)
        ix.chat.Send(client, "intercom", text)
        if ix.config.Get("intercomPlaySounds", true) then
            local s1 = ix.config.Get("intercomSound1", "extendedradio/static5.wav")
            local s2 = ix.config.Get("intercomSound2", "extendedradio/end22.wav")
            if s1 and s1 ~= "" then
                net.Start("ixIntercomSound")
                net.WriteString(s1)
                net.Broadcast()
            end
            timer.Simple(5, function()
                if s2 and s2 ~= "" then
                    net.Start("ixIntercomSound")
                    net.WriteString(s2)
                    net.Broadcast()
                end
            end)
        end
    end)

    function PLUGIN:SaveData()
        local data = {}
        for _, ent in ipairs(ents.FindByClass(INTERCOM_CLASS)) do
            if IsValid(ent) then data[#data + 1] = { ent:GetPos(), ent:GetAngles() } end
        end
        ix.data.Set("intercomEntities", data)
    end

    function PLUGIN:LoadData()
        -- Dedupe: skip saved rows that duplicate a live intercom so repeated
        -- loads stay idempotent instead of stacking copies.
        local existing = {}

        for _, ent in ipairs(ents.FindByClass(INTERCOM_CLASS)) do
            if (IsValid(ent)) then
                existing[#existing + 1] = ent:GetPos()
            end
        end

        for _, v in ipairs(ix.data.Get("intercomEntities", {})) do
            local pos = v[1]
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

            local ent = ents.Create(INTERCOM_CLASS)
            if IsValid(ent) then
                ent:SetPos(v[1])
                ent:SetAngles(v[2])
                ent:Spawn()
                ent:PhysicsInit(SOLID_VPHYSICS)
                local phys = ent:GetPhysicsObject()
                if IsValid(phys) then phys:EnableMotion(false) phys:Sleep() end
            end
        end
    end
end

ix.config.Add("intercomSound1", "extendedradio/static5.wav", "First sound played to all clients when an intercom message is sent.", nil, { category = "Intercom" })
ix.config.Add("intercomSound2", "extendedradio/end22.wav", "Second sound, played 5 seconds after an intercom message.", nil, { category = "Intercom" })
ix.config.Add("intercomPlaySounds", true, "Whether to play intercom sounds when a message is sent.", nil, { category = "Intercom" })
local recreateIntercomFont

ix.config.Add("intercomFont", "Roboto", "Font used for intercom messages in chat.", function(_, newVal)
    if (CLIENT and recreateIntercomFont) then
        recreateIntercomFont((newVal and newVal ~= "") and newVal or "Roboto")
    end
end, { category = "Intercom" })

if CLIENT then
    local INTERCOM_WEIGHT = 700

    local function IntercomFontFamily()
        local name = ix.config.Get("intercomFont", "Roboto")

        if (!name or name == "") then
            return "Roboto"
        end

        return name
    end

    local function IntercomFontSize()
        local chatScale = (ix.option and ix.option.Get and ix.option.Get("chatFontScale", 1)) or 1
        local globalScale = (ix.accessibility and ix.accessibility.GetGlobalFontScale
            and ix.accessibility.GetGlobalFontScale()) or 1

        return math.max(1, math.floor(math.max(ScreenScale(12), 28) * chatScale * globalScale + 0.5))
    end

    recreateIntercomFont = function(fontName)
        fontName = (fontName and fontName ~= "") and fontName or IntercomFontFamily()

        surface.CreateFont("ixIntercomFont", {
            font = fontName,
            size = IntercomFontSize(),
            weight = INTERCOM_WEIGHT,
            antialias = true,
            extended = true
        })
    end

    PLUGIN.RecreateIntercomFont = function(_, fontName)
        recreateIntercomFont(fontName)
    end

    local function RegisterIntercomMarkupFont()
        if (!ix.markup or !ix.markup.RegisterNamedFont) then
            return
        end

        ix.markup.RegisterNamedFont("ixIntercomFont", {
            family = IntercomFontFamily,
            size = IntercomFontSize,
            weight = INTERCOM_WEIGHT,
            ensure = recreateIntercomFont
        })
    end

    function PLUGIN:LoadFonts(font, genericFont)
        recreateIntercomFont()
        RegisterIntercomMarkupFont()
    end

    -- Markup may load after this plugin; register as soon as both sides exist.
    hook.Add("InitializedPlugins", "ixIntercomMarkupFont", function()
        recreateIntercomFont()
        RegisterIntercomMarkupFont()
    end)

    timer.Simple(0, function()
        if (IsValid(LocalPlayer())) then
            recreateIntercomFont()
            RegisterIntercomMarkupFont()
        end
    end)
end

-- Register custom chat type for intercom messages
ix.chat.Register("intercom", {
    color = Color(180, 0, 50), -- Vibrant maroon color
    font = "ixIntercomFont", -- Bold font from intercomFont config
    OnChatAdd = function(self, speaker, text)
        if (CLIENT and recreateIntercomFont) then
            recreateIntercomFont()
        end

        -- Format: <:////:: "message" ::\\\\:> (8 backslashes in source = 4 in output)
        -- Angle brackets are decorative; chat Sanitize keeps them as literal text.
        local formattedText = string.format('<:////:: "%s" ::\\\\\\\\:>', text)

        local intercomColor = Color(180, 0, 50)
        -- CHAT_CLASS.font → ixIntercomFont is applied by the chatbox AddLine opener.
        chat.AddText(intercomColor, formattedText)
    end,
    prefix = {}, -- No slash command; only the intercom entity can send this chat type
    indicator = "chatPerforming",
    deadCanChat = true,
    CanHear = function(self, speaker, listener)
        -- Server-wide, everyone can hear
        return true
    end
})

