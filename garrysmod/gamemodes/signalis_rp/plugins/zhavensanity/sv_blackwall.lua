-- BLACKWALL v0.9 server bridge.
-- Server-observed shots and damage are sent to clients using the visual mode.
-- Sound suppression follows the LIDAR server-side approach but does not
-- permanently delete soundscape entities or mute unwilling multiplayer peers.
if CLIENT then return end
-- Client modules are AddCSLuaFile'd by the plugin loader (cl_ prefix).
util.AddNetworkString("blackwall_state_v09")
util.AddNetworkString("blackwall_bullet_v09")
util.AddNetworkString("blackwall_explosion_v1028")
-- Remove the observational diagnostic hook when reloading the addon in an
-- existing session. Fresh servers will never register it.
hook.Remove("StartCommand", "Blackwall_ReloadProbeServer")
local active = setmetatable({}, {__mode = "k"})
local muted = setmetatable({}, {__mode = "k"})
local soundMuted = false
local soundscapeDisabled = false
local trackedSoundscapes = {}
local recentShot = setmetatable({}, {__mode = "k"})

local function viewers()
    local out = {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and active[ply] then out[#out + 1] = ply end
    end
    return out
end

local function everyoneWantsSilence()
    local players = player.GetAll()
    if #players == 0 then return false end
    for _, ply in ipairs(players) do
        if not active[ply] then return false end
        if not muted[ply] then return false end
    end
    return true
end

local function setSoundscapesDisabled(disable)
    if disable == soundscapeDisabled then return end
    soundscapeDisabled = disable
    if disable then
        trackedSoundscapes = {}
        for _, ent in ipairs(ents.FindByClass("env_soundscape")) do
            if IsValid(ent) then
                trackedSoundscapes[#trackedSoundscapes + 1] = ent
                ent:Fire("Disable")
            end
        end
        for _, ent in ipairs(ents.FindByClass("env_soundscape_proxy")) do
            if IsValid(ent) then
                trackedSoundscapes[#trackedSoundscapes + 1] = ent
                ent:Fire("Disable")
            end
        end
    else
        for _, ent in ipairs(trackedSoundscapes) do
            if IsValid(ent) then ent:Fire("Enable") end
        end
        trackedSoundscapes = {}
    end
end

local function refreshSoundState()
    local mute = everyoneWantsSilence()
    soundMuted = mute
    -- Map soundscapes are shared, so only suspend them in singleplayer.
    -- In multiplayer clientside soundscape commands avoid affecting others.
    if game.SinglePlayer() then setSoundscapesDisabled(mute) end
end

net.Receive("blackwall_state_v09", function(_, ply)
    if not IsValid(ply) then return end
    active[ply] = net.ReadBool() or nil
    muted[ply] = net.ReadBool() or nil
    refreshSoundState()
end)
hook.Add("PlayerDisconnected", "Blackwall_ServerLeave", function(ply)
    active[ply] = nil
    muted[ply] = nil
    timer.Simple(0, refreshSoundState)
end)
hook.Add("EntityEmitSound", "Blackwall_ServerMute", function(data)
    if not soundMuted then return end
    local name = string.lower(data.SoundName or data.OriginalSoundName or "")
    if string.find(name, "blackwall/", 1, true) then return end
    return false
end)
hook.Add("PlayerFootstep", "Blackwall_ServerSteps", function()
    if soundMuted then return true end
end)

local function sendBullet(shooter, src, dst, normal, hit, flesh)
    if not isvector(src) or not isvector(dst) then return end
    if src:DistToSqr(dst) < 1 then return end
    local audience = viewers()
    if #audience == 0 then return end
    net.Start("blackwall_bullet_v09", false)
    net.WriteEntity(IsValid(shooter) and shooter or NULL)
    net.WriteVector(src)
    net.WriteVector(dst)
    net.WriteVector(normal or Vector(0,0,1))
    net.WriteBool(hit == true)
    net.WriteBool(flesh == true)
    net.Send(audience)
end

-- Explosion reports can arrive once per damaged victim, from an input and
-- from a projectile disappearing. Collapse duplicates within a short window.
local recentExplosions = {}
local function sendExplosion(pos)
    if not isvector(pos) then return end
    local audience = viewers()
    if #audience == 0 then return end
    local now = CurTime()
    for i = #recentExplosions, 1, -1 do
        local e = recentExplosions[i]
        if now - e.time > 0.65 then
            table.remove(recentExplosions, i)
        elseif now - e.time < 0.32 and e.pos:DistToSqr(pos) < 96 * 96 then
            return
        end
    end
    recentExplosions[#recentExplosions + 1] = {
        pos = Vector(pos.x, pos.y, pos.z), time = now
    }
    net.Start("blackwall_explosion_v1028")
    net.WriteVector(pos)
    net.Send(audience)
end

-- Damage-driven explosions cover native/projectile and many addon weapons.
-- The inflictor's position is generally more accurate than the damaged
-- victim's hit position for radial damage.
hook.Add("EntityTakeDamage", "Blackwall_ServerExplosions", function(victim, dmg)
    if #viewers() == 0 or not dmg:IsExplosionDamage() then return end
    local inflictor = dmg:GetInflictor()
    local pos
    if IsValid(inflictor) and not inflictor:IsPlayer() and not inflictor:IsNPC() and
        not inflictor:IsWeapon() and inflictor ~= victim then
        pos = inflictor:GetPos()
    end
    if not isvector(pos) then pos = dmg:GetDamagePosition() end
    if not isvector(pos) or (pos == vector_origin and IsValid(victim)) then
        pos = IsValid(victim) and victim:WorldSpaceCenter() or nil
    end
    sendExplosion(pos)
end)

-- Map-triggered env_explosion may not damage any player/prop. Observe the
-- engine's Explode input without altering it or its gameplay behavior.
hook.Add("AcceptInput", "Blackwall_ServerExplosionInputs", function(ent, input)
    if not IsValid(ent) or ent:GetClass() ~= "env_explosion" then return end
    if string.lower(input or "") == "explode" then sendExplosion(ent:GetPos()) end
end)

-- Native projectiles can detonate in empty space and never produce a damage
-- callback. Removal is a conservative fallback for known explosive classes.
-- It can also fire on scripted cleanup, but never changes damage or entities.
local knownProjectiles = {
    npc_grenade_frag = true, grenade_ar2 = true, rpg_missile = true
}
hook.Add("EntityRemoved", "Blackwall_ServerProjectileExplosions", function(ent, fullUpdate)
    if fullUpdate or #viewers() == 0 then return end
    if knownProjectiles[ent:GetClass()] then sendExplosion(ent:GetPos()) end
end)

local function gunman(ent)
    if not IsValid(ent) then return nil end
    if ent:IsWeapon() then ent = ent:GetOwner() end
    if IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then return ent end
end

-- Custom NextBots are not required to implement Player/NPC weapon methods.
-- Read optional vectors defensively instead of letting a bullet or damage
-- callback throw, which can interrupt the originating entity's hook chain.
local function optionalVector(ent, method)
    if not IsValid(ent) or not isfunction(ent[method]) then return nil end
    local ok, value = pcall(ent[method], ent)
    if ok and isvector(value) then return value end
end

local function shootOrigin(ent)
    local src = optionalVector(ent, "GetShootPos")
    if src then return src end
    return optionalVector(ent, "WorldSpaceCenter") or optionalVector(ent, "GetPos")
end

-- Unlike the previous sound-name inference, this hook only runs when a real
-- bullet pellet has been fired. Source and final post-spread direction are used.
hook.Add("PostEntityFireBullets", "Blackwall_ServerShots", function(ent, data)
    local shooter = gunman(ent)
    if not shooter or #viewers() == 0 then return end
    local src = data.Src
    if not isvector(src) or src == vector_origin then
        src = shootOrigin(shooter)
    end
    local dir = data.Dir
    if not isvector(dir) or dir:LengthSqr() < 0.0001 then
        dir = optionalVector(shooter, "GetAimVector") or optionalVector(shooter, "GetForward")
    end
    if not isvector(src) or not isvector(dir) or dir:LengthSqr() < 0.0001 then return end
    local now = CurTime()
    if recentShot[shooter] and now - recentShot[shooter] < 0.010 then return end
    recentShot[shooter] = now
    local dist = math.min(tonumber(data.Distance) or 8192, 8192)
    local tr = util.TraceLine({start = src, endpos = src + dir * dist, mask = MASK_SHOT, filter = shooter})
    if tr.HitSky then return end
    local dest = tr.Hit and tr.HitPos or src + dir * math.min(dist, 3500)
    local victim = tr.Entity
    local flesh = tr.Hit and IsValid(victim) and (victim:IsPlayer() or victim:IsNPC() or victim:IsNextBot())
    sendBullet(shooter, src, dest, tr.HitNormal, tr.Hit, flesh)
end)

-- Engine-native NPC weapons can bypass Lua FireBullets. This fallback captures
-- actual bullet hits on players/NPCs, without inventing shots from footstep sounds.
hook.Add("EntityTakeDamage", "Blackwall_ServerBulletDamage", function(victim, dmg)
    if #viewers() == 0 or not dmg:IsBulletDamage() then return end
    local shooter = gunman(dmg:GetAttacker())
    if not shooter then return end
    local now = CurTime()
    if recentShot[shooter] and now - recentShot[shooter] < 0.06 then return end
    local src = shootOrigin(shooter)
    local dest = dmg:GetDamagePosition()
    if not isvector(dest) or dest == vector_origin then
        dest = optionalVector(victim, "WorldSpaceCenter") or optionalVector(victim, "GetPos")
    end
    if not isvector(src) or not isvector(dest) or src:DistToSqr(dest) < 1 then return end
    recentShot[shooter] = now
    sendBullet(shooter, src, dest, (src - dest):GetNormalized(), true,
        victim:IsPlayer() or victim:IsNPC() or victim:IsNextBot())
end)

-- Built-in engine weapons and some third-party SWEPs bypass Lua's
-- PostEntityFireBullets. Observe magazine consumption as a conservative,
-- non-audio fallback. Weapon swaps/reloads establish a new baseline and
-- never create effects. Each shooter is checked at a low fixed frequency.
local clips = setmetatable({}, {__mode="k"})
local trackedNPCs, nextNPCScan = {}, 0
local nextAmmoCheck = 0
local function shotFromMagazine(shooter)
    if not IsValid(shooter) then return end
    -- NextBots (and some scripted entities) have no active-weapon API.
    -- Never assume every entity classified as an NPC/NextBot implements it.
    if not isfunction(shooter.GetActiveWeapon) then
        clips[shooter] = nil
        return
    end
    local weapon = shooter:GetActiveWeapon()
    if not IsValid(weapon) or not isfunction(weapon.Clip1) then
        clips[shooter] = nil
        return
    end
    local value = weapon:Clip1()
    if type(value) ~= "number" or value < 0 then
        clips[shooter] = nil
        return
    end
    local old = clips[shooter]
    clips[shooter] = {weapon=weapon, clip=value}
    if not old or old.weapon ~= weapon then return end
    if old.clip <= value then return end
    local now = CurTime()
    if recentShot[shooter] and now - recentShot[shooter] < 0.13 then return end
    local src = shootOrigin(shooter)
    if not isvector(src) then return end
    local dir = optionalVector(shooter, "GetAimVector") or optionalVector(shooter, "GetForward")
    if shooter:IsNPC() then
        local enemy = isfunction(shooter.GetEnemy) and shooter:GetEnemy() or nil
        if IsValid(enemy) then
            local target = optionalVector(enemy, "WorldSpaceCenter") or optionalVector(enemy, "GetPos")
            if target and target:DistToSqr(src) > 1 then dir = (target - src):GetNormalized() end
        end
    end
    if not isvector(dir) or dir:LengthSqr() < 0.001 then return end
    recentShot[shooter] = now
    local tr = util.TraceLine({start=src,endpos=src+dir*8000,mask=MASK_SHOT,filter=shooter})
    if tr.HitSky then return end
    local dest = tr.Hit and tr.HitPos or src + dir*3500
    local victim = tr.Entity
    local flesh = tr.Hit and IsValid(victim) and (victim:IsPlayer() or victim:IsNPC() or victim:IsNextBot())
    sendBullet(shooter, src, dest, tr.HitNormal, tr.Hit, flesh)
end
hook.Add("Think", "Blackwall_ServerAmmoFallback", function()
    local now = CurTime()
    if now < nextAmmoCheck then return end
    nextAmmoCheck = now + 0.065
    if #viewers() == 0 then
        clips = setmetatable({}, {__mode="k"})
        return
    end
    for _, ply in ipairs(player.GetAll()) do shotFromMagazine(ply) end
    if now > nextNPCScan then
        nextNPCScan = now + 1.4
        trackedNPCs = {}
        for _, ent in ipairs(ents.GetAll()) do
            if (ent:IsNPC() or ent:IsNextBot()) and isfunction(ent.GetActiveWeapon) then
                trackedNPCs[#trackedNPCs+1] = ent
            end
        end
    end
    for _, npc in ipairs(trackedNPCs) do shotFromMagazine(npc) end
end)

hook.Add("PostCleanupMap", "Blackwall_ServerMapCleanup", function()
    -- Map entity state may have been recreated, so force re-synchronization.
    soundscapeDisabled = false
    trackedSoundscapes = {}
    recentExplosions = {}
    refreshSoundState()
end)
print("[BLACKWALL] Server bridge v0.11.0 loaded")
