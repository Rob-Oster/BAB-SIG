-- BLACKWALL v0.9: persistent point cloud and client/server Blackwall runtime.
-- Rendering architecture adapted from datae's LIDAR. No scanning weapon or overlay static.
if SERVER then return end
if BLACKWALL and BLACKWALL.Shutdown then BLACKWALL.Shutdown() end
-- Legacy v0.8 hooks were not removed by the old Shutdown function.
hook.Remove("EntityEmitSound", "Blackwall_SoundAndShotControl")
hook.Remove("EntityFireBullets", "Blackwall_CaptureBullets")
BLACKWALL = {Version = "0.11.0", Settings = {}, Defaults = {}, InScene = false, CurrentMap = game.GetMap()}
local BW = BLACKWALL
BW.SettingInfo = {}
BW.SettingOrder = {}
local function setting(name, value, description, min, max)
    BW.Defaults[name] = tostring(value)
    local key = string.sub(name, #"blackwall_" + 1)
    BW.SettingInfo[key] = {
        name = name, default = value, defaultString = tostring(value),
        description = description, min = min, max = max
    }
    BW.SettingOrder[#BW.SettingOrder + 1] = key
    return CreateClientConVar(name, tostring(value), true, false, description, min, max)
end
BW.Settings.enabled = setting("blackwall_enabled", 0, "Enable the replacement renderer")
BW.Settings.samples = setting("blackwall_samples", 900, "Maximum sampling attempts per frame (blackwall_scan_ms still caps the time spent)", 0, 2000)
BW.Settings.scan_ms = setting("blackwall_scan_ms", 7.25, "Shared per-frame collision trace CPU budget (milliseconds)", 0.1, 16)
BW.Settings.budget = setting("blackwall_budget", 34000, "Finite samples per persistent scan job", 200, 65000)
BW.Settings.job_step = setting("blackwall_job_step", 120, "Distance moved before a fresh sampling job", 48, 350)
BW.Settings.job_angle = setting("blackwall_job_angle", 22, "Direction change for a new sampling job, degrees", 8, 60)
BW.Settings.range = setting("blackwall_range", 7200, "Maximum point reach", 500, 9000)
BW.Settings.near = setting("blackwall_near", 1650, "Full-strength visibility radius", 128, 6000)
BW.Settings.near_scan = setting("blackwall_near_scan", 6200, "Near-biased trace range", 150, 8500)
BW.Settings.spacing = setting("blackwall_spacing", 15.5, "Nominal wall point separation (reset to apply)", 8, 80)
BW.Settings.flat_multiplier = setting("blackwall_flat_multiplier", 1.8, "Extra point separation on flat ground", 1, 3.5)
BW.Settings.edge_spacing = setting("blackwall_edge_spacing", 3.2, "Edge point separation (reset to apply)", 2, 32)
BW.Settings.cache = setting("blackwall_cache", 500000, "Maximum persistent cached points", 5000, 600000)
BW.Settings.builds = setting("blackwall_builds", 8, "Maximum chunks rebuilt per frame (blackwall_build_ms still caps the time spent)", 0, 16)
BW.Settings.build_ms = setting("blackwall_build_ms", 4.5, "Per-frame mesh build time budget in milliseconds", 0.1, 12)
BW.Settings.mesh_batch = setting("blackwall_mesh_batch", 384, "Maximum new points per incremental mesh batch", 64, 512)
BW.Settings.lod_refresh = setting("blackwall_lod_refresh", 2.2, "Minimum seconds between distant mesh refreshes", 0.4, 10)
BW.Settings.scan_idle_ms = setting("blackwall_scan_idle_ms", 1.15, "Scanning budget in previously populated areas", 0.1, 6)
BW.Settings.cache_reclaim = setting("blackwall_cache_reclaim", 0.08, "Fraction of cached particles to reclaim upon entering a new region", 0.02, 0.20)
BW.Settings.cache_travel = setting("blackwall_cache_travel", 160, "Travel distance before reallocating a full point cache", 80, 500)
BW.Settings.gc_pacing = setting("blackwall_gc_pacing", 1, "Use a reversible, lower Lua GC pause threshold while BLACKWALL is active (client-wide)")
BW.Settings.intensity = setting("blackwall_intensity", 0.80, "Point brightness", 0, 2)
BW.Settings.faces = setting("blackwall_faces", 1, "Draw soft beads and clusters")
BW.Settings.edges = setting("blackwall_edges", 1, "Draw short structural traces")
BW.Settings.dynamic = setting("blackwall_dynamic", 400, "Maximum animated/fading sprites per frame", 0, 800)
BW.Settings.sway = setting("blackwall_sway", 1, "World-space faint particle motion")
BW.Settings.props = setting("blackwall_props", 1, "Translucent cyan props")
BW.Settings.entities = setting("blackwall_entities", 1, "Top-lit red NPCs / players")
BW.Settings.modelwire = setting("blackwall_modelwire", 0, "Extra model wireframe")
BW.Settings.viewmodel = setting("blackwall_viewmodel", 1, "Particle-shell first-person viewmodel")
BW.Settings.viewmodel_rate = setting("blackwall_viewmodel_rate", 45, "Maximum animated weapon/hand bone resamples per second (sprites still render every frame)", 15, 120)
-- Camera-local presentation adjustments only. The original weapon and its
-- viewmodel bone matrices are never modified by these settings.
BW.Settings.viewmodel_offset_forward = setting("blackwall_viewmodel_offset_forward", 0, "Particle weapon forward/back offset in Source units (negative moves farther away)", -24, 24)
BW.Settings.viewmodel_offset_right = setting("blackwall_viewmodel_offset_right", 0, "Particle weapon right/left offset in Source units", -24, 24)
BW.Settings.viewmodel_offset_up = setting("blackwall_viewmodel_offset_up", 0, "Particle weapon vertical offset in Source units (positive raises it)", -24, 24)
BW.Settings.viewmodel_scale = setting("blackwall_viewmodel_scale", 1.0, "Uniform particle weapon scale around the eye origin (1 = native bone scale)", 0.5, 1.5)
BW.Settings.viewmodel_fov = setting("blackwall_viewmodel_fov", 70, "Optional particle weapon camera FOV override; 0 uses weapon/default FOV", 0, 120)
BW.Settings.viewmodel_legacy_recenter = setting("blackwall_viewmodel_legacy_recenter", 0, "Restore old forced bone-root placement at (21,10,-10) if a model reports distant bones")
BW.Settings.tracers = setting("blackwall_tracers", 1, "Blackwall bullet tracers and impact effects")
BW.Settings.impact_particles = setting("blackwall_impact_particles", 11, "Debris particles launched per bullet impact (0 disables debris)", 0, 24)
BW.Settings.impact_trail_length = setting("blackwall_impact_trail_length", 1.0, "Length of velocity-aligned impact particle trails", 0, 2)
BW.Settings.impact_erase = setting("blackwall_impact_erase", 1, "Erase cached surface particles around non-flesh bullet impacts")
BW.Settings.impact_erase_radius = setting("blackwall_impact_erase_radius", 24, "Surface erasure radius in Source units; points return after new scans and a cooldown", 6, 36)
BW.Settings.impact_rescan_delay = setting("blackwall_impact_rescan_delay", 3.5, "Seconds before bullet-erased particles may return when rescanned", 0, 30)
BW.Settings.explosion_erase = setting("blackwall_explosion_erase", 1, "Explosion damage clears nearby cached particles and recolors the fringe")
BW.Settings.explosion_radius = setting("blackwall_explosion_radius", 145, "Radius of the explosion-cleared particle volume (Source units)", 24, 320)
BW.Settings.explosion_fringe = setting("blackwall_explosion_fringe", 50, "Width of the color-swapped explosion fringe (Source units)", 8, 130)
BW.Settings.explosion_rescan_delay = setting("blackwall_explosion_rescan_delay", 9, "Seconds before explosion-erased particles may return when rescanned", 0, 60)
BW.Settings.lod_start = setting("blackwall_lod_start", 2000, "Start distant particle clustering (Source units)", 400, 9000)
BW.Settings.haze = setting("blackwall_haze", 1, "Soft group-based distant haze")
BW.Settings.haze_start = setting("blackwall_haze_start", 3300, "Start distant haze (Source units)", 500, 9000)
BW.Settings.edgeblur = setting("blackwall_edgeblur", 0, "Legacy edge blur (disabled, replaced by restrained motion echo)", 0, 1)
BW.Settings.screenblur = setting("blackwall_screenblur", 0, "Legacy screen blur (disabled, replaced by restrained motion echo)", 0, 0.5)
BW.Settings.colorway = setting("blackwall_colorway", 0, "0=classic cyan, 1=Blackwall red, 2=matrix green", 0, 2)
BW.Settings.audio = setting("blackwall_audio", 1, "Enable bundled alternating ambient tracks and rare ambient events")
BW.Settings.audio_file = setting("blackwall_audio_file", "", "Optional custom single-track override under sound/; blank uses bundled alternating tracks")
BW.Settings.audio_volume = setting("blackwall_audio_volume", 0.28, "Bundled ambient music volume", 0, 1)
BW.Settings.ambient_rare_volume = setting("blackwall_ambient_rare_volume", 0.42, "Volume for occasional ambient stingers", 0, 1)
BW.Settings.ambient_rare_min = setting("blackwall_ambient_rare_min", 110, "Minimum seconds between rare ambient stingers", 10, 1200)
BW.Settings.ambient_rare_max = setting("blackwall_ambient_rare_max", 260, "Maximum seconds between rare ambient stingers", 10, 1800)
BW.Settings.mute_sounds = setting("blackwall_mute_sounds", 0, "Suppress default game sounds while Blackwall mode is enabled")
BW.Settings.audio_dsp = setting("blackwall_audio_dsp", 133, "World audio DSP: default 133; 0=normal, 2=subtle metallic echo, 55=speaker distortion", 0, 133)
BW.Settings.post = setting("blackwall_post", 1, "Enable scene RGB separation and bloom")
BW.Settings.aberration = setting("blackwall_aberration", 3.6, "Center RGB fringe displacement in pixels", 0, 12)
BW.Settings.edge_aberration = setting("blackwall_edge_aberration", 10.0, "Peripheral RGB separation, increasing away from the camera focus", 0, 18)
BW.Settings.background = setting("blackwall_background", 13, "Charcoal-grey background brightness (0 = black)", 0, 36)
BW.Settings.peripheral_trails = setting("blackwall_peripheral_trails", 1.0, "Length of world-vertical peripheral particle streaks", 0, 2)
BW.Settings.trail_opacity = setting("blackwall_trail_opacity", 0.25, "Peripheral streak alpha multiplier (0.25 = one quarter of previous opacity)", 0, 1)
BW.Settings.trail_max = setting("blackwall_trail_max", 210, "Maximum gaze-dependent particle trails per frame", 0, 380)
BW.Settings.chunk_fade = setting("blackwall_chunk_fade", 1.2, "Seconds for newly materialized regions to become visible", 0.1, 3)
BW.Settings.fog_strength = setting("blackwall_fog_strength", 0.88, "Additional distance opacity attenuation, 0 disables", 0, 1)
BW.Settings.fog_start = setting("blackwall_fog_start", 500, "Distance where world particles begin darkening (Source units)", 0, 8000)
BW.Settings.fog_end = setting("blackwall_fog_end", 4800, "Distance where fog reaches full effect (Source units)", 100, 9000)
BW.Settings.white_highlights = setting("blackwall_white_highlights", 0.52, "Density-cluster near-white highlight frequency (reset geometry to apply)", 0, 1)
BW.Settings.motionghost = setting("blackwall_motionghost", 0.045, "Subtle previous-frame echo for movement, without scene blur", 0, 0.2)
BW.Settings.edge_refine = setting("blackwall_edge_refine", 4, "Extra surface rays around detected edges (reset to apply)", 0, 6)
BW.Settings.bloom = setting("blackwall_bloom", 1, "Blurred emissive glow")
BW.Settings.bloom_strength = setting("blackwall_bloom_strength", 1.35, "Bloom composite strength (values over 1 add multiple glow passes)", 0, 3.0)
BW.Settings.glitch = setting("blackwall_glitch", 0.64, "Occasional image-slice displacement", 0, 2)
BW.Settings.transition_enabled = setting("blackwall_transition_enabled", 1, "Play an occluding digital tear and unfiltered WAV on mode changes", 0, 1)
BW.Settings.transition_duration = setting("blackwall_transition_duration", 0.44, "Screen transition time, seconds; renderer swaps halfway", 0.25, 0.60)
BW.Settings.transition_volume = setting("blackwall_transition_volume", 0.80, "Transition WAV playback volume (BASS, independent of Source DSP)", 0, 1)
-- Visual corruption controls. New defaults are restored by blackwall_defaults.
BW.Settings.density_contrast = setting("blackwall_density_contrast", 1.0, "Variation between dense and erased surfaces (reset to apply)", 0, 2)
BW.Settings.structural_fragments = setting("blackwall_structural_fragments", 1, "Occasional larger, irregular surface fragments (reset to apply)")
BW.Settings.world_corruption = setting("blackwall_world_corruption", 0.75, "Occasional world-anchored fragment displacement", 0, 2)
BW.Settings.npc_corruption = setting("blackwall_npc_corruption", 1, "Fragmented translucent red entity silhouettes")

BW.Colorways = {
    [0] = {
        world_abyss = Color(8, 58, 76, 58),
        world_dark = Color(16, 118, 136, 98),
        world_cyan = Color(34, 205, 225, 138),
        world_glow = Color(96, 224, 236, 148),
        world_hot = Color(196, 236, 244, 176),
        model = Color(10, 98, 126, 255),
        model_wire = Color(44, 206, 232, 255),
        ui_bloom = Color(132, 224, 236, 255),
        entity = Color(169, 28, 61, 88),
        entity_bright = Color(241, 47, 91, 135),
        entity_haze = Color(241, 47, 91, 255),
        entity_ghost = Color(255, 78, 118, 255),
        tracer_friendly = Color(45, 222, 240, 255),
        impact_friendly = Color(40, 225, 245, 255),
        tracer_hostile = Color(246, 42, 91, 255),
        impact_hostile = Color(246, 42, 91, 255),
        vm_root = Color(67, 237, 242, 72),
        vm_bright = Color(67, 237, 225, 126),
        vm_dim = Color(19, 170, 225, 54),
        corruption_blue = Color(29, 89, 221, 32)
    },
    [1] = {
        world_abyss = Color(58, 6, 10, 68),
        world_dark = Color(128, 18, 22, 112),
        world_cyan = Color(221, 28, 44, 158),
        world_glow = Color(255, 86, 78, 176),
        world_hot = Color(255, 213, 203, 208),
        model = Color(138, 16, 18, 255),
        model_wire = Color(255, 76, 62, 255),
        ui_bloom = Color(255, 110, 98, 255),
        entity = Color(170, 32, 54, 92),
        entity_bright = Color(255, 84, 112, 145),
        entity_haze = Color(255, 72, 96, 255),
        entity_ghost = Color(255, 126, 126, 255),
        tracer_friendly = Color(255, 72, 56, 255),
        impact_friendly = Color(255, 92, 70, 255),
        tracer_hostile = Color(255, 28, 72, 255),
        impact_hostile = Color(255, 28, 72, 255),
        vm_root = Color(255, 96, 90, 76),
        vm_bright = Color(255, 112, 98, 132),
        vm_dim = Color(198, 56, 48, 64),
        corruption_blue = Color(166, 32, 120, 34)
    },
    [2] = {
        world_abyss = Color(8, 72, 8, 64),
        world_dark = Color(22, 128, 28, 112),
        world_cyan = Color(48, 212, 62, 155),
        world_glow = Color(162, 255, 170, 178),
        world_hot = Color(226, 255, 226, 210),
        model = Color(16, 108, 20, 255),
        model_wire = Color(96, 255, 112, 255),
        ui_bloom = Color(192, 255, 196, 255),
        entity = Color(94, 210, 118, 92),
        entity_bright = Color(182, 255, 188, 142),
        entity_haze = Color(166, 255, 176, 255),
        entity_ghost = Color(216, 255, 220, 255),
        tracer_friendly = Color(72, 238, 86, 255),
        impact_friendly = Color(120, 255, 134, 255),
        tracer_hostile = Color(224, 255, 228, 255),
        impact_hostile = Color(224, 255, 228, 255),
        vm_root = Color(138, 255, 148, 76),
        vm_bright = Color(158, 255, 166, 132),
        vm_dim = Color(56, 180, 74, 64),
        corruption_blue = Color(118, 255, 132, 34)
    }
}
function BW.GetColorwayIndex()
    local cv = BW.Settings.colorway
    return math.Clamp(cv and cv:GetInt() or 0, 0, 2)
end
function BW.GetPalette()
    return BW.Colorways[BW.GetColorwayIndex()] or BW.Colorways[0]
end
BW.Palette = BW.GetPalette()

-- Runtime renderer state is independent of the user's requested ConVar value.
-- This allows both views to switch under one fully obscured transition frame.
BW.Active = BW.Settings.enabled:GetBool()
function BW.IsEnabled() return BW.Active end
-- Global Lua garbage collection impacts all client addons. These tuning
-- values are only applied while BLACKWALL is active, and the original pause
-- threshold is restored on disable / hot reload. Do not force full collects.
local savedGCPause = nil
local gcPacingActive = false
local function updateGCPacing()
    local wanted = BW.IsEnabled() and BW.Settings.gc_pacing:GetBool()
    if wanted and not gcPacingActive then
        local ok, previous = pcall(collectgarbage, "setpause", 120)
        if ok and type(previous) == "number" then
            savedGCPause = previous
            if previous < 120 then pcall(collectgarbage, "setpause", previous) end
            gcPacingActive = true
        end
    elseif not wanted and gcPacingActive then
        if savedGCPause then pcall(collectgarbage, "setpause", savedGCPause) end
        savedGCPause, gcPacingActive = nil, false
    end
end
BW.UpdateGCPacing = updateGCPacing
BW.RestoreGCPacing = function()
    if gcPacingActive then
        if savedGCPause then pcall(collectgarbage, "setpause", savedGCPause) end
        savedGCPause, gcPacingActive = nil, false
    end
end


local function sendState()
    if not IsValid(LocalPlayer()) then return end
    net.Start("blackwall_state_v09")
    net.WriteBool(BW.IsEnabled())
    net.WriteBool(BW.Settings.mute_sounds:GetBool())
    net.SendToServer()
end
-- Called by the transition exactly once at its fully covered midpoint.
-- World DSP, scanning, server mute state and streaming ambient audio follow
-- the actual renderer, never the earlier requested ConVar value.
function BW.ApplyEnabled(value)
    value = value and true or false
    if BW.Active == value then return end
    BW.Active = value
    updateGCPacing()
    sendState()
    if BW.Renderer and BW.Renderer.ResetHistory then BW.Renderer.ResetHistory() end
    if BW.Audio then BW.Audio.Update() end
    print(value and "[BLACKWALL] Connection established." or "[BLACKWALL] Connection closed.")
end
function BW.SetEnabled(value)
    value = value and true or false
    BW.Settings.enabled:SetBool(value)
    -- Safe when the same requested ConVar was already set (e.g. during a
    -- cancelled/reversed transition); Request deduplicates callback requests.
    if BW.Transition then BW.Transition.Request(value) else BW.ApplyEnabled(value) end
end
cvars.AddChangeCallback("blackwall_enabled", function(_, _, newValue)
    local target = (tonumber(newValue) or 0) ~= 0 or newValue == "true"
    if BW.Transition then BW.Transition.Request(target) else BW.ApplyEnabled(target) end
end, "Blackwall_ServerSyncEnabled")
cvars.AddChangeCallback("blackwall_gc_pacing", function()
    updateGCPacing()
end, "Blackwall_GCPacing")
cvars.AddChangeCallback("blackwall_mute_sounds", function()
    sendState()
    if BW.Audio then BW.Audio.Update() end
end, "Blackwall_ServerSyncMute")
cvars.AddChangeCallback("blackwall_audio_dsp", function()
    if BW.Audio then BW.Audio.Update() end
end, "Blackwall_AudioDSP")
cvars.AddChangeCallback("blackwall_white_highlights", function()
    if BW.Geometry then BW.Geometry.Reset() end
end, "Blackwall_HighlightReset")
cvars.AddChangeCallback("blackwall_colorway", function()
    BW.Palette = BW.GetPalette()
    if BW.Geometry then BW.Geometry.Reset() end
    if BW.Renderer and BW.Renderer.ResetHistory then BW.Renderer.ResetHistory() end
    if BW.FX and BW.FX.Reset then BW.FX.Reset() end
end, "Blackwall_ColorwayReset")
hook.Add("InitPostEntity", "Blackwall_SyncInitial", function()
    timer.Simple(0.6, function() if BLACKWALL == BW then sendState() end end)
end)
concommand.Add("blackwall_toggle", function() BW.SetEnabled(not BW.Settings.enabled:GetBool()) end)
concommand.Add("blackwall_on", function() BW.SetEnabled(true) end)
concommand.Add("blackwall_off", function() BW.SetEnabled(false) end)
concommand.Add("blackwall_reset", function()
    BW.Geometry.Reset()
    print("[BLACKWALL] Cleared cached geometry and scan coverage.")
end)
-- Restore the defaults from this build's setting(...) declarations,
-- not the archived/default values registered by older builds.
concommand.Add("blackwall_defaults", function()
    for name, value in pairs(BW.Defaults) do
        local cv = GetConVar(name)
        if cv then cv:SetString(value) end
    end
    BW.Geometry.Reset()
    if BW.FX and BW.FX.Reset then BW.FX.Reset() end
    if BW.Renderer and BW.Renderer.ResetHistory then BW.Renderer.ResetHistory() end
    updateGCPacing()
    sendState()
    print("[BLACKWALL] Restored script defaults and cleared cached state.")
end)
concommand.Add("blackwall_preset", function() RunConsoleCommand("blackwall_defaults") end)
-- Debugging: print the actual fog tint requested for representative distances.
-- The values map to $color2 brightness on persistent point/line meshes.
concommand.Add("blackwall_fog_status", function()
    local fog = BW.Geometry and BW.Geometry.FogAt
    if not fog then return end
    print(string.format("[BLACKWALL] Fog: strength=%.2f start=%d end=%d | cached mesh brightness:",
        BW.Settings.fog_strength:GetFloat(), BW.Settings.fog_start:GetInt(), BW.Settings.fog_end:GetInt()))
    for _, distance in ipairs({0, 500, 1200, 2400, 3600, 4800, 6000}) do
        print(string.format("  %d units: %.1f%%", distance, fog(distance) * 100))
    end
end)
concommand.Add("blackwall_status", function()
    print(string.format("[BLACKWALL] v%s | enabled=%s | points=%d | chunks=%d | view-jobs=%d | job=%d/%d",
        BW.Version, tostring(BW.IsEnabled()), BW.Geometry.Count(), BW.Geometry.ChunkCount(),
        BW.Geometry.CoverageCount(), BW.Geometry.JobProgress(), BW.Settings.budget:GetInt()))
    local s = BW.Geometry.Stats
    print(string.format("[BLACKWALL] Last frame: traces=%d hits=%d added=%d new patches=%d queued=%d (%.2fms) | visible chunks=%d | mesh rebuilds=%d (%.2fms) | FX received=%d",
        s.traces or 0, s.hits or 0, s.added or 0, s.patches or 0, s.pendingPatches or 0, s.sampleMs, s.visibleChunks, s.rebuilds, s.buildMs, BW.FX and BW.FX.received or 0))
    print(string.format("[BLACKWALL] Adaptive scan=%.2fms (yield %.3f) | mesh backlog=%d points | blocked=%d | eviction cleanup=%d points | LOD refreshes=%d",
        s.scanBudgetMs or 0, s.scanYield or 0, s.meshBacklog or 0, s.cacheBlocked or 0,
        s.evictionPending or 0, s.lodRefreshes or 0))
    print(string.format("[BLACKWALL] Cache capacity=%d free=%d | reclaim remaining=%d active=%s | evicted chunks=%d | nearby scan jobs=%d | stale patches skipped=%d",
        BW.Settings.cache:GetInt(), s.cacheFree or 0, s.reclaimRemaining or 0,
        tostring((s.reclaimRemaining or 0) > 0), s.evictedChunks or 0,
        s.nearbyJobs or 0, s.skippedPatches or 0))
    if s.scanHTan then
        print(string.format("[BLACKWALL] Focus scan covers the full screen: half-width tan=%.3f half-height tan=%.3f (engine FOV pre-scaled=%s)",
            s.scanHTan, s.scanVTan or 0, tostring(BW.View and BW.View.fovScaled or false)))
    end
end)
function BW.DisableOnRenderError()
    if BW.Transition then BW.Transition.Abort() end
    BW.Active = false
    BW.Settings.enabled:SetBool(false)
    updateGCPacing()
    sendState()
    if BW.Audio then BW.Audio.Update() end
end
hook.Add("InitPostEntity", "Blackwall_MapLoaded", function()
    BW.CurrentMap = game.GetMap()
    BW.Geometry.Reset()
end)
hook.Add("PostCleanupMap", "Blackwall_MapCleaned", function() BW.Geometry.Reset() end)
function BW.Shutdown()
    if BW.Profiler and BW.Profiler.Shutdown then BW.Profiler.Shutdown() end
    hook.Remove("RenderScene", "Blackwall_ReplaceScene")
    hook.Remove("PreDrawHUD", "Blackwall_RestoreToScreen")
    hook.Remove("ShouldDisableLegs", "Blackwall_HideLegs")
    hook.Remove("Think", "Blackwall_AutoSample")
    hook.Remove("InitPostEntity", "Blackwall_MapLoaded")
    hook.Remove("PostCleanupMap", "Blackwall_MapCleaned")
    hook.Remove("InitPostEntity", "Blackwall_SyncInitial")
    BW.RestoreGCPacing()
    cvars.RemoveChangeCallback("blackwall_gc_pacing", "Blackwall_GCPacing")
    cvars.RemoveChangeCallback("blackwall_enabled", "Blackwall_ServerSyncEnabled")
    cvars.RemoveChangeCallback("blackwall_mute_sounds", "Blackwall_ServerSyncMute")
    cvars.RemoveChangeCallback("blackwall_audio_dsp", "Blackwall_AudioDSP")
    cvars.RemoveChangeCallback("blackwall_colorway", "Blackwall_ColorwayReset")
    cvars.RemoveChangeCallback("blackwall_white_highlights", "Blackwall_HighlightReset")
    if BW.Geometry then BW.Geometry.Reset() end
    if BW.FX and BW.FX.Reset then BW.FX.Reset() end
    if BW.Transition then BW.Transition.Shutdown() end
    if BW.SettingsPanel then BW.SettingsPanel.Shutdown() end
    if BW.Audio then BW.Audio.Shutdown() end
    render.SetScissorRect(0, 0, 0, 0, false)
    render.OverrideDepthEnable(false, false)
    render.DepthRange(0, 1)
    render.SetBlend(1)
    render.MaterialOverride()
    render.SuppressEngineLighting(false)
end
updateGCPacing()
print("[BLACKWALL] v" .. BW.Version .. " loaded. Run blackwall_toggle.")
