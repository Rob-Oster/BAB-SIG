PLUGIN.name = "Ultimate Item Forge"
PLUGIN.author = "Haven"
PLUGIN.description = "Create and manage custom items from templates. Library data is stored in the Helix database (ix_itemforge_kv); legacy data/itemforge/*.json is migrated when a bucket is empty. Successful saves also mirror non-empty buckets to data/itemforge/autosave/<key>.json for recovery. Helix will not write KV data on shutdown if the database could not be read at startup (prevents wiping your library)."

-- flag for non-admin forge access (grant via character flags)
if ix.flag then ix.flag.Add("f", "Item Forge - create and edit templates") end

-- namespace for forge data (templates, qualities, functions, backup)
ix.itemforge = ix.itemforge or {}
ix.itemforge.qualities = ix.itemforge.qualities or {}
ix.itemforge.functions = ix.itemforge.functions or {}
ix.itemforge.templates = ix.itemforge.templates or {}
ix.itemforge.backup = ix.itemforge.backup or {}
ix.itemforge.themes = ix.itemforge.themes or {}
-- false until DB (or JSON fallback) load succeeds; blocks PersistKVKey / SaveData from wiping DB.
if ix.itemforge._forgeKvLoadOk == nil then ix.itemforge._forgeKvLoadOk = false end

-- Helix base_ammo OnRegistered can run during forge ix.item.Register before template ammo exists.
if ix.ammo and ix.ammo.Register then
	local origAmmoRegister = ix.ammo.Register

	function ix.ammo.Register(name)
		if name == nil or name == "" then
			return
		end

		return origAmmoRegister(name)
	end
end

ix.util.Include(PLUGIN.folder .. "/libs/sh_network.lua")
ix.util.Include(PLUGIN.folder .. "/libs/sh_forge_cache.lua")
ix.util.Include(PLUGIN.folder .. "/libs/sh_ammo.lua")
ix.util.Include(PLUGIN.folder .. "/libs/sh_ammo_packaging.lua")

-- theme name = which theme file to load (without .lua). default = the one we ship
ix.config.Add("itemforge_theme", "default", "theme file name for the item forge ui (no extension)", nil, {
    category = "Item Forge"
})

-- Forged template description length (editor TextEntry + server save clamp). UTF-8 character count when utf8 lib is used on save.
ix.config.Add("itemforge_description_max_chars", 8192, "Maximum characters for forged item template descriptions (tooltip text).", nil, {
    data = {min = 4096, max = 65536},
    category = "Item Forge"
})

function ix.itemforge.GetTemplateDescriptionMaxChars()
    local n = tonumber(ix.config.Get("itemforge_description_max_chars", 8192))
    if not n then return 8192 end
    n = math.floor(n)
    if n < 4096 then return 4096 end
    return n
end

-- base resolution we design for; scaling uses this
ix.itemforge.baseWidth = 1920
ix.itemforge.baseHeight = 1080

-- Expose all loaded item base identifiers for the editor dropdown.
-- The editor previously only allowed the forge base because GetBases wasn't implemented.
function ix.itemforge.GetBases()
    local out = {}
    if not ix.item or not ix.item.base then return { "base_forge_item" } end
    for id, _ in pairs(ix.item.base) do
        if id and type(id) == "string" then
            table.insert(out, id)
        end
    end
    if #out == 0 then return { "base_forge_item" } end
    table.sort(out)
    return out
end

-- command in shared so it shows in autofill (runs on server; server sends open net to client)
ix.command.Add("itemforge", {
    description = "Open Haven's Item Forge.",
    OnRun = function(self, client)
        if not SERVER or not IsValid(client) then return end
        local allowed = hook.Run("CanOpenItemForge", client)
        if allowed == false then return end
        if not (client:IsAdmin() or (client.GetCharacter and client:GetCharacter() and client:GetCharacter():HasFlags("f"))) then
            if allowed ~= true then return end
        end
        net.Start("ixItemForgeOpen")
        net.Send(client)
    end
})

if SERVER then
	ix.command.Add("ItemForgeStatus", {
		description = "Show Item Forge catalog load/persist status (templates, backup counts).",
		adminOnly = true,
		OnRun = function(self, client)
			local st = ix.itemforge.GetCatalogStatus and ix.itemforge.GetCatalogStatus() or {}
			local msg = string.format(
				"ItemForge: loadOk=%s parseFail=%s | templates=%d (persisted mark %d) backup=%d qualities=%d functions=%d",
				tostring(st.loadOk), tostring(st.parseFailed),
				tonumber(st.templates) or 0, tonumber(st.templatesPersisted) or 0,
				tonumber(st.backup) or 0, tonumber(st.qualities) or 0, tonumber(st.functions) or 0
			)
			if IsValid(client) then client:Notify(msg) end
			MsgN("[ItemForge] " .. msg)
		end
	})

	ix.command.Add("ItemForgeSnapshot", {
		description = "Write templates/backup snapshots under data/itemforge/snapshots/ and refresh autosave.",
		adminOnly = true,
		OnRun = function(self, client)
			if ix.itemforge.SnapshotCatalogNow then
				ix.itemforge.SnapshotCatalogNow()
			end
			local msg = "Item Forge catalog snapshot written to data/itemforge/snapshots/ (+ autosave)."
			if IsValid(client) then client:Notify(msg) end
			MsgN("[ItemForge] " .. msg)
		end
	})

	ix.command.Add("ItemForgeForcePersist", {
		description = "Force-persist forge KV (bypasses load-OK gate). Optional key: templates|backup|qualities|functions.",
		adminOnly = true,
		arguments = {ix.type.text},
		OnRun = function(self, client, key)
			key = string.Trim(tostring(key or ""))
			if key == "" then key = "templates" end
			if ix.itemforge.ForcePersistKVKey then
				ix.itemforge.ForcePersistKVKey(key)
			end
			local msg = "Forced Item Forge persist for '" .. key .. "'."
			if IsValid(client) then client:Notify(msg) end
			MsgN("[ItemForge] " .. msg)
		end
	})

	ix.command.Add("ItemForgeRestoreAutosave", {
		description = "Reload templates from data/itemforge/autosave (or legacy JSON) into memory and force-persist to DB.",
		adminOnly = true,
		OnRun = function(self, client)
			if not ix.itemforge.RestoreTemplatesFromAutosave then
				return "Restore unavailable."
			end

			local ok, info = ix.itemforge.RestoreTemplatesFromAutosave()
			local msg = ok
				and ("Restored " .. tostring(info) .. " templates from autosave/legacy and force-persisted.")
				or tostring(info or "Restore failed.")

			if IsValid(client) then client:Notify(msg) end
			MsgN("[ItemForge] " .. msg)
		end
	})
end

-- Optional ITEM.bodygroup / material support for any ix_item (schema + forge).
-- Helix GetBodygroups returns ITEM.bodygroups (SpawnIcon digit string); forge-style ITEM.bodygroup is a table.
-- Helix GetMaterial always returns nil — schema items set ITEM.material for world/icons.
if ix.meta.item then
	function ix.meta.item:GetBodygroups()
		if isstring(self.bodygroups) and self.bodygroups ~= "" then
			return self.bodygroups
		end

		-- Instance personalization override (Admin Personalization Tool).
		local bg = self.GetData and self:GetData("bodygroup", nil) or nil
		if not istable(bg) or table.IsEmpty(bg) then
			bg = self.bodygroup
		end
		if not istable(bg) then
			return self.bodygroups
		end

		local maxIdx = -1
		for k, _ in pairs(bg) do
			local idx = tonumber(k)
			if idx ~= nil and idx > maxIdx then
				maxIdx = idx
			end
		end

		if maxIdx < 0 then
			return self.bodygroups
		end

		local chars = {}
		for i = 0, maxIdx do
			local v = bg[i]
			if v == nil then
				v = bg[tostring(i)]
			end
			chars[#chars + 1] = tostring(math.floor(tonumber(v) or 0))
		end

		return table.concat(chars)
	end

	function ix.meta.item:GetMaterial()
		if isstring(self.material) and self.material ~= "" then
			return self.material
		end

		return nil
	end
end

--[[
	Optional world size for any Helix item definition (schema / forge / plugins), same idea as bodygroup/skin:

		ITEM.wholescale = 0.5           -- uniform default for X/Y/Z
		ITEM.xscale = 1                 -- optional per-axis overrides
		ITEM.yscale = 1
		ITEM.zscale = 0.25

	Applies to dropped ix_item entities: scaled convex collision (PhysicsInitMultiConvex) on
	server AND client (advresizer-style ClientPhysics — frozen local mesh for traces/prediction),
	plus EnableMatrix visuals. Falls back to PhysicsInitBox if the model has no convexes.
	Re-applied on every OnItemSpawned.
]]
do
	local SCALE_MIN = 0.05
	local SCALE_MAX = 10
	local NW_SCALE = "ixItemWorldScale"
	local NW_MINS = "ixItemWorldScaleMins"
	local NW_MAXS = "ixItemWorldScaleMaxs"
	local NW_MESH = "ixItemWorldScaleMesh"

	local function clampAxis(n, fallback)
		n = tonumber(n)
		if n == nil then
			return fallback
		end

		return math.Clamp(n, SCALE_MIN, SCALE_MAX)
	end

	--- Resolve world scale from an item definition or instance. Returns nil if unset / identity.
	function ix.itemforge.ResolveItemWorldScale(src)
		if not src then
			return nil
		end

		local whole = tonumber(src.wholescale)
		local x = tonumber(src.xscale)
		local y = tonumber(src.yscale)
		local z = tonumber(src.zscale)

		if whole == nil and x == nil and y == nil and z == nil then
			return nil
		end

		local base = clampAxis(whole, 1)
		local scale = Vector(
			clampAxis(x, base),
			clampAxis(y, base),
			clampAxis(z, base)
		)

		if scale.x == 1 and scale.y == 1 and scale.z == 1 then
			return nil
		end

		return scale
	end

	local function isValidPhysObj(physobj)
		return TypeID(physobj) == TYPE_PHYSOBJ and physobj:IsValid()
	end

	--- Same as advanced_prop_entity_resizer ResizePhysics (must run on client too for traces/prediction).
	local function resizePhysics(ent, scale)
		ent:PhysicsInit(SOLID_VPHYSICS)

		local physobj = ent:GetPhysicsObject()

		if not isValidPhysObj(physobj) then
			return false
		end

		local physmesh = physobj:GetMeshConvexes()

		if not istable(physmesh) or #physmesh < 1 then
			return false
		end

		for _, convex in pairs(physmesh) do
			for poskey, postab in pairs(convex) do
				convex[poskey] = postab.pos * scale
			end
		end

		ent:PhysicsInitMultiConvex(physmesh)
		ent:EnableCustomCollisions(true)

		return isValidPhysObj(ent:GetPhysicsObject())
	end

	local function applyWorldScaleServer(entity, scale)
		if not IsValid(entity) or not scale then
			return
		end

		-- Helix ITEM.scale uses SetModelScale; clear it so EnableMatrix is not stacked on top.
		if entity:GetModelScale() ~= 1 then
			entity:SetModelScale(1, 0)
		end

		local physobj = entity:GetPhysicsObject()
		local mins, maxs = entity:GetCollisionBounds()
		local mass = (isValidPhysObj(physobj) and physobj:GetMass()) or 1

		if not mins or not maxs or mins:IsEqualTol(maxs, 0.01) then
			local mMins, mMaxs = entity:GetModelBounds()
			if mMins and mMaxs then
				mins, maxs = mMins, mMaxs
			end
		end

		-- Original (unscaled) bounds for clients to SetCollisionBounds after their own mesh rebuild.
		entity:SetNWVector(NW_MINS, mins)
		entity:SetNWVector(NW_MAXS, maxs)
		entity:SetNWVector(NW_SCALE, scale)

		local usedMesh = false

		if resizePhysics(entity, scale) then
			entity:SetCollisionBounds(mins * scale, maxs * scale)
			entity:SetNWBool(NW_MESH, true)
			usedMesh = true

			physobj = entity:GetPhysicsObject()

			if isValidPhysObj(physobj) then
				physobj:SetMass(math.Clamp(mass * scale.x * scale.y * scale.z, 0.1, 50000))
				physobj:SetDamping(0, 0)
				physobj:EnableMotion(true)
				physobj:Wake()
			end
		else
			-- No convex mesh: AABB fallback (still networked for visuals; no custom collisions).
			entity:SetNWBool(NW_MESH, false)
			entity:EnableCustomCollisions(false)

			local bMins, bMaxs = mins * scale, maxs * scale
			entity:PhysicsInitBox(bMins, bMaxs)
			entity:SetCollisionBounds(bMins, bMaxs)
			entity:SetSolid(SOLID_VPHYSICS)
			entity:SetMoveType(MOVETYPE_VPHYSICS)
			entity:Activate()

			physobj = entity:GetPhysicsObject()

			if isValidPhysObj(physobj) then
				physobj:SetMass(math.Clamp(mass * scale.x * scale.y * scale.z, 0.1, 50000))
				physobj:EnableMotion(true)
				physobj:Wake()
			end
		end

		-- NWVars often land a tick late; push an immediate apply so clients never see full-size flash.
		ix.itemforge.SendToNetReadyClients(function(ply)
			net.Start("ixItemForgeWorldScaleApply")
				net.WriteUInt(entity:EntIndex(), 16)
				net.WriteVector(scale)
				net.WriteVector(mins)
				net.WriteVector(maxs)
				net.WriteBool(usedMesh)
			net.Send(ply)
		end)
	end

	local function applyWorldScaleVisual(entity, scale, mins, maxs)
		if entity:GetModelScale() ~= 1 then
			entity:SetModelScale(1, 0)
		end

		local m = Matrix()
		m:Scale(scale)
		entity:EnableMatrix("RenderMultiply", m)

		mins = mins or entity:GetNWVector(NW_MINS, vector_origin)
		maxs = maxs or entity:GetNWVector(NW_MAXS, vector_origin)

		if (not mins or mins:IsZero()) and (not maxs or maxs:IsZero()) then
			mins, maxs = entity:GetModelBounds()
		end

		if mins and maxs then
			entity:SetRenderBounds(mins * scale, maxs * scale)
		end

		entity:DestroyShadow()

		if math.max(scale.x, scale.y, scale.z) >= 2 then
			entity:SetLOD(0)
		else
			entity:SetLOD(-1)
		end
	end

	--- Client-side mesh rebuild (advresizer ClientPhysics). Keeps a frozen local physobj for traces.
	local clientMeshItems = {}
	local pendingByIndex = {}

	local function syncClientPhysObj(entity)
		local physobj = entity:GetPhysicsObject()

		if not isValidPhysObj(physobj) then
			return
		end

		physobj:SetPos(entity:GetPos())
		physobj:SetAngles(entity:GetAngles())
		physobj:EnableMotion(false)
		physobj:Sleep()
	end

	local function applyWorldScaleClient(entity, scale, mins, maxs, wantMesh)
		if not IsValid(entity) or entity:GetClass() ~= "ix_item" then
			return
		end

		scale = scale or entity:GetNWVector(NW_SCALE, vector_origin)

		if not scale or (scale.x == 0 and scale.y == 0 and scale.z == 0) then
			return
		end

		if scale.x == 1 and scale.y == 1 and scale.z == 1 then
			entity:DisableMatrix("RenderMultiply")
			entity._ixForgeClientScale = nil
			clientMeshItems[entity] = nil
			return
		end

		entity._ixForgeClientScale = scale
		mins = mins or entity:GetNWVector(NW_MINS, vector_origin)
		maxs = maxs or entity:GetNWVector(NW_MAXS, vector_origin)
		entity._ixForgeClientMins = mins
		entity._ixForgeClientMaxs = maxs

		if wantMesh == nil then
			wantMesh = entity:GetNWBool(NW_MESH, false)
		end

		applyWorldScaleVisual(entity, scale, mins, maxs)

		-- Ensure first Draw uses the matrix even if something clears it.
		if not entity._ixForgeScaleDrawWrapped then
			entity._ixForgeScaleDrawWrapped = true
			local oldDraw = entity.Draw
			local oldDrawTranslucent = entity.DrawTranslucent

			local function drawScaled(self, translucent)
				local s = self._ixForgeClientScale
				if s and not (s.x == 1 and s.y == 1 and s.z == 1) then
					applyWorldScaleVisual(self, s, self._ixForgeClientMins, self._ixForgeClientMaxs)
				end

				if translucent then
					if oldDrawTranslucent then
						oldDrawTranslucent(self)
					end
				elseif oldDraw then
					oldDraw(self)
				else
					self:DrawModel()
				end
			end

			entity.Draw = function(self)
				drawScaled(self, false)
			end
			entity.DrawTranslucent = function(self)
				drawScaled(self, true)
			end
		end
		local scaleKey = tostring(scale)

		if wantMesh then
			if entity._ixForgePhysScaleKey ~= scaleKey or not clientMeshItems[entity] then
				if resizePhysics(entity, scale) then
					if mins and maxs and not (mins:IsZero() and maxs:IsZero()) then
						entity:SetCollisionBounds(mins * scale, maxs * scale)
					end

					syncClientPhysObj(entity)
					clientMeshItems[entity] = true
					entity._ixForgePhysScaleKey = scaleKey
				end
			else
				syncClientPhysObj(entity)
			end
		else
			clientMeshItems[entity] = nil
		end
	end

	if SERVER then
		util.AddNetworkString("ixItemForgeWorldScaleApply")

		local function tryApplySpawnScale(entity)
			if not IsValid(entity) or not entity.ixItemID then
				return
			end

			-- Already applied this entity instance for this scale key.
			local item = ix.item.instances[entity.ixItemID]
			if not item then
				return
			end

			local def = item.uniqueID and ix.item.list and ix.item.list[item.uniqueID]
			local scale = ix.itemforge.ResolveItemWorldScale(def) or ix.itemforge.ResolveItemWorldScale(item)

			if not scale then
				return
			end

			local key = tostring(scale)
			if entity._ixForgeServerScaleKey == key then
				return
			end

			entity._ixForgeServerScaleKey = key
			-- Apply immediately after PhysicsInit (no timer — avoids full-size flash).
			applyWorldScaleServer(entity, scale)
		end

		-- Earliest reliable point: right after SetItem finishes model + PhysicsInit.
		hook.Add("OnEntityCreated", "ixItemForgeWorldScaleSetItem", function(entity)
			if not IsValid(entity) or entity:GetClass() ~= "ix_item" then
				return
			end

			if entity._ixForgeSetItemPatched then
				return
			end

			entity._ixForgeSetItemPatched = true
			local oldSetItem = entity.SetItem

			if not isfunction(oldSetItem) then
				return
			end

			function entity:SetItem(itemID)
				oldSetItem(self, itemID)
				tryApplySpawnScale(self)
			end
		end)

		-- Backup for any spawn path that doesn't go through our SetItem wrap.
		hook.Add("OnItemSpawned", "ixItemForgeWorldScale", tryApplySpawnScale)
	end

	if CLIENT then
		local function flushPending(entity)
			if not IsValid(entity) then
				return
			end

			local data = pendingByIndex[entity:EntIndex()]
			if not data then
				return
			end

			pendingByIndex[entity:EntIndex()] = nil
			applyWorldScaleClient(entity, data.scale, data.mins, data.maxs, data.mesh)
		end

		net.Receive("ixItemForgeWorldScaleApply", function()
			local index = net.ReadUInt(16)
			local scale = net.ReadVector()
			local mins = net.ReadVector()
			local maxs = net.ReadVector()
			local mesh = net.ReadBool()
			local entity = Entity(index)

			if IsValid(entity) then
				applyWorldScaleClient(entity, scale, mins, maxs, mesh)
			else
				pendingByIndex[index] = {
					scale = scale,
					mins = mins,
					maxs = maxs,
					mesh = mesh,
				}
			end
		end)

		local function scheduleApply(entity)
			if not IsValid(entity) then
				return
			end

			flushPending(entity)
			applyWorldScaleClient(entity)

			-- Short retries only for late NW / phys init; instant net path covers first frame.
			for _, delay in ipairs({0, 0.05, 0.2}) do
				timer.Simple(delay, function()
					if IsValid(entity) then
						flushPending(entity)
						applyWorldScaleClient(entity)
					end
				end)
			end
		end

		hook.Add("NetworkEntityCreated", "ixItemForgeWorldScale", function(entity)
			if IsValid(entity) and entity:GetClass() == "ix_item" then
				flushPending(entity)
				scheduleApply(entity)
			end
		end)

		hook.Add("NotifyShouldTransmit", "ixItemForgeWorldScale", function(entity, shouldTransmit)
			if shouldTransmit and IsValid(entity) and entity:GetClass() == "ix_item" then
				-- PVS re-entry: force mesh rebuild (engine may have destroyed client phys).
				entity._ixForgePhysScaleKey = nil
				scheduleApply(entity)
			elseif not shouldTransmit and IsValid(entity) then
				clientMeshItems[entity] = nil
			end
		end)

		hook.Add("EntityRemoved", "ixItemForgeWorldScale", function(entity)
			clientMeshItems[entity] = nil
			if IsValid(entity) then
				pendingByIndex[entity:EntIndex()] = nil
			end
		end)

		-- Match sizehandler Think: keep client collision mesh glued to the networked entity transform.
		hook.Add("Think", "ixItemForgeWorldScalePhys", function()
			for entity in pairs(clientMeshItems) do
				if not IsValid(entity) then
					clientMeshItems[entity] = nil
				else
					syncClientPhysObj(entity)
				end
			end
		end)
	end
end

ix.util.Include("sv_plugin.lua")
ix.util.IncludeDir(PLUGIN.folder.."/themes", true)
-- ensure default theme exists on client (theme files may not run there)
if not ix.itemforge.themes.default then
    ix.itemforge.themes.default = {
        frameBg = Color(28, 30, 36, 250),
        frameTitle = Color(240, 242, 248),
        frameRadius = 12,
        framePadding = 24,
        sidebarBg = Color(22, 24, 30, 255),
        tabIdle = Color(60, 64, 76, 255),
        tabHover = Color(72, 76, 90, 255),
        tabActive = Color(42, 100, 180, 220),
        tabText = Color(220, 224, 232),
        tabTextActive = Color(255, 255, 255),
        tabRadius = 8,
        contentBg = Color(32, 35, 42, 255),
        contentRadius = 10,
        cardBg = Color(40, 44, 52, 255),
        cardRadius = 8,
        btnPrimary = Color(52, 120, 200, 255),
        btnPrimaryHover = Color(62, 140, 220, 255),
        btnDanger = Color(180, 70, 70, 255),
        btnDangerHover = Color(200, 85, 85, 255),
        btnText = Color(255, 255, 255),
        btnRadius = 8,
        listHeaderBg = Color(50, 54, 64, 255),
        listRowEven = Color(38, 41, 50, 255),
        listRowOdd = Color(44, 48, 58, 255),
        listRowHover = Color(58, 62, 74, 255),
        listText = Color(230, 232, 240),
        listTextDim = Color(160, 164, 176),
        inputBg = Color(24, 26, 32, 255),
        inputBorder = Color(70, 74, 88, 255),
        inputFocus = Color(52, 100, 180, 200),
        inputText = Color(240, 242, 248),
        inputPlaceholder = Color(120, 124, 140),
        inputRadius = 6,
        fontTitle = "ixSubTitleFont",
        fontSmall = "ixSmallFont",
        -- ixTinyFont is optional in Helix; ixSmallFont is almost always present.
        fontTiny = "ixSmallFont",
    }
end

-- Ensure quality helpers (ResolveInstanceQualityId) load before client tooltip hooks regardless of loader order.
ix.util.Include(PLUGIN.folder .. "/libs/sh_qualities.lua")
ix.util.Include("cl_hooks.lua")
ix.util.Include("cl_plugin.lua")
ix.util.Include("cl_personalize.lua")

local dumpAmmoTypeToInventory
local patchInventoryAdd
local patchItemSpawn
local patchCharGiveItem

local function getLookedAtWorldItem(client)
    if not SERVER or not IsValid(client) then return nil, nil end

    local trace = client.GetEyeTraceNoCursor and client:GetEyeTraceNoCursor() or client:GetEyeTrace()
    local entity = trace and trace.Entity
    if not IsValid(entity) or not entity.ixItemID then
        return nil, entity
    end

    local item = ix.item.instances[entity.ixItemID] or ix.item.instances[tostring(entity.ixItemID)]
    return item, entity
end

local function isEmplacementMagazineDef(itemTable)
    if not istable(itemTable) then
        return false
    end

    if itemTable.base == "base_emplacement_mag" then
        return true
    end

    local uid = tostring(itemTable.uniqueID or "")

    return string.StartWith(uid, "mag_")
end

local function allowedAmmoMap(allowed)
    local out = {}

    if not istable(allowed) then
        return out
    end

    for k, v in pairs(allowed) do
        local key

        if isnumber(k) and isstring(v) then
            key = v
        elseif isstring(k) and v then
            key = k
        end

        if isstring(key) and key ~= "" then
            local normalized = (ix.itemforge and ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(key)) or string.lower(key)
            out[normalized] = true
            out[string.lower(key)] = true
        end
    end

    return out
end

local function magazineAllowsAmmo(allowed, ammoType)
    local map = allowedAmmoMap(allowed)
    local normalized = (ix.itemforge and ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(ammoType)) or string.lower(tostring(ammoType or ""))

    if normalized == "" then
        return false
    end

    return map[normalized] == true
end

local function buildMagazineRoundsList(ammoType, count)
    local list = {}
    count = math.max(math.floor(tonumber(count) or 0), 0)

    for i = 1, count do
        list[i] = ammoType
    end

    return list
end

local function fillEmplacementMagazineItem(item, itemTable, ammoType, count)
    local cap = math.max(math.floor(tonumber(itemTable.capacity) or 0), 0)
    count = math.min(count, cap)
    local list = buildMagazineRoundsList(ammoType, count)

    if item.SetRoundsList then
        item:SetRoundsList(list)
    else
        local recv = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
        item:SetData("roundsList", list, recv)
        item:SetData("roundCount", count, recv)
    end

    return count, cap
end

local function patchAmmoInstanceFunctions(itemInst, itemTable)
    if not itemInst or not itemTable then return end
    if not ix.itemforge or not ix.itemforge.IsAmmoCountItemDef or not ix.itemforge.IsAmmoCountItemDef(itemTable) then return end

    itemInst.functions = itemInst.functions or {}

    local keys = {
        "use",
        "combine",
        "SplitStack",
        "Consolidate",
        "Unpack",
        "PackBox",
        "PackCarton",
    }

    for _, key in ipairs(keys) do
        local defFn = itemTable.functions and itemTable.functions[key]
        if istable(defFn) then
            itemInst.functions[key] = table.Copy(defFn)
        else
            itemInst.functions[key] = nil
        end
    end
end

local function patchExistingAmmoItems()
    if not ix.item or not ix.item.list then return end

    for _, itemTable in pairs(ix.item.list) do
        if ix.itemforge and ix.itemforge.IsAmmoCountItemDef and ix.itemforge.IsAmmoCountItemDef(itemTable) then
            if ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(itemTable) and ix.itemforge.ApplyAmmoContainerBehavior then
                ix.itemforge.ApplyAmmoContainerBehavior(itemTable)
            elseif ix.itemforge.IsAmmoPackDef and ix.itemforge.IsAmmoPackDef(itemTable) and ix.itemforge.ApplyAmmoPackBehavior then
                ix.itemforge.ApplyAmmoPackBehavior(itemTable)
            elseif ix.itemforge.ApplyAmmoBaseBehavior then
                ix.itemforge.ApplyAmmoBaseBehavior(itemTable)
            end
        end
    end

    if ix.item and ix.item.instances then
        for _, itemInst in pairs(ix.item.instances) do
            local itemTable = itemInst and itemInst.uniqueID and ix.item.list and ix.item.list[itemInst.uniqueID] or nil
            if itemTable then
                patchAmmoInstanceFunctions(itemInst, itemTable)
            end
        end
    end
end

local function repatchAmmoItemsSoon()
    if not timer or not timer.Simple then
        patchExistingAmmoItems()
        return
    end

    -- After IxForgeReapplyStackBehavior (t=2) so canCombine/Unpack are not overwritten by stack merge.
    -- Avoid stacking 0/1/3 full ix.item.list walks onto the character-menu boot window.
    timer.Simple(2.5, function()
        patchExistingAmmoItems()
    end)
end

if SERVER then
    patchInventoryAdd = function()
        local meta = ix.meta and ix.meta.inventory
        if not meta or meta._ixforgeAmmoAddPatched or type(meta.Add) ~= "function" then return end

        meta._ixforgeAmmoAddPatched = true
        meta._ixforgeAmmoAddOriginal = meta.Add

        function meta:Add(uniqueID, quantity, data, x, y, noReplication)
            if not isnumber(uniqueID) and ix.itemforge and ix.itemforge.PrepareStackSpawnData then
                if ix.itemforge.ResolveAmmoSpawnUniqueID then
                    uniqueID = ix.itemforge.ResolveAmmoSpawnUniqueID(uniqueID, data)
                end
                data = ix.itemforge.PrepareStackSpawnData(uniqueID, data)
            end

            return meta._ixforgeAmmoAddOriginal(self, uniqueID, quantity, data, x, y, noReplication)
        end
    end

    patchItemSpawn = function()
        if not ix.item or ix.item._ixforgeAmmoSpawnPatched or type(ix.item.Spawn) ~= "function" then return end

        ix.item._ixforgeAmmoSpawnPatched = true
        ix.item._ixforgeAmmoSpawnOriginal = ix.item.Spawn

        function ix.item.Spawn(uniqueID, position, callback, angles, data)
            if ix.itemforge and ix.itemforge.PrepareStackSpawnData then
                if ix.itemforge.ResolveAmmoSpawnUniqueID then
                    uniqueID = ix.itemforge.ResolveAmmoSpawnUniqueID(uniqueID, data)
                end
                data = ix.itemforge.PrepareStackSpawnData(uniqueID, data, {
                    allowFullStack = true
                })
            end

            return ix.item._ixforgeAmmoSpawnOriginal(uniqueID, position, callback, angles, data)
        end
    end

    patchCharGiveItem = function()
        local cmd = ix.command and ix.command.list and ix.command.list.CharGiveItem
        if not cmd or cmd._ixforgeAmmoPatched or type(cmd.OnRun) ~= "function" then return end

        cmd._ixforgeAmmoPatched = true
        cmd._ixforgeAmmoOriginal = cmd.OnRun
        cmd.OnRun = function(self, client, target, item, amount)
            local uniqueID = item:lower()

            if not ix.item.list[uniqueID] then
                for k, v in SortedPairs(ix.item.list) do
                    if ix.util.StringMatches(v.name, uniqueID) then
                        uniqueID = k
                        break
                    end
                end
            end

            local def = ix.item.list[uniqueID]
            if not def or not ix.itemforge or not ix.itemforge.ItemDefUsesStackSystem or not ix.itemforge.ItemDefUsesStackSystem(def) then
                return cmd._ixforgeAmmoOriginal(self, client, target, item, amount)
            end

            amount = math.max(math.floor(tonumber(amount) or 1), 1)

            local inventory = target:GetInventory()
            if not inventory then
                return "@noOwner"
            end

            local fullCount = ix.itemforge.GetDefaultCountForItem(def)
            local created = 0

            for _ = 1, amount do
                local ok = inventory:Add(uniqueID, 1, ix.itemforge.PrepareStackSpawnData(uniqueID, nil, {
                    allowFullStack = true
                }))
                if ok == false then
                    break
                end
                created = created + 1
            end

            if created > 0 then
                target:GetPlayer():NotifyLocalized("itemCreated")

                if target != client:GetCharacter() then
                    return "Created " .. tostring(created) .. " full stack(s) of " .. tostring(def.name or uniqueID) .. " (" .. tostring(fullCount) .. " each)."
                end

                return
            end

            return "@noFit"
        end
    end

    dumpAmmoTypeToInventory = function(client, ammoType)
        local defs = ix.itemforge.GetAmmoItemDefinitions and ix.itemforge.GetAmmoItemDefinitions(ammoType) or {}
        if #defs == 0 then
            return false, "invalid"
        end

        local reserve = client:GetAmmoCount(ammoType)
        if reserve <= 0 then
            return true, {
                moved = 0,
                dropped = 0,
                left = 0,
            }
        end

        local char = client:GetCharacter()
        local inventory = char and char:GetInventory()
        if not inventory then
            return false, "noinv"
        end

        local moved = 0
        local dropped = 0
        local dropOffsets = {
            Vector(0, 0, 0),
            Vector(18, 0, 0),
            Vector(-18, 0, 0),
        }
        local plan = ix.itemforge.BuildAmmoDenominationPlan(defs, reserve)

        for _, entry in ipairs(plan) do
            if reserve <= 0 then break end
            if entry.ammoType ~= ammoType then break end

            local data = {
                rounds = entry.rounds,
                _ixforgePreserveCount = true,
            }
            local x, y = inventory:Add(entry.uniqueID, 1, data)
            if x == false then
                break
            end

            reserve = reserve - entry.rounds
            moved = moved + entry.rounds
        end

        local dropsUsed = 0
        while reserve > 0 and dropsUsed < 3 do
            local remainingPlan = ix.itemforge.BuildAmmoDenominationPlan(defs, reserve)
            local chosen = remainingPlan[1]
            if not chosen then break end
            if chosen.ammoType ~= ammoType then break end

            local dropRounds = math.min(chosen.rounds, reserve)
            local offset = dropOffsets[dropsUsed + 1] or Vector(0, 0, 0)
            local pos = client:GetItemDropPos() + offset
            local before = reserve

            ix.item.Spawn(chosen.uniqueID, pos, function(spawnedItem)
                if spawnedItem and spawnedItem.SetData then
                    spawnedItem:SetData("rounds", dropRounds)
                end
            end, nil, {rounds = dropRounds, _ixforgePreserveCount = true})

            reserve = reserve - dropRounds
            dropped = dropped + dropRounds
            dropsUsed = dropsUsed + 1

            if reserve >= before then
                break
            end
        end

        client:SetAmmo(reserve, ammoType)

        return true, {
            moved = moved,
            dropped = dropped,
            left = reserve,
        }
    end

    --- Shared by /ammodump and charsearch ammo Strip.
    ix.itemforge.DumpAmmoTypeToInventory = dumpAmmoTypeToInventory
end

function PLUGIN:InitializedPlugins()
    patchExistingAmmoItems()
    repatchAmmoItemsSoon()

    if ix.itemforge.InjectPersonalizeIntoAllItems then
        ix.itemforge.InjectPersonalizeIntoAllItems()
    end

    if SERVER then
        patchInventoryAdd()
        patchItemSpawn()
        patchCharGiveItem()
    end
end

ix.command.Add("ammodump", {
    description = "Dump reserve ammo into inventory and onto the floor.",
    arguments = bit.bor(ix.type.text, ix.type.optional),
    OnRun = function(self, client, ammoType)
        if CLIENT then return end

        local targets = {}

        if ammoType and ammoType ~= "" then
            local normalized = ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(ammoType) or string.lower(tostring(ammoType))
            local defs = ix.itemforge.GetAmmoItemDefinitions and ix.itemforge.GetAmmoItemDefinitions(normalized) or {}

            if #defs == 0 then
                client:Notify("Invalid ammo type.")
                return
            end

            targets[1] = normalized
        else
            local seen = {}
            for _, itemTable in pairs(ix.item.list or {}) do
                if ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(itemTable) then
                    local normalized = ix.itemforge.GetAmmoType(itemTable)
                    if normalized and not seen[normalized] then
                        seen[normalized] = true
                        targets[#targets + 1] = normalized
                    end
                end
            end
            table.sort(targets)
        end

        local totalMoved, totalDropped, totalLeft = 0, 0, 0

        for _, targetAmmo in ipairs(targets) do
            local ok, result = dumpAmmoTypeToInventory(client, targetAmmo)
            if ok and istable(result) then
                totalMoved = totalMoved + (result.moved or 0)
                totalDropped = totalDropped + (result.dropped or 0)
                totalLeft = totalLeft + (result.left or 0)
            elseif result == "invalid" and ammoType then
                client:Notify("Invalid ammo type.")
                return
            end
        end

        if totalMoved <= 0 and totalDropped <= 0 and totalLeft <= 0 then
            client:Notify("You have no reserve ammo to dump.")
            return
        end

        local msg = "Dumped " .. tostring(totalMoved) .. " rounds into inventory"
        if totalDropped > 0 then
            msg = msg .. " and " .. tostring(totalDropped) .. " onto the floor"
        end
        if totalLeft > 0 then
            msg = msg .. ". " .. tostring(totalLeft) .. " rounds could not be dumped and remain on you."
        end

        client:Notify(msg .. ".")
    end
})

ix.command.Add("ammocanfill", {
    description = "Fill the looked-at ammo can or emplacement magazine with a specific ammo type and count.",
    arguments = {
        ix.type.string,
        ix.type.string,
    },
    OnRun = function(self, client, ammoType, countArg)
        if CLIENT then return end

        local item = getLookedAtWorldItem(client)
        local itemTable = item and item.uniqueID and ix.item.list and ix.item.list[item.uniqueID] or nil
        local isCan = itemTable and ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(itemTable)
        local isMag = itemTable and isEmplacementMagazineDef(itemTable)
        local emp

        if not isCan and not isMag and ix.emplacement and ix.emplacement.GetAimedEmplacement then
            emp = ix.emplacement.GetAimedEmplacement(client)
        end

        if not isCan and not isMag and not IsValid(emp) then
            client:Notify("Look at a world ammo can or emplacement magazine.")
            return
        end

        local normalized = ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(ammoType) or nil
        if not normalized or #(ix.itemforge.GetAmmoItemDefinitions and ix.itemforge.GetAmmoItemDefinitions(normalized) or {}) == 0 then
            client:Notify("Invalid ammo type.")
            return
        end

        local count = math.max(math.floor(tonumber(countArg) or 0), 0)
        local ammoLabel = (ix.itemforge.GetAmmoTypeDisplayLabel and ix.itemforge.GetAmmoTypeDisplayLabel(normalized)) or normalized

        if isCan then
            local capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity
                and ix.itemforge.GetAmmoContainerEffectiveCapacity(itemTable, normalized)
                or ix.itemforge.GetAmmoContainerCapacity(itemTable)
            if count > capacity then
                count = capacity
            end

            local beforeRounds = ix.itemforge.GetItemRoundCount and ix.itemforge.GetItemRoundCount(item, itemTable) or 0
            local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
            item:SetData("rounds", count, recv)
            item:SetData("storedAmmoType", count > 0 and normalized or nil, recv)

            if ix.itemforge.LogAmmoContainerAction then
                ix.itemforge.LogAmmoContainerAction(client, "admin_fill", item, beforeRounds, count, {
                    ammoType = normalized,
                    detail = "ammocanfill",
                })
            end

            client:Notify("Ammo can filled.")
            return
        end

        if isMag then
            if not magazineAllowsAmmo(itemTable.allowedAmmo, normalized) then
                client:Notify("This magazine cannot take " .. ammoLabel .. ".")
                return
            end

            local filled = fillEmplacementMagazineItem(item, itemTable, normalized, count)
            client:Notify(string.format("Magazine filled with %d %s.", filled, ammoLabel))
            return
        end

        local def = ix.emplacement.GetDefByEntClass and ix.emplacement.GetDefByEntClass(emp:GetClass()) or nil
        local magTable = def and def.magItem and ix.item.list and ix.item.list[def.magItem] or nil

        if not magTable then
            client:Notify("That emplacement does not use a magazine.")
            return
        end

        local magSeated = (emp.GetIxMagIn and emp:GetIxMagIn()) or emp.MagIn == true

        if not magSeated then
            client:Notify("No magazine is seated on that emplacement.")
            return
        end

        local allowed = magTable.allowedAmmo or (def and def.allowedAmmo)
        if not magazineAllowsAmmo(allowed, normalized) then
            client:Notify("This magazine cannot take " .. ammoLabel .. ".")
            return
        end

        local cap = math.max(math.floor(tonumber(magTable.capacity) or tonumber(def and def.capacity) or 0), 0)
        count = math.min(count, cap)
        emp.ixBeltRounds = buildMagazineRoundsList(normalized, count)

        if emp.SetAmmo then
            emp:SetAmmo(count)
        end

        if ix.emplacement.QueueSave then
            ix.emplacement.QueueSave()
        end

        client:Notify(string.format("Seated magazine filled with %d %s.", count, ammoLabel))
    end
})

ix.command.Add("ammocanclear", {
    description = "Clear the looked-at ammo can.",
    OnRun = function(self, client)
        if CLIENT then return end

        local item = getLookedAtWorldItem(client)
        if not item then
            client:Notify("Look at a world ammo can.")
            return
        end

        local itemTable = item.uniqueID and ix.item.list and ix.item.list[item.uniqueID] or nil
        if not itemTable or not ix.itemforge.IsAmmoContainerDef or not ix.itemforge.IsAmmoContainerDef(itemTable) then
            client:Notify("That is not an ammo can.")
            return
        end

        local beforeRounds = ix.itemforge.GetItemRoundCount and ix.itemforge.GetItemRoundCount(item, itemTable) or 0
        local beforeType = ix.itemforge.GetStoredAmmoType and ix.itemforge.GetStoredAmmoType(item, itemTable) or nil
        local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil
        item:SetData("rounds", 0, recv)
        item:SetData("storedAmmoType", nil, recv)

        if ix.itemforge.LogAmmoContainerAction then
            ix.itemforge.LogAmmoContainerAction(client, "admin_clear", item, beforeRounds, 0, {
                ammoType = beforeType,
                detail = "ammocanclear",
            })
        end

        client:Notify("Ammo can cleared.")
    end
})

ix.command.Add("ammoclearall", {
    description = "Clear all reserve ammo types from a target player.",
    arguments = {
        ix.type.string
    },
    adminOnly = true,
    OnRun = function(self, client, targetName)
        if CLIENT then return end

        local target
        local lowered = string.lower(tostring(targetName or ""))

        for _, ply in ipairs(player.GetAll()) do
            local char = ply:GetCharacter()
            local charName = char and char:GetName() or ""

            if char and string.find(string.lower(charName), lowered, 1, true) then
                target = ply
                break
            end
        end

        if not IsValid(target) then
            client:Notify("Could not find character: " .. tostring(targetName))
            return
        end

        local cleared = 0
        local seen = {}

        for ammoID = 1, 255 do
            local ammoType = game.GetAmmoName(ammoID)
            if ammoType and ammoType ~= "" and not seen[ammoType] then
                seen[ammoType] = true

                local count = target:GetAmmoCount(ammoType)
                if count and count > 0 then
                    target:SetAmmo(0, ammoType)
                    cleared = cleared + count
                end
            end
        end

        if target.StripAmmo then
            target:StripAmmo()
        end

        if cleared > 0 then
            client:Notify("Cleared " .. tostring(cleared) .. " rounds from " .. getCharacterName(target) .. ".")
            if client ~= target then
                target:Notify("An admin cleared all of your reserve ammo.")
            end
        else
            client:Notify(getCharacterName(target) .. " had no reserve ammo to clear.")
        end
    end
})