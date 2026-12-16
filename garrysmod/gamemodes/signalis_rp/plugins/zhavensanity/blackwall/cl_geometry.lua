-- BLACKWALL v0.9: persistent world-space reconstruction inspired by datae's LIDAR.
-- Samples persist, render through walls, and progressively spread via relay probes.
-- No conventional BSP pass. Only point/line/model submissions are rendered.
--
-- v0.11 performance notes:
--  * Point attributes live in plain, dense per-field arrays (structure of
--    arrays). The former metatable-backed columns ran a Lua function plus
--    several C Vector writes for EVERY attribute read; hot paths now read raw
--    numbers and only touch Vector userdata when an engine API needs one.
--  * Spatial keys for chunks, LOD cells, patches and damage cells are packed
--    numbers instead of freshly concatenated strings.
--  * ConVars used by the per-point insertion path are read once per scan.
--  * Scan decisions (edge probes, ray length, relays) no longer derive from
--    the same index as the Halton screen coordinate. The old `index % 4`
--    style tests selected only the LEFT quarter of the screen for edge
--    detection (and the left half for relays / longer rays). See sampleFromJob.
local BW = BLACKWALL
local Geometry = {}
BW.Geometry = Geometry
Geometry.Stats = {traces = 0, sampleMs = 0, visibleChunks = 0, rebuilds = 0, buildMs = 0,
    culledChunks = 0, trailCandidates = 0, meshDrawCalls = 0, mergedBatches = 0, meshPointWork = 0}
local Stats = Geometry.Stats

local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
local sin, cos, pi = math.sin, math.cos, math.pi
local huge = math.huge
local Clamp = math.Clamp

local chunks, chunkList, buckets, jobs, patchCells = {}, {}, {}, {}, {}
local visible = {}
local patchQueue, patchHead, patchTail = {}, 1, 0
local total, lastTrim, jobCursor = 0, 0, 1
local evictionQueue, evictionHead = {}, 1
local lastEvictOrigin, lastEvictDirection, lastEvictTime = nil, nil, -100
local cacheTravelAnchor, reclaimRemaining, evictedChunks = nil, 0, 0
local nearbyJobCount, stalePatchesSkipped = 0, 0
local lastReclaimAt, refillTopups, travelledForReclaim = -100, 0, false
local scanYield, lastScanOrigin, lastScanDirection, boostUntil = 0.40, nil, nil, 0
local cacheBlocked = 0
-- Impact holes are rebuilt one small, already-cached mesh batch at a time.
-- Never rebuild a whole 320-unit chunk when one bullet hits a wall.
local impactRebuildQueue, impactQueueHead = {}, 1
-- Points erased by bullets/explosions keep their original cache slots; later
-- surface scans can restore them without growing the point cache indefinitely.
local erasedPointCount, erasedCells = 0, {}
local explosionJobs, explosionHead = {}, 1
local nextRestoreWindow, restoredThisWindow = 0, 0
-- The visible-list cache must track chunk identity, not just chunk count.
local chunkRevision = 0
local chunkSize, bucketSize = 320, 64
local pointMaterial = Material("blackwall/point.png", "smooth nocull ignorez")
-- The square grid uses its own surface-aligned mesh and square alpha texture.
-- Do not render it with the circular point material or crossed narrow quads.
local squareMaterial = Material("blackwall/square.png", "smooth nocull ignorez")
local hazeMaterial = Material("blackwall/haze.png", "smooth nocull ignorez")
local lineMaterial = CreateMaterial("blackwall/filaments_v07", "UnlitGeneric", {
    ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1",
    ["$translucent"] = "1", ["$ignorez"] = "1", ["$nocull"] = "1"
})

-- Cached IMesh batches are not models. render.SetBlend() does not reliably
-- modulate their opacity, so v0.10.18 applied fog math without changing most
-- of the actual world geometry. Use dedicated UnlitGeneric materials with
-- real $color2 and $alpha shader parameters instead. Keep the original PNG
-- material for sprites, which already receive alpha through render.DrawSprite.
-- All three materials preserve the original mesh vertex format and texture.
local function makeWorldMeshMaterial(name, source)
    local texture = source:GetTexture("$basetexture")
    return CreateMaterial(name, "UnlitGeneric", {
        ["$basetexture"] = texture and texture:GetName() or "color/white",
        ["$vertexcolor"] = "1", ["$vertexalpha"] = "1",
        ["$translucent"] = "1", ["$ignorez"] = "1", ["$nocull"] = "1",
        ["$color2"] = "[1 1 1]", ["$alpha"] = "1"
    })
end
local meshPointMaterial = makeWorldMeshMaterial("blackwall/world_points_fog_v01019", pointMaterial)
local meshSquareMaterial = makeWorldMeshMaterial("blackwall/world_squares_fog_v01019", squareMaterial)
local meshLineMaterial = makeWorldMeshMaterial("blackwall/world_filaments_fog_v01019", lineMaterial)
local meshFogTint = Vector(1, 1, 1)
local function useFogMeshMaterial(material, opacity, brightness)
    -- RGB darkening is applied by the shader for every IMesh draw, including
    -- fixed cached geometry. This is independent of vertex alpha, so it works
    -- even on drivers/builds where non-model SetBlend has no effect.
    local tint = Clamp(brightness, 0, 1)
    meshFogTint.x, meshFogTint.y, meshFogTint.z = tint, tint, tint
    material:SetVector("$color2", meshFogTint)
    material:SetFloat("$alpha", Clamp(opacity, 0, 1))
    render.SetMaterial(material)
end
local traceData = { mask = MASK_SOLID_BRUSHONLY or MASK_SOLID }
local UP = Vector(0, 0, 1)
local function currentPalette()
    return BW.GetPalette and BW.GetPalette() or BW.Palette
end
BW.Palette = currentPalette()

-- Reusable Vector userdata for engine calls (mesh.QuadEasy, DrawSprite,
-- TraceLine). Every engine API used here copies its arguments immediately.
local VECTOR_META = FindMetaTable and FindMetaTable("Vector")
local setUnpacked = VECTOR_META and VECTOR_META.SetUnpacked
local setv
if setUnpacked then
    setv = function(v, x, y, z) setUnpacked(v, x, y, z); return v end
else
    setv = function(v, x, y, z) v.x, v.y, v.z = x, y, z; return v end
end
local vA, vB, vC, vD = Vector(0, 0, 0), Vector(0, 0, 0), Vector(0, 0, 0), Vector(0, 0, 0)
local traceStart, traceEnd = Vector(0, 0, 0), Vector(0, 0, 0)
local probeStart, probeEnd = Vector(0, 0, 0), Vector(0, 0, 0)
local function norm3(x, y, z)
    local l = sqrt(x * x + y * y + z * z)
    if l > 0 then return x / l, y / l, z / l end
    return x, y, z
end

-- Pool immutable, quantized point colors. At several hundred thousand points,
-- creating one separate Color table per point puts considerable pressure on
-- Lua's heap and its collector. A 4-alpha-step difference is imperceptible
-- under BLACKWALL's bloom but eliminates almost all point Color allocations.
local sharedPointColors = {}
local exactPointColors = {}
-- Mesh/sprite APIs truncate color channels to bytes, so sharing one table
-- per integer alpha is identical to allocating a fresh Color every time.
local function exactPointColor(base, alpha)
    alpha = floor(alpha)
    if alpha > 255 then alpha = 255 end
    local rgb = base.r * 65536 + base.g * 256 + base.b
    local colors = exactPointColors[rgb]
    if not colors then colors = {}; exactPointColors[rgb] = colors end
    local color = colors[alpha]
    if not color then color = Color(base.r, base.g, base.b, alpha); colors[alpha] = color end
    return color
end
local function pointColorFor(base, strength)
    local alpha = max(2, min(255, floor(base.a * strength / 4 + 0.5) * 4))
    local palette = sharedPointColors[base]
    if not palette then palette = {}; sharedPointColors[base] = palette end
    local color = palette[alpha]
    if not color then
        color = Color(base.r, base.g, base.b, alpha)
        palette[alpha] = color
    end
    return color
end

-- Point identities are numbers. Their attributes live in dense per-field
-- arrays (one Lua array per attribute). Unset attributes hold `false` so the
-- arrays never become sparse hashes; released IDs are recycled.
-- Vector attributes are stored as three plain numbers each.
local C -- column set, replaced wholesale on Reset
local COLUMN_NAMES = {
    "px", "py", "pz", "nx", "ny", "nz", "fx", "fy", "fz", "ax", "ay", "az",
    "bucket", "spacing", "edge", "kind", "color", "seed", "size", "born", "micro",
    "structural", "stripAxis", "stripLength", "dense", "lineAllowed", "lineWeight",
    "lineBroken", "lineAnim", "warp", "sway", "chunk", "range", "erased", "fringe",
    "nxt", "prv", "alive"
}
local COLUMN_COUNT = #COLUMN_NAMES
local columnList = {}
local rescanAt = {} -- sparse: only erased points carry a cooldown
local freePointIDs, nextPointID, storedPoints = {}, 0, 0
-- Rows are pre-reserved a little at a time (see reserveRows) so the arrays'
-- doubling reallocations never land as one large copy on a single frame.
local columnFill, reservedIDs, reserveTarget, reserveColumn = {}, 0, 0, 1
local function newColumns()
    C = {}
    for i = 1, COLUMN_COUNT do
        local column = {}
        C[COLUMN_NAMES[i]] = column
        columnList[i] = column
        columnFill[i] = 0
    end
    rescanAt = {}
    freePointIDs, nextPointID, storedPoints = {}, 0, 0
    reservedIDs, reserveTarget, reserveColumn = 0, 0, 1
end
newColumns()
local function reserveRows(cap)
    if reserveTarget <= reservedIDs then
        if nextPointID < reservedIDs * 0.25 or reservedIDs >= cap * 1.2 then return end
        reserveTarget = min(max(reservedIDs * 2, 16384), floor(cap * 1.2) + 1024)
        if reserveTarget <= reservedIDs then return end
        reserveColumn = 1
    end
    local writes = 196608
    while writes > 0 and reserveColumn <= COLUMN_COUNT do
        local column = columnList[reserveColumn]
        -- IDs above nextPointID are unused, so this never touches live rows.
        local from = max(columnFill[reserveColumn], nextPointID) + 1
        local to = min(reserveTarget, from + writes - 1)
        for i = from, to do column[i] = false end
        if to >= from then writes = writes - (to - from + 1) end
        if to > columnFill[reserveColumn] then columnFill[reserveColumn] = to end
        if to >= reserveTarget then reserveColumn = reserveColumn + 1 end
    end
    if reserveColumn > COLUMN_COUNT then reservedIDs = reserveTarget end
end

local pointStore = {}
-- Legacy attribute names accepted by the diagnostic accessors.
local vectorAttributes = {pos = "p", normal = "n", facing = "f", axis = "a"}
local legacyNames = {denseRegion = "dense", drawRange = "range"}
pointStore.Fields = {}
for i = 1, COLUMN_COUNT do pointStore.Fields[COLUMN_NAMES[i]] = i end
function pointStore.Create()
    local id = freePointIDs[#freePointIDs]
    if id then freePointIDs[#freePointIDs] = nil
    else nextPointID = nextPointID + 1; id = nextPointID end
    local list = columnList
    for i = 1, COLUMN_COUNT do list[i][id] = false end
    C.alive[id] = true
    storedPoints = storedPoints + 1
    return id
end
function pointStore.Get(id, name)
    if not C.alive[id] then return nil end
    local prefix = vectorAttributes[name]
    if prefix then
        local x = C[prefix .. "x"][id]
        if x == false or x == nil then return nil end
        return Vector(x, C[prefix .. "y"][id], C[prefix .. "z"][id])
    end
    if name == "rescanAt" then return rescanAt[id] end
    local column = C[legacyNames[name] or name]
    if not column then return nil end
    local value = column[id]
    if value == false then return nil end
    return value
end
function pointStore.Set(id, name, value)
    local prefix = vectorAttributes[name]
    if prefix then
        C[prefix .. "x"][id] = value and value.x or false
        C[prefix .. "y"][id] = value and value.y or false
        C[prefix .. "z"][id] = value and value.z or false
        return
    end
    if name == "rescanAt" then rescanAt[id] = value; return end
    local column = C[legacyNames[name] or name]
    if column then column[id] = (value == nil) and false or value end
end
function pointStore.Attach(id, bucketKey)
    local nxt, prv = C.nxt, C.prv
    local head = buckets[bucketKey]
    -- Intrusive ordered list: head.previous also holds the tail.
    if head then
        local tail = prv[head]
        nxt[tail], prv[id], prv[head] = id, tail, id
    else
        buckets[bucketKey], prv[id] = id, id
    end
    nxt[id] = false
end
function pointStore.Detach(id, bucketKey)
    local head = buckets[bucketKey]
    if not head then return end
    local nxt, prv = C.nxt, C.prv
    local nextID, previous = nxt[id], prv[id]
    if head == id then
        buckets[bucketKey] = nextID or nil
        if nextID then prv[nextID] = previous end
    else
        nxt[previous] = nextID
        if nextID then prv[nextID] = previous
        else prv[head] = previous end
    end
    nxt[id], prv[id] = false, false
end
function pointStore.Next(id) return C.nxt[id] or nil end
function pointStore.Release(id)
    if not C.alive[id] then return end
    local list = columnList
    for i = 1, COLUMN_COUNT do list[i][id] = false end
    rescanAt[id] = nil
    storedPoints = storedPoints - 1
    freePointIDs[#freePointIDs + 1] = id
end
function pointStore.Reset() newColumns() end
-- Returns: live rows, allocated row slots, scratch vectors.
function Geometry.StorageStats() return storedPoints, nextPointID, 8 end
Geometry.PointStore = pointStore -- Internal cache access for diagnostics.


local function hash(n)
    local v = sin(n * 12.9898 + 78.233) * 43758.5453
    return v - floor(v)
end
-- Continuous two-scale value noise projected into the surface's tangent plane.
-- Adjacent points share cached corner noise, avoiding many repeated sin/hash
-- calls during rapid acquisition of surfaces.
local noiseCorners, noiseCornerCount = {}, 0
local function cornerNoise(x, y, salt)
    local tableForSalt = noiseCorners[salt]
    if not tableForSalt then
        tableForSalt = {}
        noiseCorners[salt] = tableForSalt
    end
    local row = tableForSalt[x]
    if not row then
        row = {}
        tableForSalt[x] = row
    end
    local value = row[y]
    if value == nil then
        value = hash(x * 17.13 + y * 39.71 + salt)
        row[y] = value
        noiseCornerCount = noiseCornerCount + 1
        if noiseCornerCount > 24000 then
            noiseCorners, noiseCornerCount = {}, 0
        end
    end
    return value
end
local function smoothNoise2(x, y, scale, salt)
    local fx, fy = x / scale, y / scale
    local ix, iy = floor(fx), floor(fy)
    local tx, ty = fx - ix, fy - iy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    local a = cornerNoise(ix, iy, salt)
    local b = cornerNoise(ix + 1, iy, salt)
    local c = cornerNoise(ix, iy + 1, salt)
    local d = cornerNoise(ix + 1, iy + 1, salt)
    return (a + (b - a) * tx) * (1 - ty) + (c + (d - c) * tx) * ty
end
local function regionProfile(px, py, pz, nx, ny, nz)
    local ax, ay, az = abs(nx), abs(ny), abs(nz)
    local u, v, salt
    if az >= ax and az >= ay then
        u, v, salt = px, py, 19
    elseif ax >= ay then
        u, v, salt = py, pz, 37
    else
        u, v, salt = px, pz, 53
    end
    local large = smoothNoise2(u, v, 330, salt)
    local fine = smoothNoise2(u, v, 105, salt + 11)
    return Clamp(large * 0.69 + fine * 0.31, 0, 1)
end
local function corruptionProfile(px, py, pz, nx, ny, nz)
    local ax, ay, az = abs(nx), abs(ny), abs(nz)
    local u, v, salt
    if az >= ax and az >= ay then
        u, v, salt = px, py, 101
    elseif ax >= ay then
        u, v, salt = py, pz, 137
    else
        u, v, salt = px, pz, 173
    end
    local warpedU = u * 0.88 + v * 0.17
    local warpedV = v * 1.09 - u * 0.11
    local broad = smoothNoise2(warpedU, warpedV, 480, salt)
    local bands = smoothNoise2(warpedU * 1.55, warpedV * 1.28, 170, salt + 19)
    local fine = smoothNoise2(warpedU * 1.9, warpedV * 1.7, 74, salt + 41)
    return Clamp(broad * 0.54 + bands * 0.28 + fine * 0.18, 0, 1)
end

local function halton(n, b)
    local result, divisor = 0, 1
    while n > 0 do
        divisor = divisor / b
        result = result + divisor * (n % b)
        n = floor(n / b)
    end
    return result
end
-- Additive-recurrence (Weyl) sequences with irrational steps. Used for the
-- per-ray DECISIONS so they are statistically independent of the Halton
-- base-2/base-3 screen coordinates. (n * a) mod 1 stays equidistributed on
-- every residue class of n, so no screen region is starved of edge probes.
local WEYL_EDGE = 0.6180339887498949  -- golden ratio - 1
local WEYL_RANGE = 0.4142135623730951 -- sqrt(2) - 1
local WEYL_SPREAD = 0.7320508075688772 -- sqrt(3) - 1
local WEYL_RELAY = 0.1415926535897932 -- pi - 3
local WEYL_FLIP = 0.7182818284590452  -- e - 2
local WEYL_SIDE = 0.6457513110645906  -- sqrt(7) - 2
local WEYL_LIFT = 0.3166247903554     -- sqrt(11) - 3
local function weyl(n, step)
    local v = n * step
    return v - floor(v)
end

local function key(x, y, z) return x .. ":" .. y .. ":" .. z end
-- Packed numeric cell keys (16 bits per axis) for chunk, LOD, patch and
-- damage grids. Exact in doubles; enormous coordinates fall back to strings.
local function cellKey(x, y, z)
    if x < -32768 or x > 32767 or y < -32768 or y > 32767 or z < -32768 or z > 32767 then
        return key(x, y, z)
    end
    return ((x + 32768) * 65536 + (y + 32768)) * 65536 + (z + 32768)
end
local function lodKey(x, y, z) return cellKey(floor(x / 104), floor(y / 104), floor(z / 104)) end
local function erasedCellKey(x, y, z) return cellKey(floor(x / 128), floor(y / 128), floor(z / 128)) end
-- Collision-free 17-bit coordinates plus one layer bit, exactly representable
-- by Lua's double numbers. Avoid allocating 27 coordinate strings for each
-- spacing query. Unusually large/custom maps retain the string-key fallback.
local function pointBucketKey(x, y, z, micro)
    if x < -65536 or x > 65535 or y < -65536 or y > 65535 or z < -65536 or z > 65535 then
        return (micro and "m:" or "b:") .. key(x, y, z)
    end
    return (x + 65536) * 17179869184 + (y + 65536) * 131072 + (z + 65536) +
        (micro and 2251799813685248 or 0)
end
local function meshValid(m)
    return m and m.IsValid and m:IsValid()
end
local function destroy(m)
    if not m then return end
    -- Production IMesh objects are userdata. Accept Lua-table mocks as well.
    if type(m) == "table" and not m.IsValid then
        for _, part in pairs(m) do destroy(part) end
    elseif meshValid(m) then
        m:Destroy()
    end
end
local function noteMeshFailure(ch, detail)
    -- A malformed or evicted mesh must never take down the whole RenderScene.
    local now = RealTime()
    ch.dirty = true
    ch.repair = true
    ch.retryAt = max(ch.retryAt or 0, now + 1.5)
    if now - (ch.lastMeshWarning or -100) > 4 then
        ch.lastMeshWarning = now
        ErrorNoHalt("[BLACKWALL] Rebuilding invalid mesh in chunk " .. tostring(ch.id) .. ": " .. tostring(detail) .. "\n")
    end
end
local function validBatch(batch)
    if not batch then return false end
    if type(batch) ~= "table" or batch.IsValid then return meshValid(batch) end
    for _, part in pairs(batch) do if meshValid(part) then return true end end
    return false
end
-- Erasing every point in an impact batch deliberately leaves `false` in its
-- original array slot. Preserve those slots: active drawRange indices and
-- appendChunk's #batch indexing both rely on a contiguous array.
local function emptyBatch(batch)
    if type(batch) ~= "table" or batch.IsValid then return false end
    for _, part in pairs(batch) do
        if part ~= false then return false end
    end
    return true
end
local function drawBatch(ch, field)
    local batch = ch[field]
    if not batch then return end
    if type(batch) ~= "table" or batch.IsValid then batch = {batch}; ch[field] = batch end
    local draws = 0
    for i = 1, #batch do
        local part = batch[i]
        if part == false then
            -- Expected empty slot after impact erasure, not a broken IMesh.
        elseif meshValid(part) then
            draws = draws + 1
            local ok, err = pcall(part.Draw, part)
            if not ok then
                noteMeshFailure(ch, err)
                batch[i] = false
            end
        else
            noteMeshFailure(ch, "IMesh no longer valid")
            batch[i] = false
        end
    end
    Stats.meshDrawCalls = Stats.meshDrawCalls + draws
end
local function chunkFor(x, y, z)
    local gx, gy, gz = floor(x / chunkSize), floor(y / chunkSize), floor(z / chunkSize)
    local id = cellKey(gx, gy, gz)
    local chunk = chunks[id]
    if chunk then return chunk end
    local cx, cy, cz = (gx + 0.5) * chunkSize, (gy + 0.5) * chunkSize, (gz + 0.5) * chunkSize
    chunk = {
        id = id, gx = gx, gy = gy, gz = gz,
        center = Vector(cx, cy, cz), cx = cx, cy = cy, cz = cz,
        points = {}, animated = {}, fresh = {}, trails = {}, trailSeen = 0, pending = 0,
        meshDots = nil, meshSquares = nil, meshLines = nil, meshLOD = nil, dirty = true,
        lastBuild = 0, lastInsert = 0, built = 0, lastLODBuild = -100,
        firstMeshAt = nil, firstLODAt = nil,
        lodCells = {}, lodOrder = {}, lodDirty = false, lodPending = 0,
        hx = 0, hy = 0, hz = 0, corruption = {}, repair = false, retryAt = 0,
        patchKeys = {}
    }
    chunks[id] = chunk
    chunkList[#chunkList + 1] = chunk
    chunkRevision = chunkRevision + 1
    return chunk
end
local function chunkD2(ch, ox, oy, oz)
    local dx, dy, dz = ch.cx - ox, ch.cy - oy, ch.cz - oz
    return dx * dx + dy * dy + dz * dz
end
-- Eviction is detached from the active world immediately but cleans its point
-- hashes and GPU mesh handles over several frames. Never clear 10k+ points
-- inside one insertion call.
-- Hold only a few recently visible GPU batches briefly after logical eviction.
-- Point records are still reclaimed immediately; the faded mesh handles are
-- destroyed incrementally once their visual lifetime expires.
local fadingChunks = {}
local function queueChunkEviction(chunk, origin, forward)
    if chunk.removed then return end
    chunk.removed = true
    for _, range in ipairs(chunk.meshRanges or {}) do range.dead = true end
    chunk.meshRanges = nil
    chunkRevision = chunkRevision + 1
    chunks[chunk.id] = nil
    total = max(0, total - #chunk.points)
    -- Erased-point lookup cleanup is part of the ordinary paced eviction
    -- loop below; never traverse an entire chunk synchronously here.
    for _, id in ipairs(chunk.patchKeys) do patchCells[id] = nil end
    chunk.patchKeys = {}
    -- All these reference copies are no longer needed for an evicted chunk;
    -- release them immediately, then detach the main point table in bounded
    -- steps so collection can proceed before the last GPU mesh is destroyed.
    chunk.animated, chunk.fresh, chunk.corruption, chunk.trails = nil, nil, nil, nil
    chunk.lodCells, chunk.lodOrder = nil, nil
    if origin and forward and #fadingChunks < 5 then
        local d2 = chunk.center:DistToSqr(origin)
        local range = BW.Settings.range:GetFloat()
        if d2 < (range * 0.85)^2 and
            (chunk.center - origin):Dot(forward) > -sqrt(d2) * 0.12 and
            (validBatch(chunk.meshDots) or validBatch(chunk.meshLOD)) then
            local fading = {
                id = chunk.id, center = chunk.center, start = RealTime(),
                duration = min(BW.Settings.chunk_fade:GetFloat(), 0.85),
                field = 1, mesh = 1,
                meshDots = chunk.meshDots, meshSquares = chunk.meshSquares,
                meshLines = chunk.meshLines, meshLOD = chunk.meshLOD
            }
            fadingChunks[#fadingChunks + 1] = fading
            -- The main cleanup queue is now free to release this chunk's
            -- point table without waiting for its visual fade-out.
            chunk.meshDots, chunk.meshSquares, chunk.meshLines, chunk.meshLOD = nil, nil, nil, nil
        end
    end
    evictionQueue[#evictionQueue + 1] = {chunk = chunk, point = 1, pointCount = #chunk.points, field = 1, mesh = 1}
end
local meshFields = {'meshDots', 'meshSquares', 'meshLines', 'meshLOD'}
-- Bounded streaming cache. The point cap protects memory, but reaching it
-- must NOT permanently disable scene discovery. Reclaim a reserve when the
-- player enters a new area and remove distant chunks over multiple frames.
-- Reclaim is measured in evicted points, rather than current total, since
-- scanning may immediately refill any freed capacity.
local function maintainEvictions(origin, direction, deadline)
    local cap = BW.Settings.cache:GetInt()
    local now = RealTime()
    local travel = BW.Settings.cache_travel:GetFloat()
    local reserve = floor(cap * BW.Settings.cache_reclaim:GetFloat())
    if not cacheTravelAnchor and total >= cap * 0.90 then
        cacheTravelAnchor = Vector(origin.x, origin.y, origin.z)
    end
    local travelled = cacheTravelAnchor and cacheTravelAnchor:DistToSqr(origin) >= travel * travel
    if travelled and total >= cap * 0.94 and reclaimRemaining <= 0 and now - lastReclaimAt >= 1.0 then
        reclaimRemaining = reserve
        cacheTravelAnchor = Vector(origin.x, origin.y, origin.z)
        lastReclaimAt, refillTopups, travelledForReclaim = now, 0, true
        -- Wake up scanning as soon as a new area can accept points.
        boostUntil = now + 2.0
        scanYield = max(scanYield, 0.35)
    elseif travelledForReclaim and reclaimRemaining <= 0 and total >= cap * 0.99 and
        refillTopups < 2 and scanYield > 0.13 and now - lastReclaimAt > 4.0 then
        -- Allow a couple of bounded continuation passes after entering a new
        -- region. This prevents the camera from going dark simply because
        -- the player stopped moving while the region was still filling.
        reclaimRemaining = floor(reserve * 0.38)
        lastReclaimAt = now
        refillTopups = refillTopups + 1
        boostUntil = now + 1.0
    end
    -- Honor a manually reduced cache limit as well, even while stationary.
    if total > cap then
        reclaimRemaining = max(reclaimRemaining, total - cap + min(reserve, 2000))
    end
    if reclaimRemaining > 0 and now - lastTrim >= 0.055 and #chunkList > 1 then
        -- Select old, distant geometry, not the player's current surroundings.
        -- This deliberately ignores world occlusion: BLACKWALL must remain
        -- capable of showing data through intervening walls.
        lastTrim = now
        local ox, oy, oz = origin.x, origin.y, origin.z
        local fx, fy, fz = direction.x, direction.y, direction.z
        local victimIndex, highestScore = nil, -huge
        local safetyRadius2 = (BW.Settings.near:GetFloat() * 0.80) ^ 2
        for i = 1, #chunkList do
            local ch = chunkList[i]
            local dx, dy, dz = ch.cx - ox, ch.cy - oy, ch.cz - oz
            local d2 = dx * dx + dy * dy + dz * dz
            if d2 > safetyRadius2 then
                local behind = dx * fx + dy * fy + dz * fz < 0
                local score = d2 * (behind and 1.16 or 1)
                if score > highestScore then
                    highestScore, victimIndex = score, i
                end
            end
        end
        -- On tiny maps a strict radius can protect every chunk. As a last
        -- resort, release the farthest region, preserving a small near core.
        if not victimIndex then
            for i = 1, #chunkList do
                local d2 = chunkD2(chunkList[i], ox, oy, oz)
                if d2 > (chunkSize * 2.0)^2 and d2 > highestScore then
                    victimIndex, highestScore = i, d2
                end
            end
        end
        if victimIndex then
            local victim = table.remove(chunkList, victimIndex)
            local freed = #victim.points
            queueChunkEviction(victim, origin, direction)
            reclaimRemaining = max(0, reclaimRemaining - freed)
            lastEvictOrigin = Vector(origin.x, origin.y, origin.z)
            lastEvictDirection = Vector(direction.x, direction.y, direction.z)
            lastEvictTime = now
            evictedChunks = evictedChunks + 1
        else
            reclaimRemaining = 0
        end
    end
    -- Cleanup is incremental too. Avoid large GC and point-hash spikes.
    local processed = 0
    local erasedC, bucketC, pxC, pyC, pzC = C.erased, C.bucket, C.px, C.py, C.pz
    while evictionHead <= #evictionQueue and processed < 320 and SysTime() < deadline do
        local item = evictionQueue[evictionHead]
        local ch = item.chunk
        if item.point <= item.pointCount then
            local pt = ch.points[item.point]
            if erasedC[pt] then
                erasedPointCount = max(0, erasedPointCount - 1)
                local ekey = erasedCellKey(pxC[pt], pyC[pt], pzC[pt])
                local remaining = (erasedCells[ekey] or 0) - 1
                erasedCells[ekey] = remaining > 0 and remaining or nil
            end
            pointStore.Detach(pt, bucketC[pt])
            pointStore.Release(pt)
            ch.points[item.point] = nil
            item.point = item.point + 1
            processed = processed + 1
        else
            local field = meshFields[item.field]
            if field then
                local batch = ch[field]
                if batch then
                    if type(batch) ~= 'table' or batch.IsValid then batch = {batch}; ch[field] = batch end
                    local obj = batch[item.mesh]
                    if obj then destroy(obj); batch[item.mesh] = false end
                    item.mesh = item.mesh + 1
                    processed = processed + 1
                    if item.mesh > #batch then
                        ch[field] = nil
                        item.field = item.field + 1
                        item.mesh = 1
                    end
                else
                    item.field = item.field + 1
                end
            else
                ch.points, ch.fresh, ch.animated, ch.lodCells, ch.lodOrder = nil, nil, nil, nil, nil
                evictionQueue[evictionHead] = false
                evictionHead = evictionHead + 1
            end
        end
    end
    if evictionHead > #evictionQueue then evictionQueue, evictionHead = {}, 1 end
    local pending = 0
    for i = evictionHead, #evictionQueue do
        local e = evictionQueue[i]
        if e then pending = pending + max(0, e.pointCount - e.point + 1) end
    end
    Stats.evictionPending = pending
    Stats.reclaimRemaining = reclaimRemaining
    Stats.evictedChunks = evictedChunks
    Stats.cacheFree = max(0, cap - total)
end
local skyTextureCache = {}
function Geometry.Reset()
    for _, ch in ipairs(chunkList) do
        destroy(ch.meshDots); destroy(ch.meshSquares); destroy(ch.meshLines); destroy(ch.meshLOD)
    end
    for i = evictionHead, #evictionQueue do
        local e = evictionQueue[i]
        if e then
            local ch = e.chunk
            destroy(ch.meshDots); destroy(ch.meshSquares); destroy(ch.meshLines); destroy(ch.meshLOD)
        end
    end
    for _, ch in ipairs(fadingChunks) do
        destroy(ch.meshDots); destroy(ch.meshSquares); destroy(ch.meshLines); destroy(ch.meshLOD)
    end
    fadingChunks = {}
    pointStore.Reset()
    for i = #visible, 1, -1 do visible[i] = nil end
    chunks, chunkList, buckets, jobs, patchCells = {}, {}, {}, {}, {}
    noiseCorners, noiseCornerCount = {}, 0
    skyTextureCache = {}
    impactRebuildQueue, impactQueueHead = {}, 1
    erasedPointCount, erasedCells = 0, {}
    explosionJobs, explosionHead = {}, 1
    nextRestoreWindow, restoredThisWindow = 0, 0
    patchQueue, patchHead, patchTail = {}, 1, 0
    evictionQueue, evictionHead = {}, 1
    lastEvictOrigin, lastEvictDirection, lastEvictTime = nil, nil, -100
    cacheTravelAnchor, reclaimRemaining, evictedChunks = nil, 0, 0
    nearbyJobCount, stalePatchesSkipped = 0, 0
    lastReclaimAt, refillTopups, travelledForReclaim = -100, 0, false
    scanYield, lastScanOrigin, lastScanDirection, boostUntil = 0.40, nil, nil, 0
    total, lastTrim, jobCursor, cacheBlocked = 0, 0, 1, 0
    chunkRevision = chunkRevision + 1
    Stats.traces, Stats.sampleMs = 0, 0
    Stats.hits, Stats.added, Stats.patches = 0, 0, 0
    Stats.visibleChunks, Stats.rebuilds, Stats.buildMs = 0, 0, 0
    Stats.culledChunks, Stats.trailCandidates = 0, 0
    Stats.meshDrawCalls, Stats.mergedBatches = 0, 0
    Stats.meshPointWork = 0
end
function Geometry.Count() return total end
function Geometry.ChunkCount() return #chunkList end
function Geometry.CoverageCount() return #jobs end
function Geometry.JobProgress()
    local highest = 0
    for _, job in ipairs(jobs) do if job.count > highest then highest = job.count end end
    return highest
end

-- Assigned with the damage system below; used by the scanner.
local restoreScannedPoints

-- Scanner internals are block-scoped (Lua caps a chunk at 200 locals).
do

-- Values read by the per-point scan path. Refreshed once per Sample() call
-- instead of crossing into ConVar methods for every inserted point.
local cfgCache, cfgRange, cfgNearScan, cfgContrast, cfgFlat = 500000, 7200, 6200, 1, 1.8
local cfgFragments, cfgWhite, cfgEdgeSpacing, cfgSpacing = true, 0.52, 3.2, 15.5
local cfgNear, cfgJobStep, cfgBudget, cfgEdgeRefine = 1650, 120, 34000, 4
local cfgPalette, scanNow, scanPlayer = nil, 0, nil
local function refreshScanSettings()
    local S = BW.Settings
    cfgCache = S.cache:GetInt()
    cfgRange = S.range:GetFloat()
    cfgNearScan = S.near_scan:GetFloat()
    cfgContrast = S.density_contrast and S.density_contrast:GetFloat() or 1
    cfgFlat = S.flat_multiplier:GetFloat()
    cfgFragments = (not S.structural_fragments) or S.structural_fragments:GetBool()
    cfgWhite = S.white_highlights:GetFloat()
    cfgEdgeSpacing = S.edge_spacing:GetFloat()
    cfgSpacing = S.spacing:GetFloat()
    cfgNear = S.near:GetFloat()
    cfgJobStep = S.job_step:GetFloat()
    cfgBudget = S.budget:GetInt()
    cfgEdgeRefine = S.edge_refine and S.edge_refine:GetInt() or 1
    cfgPalette = currentPalette()
    scanNow = RealTime()
    scanPlayer = LocalPlayer()
end

local stringLower, stringFind = string.lower, string.find
local function valid(hit)
    if not hit or not hit.Hit or hit.HitSky or hit.StartSolid then return false end
    local texture = hit.HitTexture
    if texture then
        local sky = skyTextureCache[texture]
        if sky == nil then
            local lower = stringLower(texture)
            sky = (stringFind(lower, "skybox", 1, true) or stringFind(lower, "toolssky", 1, true)) and true or false
            skyTextureCache[texture] = sky
        end
        if sky then return false end
    end
    if hit.HitWorld then return true end
    local ent = hit.Entity
    return IsValid(ent) and ent:GetMoveType() == MOVETYPE_NONE
end
local function trace(ox, oy, oz, dx, dy, dz, distance)
    traceData.start = setv(traceStart, ox, oy, oz)
    traceData.endpos = setv(traceEnd, ox + dx * distance, oy + dy * distance, oz + dz * distance)
    traceData.filter = scanPlayer
    Stats.traces = Stats.traces + 1
    return util.TraceLine(traceData)
end
local function isEdge(a, b, ox, oy, oz)
    if not valid(a) then return false end
    if not valid(b) then return true end
    local an, bn = a.HitNormal, b.HitNormal
    if an.x * bn.x + an.y * bn.y + an.z * bn.z < 0.89 then return true end
    local ap, bp = a.HitPos, b.HitPos
    local ax, ay, az = ap.x, ap.y, ap.z
    local dx, dy, dz = ax - ox, ay - oy, az - oz
    local depth = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = ax - bp.x, ay - bp.y, az - bp.z
    return dx * dx + dy * dy + dz * dz > (11 + depth * 0.018) ^ 2
end
-- Fast rejection that is a strict subset of eligiblePosition's rules: an
-- existing point closer than its OWN insertion radius always rejects a
-- non-edge candidate (minimum = max(new, old) >= old), and 0.44x its radius
-- rejects an edge candidate next to a non-edge point. Saturated surfaces skip
-- all noise/colour work below. Results are identical to the full check.
local function occupied(x, y, z, edge, micro)
    local cell = micro and 6 or bucketSize
    local bx, by, bz = floor(x / cell), floor(y / cell), floor(z / cell)
    local spacingC, edgeC, pxC, pyC, pzC, nxtC = C.spacing, C.edge, C.px, C.py, C.pz, C.nxt
    for dx = -1, 1 do
        for dy = -1, 1 do
            for dz = -1, 1 do
                local previous = buckets[pointBucketKey(bx + dx, by + dy, bz + dz, micro)]
                while previous do
                    local limit = spacingC[previous]
                    if edge then limit = (not edgeC[previous]) and limit * 0.44 or nil end
                    if limit then
                        local ex, ey, ez = x - pxC[previous], y - pyC[previous], z - pzC[previous]
                        if ex * ex + ey * ey + ez * ez < limit * limit then return true end
                    end
                    previous = nxtC[previous]
                end
            end
        end
    end
    return false
end
local function eligiblePosition(x, y, z, edge, spacing, micro)
    -- Fine detail used to share 64-unit buckets with structural anchors.
    -- On a populated wall this made every candidate scan hundreds of pixels.
    local cell = micro and 6 or bucketSize
    local bx, by, bz = floor(x / cell), floor(y / cell), floor(z / cell)
    local spacingC, edgeC, pxC, pyC, pzC, nxtC = C.spacing, C.edge, C.px, C.py, C.pz, C.nxt
    for dx = -1, 1 do
        for dy = -1, 1 do
            for dz = -1, 1 do
                local previous = buckets[pointBucketKey(bx + dx, by + dy, bz + dz, micro)]
                while previous do
                    -- Each saved point needs its insertion radius for symmetric
                    -- spacing checks.
                    local previousSpacing = spacingC[previous] or spacing
                    local minimum = edge and edgeC[previous] and min(spacing, previousSpacing) or max(spacing, previousSpacing) * (edge and 0.44 or 1)
                    local ex, ey, ez = x - pxC[previous], y - pyC[previous], z - pzC[previous]
                    if ex * ex + ey * ey + ez * ez < minimum * minimum then return nil end
                    previous = nxtC[previous]
                end
            end
        end
    end
    return pointBucketKey(bx, by, bz, micro)
end
local function surfaceAxes(nx, ny, nz)
    -- Most Source BSP planes are axial; return stable axes for those.
    if abs(nz) > 0.999 then return 1, 0, 0, 0, 1, 0 end
    if abs(nx) > 0.999 then
        if nx > 0 then return 0, 0, 1, 0, -1, 0 end
        return 0, 0, 1, 0, 1, 0
    end
    if abs(ny) > 0.999 then
        if ny > 0 then return 0, 0, 1, 1, 0, 0 end
        return 0, 0, 1, -1, 0, 0
    end
    -- tangent = UP - normal * UP:Dot(normal)
    local tx, ty, tz = -nx * nz, -ny * nz, 1 - nz * nz
    if tx * tx + ty * ty + tz * tz < 0.02 then tx, ty, tz = 0, 0, 1 end
    tx, ty, tz = norm3(tx, ty, tz)
    local bx, by, bz = ny * tz - nz * ty, nz * tx - nx * tz, nx * ty - ny * tx
    if bx * bx + by * by + bz * bz < 0.02 then bx, by, bz = 1, 0, 0 end
    bx, by, bz = norm3(bx, by, bz)
    return tx, ty, tz, bx, by, bz
end
local function trackLOD(ch, p, x, y, z)
    local id = lodKey(x, y, z)
    local group = ch.lodCells[id]
    if not group then
        group = {sx = 0, sy = 0, sz = 0, count = 0, brightness = 0, opacity = 0, edge = 0, structural = 0, fringe = 0}
        ch.lodCells[id] = group
        ch.lodOrder[#ch.lodOrder + 1] = group
    end
    group.sx, group.sy, group.sz = group.sx + x, group.sy + y, group.sz + z
    group.count = group.count + 1
    group.brightness = group.brightness + C.seed[p]
    group.opacity = group.opacity + C.color[p].a
    if C.edge[p] then group.edge = group.edge + 1 end
    if C.structural[p] then group.structural = group.structural + 1 end
    if C.fringe[p] then group.fringe = (group.fringe or 0) + 1 end
    ch.lodDirty = true
    ch.lodPending = ch.lodPending + 1
end

-- Returns: inserted, id, axis(3), bitangent(3), denseRegion, instability, profile
local function insertSurfacePoint(x, y, z, nx, ny, nz, edge, ox, oy, oz, micro, inheritedProfile, inheritedInstability)
    if total >= cfgCache then
        cacheBlocked = cacheBlocked + 1
        return false
    end
    local ddx, ddy, ddz = x - ox, y - oy, z - oz
    local distance2 = ddx * ddx + ddy * ddy + ddz * ddz
    local range = cfgRange
    if distance2 > range * range then return false end
    if occupied(x, y, z, edge, micro) then return false end
    local near = cfgNearScan
    local distance = sqrt(distance2)
    local floorSurface = nz > 0.84
    local ceiling = nz < -0.84
    local seed = hash(x * 0.073 + y * 0.123 + z * 0.191)
    local featureSeed = hash(seed * 92.87 + z * 0.017)
    local profile = inheritedProfile or regionProfile(x, y, z, nx, ny, nz)
    -- Surface patches inherit their root instability; avoid twelve extra noise
    -- lookups for each tiny point during dense microgeometry generation.
    local instability = inheritedInstability or corruptionProfile(x, y, z, nx, ny, nz)
    local stability = 1 - instability
    local contrast = cfgContrast
    -- Micro-detail inherits its validated patch's smooth noise sample; don't
    -- redo eight sine/hash evaluations for every 2-3-unit pixel.
    local contrastProfile = inheritedProfile and profile or Clamp(0.5 + (profile - 0.5) * (1 + contrast * 1.6), 0, 1)
    local denseRegion = edge or instability > 0.78 or contrastProfile > (floorSurface and 0.76 or (stability > 0.52 and 0.56 or 0.63))
    local flatMultiplier = floorSurface and cfgFlat or 1.08
    local distanceMultiplier = 1 + Clamp((distance - near * 0.55) / max(range - near, 1), 0, 1) * 0.58
    local clusterMultiplier = edge and 0.48 or max(0.43, (floorSurface and (1.78 - contrastProfile * 1.43) or (1.48 - contrastProfile * 1.04 - stability * 0.22)))
    if micro then
        -- An existing patch contributes detail only if this area has density
        -- budget. Preserve sharp corners even where the surrounding plane is erased.
        local acceptance = edge and (0.77 + contrastProfile * 0.23) or ((floorSurface or ceiling) and (0.11 + contrastProfile * 0.80) or (0.27 + contrastProfile * 0.68 + stability * 0.12))
        if hash(seed * 113.7 + x * 0.007 + z * 0.011) > acceptance then return false end
    elseif not edge and stability > 0.30 and contrastProfile < 0.26 and featureSeed < (0.86 - contrastProfile * 1.08) then
        return false
    end

    local pal = cfgPalette
    local fragments = cfgFragments
    local kind, col = 0, pal.world_dark
    if micro then
        if edge then
            if featureSeed > 0.86 then
                kind, col = 4, instability > 0.66 and pal.world_glow or pal.world_cyan
            elseif featureSeed > 0.48 then
                kind, col = 1, pal.world_glow
            else
                kind, col = 0, pal.world_dark
            end
        elseif floorSurface or ceiling then
            if featureSeed > 0.84 then
                kind, col = 2, pal.world_dark
            elseif featureSeed > 0.38 then
                kind, col = 1, pal.world_dark
            else
                kind, col = 0, pal.world_abyss
            end
        else
            if instability > 0.66 and featureSeed > 0.80 then
                kind, col = 2, pal.world_cyan
            elseif featureSeed > 0.46 then
                kind, col = 1, stability > 0.62 and pal.world_dark or pal.world_cyan
            else
                kind, col = 0, pal.world_abyss
            end
        end
    elseif edge then
        if featureSeed > (instability > 0.68 and 0.990 or 0.995) then
            kind, col = 5, pal.entity_bright
        elseif fragments and featureSeed > (instability > 0.68 and 0.956 or 0.972) and profile > 0.28 then
            kind, col = 8, instability > 0.72 and pal.world_glow or pal.world_cyan
        elseif featureSeed > (instability > 0.60 and 0.62 or 0.72) then
            kind, col = 4, (featureSeed > 0.84 and pal.world_glow or pal.world_cyan)
        elseif featureSeed > 0.28 then
            kind, col = 1, (stability > 0.54 and pal.world_glow or pal.world_cyan)
        elseif featureSeed > 0.16 then
            kind, col = 7, (instability > 0.65 and pal.world_glow or pal.world_cyan)
        else
            kind, col = 0, pal.world_dark
        end
    elseif floorSurface then
        if fragments and instability > 0.78 and contrastProfile > 0.80 and featureSeed > 0.991 then
            kind, col = 8, pal.world_dark
        elseif denseRegion and featureSeed > 0.82 then
            kind, col = 7, (featureSeed > 0.92 and pal.world_cyan or pal.world_dark)
        elseif featureSeed > 0.94 then
            kind, col = 6, pal.world_dark
        elseif denseRegion and featureSeed > 0.42 then
            kind, col = 2, pal.world_dark
        elseif featureSeed > 0.46 then
            kind, col = 1, pal.world_abyss
        else
            kind, col = 0, pal.world_abyss
        end
    elseif ceiling then
        if denseRegion and instability > 0.64 and featureSeed > 0.68 then
            kind, col = 7, (featureSeed > 0.88 and pal.world_glow or pal.world_dark)
        elseif featureSeed > 0.91 and instability > 0.58 then
            kind, col = 3, pal.world_dark
        else
            kind, col = featureSeed > 0.50 and 1 or 0, featureSeed > 0.84 and pal.world_dark or pal.world_abyss
        end
    else
        if fragments and instability > 0.72 and denseRegion and featureSeed > 0.976 then
            kind, col = 8, pal.world_cyan
        elseif instability > 0.67 and featureSeed > 0.70 then
            kind, col = 3, (featureSeed > 0.88 and pal.world_glow or pal.world_dark)
        elseif denseRegion and featureSeed > 0.58 then
            kind, col = 7, (stability > 0.60 and pal.world_dark or pal.world_glow)
        elseif stability > 0.60 and featureSeed > 0.34 then
            kind, col = 1, pal.world_dark
        elseif featureSeed > 0.54 then
            kind, col = 1, pal.world_abyss
        else
            kind, col = 0, pal.world_abyss
        end
    end

    local structural = edge or ((not floorSurface) and (not ceiling) and contrastProfile > 0.66 and stability > 0.28 and featureSeed > 0.28)
    -- Only dense, spatially coherent particle clusters get near-white points.
    -- Structural edges are NOT independently a reason to whiten geometry; all
    -- line kinds and surface strip/square fragments are excluded from highlights.
    local whiteAmount = cfgWhite
    local clusterThreshold = floorSurface and 0.91 or (ceiling and 0.90 or 0.84)
    local hot = whiteAmount > 0 and contrastProfile > clusterThreshold and
        (kind == 0 or kind == 1 or kind == 2 or kind == 6) and
        featureSeed > (1 - (micro and 0.20 or 0.105) * whiteAmount)
    if hot then col = pal.world_hot end
    local size = edge and (1.68 + seed * 2.42) or (floorSurface and (0.82 + seed * 1.34) or (1.00 + seed * 1.88))
    if structural and not floorSurface then size = size * 1.06 end
    if micro then size = size * 0.48 end
    if kind == 6 then size = (micro and 3.0 or 5.2) + seed * (micro and 2.2 or 6.2) end
    if kind == 7 then size = (edge and 1.12 or (floorSurface and 0.82 or 0.96)) + seed * (edge and 0.90 or (floorSurface and 0.60 or 0.72)) end
    if kind == 8 then size = 10.0 + seed * 12.0 end

    local spacing = edge and cfgEdgeSpacing * (1 + (distance / range) * 0.34) or cfgSpacing * flatMultiplier * distanceMultiplier * clusterMultiplier
    if not edge and floorSurface then spacing = spacing * 1.15 end
    if not edge and not floorSurface and stability > 0.58 then spacing = spacing * 0.92 end
    if instability > 0.78 and not floorSurface then spacing = spacing * 0.94 end
    if micro then
        -- Microtexture and structural anchors are separate density layers.
        spacing = min(3.3, max(2.1, spacing * 0.30))
    else
        if kind == 7 then spacing = spacing * (floorSurface and 1.08 or 1.26) end
        if kind == 6 then spacing = spacing * 1.10 end
        if kind == 8 then spacing = spacing * 2.2 end
    end

    if not micro and not edge and floorSurface then
        -- The ground must break into islands: don't create the old continuous
        -- glowing horizontal horizon/seam wherever a flat floor is detected.
        local keep = 0.08 + contrastProfile * 0.58 + instability * 0.10
        if hash(seed * 43.2 + x * 0.01) > keep then return false end
    elseif not micro and not edge and not ceiling then
        local wallKeep = 0.20 + contrastProfile * 0.70 + stability * 0.08
        if hash(seed * 71.9 + z * 0.02) > wallKeep then return false end
    end

    local bucketKey = eligiblePosition(x, y, z, edge, spacing, micro)
    if not bucketKey then return false end
    local fx, fy, fz = false, false, false
    -- Planar shards do not use a billboard vector. Kind 6 only needs one for
    -- its optional non-micro edge beads; its main quads use the surface normal.
    if kind ~= 7 and kind ~= 8 and (kind ~= 6 or (edge and not micro and seed > 0.28)) then
        local a = seed * pi * 2
        if floorSurface then
            fx, fy, fz = norm3(cos(a), sin(a), 0.22)
        else
            fx, fy, fz = norm3(nx + cos(a) * 0.34, ny + sin(a) * 0.34, nz + 0.30)
            fx, fy, fz = norm3(fx, fy, fz)
        end
    end
    local ax, ay, az, bx, by, bz = surfaceAxes(nx, ny, nz)
    if ax * ax + ay * ay + az * az < 0.02 then ax, ay, az = 1, 0, 0 end
    local localStrength = edge and (0.66 + contrastProfile * 0.46) or (0.18 + contrastProfile * 0.82)
    if floorSurface then
        localStrength = localStrength * (0.26 + contrastProfile * 0.46)
    end
    if structural and not floorSurface then localStrength = localStrength * 1.04 end
    if instability > 0.78 and not edge then localStrength = localStrength * 0.93 end
    if hot then localStrength = min(0.68, localStrength * 0.83) end
    -- Bright fragments are rare; broad planes remain dark even when occupied.
    if kind == 8 then localStrength = min(0.66, localStrength * 0.64) end
    local pointColor = pointColorFor(col, localStrength)
    -- Only store attributes used by this particle type. Micro-particles never
    -- need square-strip metadata or world-line attributes.
    local p = pointStore.Create()
    local c = C
    local px, py, pz = x + nx * 0.7, y + ny * 0.7, z + nz * 0.7
    c.px[p], c.py[p], c.pz[p] = px, py, pz
    c.nx[p], c.ny[p], c.nz[p] = nx, ny, nz
    c.fx[p], c.fy[p], c.fz[p] = fx, fy, fz
    c.bucket[p] = bucketKey
    c.spacing[p] = spacing
    c.edge[p] = edge and true or false
    c.kind[p] = kind
    c.color[p] = pointColor
    c.seed[p] = seed
    c.size[p] = size
    c.born[p] = scanNow
    c.micro[p] = micro and true or false
    c.structural[p] = structural and true or false
    if kind == 6 or kind == 7 or kind == 8 or
        (micro and kind ~= 1 and kind ~= 2 and kind ~= 4) or
        (edge and not micro and seed > 0.28) then
        c.ax[p], c.ay[p], c.az[p] = ax, ay, az
    end
    if kind == 7 then
        local stripSeed = hash(seed * 119.7 + x * 0.01 + y * 0.013)
        c.stripAxis[p] = stripSeed > 0.5 and 1 or 2
        c.stripLength[p] = (floorSurface and 2 or 3) + floor(stripSeed * (floorSurface and 3 or 5))
        c.dense[p] = denseRegion and true or false
    end
    local lineAnim, warp = false, false
    if kind == 3 or kind == 4 or kind == 5 then
        c.lineAllowed[p] = ((not floorSurface) and (not ceiling) and abs(nz) < 0.78 and (edge or instability > 0.58 or contrastProfile > 0.67)) and true or false
        c.lineWeight[p] = edge and (1.08 + instability * 0.18) or (0.68 + instability * 0.55)
        c.lineBroken[p] = (structural or instability > 0.72) and true or false
        if not micro and (edge or instability > 0.68) and featureSeed > 0.86 then lineAnim = true; c.lineAnim[p] = true end
    end
    if (kind == 1 or kind == 2 or kind == 6) and featureSeed > (micro and 0.975 or 0.94)
        or (kind == 3 or kind == 4) and featureSeed > 0.978 then
        warp = true
        c.warp[p] = true
    end
    if kind == 1 or kind == 2 or kind == 6 or warp or lineAnim then
        c.sway[p] = 0.35 + hash(seed * 37.71 + 4) * 1.10
    end
    pointStore.Attach(p, bucketKey)
    local ch = chunkFor(x, y, z)
    c.chunk[p] = ch
    local points = ch.points
    points[#points + 1] = p
    ch.pending = ch.pending + 1
    ch.dirty = true
    ch.lastInsert = scanNow
    if kind == 1 or kind == 2 or kind == 6 or warp or lineAnim then
        ch.animated[#ch.animated + 1] = p
    end
    ch.fresh[#ch.fresh + 1] = p
    ch.hx, ch.hy, ch.hz = ch.hx + px, ch.hy + py, ch.hz + pz
    trackLOD(ch, p, px, py, pz)
    if not micro and (structural or (not floorSurface and instability > 0.68)) and
        hash(seed * 27.43 + z * 0.015) > 0.48 then
        -- Small reservoir, uniformly refreshed as the chunk grows. This is
        -- only a reference to an existing point, not another particle.
        ch.trailSeen = ch.trailSeen + 1
        local slot
        if #ch.trails < 30 then
            slot = #ch.trails + 1
        else
            local probe = 1 + floor(hash(seed * 81.17 + ch.trailSeen * 1.09) * ch.trailSeen)
            if probe <= 30 then slot = probe end
        end
        if slot then ch.trails[slot] = p end
    end
    if #ch.corruption < 22 and (structural or kind == 8 or instability > 0.70) and
        hash(seed * 67.1 + px * 0.019) > 0.68 then
        ch.corruption[#ch.corruption + 1] = p
    end
    total = total + 1
    Stats.added = (Stats.added or 0) + 1
    return true, p, ax, ay, az, bx, by, bz, denseRegion, instability, contrastProfile
end
-- Expand a hit into a local, surface-verified fragment patch. A few very
-- short normal traces validate each quadrant before we generate its pixels;
-- this costs far fewer world traces than firing a long-range ray per pixel.
-- A 3D patch hash prevents rescanning the same part of a wall repeatedly.
local surfaceCheck = {mask = MASK_SOLID_BRUSHONLY or MASK_SOLID}
local function patchKey(x, y, z, nx, ny, nz)
    local ax, ay, az = abs(nx), abs(ny), abs(nz)
    local side
    if ax > ay and ax > az then side = nx >= 0 and 1 or 2
    elseif ay > az then side = ny >= 0 and 3 or 4
    else side = nz >= 0 and 5 or 6 end
    local cell = cellKey(floor(x / 30), floor(y / 30), floor(z / 30))
    if type(cell) == "string" then return cell .. ":" .. side end
    return cell * 8 + side
end
local function surfaceAt(x, y, z, nx, ny, nz)
    surfaceCheck.start = setv(probeStart, x + nx * 9, y + ny * 9, z + nz * 9)
    surfaceCheck.endpos = setv(probeEnd, x - nx * 9, y - ny * 9, z - nz * 9)
    surfaceCheck.filter = scanPlayer
    local result = util.TraceLine(surfaceCheck)
    Stats.traces = Stats.traces + 1
    if not valid(result) then return false end
    local hn, hp = result.HitNormal, result.HitPos
    if hn.x * nx + hn.y * ny + hn.z * nz <= 0.967 then return false end
    local dx, dy, dz = hp.x - x, hp.y - y, hp.z - z
    return dx * dx + dy * dy + dz * dz < 4 * 4
end
local function addPoint(hit, edge, ox, oy, oz, tx, ty, tz)
    if not valid(hit) then return false end
    local hp, hn = hit.HitPos, hit.HitNormal
    local x, y, z, nx, ny, nz = hp.x, hp.y, hp.z, hn.x, hn.y, hn.z
    if erasedPointCount > 0 and restoreScannedPoints(x, y, z, nx, ny, nz) > 0 then return true end
    local inserted, root, ax, ay, az, bx, by, bz, denseRegion, instability, profile =
        insertSurfacePoint(x, y, z, nx, ny, nz, edge, ox, oy, oz, false)
    if not inserted then return false end
    local id = patchKey(x, y, z, nx, ny, nz)
    if not patchCells[id] and patchTail - patchHead < 1800 then
        patchCells[id] = true
        local rootChunk = chunks[cellKey(floor(x / chunkSize), floor(y / chunkSize), floor(z / chunkSize))]
        if rootChunk then rootChunk.patchKeys[#rootChunk.patchKeys + 1] = id end
        local hasTangent = edge and tx and (tx * tx + ty * ty + tz * tz) > 0.09
        if hasTangent then
            local d = tx * nx + ty * ny + tz * nz
            local cx, cy, cz = tx - nx * d, ty - ny * d, tz - nz * d
            if cx * cx + cy * cy + cz * cz > 0.09 then
                ax, ay, az = norm3(cx, cy, cz)
                bx, by, bz = norm3(ny * az - nz * ay, nz * ax - nx * az, nx * ay - ny * ax)
            end
        end
        patchTail = patchTail + 1
        patchQueue[patchTail] = {
            id = id, x = x, y = y, z = z, nx = nx, ny = ny, nz = nz,
            ox = ox, oy = oy, oz = oz,
            ax = ax, ay = ay, az = az, bx = bx, by = by, bz = bz,
            edge = edge, dense = denseRegion,
            radius = edge and 15.5 or (denseRegion and 12.0 or 7.5),
            steps = edge and 4 or (denseRegion and 3 or 2),
            lengthAxis = (edge and tx) and 1.65 or 1,
            crossAxis = (edge and tx) and 0.60 or 1,
            seed = C.seed[root], profile = profile, instability = instability, quadrant = 1, sample = 1, supported = nil
        }
        Stats.patches = (Stats.patches or 0) + 1
    end
    return true
end
local quadrantSigns = {{-1,-1},{-1,1},{1,-1},{1,1}}
-- Per-call guards against a slow engine call / GC pause between clock checks.
-- The time deadline is the real budget; these are only safety rails.
local PATCH_ATTEMPT_LIMIT, PATCH_PROBE_LIMIT, ADDED_PER_FRAME_LIMIT = 520, 48, 2200
local function processPatches(deadline, viewOrigin)
    local attempts, probes = 0, 0
    local cap = cfgCache
    local vx, vy, vz = viewOrigin.x, viewOrigin.y, viewOrigin.z
    local pressureLimit2, normalLimit2 = min(cfgNear * 1.45, 2500) ^ 2, (cfgRange * 0.86) ^ 2
    local pressureTotal = cap * 0.86
    while patchHead <= patchTail do
        if attempts >= PATCH_ATTEMPT_LIMIT or probes >= PATCH_PROBE_LIMIT or
            (Stats.added or 0) >= ADDED_PER_FRAME_LIMIT or total >= cap or SysTime() >= deadline then break end
        local task = patchQueue[patchHead]
        local tdx, tdy, tdz = task.x - vx, task.y - vy, task.z - vz
        if not patchCells[task.id] then
            patchQueue[patchHead] = nil
            patchHead = patchHead + 1
        elseif tdx * tdx + tdy * tdy + tdz * tdz > (total > pressureTotal and pressureLimit2 or normalLimit2) then
            -- Under memory pressure, prioritize near-surface detail. When
            -- the camera travels, old distant patches must not immediately
            -- consume every freed slot before the new surroundings can fill.
            -- Clear the reservation so revisiting permits rediscovery.
            patchCells[task.id] = nil
            patchQueue[patchHead] = nil
            patchHead = patchHead + 1
            stalePatchesSkipped = stalePatchesSkipped + 1
        elseif task.quadrant > 4 then
            patchQueue[patchHead] = nil
            patchHead = patchHead + 1
        else
            local signs = quadrantSigns[task.quadrant]
            local sx, sy = signs[1], signs[2]
            local ax, ay, az, bx, by, bz = task.ax, task.ay, task.az, task.bx, task.by, task.bz
            local radius, la, ca = task.radius, task.lengthAxis, task.crossAxis
            if task.supported == nil then
                probes = probes + 1
                local s1 = sx * radius * la * 0.73
                local s2 = sy * radius * ca * 0.73
                task.supported = surfaceAt(task.x + ax * s1 + bx * s2, task.y + ay * s1 + by * s2,
                    task.z + az * s1 + bz * s2, task.nx, task.ny, task.nz)
            end
            if task.supported then
                local steps = task.steps
                local count = steps * steps
                while task.sample <= count and attempts < PATCH_ATTEMPT_LIMIT and
                    (Stats.added or 0) < ADDED_PER_FRAME_LIMIT and SysTime() < deadline do
                    local n = task.sample - 1
                    local ix = floor(n / steps) + 1
                    local iy = n % steps + 1
                    local fx = (ix - 0.15) / (steps + 0.5)
                    local fy = (iy - 0.15) / (steps + 0.5)
                    local jitter = hash(task.seed * 19.17 + ix * 7.11 + iy * 3.19 + sx * 13 + sy * 29)
                    local s1 = sx * radius * fx * la
                    local s2 = sy * radius * fy * ca
                    local j = (jitter - 0.5) * 0.65
                    local ox_ = ax * s1 + bx * s2 + ax * j
                    local oy_ = ay * s1 + by * s2 + ay * j
                    local oz_ = az * s1 + bz * s2 + az * j
                    attempts = attempts + 1
                    insertSurfacePoint(task.x + ox_, task.y + oy_, task.z + oz_, task.nx, task.ny, task.nz,
                        task.edge, task.ox, task.oy, task.oz, true, task.profile, task.instability)
                    task.sample = task.sample + 1
                end
                if task.sample <= count then break end
            end
            task.quadrant = task.quadrant + 1
            task.sample = 1
            task.supported = nil
        end
    end
    if patchHead > patchTail then
        patchQueue, patchHead, patchTail = {}, 1, 0
    end
    Stats.pendingPatches = patchTail - patchHead + 1
    Stats.patchAttempts, Stats.patchProbes = attempts, probes
end

local MAX_JOBS = 620
local function createJob(anchor, forward)
    local job = {
        anchor = Vector(anchor.x, anchor.y, anchor.z),
        x = anchor.x, y = anchor.y, z = anchor.z,
        forward = forward and Vector(forward.x, forward.y, forward.z) or Vector(1, 0, 0),
        count = 0, offset = (#jobs + 1) * 193 + floor(hash(anchor.x + anchor.y + anchor.z) * 1000),
        seen = RealTime(), relays = 0,
        windowAttempts = 0, windowAdds = 0, recentYield = 0.2, quietUntil = 0
    }
    jobs[#jobs + 1] = job
    if #jobs > MAX_JOBS then
        local oldest, oldestTime = 1, huge
        for i, j in ipairs(jobs) do
            if j.seen < oldestTime then oldest, oldestTime = i, j.seen end
        end
        table.remove(jobs, oldest)
    end
    return job
end
-- True when any job anchor lies within sqrt(min2) of (x, y, z).
local function jobNear(x, y, z, min2)
    for i = 1, #jobs do
        local job = jobs[i]
        local dx, dy, dz = job.x - x, job.y - y, job.z - z
        if dx * dx + dy * dy + dz * dz < min2 then return true end
    end
    return false
end
-- Initial background anchors around the spawn point. Every direction has a
-- partner mirrored through the vertical axis, so no side of any view starts
-- with more relay coverage than the other.
local seedDirections = {
    {1,0,0}, {-1,0,0}, {0,1,0}, {0,-1,0}, {0.6,0.6,0}, {-0.6,-0.6,0}, {0.6,-0.6,0}, {-0.6,0.6,0},
    {0.85,0.28,0}, {-0.85,-0.28,0}, {0.28,-0.85,0}, {-0.28,0.85,0}, {0.3,0.1,0.95}, {-0.3,-0.1,0.95},
    {0.1,0.8,0.55}, {-0.1,-0.8,0.55}, {-0.2,0.3,-0.92}, {0.2,-0.3,-0.92}
}
local function ensureSeedJobs(origin, forward)
    if #jobs > 0 then return end
    createJob(origin, forward)
    for _, d in ipairs(seedDirections) do
        local dir = Vector(d[1], d[2], d[3])
        dir:Normalize()
        createJob(origin + dir * 96, dir)
    end
end
local forwardAhead, forwardOffsets = {0.9, 1.9, 3.0}, {0, 0.55, -0.55}
local function ensureForwardJobs(origin, forward, right)
    if #jobs >= MAX_JOBS then return end
    local step = max(cfgJobStep, 72)
    local min2 = (step * 0.78) ^ 2
    local ox, oy, oz = origin.x, origin.y, origin.z
    local fx, fy, fz = forward.x, forward.y, forward.z
    local rx, ry, rz = right.x, right.y, right.z
    local created = 0
    for a = 1, #forwardAhead do
        local distance = step * forwardAhead[a]
        for o = 1, #forwardOffsets do
            if #jobs >= MAX_JOBS or created >= 3 then return end
            local offset = step * forwardOffsets[o]
            local x = ox + fx * distance + rx * offset
            local y = oy + fy * distance + ry * offset
            local z = oz + fz * distance + rz * offset
            if not jobNear(x, y, z, min2) then
                local anchor = Vector(x, y, z)
                createJob(anchor, (anchor - origin):GetNormalized())
                created = created + 1
            end
        end
    end
end

local function selectFocusJob(origin, forward)
    ensureSeedJobs(origin, forward)
    local radius = cfgJobStep
    local maxDistance2 = radius * radius
    local best, bestDistance = nil, huge
    local budget = cfgBudget
    local ox, oy, oz = origin.x, origin.y, origin.z
    for i = 1, #jobs do
        local job = jobs[i]
        local dx, dy, dz = job.x - ox, job.y - oy, job.z - oz
        local dist2 = dx * dx + dy * dy + dz * dz
        if job.count < budget and dist2 < maxDistance2 and dist2 < bestDistance then
            best, bestDistance = job, dist2
        end
    end
    if not best then best = createJob(origin, forward) end
    best.seen = RealTime()
    best.forward = Vector(forward.x, forward.y, forward.z)
    return best
end
local frontal, lateral, outskirts, picked = {}, {}, {}, {}
local function sortJobs(a, b)
    if abs(a.pickScore - b.pickScore) > 0.05 then return a.pickScore > b.pickScore end
    return a.pickD2 < b.pickD2
end
local function chooseBackgroundJobs(focus, count, origin, forward)
    for i = #picked, 1, -1 do picked[i] = nil end
    if #jobs == 0 then return picked end
    for i = #frontal, 1, -1 do frontal[i] = nil end
    for i = #lateral, 1, -1 do lateral[i] = nil end
    for i = #outskirts, 1, -1 do outskirts[i] = nil end
    -- Existing jobs can persist after the camera has moved thousands of
    -- units away. Don't keep spending most of the ray budget there.
    local r = cfgRange * 0.92
    local nearR2 = r * r
    local closeR2 = (r * 0.55)^2
    local budget, now = cfgBudget, scanNow
    local ox, oy, oz = origin.x, origin.y, origin.z
    local fx, fy, fz = forward.x, forward.y, forward.z
    for _ = 1, #jobs do
        jobCursor = (jobCursor % #jobs) + 1
        local job = jobs[jobCursor]
        if job ~= focus and job.count < budget and now >= (job.quietUntil or 0) then
            local dx, dy, dz = job.x - ox, job.y - oy, job.z - oz
            local d2 = dx * dx + dy * dy + dz * dz
            if d2 < nearR2 then
                local score = 1
                if d2 >= 0.001 then
                    local len = sqrt(d2)
                    score = (dx * fx + dy * fy + dz * fz) / len
                end
                job.pickD2, job.pickScore = d2, score
                if d2 < closeR2 and score > 0.30 then
                    frontal[#frontal + 1] = job
                elseif d2 < closeR2 then
                    lateral[#lateral + 1] = job
                elseif score > 0 then
                    outskirts[#outskirts + 1] = job
                end
            end
        end
    end
    table.sort(frontal, sortJobs)
    table.sort(lateral, sortJobs)
    table.sort(outskirts, sortJobs)
    for _, list in ipairs({frontal, lateral, outskirts}) do
        for i = 1, #list do
            if #picked >= count then break end
            picked[#picked + 1] = list[i]
        end
        if #picked >= count then break end
    end
    nearbyJobCount = #picked
    return picked
end
local function trySpawnRelay(hit, dx, dy, dz)
    if #jobs >= MAX_JOBS then return end
    local hp, hn = hit.HitPos, hit.HitNormal
    local x = hp.x - dx * 72 + hn.x * 18
    local y = hp.y - dy * 72 + hn.y * 18
    local z = hp.z - dz * 72 + hn.z * 18
    if jobNear(x, y, z, (cfgJobStep * 0.85) ^ 2) then return end
    createJob(Vector(x, y, z), Vector(dx, dy, dz))
end

-- Visible frustum half-extents (tan of half-angles) of the scene camera.
-- GMod's RenderScene/CalcView FOV follows Source's 4:3 convention and is
-- widened for wider displays (Hor+). If the engine already supplied the
-- aspect-adjusted value (detected by the renderer), use it unchanged.
function Geometry.ScreenTangents(fov, alreadyScaled)
    local w, h = ScrW(), max(ScrH(), 1)
    local aspect = max(w / h, 0.2)
    fov = Clamp(tonumber(fov) or 90, 1, 170)
    local t = math.tan(math.rad(fov * 0.5))
    if not alreadyScaled then t = t * aspect / (4 / 3) end
    t = min(t, 12)
    return t, t / aspect
end

-- One shared camera basis per Sample() call.
local basis = {}
local function sampleFromJob(job, attempts, focusMode, deadline)
    if attempts <= 0 then return end
    local budget = cfgBudget
    if job.count >= budget then return end
    local rx, ry, rz, ux, uy, uz = basis.rx, basis.ry, basis.rz, basis.ux, basis.uy, basis.uz
    local hTan, vTan = basis.hTan, basis.vTan
    local fx, fy, fz
    local ox, oy, oz
    if focusMode then
        -- Focus rays leave from the camera itself, so the Halton pattern maps
        -- one-to-one onto the rendered screen rectangle.
        fx, fy, fz = basis.fx, basis.fy, basis.fz
        ox, oy, oz = basis.ox, basis.oy, basis.oz
    else
        local jf = job.forward
        fx, fy, fz = jf.x, jf.y, jf.z
        ox, oy, oz = job.x, job.y, job.z
    end
    local farRange = cfgRange
    local nearRange = min(cfgNearScan, farRange)
    local midRange = nearRange + (farRange - nearRange) * 0.55
    local jobStep2 = (cfgJobStep * 2.9) ^ 2
    local refine = cfgEdgeRefine
    local cap = min(attempts, budget - job.count)
    for _ = 1, cap do
        if SysTime() >= deadline then break end
        job.count = job.count + 1
        local index = job.count + job.offset
        local dx, dy, dz
        local u, v = halton(index, 2), halton(index, 3)
        if focusMode then
            -- Uniform over the WHOLE visible screen. About one ray in eight
            -- reaches 12% past the border to pre-fetch what turns into view.
            local spread = weyl(index, WEYL_SPREAD) < 0.12 and 1.12 or 1
            local side = (u * 2 - 1) * hTan * spread
            local vertical = (1 - 2 * v) * vTan * spread
            dx, dy, dz = norm3(fx + rx * side + ux * vertical, fy + ry * side + uy * vertical,
                fz + rz * side + uz * vertical)
        else
            local z = 1 - 2 * u
            local phi = v * pi * 2
            local r = sqrt(max(0, 1 - z * z))
            dx, dy, dz = cos(phi) * r, sin(phi) * r, z
            if fx * dx + fy * dy + fz * dz < -0.55 and weyl(index, WEYL_FLIP) < 0.5 then
                dx, dy, dz = norm3(dx + fx * 0.45, dy + fy * 0.45, dz + fz * 0.45)
            end
        end
        local pick = weyl(index, WEYL_RANGE)
        local length
        if focusMode then
            length = pick < 0.2 and farRange or (pick < 0.6 and midRange or nearRange)
        else
            length = pick < 0.25 and farRange or (pick < 0.5 and midRange or nearRange)
        end
        local hit = trace(ox, oy, oz, dx, dy, dz, length)
        local insertedFromRay = false
        if valid(hit) then
            Stats.hits = Stats.hits + 1
            local edge = false
            local tx, ty, tz
            -- Spend extra samples near discontinuities, not across broad flat
            -- surfaces. These are real collision traces, so the new points still
            -- belong to world geometry and survive as ordinary cached points.
            -- The selection is independent of the screen position (see WEYL_EDGE).
            if weyl(index, WEYL_EDGE) < 0.25 then
                -- Probe direction alternates left/right and up/down. Always
                -- probing to the right finds more grazing-angle "edges" on
                -- surfaces left of the vanishing point than right of it.
                local sideSign = weyl(index, WEYL_SIDE) < 0.5 and 1 or -1
                local liftSign = weyl(index, WEYL_LIFT) < 0.5 and 1 or -1
                local step = (0.006 + 0.004 * halton(index, 5)) * sideSign
                local lift = (0.004 + 0.004 * halton(index, 7)) * liftSign
                local ndx, ndy, ndz = norm3(dx + rx * step + ux * lift, dy + ry * step + uy * lift, dz + rz * step + uz * lift)
                local neighbor = trace(ox, oy, oz, ndx, ndy, ndz, length)
                edge = isEdge(hit, neighbor, ox, oy, oz)
                if edge then
                    if valid(neighbor) then
                        local an, bn = hit.HitNormal, neighbor.HitNormal
                        tx, ty, tz = an.y * bn.z - an.z * bn.y, an.z * bn.x - an.x * bn.z, an.x * bn.y - an.y * bn.x
                        if tx * tx + ty * ty + tz * tz < 0.04 then
                            local hp, np = hit.HitPos, neighbor.HitPos
                            local ex, ey, ez = np.x - hp.x, np.y - hp.y, np.z - hp.z
                            tx, ty, tz = an.y * ez - an.z * ey, an.z * ex - an.x * ez, an.x * ey - an.y * ex
                        end
                        if tx * tx + ty * ty + tz * tz > 0.04 then tx, ty, tz = norm3(tx, ty, tz) else tx, ty, tz = nil, nil, nil end
                        addPoint(neighbor, true, ox, oy, oz, tx, ty, tz)
                    end
                    local repeatedRefined
                    local hn, hp = hit.HitNormal, hit.HitPos
                    local nearLimit2 = (24 + length * 0.002) ^ 2
                    for j = 1, refine do
                        if SysTime() >= deadline then break end
                        -- j >= 2 uses exactly the same brush-only ray. Reuse
                        -- its result, but retain every addPoint call so damage
                        -- restoration keeps its original per-call allowance.
                        local refined = repeatedRefined
                        if j <= 2 then
                            local delta = step * (j == 1 and -0.6 or 0.8)
                            local rise = (j == 1 and step * 0.65 or -step * 0.65) * sideSign * liftSign
                            local sdx, sdy, sdz = norm3(dx + rx * delta + ux * rise, dy + ry * delta + uy * rise, dz + rz * delta + uz * rise)
                            refined = trace(ox, oy, oz, sdx, sdy, sdz, length)
                            repeatedRefined = refined
                        end
                        if valid(refined) then
                            local rn, rp = refined.HitNormal, refined.HitPos
                            local ex, ey, ez = rp.x - hp.x, rp.y - hp.y, rp.z - hp.z
                            if rn.x * hn.x + rn.y * hn.y + rn.z * hn.z < 0.96 or ex * ex + ey * ey + ez * ez < nearLimit2 then
                                addPoint(refined, true, ox, oy, oz, tx, ty, tz)
                            end
                        end
                    end
                end
            end
            if edge then
                insertedFromRay = addPoint(hit, edge, ox, oy, oz, tx, ty, tz)
            else
                insertedFromRay = addPoint(hit, edge, ox, oy, oz)
            end
            if insertedFromRay and job.relays < 56 and weyl(index, WEYL_RELAY) < 0.1 then
                local hp = hit.HitPos
                local ex, ey, ez = hp.x - ox, hp.y - oy, hp.z - oz
                if ex * ex + ey * ey + ez * ez > jobStep2 then
                    job.relays = job.relays + 1
                    trySpawnRelay(hit, dx, dy, dz)
                end
            end
        end
        job.windowAttempts = job.windowAttempts + 1
        if insertedFromRay then job.windowAdds = job.windowAdds + 1 end
        if job.windowAttempts >= 64 then
            local yield = job.windowAdds / job.windowAttempts
            job.recentYield = job.recentYield * 0.64 + yield * 0.36
            if not focusMode and job.recentYield < 0.012 then
                job.quietUntil = scanNow + 2.5
            end
            job.windowAttempts, job.windowAdds = 0, 0
        end
    end
end
function Geometry.Sample(origin, angles, fov, attempts)
    Stats.traces, Stats.sampleMs = 0, 0
    Stats.hits, Stats.added, Stats.patches = 0, 0, 0
    cacheBlocked = 0
    refreshScanSettings()
    reserveRows(cfgCache)
    local t = SysTime()
    local now = scanNow
    local forward = angles:Forward()
    -- Keep the stopped-scanning comparison genuinely frozen. Still allow
    -- gradual enforcement if the user manually lowers the cache limit.
    local cacheProfile = BW.Profiler and BW.Profiler.Begin('cache.maintenance')
    if attempts > 0 or total > cfgCache then
        maintainEvictions(origin, forward, t + 0.00045)
    end
    if BW.Profiler then BW.Profiler.Finish('cache.maintenance', cacheProfile) end
    if not lastScanOrigin or lastScanOrigin:DistToSqr(origin) > 120 * 120 or
        (lastScanDirection and lastScanDirection:Dot(forward) < 0.82) then
        boostUntil = now + 1.6
        lastScanOrigin = Vector(origin.x, origin.y, origin.z)
        lastScanDirection = Vector(forward.x, forward.y, forward.z)
    end
    local maxMs = BW.Settings.scan_ms:GetFloat()
    local idleMs = min(maxMs, BW.Settings.scan_idle_ms:GetFloat())
    local factor = Clamp(scanYield / 0.17, 0, 1)
    local budgetMs = idleMs + (maxMs - idleMs) * factor
    if now < boostUntil then budgetMs = maxMs end
    Stats.scanBudgetMs = budgetMs
    Stats.scanYield = scanYield
    Stats.cacheBlocked = cacheBlocked
    Stats.cacheFree = max(0, cfgCache - total)
    Stats.reclaimRemaining = reclaimRemaining
    Stats.evictedChunks = evictedChunks
    Stats.nearbyJobs = nearbyJobCount
    Stats.skippedPatches = stalePatchesSkipped
    -- A full cache must not prevent re-scanning erased geometry: restoration
    -- reuses its original cache records and consumes no additional slots.
    if attempts <= 0 or (total >= cfgCache and erasedPointCount <= 0) then
        Stats.pendingPatches = patchTail - patchHead + 1
        return
    end
    local profile = BW.Profiler
    local profileTotal = profile.Begin('scan.total')
    local scanStart = SysTime()
    local duration = budgetMs * 0.001
    local deadline = scanStart + duration
    local traceDeadline = scanStart + duration * (patchHead <= patchTail and 0.53 or 0.80)
    local right, up = angles:Right(), angles:Up()
    local view = BW.View
    local hTan, vTan = Geometry.ScreenTangents(fov, view and view.fov == fov and view.fovScaled)
    basis.ox, basis.oy, basis.oz = origin.x, origin.y, origin.z
    basis.fx, basis.fy, basis.fz = forward.x, forward.y, forward.z
    basis.rx, basis.ry, basis.rz = right.x, right.y, right.z
    basis.ux, basis.uy, basis.uz = up.x, up.y, up.z
    basis.hTan, basis.vTan = hTan, vTan
    Stats.scanHTan, Stats.scanVTan = hTan, vTan
    ensureForwardJobs(origin, forward, right)
    local focus = selectFocusJob(origin, forward)
    local focusCount = max(floor(attempts * 0.70), 1)
    local remaining = attempts - focusCount
    local profileRays = profile.Begin('scan.traces_and_edges')
    sampleFromJob(focus, focusCount, true, traceDeadline)
    if SysTime() < traceDeadline and remaining > 0 then
        local backgroundJobs = chooseBackgroundJobs(focus, 12, origin, forward)
        if #backgroundJobs > 0 then
            local each = max(floor(remaining / #backgroundJobs), 1)
            for i, job in ipairs(backgroundJobs) do
                if SysTime() >= traceDeadline then break end
                sampleFromJob(job,
                    i == #backgroundJobs and (remaining - each * (#backgroundJobs - 1)) or each,
                    false, traceDeadline)
            end
        end
    end
    profile.Finish('scan.traces_and_edges', profileRays)
    local profilePatches = profile.Begin('scan.surface_patches')
    processPatches(deadline, origin)
    profile.Finish('scan.surface_patches', profilePatches)
    local rays = max(Stats.traces, 1)
    local resultYield = Stats.added / rays
    -- Slow EMA: a saturated area goes quiet; entering a new area immediately
    -- restores full budget via boostUntil.
    scanYield = scanYield * 0.965 + min(resultYield, 1) * 0.035
    Stats.cacheBlocked = cacheBlocked
    Stats.scanYield = scanYield
    Stats.sampleMs = (SysTime() - scanStart) * 1000
    Stats.cacheFree = max(0, cfgCache - total)
    Stats.reclaimRemaining = reclaimRemaining
    Stats.evictedChunks = evictedChunks
    Stats.nearbyJobs = nearbyJobCount
    Stats.skippedPatches = stalePatchesSkipped
    profile.Finish('scan.total', profileTotal)
end
end -- scanner

-- Mesh builders. They read raw attribute numbers and feed engine calls with
-- a few reusable Vector objects (mesh.QuadEasy / mesh.Position copy them).
local QuadEasy = mesh.QuadEasy
local function makeDots(points)
    local c = C
    local kindC, microC, edgeC, seedC = c.kind, c.micro, c.edge, c.seed
    local quadCount = 0
    for i = 1, #points do
        local p = points[i]
        local kind, micro = kindC[p], microC[p]
        if kind == 6 then
            quadCount = quadCount + 3
        elseif kind == 7 or kind == 8 then
            -- Planar squares and rare structural fragments have their own mesh.
        elseif kind == 1 or kind == 2 or kind == 4 then
            quadCount = quadCount + (micro and 3 or 2)
        else
            quadCount = quadCount + (micro and 2 or 1)
        end
        if edgeC[p] and not micro and kind ~= 7 and kind ~= 8 and seedC[p] > 0.28 then
            quadCount = quadCount + 2
        end
    end
    if quadCount == 0 then return nil end
    local pxC, pyC, pzC, nxC, nyC, nzC = c.px, c.py, c.pz, c.nx, c.ny, c.nz
    local fxC, fyC, fzC, axC, ayC, azC = c.fx, c.fy, c.fz, c.ax, c.ay, c.az
    local sizeC, colorC = c.size, c.color
    local pos, normal, facing, other = vA, vB, vC, vD
    local obj = Mesh(pointMaterial)
    mesh.Begin(obj, MATERIAL_QUADS, quadCount)
    for i = 1, #points do
        local p = points[i]
        local kind, micro, size, col, seed = kindC[p], microC[p], sizeC[p], colorC[p], seedC[p]
        local px, py, pz = pxC[p], pyC[p], pzC[p]
        setv(pos, px, py, pz)
        local fx, fy, fz = fxC[p], fyC[p], fzC[p]
        if fx then setv(facing, fx, fy, fz) end
        if kind == 6 then
            local s = size * 0.55
            local ox, oy, oz = axC[p] * s, ayC[p] * s, azC[p] * s
            setv(normal, nxC[p], nyC[p], nzC[p])
            QuadEasy(pos, normal, size * 1.35, size * 0.92, col, seed * 180)
            QuadEasy(setv(other, px + ox, py + oy, pz + oz), normal, size * 0.98, size * 0.82, col, seed * 73)
            QuadEasy(setv(other, px - ox, py - oy, pz - oz), normal, size * 0.98, size * 0.82, col, seed * 101)
        elseif kind ~= 7 and kind ~= 8 then
            QuadEasy(pos, facing, size, size, col, seed * 180)
            if kind == 1 or kind == 2 or kind == 4 then
                -- facing x UP, normalized
                local cx, cy, cz = fy, -fx, 0
                if cx * cx + cy * cy < 0.02 then cx, cy, cz = 1, 0, 0 end
                cx, cy, cz = norm3(cx, cy, cz)
                local offset = kind == 2 and 1.0 or 0
                setv(other, cx, cy, cz)
                QuadEasy(setv(normal, px + nxC[p] * offset, py + nyC[p] * offset, pz + nzC[p] * offset),
                    other, size * 0.70, size * 0.84, col, seed * 67)
                if micro then
                    local s = size * 0.38
                    QuadEasy(setv(other, px + cx * s, py + cy * s, pz + cz * s), facing, size * 0.42, size * 0.42,
                        exactPointColor(col, col.a * 0.75), seed * 133)
                end
            elseif micro then
                local s = size * 0.28
                QuadEasy(setv(other, px + axC[p] * s, py + ayC[p] * s, pz + azC[p] * s), facing, size * 0.52, size * 0.52,
                    exactPointColor(col, col.a * 0.70), seed * 101)
            end
        end
        if edgeC[p] and not micro and kind ~= 7 and kind ~= 8 and seed > 0.28 then
            -- Sparse, short, perfectly aligned dotted runs. They track actual
            -- collision-discontinuity points without adding any traces.
            local step = size * 1.4
            local bead = size * 0.46
            local ox, oy, oz = axC[p] * step, ayC[p] * step, azC[p] * step
            QuadEasy(setv(other, px + ox, py + oy, pz + oz), facing, bead, bead, col, 0)
            QuadEasy(setv(other, px - ox, py - oy, pz - oz), facing, bead, bead, col, 0)
        end
    end
    mesh.End()
    return obj
end

local function makeSquares(points)
    local c = C
    local kindC, seedC, stripLengthC, denseC = c.kind, c.seed, c.stripLength, c.dense
    local count = 0
    for i = 1, #points do
        local p = points[i]
        local kind = kindC[p]
        if kind == 8 then
            count = count + 3
        elseif kind == 7 then
            local seed = seedC[p]
            local length = max(2, stripLengthC[p] or 3)
            local secondary = denseC[p] and hash(seed * 53.1) > 0.62
            for j = 0, length - 1 do
                if hash(seed * 91.7 + j * 0.73) > 0.24 or j == 0 or j == length - 1 then
                    count = count + 1
                    if secondary and j % 2 == 0 then count = count + 1 end
                end
            end
        end
    end
    if count == 0 then return nil end
    local pxC, pyC, pzC, nxC, nyC, nzC = c.px, c.py, c.pz, c.nx, c.ny, c.nz
    local axC, ayC, azC = c.ax, c.ay, c.az
    local sizeC, colorC, stripAxisC = c.size, c.color, c.stripAxis
    local pos, normal = vA, vB
    local obj = Mesh(squareMaterial)
    mesh.Begin(obj, MATERIAL_QUADS, count)
    for i = 1, #points do
        local p = points[i]
        local kind = kindC[p]
        if kind == 8 or kind == 7 then
            local px, py, pz = pxC[p], pyC[p], pzC[p]
            local nx, ny, nz = nxC[p], nyC[p], nzC[p]
            local size, col, seed = sizeC[p], colorC[p], seedC[p]
            setv(normal, nx, ny, nz)
            if kind == 8 then
                -- Disconnected, softened planar shards; 3 quads give a torn edge
                -- instead of stamping an opaque rectangular sign on a wall.
                local ax, ay, az = axC[p], ayC[p], azC[p]
                local bx, by, bz = norm3(ny * az - nz * ay, nz * ax - nx * az, nx * ay - ny * ax)
                local fragmentAlpha = max(3, floor(col.a * 0.52))
                local solid = exactPointColor(col, fragmentAlpha)
                local dim = exactPointColor(col, fragmentAlpha * 0.48)
                local along, across = size * 1.2, size * 0.22
                QuadEasy(setv(pos, px, py, pz), normal, along, across, solid, 0)
                local s1, s2 = size * 0.19, size * 0.14
                QuadEasy(setv(pos, px + ax * s1 + bx * s2, py + ay * s1 + by * s2, pz + az * s1 + bz * s2),
                    normal, along * 0.64, across * 1.50, dim, 0)
                s1, s2 = size * 0.31, size * 0.17
                QuadEasy(setv(pos, px - ax * s1 - bx * s2, py - ay * s1 - by * s2, pz - az * s1 - bz * s2),
                    normal, along * 0.29, across * 0.70, solid, 0)
            else
                local dense = denseC[p]
                local baseAlpha = floor(col.a * (dense and 0.34 or 0.28))
                local t1x, t1y, t1z = axC[p], ayC[p], azC[p]
                local t2x, t2y, t2z = ny * t1z - nz * t1y, nz * t1x - nx * t1z, nx * t1y - ny * t1x
                if t2x * t2x + t2y * t2y + t2z * t2z < 0.02 then
                    t2x, t2y, t2z = -t1y, t1x, 0 -- (0,0,1) x t1
                end
                t2x, t2y, t2z = norm3(t2x, t2y, t2z)
                t1x, t1y, t1z = norm3(t1x, t1y, t1z)
                axC[p], ayC[p], azC[p] = t1x, t1y, t1z
                local alx, aly, alz, crx, cry, crz
                if stripAxisC[p] == 2 then
                    alx, aly, alz, crx, cry, crz = t2x, t2y, t2z, t1x, t1y, t1z
                else
                    alx, aly, alz, crx, cry, crz = t1x, t1y, t1z, t2x, t2y, t2z
                end
                local length = max(2, stripLengthC[p] or 3)
                local step = size * 0.92
                local cell = size * 0.78
                local half = (length - 1) * 0.5
                local secondary = dense and hash(seed * 53.1) > 0.62
                local cs = cell * 0.88
                for j = 0, length - 1 do
                    if hash(seed * 91.7 + j * 0.73) > 0.24 or j == 0 or j == length - 1 then
                        local o = (j - half) * step
                        local ox, oy, oz = alx * o, aly * o, alz * o
                        local alpha = baseAlpha * (0.58 + 0.42 * hash(seed * 17.3 + j * 0.61))
                        QuadEasy(setv(pos, px + ox, py + oy, pz + oz), normal, cell, cell,
                            exactPointColor(col, alpha), 0)
                        if secondary and j % 2 == 0 then
                            QuadEasy(setv(pos, px + ox + crx * cs, py + oy + cry * cs, pz + oz + crz * cs),
                                normal, cell * 0.92, cell * 0.92, exactPointColor(col, alpha * 0.70), 0)
                        end
                    end
                end
            end
        end
    end
    mesh.End()
    return obj
end

local function makeLines(points)
    local c = C
    local kindC, lineAllowedC, lineBrokenC = c.kind, c.lineAllowed, c.lineBroken
    local strokes = 0
    for i = 1, #points do
        local p = points[i]
        local kind = kindC[p]
        if (kind == 3 or kind == 4 or kind == 5) and lineAllowedC[p] then
            strokes = strokes + (lineBrokenC[p] and (kind == 5 and 3 or 2) or 1)
        end
    end
    if strokes == 0 then return nil end
    local pxC, pyC, pzC, seedC = c.px, c.py, c.pz, c.seed
    local lineWeightC, structuralC, edgeC, colorC = c.lineWeight, c.structural, c.edge, c.color
    local pal = currentPalette()
    local cyan, dark = pal.world_cyan, pal.world_dark
    local position = vA
    local meshPosition, meshColor, advance = mesh.Position, mesh.Color, mesh.AdvanceVertex
    local obj = Mesh(lineMaterial)
    -- MATERIAL_LINES counts primitives (one line = two vertices).
    mesh.Begin(obj, MATERIAL_LINES, strokes)
    for i = 1, #points do
        local p = points[i]
        local kind = kindC[p]
        if (kind == 3 or kind == 4 or kind == 5) and lineAllowedC[p] then
            local seed = seedC[p]
            local long = seed > 0.95 and 1 or 0
            local weight = lineWeightC[p] or 1
            local baseLength = kind == 3 and (5 + seed * 18 + long * 11) or (kind == 4 and (4 + seed * 11 + long * 8) or (3 + seed * 6))
            local length = baseLength * (structuralC[p] and 1.55 or 1.95) * weight
            local base = edgeC[p] and cyan or dark
            local r, g, b = base.r, base.g, base.b
            local a = min(colorC[p].a, base.a)
            local px, py, pz = pxC[p], pyC[p], pzC[p]
            if lineBrokenC[p] then
                local pieces = kind == 5 and 3 or 2
                local gap = length * 0.15
                local segLength = max(2, (length - gap * (pieces - 1)) / pieces)
                local cursor = 0
                for seg = 1, pieces do
                    local startZ = pz - cursor
                    local segA = max(3, floor(a * (seg == 1 and 1 or 0.82)))
                    meshPosition(setv(position, px, py, startZ))
                    meshColor(r, g, b, segA)
                    advance()
                    meshPosition(setv(position, px, py, startZ - segLength))
                    meshColor(r, g, b, max(1, floor(segA * 0.055)))
                    advance()
                    cursor = cursor + segLength + gap * (0.85 + seg * 0.08)
                end
            else
                meshPosition(setv(position, px, py, pz))
                meshColor(r, g, b, a)
                advance()
                meshPosition(setv(position, px, py, pz - length))
                meshColor(r, g, b, max(1, floor(a * 0.055)))
                advance()
            end
        end
    end
    mesh.End()
    return obj
end
-- Distant representation is aggregated when a point is inserted, not by
-- walking a potentially enormous chunk every time its mesh is updated.
local function buildLOD(ch)
    if #ch.points < 12 or #ch.lodOrder == 0 then return nil end
    local liveCount = 0
    for _, group in ipairs(ch.lodOrder) do
        if group.count > 0 then liveCount = liveCount + 1 end
    end
    if liveCount == 0 then return nil end
    local pal = currentPalette()
    local idx = BW.GetColorwayIndex()
    local fringeBase = idx == 0 and BW.Colorways[1].world_cyan or
        (idx == 1 and BW.Colorways[0].world_cyan or Color(238, 244, 248))
    local center, normal = vA, vB
    local obj = Mesh(pointMaterial)
    mesh.Begin(obj, MATERIAL_QUADS, liveCount)
    for _, group in ipairs(ch.lodOrder) do
        local count = group.count
        if count > 0 then
            setv(center, group.sx / count, group.sy / count, group.sz / count)
            local avg = group.brightness / count
            local structuralRatio = (group.structural or 0) / count
            local edge = group.edge > 0 or structuralRatio > 0.18
            local size = Clamp(5.5 + count * 0.60 + structuralRatio * 7.5, 6, 24)
            local avgOpacity = group.opacity / count
            local alpha = min(168, 44 + count * 6 + structuralRatio * 56) * Clamp(avgOpacity / 130, 0.12, 1)
            local base = edge and pal.world_cyan or pal.world_dark
            if (group.fringe or 0) > 0 and group.fringe / count > 0.14 then base = fringeBase end
            setv(normal, norm3(cos(avg * 6.283), sin(avg * 6.283), 0.42 + structuralRatio * 0.34))
            QuadEasy(center, normal, size, size, exactPointColor(base, alpha), avg * 200)
        end
    end
    mesh.End()
    return obj
end

local function buildBatches(points, builder, maxPoints)
    local results = {}
    for first = 1, #points, maxPoints do
        local subset = points
        -- Incremental chunks normally already fit in one batch. Builders
        -- only read their input, so avoid copying the same references three
        -- times for dots, squares and lines.
        if #points > maxPoints then
            subset = {}
            for i = first, min(#points, first + maxPoints - 1) do
                subset[#subset + 1] = points[i]
            end
        end
        local ok, created = pcall(builder, subset)
        if not ok or (created and not meshValid(created)) then
            destroy(results)
            destroy(created)
            return nil, tostring(ok and "Mesh() returned invalid IMesh" or created)
        end
        if created then results[#results + 1] = created end
    end
    return results
end
local function appendBatch(existing, incoming)
    if not incoming or #incoming == 0 then return existing end
    if not existing then existing = {} end
    for i = 1, #incoming do existing[#existing + 1] = incoming[i] end
    return existing
end
local function replaceTailBatch(ch, field, indexField, firstRange, incoming)
    local batch = ch[field]
    local index
    for i = firstRange, #ch.meshRanges do
        local at = ch.meshRanges[i][indexField]
        if at then index = index and min(index, at) or at end
    end
    if index then
        -- All later slots belong to the replaced tail ranges. Truncate them
        -- rather than accumulating tombstones that every draw must visit.
        for i = #batch, index + 1, -1 do destroy(batch[i]); batch[i] = nil end
        local old = batch[index]
        batch[index] = incoming[1] or false
        destroy(old)
        return index
    end
    if not incoming[1] then return nil end
    ch[field] = appendBatch(batch, incoming)
    return #ch[field]
end
local function resetInvalidChunk(ch)
    if not ch.repair then return end
    destroy(ch.meshDots); destroy(ch.meshSquares); destroy(ch.meshLines); destroy(ch.meshLOD)
    ch.meshDots, ch.meshSquares, ch.meshLines, ch.meshLOD = nil, nil, nil, nil
    -- Queued repair tasks may still reference old ranges. Mark them obsolete.
    for _, range in ipairs(ch.meshRanges or {}) do range.dead = true end
    ch.meshRanges = {}
    ch.built, ch.pending = 0, #ch.points
    ch.dirty, ch.lodDirty, ch.repair = true, true, false
    ch.lastLODBuild = -100
end
local function appendChunk(ch, now, batchSize)
    if ch.removed or now < (ch.retryAt or 0) then return false end
    if ch.repair then resetInvalidChunk(ch) end
    local points = ch.points
    if ch.built >= #points then
        ch.dirty, ch.pending = false, 0
        return false
    end
    -- Coalesce trickles: a chunk that already has a mesh and only gained a
    -- few points waits briefly, so they join one larger batch instead of
    -- spending a whole rebuild slot (and an extra draw call) on a handful.
    -- Newly found points are still shown immediately by DrawAnimated.
    if ch.firstMeshAt and #points - ch.built < 32 and now - ch.lastBuild < 0.3 then
        return false
    end
    local bornC, erasedC = C.born, C.erased
    local ready = {}
    for i = ch.built + 1, min(#points, ch.built + batchSize) do
        local p = points[i]
        -- Don't skip an unaged point: the chunk's built cursor must remain
        -- contiguous to keep append-only meshes free from holes or duplicates.
        if now - bornC[p] < 0.045 then break end
        ready[#ready + 1] = p
    end
    if #ready == 0 then return false end
    local added, from = #ready, ch.built + 1
    local ranges = ch.meshRanges or {}
    local firstRange, combined, last = #ranges + 1, added, ch.built
    -- Binary-style combining: only absorb an old range when the incoming
    -- group is at least as large. Growing one point at a time no longer
    -- re-emits an almost-full batch on every discovery. Each merge doubles
    -- the absorbed group's size, while staying within the original cap.
    for i = #ranges, 1, -1 do
        local previous = ranges[i]
        local size = previous.last - previous.first + 1
        if previous.dead or previous.dirty or previous.last ~= last or
            size > combined or size + combined > batchSize then break end
        firstRange, combined, from, last = i, combined + size, previous.first, previous.first - 1
    end
    local merging = firstRange <= #ranges
    if merging then
        local merged = {}
        for i = from, ch.built do merged[#merged + 1] = points[i] end
        for _, p in ipairs(ready) do merged[#merged + 1] = p end
        ready = merged
    end
    -- Erased points remain addressable in the append-only cache, but never
    -- enter a new GPU batch. Keep the built cursor contiguous.
    local survivors = {}
    for _, p in ipairs(ready) do
        if not erasedC[p] then survivors[#survivors + 1] = p end
    end
    local profile = BW.Profiler
    local beginDots = profile.Begin('mesh.dot_batches')
    local dots, errDots = buildBatches(survivors, makeDots, batchSize)
    profile.Finish('mesh.dot_batches', beginDots)
    if not dots then noteMeshFailure(ch, errDots); return false end
    local beginSquares = profile.Begin('mesh.square_batches')
    local squares, errSquares = buildBatches(survivors, makeSquares, batchSize)
    profile.Finish('mesh.square_batches', beginSquares)
    if not squares then destroy(dots); noteMeshFailure(ch, errSquares); return false end
    local beginLines = profile.Begin('mesh.line_batches')
    local lines, errLines = buildBatches(survivors, makeLines, batchSize)
    profile.Finish('mesh.line_batches', beginLines)
    if not lines then destroy(dots); destroy(squares); noteMeshFailure(ch, errLines); return false end

    -- Publish only after all three builders succeeded. An error leaves the
    -- original visible batch and point cursor intact for normal repair.
    if not ch.firstMeshAt then ch.firstMeshAt = now end
    local dotIndex, squareIndex, lineIndex
    if merging then
        dotIndex = replaceTailBatch(ch, 'meshDots', 'dotIndex', firstRange, dots)
        squareIndex = replaceTailBatch(ch, 'meshSquares', 'squareIndex', firstRange, squares)
        lineIndex = replaceTailBatch(ch, 'meshLines', 'lineIndex', firstRange, lines)
        Stats.mergedBatches = Stats.mergedBatches + #ranges - firstRange + 1
        for i = #ranges, firstRange, -1 do ranges[i].dead = true; ranges[i] = nil end
    else
        ch.meshDots = appendBatch(ch.meshDots, dots)
        ch.meshSquares = appendBatch(ch.meshSquares, squares)
        ch.meshLines = appendBatch(ch.meshLines, lines)
        dotIndex = dots[1] and #ch.meshDots or nil
        squareIndex = squares[1] and #ch.meshSquares or nil
        lineIndex = lines[1] and #ch.meshLines or nil
    end
    local range = {
        chunk = ch, first = from, last = from + #ready - 1,
        dotIndex = dotIndex, squareIndex = squareIndex, lineIndex = lineIndex,
        dirty = false, dead = false
    }
    if not ch.meshRanges then ch.meshRanges = {} end
    ch.meshRanges[#ch.meshRanges + 1] = range
    local rangeC = C.range
    for _, p in ipairs(ready) do rangeC[p] = range end
    ch.built = ch.built + added
    ch.pending = #points - ch.built
    ch.dirty = ch.pending > 0
    ch.lastBuild = now
    Stats.meshPointWork = Stats.meshPointWork + #ready
    local work = added
    -- Avoid holding a second unbounded array of old point references.
    if #ch.fresh > 320 then
        local current = {}
        for i = max(1, #ch.fresh - 320), #ch.fresh do
            local p = ch.fresh[i]
            if now - bornC[p] <= 1.3 then current[#current + 1] = p end
        end
        ch.fresh = current
    end
    return true, work
end
-- Every renderer batch is immutable. Schedule updates only for affected
-- batches, and never mark a point as changed if the queue is full.
local function markPointRangeDirty(p)
    local range = C.range[p]
    if not range or range.dead or range.chunk.removed or range.dirty then return true end
    if #impactRebuildQueue - impactQueueHead + 1 >= 280 then return false end
    range.dirty = true
    impactRebuildQueue[#impactRebuildQueue + 1] = range
    return true
end

local function adjustPointLOD(p, sign)
    local ch = C.chunk[p]
    if not ch or ch.removed then return end
    local x, y, z = C.px[p], C.py[p], C.pz[p]
    local group = ch.lodCells[lodKey(x, y, z)]
    if not group then return end
    group.sx, group.sy, group.sz = group.sx + x * sign, group.sy + y * sign, group.sz + z * sign
    group.count = max(0, group.count + sign)
    group.brightness = group.brightness + C.seed[p] * sign
    group.opacity = group.opacity + C.color[p].a * sign
    if C.edge[p] then group.edge = max(0, group.edge + sign) end
    if C.structural[p] then group.structural = max(0, group.structural + sign) end
    if C.fringe[p] then group.fringe = max(0, (group.fringe or 0) + sign) end
    ch.lodDirty = true
    ch.lodPending = max(ch.lodPending, 70)
end

local function changeEraseState(p, erased, now, cooldown)
    if (C.erased[p] and true or false) == erased then return true end
    if not markPointRangeDirty(p) then return false end
    local id = erasedCellKey(C.px[p], C.py[p], C.pz[p])
    if erased then
        C.erased[p] = true
        rescanAt[p] = now + cooldown
        erasedPointCount = erasedPointCount + 1
        erasedCells[id] = (erasedCells[id] or 0) + 1
        adjustPointLOD(p, -1)
    else
        C.erased[p] = false
        rescanAt[p] = nil
        erasedPointCount = max(0, erasedPointCount - 1)
        local count = (erasedCells[id] or 0) - 1
        erasedCells[id] = count > 0 and count or nil
        adjustPointLOD(p, 1)
    end
    return true
end

-- The ray sampler validates the real surface before this is called. Reuse the
-- original point rather than appending a duplicate (which would leak memory
-- and be rejected at a full cache). Limit work to existing damaged cells.
restoreScannedPoints = function(x, y, z, nx, ny, nz)
    if erasedPointCount == 0 then return 0 end
    local now = RealTime()
    if now >= nextRestoreWindow then
        nextRestoreWindow, restoredThisWindow = now + 0.05, 0
    end
    if restoredThisWindow >= 32 then return 0 end
    local radius, radius2 = 15, 15 * 15
    local nearbyDamage = false
    for cx = floor((x - radius) / 128), floor((x + radius) / 128) do
        for cy = floor((y - radius) / 128), floor((y + radius) / 128) do
            for cz = floor((z - radius) / 128), floor((z + radius) / 128) do
                if erasedCells[cellKey(cx, cy, cz)] then nearbyDamage = true; break end
            end
            if nearbyDamage then break end
        end
        if nearbyDamage then break end
    end
    if not nearbyDamage then return 0 end
    local restored, allowed = 0, min(12, 32 - restoredThisWindow)
    local erasedC, chunkC, pxC, pyC, pzC, nxC, nyC, nzC, nxtC =
        C.erased, C.chunk, C.px, C.py, C.pz, C.nx, C.ny, C.nz, C.nxt
    for pass = 1, 2 do
        local cell = pass == 1 and bucketSize or 6
        local micro = pass == 2
        for bx = floor((x - radius) / cell), floor((x + radius) / cell) do
            for by = floor((y - radius) / cell), floor((y + radius) / cell) do
                for bz = floor((z - radius) / cell), floor((z + radius) / cell) do
                    local p = buckets[pointBucketKey(bx, by, bz, micro)]
                    while p do
                        local ch = chunkC[p]
                        if erasedC[p] and ch and not ch.removed and
                            now >= (rescanAt[p] or 0) and
                            nxC[p] * nx + nyC[p] * ny + nzC[p] * nz > 0.92 then
                            local dx, dy, dz = pxC[p] - x, pyC[p] - y, pzC[p] - z
                            if dx * dx + dy * dy + dz * dz <= radius2 and abs(dx * nx + dy * ny + dz * nz) < 5 and
                                changeEraseState(p, false, now, 0) then
                                restored = restored + 1
                                if restored >= allowed then
                                    restoredThisWindow = restoredThisWindow + restored
                                    return restored
                                end
                            end
                        end
                        p = nxtC[p]
                    end
                end
            end
        end
    end
    restoredThisWindow = restoredThisWindow + restored
    Stats.impactRestored = (Stats.impactRestored or 0) + restored
    return restored
end

-- Work through the cached point arrays in small slices to bound burst costs.
-- Distance tests remain three-dimensional, so nearby surfaces are affected as
-- an explosion volume rather than only on one bullet-hit plane.
function Geometry.Explode(pos, radius, fringeWidth)
    if not isvector(pos) then return false end
    radius = Clamp(tonumber(radius) or 145, 24, 320)
    fringeWidth = Clamp(tonumber(fringeWidth) or 48, 8, 130)
    if #explosionJobs - explosionHead + 1 >= 5 then return false end
    local reach = radius + fringeWidth
    local nearby = {}
    local limit2 = (reach + chunkSize * 0.87) ^ 2
    for _, ch in ipairs(chunkList) do
        if not ch.removed and chunkD2(ch, pos.x, pos.y, pos.z) <= limit2 then
            nearby[#nearby + 1] = ch
        end
    end
    if #nearby == 0 then return false end
    local colorIndex = BW.GetColorwayIndex()
    local color = colorIndex == 0 and BW.Colorways[1].world_cyan or
        (colorIndex == 1 and BW.Colorways[0].world_cyan or Color(238, 244, 248, 200))
    explosionJobs[#explosionJobs + 1] = {
        x = pos.x, y = pos.y, z = pos.z, radius2 = radius * radius,
        reach2 = reach * reach, chunks = nearby, chunkIndex = 1,
        pointIndex = 1, color = color, removed = 0, tinted = 0
    }
    return true
end

local function processExplosionJobs()
    if explosionHead > #explosionJobs then
        Stats.explosionPending = 0
        return
    end
    local begin = SysTime()
    local count = 0
    local erasedC, fringeC, colorC, pxC, pyC, pzC = C.erased, C.fringe, C.color, C.px, C.py, C.pz
    local rescanDelay = BW.Settings.explosion_rescan_delay:GetFloat()
    local now = RealTime()
    while explosionHead <= #explosionJobs and count < 1300 and SysTime() - begin < 0.00085 do
        local job = explosionJobs[explosionHead]
        local ch = job.chunks[job.chunkIndex]
        if not ch then
            Stats.explosionErased = (Stats.explosionErased or 0) + job.removed
            Stats.explosionFringe = (Stats.explosionFringe or 0) + job.tinted
            explosionJobs[explosionHead] = false
            explosionHead = explosionHead + 1
        elseif ch.removed or job.pointIndex > #ch.points then
            job.chunkIndex = job.chunkIndex + 1
            job.pointIndex = 1
        else
            local p = ch.points[job.pointIndex]
            local blocked = false
            if p and not erasedC[p] then
                local px, py, pz = pxC[p], pyC[p], pzC[p]
                local dx, dy, dz = px - job.x, py - job.y, pz - job.z
                local distance2 = dx * dx + dy * dy + dz * dz
                if distance2 <= job.radius2 then
                    if changeEraseState(p, true, now, rescanDelay) then
                        job.removed = job.removed + 1
                    else blocked = true end
                elseif distance2 <= job.reach2 and not fringeC[p] then
                    if markPointRangeDirty(p) then
                        local oldAlpha = colorC[p].a
                        colorC[p] = exactPointColor(job.color, min(215, max(oldAlpha, 115)))
                        fringeC[p] = true
                        local group = ch.lodCells[lodKey(px, py, pz)]
                        if group then
                            group.opacity = group.opacity + colorC[p].a - oldAlpha
                            group.fringe = (group.fringe or 0) + 1
                            ch.lodDirty = true
                            ch.lodPending = max(ch.lodPending, 70)
                        end
                        job.tinted = job.tinted + 1
                    else blocked = true end
                end
            end
            if blocked then break end -- Let queued GPU rebuilds drain before continuing.
            job.pointIndex = job.pointIndex + 1
            count = count + 1
        end
    end
    if explosionHead > #explosionJobs then explosionJobs, explosionHead = {}, 1 end
    Stats.explosionPending = #explosionJobs - explosionHead + 1
end

-- Recreate only batches that actually contain erased points. No full chunk
-- invalidation, no new traces and no recalculation of existing point positions.
local function rebuildImpactRange(range)
    if range.dead or range.chunk.removed then return end
    local ch = range.chunk
    local survivors = {}
    local erasedC = C.erased
    for i = range.first, range.last do
        local p = ch.points[i]
        if p and not erasedC[p] then survivors[#survivors + 1] = p end
    end
    local okDots, dots = pcall(makeDots, survivors)
    if not okDots or (dots and not meshValid(dots)) then
        destroy(okDots and dots or nil)
        noteMeshFailure(ch, "Impact dot batch failed: " .. tostring(dots))
        return
    end
    local okSquares, squares = pcall(makeSquares, survivors)
    if not okSquares or (squares and not meshValid(squares)) then
        destroy(dots); destroy(okSquares and squares or nil)
        noteMeshFailure(ch, "Impact square batch failed: " .. tostring(squares))
        return
    end
    local okLines, lines = pcall(makeLines, survivors)
    if not okLines or (lines and not meshValid(lines)) then
        destroy(dots); destroy(squares); destroy(okLines and lines or nil)
        noteMeshFailure(ch, "Impact line batch failed: " .. tostring(lines))
        return
    end
    local function swap(field, index, replacement)
        if index then
            local batch = ch[field]
            if batch then
                destroy(batch[index])
                batch[index] = replacement or false
            else
                destroy(replacement)
            end
        else
            destroy(replacement)
        end
    end
    swap("meshDots", range.dotIndex, dots)
    swap("meshSquares", range.squareIndex, squares)
    swap("meshLines", range.lineIndex, lines)
end

local function processImpactRebuilds()
    local started, rebuilt = SysTime(), 0
    while impactQueueHead <= #impactRebuildQueue and rebuilt < 2 and
        (rebuilt == 0 or SysTime() - started < 0.0012) do
        local range = impactRebuildQueue[impactQueueHead]
        impactRebuildQueue[impactQueueHead] = false
        impactQueueHead = impactQueueHead + 1
        if range and not range.dead then
            range.dirty = false
            rebuildImpactRange(range)
            rebuilt = rebuilt + 1
        end
    end
    if impactQueueHead > #impactRebuildQueue then
        impactRebuildQueue, impactQueueHead = {}, 1
    end
    Stats.impactPending = #impactRebuildQueue - impactQueueHead + 1
end

-- Mark only cached surface points near the actual impact plane. Existing
-- coarse and micro spatial hash buckets avoid walking all 500k cached points.
function Geometry.EraseImpact(pos, normal, radius)
    if not isvector(pos) or not isvector(normal) then return 0 end
    radius = Clamp(radius or 24, 0, 36)
    if radius <= 0 then return 0 end
    local nl = normal:Length()
    if nl < 1e-6 then return 0 end
    local nx, ny, nz = normal.x / nl, normal.y / nl, normal.z / nl
    local x, y, z = pos.x, pos.y, pos.z
    local r2, removed = radius * radius, 0
    local maxPerHit = 85
    local now = RealTime()
    local delay = BW.Settings.impact_rescan_delay:GetFloat()
    local erasedC, pxC, pyC, pzC, nxC, nyC, nzC, nxtC =
        C.erased, C.px, C.py, C.pz, C.nx, C.ny, C.nz, C.nxt
    for pass = 1, 2 do
        local cell = pass == 1 and bucketSize or 6
        local micro = pass == 2
        local x0, x1 = floor((x - radius) / cell), floor((x + radius) / cell)
        local y0, y1 = floor((y - radius) / cell), floor((y + radius) / cell)
        local z0, z1 = floor((z - radius) / cell), floor((z + radius) / cell)
        for bx = x0, x1 do
            for by = y0, y1 do
                for bz = z0, z1 do
                    local p = buckets[pointBucketKey(bx, by, bz, micro)]
                    while p do
                        if removed >= maxPerHit then break end
                        if not erasedC[p] and nxC[p] * nx + nyC[p] * ny + nzC[p] * nz > 0.80 then
                            local dx, dy, dz = pxC[p] - x, pyC[p] - y, pzC[p] - z
                            if abs(dx * nx + dy * ny + dz * nz) < 7 and dx * dx + dy * dy + dz * dz <= r2 then
                                if changeEraseState(p, true, now, delay) then
                                    removed = removed + 1
                                end
                            end
                        end
                        p = nxtC[p]
                    end
                    if removed >= maxPerHit then break end
                end
                if removed >= maxPerHit then break end
            end
            if removed >= maxPerHit then break end
        end
        if removed >= maxPerHit then break end
    end
    Stats.impactErased = (Stats.impactErased or 0) + removed
    return removed
end

local function refreshLOD(ch, now, lodRefresh)
    if ch.removed or not ch.lodDirty or now < (ch.retryAt or 0) then return false end
    if ch.repair then return false end
    if #ch.points < 12 then return false end
    if ch.meshLOD and (now - ch.lastLODBuild < lodRefresh or
        ch.lodPending < 70) then return false end
    local prof = BW.Profiler
    local begun = prof.Begin('mesh.lod_allocation')
    local ok, lod = pcall(buildLOD, ch)
    prof.Finish('mesh.lod_allocation', begun)
    if not ok or (lod and not meshValid(lod)) then
        destroy(lod)
        ch.retryAt = now + 1.5
        return false
    end
    local old = ch.meshLOD
    if lod and not ch.firstLODAt then ch.firstLODAt = now end
    ch.meshLOD = lod and {lod} or nil
    ch.lodDirty, ch.lodPending, ch.lastLODBuild = false, 0, now
    destroy(old)
    return true
end

-- Skip submitting meshes that are well behind the camera. A generous rear
-- hemisphere margin preserves peripheral and near-field geometry while
-- avoiding hundreds of unnecessary mesh draw calls on dense maps.
local REAR_KEEP2 = (chunkSize * 2.25)^2
local function inViewHemisphere(entry, ox, oy, oz, fx, fy, fz)
    if entry.d2 <= REAR_KEEP2 then return true end
    local ch = entry.chunk
    return (ch.cx - ox) * fx + (ch.cy - oy) * fy + (ch.cz - oz) * fz >= -entry.dist * 0.16
end
-- Meshes can be visible through walls, but meshes entirely outside the camera
-- cannot contribute pixels. Use a padded sphere, not just the chunk center:
-- 160 extra units cover every bead, shard and downward mesh filament.
local meshView = {}
local meshCullRadius = chunkSize * sqrt(3) * 0.5 + 160
local function prepareMeshView(angles, fov)
    if not angles or not fov or fov <= 0 or fov >= 179 then return nil end
    local aspect = ScrW() / max(ScrH(), 1)
    if render.GetViewSetup then
        local view = render.GetViewSetup()
        -- Preserve unusual camera projections rather than guessing bounds.
        if view and (view.ortho or view.offcenter) then return nil end
        if view and view.aspect and view.aspect > 0 then aspect = view.aspect end
        if view and view.fov and view.fov > fov and view.fov < 179 then fov = view.fov end
    end
    if aspect <= 0 then return nil end
    -- Source may supply either a 4:3 FOV or an aspect-adjusted FOV. Take the
    -- wider interpretation, with extra vertical coverage. This intentionally
    -- retains some off-screen chunks to avoid clipping at unusual FOVs/aspects.
    local horizontal = math.tan(math.rad(fov * 0.5)) * max(aspect / (4 / 3), 1)
    local vertical = horizontal / min(aspect, 4 / 3)
    local right, up = angles:Right(), angles:Up()
    meshView.rx, meshView.ry, meshView.rz = right.x, right.y, right.z
    meshView.ux, meshView.uy, meshView.uz = up.x, up.y, up.z
    meshView.horizontal, meshView.vertical = horizontal, vertical
    meshView.padX = meshCullRadius * sqrt(1 + horizontal * horizontal)
    meshView.padY = meshCullRadius * sqrt(1 + vertical * vertical)
    return meshView
end
local CULL_KEEP2 = meshCullRadius * meshCullRadius
local function meshInView(entry, ox, oy, oz, fx, fy, fz, view)
    if not view or entry.d2 <= CULL_KEEP2 then return true end
    local ch = entry.chunk
    local dx, dy, dz = ch.cx - ox, ch.cy - oy, ch.cz - oz
    local depth = dx * fx + dy * fy + dz * fz
    local side = abs(dx * view.rx + dy * view.ry + dz * view.rz)
    if side > depth * view.horizontal + view.padX then return false end
    local height = abs(dx * view.ux + dy * view.uy + dz * view.uz)
    return height <= depth * view.vertical + view.padY
end
-- Read these once per drawing pass rather than crossing into ConVar methods
-- for every chunk and every animated particle. Public FogAt refreshes too.
local viewNear, viewRange, fogStrength, fogNear, fogFar
local function refreshDistanceSettings()
    viewNear, viewRange = BW.Settings.near:GetFloat(), BW.Settings.range:GetFloat()
    fogStrength = BW.Settings.fog_strength:GetFloat()
    fogNear = BW.Settings.fog_start:GetFloat()
    fogFar = max(fogNear + 1, BW.Settings.fog_end:GetFloat())
end
local function alphaAt(distance)
    local near, range = viewNear, viewRange
    if distance >= range then return 0 end
    if distance <= near then return 1 end
    local t = (range - distance) / max(range - near, 1)
    return t * t * (3 - 2 * t)
end

-- World-distance darkening fog. The computed value is applied to the RGB
-- shader tint of the *cached IMesh material*, not merely to SetBlend().
-- No new traces, geometry builds or full-screen effects are required.
local function fogAt(distance)
    local strength = fogStrength
    if strength <= 0 then return 1 end
    local near = fogNear
    if distance <= near then return 1 end
    local far = fogFar
    local t = Clamp((distance - near) / (far - near), 0, 1)
    t = t * t * (3 - 2 * t)
    return 1 - strength * t
end
Geometry.FogAt = function(distance)
    refreshDistanceSettings()
    return fogAt(distance)
end

-- Reusable draw-call arguments (render.DrawSprite / DrawLine copy them).
local spriteColor = Color(255, 255, 255, 255)
local spriteColor2 = Color(255, 255, 255, 255)
local function tint(color, base, alpha)
    color.r, color.g, color.b, color.a = base.r, base.g, base.b, alpha
    return color
end
local spritePos, spritePos2 = Vector(0, 0, 0), Vector(0, 0, 0)

local hazeGroups, lastHazeRefresh, lastHazeChunkCount = {}, -10, -1
local lastVisibleOrigin, lastVisibleCount, lastVisibleRange, lastVisibleRevision = nil, -1, -1, -1
local function rebuildHazeGroups()
    local now = RealTime()
    if now - lastHazeRefresh < 3 and abs(#chunkList - lastHazeChunkCount) < 10 then return end
    lastHazeRefresh, lastHazeChunkCount = now, #chunkList
    hazeGroups = {}
    -- Connected dense areas, not one halo per chunk. Only draw areas with
    -- several chunks and enough points to form a real distant landmark.
    local candidates, lookup, visited = {}, {}, {}
    for _, ch in ipairs(chunkList) do
        if #ch.points >= 34 then
            candidates[#candidates + 1] = ch
            lookup[ch.id] = ch
        end
    end
    for i = 1, #candidates do
        local first = candidates[i]
        if not visited[first.id] then
            local queue, component = {first}, {}
            visited[first.id] = true
            local front = 1
            while front <= #queue and #component < 24 do
                local ch = queue[front]
                front = front + 1
                component[#component + 1] = ch
                for dx = -1, 1 do
                    for dy = -1, 1 do
                        for dz = -1, 1 do
                            if dx ~= 0 or dy ~= 0 or dz ~= 0 then
                                local n = lookup[cellKey(ch.gx + dx, ch.gy + dy, ch.gz + dz)]
                                if n and not visited[n.id] then
                                    visited[n.id] = true
                                    queue[#queue + 1] = n
                                end
                            end
                        end
                    end
                end
            end
            local samples, weight, sx, sy, sz = 0, 0, 0, 0, 0
            for _, ch in ipairs(component) do
                local count = #ch.points
                weight = weight + count
                samples = samples + count
                sx, sy, sz = sx + ch.hx, sy + ch.hy, sz + ch.hz
            end
            if #component >= 3 and weight >= 260 and samples > 0 then
                local center = Vector(sx / samples, sy / samples, sz / samples)
                local radiusSum = 0
                local sampleCount = 0
                for _, ch in ipairs(component) do
                    radiusSum = radiusSum + (ch.center:Distance(center) + 45) * #ch.points
                    sampleCount = sampleCount + #ch.points
                end
                local radius = Clamp((radiusSum / max(sampleCount, 1)) * 1.55, 260, 950)
                hazeGroups[#hazeGroups + 1] = {
                    center = center, radius = radius, weight = weight,
                    seed = hash(center.x * 0.019 + center.y * 0.011 + center.z * 0.005)
                }
            end
        end
    end
end

-- Star layout, sizes and pulse frequencies are deterministic. Only their
-- camera-relative position and brightness change during a frame.
local stars = {}
for i = 1, 104 do
    local u = hash(i * 13.17)
    local v = hash(i * 8.91 + 2.3)
    stars[i] = {
        x = cos(v * pi * 2) * (0.25 + 0.75 * hash(i * 5.7)),
        y = sin(v * pi * 2) * (0.25 + 0.75 * hash(i * 7.1)),
        z = 0.58 + 0.52 * u,
        frequency = 0.33 + hash(i) * 0.7,
        size = 7 + hash(i * 3.1) * 12,
        color = Color(255, 255, 255, 255)
    }
end
function Geometry.DrawStars(origin)
    render.SetMaterial(pointMaterial)
    local time = RealTime()
    local radius = min(BW.Settings.range:GetFloat() * 0.95, 5200)
    local ox, oy, oz = origin.x, origin.y, origin.z
    local spread = radius * 0.9
    for i = 1, 104 do
        local star = stars[i]
        local flicker = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * star.frequency + i * 0.73))
        star.color.a = 26 + 46 * flicker
        render.DrawSprite(setv(spritePos, ox + star.x * spread, oy + star.y * spread, oz + radius * star.z),
            star.size, star.size, star.color)
    end
end
local function sortVisibleFarFirst(a, b) return a.d2 > b.d2 end
function Geometry.Draw(origin, forward, angles, fov)
    local intensity = BW.Settings.intensity:GetFloat()
    if intensity <= 0 then return end
    refreshDistanceSettings()
    local profile = BW.Profiler
    local profileTotal = profile.Begin('geometry.draw_total')
    local profileVisible = profile.Begin('geometry.visible_list')
    local now = RealTime()
    local range = viewRange
    local range2 = (range + chunkSize * 0.9) ^ 2
    local ox, oy, oz = origin.x, origin.y, origin.z
    local fx, fy, fz = forward.x, forward.y, forward.z
    local needsList = not lastVisibleOrigin or lastVisibleOrigin:DistToSqr(origin) > 72*72 or
        lastVisibleCount ~= #chunkList or lastVisibleRange ~= range or lastVisibleRevision ~= chunkRevision
    if needsList then
        local count = 0
        for i = 1, #chunkList do
            local ch = chunkList[i]
            local d2 = chunkD2(ch, ox, oy, oz)
            if d2 < range2 then
                count = count + 1
                local entry = visible[count]
                if not entry then entry = {}; visible[count] = entry end
                entry.chunk, entry.d2 = ch, d2
            end
        end
        for i = #visible, count + 1, -1 do visible[i] = nil end
        table.sort(visible, sortVisibleFarFirst)
        lastVisibleOrigin = Vector(ox, oy, oz)
        lastVisibleCount, lastVisibleRange, lastVisibleRevision = #chunkList, range, chunkRevision
    else
        for i = 1, #visible do
            local entry = visible[i]
            entry.d2 = chunkD2(entry.chunk, ox, oy, oz)
        end
    end
    for i = 1, #visible do
        local entry = visible[i]
        entry.dist = sqrt(entry.d2)
    end
    profile.Finish('geometry.visible_list', profileVisible)
    local profileBuild = profile.Begin('geometry.mesh_rebuild')
    Stats.meshPointWork = 0
    local beginTime, done, lodDone = SysTime(), 0, 0
    local budget = max(0, BW.Settings.build_ms:GetFloat()) * 0.001
    local limit = BW.Settings.builds:GetInt()
    local lodStartForWork = BW.Settings.lod_start:GetFloat()
    local batchSize = Clamp(BW.Settings.mesh_batch:GetInt(), 64, 512)
    local lodRefresh = BW.Settings.lod_refresh:GetFloat()
    -- Nearby batches are most important, but reserve a portion of the budget
    -- for inexpensive distant LOD refreshes. A populated far chunk need not
    -- reconstruct its detailed mesh until the player approaches it.
    local nearbyDeadline = beginTime + budget * 0.70
    local nearWork2 = (lodStartForWork + 350)^2
    -- `limit` is measured in full-batch units of work. A chunk that only
    -- appends a few points costs a fraction of a unit, so many small
    -- updates no longer starve chunks with large backlogs.
    local work = 0
    for i = #visible, 1, -1 do
        if work >= limit or SysTime() >= nearbyDeadline then break end
        local entry = visible[i]
        if entry.d2 < nearWork2 and entry.chunk.dirty then
            local built, count = appendChunk(entry.chunk, now, batchSize)
            if built then done = done + 1; work = work + max(0.25, count / batchSize) end
        end
    end
    local lodWork2 = (lodStartForWork - 250)^2
    for i = 1, #visible do
        if work >= limit or SysTime() - beginTime >= budget then break end
        local entry = visible[i]
        if entry.d2 >= lodWork2 and refreshLOD(entry.chunk, now, lodRefresh) then
            done = done + 1
            work = work + 0.5
            lodDone = lodDone + 1
        end
    end
    -- Fill remaining budget using any visible chunk. This is important during
    -- initial population and when a player rapidly approaches distant geometry.
    for i = #visible, 1, -1 do
        if work >= limit or SysTime() - beginTime >= budget then break end
        local ch = visible[i].chunk
        if ch.dirty then
            local built, count = appendChunk(ch, now, batchSize)
            if built then done = done + 1; work = work + max(0.25, count / batchSize) end
        end
    end
    Stats.visibleChunks = #visible
    Stats.rebuilds = done
    Stats.lodRefreshes = lodDone
    Stats.buildMs = (SysTime() - beginTime) * 1000
    local backlog = 0
    for i = 1, #visible do
        local ch = visible[i].chunk
        local missing = #ch.points - ch.built
        if missing > 0 then backlog = backlog + missing end
    end
    Stats.meshBacklog = backlog
    profile.Finish('geometry.mesh_rebuild', profileBuild)
    -- Rebuild at most two affected 384-point batches per frame. This keeps
    -- bullet erasure independent of cache size and standard scan timing.
    local impactStart = profile.Begin('geometry.impact_rebuild')
    processExplosionJobs()
    processImpactRebuilds()
    profile.Finish('geometry.impact_rebuild', impactStart)
    local profileDraw = profile.Begin('geometry.draw_batches')
    Stats.meshDrawCalls = 0
    local lodStart = BW.Settings.lod_start and BW.Settings.lod_start:GetFloat() or 2300
    local lodTransition = 1500
    local faces, edges = BW.Settings.faces:GetBool(), BW.Settings.edges:GetBool()
    local fadeSeconds = max(BW.Settings.chunk_fade:GetFloat(), 0.01)
    local meshCamera = prepareMeshView(angles, fov)
    local culled = 0
    for i = 1, #visible do
        local entry = visible[i]
        if inViewHemisphere(entry, ox, oy, oz, fx, fy, fz) and meshInView(entry, ox, oy, oz, fx, fy, fz, meshCamera) then
            local distance = entry.dist
            local fog = fogAt(max(distance - chunkSize * 0.25, 0))
            local strength = alphaAt(max(distance - chunkSize * 0.45, 0)) * intensity
            if strength > 0.003 then
                local ch = entry.chunk
                local lodValid = validBatch(ch.meshLOD)
                if ch.meshLOD and not lodValid then
                    destroy(ch.meshLOD)
                    ch.meshLOD = nil
                    ch.lodDirty, ch.lodPending, ch.lastLODBuild = true, 70, -100
                end
                local lodT = Clamp((distance - (lodStart - 240)) / lodTransition, 0, 1)
                local appearance = ch.firstMeshAt or ch.firstLODAt
                local reveal = appearance and Clamp((now - appearance) / fadeSeconds, 0, 1) or 0
                reveal = reveal * reveal * (3 - 2 * reveal)
                local lodIntro = ch.firstLODAt and Clamp((now - ch.firstLODAt) / fadeSeconds, 0, 1) or 0
                -- Transfer weight only as the destination LOD is ready to draw.
                -- Otherwise the detail mesh would suddenly darken during LOD build.
                local lodBlend = lodValid and lodT * lodT * (3 - 2 * lodT) * lodIntro or 0
                strength = strength * reveal
                local dotsValid = validBatch(ch.meshDots)
                if ch.meshDots and not dotsValid and not emptyBatch(ch.meshDots) then
                    destroy(ch.meshDots)
                    ch.meshDots = nil
                    noteMeshFailure(ch, "Detail mesh invalidated")
                end
                if faces and dotsValid and lodBlend < 0.999 then
                    local detailBlend = 0.74 + 0.14 * Clamp(1 - lodBlend, 0, 1)
                    useFogMeshMaterial(meshPointMaterial,
                        strength * detailBlend * (1 - lodBlend * 0.92), fog)
                    drawBatch(ch, "meshDots")
                end
                local squaresValid = validBatch(ch.meshSquares)
                if ch.meshSquares and not squaresValid and not emptyBatch(ch.meshSquares) then
                    destroy(ch.meshSquares)
                    ch.meshSquares = nil
                    noteMeshFailure(ch, "Square mesh invalidated")
                end
                if faces and squaresValid and lodBlend < 0.999 then
                    useFogMeshMaterial(meshSquareMaterial,
                        strength * 0.72 * (1 - lodBlend * 0.88), fog)
                    drawBatch(ch, "meshSquares")
                end
                if faces and lodValid and lodBlend > 0.001 then
                    useFogMeshMaterial(meshPointMaterial, strength * 0.76 * lodBlend, fog)
                    drawBatch(ch, "meshLOD")
                end
                local linesValid = validBatch(ch.meshLines)
                if ch.meshLines and not linesValid and not emptyBatch(ch.meshLines) then
                    destroy(ch.meshLines)
                    ch.meshLines = nil
                    noteMeshFailure(ch, "Line mesh invalidated")
                end
                if edges and linesValid and lodBlend < 0.999 then
                    useFogMeshMaterial(meshLineMaterial,
                        strength * 0.42 * (1 - lodBlend * 0.84), fog)
                    drawBatch(ch, "meshLines")
                end
            end
        else
            culled = culled + 1
        end
    end
    Stats.culledChunks = culled
    profile.Finish('geometry.draw_batches', profileDraw)
    render.SetBlend(1)
    local profileHaze = profile.Begin('geometry.haze')
    if BW.Settings.haze and BW.Settings.haze:GetBool() then
        rebuildHazeGroups()
        render.SetMaterial(hazeMaterial)
        local fadeStart = BW.Settings.haze_start and BW.Settings.haze_start:GetFloat() or 2800
        local farEnd = range * 0.95
        local pal = currentPalette()
        for _, group in ipairs(hazeGroups) do
            local dist = group.center:Distance(origin)
            if dist > fadeStart and dist < farEnd then
                local farFade = alphaAt(dist) * fogAt(dist)
                local inFade = Clamp((dist - fadeStart) / 1000, 0, 1)
                local alpha = min(24, 7 + sqrt(group.weight) * 0.55) * inFade * farFade
                if alpha > 1.2 then
                    local r = group.radius
                    local center = group.center
                    -- A few low-opacity overlapping Gaussian lobes, always camera-facing.
                    -- No hard edges, circular masks, or quadrant-centered placement.
                    render.DrawSprite(center, r * 1.65, r * 1.65, tint(spriteColor, pal.world_cyan, alpha))
                    render.DrawSprite(setv(spritePos, center.x + sin(group.seed * 37) * r * 0.25,
                        center.y + cos(group.seed * 29) * r * 0.2, center.z + r * 0.09),
                        r * 1.1, r * 1.1, tint(spriteColor2, pal.world_dark, alpha * 0.58))
                end
            end
        end
    end
    render.SetBlend(1)
    profile.Finish('geometry.haze', profileHaze)
    profile.Finish('geometry.draw_total', profileTotal)
end
-- Fading cache-eviction ghosts are a bounded list of detached GPU meshes.
-- They are never rescanned, never rebuilt, and do not count toward the point
-- cache; all point hash cleanup proceeds independently in maintainEvictions().
local function drawGhostBatch(ghost, field, mat, opacity, fog)
    if opacity <= 0.002 then return end
    local batch = ghost[field]
    if not validBatch(batch) then return end
    useFogMeshMaterial(mat, opacity, fog)
    if type(batch) ~= 'table' or batch.IsValid then batch = {batch} end
    for _, part in pairs(batch) do
        if meshValid(part) then pcall(part.Draw, part) end
    end
end
function Geometry.DrawFadingChunks(origin, forward)
    if #fadingChunks == 0 then return end
    refreshDistanceSettings()
    local now = RealTime()
    local intensity = BW.Settings.intensity:GetFloat()
    local lodStart = BW.Settings.lod_start:GetFloat()
    local cleanupDeadline = SysTime() + 0.00018
    local cleanupMeshes = 0
    local fields = meshFields
    for i = #fadingChunks, 1, -1 do
        local ghost = fadingChunks[i]
        local elapsed = now - ghost.start
        if elapsed < ghost.duration and intensity > 0 then
            local d2 = ghost.center:DistToSqr(origin)
            local distance = sqrt(d2)
            local v = ghost.center - origin
            if distance < viewRange and
                (distance < chunkSize * 2.25 or v:Dot(forward) >= -distance * 0.16) then
                local t = Clamp(elapsed / max(ghost.duration, 0.01), 0, 1)
                local fade = 1 - t * t * (3 - 2 * t)
                local fog = fogAt(max(distance - chunkSize * 0.25, 0))
                local strength = alphaAt(max(distance - chunkSize * 0.45, 0)) * intensity * fade
                local lodT = Clamp((distance - (lodStart - 240)) / 1500, 0, 1)
                local lodBlend = validBatch(ghost.meshLOD) and lodT * lodT * (3 - 2 * lodT) or 0
                drawGhostBatch(ghost, 'meshDots', meshPointMaterial, strength * 0.82 * (1 - lodBlend), fog)
                drawGhostBatch(ghost, 'meshSquares', meshSquareMaterial, strength * 0.70 * (1 - lodBlend), fog)
                drawGhostBatch(ghost, 'meshLOD', meshPointMaterial, strength * 0.74 * lodBlend, fog)
                drawGhostBatch(ghost, 'meshLines', meshLineMaterial, strength * 0.40 * (1 - lodBlend), fog)
            end
        else
            -- Destroy at most a few retained IMesh handles each frame. A
            -- single unbounded :Destroy() burst would recreate old hitches.
            if cleanupMeshes == 0 then cleanupDeadline = SysTime() + 0.00025 end
            while cleanupMeshes < 8 and SysTime() < cleanupDeadline do
                local field = fields[ghost.field]
                if not field then
                    table.remove(fadingChunks, i)
                    break
                end
                local batch = ghost[field]
                if batch then
                    if type(batch) ~= 'table' or batch.IsValid then batch = {batch}; ghost[field] = batch end
                    local item = batch[ghost.mesh]
                    if item then destroy(item); batch[ghost.mesh] = false end
                    ghost.mesh = ghost.mesh + 1
                    cleanupMeshes = cleanupMeshes + 1
                    if ghost.mesh > #batch then
                        ghost[field] = nil
                        ghost.field = ghost.field + 1
                        ghost.mesh = 1
                    end
                else
                    ghost.field = ghost.field + 1
                    ghost.mesh = 1
                end
            end
        end
    end
    render.SetBlend(1)
end

local animatedCuts = {0.18, 0.38, 0.60, 0.82, 1.00}
local animatedFades = {1.0, 0.68, 0.36, 0.14, 0.04}
function Geometry.DrawAnimated(origin, forward)
    local limit = BW.Settings.dynamic:GetInt()
    if limit <= 0 then return end
    refreshDistanceSettings()
    local now = RealTime()
    local shown = 0
    local near = viewNear
    local near2 = near * near
    local farRange2 = (viewRange * 0.94) ^ 2
    local sway = BW.Settings.sway:GetBool()
    local lodStart = BW.Settings.lod_start and BW.Settings.lod_start:GetFloat() or 2300
    local pal = currentPalette()
    local ox, oy, oz = origin.x, origin.y, origin.z
    local fx, fy, fz = forward.x, forward.y, forward.z
    local c = C
    local pxC, pyC, pzC, bornC, erasedC, kindC = c.px, c.py, c.pz, c.born, c.erased, c.kind
    local sizeC, colorC, seedC, warpC, swayC, lineAnimC, edgeC = c.size, c.color, c.seed, c.warp, c.sway, c.lineAnim, c.edge
    local DrawSprite, DrawLine, SetMaterial = render.DrawSprite, render.DrawLine, render.SetMaterial
    local activeMaterial = pointMaterial
    SetMaterial(pointMaterial)
    for i = #visible, 1, -1 do
        if shown >= limit then break end
        local entry = visible[i]
        local ch = entry.chunk
        local d2 = entry.d2
        if d2 < farRange2 and shown < limit and inViewHemisphere(entry, ox, oy, oz, fx, fy, fz) then
            local chunkDistance = entry.dist
            local distanceOpacity = alphaAt(chunkDistance) * fogAt(chunkDistance)
            local distFactor = distanceOpacity * (1 - Clamp((chunkDistance - lodStart) / 650, 0, 1))
            local fresh = ch.fresh
            -- Insertion order is chronological. Once the newest point has
            -- finished fading, the entire transient list is obsolete. Drop
            -- it in O(1), even if mesh building was paused for a long time.
            -- Newly discovered points append to the replacement array.
            if #fresh > 0 and now - bornC[fresh[#fresh]] >= 1.3 then
                fresh = {}
                ch.fresh = fresh
            end
            if #fresh > 0 and activeMaterial ~= pointMaterial then
                SetMaterial(pointMaterial); activeMaterial = pointMaterial
            end
            for j = max(1, #fresh - 240), #fresh do
                if shown >= limit then break end
                local p = fresh[j]
                local age = now - bornC[p]
                if not erasedC[p] and age < 1.3 and kindC[p] ~= 7 then
                    local opacity = Clamp(age / 0.42, 0, 1) * distanceOpacity
                    local size = sizeC[p] * 0.82
                    local col = colorC[p]
                    DrawSprite(setv(spritePos, pxC[p], pyC[p], pzC[p]), size, size,
                        tint(spriteColor, col, col.a * opacity * 0.84))
                    shown = shown + 1
                end
            end
            if sway then
                local animated = ch.animated
                for j = 1, #animated do
                    if shown >= limit then break end
                    local p = animated[j]
                    if not erasedC[p] then
                        local seed = seedC[p]
                        local phase = now * (0.32 + seed * 0.27) + seed * 61
                        local warp = warpC[p]
                        local wobble = (warp and 1.0 or 0.28) * swayC[p]
                        local wx, wy, wz = sin(phase) * wobble, cos(phase * 0.67) * wobble, sin(phase * 0.83) * wobble
                        local col = colorC[p]
                        if lineAnimC[p] then
                            local pulse = 0.5 + 0.5 * sin(phase * 0.65 + seed * 13)
                            if pulse > 0.82 then
                                local flicker = 0.55 + 0.45 * sin(phase * 2.3)
                                local stretch = 0.35 + 0.95 * (0.5 + 0.5 * sin(phase * 0.8 + seed * 17))
                                if activeMaterial ~= lineMaterial then
                                    SetMaterial(lineMaterial); activeMaterial = lineMaterial
                                end
                                local tx, ty, tz = pxC[p] + wx, pyC[p] + wy, pzC[p] + wz
                                local length = (6 + sizeC[p] * 6.8) * stretch * 2.35
                                local a = col.a * 0.34 * distFactor * flicker
                                local base = edgeC[p] and pal.world_cyan or pal.world_dark
                                local previousZ = tz
                                for idx = 1, #animatedCuts do
                                    local nextZ = tz - length * animatedCuts[idx]
                                    DrawLine(setv(spritePos, tx, ty, previousZ), setv(spritePos2, tx, ty, nextZ),
                                        tint(spriteColor, base, a * animatedFades[idx]), false)
                                    previousZ = nextZ
                                end
                                shown = shown + 1
                            end
                        else
                            local alpha = col.a * (warp and 0.17 or 0.09) * distFactor * (0.8 + 0.2 * sin(phase * 3.2))
                            local size = sizeC[p] * (warp and 1.06 or 0.88)
                            if activeMaterial ~= pointMaterial then
                                SetMaterial(pointMaterial); activeMaterial = pointMaterial
                            end
                            DrawSprite(setv(spritePos, pxC[p] + wx, pyC[p] + wy, pzC[p] + wz), size, size,
                                tint(spriteColor, col, alpha))
                            shown = shown + 1
                        end
                    end
                end
            end
            if d2 > near2 and #ch.points > 0 and shown < limit and hash(ch.cx * 0.013 + ch.cy * 0.017) > 0.85 then
                local idx = 1 + floor(hash(ch.cx * 0.013 + ch.cy * 0.017 + now * 0.07) * max(#ch.points - 1, 1))
                local p = ch.points[idx]
                if p and not erasedC[p] then
                    local glowAlpha = (34 + 70 * alphaAt(chunkDistance)) * fogAt(chunkDistance)
                    local size = sizeC[p] * (8.5 + chunkDistance / 620)
                    if activeMaterial ~= pointMaterial then
                        SetMaterial(pointMaterial); activeMaterial = pointMaterial
                    end
                    DrawSprite(setv(spritePos, pxC[p], pyC[p], pzC[p]), size, size,
                        tint(spriteColor, pal.world_glow, glowAlpha))
                    shown = shown + 1
                end
            end
        end
    end
end

-- Per-camera gaze streaks: only a bounded reservoir of EXISTING geometry
-- points is projected into the active view. Streaks become longer away from
-- the reticle and approach zero length at the center. No persistent geometry,
-- new collision traces, screen-space noise texture, or IMesh rebuilds.
function Geometry.DrawPeripheralTrails(origin, angles, fov)
    local strength = BW.Settings.peripheral_trails:GetFloat()
    local maxTrails = BW.Settings.trail_max:GetInt()
    local opacity = BW.Settings.trail_opacity:GetFloat()
    if strength <= 0.001 or maxTrails <= 0 or opacity <= 0.001 then
        Stats.peripheralTrails, Stats.trailCandidates = 0, 0
        return
    end
    refreshDistanceSettings()
    local profile = BW.Profiler
    local started = profile.Begin('geometry.peripheral_trails')
    local forward, right, up = angles:Forward(), angles:Right(), angles:Up()
    local fx, fy, fz = forward.x, forward.y, forward.z
    local rx, ry, rz = right.x, right.y, right.z
    local ux, uy, uz = up.x, up.y, up.z
    local ox, oy, oz = origin.x, origin.y, origin.z
    local w = ScrW()
    -- Normalize against the real screen rectangle so streak length grows
    -- evenly toward every edge of a widescreen display.
    local view = BW.View
    local hscale, vscale = Geometry.ScreenTangents(fov, view and view.fov == fov and view.fovScaled)
    local pal = currentPalette()
    local drawn, projected = 0, 0
    local now = RealTime()
    local fadeSeconds = max(BW.Settings.chunk_fade:GetFloat(), 0.01)
    local c = C
    local pxC, pyC, pzC, erasedC = c.px, c.py, c.pz, c.erased
    local DrawLine = render.DrawLine
    render.SetMaterial(lineMaterial)
    -- Iterate closest-first, spaced across chunks to prevent a single wall
    -- from consuming every available trail in the frame.
    for i = #visible, 1, -1 do
        if drawn >= maxTrails then break end
        local entry = visible[i]
        local ch = entry.chunk
        if ch.trails and inViewHemisphere(entry, ox, oy, oz, fx, fy, fz) then
            local chunkDistance = entry.dist
            local fade = alphaAt(chunkDistance) * fogAt(chunkDistance)
            local appearance = ch.firstMeshAt or ch.firstLODAt
            local reveal = appearance and Clamp((now - appearance) / fadeSeconds, 0, 1) or 0
            -- This exact same threshold can reject the entire chunk first.
            if fade * reveal > 0.025 then
                local candidates = ch.trails
                local step = max(1, math.ceil(#candidates / 12))
                -- Keep the chosen streak anchors stable per chunk so they do not pulse
                -- or shimmer as the player stands still.
                local start = 1 + (abs(ch.gx * 3 + ch.gy * 5 + ch.gz * 7) % step)
                for j = start, #candidates, step do
                    if drawn >= maxTrails then break end
                    local p = candidates[j]
                    if not erasedC[p] then
                        projected = projected + 1
                        local px, py, pz = pxC[p], pyC[p], pzC[p]
                        local dx, dy, dz = px - ox, py - oy, pz - oz
                        local depth = dx * fx + dy * fy + dz * fz
                        if depth > 90 then
                            local x = (dx * rx + dy * ry + dz * rz) / max(depth * hscale, 1)
                            local y = (dx * ux + dy * uy + dz * uz) / max(depth * vscale, 1)
                            local radial = max(abs(x), abs(y))
                            if radial > 0.24 and radial < 1.09 then
                                local t = Clamp((radial - 0.24) / 0.76, 0, 1)
                                local weight = t * t
                                local px_ = min(74, (3 + weight * 58) * strength)
                                local size = depth * hscale * 2 * px_ / max(w, 1)
                                -- writeZ=false preserves alpha. Lines still ignore
                                -- depth because BLACKWALL draws its own scene.
                                local alpha = floor(min(158, (18 + 116 * weight) * fade * reveal * strength) * opacity)
                                if alpha > 1 then
                                    -- These streaks are ALWAYS cyan, never near-white.
                                    DrawLine(setv(spritePos, px, py, pz), setv(spritePos2, px, py, pz - size),
                                        tint(spriteColor, pal.world_cyan, alpha), false)
                                    drawn = drawn + 1
                                end
                            end
                        end
                    end -- not erased
                end
            end -- chunk can contribute a visible trail
        end
    end
    Stats.peripheralTrails = drawn
    Stats.trailCandidates = projected
    profile.Finish('geometry.peripheral_trails', started)
end

-- Rare world-anchored bursts. Fragments displace and split for fractions of a
-- second, then return to their cached positions; the underlying cloud is never
-- mutated. This is deliberately independent of camera direction and costs no
-- new collision traces or mesh rebuilds.
function Geometry.DrawCorruption(origin)
    local setting = BW.Settings.world_corruption
    local intensity = setting and setting:GetFloat() or 0
    if intensity < 0.01 then return end
    refreshDistanceSettings()
    local now = RealTime()
    local maxChunks, maxSprites = 7, 110
    local active, used = 0, 0
    local lodStart = BW.Settings.lod_start:GetFloat()
    local maxDistance = min(lodStart + 300, viewRange - 280)
    local pal = currentPalette()
    local c = C
    local pxC, pyC, pzC, erasedC, seedC, sizeC, structuralC = c.px, c.py, c.pz, c.erased, c.seed, c.size, c.structural
    local DrawSprite = render.DrawSprite
    render.SetMaterial(pointMaterial)
    for i = #visible, 1, -1 do
        if active >= maxChunks or used >= maxSprites then break end
        local entry = visible[i]
        local ch = entry.chunk
        if ch.corruption and #ch.corruption > 0 and not ch.removed then
            local distance = entry.dist
            if distance < maxDistance then
                local seed = hash(ch.cx * 0.013 + ch.cy * 0.017 + ch.cz * 0.027)
                local cycle = now / 4.3 + seed
                local epoch = floor(cycle)
                local phase = cycle - epoch
                local chance = hash(epoch * 11.713 + seed * 51.29)
                if chance > 0.855 and phase < 0.19 then
                    local pulse = sin(pi * (phase / 0.19))
                    local fade = alphaAt(distance) * fogAt(distance) * intensity * pulse
                    local shx = (seed > 0.5 and 1 or -1) * (6 + seed * 21) * fade
                    local shy = (seed > 0.33 and -1 or 1) * (3 + seed * 9) * fade
                    local shz = (2 + seed * 13) * fade
                    active = active + 1
                    local list = ch.corruption
                    for j = 1, #list do
                        if used >= maxSprites then break end
                        local p = list[j]
                        local f = hash(seedC[p] * 31.71 + epoch * 7.3)
                        if not erasedC[p] and f > 0.24 then
                            local spread = 0.50 + f * 0.68
                            local px, py, pz = pxC[p], pyC[p], pzC[p]
                            local size = sizeC[p]
                            local baseAlpha = (structuralC[p] and 78 or 62) * fade
                            local col = f > 0.91 and tint(spriteColor, pal.entity_bright, 38 * fade) or
                                tint(spriteColor, pal.world_cyan, baseAlpha)
                            DrawSprite(setv(spritePos, px + shx * spread, py + shy * spread, pz + shz * spread),
                                size * (1.4 + f * 2.0), size * (0.85 + f), col)
                            if f > 0.78 then
                                DrawSprite(setv(spritePos, px, py, pz), size * 0.72, size * 0.72,
                                    tint(spriteColor, pal.world_glow, 24 * fade))
                            end
                            if f > 0.85 then
                                local back = spread * 0.42
                                DrawSprite(setv(spritePos, px - shx * back, py - shy * back, pz - shz * back),
                                    size * 0.9, size * 0.9, tint(spriteColor, pal.corruption_blue, 32 * fade))
                            end
                            used = used + 1
                        end
                    end
                end
            end
        end
    end
end
