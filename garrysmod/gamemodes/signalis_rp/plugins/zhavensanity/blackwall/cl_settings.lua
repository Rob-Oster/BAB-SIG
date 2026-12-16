-- BLACKWALL Sandbox Options > BLACKWALL > Settings.
-- All controls are created from the same metadata as the client ConVars, so
-- their bounds, descriptions, and defaults cannot silently drift apart.
local BW = BLACKWALL

local groups = {
    {"General", {
        "enabled", "colorway", "gc_pacing"
    }},
    {"Scanning and Coverage", {
        "samples", "scan_ms", "budget", "job_step", "job_angle", "range",
        "near", "near_scan", "spacing", "flat_multiplier", "edge_spacing",
        "edge_refine", "density_contrast", "cache", "cache_reclaim", "cache_travel",
        "scan_idle_ms"
    }},
    {"Geometry and Performance", {
        "builds", "build_ms", "mesh_batch", "lod_refresh", "dynamic",
        "faces", "edges", "sway", "structural_fragments", "chunk_fade"
    }},
    {"World Appearance", {
        "intensity", "background", "white_highlights", "props", "entities",
        "modelwire", "viewmodel", "viewmodel_rate", "tracers",
        "impact_particles", "impact_trail_length", "impact_erase", "impact_erase_radius",
        "impact_rescan_delay", "explosion_erase", "explosion_radius", "explosion_fringe", "explosion_rescan_delay",
        "npc_corruption", "world_corruption"
    }},
    {"Viewmodel Alignment", {
        "viewmodel_offset_forward", "viewmodel_offset_right", "viewmodel_offset_up",
        "viewmodel_scale", "viewmodel_fov", "viewmodel_legacy_recenter"
    }},
    {"Distance and Fog", {
        "lod_start", "haze", "haze_start", "fog_strength", "fog_start", "fog_end"
    }},
    {"Peripheral Trails and Postprocessing", {
        "peripheral_trails", "trail_opacity", "trail_max", "post",
        "aberration", "edge_aberration", "bloom", "bloom_strength",
        "motionghost", "glitch", "edgeblur", "screenblur"
    }},
    {"Music and Ambient Effects", {
        "audio", "audio_file", "audio_volume", "ambient_rare_volume",
        "ambient_rare_min", "ambient_rare_max", "mute_sounds", "audio_dsp"
    }},
    {"Enter and Exit Transitions", {
        "transition_enabled", "transition_duration", "transition_volume"
    }}
}

local specialLabels = {
    enabled = "Enable BLACKWALL", colorway = "Colorway", gc_pacing = "Lua GC pacing",
    scan_ms = "Scan CPU budget (ms)", scan_idle_ms = "Cached-area scan budget (ms)",
    near_scan = "Near-biased scan range", build_ms = "Mesh-build CPU budget (ms)",
    audio_dsp = "World audio DSP", npc_corruption = "NPC corruption",
    aberration = "Central RGB aberration", edge_aberration = "Edge RGB aberration",
    viewmodel = "First-person particle viewmodel", viewmodel_rate = "Viewmodel bone sample rate",
    viewmodel_offset_forward = "Weapon position: forward/back", viewmodel_offset_right = "Weapon position: right/left",
    viewmodel_offset_up = "Weapon position: up/down", viewmodel_scale = "Weapon particle scale",
    viewmodel_fov = "Weapon FOV override (0 = automatic)",
    viewmodel_legacy_recenter = "Use old forced viewmodel positioning",
    audio_file = "Custom ambient track (optional)", edgeblur = "Legacy edge blur",
    screenblur = "Legacy screen blur", cache = "Maximum cached particles",
    transition_enabled = "Enable entry/exit transitions",
    impact_particles = "Impact debris particles", impact_trail_length = "Impact trail length",
    impact_erase = "Erase impact surface particles", impact_erase_radius = "Surface erasure radius",
    impact_rescan_delay = "Bullet hole rescan delay", explosion_erase = "Explosion surface erosion",
    explosion_radius = "Explosion clearing radius", explosion_fringe = "Explosion fringe width",
    explosion_rescan_delay = "Explosion rescan delay"
}
local threeDecimal = {motionghost = true, cache_reclaim = true}
local floatSlider = {
    peripheral_trails = true, density_contrast = true, flat_multiplier = true,
    trail_opacity = true, bloom_strength = true, intensity = true,
    fog_strength = true, audio_volume = true, ambient_rare_volume = true,
    transition_volume = true, world_corruption = true,
    viewmodel_offset_forward = true, viewmodel_offset_right = true,
    viewmodel_offset_up = true, viewmodel_scale = true, impact_trail_length = true,
    impact_rescan_delay = true, explosion_rescan_delay = true
}

local function displayName(key)
    if specialLabels[key] then return specialLabels[key] end
    local name = key:gsub("_", " "):gsub("(%a)([%w]*)", function(first, rest)
        return string.upper(first) .. rest
    end)
    return name
end

local function addSetting(form, key)
    local meta = BW.SettingInfo[key]
    if not meta then return false end
    local label = displayName(key)
    local name = meta.name
    if key == "colorway" then
        local combo = form:ComboBox(label, name)
        combo:SetSortItems(false)
        local options = {"Classic cyan", "Blackwall red", "Matrix green"}
        for i = 1, #options do combo:AddChoice(options[i], i - 1) end
        -- Keep selection current when a console command or reset changes it.
        function combo:Think()
            local cv = GetConVar(name)
            local current = cv and math.Clamp(cv:GetInt(), 0, 2) or 0
            if self.LastBWValue ~= current then
                self.LastBWValue = current
                self:SetValue(options[current + 1])
            end
        end
        function combo:OnSelect(_, _, value)
            RunConsoleCommand(name, tostring(value))
        end
    elseif type(meta.default) == "string" then
        form:TextEntry(label, name)
    elseif (meta.default == 0 or meta.default == 1) and
        ((meta.min == nil and meta.max == nil) or (meta.min == 0 and meta.max == 1)) then
        form:CheckBox(label, name)
    else
        local min = meta.min or 0
        local max = meta.max or math.max(meta.default * 2, 1)
        local fractional = meta.default ~= math.floor(meta.default)
            or min ~= math.floor(min) or max ~= math.floor(max)
            or floatSlider[key]
        local decimals = fractional and (threeDecimal[key] and 3 or 2) or 0
        form:NumSlider(label, name, min, max, decimals)
    end
    -- Every ConVar carries its actual technical description, plus its exact
    -- console name and default. Help text remains visible within each group.
    form:ControlHelp(meta.description .. "  [" .. name .. "; default: " .. meta.defaultString .. "]")
    return true
end

local function populate(panel)
    panel:ClearControls()
    panel:Help("BLACKWALL v" .. tostring(BW.Version) .. " - client-side settings")
    panel:Help("Changes apply immediately unless stated otherwise. Geometry-related options may require a cache reset; switching colorway and changing white-highlight frequency do this automatically.")
    panel:Button("Reset to defaults", "blackwall_defaults")
    panel:Button("Clear scanned geometry", "blackwall_reset")
    panel:Button("Print status to console", "blackwall_status")
    panel:Help("Reset to defaults restores every BLACKWALL ConVar, including sound, graphics and transition settings.")

    local accountedFor = {}
    local function group(title, keys, expand)
        local form = vgui.Create("DForm", panel)
        form:SetLabel(title)
        form:SetExpanded(expand)
        for _, key in ipairs(keys) do
            if addSetting(form, key) then accountedFor[key] = true end
        end
        panel:AddItem(form)
    end
    for i, entry in ipairs(groups) do
        group(entry[1], entry[2], i == 1)
    end

    -- Safety net: ConVars added in a future release are still visible even
    -- if their keys haven't been assigned to a category above yet.
    local extras = {}
    for _, key in ipairs(BW.SettingOrder) do
        if not accountedFor[key] then extras[#extras + 1] = key end
    end
    if #extras > 0 then group("Additional Settings", extras, false) end
end

hook.Add("AddToolMenuTabs", "Blackwall_OptionsTab", function()
    -- Creates the Options tab if it doesn't already exist in this gamemode.
    spawnmenu.GetToolMenu("Options", "Options", "icon16/cog.png")
end)
hook.Add("AddToolMenuCategories", "Blackwall_OptionsCategory", function()
    spawnmenu.AddToolCategory("Options", "BLACKWALL", "BLACKWALL")
end)
hook.Add("PopulateToolMenu", "Blackwall_OptionsSettings", function()
    spawnmenu.AddToolMenuOption("Options", "BLACKWALL", "blackwall_settings",
        "Settings", "", "", populate)
end)

BW.SettingsPanel = {Shutdown = function()
    hook.Remove("AddToolMenuTabs", "Blackwall_OptionsTab")
    hook.Remove("AddToolMenuCategories", "Blackwall_OptionsCategory")
    hook.Remove("PopulateToolMenu", "Blackwall_OptionsSettings")
end}
