-- BLACKWALL v0.9.4: server-observed bullet impacts, NPC tracers only.
-- All obsolete EntityEmitSound / clientside guessed-trace hooks removed.
local BW = BLACKWALL
local function currentPalette()
    return BW.GetPalette and BW.GetPalette() or BW.Palette
end
local FX = {tracers = {}, impacts = {}, debris = {}, received = 0}
BW.FX = FX
local dot = Material("blackwall/point.png", "smooth nocull ignorez")
local haze = Material("blackwall/haze.png", "smooth nocull ignorez")
local beam = CreateMaterial("blackwall/fx_lines_v09", "UnlitGeneric", {
    ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1",
    ["$translucent"] = "1", ["$ignorez"] = "1", ["$nocull"] = "1"
})
local UP = Vector(0,0,1)
local SIDE = Vector(0,1,0)
local GRAVITY = Vector(0, 0, -275)
local MAX_DEBRIS = 160

-- render.DrawSprite can use the engine's implicit view orientation, which need
-- not match BLACKWALL's replacement camera during RenderScene. Use the same
-- explicit, camera-facing quad normal as the NPC haze for impact flashes.
-- Calculate the normal at draw time so it follows changes in viewing angle.
local function impactFacing(pos, viewOrigin)
    local normal = viewOrigin - pos
    if normal:LengthSqr() < 0.01 then normal = Vector(0, 0, 1) end
    normal:Normalize()
    return normal
end

-- Deterministic local noise. Never reseed Lua's global math.random state.
local function noise(seed)
    local value = math.sin(seed * 12.9898 + 78.233) * 43758.5453
    return value - math.floor(value)
end

local function launchDebris(pos, normal, hostile, flesh, stamp)
    local count = math.Clamp(BW.Settings.impact_particles:GetInt(), 0, 24)
    if count == 0 then return end
    local axis = normal:Cross(UP)
    if axis:LengthSqr() < 0.01 then axis = normal:Cross(SIDE) end
    axis:Normalize()
    local tangent = normal:Cross(axis):GetNormalized()
    local pal = currentPalette()
    local base = (hostile or flesh) and pal.impact_hostile or pal.impact_friendly
    local seed = pos.x * 0.71 + pos.y * 0.31 + pos.z * 0.13 + stamp * 73
    for i = 1, count do
        local a = noise(seed + i * 7.13) * math.pi * 2
        local spread = 0.52 + noise(seed + i * 13.41) * 0.55
        local thrust = 0.38 + noise(seed + i * 3.91) * 0.52
        local dir = (axis * math.cos(a) + tangent * math.sin(a)) * spread + normal * thrust
        dir:Normalize()
        local speed = 105 + noise(seed + i * 19.07) * 180
        local life = 0.32 + noise(seed + i * 29.17) * 0.37
        local location = pos + normal * (2.5 + noise(seed + i * 5.19) * 3)
        FX.debris[#FX.debris + 1] = {
            pos = location, prev = location, velocity = dir * speed,
            start = stamp, last = stamp, life = life, size = 1.4 + noise(seed + i * 21.31) * 1.4,
            r = base.r, g = base.g, b = base.b
        }
    end
    -- Bound the total simulated and rendered debris independently of fire rate.
    while #FX.debris > MAX_DEBRIS do table.remove(FX.debris, 1) end
end
function FX.Reset()
    FX.tracers = {}
    FX.impacts = {}
    FX.debris = {}
    FX.received = 0
end
function FX.Receive(src, dest, normal, hit, flesh, shooter)
    if not isvector(dest) then return end
    local localShot = IsValid(shooter) and shooter == LocalPlayer()
    local hostile = IsValid(shooter) and shooter ~= LocalPlayer()
    FX.received = FX.received + 1
    local now = RealTime()
    if hostile and isvector(src) and src ~= vector_origin and src:DistToSqr(dest) > 1 then
        FX.tracers[#FX.tracers + 1] = {src = src, dest = dest, start = now, life = 0.30, flesh = flesh, hostile = true}
    end
    if hit then
        local face = isvector(normal) and normal:GetNormalized() or UP
        if face:LengthSqr() < 0.001 then face = UP end
        FX.impacts[#FX.impacts + 1] = {pos = dest, normal = face,
            start = now, life = flesh and 0.55 or 0.42, flesh = flesh, hostile = hostile,
            seed = math.sin(dest.x * 0.037 + dest.y * 0.011 + dest.z * 0.027)}
        launchDebris(dest, face, hostile, flesh, now)
        if not flesh and BW.Settings.impact_erase:GetBool() and BW.Geometry and BW.Geometry.EraseImpact then
            BW.Geometry.EraseImpact(dest, face, BW.Settings.impact_erase_radius:GetFloat())
        end
    end
    if #FX.tracers > 100 then table.remove(FX.tracers, 1) end
    if #FX.impacts > 100 then table.remove(FX.impacts, 1) end
end

net.Receive("blackwall_bullet_v09", function()
    local shooter = net.ReadEntity()
    local src = net.ReadVector()
    local dst = net.ReadVector()
    local normal = net.ReadVector()
    local hit = net.ReadBool()
    local flesh = net.ReadBool()
    if not BW.IsEnabled() or not BW.Settings.tracers:GetBool() then return end
    FX.Receive(src, dst, normal, hit, flesh, shooter)
end)

-- Explosion geometry is clientsided and affects only BLACKWALL's cached
-- particle meshes. The server only broadcasts actual event positions.
net.Receive("blackwall_explosion_v1028", function()
    local pos = net.ReadVector()
    if not BW.IsEnabled() or not BW.Settings.explosion_erase:GetBool() or not BW.Geometry then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or pos:DistToSqr(ply:EyePos()) > (BW.Settings.range:GetFloat() + 500)^2 then return end
    BW.Geometry.Explode(pos, BW.Settings.explosion_radius:GetFloat(), BW.Settings.explosion_fringe:GetFloat())
end)

-- Test the explosion effect without spawning a grenade or applying damage.
concommand.Add("blackwall_explosion_test", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not BW.IsEnabled() then return end
    local origin = ply:GetShootPos()
    local tr = util.TraceLine({start = origin, endpos = origin + ply:GetAimVector() * 5000,
        filter = ply, mask = MASK_SHOT})
    if not tr.Hit or tr.HitSky then
        print("[BLACKWALL] Aim at scanned world geometry to test an explosion.")
        return
    end
    local ok = BW.Geometry.Explode(tr.HitPos, BW.Settings.explosion_radius:GetFloat(),
        BW.Settings.explosion_fringe:GetFloat())
    print(ok and "[BLACKWALL] Explosion surface test queued." or
        "[BLACKWALL] No cached geometry here, or explosion queue is full.")
end)

-- Local visual test. Distinct from the gunfire integration; does not touch damage.
concommand.Add("blackwall_fx_test", function()
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local origin = ply:GetShootPos()
    local tr = util.TraceLine({start = origin, endpos = origin + ply:GetAimVector() * 4000,
        filter = ply, mask = MASK_SHOT})
    FX.Receive(origin, tr.Hit and tr.HitPos or origin + ply:GetAimVector()*1400,
        tr.HitNormal or UP, tr.Hit, IsValid(tr.Entity) and (tr.Entity:IsPlayer() or tr.Entity:IsNPC()), ply)
    print("[BLACKWALL] FX test emitted. Local tests now produce impacts only; NPC/server events still produce tracers.")
end)

local function prune(t)
    for i = #FX.tracers, 1, -1 do
        if t - FX.tracers[i].start >= FX.tracers[i].life then table.remove(FX.tracers, i) end
    end
    for i = #FX.impacts, 1, -1 do
        if t - FX.impacts[i].start >= FX.impacts[i].life then table.remove(FX.impacts, i) end
    end
end
function FX.Draw(viewOrigin)
    if not BW.Settings.tracers:GetBool() then return end
    -- cl_renderer passes the camera origin used by cam.Start3D, not EyePos()
    -- or the engine's old scene orientation.
    viewOrigin = viewOrigin or (BW.View and BW.View.origin) or EyePos()
    local t = RealTime()
    prune(t)
    render.SetMaterial(beam)
    for _, tracer in ipairs(FX.tracers) do
        local progress = math.Clamp((t - tracer.start) / tracer.life, 0, 1)
        local tail = math.Clamp(progress * 2 - 0.35, 0, 1)
        local head = math.min(progress * 2.6 + 0.2, 1)
        local a = tracer.src + (tracer.dest - tracer.src) * tail
        local b = tracer.src + (tracer.dest - tracer.src) * head
        local brightness = (1 - progress) * 220
        local pal = currentPalette()
        local base = tracer.hostile and pal.tracer_hostile or pal.tracer_friendly
        local main = Color(base.r, base.g, base.b, brightness)
        render.DrawLine(a, b, main, true)
        render.DrawLine(b, b - UP * (12 + (1-progress)*22), main, true)
        render.SetMaterial(dot)
        render.DrawSprite(b, 7 + 9 * (1-progress), 7 + 9 * (1-progress), main)
        render.SetMaterial(beam)
    end
    -- Individual ballistic flecks, rather than fixed world-vertical strokes.
    -- No physics entities, emitters or collision traces are spawned.
    local trailScale = BW.Settings.impact_trail_length:GetFloat()
    for i = #FX.debris, 1, -1 do
        local p = FX.debris[i]
        local age = t - p.start
        if age >= p.life then
            table.remove(FX.debris, i)
        else
            local dt = math.Clamp(t - p.last, 0, 0.05)
            p.last = t
            if dt > 0 then
                p.prev = p.pos
                local drag = math.exp(-1.45 * dt)
                p.pos = p.pos + p.velocity * dt + GRAVITY * (dt * dt * 0.5)
                p.velocity = (p.velocity + GRAVITY * dt) * drag
            end
            local remaining = 1 - math.Clamp(age / p.life, 0, 1)
            local alpha = math.floor(200 * remaining * remaining)
            if alpha > 2 then
                local v = p.velocity
                local speed = math.sqrt(v:LengthSqr())
                render.SetMaterial(beam)
                if trailScale > 0.01 and speed > 1 then
                    local length = math.min(24, speed * 0.075 * trailScale)
                    local direction = v / speed
                    local mid = p.pos - direction * (length * 0.45)
                    local endPos = p.pos - direction * length
                    render.DrawLine(p.pos, mid, Color(p.r, p.g, p.b, alpha * 0.68), false)
                    render.DrawLine(mid, endPos, Color(p.r, p.g, p.b, alpha * 0.20), false)
                end
                render.SetMaterial(dot)
                local size = p.size * (0.65 + remaining * 0.65)
                render.DrawSprite(p.pos, size, size, Color(p.r, p.g, p.b, alpha))
            end
        end
    end
    for _, impact in ipairs(FX.impacts) do
        local progress = math.Clamp((t - impact.start) / impact.life, 0, 1)
        local fade = (1 - progress) * (1 - progress)
        local pal = currentPalette()
        local base = impact.hostile and pal.impact_hostile or (impact.flesh and pal.impact_hostile or pal.impact_friendly)
        local c = Color(base.r, base.g, base.b, math.floor((impact.hostile or impact.flesh) and (220*fade) or (190*fade)))
        local facing = impactFacing(impact.pos, viewOrigin)
        local glowSize = 10 + 21 * progress
        render.SetMaterial(dot)
        render.DrawQuadEasy(impact.pos, facing, glowSize, glowSize, c, 0)
        render.SetMaterial(haze)
        local hazeSize = 55 + progress * 65
        render.DrawQuadEasy(impact.pos, facing, hazeSize, hazeSize,
            Color(c.r, c.g, c.b, math.floor(95 * fade)), 0)

    end
end
