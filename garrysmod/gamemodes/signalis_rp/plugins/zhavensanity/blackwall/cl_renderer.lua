-- BLACKWALL: normal Source scene is never rendered. Procedural depth-free
-- point meshes and ghost models are drawn to a custom black render target.
-- All post effects operate on that target, not on the original map.
local BW = BLACKWALL
local function currentPalette()
    return BW.GetPalette and BW.GetPalette() or BW.Palette
end
local function colorVector(color)
    return Vector(color.r / 255, color.g / 255, color.b / 255)
end

local propMaterial = CreateMaterial("blackwall/prop_ghost_v094", "VertexLitGeneric", {
    ["$basetexture"] = "models/debug/debugwhite", ["$model"] = "1",
    ["$translucent"] = "1", ["$ignorez"] = "1", ["$color2"] = "[0.04 0.42 0.54]"
})
local redMaterial = CreateMaterial("blackwall/red_ghost_v094", "VertexLitGeneric", {
    ["$basetexture"] = "models/debug/debugwhite", ["$model"] = "1",
    ["$translucent"] = "1", ["$ignorez"] = "1", ["$color2"] = "[0.80 0.08 0.19]"
})
local wireMaterial = CreateMaterial("blackwall/prop_wire_v094", "VertexLitGeneric", {
    ["$basetexture"] = "models/debug/debugwhite", ["$model"] = "1",
    ["$translucent"] = "1", ["$ignorez"] = "1", ["$wireframe"] = "1", ["$color2"] = "[0.18 0.88 1.0]"
})
local redWire = CreateMaterial("blackwall/red_wire_v094", "VertexLitGeneric", {
    ["$basetexture"] = "models/debug/debugwhite", ["$model"] = "1",
    ["$translucent"] = "1", ["$ignorez"] = "1", ["$wireframe"] = "1", ["$color2"] = "[1.0 0.19 0.34]"
})

local rt, glowRT, historyRT, outputMaterial, glowMaterial, historyMaterial, redChannel, greenChannel, blueChannel
local previousW, previousH = -1, -1
local historyReady = false
local lastYaw, lastPitch = nil, nil
BW.Renderer = {ResetHistory = function()
    historyReady = false
    lastYaw, lastPitch = nil, nil
end}
local nearby, nextRefresh, warned = {}, 0, false
local brightBoneColor, dimBoneColor, rootBoneColor
local appliedPalette

local function applyPaletteMaterials()
    local pal = currentPalette()
    if appliedPalette == pal then return end
    propMaterial:SetVector("$color2", colorVector(pal.model))
    redMaterial:SetVector("$color2", colorVector(pal.entity_bright))
    wireMaterial:SetVector("$color2", colorVector(pal.model_wire))
    redWire:SetVector("$color2", colorVector(pal.entity_haze))
    brightBoneColor = Color(pal.vm_bright.r, pal.vm_bright.g, pal.vm_bright.b, pal.vm_bright.a)
    dimBoneColor = Color(pal.vm_dim.r, pal.vm_dim.g, pal.vm_dim.b, pal.vm_dim.a)
    rootBoneColor = Color(pal.vm_root.r, pal.vm_root.g, pal.vm_root.b, pal.vm_root.a)
    if glowMaterial then glowMaterial:SetVector("$color2", colorVector(pal.ui_bloom)) end
    appliedPalette = pal
end

local function makeScreenMaterial(name, tex, tint, additive)
    local args = { ["$basetexture"] = tex:GetName(), ["$ignorez"] = "1", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1" }
    if tint then args["$color2"] = tint end
    if additive then args["$additive"] = "1"; args["$translucent"] = "1" end
    return CreateMaterial(name, "UnlitGeneric", args)
end
local function ensureTargets()
    local w, h = ScrW(), ScrH()
    if rt and previousW == w and previousH == h then return end
    local id = "_" .. w .. "x" .. h
    rt = GetRenderTarget("blackwall_scene_v094" .. id, w, h, false)
    local gw, gh = math.max(math.floor(w * 0.5), 1), math.max(math.floor(h * 0.5), 1)
    glowRT = GetRenderTarget("blackwall_bloom_v094" .. id, gw, gh, false)
    historyRT = GetRenderTarget("blackwall_history_v094" .. id, w, h, false)
    outputMaterial = makeScreenMaterial("blackwall/display_v094" .. id, rt)
    glowMaterial = makeScreenMaterial("blackwall/glow_v09" .. id, glowRT, "[0.65 0.98 1.0]", true)
    historyMaterial = makeScreenMaterial("blackwall/history_v094" .. id, historyRT)
    redChannel = makeScreenMaterial("blackwall/rgb_r_v094" .. id, rt, "[1 0 0]", true)
    greenChannel = makeScreenMaterial("blackwall/rgb_g_v094" .. id, rt, "[0 1 0]", true)
    blueChannel = makeScreenMaterial("blackwall/rgb_b_v094" .. id, rt, "[0 0 1]", true)
    historyReady = false
    previousW, previousH = w, h
    appliedPalette = nil -- A resized glow target has a new material.
    applyPaletteMaterials()
end

local function eligible(ent)
    if not IsValid(ent) or ent:GetNoDraw() then return false end
    local model = ent:GetModel()
    return isstring(model) and string.sub(model, 1, 7) == "models/"
end

-- Helix / schema entities that should ghost as cyan props (storage, stations, etc.).
-- Anything unmatched under the ix_ prefix still falls through to the generic ix_ branch.
local CYAN_CLASSES = {
    ["ix_item"] = true,
    ["ix_container"] = true,
    ["ix_custom_container"] = true,
    ["ix_contplus_container"] = true,
    ["ix_contplus_locker"] = true,
    ["ix_vendor"] = true,
    ["ix_loot"] = true,
    ["ix_lootent"] = true,
    ["ix_station"] = true,
    ["ix_build_site"] = true,
    ["ix_buildable"] = true,
    ["ix_teledoor"] = true,
    ["ix_money"] = true,
    ["ix_shipment"] = true,
    ["ix_radiorepeater"] = true,
    ["ix_mnhr_rack"] = true,
    ["ix_mnhr_suit"] = true,
    ["ix_mnhr_cargo_attachment"] = true,
    ["ix_mnhr_ammo_bearer"] = true,
    ["ix_mnhr_tank_attachment"] = true,
    ["ix_mnhr_stationary_tank"] = true,
    ["gmod_camera"] = true,
    ["class C_PhysPropClientside"] = true,
}

-- Scripted NPCs / combat actors that should read as hostile red silhouettes.
local RED_CLASSES = {
    ["ix_haven_cent"] = true,
    ["ix_custom_npc"] = true,
}

-- Observer / admin noclip must not leave a LIDAR body ghost (for you or anyone else).
local function isHiddenPlayer(ply)
    if not IsValid(ply) then return true end
    if ply:GetNoDraw() then return true end
    if ply:GetMoveType() == MOVETYPE_NOCLIP and not ply:InVehicle() then return true end
    if ply.GetObserverMode and ply:GetObserverMode() ~= OBS_MODE_NONE then return true end
    return false
end

local function category(ent)
    if ent:IsPlayer() then
        -- Never ghost the local player (first- or third-person), nor observers.
        if ent == LocalPlayer() or not ent:Alive() or isHiddenPlayer(ent) then return nil end
        return "red"
    end
    if ent:IsNPC() or ent:IsNextBot() then return "red" end

    local cl = ent:GetClass()
    if RED_CLASSES[cl] then return "red" end
    if CYAN_CLASSES[cl] then return "cyan" end

    if string.sub(cl, 1, 5) == "prop_" or string.sub(cl, 1, 7) == "weapon_" or
        string.sub(cl, 1, 5) == "item_" then
        return "cyan"
    end

    -- Remaining Helix scripted ents with a world model: characters/NPCs as red, props as cyan.
    if string.sub(cl, 1, 3) == "ix_" then
        if string.find(cl, "npc", 1, true) or string.find(cl, "_cent", 1, true) then
            return "red"
        end
        return "cyan"
    end
end

local function refreshEntities(origin)
    if RealTime() < nextRefresh then return end
    nextRefresh = RealTime() + 0.40
    nearby = {}
    for _, ent in ipairs(ents.FindInSphere(origin, BW.Settings.range:GetFloat())) do
        local type = category(ent)
        if type and eligible(ent) then nearby[#nearby + 1] = {ent = ent, type = type} end
    end
end
local function lighting(isRed)
    local pal = currentPalette()
    local c = isRed and pal.entity_bright or pal.model_wire
    local s = isRed and pal.entity or pal.model
    local cr, cg, cb = c.r / 255, c.g / 255, c.b / 255
    local sr, sg, sb = s.r / 255, s.g / 255, s.b / 255
    render.SuppressEngineLighting(true)
    if isRed then
        render.ResetModelLighting(sr * 0.08, sg * 0.02, sb * 0.03)
        render.SetModelLighting(BOX_TOP, math.min(1, cr * 1.2), math.min(1, cg * 0.8), math.min(1, cb * 0.85))
        render.SetModelLighting(BOX_FRONT, math.min(1, cr * 0.42), math.min(1, cg * 0.22), math.min(1, cb * 0.22))
        render.SetModelLighting(BOX_RIGHT, math.min(1, cr * 0.30), math.min(1, cg * 0.14), math.min(1, cb * 0.15))
    else
        render.ResetModelLighting(sr * 0.12, sg * 0.14, sb * 0.16)
        render.SetModelLighting(BOX_TOP, math.min(1, cr * 0.78), math.min(1, cg * 0.80), math.min(1, cb * 0.84))
        render.SetModelLighting(BOX_FRONT, math.min(1, sr * 0.82), math.min(1, sg * 0.92), math.min(1, sb * 0.95))
        render.SetModelLighting(BOX_RIGHT, math.min(1, sr * 0.62), math.min(1, sg * 0.70), math.min(1, sb * 0.78))
    end
end
local function restoreModels()
    render.MaterialOverride()
    render.SetBlend(1)
    render.SetColorModulation(1, 1, 1)
    render.ResetModelLighting(1, 1, 1)
    render.SuppressEngineLighting(false)
end

-- Full cleanup so HUD / VGUI / ParentToHUD combat panels are not left on a
-- translucent additive material, wrong blend, or dead stencil from the RT pass.
local function restoreHudRenderState()
    restoreModels()
    render.SetScissorRect(0, 0, 0, 0, false)
    render.OverrideDepthEnable(false, false)
    render.DepthRange(0, 1)
    render.SetStencilEnable(false)
    if render.OverrideBlend then render.OverrideBlend(false) end
    if surface and surface.SetAlphaMultiplier then surface.SetAlphaMultiplier(1) end
    render.SetColorModulation(1, 1, 1)
    render.SetBlend(1)
end

-- cam.Start3D with explicit FOV/viewport breaks Vector:ToScreen for the rest of
-- the frame (gmod issue #1404). A default Start3D/End3D pair restores it so
-- admin ESP and any other HUD projection work after RenderScene returns true.
local function restoreToScreenProjection()
    cam.Start3D()
    cam.End3D()
end
local vmPointMaterial = Material("blackwall/point.png", "smooth nocull ignorez")
local softHazeMaterial = Material("blackwall/haze.png", "smooth nocull ignorez")
-- Cache bone *indices* per NPC/model, never positions. Pose matrices are read
-- live, so the haze follows walking, sitting, ragdoll-like animations, etc.
local npcHazeBoneCache = setmetatable({}, {__mode = "k"})
local pelvisPatterns = {"pelvis", "hips", "bip01 pelvis"}
local chestPatterns = {"upperchest", "spine4", "spine3", "spine2", "chest", "thorax", "spine"}
local headPatterns = {"head", "neck1", "neck"}
local function boneIndexByPatterns(names, patterns)
    -- Prioritize precise anatomy names over generic spine / neck fallbacks.
    for _, pattern in ipairs(patterns) do
        for index, name in pairs(names) do
            if string.find(name, pattern, 1, true) then return index end
        end
    end
end
local function npcHazeBones(ent)
    local model = ent:GetModel()
    local count = ent:GetBoneCount() or 0
    local cached = npcHazeBoneCache[ent]
    if cached and cached.model == model and cached.count == count then return cached end
    local names = {}
    for i = 0, count - 1 do names[i] = string.lower(ent:GetBoneName(i) or "") end
    cached = {
        model = model, count = count,
        pelvis = boneIndexByPatterns(names, pelvisPatterns),
        chest = boneIndexByPatterns(names, chestPatterns),
        head = boneIndexByPatterns(names, headPatterns)
    }
    npcHazeBoneCache[ent] = cached
    return cached
end
local function hazeBonePosition(ent, index, fallback, center)
    if index == nil then return fallback end
    local matrix = ent:GetBoneMatrix(index)
    if not matrix then return fallback end
    local pos = matrix:GetTranslation()
    if not isvector(pos) or pos:DistToSqr(center) > 240 * 240 then return fallback end
    return pos
end
local function drawFacingHaze(pos, viewOrigin, width, height, alpha)
    local face = viewOrigin - pos
    if face:LengthSqr() < 0.01 then face = Vector(0, 0, 1) end
    face:Normalize()
    -- Unlike the former sprite path, the normal is explicitly recalculated
    -- toward the active BLACKWALL camera every frame. There is no static plane
    -- to become edge-on as the player circles an NPC.
    local pal = currentPalette()
    render.DrawQuadEasy(pos, face, width, height, Color(pal.entity_haze.r, pal.entity_haze.g, pal.entity_haze.b, alpha), 0)
end
local function drawNPCBoneHaze(ent, opacity, origin)
    if not IsValid(ent) then return end
    local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
    local height = math.max(maxs.z - mins.z, 36)
    local width = math.max(maxs:Distance(mins) * 0.28, 14)
    local center = ent:WorldSpaceCenter()
    local bones = npcHazeBones(ent)
    local pelvis = hazeBonePosition(ent, bones.pelvis, center - ent:GetUp() * (height * 0.18), center)
    local chest = hazeBonePosition(ent, bones.chest, center + ent:GetUp() * (height * 0.14), center)
    local head = hazeBonePosition(ent, bones.head, center + ent:GetUp() * (height * 0.46), center)
    render.SetMaterial(softHazeMaterial)
    drawFacingHaze(pelvis, origin, width * 1.9, width * 1.9, 12 + 22 * opacity)
    drawFacingHaze(chest, origin, width * 2.4, height * 0.55, 20 + 30 * opacity)
    drawFacingHaze(head, origin, width * 1.35, width * 1.35, 10 + 18 * opacity)
end

-- Point fragments are bound to current animated bones, not to the OBB or a
-- static world-space offset. NPCs remain ghost silhouettes, not solid figures.
-- DrawSprite copies its arguments, so one Vector/Color pair is reused.
local fragmentPos, fragmentColor = Vector(0, 0, 0), Color(255, 255, 255, 255)
local function drawNPCFragments(ent, opacity, time)
    local enabled = BW.Settings.npc_corruption and BW.Settings.npc_corruption:GetBool()
    if not enabled or not IsValid(ent) or opacity <= 0 then return end
    local center = ent:WorldSpaceCenter()
    local total = math.min(ent:GetBoneCount() or 0, 72)
    if total < 1 then return end
    render.SetMaterial(vmPointMaterial)
    local pal = currentPalette()
    local haze, ghost = pal.entity_haze, pal.entity_ghost
    local seed = ent:EntIndex() * 1.371
    local ghostCycle = math.floor(time / 3.8)
    local ghostPulse = math.max(0, math.sin(time * 6.1 + seed * 3.5) - 0.75) * 2.4
    local ghostActive = (math.sin(seed * 41 + ghostCycle * 7.13) > 0.75) and ghostPulse > 0.10
    local count = 0
    for i = 0, total - 1, 3 do
        if count >= 23 then break end
        local matrix = ent:GetBoneMatrix(i)
        if matrix then
            local pos = matrix:GetTranslation()
            -- Invalid bones on some scripted NPCs can report world origin.
            if isvector(pos) and pos:DistToSqr(center) < 190 * 190 then
                local px, py, pz = pos.x, pos.y, pos.z
                for j = 1, 2 do
                    local v = i * 13.11 + j * 31.79 + seed
                    local jx, jy, jz = px + math.sin(v * 3.11) * 2.1, py + math.cos(v * 2.73) * 2.1, pz + math.sin(v * 4.3) * 2.4
                    local visible = 0.42 + 0.58 * math.abs(math.sin(v + time * (0.32 + j * 0.07)))
                    local a = (j == 1 and 78 or 46) * visible * opacity
                    fragmentPos.x, fragmentPos.y, fragmentPos.z = jx, jy, jz
                    fragmentColor.r, fragmentColor.g, fragmentColor.b, fragmentColor.a = haze.r, haze.g, haze.b, a
                    render.DrawSprite(fragmentPos, j == 1 and 1.55 or 0.92, j == 1 and 1.55 or 0.92, fragmentColor)
                    if ghostActive and j == 1 then
                        fragmentPos.x = jx + 2.0 + ghostPulse * 4.3
                        fragmentPos.y = jy - ghostPulse * 2.8
                        fragmentPos.z = jz + ghostPulse * 4.8
                        fragmentColor.r, fragmentColor.g, fragmentColor.b, fragmentColor.a = ghost.r, ghost.g, ghost.b, 62 * opacity * ghostPulse
                        render.DrawSprite(fragmentPos, 2.0, 2.0, fragmentColor)
                    end
                end
                count = count + 1
            end
        end
    end
end

local function drawModels(origin)
    local props, entities = BW.Settings.props:GetBool(), BW.Settings.entities:GetBool()
    if not props and not entities then return end
    refreshEntities(origin)
    local time = CurTime()
    local range = BW.Settings.range:GetFloat()
    local modelwire = BW.Settings.modelwire:GetBool()
    local corruption = BW.Settings.npc_corruption and BW.Settings.npc_corruption:GetBool()
    for _, item in ipairs(nearby) do
        local ent, red = item.ent, item.type == "red"
        if eligible(ent) and ((red and entities) or (not red and props)) then
            local distance = ent:WorldSpaceCenter():Distance(origin)
            local opacity = math.Clamp((range - distance) / (range * 0.6), 0, 1)
            if opacity > 0 then
                lighting(red)
                render.MaterialOverride(red and redMaterial or propMaterial)
                local phase = ent:EntIndex() * 1.37
                local flicker = 0.80 + 0.20 * math.sin(time * 1.17 + phase)
                local fragmented = red and corruption
                local turbulence = fragmented and (0.78 + 0.22 * math.sin(time * 2.1 + phase * 2.2)) or 1
                local baseBlend = red and (fragmented and 0.38 or 0.54) or 0.12
                render.SetBlend(baseBlend * opacity * flicker * turbulence)
                ent:DrawModel()
                if modelwire and not red then
                    render.MaterialOverride(wireMaterial)
                    render.SetBlend(0.055 * opacity)
                    ent:DrawModel()
                end
                if red then
                    render.MaterialOverride()
                    -- Sprite alpha is independently controlled; don't inherit
                    -- the model's low translucent blend factor.
                    render.SetBlend(1)
                    ent:SetupBones()
                    drawNPCBoneHaze(ent, opacity, origin)
                    drawNPCFragments(ent, opacity, time)
                end
            end
        end
    end
    restoreModels()
end
-- Reuse camera-relative bone samples rather than calling SetupBones(), allocating
-- matrices, LerpVectors and Colors for every sprite in every frame. The live
-- camera basis is applied at draw time so sampling at 45 Hz does not detach
-- the shell when looking around or moving. No model or mesh is rendered.
local boneFrames = setmetatable({}, {__mode = "k"})
local boneDrawPos = Vector(0, 0, 0)
local function boneCloud(entity, origin, angles, allowance)
    if not IsValid(entity) then return 0 end
    local now = RealTime()
    local maxCount = math.min(entity:GetBoneCount() or 0, 96)
    if maxCount < 1 then return 0 end
    local f, r, u = angles:Forward(), angles:Right(), angles:Up()
    local frame = boneFrames[entity]
    if not frame then
        frame = {positions = {}, time = -100, model = false, count = 0}
        boneFrames[entity] = frame
    end
    local model = entity:GetModel()
    local sampleHz = math.max(BW.Settings.viewmodel_rate:GetFloat(), 1)
    local legacyRecenter = BW.Settings.viewmodel_legacy_recenter:GetBool()
    -- Changing compatibility mode must immediately re-sample unmodified bones.
    if model ~= frame.model or maxCount ~= frame.count or frame.legacyRecenter ~= legacyRecenter
        or now - frame.time >= 1 / sampleHz then
        local profile = BW.Profiler
        local begun = profile.Begin('viewmodel.setup_bones')
        entity:SetupBones()
        profile.Finish('viewmodel.setup_bones', begun)
        begun = profile.Begin('viewmodel.pose_sample')
        local points = frame.positions
        local rootF, rootR, rootU
        for i = 0, maxCount - 1 do
            local mat = entity:GetBoneMatrix(i)
            if mat then
                local pos = mat:GetTranslation()
                if isvector(pos) then
                    local dx,dy,dz=pos.x-origin.x,pos.y-origin.y,pos.z-origin.z
                    local pf=dx*f.x+dy*f.y+dz*f.z
                    local pr=dx*r.x+dy*r.y+dz*r.z
                    local pu=dx*u.x+dy*u.y+dz*u.z
                    local pt=points[i]
                    if not pt then pt={};points[i]=pt end
                    pt.f,pt.r,pt.u=pf,pr,pu
                    pt.parent=entity:GetBoneParent(i) or -1
                    if not rootF then rootF,rootR,rootU=pf,pr,pu end
                else
                    points[i]=false
                end
            else
                points[i]=false
            end
        end
        -- Bone matrices are already in world space. Keep their original
        -- camera-relative positions by default. The historical recentering
        -- forced distant bones to (21, 10, -10), which made some weapons too
        -- close to the camera and too low relative to the normal viewmodel.
        -- Keep the workaround opt-in for nonstandard scripted weapons.
        local rootDistance2 = rootF and (rootF*rootF + rootR*rootR + rootU*rootU) or 0
        local recentered = legacyRecenter and rootDistance2 > 155*155
        if recentered then
            local cf, cr, cu = 21-rootF, 10-rootR, -10-rootU
            for i=0,maxCount-1 do
                local pt=points[i]
                if pt then pt.f,pt.r,pt.u=pt.f+cf,pt.r+cr,pt.u+cu end
            end
        end
        frame.rootF,frame.rootR,frame.rootU=rootF,rootR,rootU
        frame.rootDistance=math.sqrt(rootDistance2)
        frame.recentered=recentered
        frame.legacyRecenter=legacyRecenter
        frame.time,frame.model,frame.count=now,model,maxCount
        profile.Finish('viewmodel.pose_sample', begun)
    end
    local profile=BW.Profiler
    local begun=profile.Begin('viewmodel.sprite_draw')
    local drawn=0
    local positions=frame.positions
    local pulse=0.96+0.04*math.sin(now*2.0)
    -- All positional tuning occurs at draw time: adjusting the sliders does
    -- not require a bone resample, a geometry reset or a viewmodel SetPos().
    -- Apply exactly the same camera-local transform to weapon and hands.
    local scale = BW.Settings.viewmodel_scale:GetFloat()
    local offsetF = BW.Settings.viewmodel_offset_forward:GetFloat()
    local offsetR = BW.Settings.viewmodel_offset_right:GetFloat()
    local offsetU = BW.Settings.viewmodel_offset_up:GetFloat()
    local baseX = origin.x + f.x*offsetF + r.x*offsetR + u.x*offsetU
    local baseY = origin.y + f.y*offsetF + r.y*offsetR + u.y*offsetU
    local baseZ = origin.z + f.z*offsetF + r.z*offsetR + u.z*offsetU
    render.SetMaterial(vmPointMaterial)
    for i=0,maxCount-1 do
        local pt=positions[i]
        if pt and drawn<allowance then
            local parent=positions[pt.parent]
            if parent then
                local df,dr,du=pt.f-parent.f,pt.r-parent.r,pt.u-parent.u
                local len=math.sqrt(df*df+dr*dr+du*du)
                if len>0.1 and len<60 then
                    local steps=math.min(math.ceil(len/0.55),46)
                    local invSteps=1/math.max(steps,1)
                    for j=0,steps do
                        if drawn>=allowance then break end
                        local t=j*invSteps
                        local vf,vr,vu=parent.f+df*t,parent.r+dr*t,parent.u+du*t
                        boneDrawPos.x=baseX+scale*(f.x*vf+r.x*vr+u.x*vu)
                        boneDrawPos.y=baseY+scale*(f.y*vf+r.y*vr+u.y*vu)
                        boneDrawPos.z=baseZ+scale*(f.z*vf+r.z*vr+u.z*vu)
                        local bright=(j%7==0)
                        render.DrawSprite(boneDrawPos,(bright and 0.34 or 0.24)*pulse*scale,
                            (bright and 0.34 or 0.24)*pulse*scale,bright and brightBoneColor or dimBoneColor)
                        drawn=drawn+1
                    end
                end
            else
                boneDrawPos.x=baseX+scale*(f.x*pt.f+r.x*pt.r+u.x*pt.u)
                boneDrawPos.y=baseY+scale*(f.y*pt.f+r.y*pt.r+u.y*pt.u)
                boneDrawPos.z=baseZ+scale*(f.z*pt.f+r.z*pt.r+u.z*pt.u)
                render.DrawSprite(boneDrawPos,0.28*scale,0.28*scale,rootBoneColor)
                drawn=drawn+1
            end
        end
    end
    profile.Finish('viewmodel.sprite_draw', begun)
    return drawn
end

local function drawViewModel(origin, angles)
    if not BW.Settings.viewmodel:GetBool() then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() or ply:ShouldDrawLocalPlayer() then return end
    local weapon, vm = ply:GetActiveWeapon(), ply:GetViewModel()
    if not IsValid(weapon) or not IsValid(vm) or weapon:GetNoDraw() then return end
    local fov = tonumber(weapon.ViewModelFOV)
    if not fov or fov <= 0 or fov > 150 then
        local cvar = GetConVar("viewmodel_fov")
        fov = cvar and cvar:GetFloat() or 54
    end
    -- No override means use the usual weapon-specific viewmodel projection.
    local override = BW.Settings.viewmodel_fov:GetFloat()
    if override > 0 then fov = override end
    cam.Start3D(origin, angles, fov, 0, 0, ScrW(), ScrH(), 0.1, 256)
    local ok, err = pcall(function()
        render.OverrideDepthEnable(true, false)
        boneCloud(vm, origin, angles, 450)
        -- Player hands use a separate model for some weapons.
        -- Skip when an addon (savee transcarm) has swapped gmod_hands to the full
        -- playermodel — sampling every bone draws a detached body in the LIDAR FOV.
        local hands = ply:GetHands()
        if IsValid(hands) and hands ~= vm then
            local handsModel = hands:GetModel() or ""
            local playerModel = ply:GetModel() or ""
            local isPlayermodelHands = handsModel ~= "" and playerModel ~= "" and handsModel == playerModel
            if not isPlayermodelHands then
                boneCloud(hands, origin, angles, 230)
            end
        end
    end)
    render.OverrideDepthEnable(false, false)
    cam.End3D()
    if not ok then error(err) end
end

-- One-shot placement diagnostics. Helpful for weapons that still supply
-- invalid or unexpected viewmodel matrices when the normal renderer is off.
concommand.Add("blackwall_viewmodel_status", function()
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local vm = ply:GetViewModel()
    local weapon = ply:GetActiveWeapon()
    if not IsValid(vm) then
        print("[BLACKWALL viewmodel] No active viewmodel entity.")
        return
    end
    local frame = boneFrames[vm]
    local model = vm:GetModel() or "unknown"
    local fov = (IsValid(weapon) and tonumber(weapon.ViewModelFOV)) or nil
    print(string.format("[BLACKWALL viewmodel] model=%s sampled=%s rootDist=%.1f legacyApplied=%s weaponFOV=%s overrideFOV=%.1f",
        tostring(model), tostring(frame ~= nil and frame.time > -100),
        frame and frame.rootDistance or 0, tostring(frame and frame.recentered or false),
        tostring(fov), BW.Settings.viewmodel_fov:GetFloat()))
    print(string.format("[BLACKWALL viewmodel] offset forward=%.2f right=%.2f up=%.2f scale=%.2f legacyMode=%s",
        BW.Settings.viewmodel_offset_forward:GetFloat(), BW.Settings.viewmodel_offset_right:GetFloat(),
        BW.Settings.viewmodel_offset_up:GetFloat(), BW.Settings.viewmodel_scale:GetFloat(),
        tostring(BW.Settings.viewmodel_legacy_recenter:GetBool())))
    if frame and frame.rootF then
        print(string.format("[BLACKWALL viewmodel] raw root in camera units: forward=%.2f right=%.2f up=%.2f",
            frame.rootF, frame.rootR, frame.rootU))
    end
end)

-- render.BlurRenderTarget internally calls render.SetRenderTarget and leaves the
-- bloom texture bound. It MUST execute inside PushRenderTarget/PopRenderTarget.
-- In v0.4.0 it ran after PopRenderTarget, so the final screen composite was
-- mistakenly drawn into the bloom texture, producing a completely black view.
local bloomWarning = false
local function prepareBloom()
    if not BW.Settings.bloom:GetBool() then return false end
    render.PushRenderTarget(glowRT)
    local in2D = false
    local ok, err = pcall(function()
        render.Clear(0, 0, 0, 255, true, true)
        cam.Start2D()
        in2D = true
        render.SetMaterial(outputMaterial)
        render.DrawScreenQuad()
        cam.End2D()
        in2D = false
        -- The blur implementation changes render targets. We are still inside
        -- the stack frame for glowRT, so PopRenderTarget restores the screen.
        render.BlurRenderTarget(glowRT, 6, 6, 1)
    end)
    if in2D then cam.End2D() end
    render.PopRenderTarget()
    if not ok then
        if not bloomWarning then
            bloomWarning = true
            ErrorNoHalt("[BLACKWALL] Bloom disabled for this frame: " .. tostring(err) .. "\n")
        end
        return false
    end
    return true
end

-- Channel separation remains based on datae's LIDAR ca.lua, but now has an
-- edge-weighted fringe. Legacy blurred-scene overlays are entirely removed.
-- An optional very faint previous-frame echo provides a temporal trail on
-- moving silhouettes, like Cyberpunk's motion-corrupted edges, without blur.
-- Unlike render.SetBlend, the surface drawing APIs propagate vertex alpha
-- for 2D textured rectangles. Explicitly modulate every translucent RT pass;
-- otherwise ghost/fringe/glow passes can accidentally render at full strength.
local function drawAlphaQuad(mat, x, y, width, height, alpha)
    if alpha <= 0.001 then return end
    surface.SetMaterial(mat)
    surface.SetDrawColor(255, 255, 255, math.floor(math.Clamp(alpha, 0, 1) * 255 + 0.5))
    surface.DrawTexturedRect(x, y, width, height)
end
local function drawScissored(mat, x0, y0, x1, y1, dx, dy, width, height, alpha)
    if x1 <= x0 or y1 <= y0 or alpha <= 0 then return end
    render.SetScissorRect(x0, y0, x1, y1, true)
    drawAlphaQuad(mat, dx, dy, width, height, alpha)
    render.SetScissorRect(0, 0, 0, 0, false)
end
local function drawEdgeFringes(width, height, amount, strength)
    if amount <= 0.01 or strength <= 0.01 then return end
    -- Seven concentric rectangular rings cover ~92% of the viewport. The
    -- narrow center stays in focus, while most of the image has increasing
    -- chromatic displacement toward the edges. The strips do not overlap.
    local bands = 7
    local extentX = math.floor(width * 0.455)
    local extentY = math.floor(height * 0.455)
    for i = 0, bands - 1 do
        local a, b = i / bands, (i + 1) / bands
        local weight = math.pow(1 - a, 1.35)
        local blend = math.min(0.28, (0.04 + strength * 0.017) * weight)
        local shift = amount * 0.6 + strength * (0.32 + weight * 1.75)
        local dx, dy = shift, shift * 0.27
        local x0, x1 = math.floor(a * extentX), math.floor(b * extentX)
        local y0, y1 = math.floor(a * extentY), math.floor(b * extentY)
        -- Left/right strips cover the whole height of this ring; top/bottom
        -- only cover the interior, avoiding a second pass in the corners.
        drawScissored(redChannel, x0, y0, x1, height - y0, -dx, -dy, width, height, blend)
        drawScissored(blueChannel, x0, y0, x1, height - y0, dx, dy, width, height, blend)
        drawScissored(redChannel, width - x1, y0, width - x0, height - y0, -dx, -dy, width, height, blend)
        drawScissored(blueChannel, width - x1, y0, width - x0, height - y0, dx, dy, width, height, blend)
        drawScissored(redChannel, x1, y0, width - x1, y1, -dx, -dy, width, height, blend)
        drawScissored(blueChannel, x1, y0, width - x1, y1, dx, dy, width, height, blend)
        drawScissored(redChannel, x1, height - y1, width - x1, height - y0, -dx, -dy, width, height, blend)
        drawScissored(blueChannel, x1, height - y1, width - x1, height - y0, dx, dy, width, height, blend)
    end
    render.SetBlend(1)
end
local function drawMotionEcho(width, height, sceneStrength)
    local amount = BW.Settings.motionghost and BW.Settings.motionghost:GetFloat() or 0
    if not historyReady or amount < 0.001 then return end
    local angles = BW.View and BW.View.angles
    local yaw = angles and angles.y or 0
    local pitch = angles and angles.p or 0
    local angular = 0
    if lastYaw then
        local diffY = math.abs((yaw - lastYaw + 180) % 360 - 180)
        local diffP = math.abs((pitch - lastPitch + 180) % 360 - 180)
        angular = math.min((diffY + diffP) / 4, 1)
    end
    local global = amount * (0.18 + 0.48 * angular)
    local dx = math.Clamp(1.0 + angular * 2.0, 0, 3)
    local dy = -0.5 - angular
    drawAlphaQuad(historyMaterial, dx, dy, width, height, global)
    local margins = 0.18
    local bands = 4
    for i = 0, bands - 1 do
        local left = math.floor(i / bands * width * margins)
        local right = math.floor((i + 1) / bands * width * margins)
        local top = math.floor(i / bands * height * margins)
        local bottom = math.floor((i + 1) / bands * height * margins)
        local alpha = amount * (0.48 + angular * 0.38) * (1 - i / bands) ^ 2
        drawScissored(historyMaterial, left, 0, right, height, dx, dy, width, height, alpha)
        drawScissored(historyMaterial, width - right, 0, width - left, height, dx, dy, width, height, alpha)
        drawScissored(historyMaterial, 0, top, width, bottom, dx, dy, width, height, alpha)
        drawScissored(historyMaterial, 0, height - bottom, width, height - top, dx, dy, width, height, alpha)
    end
    render.SetBlend(1)
end
-- Occasional discontinuous digital tears. These are partial copies of the
-- existing sharp scene: no Gaussian blur, BSP rendering, or persistent overlay.
local function drawCorruptedBands(w, h, time)
    local setting = BW.Settings.world_corruption
    local intensity = setting and setting:GetFloat() or 0
    if intensity <= 0.01 then return end
    local cycle = time / 6.1
    local epoch = math.floor(cycle)
    local phase = cycle - epoch
    if phase >= 0.072 then return end
    local chance = math.sin(epoch * 51.37 + 14.17) * 43758.5453
    chance = chance - math.floor(chance)
    if chance < 0.35 then return end
    local pulse = math.sin(math.pi * phase / 0.072) * math.min(intensity, 2)
    local count = chance > 0.84 and 3 or 2
    for i = 1, count do
        local v = math.sin(epoch * 18.13 + i * 33.71) * 43758.5453
        v = v - math.floor(v)
        local u = math.sin(epoch * 31.19 + i * 13.11) * 43758.5453
        u = u - math.floor(u)
        local left = math.floor((0.06 + u * 0.49) * w)
        local width = math.floor((0.15 + v * 0.38) * w)
        local y = math.floor((0.17 + v * 0.69) * h)
        local bandHeight = math.floor(10 + u * h * 0.085)
        local shift = (i % 2 == 0 and -1 or 1) * (10 + v * 31) * pulse
        local opacity = math.min(0.27, 0.13 + u * 0.13) * pulse
        drawScissored(outputMaterial, left, y, math.min(w, left + width), math.min(h, y + bandHeight),
            shift, 0, w, h, opacity)
        drawScissored(blueChannel, left, y, math.min(w, left + width), math.min(h, y + bandHeight),
            shift * 1.45, 0, w, h, opacity * 0.48)
    end
end

local function drawTransitionSafely(w, h)
    if not BW.Transition then return end
    local ok, message = pcall(BW.Transition.Draw, w, h, outputMaterial)
    if not ok then
        ErrorNoHalt("[BLACKWALL] Transition overlay error: " .. tostring(message) .. "\n")
        BW.Transition.Abort()
    end
end

local function composite(bloomReady)
    local w, h = ScrW(), ScrH()
    local time = RealTime()
    local amount = BW.Settings.aberration:GetFloat()
    local edgeAmount = BW.Settings.edge_aberration and BW.Settings.edge_aberration:GetFloat() or 0
    local glitch = BW.Settings.glitch:GetFloat()
    local fault = math.max(0, math.sin(time * 0.71 + math.sin(time * 0.13) * 2.7) - 0.93) / 0.07
    local dx = amount * (1.0 + 1.8 * fault * glitch)
    local dy = dx * 0.32

    cam.Start2D()
    local grey = BW.Settings.background:GetInt()
    surface.SetDrawColor(grey, grey + 1, grey + 3, 255)
    surface.DrawRect(0, 0, w, h)
    render.SetBlend(1)
    render.SetMaterial(outputMaterial)
    render.DrawScreenQuad()
    if not BW.Settings.post:GetBool() then
        drawTransitionSafely(w, h)
        cam.End2D()
        return
    end
    if amount > 0.01 then
        -- The very center stays comparatively sharp. Edge rings provide
        -- almost all of the perceived displacement across the full viewport.
        local coreAlpha = math.Clamp(amount / 75, 0, 0.055)
        drawAlphaQuad(redChannel, -dx * 0.36, -dy * 0.36, w, h, coreAlpha)
        drawAlphaQuad(blueChannel, dx * 0.36, dy * 0.36, w, h, coreAlpha)
        drawEdgeFringes(w, h, amount, edgeAmount)
    end
    if bloomReady and BW.Settings.bloom:GetBool() then
        -- The 2D surface alpha is capped at 1. Use additive glow passes to
        -- honor bloom strengths above 1 without blurring the scene itself.
        local bloomStrength = math.Clamp(BW.Settings.bloom_strength:GetFloat(), 0, 3)
        while bloomStrength > 0.001 do
            local layer = math.min(bloomStrength, 1)
            drawAlphaQuad(glowMaterial, 0, 0, w, h, layer)
            bloomStrength = bloomStrength - layer
        end
    end
    drawMotionEcho(w, h, 1)
    if glitch > 0 and fault > 0.12 then
        local stripCount = fault > 0.6 and 3 or 1
        for i = 1, stripCount do
            local noise = math.sin(time * (81 + i * 23) + i * 18) * 43758.5453
            noise = noise - math.floor(noise)
            local y = math.floor(noise * (h - 18))
            local height = math.floor(2 + 9 * fault * (1 + i * 0.3))
            local offset = (8 + 19 * fault) * (i % 2 == 0 and -1 or 1) * glitch
            render.SetScissorRect(0, y, w, y + height, true)
            drawAlphaQuad(outputMaterial, offset, 0, w, h, 0.45 * fault * glitch)
            render.SetScissorRect(0, 0, 0, 0, false)
        end
        render.SetBlend(1)
    end
    drawCorruptedBands(w, h, time)
    render.SetScissorRect(0, 0, 0, 0, false)
    render.SetBlend(1)
    drawTransitionSafely(w, h)
    cam.End2D()
end

-- GMod passes the user's 4:3-convention FOV here and widens it for wider
-- displays. Scanning needs the real screen rectangle, so detect the rare
-- case where the engine already supplied the aspect-adjusted value.
local function engineFovIsScaled(fov)
    if not render.GetViewSetup or type(fov) ~= "number" then return false end
    local ok, view = pcall(render.GetViewSetup)
    if not ok or type(view) ~= "table" then return false end
    local scaled, unscaled = tonumber(view.fov), tonumber(view.fov_unscaled)
    if not scaled or not unscaled then return false end
    return math.abs(scaled - fov) < 0.01 and math.abs(scaled - unscaled) > 0.01
end

hook.Add("RenderScene", "Blackwall_ReplaceScene", function(origin, angles, fov)
    if not BW.IsEnabled() or BW.InScene or not IsValid(LocalPlayer()) then return end
    BW.InScene = true
    local profile = BW.Profiler
    local profileTotal = profile.Begin('render.scene_total')
    BW.View = {origin = origin, angles = angles, fov = fov, fovScaled = engineFovIsScaled(fov)}
    local success, message = pcall(function()
        local targetStart = profile.Begin('render.targets_setup')
        ensureTargets()
        applyPaletteMaterials()
        render.PushRenderTarget(rt)
        profile.Finish('render.targets_setup', targetStart)
        local started3D = false
        local sceneOK, sceneMessage = pcall(function()
            local grey = BW.Settings.background:GetInt()
            render.Clear(grey, grey + 1, grey + 3, 255, true, true)
            cam.Start3D(origin, angles, fov, 0, 0, ScrW(), ScrH())
            started3D = true
            -- Entities and the point cloud are the ONLY geometry submitted.
            -- No BSP, skybox, depth prepass, or render.RenderView call.
            render.OverrideDepthEnable(true, false)
            local starsStart = profile.Begin('render.stars')
            BW.Geometry.DrawStars(origin)
            profile.Finish('render.stars', starsStart)
            local modelsStart = profile.Begin('render.entity_models')
            drawModels(origin)
            profile.Finish('render.entity_models', modelsStart)
            local forward = angles:Forward()
            BW.Geometry.Draw(origin, forward, angles, fov)
            BW.Geometry.DrawFadingChunks(origin, forward)
            BW.Geometry.DrawPeripheralTrails(origin, angles, fov)
            local animatedStart = profile.Begin('render.animated_particles')
            BW.Geometry.DrawAnimated(origin, forward)
            profile.Finish('render.animated_particles', animatedStart)
            local corruptionStart = profile.Begin('render.world_corruption')
            BW.Geometry.DrawCorruption(origin)
            profile.Finish('render.world_corruption', corruptionStart)
            if BW.FX then
                local effectsStart = profile.Begin('render.bullet_fx')
                BW.FX.Draw(origin)
                profile.Finish('render.bullet_fx', effectsStart)
            end
            -- World-space overlays (combat move rings, reach, etc.) normally live
            -- in PostDraw*Renderables, which never run when RenderScene returns true.
            -- Replay them into the LIDAR RT with a clean material state.
            -- Legs plugin also hooks PostDrawTranslucent; hide it for this pass
            -- (and while LIDAR is on) so first-person legs do not silhouette/tear.
            restoreModels()
            local overlayStart = profile.Begin('render.world_overlays')
            pcall(hook.Run, "PostDrawOpaqueRenderables", false, false)
            pcall(hook.Run, "PostDrawTranslucentRenderables", false, false)
            profile.Finish('render.world_overlays', overlayStart)
            restoreModels()
            render.OverrideDepthEnable(false, false)
        end)
        -- Do not strand the engine inside a render target or 3D camera context
        -- if a user-installed model addon throws an error during DrawModel().
        render.OverrideDepthEnable(false, false)
        render.DepthRange(0, 1)
        restoreModels()
        if started3D then cam.End3D() end
        if not sceneOK then
            render.PopRenderTarget()
            error(sceneMessage)
        end
        -- Start a dedicated 3D context with the proper viewmodel FOV.
        -- This is inside the scene RT but outside the world camera context.
        local vmStart = profile.Begin('render.viewmodel')
        local vmOK, vmError = pcall(drawViewModel, origin, angles)
        profile.Finish('render.viewmodel', vmStart)
        if not vmOK then
            ErrorNoHalt("[BLACKWALL] Viewmodel draw failed: " .. tostring(vmError) .. "\n")
            BW.Settings.viewmodel:SetBool(false)
        end
        render.PopRenderTarget()
        -- Turn off post-processing while retaining the custom 3D scene with
        -- blackwall_post 0. This also isolates any graphics-driver differences.
        local bloomStart = profile.Begin('post.bloom_blur')
        local bloomReady = BW.Settings.post:GetBool() and prepareBloom() or false
        profile.Finish('post.bloom_blur', bloomStart)
        local compositeStart = profile.Begin('post.composite')
        composite(bloomReady)
        profile.Finish('post.composite', compositeStart)
        -- Copy only the sharp custom scene, never the already composited image.
        -- This preserves previous-frame edges without temporal bloom feedback.
        local historyStart = profile.Begin('post.history_copy')
        local echo = BW.Settings.motionghost and BW.Settings.motionghost:GetFloat() or 0
        if echo >= 0.001 and render.CopyTexture and historyRT then
            local copied = pcall(render.CopyTexture, rt, historyRT)
            historyReady = copied
        else
            historyReady = false
        end
        profile.Finish('post.history_copy', historyStart)
        local current = BW.View and BW.View.angles
        if current then lastYaw, lastPitch = current.y or 0, current.p or 0 end
    end)
    -- Nothing from this addon may leak its render state into the HUD or UI.
    restoreHudRenderState()
    -- Reset ToScreen's reference FOV after our custom cam.Start3D calls.
    pcall(restoreToScreenProjection)
    BW.InScene = false
    profile.Finish('render.scene_total', profileTotal)
    if not success then
        if not warned then
            warned = true
            ErrorNoHalt("[BLACKWALL] Render error: " .. tostring(message) .. "\n")
        end
        -- We have intentionally not restored regular BSP rendering on failure;
        -- disable the effect to return safely to the ordinary Source scene.
        if BW.DisableOnRenderError then BW.DisableOnRenderError()
        else BW.Settings.enabled:SetBool(false) end
        return
    end
    -- Returning true from RenderScene skips the engine path down to PostRender,
    -- which means DrawActiveHUD / HUDPaint / ParentToHUD combat panels never run.
    -- Draw the HUD ourselves onto the already-composited LIDAR frame.
    if render.RenderHUD then
        restoreHudRenderState()
        pcall(render.RenderHUD, 0, 0, ScrW(), ScrH())
        restoreHudRenderState()
    end
    return true
end)

-- Hide first-person legs under LIDAR (replayed into the RT via
-- PostDrawTranslucentRenderables — silhouettes / tears across the view).
hook.Add("ShouldDisableLegs", "Blackwall_HideLegs", function()
    if BW.IsEnabled and BW.IsEnabled() then return true end
end)

-- Belt-and-suspenders: if anything else dirties the projection before HUDPaint,
-- put ToScreen back so admin ESP / world labels project correctly.
hook.Add("PreDrawHUD", "Blackwall_RestoreToScreen", function()
    if not BW.IsEnabled() then return end
    restoreHudRenderState()
    pcall(restoreToScreenProjection)
end)

hook.Add("Think", "Blackwall_AutoSample", function()
    if not BW.IsEnabled() then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local amount = BW.Settings.samples:GetInt()
    if amount <= 0 then return end
    local frame = RealFrameTime()
    if frame > 0.09 then return end
    if frame > 0.045 then amount = math.max(math.floor(amount * 0.5), 1) end
    local view = BW.View
    if view then
        BW.Geometry.Sample(view.origin, view.angles, view.fov, amount)
    else
        local fov = ply:GetFOV()
        BW.Geometry.Sample(EyePos(), EyeAngles(), fov > 1 and fov or 90, amount)
    end
end)
