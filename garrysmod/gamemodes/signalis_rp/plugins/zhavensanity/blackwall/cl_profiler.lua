-- BLACKWALL optional performance profiler.
-- No hook interception or sampling is active until blackwall_profile_start.
-- Times are elapsed client Lua wall-time, not isolated GPU timings.
if SERVER then return end
local BW = BLACKWALL
local P = {}
BW.Profiler = P

local clock = SysTime
local frameClock = RealFrameTime
local floor, max, min = math.floor, math.max, math.min
local format = string.format
local unpackResults = unpack or table.unpack
local function pack(...)
    return {n = select('#', ...), ...}
end

P.active = false
P.last = nil
P.sessionId = 0
P.hookWrappers = {}

local PROFILE_HOOKS = {
    Think = true, Tick = true, RenderScene = true, PreRender = true,
    PostRender = true, HUDPaint = true, HUDPaintBackground = true,
    RenderScreenspaceEffects = true, CreateMove = true, InputMouseApply = true,
    CalcView = true, SetupWorldFog = true, SetupSkyboxFog = true,
    PreDrawHUD = true, PostDrawHUD = true, PostDrawEffects = true,
    PreDrawEffects = true, PreDrawHalos = true, DrawOverlay = true,
    PreDrawOpaqueRenderables = true, PostDrawOpaqueRenderables = true,
    PreDrawTranslucentRenderables = true, PostDrawTranslucentRenderables = true,
    PreDrawViewModel = true, PostDrawViewModel = true,
    PreDrawPlayerHands = true, PostDrawPlayerHands = true,
    PostDraw2DSkyBox = true, PostDrawSkyBox = true,
    EntityEmitSound = true, PlayerFootstep = true,
    ShouldDrawLocalPlayer = true, HUDShouldDraw = true
}

local function addStat(dict, key, dt)
    local s = dict[key]
    if not s then
        s = {count = 0, total = 0, max = 0}
        dict[key] = s
    end
    s.count = s.count + 1
    s.total = s.total + dt
    if dt > s.max then s.max = dt end
end

function P.Begin(_)
    if P.active then return clock() end
    return nil
end
function P.Finish(name, started)
    if not started or not P.active then return end
    local dt = (clock() - started) * 1000
    addStat(P.data.phases, name, dt)
    local current = P.data.phaseWindow
    current[name] = (current[name] or 0) + dt
end

local function wrapClientHooks()
    local groups = hook.GetTable()
    local count = 0
    local events = {}
    for event in pairs(PROFILE_HOOKS) do events[#events + 1] = event end
    table.sort(events)
    for _, event in ipairs(events) do
        local group = groups[event]
        if group then
            -- Stable string identifiers are safe to restore. Entity identifiers
            -- are intentionally skipped: their lifetime may change mid-capture.
            local ids = {}
            for id, callback in pairs(group) do
                if type(id) == 'string' and type(callback) == 'function' and
                    not id:find('Blackwall_Profiler', 1, true) then
                    ids[#ids + 1] = id
                end
            end
            table.sort(ids)
            for _, id in ipairs(ids) do
                if count >= 240 then break end
                local original = group[id]
                if type(original) == 'function' then
                    local label = event .. ' :: ' .. id
                    local wrapper = function(...)
                        if not P.active then return original(...) end
                        local started = clock()
                        -- Preserve ALL return values, including nil gaps. This is
                        -- important for hooks that short-circuit on a return value.
                        local returns = pack(original(...))
                        local elapsed = (clock() - started) * 1000
                        addStat(P.data.hooks, label, elapsed)
                        P.data.hooksWindow = P.data.hooksWindow + elapsed
                        return unpackResults(returns, 1, returns.n)
                    end
                    hook.Add(event, id, wrapper)
                    if hook.GetTable()[event] and hook.GetTable()[event][id] == wrapper then
                        count = count + 1
                        P.hookWrappers[#P.hookWrappers + 1] =
                            {event = event, id = id, original = original, wrapper = wrapper}
                    end
                end
            end
        end
        if count >= 240 then break end
    end
    return count
end

local function restoreClientHooks()
    for _, item in ipairs(P.hookWrappers) do
        local group = hook.GetTable()[item.event]
        -- Never overwrite a callback changed or removed by another addon.
        if group and group[item.id] == item.wrapper then
            hook.Add(item.event, item.id, item.original)
        end
    end
    P.hookWrappers = {}
end

local function readMemoryKB()
    return collectgarbage('count')
end

local function snap()
    local s = (BW.Geometry and BW.Geometry.Stats) or {}
    local stored, pages, scratch = 0, 0, 0
    if BW.Geometry and BW.Geometry.StorageStats then stored, pages, scratch = BW.Geometry.StorageStats() end
    return {
        traces = s.traces or 0, hits = s.hits or 0,
        added = s.added or 0, patches = s.patches or 0,
        queued = s.pendingPatches or 0,
        scanMs = s.sampleMs or 0,
        buildMs = s.buildMs or 0,
        rebuilds = s.rebuilds or 0,
        visible = s.visibleChunks or 0,
        points = BW.Geometry and BW.Geometry.Count() or 0,
        chunks = BW.Geometry and BW.Geometry.ChunkCount() or 0,
        jobs = BW.Geometry and BW.Geometry.CoverageCount() or 0,
        cacheFree = s.cacheFree or 0,
        reclaimRemaining = s.reclaimRemaining or 0,
        evictedChunks = s.evictedChunks or 0,
        nearJobs = s.nearbyJobs or 0,
        stalePatches = s.skippedPatches or 0,
        meshBacklog = s.meshBacklog or 0,
        culledChunks = s.culledChunks or 0,
        trailCandidates = s.trailCandidates or 0,
        meshDrawCalls = s.meshDrawCalls or 0,
        mergedBatches = s.mergedBatches or 0,
        meshPointWork = s.meshPointWork or 0,
        storageRows = stored, storagePages = pages, scratchVectors = scratch
    }
end

local function sortedCopy(data)
    local a = {}
    for i = 1, #data do a[i] = data[i] end
    table.sort(a)
    return a
end
local function percentile(sorted, pct)
    if #sorted == 0 then return 0 end
    local at = max(1, min(#sorted, math.ceil(#sorted * pct)))
    return sorted[at]
end
local function roundMs(n) return format('%.3f', n or 0) end
local function safeString(s)
    return tostring(s or ''):gsub('[\r\n\t]', ' ')
end
local function csvEscape(s)
    s = safeString(s)
    if s:find('"', 1, true) or s:find(',', 1, true) then
        return '"' .. s:gsub('"', '""') .. '"'
    end
    return s
end

local function buildReports(data)
    local frames = data.frames
    local sorted = {}
    local totalMs, over16, over25, over33, over50, over100 = 0,0,0,0,0,0
    local totalScan, totalBuild, totalTraces, totalHits, totalAdded = 0,0,0,0,0
    for i, f in ipairs(frames) do
        sorted[i] = f.dt
        totalMs = totalMs + f.dt
        if f.dt > 16.667 then over16 = over16 + 1 end
        if f.dt > 25 then over25 = over25 + 1 end
        if f.dt > 33.333 then over33 = over33 + 1 end
        if f.dt > 50 then over50 = over50 + 1 end
        if f.dt > 100 then over100 = over100 + 1 end
        totalScan, totalBuild = totalScan + f.scanMs, totalBuild + f.buildMs
        totalTraces, totalHits = totalTraces + f.traces, totalHits + f.hits
        totalAdded = totalAdded + f.added
    end
    table.sort(sorted)
    local count = #frames
    local duration = max(data.elapsed, 0.001)
    local mean = count > 0 and totalMs / count or 0
    local p50, p95, p99 = percentile(sorted,0.50),percentile(sorted,0.95),percentile(sorted,0.99)
    local lines = {}
    local function line(s) lines[#lines+1] = s end
    line('BLACKWALL PERFORMANCE REPORT')
    line('Generated: ' .. safeString(data.date))
    line('Version: ' .. safeString(data.version) .. ' | Map: ' .. safeString(data.map))
    line(format('Resolution: %dx%d | BLACKWALL enabled at start: %s', data.width, data.height, tostring(data.enabled)))
    line(format('Duration: %.2fs | Frames: %d | Hook sampling: %s (%d callbacks wrapped)', duration, count,
        data.hookSampling and 'ON' or 'OFF', data.wrapped or 0))
    line('Measurements: client Lua elapsed wall-time. NO GPU timing; other engine rendering and GPU work cannot be attributed to hooks.')
    line('Frametimes use uncapped wall-clock intervals between Think callbacks; the first partial/setup interval is excluded. Engine RealFrameTime is retained separately in CSV.')
    line('Hook-wrapper timing adds overhead. For a control run: blackwall_profile_start 20 nohooks')
    line('Frame diagnostic counters are snapshots and may be one frame out of phase with render events.')
    line('')
    line('FRAMETIMES')
    line(format('Mean %.3f ms | Median %.3f ms | p95 %.3f ms | p99 %.3f ms | Worst %.3f ms',
        mean, p50, p95, p99, percentile(sorted, 1)))
    line(format('Mean FPS %.1f | 1%% low FPS proxy %.1f | 0.1%% low FPS proxy %.1f',
        mean > 0 and 1000/mean or 0, p99 > 0 and 1000/p99 or 0,
        percentile(sorted,0.999) > 0 and 1000/percentile(sorted,0.999) or 0))
    line(format('Frames >16.7ms: %d (%.1f%%) | >25ms: %d | >33.3ms: %d | >50ms: %d | >100ms: %d',
        over16, count > 0 and over16/count*100 or 0, over25, over33, over50, over100))
    line(format('Lua heap (all client addons): start %.1f MB | peak %.1f MB | end %.1f MB',
        data.memStart/1024, data.memMax/1024, data.memEnd/1024))
    local actualWall = {}
    for i,f in ipairs(frames) do actualWall[i] = f.wallMs or 0 end
    table.sort(actualWall)
    line(format('Wall-clock inter-Think: p99 %.3f ms | worst %.3f ms (not capped at 100ms)',
        percentile(actualWall,0.99),percentile(actualWall,1)))
    line('')
    line('BLACKWALL INTERNAL PHASES (inclusive times; nested phases should NOT be added together)')
    line(format('%-28s %9s %12s %12s %12s', 'Phase', 'Calls', 'Total ms', 'Mean ms', 'Max ms'))
    local phases = {}
    for name, s in pairs(data.phases) do phases[#phases+1] = {name=name, stat=s} end
    table.sort(phases,function(a,b) return a.stat.total > b.stat.total end)
    for _, item in ipairs(phases) do
        local s=item.stat
        line(format('%-28s %9d %12.2f %12.3f %12.3f', item.name,s.count,s.total,s.total/max(s.count,1),s.max))
    end
    line('')
    line('CLIENT HOOK CALLBACK IMPACTS (instrumented callbacks only, inclusive elapsed time)')
    line(format('%-56s %8s %11s %11s %11s', 'Event :: hook ID', 'Calls', 'Total ms', 'Mean ms', 'Max ms'))
    local hooks={}
    for name, s in pairs(data.hooks) do hooks[#hooks+1]={name=name,stat=s} end
    table.sort(hooks,function(a,b)return a.stat.total>b.stat.total end)
    for i=1,min(#hooks,75) do
        local x=hooks[i]
        local s=x.stat
        line(format('%-56s %8d %11.2f %11.3f %11.3f', x.name:sub(1,56),s.count,s.total,s.total/max(s.count,1),s.max))
    end
    if #hooks==0 then line('(No hook callbacks sampled; selected hook mode may have been disabled.)') end
    if #hooks>75 then line(format('... %d additional hooks omitted from TXT; selectivity limit reached',#hooks-75)) end
    line('')
    line('SCENE / POINT CLOUD SUMMARY (per-frame snapshots, approximate)')
    line(format('Sampled traces: %d | hits: %d | new points: %d',totalTraces,totalHits,totalAdded))
    line(format('Scan timing sum: %.2f ms | rebuild timing sum: %.2f ms',totalScan,totalBuild))
    local last=frames[#frames]
    if last then
        line(format('At end: cached points %d | chunks %d | scan jobs %d | pending patches %d | visible chunks %d',
            last.points,last.chunks,last.jobs,last.queued,last.visible))
        line(format('Streaming: free slots %d | reclaim remaining %d | evicted chunks %d | nearby background jobs %d | stale patches dropped %d | mesh backlog %d',
            last.cacheFree,last.reclaimRemaining,last.evictedChunks,last.nearJobs,last.stalePatches,last.meshBacklog))
        line(format('Render pruning: off-screen/rear chunks skipped %d | peripheral candidates projected %d',
            last.culledChunks or 0,last.trailCandidates or 0))
        line(format('Mesh batching: detail/LOD draw calls %d | incremental batches merged since reset %d',
            last.meshDrawCalls or 0,last.mergedBatches or 0))
        line(format('Main mesh build point visits this frame: %d',last.meshPointWork or 0))
        line(format('Point storage: %d live rows | %d allocated row slots | %d reusable scratch vectors',
            last.storageRows or 0,last.storagePages or 0,last.scratchVectors or 0))
    end
    line('')
    line('WORST FRAMES')
    local top={}
    for i,f in ipairs(frames) do top[#top+1]={i=i,f=f} end
    table.sort(top,function(a,b)return a.f.dt>b.f.dt end)
    line('Index    t(s)   frame(ms) render(ms) sample(ms) build(ms) bloom(ms) hooks(ms)  points')
    for i=1,min(20,#top) do
        local x=top[i]
        line(format('%5d %9.2f %10.3f %10.3f %10.3f %9.3f %9.3f %9.3f %7d',
            x.i,x.f.t,x.f.dt,x.f.renderMs,x.f.scanPhaseMs,x.f.meshPhaseMs,
            x.f.bloomMs,x.f.hooksMs,x.f.points))
    end
    line('')
    line('SETTINGS (values at recording start)')
    local keys={}
    for name in pairs(data.settings) do keys[#keys+1]=name end
    table.sort(keys)
    for _,name in ipairs(keys) do line(name .. '=' .. safeString(data.settings[name])) end
    line('')
    line('DIAGNOSTIC INTERPRETATION')
    line('If high frametimes coincide with scan/build spikes, inspect the respective phase and chunk budgets.')
    line('If high frametimes occur while measured Lua phases are short, investigate GPU load, render-target copies, engine time and other addons.')
    line('Hook costs are inclusive and can overlap BLACKWALL phase totals. Callbacks registered after recording starts are not wrapped.')
    line('GMod profiler wrappers can affect timing; compare with a nohooks profile for baseline.')

    local csv={
        'frame,elapsed_s,frame_ms,render_scene_ms,render_entity_models_ms,render_animated_ms,scan_phase_ms,scan_trace_ms,scan_patch_ms,mesh_phase_ms,bloom_ms,composite_ms,hook_callback_sum_ms,scan_snapshot_ms,mesh_snapshot_ms,traces,hits,new_points,new_patches,pending_patches,rebuilds,visible_chunks,cached_points,total_chunks,scan_jobs,free_cache_slots,reclaim_remaining,evicted_chunks,nearby_jobs,stale_patches_dropped,mesh_backlog,wall_frame_ms,lua_heap_mb,viewmodel_bones_ms,viewmodel_pose_ms,viewmodel_sprites_ms,cache_maintenance_ms,culled_chunks,trail_candidates,mesh_draw_calls,merged_batches,engine_frame_ms,mesh_point_work,storage_rows,storage_pages,scratch_vectors'
    }
    for i,f in ipairs(frames) do
        csv[#csv+1] = format('%d,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.4f,%.3f,%.4f,%.4f,%.4f,%.4f,%d,%d,%d,%d,%.4f,%d,%d,%d,%d',
            i,f.t,f.dt,f.renderMs,f.modelsMs,f.animatedMs,f.scanPhaseMs,f.raysMs,f.patchesMs,
            f.meshPhaseMs,f.bloomMs,f.compositeMs,f.hooksMs,f.scanMs,f.buildMs,
            f.traces,f.hits,f.added,f.patches,f.queued,f.rebuilds,f.visible,f.points,f.chunks,f.jobs,
            f.cacheFree,f.reclaimRemaining,f.evictedChunks,f.nearJobs,f.stalePatches,f.meshBacklog,
            f.wallMs or 0,f.heapMB or 0,f.vmSetupMs or 0,f.vmPoseMs or 0,
            f.vmDrawMs or 0,f.cacheMaintenanceMs or 0,f.culledChunks or 0,f.trailCandidates or 0,
            f.meshDrawCalls or 0,f.mergedBatches or 0,f.engineMs or 0,f.meshPointWork or 0,
            f.storageRows or 0,f.storagePages or 0,f.scratchVectors or 0)
    end
    return table.concat(lines,'\n') .. '\n',table.concat(csv,'\n') .. '\n'
end

local function saveData(data)
    file.CreateDir('blackwall')
    file.CreateDir('blackwall/profiles')
    local base = format('blackwall/profiles/profile_%s_%03d', os.date('%Y%m%d_%H%M%S'), data.sessionId)
    local report,csv = buildReports(data)
    local wroteTxt = file.Write(base..'.txt', report)
    local wroteCsv = file.Write(base..'_frames.csv', csv)
    if not wroteTxt or not wroteCsv then
        ErrorNoHalt('[BLACKWALL] Profiler report write failed; check DATA folder permissions.\n')
        return
    end
    data.report = report
    data.reportPath = 'garrysmod/data/'..base..'.txt'
    data.csvPath = 'garrysmod/data/'..base..'_frames.csv'
    print('[BLACKWALL] Profile complete. Reports:')
    print('  '..data.reportPath)
    print('  '..data.csvPath)
    print('[BLACKWALL] Attach the TXT and CSV here for analysis.')
end

function P.Stop(reason)
    if not P.active then
        print('[BLACKWALL] No active profile. Use blackwall_profile_start 20')
        return
    end
    P.active = false
    restoreClientHooks()
    local data = P.data
    data.elapsed = clock() - data.started
    data.memEnd = readMemoryKB()
    P.last = data
    P.data = nil
    saveData(data)
end

function P.StartRecording(seconds, includeHooks)
    if P.active then P.Stop('restarted') end
    seconds = max(3,min(90, tonumber(seconds) or 20))
    P.sessionId = P.sessionId + 1
    local settings = {}
    for name in pairs(BW.Defaults or {}) do
        local cv = GetConVar(name)
        settings[name] = cv and cv:GetString() or '<missing>'
    end
    local started=clock()
    local mem = readMemoryKB()
    P.data = {
        sessionId=P.sessionId, started=started, requested=seconds,
        stopAt=started+seconds, date=os.date('%Y-%m-%d %H:%M:%S'),
        map=game.GetMap(), version=BW.Version or '?',
        width=ScrW(),height=ScrH(),enabled=BW.IsEnabled(),
        hookSampling=includeHooks,wrapped=0,
        memStart=mem,memMax=mem,frames={},phases={},hooks={},settings=settings,
        phaseWindow={},hooksWindow=0,
    }
    P.lastTickTime = nil
    P.active = true
    if includeHooks then P.data.wrapped = wrapClientHooks() end
    print(format('[BLACKWALL] Profiling for %.0fs; %d client hooks instrumented. Keep playing/moving normally.',
        seconds,P.data.wrapped))
end

local frameCounter=0
hook.Add('Think','Blackwall_ProfilerTick',function()
    if not P.active then return end
    local data=P.data
    if not data then return end
    local now = clock()
    local previous = P.lastTickTime
    P.lastTickTime = now
    if not previous then
        -- Console dispatch, hook wrapping and a partial frame are not a full
        -- gameplay sample. Start a complete interval at this first Think.
        data.started, data.stopAt = now, now + data.requested
        data.phases, data.hooks, data.phaseWindow = {}, {}, {}
        data.hooksWindow = 0
        data.memStart = readMemoryKB()
        data.memMax = data.memStart
        return
    end
    local wallMs = (now - previous) * 1000
    local ms=wallMs
    if ms > 0 and ms < 30000 and #data.frames < 25000 then
        local stats=snap()
        stats.t=clock()-data.started
        stats.dt=ms
        stats.wallMs=wallMs
        stats.engineMs=frameClock()*1000
        stats.heapMB=readMemoryKB()/1024
        local phases=data.phaseWindow
        stats.renderMs=phases['render.scene_total'] or 0
        stats.modelsMs=phases['render.entity_models'] or 0
        stats.animatedMs=phases['render.animated_particles'] or 0
        stats.vmSetupMs=phases['viewmodel.setup_bones'] or 0
        stats.vmPoseMs=phases['viewmodel.pose_sample'] or 0
        stats.vmDrawMs=phases['viewmodel.sprite_draw'] or 0
        stats.cacheMaintenanceMs=phases['cache.maintenance'] or 0
        stats.scanPhaseMs=phases['scan.total'] or 0
        stats.raysMs=phases['scan.traces_and_edges'] or 0
        stats.patchesMs=phases['scan.surface_patches'] or 0
        stats.meshPhaseMs=phases['geometry.mesh_rebuild'] or 0
        stats.bloomMs=phases['post.bloom_blur'] or 0
        stats.compositeMs=phases['post.composite'] or 0
        stats.hooksMs=data.hooksWindow
        data.phaseWindow={}
        data.hooksWindow=0
        data.memMax = max(data.memMax,stats.heapMB*1024)
        data.frames[#data.frames+1]=stats
    end
    frameCounter=frameCounter+1
    if frameCounter%30==0 then
        data.memMax=max(data.memMax,readMemoryKB())
    end
    if clock()>=data.stopAt or #data.frames>=25000 then
        P.Stop('duration complete')
    end
end)

concommand.Add('blackwall_profile_start',function(_,_,args)
    local seconds=tonumber(args[1]) or 20
    local mode=string.lower(args[2] or 'hooks')
    local includeHooks=mode~='0' and mode~='off' and mode~='nohooks' and mode~='none'
    P.StartRecording(seconds,includeHooks)
end)
concommand.Add('blackwall_profile_stop',function()P.Stop('manual stop')end)
concommand.Add('blackwall_profile_dump',function()
    if P.active then
        print('[BLACKWALL] Capture still running. Use blackwall_profile_stop to save it.')
    elseif P.last then
        saveData(P.last)
    else
        print('[BLACKWALL] No previous capture. Run blackwall_profile_start 20.')
    end
end)
concommand.Add('blackwall_profile_help',function()
    print('[BLACKWALL] blackwall_profile_start 20          -- 20s phase + client-hook profile')
    print('[BLACKWALL] blackwall_profile_start 20 nohooks  -- low-overhead comparison')
    print('[BLACKWALL] blackwall_profile_stop              -- stop early and save')
    print('[BLACKWALL] blackwall_profile_dump              -- re-export previous capture')
    print('[BLACKWALL] Files are saved under garrysmod/data/blackwall/profiles/')
end)

function P.Shutdown()
    if P.active then P.Stop('addon reload') end
    restoreClientHooks()
    hook.Remove('Think','Blackwall_ProfilerTick')
end
