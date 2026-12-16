-- client: open frame, request data, apply theme + scaling
-- themes and cl_hooks are included from sh_plugin.lua so paths resolve correctly

-- Forge items: never run the framework's on-demand render (it would overwrite our cache with
-- default model / wrong icon after inventory load). Queue our bake instead and return PROCESSING.
-- Schema items with forge-style appearance (bodygroup/material/color/submaterial) use the same bake.
-- Other items: default updateCache to true so the slot eventually gets the icon.
local IKON_PROCESSING = 0

local function itemDefHasIconCam(def)
	if not def then return false end
	local cam = rawget(def, "iconCam")
	if not istable(cam) then return false end
	return cam.pos ~= nil or cam.ang ~= nil or cam.fov ~= nil
		or cam.cam_pos ~= nil or cam.cam_ang ~= nil or cam.cam_fov ~= nil
end

local function itemDefHasForgeAppearance(def)
	if not def then return false end
	-- rawget only: inherited base fields must not mark every child as "appearance"
	-- (that forced shared ikon baking and caused wrong icons across the inventory).
	local bg = rawget(def, "bodygroup")
	if istable(bg) and next(bg) ~= nil then return true end
	local mat = rawget(def, "material")
	if isstring(mat) and mat ~= "" then return true end
	local sm = rawget(def, "submaterial")
	if istable(sm) and next(sm) ~= nil then return true end
	local col = rawget(def, "color")
	if isfunction(IsColor) and IsColor(col) then return true end
	if istable(col) and (col.r ~= nil or col[1] ~= nil) then return true end
	-- Icon Forge cameras match ikon FOV. SpawnIconEx reads the same numbers as
	-- more zoomed-in, so iconCam alone must take the live-ikon path.
	if itemDefHasIconCam(def) then return true end
	return false
end

ix.itemforge.ItemDefHasForgeAppearance = itemDefHasForgeAppearance

-- Opt-in: ITEM.liveIcon = true forces the forge bake path (createLiveIconModel) so
-- addon MDL replacements at the same path show up instead of stale SpawnIcon cache.
-- Any ITEM.exRender uses this path too: Helix's uniqueID.png cache often skips re-bake
-- and never picks up iconCam / appearance, leaving blank slots until drop/pickup.
local function itemDefNeedsLiveIkon(def)
	if not def then return false end
	if rawget(def, "liveIcon") == true then return true end
	if itemDefHasForgeAppearance(def) then return true end
	if rawget(def, "exRender") == true then return true end
	return false
end

ix.itemforge.ItemDefNeedsLiveIkon = itemDefNeedsLiveIkon

local function defShouldExRender(def)
	if not def then return false end
	if def.isForgeItem then return true end
	if itemDefNeedsLiveIkon(def) then return true end
	return rawget(def, "exRender") == true
end

ix.itemforge.DefShouldExRender = defShouldExRender

timer.Simple(0, function()
	-- GMod Lua cannot index a function. A flag on renderIcon itself errors
	-- ("attempt to index field 'renderIcon' (a function value)") and the timer
	-- dies before the wrap is installed, so forged icons never take this path.
	if not ikon or not isfunction(ikon.renderIcon) then return end
	if ikon.renderIcon == ix.itemforge._wrappedRenderIcon then return end

	local oldRender = ikon.renderIcon
	local function wrappedRender(self, name, w, h, mdl, camInfo, updateCache)
		-- Prefer template table (populated from ixItemForgeSendData).
		-- If the template isn't present yet, fall back to the item definition's
		-- forgeTemplate (forge items already registered as item instances).
		local t = ix.itemforge and ix.itemforge.templates and name and ix.itemforge.templates[name]
		if not (t and t.model) then
			local def = ix.item and ix.item.list and name and ix.item.list[name]
			if def and def.isForgeItem and def.forgeTemplate and def.forgeTemplate.model then
				t = def.forgeTemplate
			elseif def and itemDefNeedsLiveIkon(def) then
				-- Appearance fields and/or ITEM.liveIcon (MDL replacer).
				t = def
			end
		end
		if t and t.model then
			ix.itemforge.CacheIconForTemplate(name, t)
			return IKON_PROCESSING
		end
		-- Schema exRender: leave updateCache alone (false). Forcing true used Helix's
		-- os.time()-keyed Material path, so every bake in the same second shared one
		-- material and the first capture overwrote every other inventory icon.
		-- Do not mutate shared renderEntity here — races with other bakes.
		return oldRender(self, name, w, h, mdl, camInfo, updateCache)
	end

	ix.itemforge._wrappedRenderIcon = wrappedRender
	ikon.renderIcon = wrappedRender
end)

net.Receive("ixItemForgePromptUnpackAmmoContainer", function()
    local itemID = net.ReadUInt(32)
    local current = net.ReadUInt(32)
    if current <= 0 then return end

    Derma_StringRequest(
        "Unpack Ammo",
        "How many rounds would you like to unpack? (1-" .. tostring(current) .. ")",
        tostring(current),
        function(str)
            local amount = math.floor(tonumber(str) or 0)
            if amount < 1 or amount > current then
                LocalPlayer():Notify("Invalid unpack amount.")
                return
            end

            net.Start("ixItemForgeUnpackAmmoContainer")
                net.WriteUInt(itemID, 32)
                net.WriteUInt(amount, 32)
            net.SendToServer()
        end
    )
end)

-- Forge icon namespace (prevents overwrite when different servers/communities
-- share the same forge `uniqueID`).
function ix.itemforge.GetForgeIconNamespace()
	if ix.itemforge._forgeIconNamespace then return ix.itemforge._forgeIconNamespace end
	local ip = ""
	pcall(function()
		ip = tostring((game and game.GetIPAddress and game.GetIPAddress()) or "")
	end)
	local host = ""
	pcall(function()
		host = tostring((GetHostName and GetHostName()) or (GetConVarString and GetConVarString("hostname")) or "")
	end)
	-- Intentionally do NOT include map name: namespace should be server-stable.
	local raw = (ip ~= "" and ip or "local") .. "|" .. host
	local ns = ""
	pcall(function()
		if util and util.CRC then
			ns = tostring(util.CRC(raw))
		end
	end)
	if ns == "" then
		ns = raw:gsub("[^%w%-%._]", "_")
	end
	ix.itemforge._forgeIconNamespace = ns ~= "" and ns or "default"
	return ix.itemforge._forgeIconNamespace
end

local function isForgeUID(uid)
	if not uid then return false end
	if ix.itemforge and ix.itemforge.templates and ix.itemforge.templates[uid] and ix.itemforge.templates[uid].model then
		return true
	end
	if ix.item and ix.item.list and ix.item.list[uid] then
		local def = ix.item.list[uid]
		if def.isForgeItem and def.forgeTemplate and def.forgeTemplate.model ~= nil then
			return true
		end
		-- Schema items with appearance / liveIcon also use the namespaced bake cache.
		if itemDefNeedsLiveIkon(def) then
			return true
		end
	end
	return false
end

local function getForgeIconDir(schemaName)
	return "helix/icons/" .. tostring(schemaName) .. "/forge_" .. ix.itemforge.GetForgeIconNamespace()
end

local function getForgeIconCacheKey(uniqueID)
	return tostring(uniqueID) .. "@forge@" .. ix.itemforge.GetForgeIconNamespace()
end

local ICON_MAT_FLAGS = "noclamp nomips smooth"

-- Stable float fingerprint: raw tostring() drifts across Vector/net/table round-trips
-- and was causing every join to treat good disk icons as cache misses → full rebake.
local function fmtHashNum(n)
	n = tonumber(n)
	if not n then
		return "0"
	end

	if n ~= n or n == math.huge or n == -math.huge then
		return "0"
	end

	return string.format("%.4f", n)
end

local function fmtHashInt(n)
	return tostring(math.floor(tonumber(n) or 0))
end

--- Content fingerprint for a bakeable template/def (model + appearance + framing).
function ix.itemforge.GetIconAppearanceHash(t)
	if not istable(t) then
		return "0"
	end

	local parts = {
		tostring(t.model or ""),
		fmtHashInt(rawget(t, "skin") or t.skin),
		tostring(math.max(1, math.floor(tonumber(t.width) or 1))),
		tostring(math.max(1, math.floor(tonumber(t.height) or 1))),
	}

	local bg = rawget(t, "bodygroup")
	if istable(bg) then
		local keys = {}

		for k in pairs(bg) do
			keys[#keys + 1] = k
		end

		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)

		for _, k in ipairs(keys) do
			parts[#parts + 1] = tostring(k) .. "=" .. fmtHashInt(bg[k])
		end
	end

	parts[#parts + 1] = tostring(rawget(t, "material") or "")

	local sm = rawget(t, "submaterial")
	if istable(sm) then
		local keys = {}

		for k in pairs(sm) do
			keys[#keys + 1] = k
		end

		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)

		for _, k in ipairs(keys) do
			parts[#parts + 1] = "sm:" .. tostring(k) .. "=" .. tostring(sm[k])
		end
	end

	local col = rawget(t, "color")
	if isfunction(IsColor) and IsColor(col) then
		parts[#parts + 1] = string.format("c:%d,%d,%d,%d", col.r, col.g, col.b, col.a or 255)
	elseif istable(col) then
		parts[#parts + 1] = string.format("c:%s,%s,%s,%s",
			fmtHashInt(col.r or col[1]),
			fmtHashInt(col.g or col[2]),
			fmtHashInt(col.b or col[3]),
			fmtHashInt(col.a or col[4] or 255))
	end

	local cam = t.iconCam
	if istable(cam) then
		local pos = cam.pos or cam.cam_pos
		local ang = cam.ang or cam.cam_ang
		local fov = cam.fov or cam.cam_fov

		if istable(pos) or isvector(pos) then
			parts[#parts + 1] = string.format("p:%s,%s,%s",
				fmtHashNum(pos.x or pos[1]),
				fmtHashNum(pos.y or pos[2]),
				fmtHashNum(pos.z or pos[3]))
		end

		if istable(ang) or isangle(ang) then
			parts[#parts + 1] = string.format("a:%s,%s,%s",
				fmtHashNum(ang.p or ang[1]),
				fmtHashNum(ang.y or ang[2]),
				fmtHashNum(ang.r or ang[3]))
		end

		parts[#parts + 1] = "f:" .. fmtHashNum(fov)
	end

	local raw = table.concat(parts, "|")

	if util and util.CRC then
		return tostring(util.CRC(raw))
	end

	return string.format("%08x", #raw * 2654435761 % 4294967296)
end

local function forgeIconFileName(uniqueID, hash)
	return tostring(uniqueID) .. "_h" .. tostring(hash) .. ".png"
end

local function loadForgeIconMaterial(dataPath)
	local mat = Material(dataPath, ICON_MAT_FLAGS)

	if not mat or (mat.IsError and mat:IsError()) then
		return nil
	end

	return mat
end

local function getMemoryIcon(uniqueID)
	if not uniqueID or not ikon then
		return nil
	end

	ikon.cache = ikon.cache or {}
	local cacheKey = getForgeIconCacheKey(uniqueID)
	local cached = ikon.cache[cacheKey] or ikon.cache[uniqueID]

	if cached and not (cached.IsError and cached:IsError()) then
		return cached
	end

	return nil
end

local function rememberIconMaterial(uniqueID, mat)
	if not uniqueID or not mat or not ikon then
		return
	end

	ikon.cache = ikon.cache or {}
	ikon.cache[getForgeIconCacheKey(uniqueID)] = mat
	ikon.cache[uniqueID] = mat
end

local function listForgeIconDiskFiles(dir, uniqueID)
	local hashed = file.Find(dir .. "/" .. tostring(uniqueID) .. "_h*.png", "DATA") or {}
	local legacy = file.Find(dir .. "/" .. tostring(uniqueID) .. "_v*.png", "DATA") or {}
	local files = {}

	for _, f in ipairs(hashed) do
		files[#files + 1] = f
	end

	for _, f in ipairs(legacy) do
		files[#files + 1] = f
	end

	if #files > 1 then
		table.sort(files)
	end

	return files
end

--- Resolve a disk PNG for this UID. Exact hash wins; otherwise trust newest existing bake.
-- Soft-trust avoids join-time rebakes when an older hash file is still good enough to paint,
-- and when float/net drift would otherwise invalidate a still-correct capture.
local function resolveForgeIconDiskFile(uniqueID, t)
	if not uniqueID then
		return nil, nil, false
	end

	local schemaName = (Schema and Schema.folder) or "schema"
	local dir = getForgeIconDir(schemaName)

	if istable(t) and t.model then
		local exact = forgeIconFileName(uniqueID, ix.itemforge.GetIconAppearanceHash(t))

		if file.Exists(dir .. "/" .. exact, "DATA") then
			return dir, exact, true
		end
	end

	local files = listForgeIconDiskFiles(dir, uniqueID)

	if #files == 0 then
		return dir, nil, false
	end

	return dir, files[#files], false
end

local pendingIconRefreshUids = {}
-- Forward-declared so NotifyIconBaked can see bake-queue state (assigned below).
local iconBakeQueue = {}
local iconBakeBusy = false
local iconBakeQueued = {}

local function isIconBakePending(uniqueID)
	if not uniqueID then
		return false
	end

	if iconBakeQueued[uniqueID] then
		return true
	end

	if ikon and ikon.requestList and ikon.requestList[uniqueID] then
		return true
	end

	return false
end

local function flushPendingIconPanelRefresh()
	local uids = pendingIconRefreshUids
	pendingIconRefreshUids = {}

	if not ix.item or not ix.item.instances then
		return
	end

	-- Per-instance bake keys (ixinst_<id>) refresh that one item directly.
	for uid in pairs(uids) do
		local instId = string.match(tostring(uid), "^ixinst_(%d+)$")
		if instId and ix.itemforge.RefreshItemIconEverywhere then
			ix.itemforge.RefreshItemIconEverywhere(tonumber(instId))
		end
	end

	-- Targeted instance refreshes only (cheap). Avoid full SetInventory rebuilds here.
	for itemId, item in pairs(ix.item.instances) do
		if item and item.uniqueID and uids[item.uniqueID] and ix.itemforge.RefreshItemIconEverywhere then
			ix.itemforge.RefreshItemIconEverywhere(itemId)
		end
	end
end

local function scheduleIconPanelRefresh()
	timer.Create("ixItemForgeIconRefreshDebounce", 0.75, 1, function()
		if iconBakeBusy or #iconBakeQueue > 0 then
			scheduleIconPanelRefresh()
			return
		end

		flushPendingIconPanelRefresh()
	end)
end

--- Debounced panel refresh after bakes. Calling this per-icon used to hitch hard.
function ix.itemforge.NotifyIconBaked(uniqueID)
	if not uniqueID or uniqueID == "" then
		return
	end

	iconBakeQueued[uniqueID] = nil
	pendingIconRefreshUids[uniqueID] = true
	scheduleIconPanelRefresh()
end

--- Exact hash disk check for bake-skip decisions. Never call Material() here.
function ix.itemforge.HasCachedIconFile(uniqueID, t)
	if not uniqueID or not istable(t) or not t.model then
		return false
	end

	local schemaName = (Schema and Schema.folder) or "schema"
	local dir = getForgeIconDir(schemaName)
	local relPath = dir .. "/" .. forgeIconFileName(uniqueID, ix.itemforge.GetIconAppearanceHash(t))

	return file.Exists(relPath, "DATA")
end

--- True when any hashed/legacy bake exists for this UID (paint soft-trust).
function ix.itemforge.HasAnyCachedIconFile(uniqueID)
	if not uniqueID then
		return false
	end

	local _, fileName = resolveForgeIconDiskFile(uniqueID, nil)
	return fileName ~= nil
end

--- Load Material into ikon.cache when a panel actually needs it (lazy).
-- Soft-trusts an older hash file for painting so float/net drift does not GPU-rebake on join.
-- Template/personalize edits still force-rebake via CacheIconForTemplate(..., true).
function ix.itemforge.TryLoadCachedIcon(uniqueID, t)
	if not uniqueID then
		return false
	end

	if getMemoryIcon(uniqueID) then
		return true
	end

	local dir, fileName = resolveForgeIconDiskFile(uniqueID, t)

	if not fileName then
		return false
	end

	local mat = loadForgeIconMaterial("../data/" .. dir .. "/" .. fileName)

	if not mat then
		return false
	end

	rememberIconMaterial(uniqueID, mat)
	return true
end

-- Override ikon:GetIcon so forge / live-ikon items read from the namespaced hash cache.
do
	local oldGetIcon = ikon and ikon.GetIcon
	if ikon and ikon.GetIcon then
		function ikon:GetIcon(name)
			if not (name and name ~= "") then return false end
			if not isForgeUID(name) then
				return oldGetIcon(self, name)
			end

			local cached = getMemoryIcon(name)
			if cached then
				return cached
			end

			-- Bake already in flight: do not file.Find / Material every Paint frame.
			if isIconBakePending(name) then
				return false
			end

			-- Prefer exact/soft disk file when we know the current template/def.
			local t = ix.itemforge.templates and ix.itemforge.templates[name]
			if not (t and t.model) then
				local def = ix.item and ix.item.list and ix.item.list[name]
				if def and def.isForgeItem and def.forgeTemplate and def.forgeTemplate.model then
					t = def.forgeTemplate
				elseif def and itemDefNeedsLiveIkon(def) then
					t = def
				end
			end

			if ix.itemforge.TryLoadCachedIcon(name, t) then
				return getMemoryIcon(name) or false
			end

			return false
		end
	end
end

-- Re-cache inventory icon when template is saved/created (bakes skin + bodygroups into the cached icon).
-- Runs render + capture inside PostRender so render.Capture works (current render target = ikon.RT).
-- Normalize pos/ang from template (may be tables after net.ReadTable instead of Vector/Angle)
local function normalizeIconCam(iconCam)
	if not iconCam then return nil end
	local pos = iconCam.pos or iconCam.cam_pos
	local ang = iconCam.ang or iconCam.cam_ang
	local fov = iconCam.fov or iconCam.cam_fov
	if not pos and not ang and not (fov and fov > 0) then return nil end
	local out = {}
	if pos then
		if type(pos) == "table" then
			out.pos = Vector(tonumber(pos.x or pos[1]) or 0, tonumber(pos.y or pos[2]) or 0, tonumber(pos.z or pos[3]) or 0)
		else
			out.pos = pos
		end
	end
	if ang then
		if type(ang) == "table" then
			out.ang = Angle(tonumber(ang.p or ang[1]) or 0, tonumber(ang.y or ang[2]) or 0, tonumber(ang.r or ang[3]) or 0)
		else
			out.ang = ang
		end
	end
	if fov and fov > 0 then out.fov = tonumber(fov) end
	return out
end

-- Create a ClientsideModel that picks up addon MDL replacements.
-- SpawnIcon's materials/spawnicons cache often keeps the pre-replace mesh; cycling the model
-- forces the studio header to reload from the currently mounted file.
local function createLiveIconModel(mdl)
	if not mdl or mdl == "" or not util.IsValidModel(mdl) then
		return NULL
	end

	util.PrecacheModel(mdl)

	local ent = ClientsideModel(mdl, RENDERGROUP_BOTH)
	if not IsValid(ent) then
		return NULL
	end

	ent:SetNoDraw(true)
	-- Flush any studio data bound to this path before the replacement addon mounted.
	ent:SetModel("models/error.mdl")
	ent:SetModel(mdl)

	return ent
end

-- One bake at a time — shared PostRender/RT races were writing the wrong model into other items' icons.
-- (iconBakeQueue / iconBakeBusy declared above NotifyIconBaked)

local function pumpIconBakeQueue()
	if iconBakeBusy then return end
	local job = table.remove(iconBakeQueue, 1)
	if not job then return end

	iconBakeBusy = true
	local uniqueID, t, dir = job.uniqueID, job.t, job.dir
	local w = (t.width and t.width > 0) and t.width or 1
	local h = (t.height and t.height > 0) and t.height or 1
	local iconCam = normalizeIconCam(t.iconCam)
	local skin = tonumber(rawget(t, "skin")) or tonumber(t.skin) or 0
	local bodygroup = istable(rawget(t, "bodygroup")) and rawget(t, "bodygroup") or {}
	local material = rawget(t, "material")
	local submaterial = rawget(t, "submaterial")
	local colorSrc = rawget(t, "color")

	local function resolveBodygroupIndex(ent, key)
		local idx = tonumber(key)
		if idx ~= nil then
			return idx
		end
		if ent.FindBodygroupByName then
			return ent:FindBodygroupByName(tostring(key))
		end
		return nil
	end

	local function applyAppearance(ent)
		if not IsValid(ent) then return end

		ent:SetSkin(skin)

		for k, v in pairs(bodygroup) do
			local idx = resolveBodygroupIndex(ent, k)
			if idx ~= nil and idx >= 0 then
				ent:SetBodygroup(idx, tonumber(v) or 0)
			end
		end

		local bakeColor = colorSrc
		local modR, modG, modB = 1, 1, 1
		local bakeAlpha = 255
		if isfunction(IsColor) and IsColor(bakeColor) then
			modR, modG, modB = bakeColor.r / 255, bakeColor.g / 255, bakeColor.b / 255
			bakeAlpha = math.Clamp(tonumber(bakeColor.a) or 255, 0, 255)
			bakeColor = { r = bakeColor.r, g = bakeColor.g, b = bakeColor.b, a = bakeAlpha }
		elseif istable(bakeColor) and (bakeColor.r ~= nil or bakeColor[1] ~= nil) then
			modR = (tonumber(bakeColor.r ~= nil and bakeColor.r or bakeColor[1]) or 255) / 255
			modG = (tonumber(bakeColor.g ~= nil and bakeColor.g or bakeColor[2]) or 255) / 255
			modB = (tonumber(bakeColor.b ~= nil and bakeColor.b or bakeColor[3]) or 255) / 255
			local aSrc = bakeColor.a ~= nil and bakeColor.a or bakeColor[4]
			bakeAlpha = math.Clamp(tonumber(aSrc) or 255, 0, 255)
			bakeColor = {
				r = modR * 255,
				g = modG * 255,
				b = modB * 255,
				a = bakeAlpha,
			}
		else
			bakeColor = nil
			bakeAlpha = 255
		end

		ent:SetMaterial("")
		local matCount = 0
		if ent.GetMaterials then
			local mats = ent:GetMaterials()
			if istable(mats) then matCount = #mats end
		end
		for i = 0, math.max(matCount - 1, 31) do
			ent:SetSubMaterial(i, "")
		end

		if ix.itemforge.ApplyMaterialSubmaterialColor then
			ix.itemforge.ApplyMaterialSubmaterialColor(ent, material, submaterial, bakeColor)
		end

		if ent.SetRenderMode then
			if bakeAlpha < 255 and RENDERMODE_TRANSCOLOR ~= nil then
				ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
			elseif RENDERMODE_NORMAL ~= nil then
				ent:SetRenderMode(RENDERMODE_NORMAL)
			end
		end

		render.SetColorModulation(modR, modG, modB)
		render.SetBlend(bakeAlpha / 255)
	end

	local function finishBake()
		ikon.requestList = ikon.requestList or {}
		ikon.requestList[uniqueID] = nil
		iconBakeQueued[uniqueID] = nil
		iconBakeBusy = false
		timer.Simple(0, pumpIconBakeQueue)
	end

	ikon.requestList = ikon.requestList or {}
	ikon.requestList[uniqueID] = true
	iconBakeQueued[uniqueID] = true

	local ent = createLiveIconModel(t.model)
	if not IsValid(ent) then
		finishBake()
		return
	end
	applyAppearance(ent)

	-- Respect intentional color alpha; only clamp accidental blend leaks when alpha is solid.
	local oldDrawModel = ent.DrawModel
	if isfunction(oldDrawModel) then
		ent.DrawModel = function(e, ...)
			local col = e.GetColor and e:GetColor()
			local a = (col and tonumber(col.a)) or 255
			if a >= 255 then
				if e.SetRenderMode and RENDERMODE_NORMAL ~= nil then
					e:SetRenderMode(RENDERMODE_NORMAL)
				end
				render.SetBlend(1)
			else
				if e.SetRenderMode and RENDERMODE_TRANSCOLOR ~= nil then
					e:SetRenderMode(RENDERMODE_TRANSCOLOR)
				end
				render.SetBlend(math.Clamp(a, 0, 255) / 255)
			end
			oldDrawModel(e, ...)
			render.SetBlend(1)
			render.SetColorModulation(1, 1, 1)
		end
	end

	local capW, capH = w * 64, h * 64
	local hookName = "ixItemForgeCacheIcon_" .. tostring(uniqueID) .. "_" .. tostring(CurTime())
	local once = false

	hook.Add("PostRender", hookName, function()
		if once then return end
		once = true
		hook.Remove("PostRender", hookName)

		local oldEntity = ikon.renderEntity
		ikon.renderEntity = ent
		ikon.curWidth = w
		ikon.curHeight = h
		ikon.renderModel = t.model
		ikon.info = {
			pos = iconCam and iconCam.pos or nil,
			ang = iconCam and iconCam.ang or nil,
			fov = iconCam and iconCam.fov or nil,
			drawHook = applyAppearance,
		}

		local capturedIcon
		local ok, err = pcall(function()
			render.PushRenderTarget(ikon.RT)
			render.SetBlend(1)
			render.SetColorModulation(1, 1, 1)
			if render.OverrideBlend then render.OverrideBlend(false) end
			ikon.rendering = true
			ikon:renderHook()
			ikon.rendering = nil
			render.SetBlend(1)
			render.SetColorModulation(1, 1, 1)
			if render.OverrideBlend then render.OverrideBlend(false) end
			capturedIcon = render.Capture({
				format = "png",
				alpha = true,
				x = 0,
				y = 0,
				w = capW,
				h = capH,
			})
			render.PopRenderTarget()
		end)

		ikon.info = nil
		ikon.renderEntity = oldEntity
		if IsValid(ent) then ent:Remove() end

		if not ok then
			ErrorNoHalt("[ItemForge] Icon render failed for " .. tostring(uniqueID) .. ": " .. tostring(err) .. "\n")
		elseif capturedIcon and #capturedIcon > 0 then
			local hash = ix.itemforge.GetIconAppearanceHash(t)
			local hashedName = forgeIconFileName(uniqueID, hash)
			local iconPath = dir .. "/" .. hashedName
			local dataPath = "../data/" .. iconPath

			-- Drop stale hashes / legacy timestamp files for this UID.
			for _, f in pairs(file.Find(dir .. "/" .. uniqueID .. "_h*.png", "DATA") or {}) do
				if f ~= hashedName then
					file.Delete(dir .. "/" .. f)
				end
			end

			for _, f in pairs(file.Find(dir .. "/" .. uniqueID .. "_v*.png", "DATA") or {}) do
				file.Delete(dir .. "/" .. f)
			end

			file.Write(iconPath, capturedIcon)

			timer.Simple(0.05, function()
				if not ikon then return end

				ikon.cache = ikon.cache or {}
				ikon.cache[getForgeIconCacheKey(uniqueID)] = nil
				ikon.cache[uniqueID] = nil

				local mat = loadForgeIconMaterial(dataPath)

				if mat then
					rememberIconMaterial(uniqueID, mat)
					ix.itemforge.NotifyIconBaked(uniqueID)
				else
					iconBakeQueued[uniqueID] = nil
				end
			end)
		end

		finishBake()
	end)
end

--- Build a bake source table from one item instance (model/skin/cam overrides included).
function ix.itemforge.BuildInstanceIconSource(item)
	if not istable(item) then return nil end

	local def = item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID]
	local mdl = (isfunction(item.GetModel) and item:GetModel())
		or (item.GetData and item:GetData("model", nil))
		or item.model
		or (def and def.model)

	if not isstring(mdl) or mdl == "" then
		return nil
	end

	local skin = (isfunction(item.GetSkin) and item:GetSkin())
		or (item.GetData and item:GetData("skin", nil))
		or item.skin
		or (def and def.skin)
		or 0

	local function dataOrDef(key)
		local v = item.GetData and item:GetData(key, nil) or nil
		if v ~= nil then return v end
		if istable(item.data) and item.data[key] ~= nil then return item.data[key] end
		return def and def[key] or nil
	end

	local w = tonumber(item.GetData and item:GetData("gridW", nil)) or tonumber(item.width) or (def and def.width) or 1
	local h = tonumber(item.GetData and item:GetData("gridH", nil)) or tonumber(item.height) or (def and def.height) or 1

	return {
		model = mdl,
		skin = tonumber(skin) or 0,
		width = math.max(1, math.floor(w)),
		height = math.max(1, math.floor(h)),
		bodygroup = dataOrDef("bodygroup"),
		submaterial = dataOrDef("submaterial"),
		material = dataOrDef("material"),
		color = dataOrDef("color"),
		iconCam = dataOrDef("iconCam") or (def and def.iconCam) or nil,
	}
end

--- Whether this instance should use ikon/exRender painting (instance override wins).
function ix.itemforge.ResolveInstanceExRender(item)
	if not istable(item) then return false end

	-- Explicit instance override always wins (including false → SpawnIcon).
	if istable(item.data) and item.data.exRender ~= nil then
		return item.data.exRender and true or false
	end

	local v = item.GetData and item:GetData("exRender", nil) or nil
	if v ~= nil then
		return v and true or false
	end

	-- Instance iconCam from Icon Forge: use ikon (SpawnIconEx over-zooms the same FOV).
	local instCam = item.GetData and item:GetData("iconCam", nil) or (istable(item.data) and item.data.iconCam)
	if istable(instCam) and (instCam.pos or instCam.ang or instCam.fov or instCam.cam_pos or instCam.cam_ang or instCam.cam_fov) then
		return true
	end

	local def = item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID]
	if def and ix.itemforge.DefShouldExRender then
		return ix.itemforge.DefShouldExRender(def) and true or false
	end

	return def and (def.exRender == true or itemDefHasIconCam(def))
end

--- True when appearance differs from a plain definition bake (needs per-instance cache).
function ix.itemforge.InstanceNeedsCustomIcon(item)
	if not istable(item) or not item.GetData then return false end

	local function has(key)
		local v = item:GetData(key, nil)
		if v == nil and istable(item.data) then v = item.data[key] end
		if v == nil or v == "" then return false end
		if istable(v) and table.IsEmpty(v) then return false end
		return true
	end

	return has("model") or has("skin") or has("bodygroup") or has("submaterial")
		or has("material") or has("color") or has("iconCam")
		or has("gridW") or has("gridH")
		or (istable(item.data) and item.data.exRender ~= nil)
end

--- Queue / reuse a per-instance baked icon. Returns material or false while baking.
function ix.itemforge.GetOrBakeInstanceIcon(item, force)
	if not istable(item) or not ikon then return false end

	local cacheId = ix.itemforge.GetInstanceIconCacheID and ix.itemforge.GetInstanceIconCacheID(item)
	local src = ix.itemforge.BuildInstanceIconSource(item)
	if not cacheId or not src or not src.model then return false end

	if not force then
		local cached = getMemoryIcon(cacheId)
		if cached then
			return cached
		end

		if ix.itemforge.TryLoadCachedIcon(cacheId, src) then
			return getMemoryIcon(cacheId) or false
		end

		-- Already baking — ExtraPaint calls this every frame; do not re-queue / re-hash.
		if isIconBakePending(cacheId) then
			return false
		end
	end

	ix.itemforge.CacheIconForTemplate(cacheId, src, force == true)
	return false
end

function ix.itemforge.CacheIconForTemplate(uniqueID, t, force)
	if not uniqueID or not t or not t.model or not util.IsValidModel(t.model) then return end
	if not ikon or not ikon.RT then return end

	if force and ikon.cache then
		ikon.cache[getForgeIconCacheKey(uniqueID)] = nil
		ikon.cache[uniqueID] = nil
	end

	-- Memory hit: nothing to bake.
	if not force and getMemoryIcon(uniqueID) then
		return
	end

	-- Exact hash hit: skip GPU bake. Material loads lazily in GetIcon when painted.
	if not force and ix.itemforge.HasCachedIconFile(uniqueID, t) then
		return
	end

	-- Soft disk hit (older hash / float drift): paint path can load it; do not rebake
	-- unless the caller forced a refresh (template save / personalize / ix_bakeicons).
	if not force and ix.itemforge.HasAnyCachedIconFile(uniqueID) then
		return
	end

	-- Already queued or capturing this UID (force still replaces the queued source).
	if not force and isIconBakePending(uniqueID) then
		return
	end

	if force then
		for i = #iconBakeQueue, 1, -1 do
			if iconBakeQueue[i].uniqueID == uniqueID then
				table.remove(iconBakeQueue, i)
			end
		end

		iconBakeQueued[uniqueID] = nil

		if ikon.requestList then
			ikon.requestList[uniqueID] = nil
		end
	end

	local schemaName = Schema and Schema.folder or "schema"
	file.CreateDir("helix/icons")
	file.CreateDir("helix/icons/" .. schemaName)
	local dir = getForgeIconDir and getForgeIconDir(schemaName) or ("helix/icons/" .. schemaName)
	file.CreateDir(dir)

	iconBakeQueued[uniqueID] = true
	iconBakeQueue[#iconBakeQueue + 1] = {
		uniqueID = uniqueID,
		t = t,
		dir = dir,
	}
	pumpIconBakeQueue()
end

-- Re-queue icon bakes for every forge template (and forge item defs). Use console: ix_bakeicons
function ix.itemforge.RebakeAllForgeIcons()
	if not ikon or not ikon.RT then
		print("[Item Forge] ix_bakeicons: ikon not ready yet (load into a map / wait for Helix).")
		return 0
	end
	local seen = {}
	local n = 0
	local function queueBake(uid, t)
		if not uid or uid == "" then return end
		if seen[uid] then return end
		if not t or not t.model or not util.IsValidModel(t.model) then return end
		seen[uid] = true
		ikon.cache = ikon.cache or {}
		ikon.cache[getForgeIconCacheKey(uid)] = nil
		ikon.cache[uid] = nil
		ix.itemforge.CacheIconForTemplate(uid, t, true) -- force: console rebake
		n = n + 1
	end
	for uid, t in pairs(ix.itemforge.templates or {}) do
		if t and t.model then
			queueBake(t.uniqueID or uid, t)
		end
	end
	if ix.item and ix.item.list then
		for uid, def in pairs(ix.item.list) do
			if def and def.isForgeItem and def.forgeTemplate and def.forgeTemplate.model then
				queueBake(uid, def.forgeTemplate)
			elseif def and itemDefNeedsLiveIkon(def) and def.model then
				queueBake(uid, def)
			end
		end
	end
	print("[Item Forge] ix_bakeicons: queued " .. tostring(n) .. " icon bake(s) (async).")
	-- Captures run in PostRender; refresh open inventory shortly after so slots reload materials.
	timer.Simple(1.5, function()
		if not ix.itemforge.RefreshAllIconsInPanel then return end
		local lp = LocalPlayer()
		if IsValid(lp) then
			ix.itemforge.RefreshAllIconsInPanel(ix.gui.inv1)
			local char = lp.GetCharacter and lp:GetCharacter()
			if char and char.GetInventory then
				local inv = char:GetInventory()
				if inv and inv.GetID then
					ix.itemforge.RefreshAllIconsInPanel(ix.gui["inv" .. inv:GetID()])
				end
			end
		end
		if IsValid(ix.gui.openedStorage) and IsValid(ix.gui.openedStorage.storageInventory) then
			ix.itemforge.RefreshAllIconsInPanel(ix.gui.openedStorage.storageInventory)
		end
	end)
	return n
end

concommand.Add("ix_bakeicons", function()
	ix.itemforge.RebakeAllForgeIcons()
end)

-- Schema / hardcoded items with forge-style appearance must use exRender (ikon bake),
-- not Helix SpawnIcon — SpawnIcon cannot show material, submaterial, or color tints.

-- NEVER assign ExtraPaint = nil: Haven ItemIconPaint calls self:ExtraPaint and a nil
-- instance field shadows the class method → "attempt to call method ExtraPaint (a nil value)".
local function restoreDefaultExtraPaint(panel)
	if not IsValid(panel) then return end
	panel.ExtraPaint = function() end
	if IsValid(panel.Icon) then
		panel.Icon:SetVisible(true)
	end
end

local function installIkonExtraPaint(panel, item)
	if not IsValid(panel) or not item or not item.uniqueID then return end
	if IsValid(panel.Icon) then
		panel.Icon:SetVisible(false)
	end

	-- Capture ids, not a stale closure over a replaced item table after drop/pickup.
	local itemID = (item.GetID and item:GetID()) or item.id
	local uid = item.uniqueID
	local width = math.max(1, tonumber(item.width) or 1)
	local height = math.max(1, tonumber(item.height) or 1)

	panel.ExtraPaint = function(this, panelX, panelY)
		if IsValid(this.Icon) then
			this.Icon:SetVisible(false)
		end
		if not ikon then return end

		local live = (itemID and ix.item.instances and ix.item.instances[itemID]) or item
		local useInstance = ix.itemforge.ResolveInstanceExRender
			and ix.itemforge.ResolveInstanceExRender(live)
			and ix.itemforge.InstanceNeedsCustomIcon
			and ix.itemforge.InstanceNeedsCustomIcon(live)

		local exIcon = false
		local paintId = uid

		if useInstance and ix.itemforge.GetOrBakeInstanceIcon then
			paintId = (ix.itemforge.GetInstanceIconCacheID and ix.itemforge.GetInstanceIconCacheID(live)) or uid
			exIcon = ix.itemforge.GetOrBakeInstanceIcon(live, false)
		else
			exIcon = ikon:GetIcon(uid)
		end

		if exIcon then
			local rotated = ix.item.IconShouldDrawRotated and ix.item.IconShouldDrawRotated(this, live)

			if rotated == nil and live.GetData then
				rotated = live:GetData("rotated", false) and true or false
			end

			surface.SetMaterial(exIcon)
			surface.SetDrawColor(255, 255, 255, 255)

			-- The bake is framed for the unrotated shape. Turn that picture
			-- into the swapped slot instead of stretching it.
			if rotated then
				surface.DrawTexturedRectRotated(panelX * 0.5, panelY * 0.5, panelY, panelX, 90)
			else
				surface.DrawTexturedRect(0, 0, panelX, panelY)
			end
		elseif not isIconBakePending(paintId) then
			-- Missing bake: queue once. Personalized instances must not fall back to
			-- the definition uniqueID bake (that was the drop→pickup "reset" look).
			if useInstance and ix.itemforge.GetOrBakeInstanceIcon then
				ix.itemforge.GetOrBakeInstanceIcon(live, false)
			else
				local mdl = (isfunction(live.GetModel) and live:GetModel()) or live.model
				local def = ix.item and ix.item.list and ix.item.list[uid]
				local bakeSrc = (def and def.isForgeItem and def.forgeTemplate) or def or live

				if bakeSrc and bakeSrc.model then
					ix.itemforge.CacheIconForTemplate(uid, bakeSrc)
				else
					local cam = (live.GetData and live:GetData("iconCam", nil)) or live.iconCam
					ikon:renderIcon(uid, width, height, mdl, cam)
				end
			end
		end
	end
end

local function clearWrongInstanceExRender(item)
	if not item then return end
	local def = item.uniqueID and ix.item.list and ix.item.list[item.uniqueID]
	if defShouldExRender(def) then
		item._ixForgeForcedExRender = nil
		-- Ensure def flag exists so Helix AddIcon takes the ikon path.
		if def and itemDefNeedsLiveIkon(def) then
			def.exRender = true
		end
		return
	end
	-- Strip instance-level forced exRender from the old "all icons through ikon" patch.
	-- Use nil (remove key) — never false — so def.exRender can still be seen via __index.
	if rawget(item, "exRender") ~= nil or item._ixForgeForcedExRender then
		item.exRender = nil
		item._ixForgeForcedExRender = nil
	end
end

local function markAppearanceDefsExRender()
	if not ix.item or not ix.item.list then return end
	for _, def in pairs(ix.item.list) do
		if def and itemDefNeedsLiveIkon(def) then
			def.exRender = true
		end
	end
end

--- Queue live-ikon bakes, but skip UIDs that already have a valid hash file.
-- Spreads work across frames so CharacterLoaded doesn't hitch for 30–60s.
-- Uses file.Exists only (no Material) when deciding what to queue.
local function queueAppearanceIconBakes(opts)
	if not ix.item or not ix.item.list then return end

	opts = istable(opts) and opts or {}
	local force = opts.force == true
	local pending = {}
	local seen = {}

	local function consider(uid, src)
		if not uid or uid == "" or seen[uid] or not src or not src.model or src.model == "" then
			return
		end

		-- Do not call util.IsValidModel here — validating the whole library hitchs reconnects.
		-- Invalid models fail later inside CacheIconForTemplate / the bake job.
		seen[uid] = true

		if force or not ix.itemforge.HasCachedIconFile(uid, src) then
			pending[#pending + 1] = {uid = uid, def = src}
		end
	end

	for uid, def in pairs(ix.item.list) do
		if def and itemDefNeedsLiveIkon(def) then
			consider(uid, def)
		end
	end

	for uid, t in pairs(ix.itemforge.templates or {}) do
		consider((t and (t.uniqueID or uid)) or uid, t)
	end

	if #pending == 0 then
		return 0
	end

	local idx = 1
	-- One enqueue per tick is enough: pumpIconBakeQueue already serializes GPU work.
	local perTick = math.Clamp(tonumber(opts.perTick) or 1, 1, 4)
	local interval = math.max(0.08, tonumber(opts.interval) or 0.12)
	local timerName = "ixItemForgeIconBakeSpread"

	timer.Remove(timerName)
	timer.Create(timerName, interval, 0, function()
		-- Don't pile into the GPU queue while a capture is in flight.
		if iconBakeBusy or #iconBakeQueue > 2 then
			return
		end

		local budget = perTick

		while budget > 0 and idx <= #pending do
			local row = pending[idx]
			idx = idx + 1
			budget = budget - 1

			if row and row.uid and row.def then
				ix.itemforge.CacheIconForTemplate(row.uid, row.def, force)
			end
		end

		if idx > #pending then
			timer.Remove(timerName)
		end
	end)

	return #pending
end

local function rebuildInventoryPanel(panel)
	if not IsValid(panel) or not panel.SetInventory then return false end
	local inv = panel.invID and ix.item.inventories and ix.item.inventories[panel.invID]
	if not inv then return false end

	if panel.panels then
		for _, icon in pairs(panel.panels) do
			if IsValid(icon) then icon:Remove() end
		end
		panel.panels = {}
	end

	panel:SetInventory(inv)
	return true
end

--- Clear leftover forced-exRender on plain items and rebuild open inventories.
-- opts.light = true: skip WorldPanel deep scan (use on CharacterLoaded / routine passes).
-- opts.soft = true: mark + clear only; do not SetInventory rebuild.
function ix.itemforge.RepairInventoryIcons(opts)
	if not CLIENT then return end

	opts = istable(opts) and opts or {}
	local light = opts.light == true or opts.soft == true
	local soft = opts.soft == true

	markAppearanceDefsExRender()

	if ix.item and ix.item.instances then
		for _, item in pairs(ix.item.instances) do
			clearWrongInstanceExRender(item)
		end
	end

	-- Drop polluted default-ikon cache entries for plain items only (shared RT races).
	if ikon and ikon.cache then
		for key, _ in pairs(ikon.cache) do
			local uid = tostring(key)
			if not string.find(uid, "@forge@", 1, true) then
				local def = ix.item and ix.item.list and ix.item.list[uid]
				if not defShouldExRender(def) then
					ikon.cache[key] = nil
				end
			end
		end
	end

	if soft then
		return 0
	end

	local seen = {}
	local rebuilt = 0

	local function tryRebuild(panel)
		if not IsValid(panel) or seen[panel] then return end
		seen[panel] = true
		if rebuildInventoryPanel(panel) then
			rebuilt = rebuilt + 1
		end
	end

	tryRebuild(ix.gui.inv1)
	local lp = LocalPlayer()
	if IsValid(lp) then
		local char = lp.GetCharacter and lp:GetCharacter()
		local inv = char and char.GetInventory and char:GetInventory()
		if inv and inv.GetID then
			tryRebuild(ix.gui["inv" .. inv:GetID()])
		end
	end
	if IsValid(ix.gui.openedStorage) and IsValid(ix.gui.openedStorage.storageInventory) then
		tryRebuild(ix.gui.openedStorage.storageInventory)
	end

	-- Full WorldPanel walk is expensive and was a common source of the "big stutter at the end".
	if not light then
		local function scanChildren(parent, depth)
			if not IsValid(parent) or depth > 8 then return end
			for _, pnl in ipairs(parent:GetChildren() or {}) do
				if IsValid(pnl) and pnl.panels and pnl.invID and pnl.SetInventory then
					tryRebuild(pnl)
				end
				scanChildren(pnl, depth + 1)
			end
		end
		scanChildren(vgui.GetWorldPanel(), 0)
	end

	if rebuilt > 0 then
		print("[Item Forge] RepairInventoryIcons: rebuilt " .. tostring(rebuilt) .. " inventory panel(s).")
	end

	return rebuilt
end

-- Helix SetupRotatedIcon, when rotated, does ikon:GetIcon(uniqueID) and ignores
-- per-instance bakes. Keep Helix for plain SpawnIcons; for live-ikon / personalized
-- items, always paint through our ExtraPaint (it already handles rotation).
local function patchSetupRotatedIconForInstanceIcons()
	if not ix.item or not isfunction(ix.item.SetupRotatedIcon) then
		return
	end

	if ix.item.SetupRotatedIcon == ix.itemforge._wrappedSetupRotatedIcon then
		return
	end

	local oldSetup = ix.item.SetupRotatedIcon

	local function wrappedSetup(panel, itemTable)
		oldSetup(panel, itemTable)

		if not IsValid(panel) or not itemTable then
			return
		end

		local live = itemTable
		local itemID = (itemTable.GetID and itemTable:GetID()) or itemTable.id

		if itemID and ix.item.instances and ix.item.instances[itemID] then
			live = ix.item.instances[itemID]
		end

		local def = live.uniqueID and ix.item.list and ix.item.list[live.uniqueID]
		local useInstance = ix.itemforge.ResolveInstanceExRender
			and ix.itemforge.ResolveInstanceExRender(live)
			and ix.itemforge.InstanceNeedsCustomIcon
			and ix.itemforge.InstanceNeedsCustomIcon(live)
		local usesLiveIkon = useInstance or defShouldExRender(def)

		if not usesLiveIkon then
			return
		end

		-- Make sure the captured base is our instance-aware painter.
		installIkonExtraPaint(panel, live)
		local base = panel.ExtraPaint

		local paint = function(this, width, height)
			if IsValid(this.Icon) then
				this.Icon:SetVisible(false)
			end

			base(this, width, height)
		end

		panel.ixRotatedIconBase = base
		panel.ixRotatedIconPaint = paint
		panel.ExtraPaint = paint
	end

	ix.itemforge._wrappedSetupRotatedIcon = wrappedSetup
	ix.item.SetupRotatedIcon = wrappedSetup
end

-- Guard AddIcon: instance leftovers from the old "force every item through ikon" patch
-- must not re-enable ExtraPaint for plain items (shared RT → one icon everywhere).
local function patchInventoryAddIconExRenderGuard()
	patchSetupRotatedIconForInstanceIcons()

	local function patchPanel(panelName)
		local tbl = vgui.GetControlTable(panelName)
		if not tbl or not tbl.AddIcon or tbl._ixForgeExRenderGuard then return end
		tbl._ixForgeExRenderGuard = true
		local oldAddIcon = tbl.AddIcon

		function tbl:AddIcon(model, x, y, w, h, skin, bodygroups)
			local inventory = ix.item.inventories and self.invID and ix.item.inventories[self.invID]
			local itemTable = inventory and inventory.GetItemAt and inventory:GetItemAt(x, y)
			if itemTable then
				local def = itemTable.uniqueID and ix.item.list and ix.item.list[itemTable.uniqueID]
				clearWrongInstanceExRender(itemTable)
				if not defShouldExRender(def) and rawget(itemTable, "exRender") ~= nil then
					itemTable.exRender = nil
				end
			end
			local panel = oldAddIcon(self, model, x, y, w, h, skin, bodygroups)
			if IsValid(panel) then
				local item = panel.GetItemTable and panel:GetItemTable() or itemTable
				local def = item and item.uniqueID and ix.item.list and ix.item.list[item.uniqueID]
				local useInstance = item and ix.itemforge.ResolveInstanceExRender
					and ix.itemforge.ResolveInstanceExRender(item)
					and ix.itemforge.InstanceNeedsCustomIcon
					and ix.itemforge.InstanceNeedsCustomIcon(item)

				if defShouldExRender(def) or useInstance then
					-- Helix may have missed ExtraPaint if instance shadowed exRender earlier.
					installIkonExtraPaint(panel, item)
				else
					restoreDefaultExtraPaint(panel)
				end

				-- restoreDefaultExtraPaint / installIkonExtraPaint replace ExtraPaint after
				-- Helix already wrapped it for rotation. Put the rotate paint back
				-- (our SetupRotatedIcon wrap keeps instance icons on rotate).
				if item and ix.item.SetupRotatedIcon then
					ix.item.SetupRotatedIcon(panel, item)
				end
			end
			return panel
		end
	end

	patchPanel("ixInventory")
	patchPanel("ixGridInventory")
end

local function ensureAppearanceExRender(opts)
	if not ix.item or not ix.item.list then return end

	opts = istable(opts) and opts or {}

	markAppearanceDefsExRender()
	patchInventoryAddIconExRenderGuard()
	queueAppearanceIconBakes(opts)

	-- Soft/light by default — full WorldPanel rebuild only when explicitly requested.
	if opts.repair != false then
		ix.itemforge.RepairInventoryIcons({
			light = opts.fullRepair != true,
			soft = opts.softRepair == true
		})
	end
end

hook.Add("InitializedPlugins", "ixItemForgeAppearanceIcons", function()
	timer.Simple(0.5, function()
		-- Menu-safe: patch AddIcon only. Do not walk ix.item.list / bake icons here.
		patchInventoryAddIconExRenderGuard()
	end)
end)

hook.Add("CharacterLoaded", "ixItemForgeRepairIcons", function()
	timer.Simple(0.5, function()
		if ix.itemforge.StartBackgroundDiskHydrate then
			ix.itemforge.StartBackgroundDiskHydrate()
		end
	end)

	timer.Simple(1.25, function()
		patchInventoryAddIconExRenderGuard()
		markAppearanceDefsExRender()
		-- Soft only: no SetInventory rebuild, no full-library icon walk on every load.
		if ix.itemforge.RepairInventoryIcons then
			ix.itemforge.RepairInventoryIcons({soft = true})
		end
	end)
end)

concommand.Add("ix_fixicons", function(client)
	patchInventoryAddIconExRenderGuard()
	markAppearanceDefsExRender()
	queueAppearanceIconBakes({perTick = 1, interval = 0.1})
	-- Manual repair: full WorldPanel scan is OK here (user asked for it).
	ix.itemforge.RepairInventoryIcons({})
	local ply = IsValid(client) and client or LocalPlayer()
	if IsValid(ply) and ply.Notify then
		ply:Notify("Inventory icons repaired. Re-open your inventory if some slots still look wrong.")
	end
end)

-- cache current theme table (default or loaded by name)
ix.itemforge.themes = ix.itemforge.themes or {}
ix.itemforge.currentTheme = ix.itemforge.currentTheme or ix.itemforge.themes.default

function ix.itemforge.GetTheme()
    if not ix.itemforge.currentTheme then
        ix.itemforge.LoadTheme()
    end
    return ix.itemforge.currentTheme or ix.itemforge.themes.default
end

function ix.itemforge.LoadTheme()
    local name = ix.config.Get("itemforge_theme", "default")
    if ix.itemforge.themes[name] then
        ix.itemforge.currentTheme = ix.itemforge.themes[name]
        return ix.itemforge.currentTheme
    end
    ix.itemforge.currentTheme = ix.itemforge.themes.default
    return ix.itemforge.currentTheme
end

-- scale factor from base res so ui doesn't break on different resolutions
function ix.itemforge.Scale()
    local w, h = ScrW(), ScrH()
    local bw, bh = ix.itemforge.baseWidth or 1920, ix.itemforge.baseHeight or 1080
    return math.min(w / bw, h / bh, 1.5)
end

net.Receive("ixItemForgeOpen", function()
    ix.itemforge.LoadTheme()
    if IsValid(ix.gui.itemforge) then
        ix.gui.itemforge:Remove()
    end
    ix.gui.itemforge = vgui.Create("ixItemForgeFrame")
    ix.gui.itemforge:RequestData()
end)

-- accumulate chunked forge data; server sends templates in batches, then functions, backup, qualities, then "" for complete
ix.itemforge._pendingForgeData = ix.itemforge._pendingForgeData or {}

function ix.itemforge.ApplyForgeTemplateBatch(batch, pending, repairDeferred)
    if not batch then return end
    ix.itemforge.templates = ix.itemforge.templates or {}
    pending = pending or ix.itemforge._pendingForgeData
    pending.templates = pending.templates or {}

    for uid, tbl in pairs(batch) do
        if uid and tbl then
            if not tbl.uniqueID or tbl.uniqueID == "" then
                tbl.uniqueID = uid
            end
            ix.itemforge.templates[uid] = tbl
            pending.templates[uid] = tbl
            if ix.itemforge.CacheStoreEntry then
                ix.itemforge.CacheStoreEntry("templates", uid, tbl)
            end
            if ix.itemforge.EnsureTemplateRegisteredClient then
                ix.itemforge.EnsureTemplateRegisteredClient(tbl)
            elseif ix.itemforge.RegisterTemplateClient then
                ix.itemforge.RegisterTemplateClient(tbl)
            end
        end
    end

    -- Defer panel rebinds to afterForgeLibraryReady — per-batch rebinds were a major hitch source.
    if repairDeferred == true then
        ix.itemforge._needsDeferredInvRepair = true
    end
end

net.Receive("ixItemForgeSendData", function()
    local part = net.ReadString()
    local pending = ix.itemforge._pendingForgeData
    if part == "" then
        -- complete: fold streamed chunks onto anything already loaded from the schema cache
        local report = ix.itemforge._cacheReport
        -- Only templates/backup that arrived on the wire this stream — disk hydrate already owns the rest.
        local streamedTemplates = pending.templates
        local streamedBackup = pending.backup

        if istable(streamedTemplates) and next(streamedTemplates) == nil then
            streamedTemplates = nil
        end

        if istable(streamedBackup) and next(streamedBackup) == nil then
            streamedBackup = nil
        end

        local warmCacheHit = istable(report)
            and report.fullTemplates != true
            and report.fullBackup != true
            and (tonumber(report.cachedTemplates) or 0) > 0
            and streamedTemplates == nil
            and streamedBackup == nil

        ix.itemforge.templates = ix.itemforge.templates or {}
        if not report or report.fullTemplates then
            if streamedTemplates then
                ix.itemforge.templates = streamedTemplates
            end
        else
            for uid, row in pairs(streamedTemplates or {}) do
                ix.itemforge.templates[uid] = row
            end
        end

        ix.itemforge.backup = ix.itemforge.backup or {}
        if streamedBackup then
            if not report or report.fullBackup then
                ix.itemforge.backup = streamedBackup
            else
                for uid, row in pairs(streamedBackup) do
                    ix.itemforge.backup[uid] = row
                    if ix.itemforge.CacheStoreEntry then
                        ix.itemforge.CacheStoreEntry("backup", uid, row)
                    end
                end
            end
        end

        if not report or report.fullBackup then
            if streamedBackup and ix.itemforge.CacheStoreEntry then
                for uid, row in pairs(ix.itemforge.backup) do
                    ix.itemforge.CacheStoreEntry("backup", uid, row)
                end
            end
        end

        if pending.functions then
            ix.itemforge.functions = pending.functions
            if ix.itemforge.CacheStorePart then
                ix.itemforge.CacheStorePart("functions", pending.functions)
            end
        end
        if pending.qualities then
            ix.itemforge.qualities = pending.qualities
            if ix.itemforge.CacheStorePart then
                ix.itemforge.CacheStorePart("qualities", pending.qualities)
            end
        end
        if pending.creatorNames then
            ix.itemforge.creatorNames = pending.creatorNames
            if ix.itemforge.CacheStorePart then
                ix.itemforge.CacheStorePart("creatorNames", pending.creatorNames)
            end
        end

        if ix.itemforge.CacheStoreEntry and (not report or report.fullTemplates) and streamedTemplates then
            for uid, row in pairs(ix.itemforge.templates) do
                ix.itemforge.CacheStoreEntry("templates", uid, row)
            end
        end

        local data = {
            templates = ix.itemforge.templates or {},
            functions = ix.itemforge.functions or {},
            backup = ix.itemforge.backup or {},
            qualities = ix.itemforge.qualities or {},
            creatorNames = ix.itemforge.creatorNames or {}
        }
        pending.templates = nil
        pending.functions = nil
        pending.backup = nil
        pending.qualities = nil
        pending.creatorNames = nil
        ix.itemforge._cacheReport = nil
        local wasAlreadyReady = ix.itemforge._forgeClientReady == true
        ix.itemforge._forgeClientReady = true

        -- Never re-walk the whole library here. Priority/batches already registered streamed rows;
        -- disk hydrate registers the warm cache in the background.
        local changed = 0

        if streamedTemplates and not warmCacheHit then
            for uid, t in pairs(streamedTemplates) do
                if t then
                    if not t.uniqueID or t.uniqueID == "" then
                        t.uniqueID = uid
                    end

                    if ix.itemforge.EnsureTemplateRegisteredClient then
                        if ix.itemforge.EnsureTemplateRegisteredClient(t) then
                            changed = changed + 1
                        end
                    elseif ix.itemforge.RegisterTemplateClient then
                        ix.itemforge.RegisterTemplateClient(t)
                        changed = changed + 1
                    end
                end
            end
        end

        if streamedBackup and not warmCacheHit then
            local activeT = data.templates or {}

            for uid, t in pairs(streamedBackup) do
                if t and t.uniqueID and not activeT[t.uniqueID] and not activeT[uid] then
                    if ix.itemforge.EnsureTemplateRegisteredClient then
                        if ix.itemforge.EnsureTemplateRegisteredClient(t) then
                            changed = changed + 1
                        end
                    elseif ix.itemforge.RegisterTemplateClient then
                        ix.itemforge.RegisterTemplateClient(t)
                        changed = changed + 1
                    end
                end
            end
        end

        -- Do NOT walk the whole forge library and bake here. On-demand GetIcon /
        -- ExtraPaint trusts disk (soft hash) and only GPU-bakes true misses.
        -- The old queueAppearanceIconBakes(full library) was a major CharacterLoaded hitch.

        if IsValid(ix.gui.itemforge) then
            ix.gui.itemforge:ReceiveData(data)
        end

        local function afterForgeLibraryReady()
            if ix.itemforge.FlushPendingInventorySyncs then
                ix.itemforge.FlushPendingInventorySyncs()
            end

            ix.itemforge._needsDeferredInvRepair = nil

            if ix.itemforge.RepairDeferredInventorySlots then
                ix.itemforge.RepairDeferredInventorySlots()
            end

            -- Warm disk cache + no streamed deltas: server CharacterLoaded already resyncs inventories.
            if (wasAlreadyReady or warmCacheHit) and changed == 0 then
                if ix.itemforge.RebindClientInventoryPanels then
                    ix.itemforge.RebindClientInventoryPanels()
                end
                return
            end

            if ix.itemforge.RebindClientInventoryPanels then
                ix.itemforge.RebindClientInventoryPanels()
            end

            if ix.itemforge.ClientRequestInventoryResync then
                ix.itemforge.ClientRequestInventoryResync()
            end
        end

        timer.Simple((wasAlreadyReady or warmCacheHit) and 0.35 or 0.75, afterForgeLibraryReady)
    elseif part == "priority_batch" then
        ix.itemforge.ApplyForgeTemplateBatch(net.ReadTable() or {}, pending, true)
    elseif part == "templates_batch" then
        ix.itemforge.ApplyForgeTemplateBatch(net.ReadTable() or {}, pending, false)
    elseif part == "template" then
        local uid = net.ReadString()
        if uid and uid ~= "" then
            pending.templates = pending.templates or {}
            local tbl = net.ReadTable()
            pending.templates[uid] = tbl
            -- Register immediately so ix.item.list is ready if ixInventorySync runs mid-stream (chunked send).
            if tbl then
                if not tbl.uniqueID or tbl.uniqueID == "" then
                    tbl.uniqueID = uid
                end

                if ix.itemforge.EnsureTemplateRegisteredClient then
                    ix.itemforge.EnsureTemplateRegisteredClient(tbl)
                elseif ix.itemforge.RegisterTemplateClient then
                    ix.itemforge.RegisterTemplateClient(tbl)
                end
            end
            if tbl and ix.itemforge.CacheStoreEntry then
                ix.itemforge.CacheStoreEntry("templates", uid, tbl)
            end
        end
    else
        if part ~= "" then
            pending[part] = net.ReadTable()
        end
    end
end)

ix.itemforge._cacheManifestPieces = ix.itemforge._cacheManifestPieces or {}

local function sendForgeCacheFinalReport(report)
    report = istable(report) and report or {}
    ix.itemforge._cacheReport = report

    net.Start("ixItemForgeCacheReport")
        net.WriteUInt(0, 3)
        net.WriteBool(report.fullTemplates == true)
        if not report.fullTemplates then
            net.WriteTable(report.templates or {})
        end
        net.WriteBool(report.fullBackup == true)
        if not report.fullBackup then
            net.WriteTable(report.backup or {})
        end
        net.WriteTable(report.parts or {})
    net.SendToServer()
end

local function sendForgeCacheNeedReport(report)
    net.Start("ixItemForgeCacheReport")
        net.WriteUInt(1, 3)
        net.WriteBool(report.templates == true)
        net.WriteBool(report.backup == true)
        net.WriteTable(report.parts or {})
    net.SendToServer()
end

local function sendForgeCacheRangeReport(templateBad, backupBad)
    net.Start("ixItemForgeCacheReport")
        net.WriteUInt(2, 3)
        net.WriteTable(templateBad or {})
        net.WriteTable(backupBad or {})
    net.SendToServer()
end

local function handleForgeCacheBlob(manifest)
    if not istable(manifest) then
        sendForgeCacheFinalReport({
            fullTemplates = true,
            fullBackup = true,
            parts = {"functions", "qualities", "creatorNames"},
        })
        return
    end

    local kind = tostring(manifest.kind or "")

    if kind == "probe" or (manifest.templates and manifest.templates.root) then
        if not ix.itemforge.ApplyCacheProbe then
            sendForgeCacheFinalReport({
                fullTemplates = true,
                fullBackup = true,
                parts = {"functions", "qualities", "creatorNames"},
            })
            return
        end

        local report = ix.itemforge.ApplyCacheProbe(manifest)
        ix.itemforge._cacheProbeParts = report.parts or {}

        if report.kind == "need" then
            sendForgeCacheNeedReport(report)
            return
        end

        sendForgeCacheFinalReport(report)
        return
    end

    if kind == "ranges" then
        local templateBad, backupBad = {}, {}

        if istable(manifest.templates) and ix.itemforge.CompareCacheRanges then
            templateBad = ix.itemforge.CompareCacheRanges("templates", manifest.templates)
        end

        if istable(manifest.backup) and ix.itemforge.CompareCacheRanges then
            backupBad = ix.itemforge.CompareCacheRanges("backup", manifest.backup)
        end

        sendForgeCacheRangeReport(templateBad, backupBad)
        return
    end

    if kind == "leaves" then
        local templateResult = {missing = {}, full = false}
        local backupResult = {missing = {}, full = false}

        if istable(manifest.templates) and ix.itemforge.ApplyCacheLeaves then
            templateResult = ix.itemforge.ApplyCacheLeaves("templates", manifest.templates)
        end

        if istable(manifest.backup) and ix.itemforge.ApplyCacheLeaves then
            backupResult = ix.itemforge.ApplyCacheLeaves("backup", manifest.backup)
        end

        sendForgeCacheFinalReport({
            fullTemplates = templateResult.full == true,
            templates = templateResult.missing or {},
            fullBackup = backupResult.full == true,
            backup = backupResult.missing or {},
            parts = ix.itemforge._cacheProbeParts or {},
        })
        return
    end

    -- Legacy flat leaf manifest
    if ix.itemforge.ApplyCacheFromManifest then
        local report = ix.itemforge.ApplyCacheFromManifest(manifest)
        if report.kind == "need" then
            sendForgeCacheNeedReport(report)
            return
        end
        sendForgeCacheFinalReport(report)
        return
    end

    sendForgeCacheFinalReport({
        fullTemplates = true,
        fullBackup = true,
        parts = {"functions", "qualities", "creatorNames"},
    })
end

net.Receive("ixItemForgeCacheManifest", function()
    local index = net.ReadUInt(8)
    local total = net.ReadUInt(8)
    local size = net.ReadUInt(16)
    local piece = net.ReadData(size)
    local pieces = ix.itemforge._cacheManifestPieces

    pieces[index] = piece

    for i = 1, total do
        if not isstring(pieces[i]) then
            return
        end
    end

    local compressed = table.concat(pieces, "", 1, total)
    ix.itemforge._cacheManifestPieces = {}

    local json = util.Decompress(compressed)
    handleForgeCacheBlob(isstring(json) and util.JSONToTable(json) or nil)
end)

-- Batched forge library parts (backup/functions/qualities/creatorNames) when a single WriteTable would be too large.
net.Receive("ixItemForgeLibraryPart", function()
    local part = net.ReadString()
    local mergeContinue = net.ReadBool()
    local tbl = net.ReadTable() or {}
    local pending = ix.itemforge._pendingForgeData
    if not pending or part == "" then return end
    local mergeable = (part == "functions" or part == "backup" or part == "qualities" or part == "creatorNames")
    if not mergeable then return end
    if not mergeContinue then
        pending[part] = {}
    end
    pending[part] = pending[part] or {}
    table.Merge(pending[part], tbl)
end)

-- Large backup / qualities / functions sync (see broadcastForgeTableChunked on server).
net.Receive("ixItemForgeSyncTableChunk", function()
    local mode = net.ReadUInt(8)
    local mergeContinue = net.ReadBool()
    local isLast = net.ReadBool()
    local chunk = net.ReadTable() or {}
    local target
    if mode == 1 then
        target = "backup"
    elseif mode == 2 then
        target = "qualities"
    elseif mode == 3 then
        target = "functions"
    else
        return
    end
    ix.itemforge[target] = ix.itemforge[target] or {}
    if not mergeContinue then
        ix.itemforge[target] = {}
    end
    table.Merge(ix.itemforge[target], chunk)
    if not isLast then return end
    if mode == 1 and IsValid(ix.gui.itemforge) then
        ix.gui.itemforge:RefreshBackupTab()
    elseif mode == 2 and IsValid(ix.gui.itemforge) then
        ix.gui.itemforge:RefreshQualitiesTab()
    elseif mode == 3 then
        if IsValid(ix.gui.itemforge) then
            ix.gui.itemforge:RefreshFunctionsTab()
        end
        if ix.itemforge.RebuildAllTemplates then
            ix.itemforge.RebuildAllTemplates()
        end
    end
end)

-- sync single template (save/update)
net.Receive("ixItemForgeSyncTemplate", function()
    local t = net.ReadTable()
    if not t or not t.uniqueID then return end
    ix.itemforge.templates = ix.itemforge.templates or {}
    ix.itemforge.templates[t.uniqueID] = t
    ix.itemforge.RegisterTemplateClient(t)
    if ix.itemforge.CacheStoreEntry then
        ix.itemforge.CacheStoreEntry("templates", t.uniqueID, t)
    end
    -- Force: soft disk trust must not keep a pre-edit icon after a forge save.
    ix.itemforge.CacheIconForTemplate(t.uniqueID, t, true)
    timer.Simple(0, function()
        if ix.itemforge.RefreshAllIconsInPanel then
            if IsValid(ix.gui.inv1) then
                ix.itemforge.RefreshAllIconsInPanel(ix.gui.inv1)
            end
            local lp = LocalPlayer()
            if IsValid(lp) then
                local char = lp.GetCharacter and lp:GetCharacter()
                if char and char.GetInventory then
                    local inv = char:GetInventory()
                    if inv and inv.GetID then
                        ix.itemforge.RefreshAllIconsInPanel(ix.gui["inv" .. inv:GetID()])
                    end
                end
            end
            if IsValid(ix.gui.openedStorage) and IsValid(ix.gui.openedStorage.storageInventory) then
                ix.itemforge.RefreshAllIconsInPanel(ix.gui.openedStorage.storageInventory)
            end
        end
    end)
    -- refresh forge list immediately using the template we just got (no round-trip)
    if IsValid(ix.gui.itemforge) then
        ix.gui.itemforge.data = ix.gui.itemforge.data or {}
        ix.gui.itemforge.data.templates = ix.itemforge.templates
        ix.gui.itemforge:RefreshAllTabs()
        -- Second pass after VGUI layout so list widths / labels match real panel size (copy, save, etc.).
        timer.Simple(0, function()
            if not IsValid(ix.gui.itemforge) then return end
            ix.gui.itemforge.data = ix.gui.itemforge.data or {}
            ix.gui.itemforge.data.templates = ix.itemforge.templates
            ix.gui.itemforge:RefreshAllTabs()
        end)
    end
end)

-- Stub for deleted items so Helix code (e.g. inventory sync) that still references the uid doesn't crash on nil
local function makeDeletedItemStub(uid)
    return {
        uniqueID = uid,
        name = "Deleted Item",
        base = "base_forge_item",
        width = 1,
        height = 1,
        GetName = function() return "Deleted Item" end,
        GetWidth = function() return 1 end,
        GetHeight = function() return 1 end,
        GetWeight = function() return nil end,
        GetQuality = function() return nil end,
    }
end

-- sync template delete
net.Receive("ixItemForgeSyncDelete", function()
    local uid = net.ReadString()
    if ix.itemforge.templates then ix.itemforge.templates[uid] = nil end
    if ix.itemforge.CacheDeleteEntry then
        ix.itemforge.CacheDeleteEntry("templates", uid)
    end
    if ix.item.list then
        ix.item.list[uid] = makeDeletedItemStub(uid)
    end
    if IsValid(ix.gui.itemforge) then
        ix.gui.itemforge.data = ix.gui.itemforge.data or {}
        ix.gui.itemforge.data.templates = ix.itemforge.templates
        ix.gui.itemforge:RefreshAllTabs()
    end
end)

-- sync restore from backup
net.Receive("ixItemForgeSyncRestore", function()
    local uid = net.ReadString()
    local t = net.ReadTable()
    if t and uid then
        ix.itemforge.templates = ix.itemforge.templates or {}
        ix.itemforge.templates[uid] = t
        ix.itemforge.backup = ix.itemforge.backup or {}
        ix.itemforge.backup[uid] = nil
        if ix.itemforge.CacheStoreEntry then
            ix.itemforge.CacheStoreEntry("templates", uid, t)
        end
        if ix.itemforge.CacheDeleteEntry then
            ix.itemforge.CacheDeleteEntry("backup", uid)
        end
        ix.itemforge.RegisterTemplateClient(t)
        ix.itemforge.CacheIconForTemplate(uid, t, true)
    end
end)

-- full backup list refresh
net.Receive("ixItemForgeSyncBackupList", function()
    ix.itemforge.backup = net.ReadTable() or {}
    if ix.itemforge.CacheStoreEntry then
        for uid, row in pairs(ix.itemforge.backup) do
            ix.itemforge.CacheStoreEntry("backup", uid, row)
        end
    end
    if IsValid(ix.gui.itemforge) then
        ix.gui.itemforge:RefreshBackupTab()
    end
end)

-- full qualities refresh
net.Receive("ixItemForgeSyncQualities", function()
    ix.itemforge.qualities = net.ReadTable() or {}
    if ix.itemforge.CacheStorePart then
        ix.itemforge.CacheStorePart("qualities", ix.itemforge.qualities)
    end
    if IsValid(ix.gui.itemforge) then
        ix.gui.itemforge:RefreshQualitiesTab()
    end
end)

-- full functions refresh
net.Receive("ixItemForgeSyncFunctions", function()
    ix.itemforge.functions = net.ReadTable() or {}
    if ix.itemforge.CacheStorePart then
        ix.itemforge.CacheStorePart("functions", ix.itemforge.functions)
    end
    if IsValid(ix.gui.itemforge) then
        ix.gui.itemforge:RefreshFunctionsTab()
    end

    -- Functions changed: re-register all templates on the client so
    -- their attached function buttons (names/icons) stay accurate.
    if ix.itemforge.RebuildAllTemplates then
        ix.itemforge.RebuildAllTemplates()
    end
end)

-- Keep forge actions on item instances in sync with their template.
-- This runs every time a context menu is built, so old items whose
-- templates changed (functions added/removed) don't keep stale buttons.
function PLUGIN:CreateItemInteractionMenu(panel, menu, item)
    if not item or not item.isForgeItem then return end

    local uid = item.uniqueID or (item.forgeTemplate and item.forgeTemplate.uniqueID)
    if not uid then return end

    local template = ix.itemforge.templates and ix.itemforge.templates[uid] or item.forgeTemplate
    if not template or not template.functions then return end

    item.functions = item.functions or {}

    -- Remove forge-managed functions that no longer exist on the template.
    for key, fn in pairs(item.functions) do
        if istable(fn) and fn._isForgeFunction and not fn._ixforgeAmmoLoad and not fn._ixforgeAmmoConsolidate and not template.functions[key] then
            item.functions[key] = nil
        end
    end

    -- Add any new forge functions from the template that the instance
    -- doesn't have yet (items created before a function was attached).
    for key, fn in pairs(template.functions) do
        if not item.functions[key] then
            item.functions[key] = fn
        end
    end
end

-- open url (from function)
net.Receive("ixItemForgeOpenURL", function()
    local url = net.ReadString()
    if url and url ~= "" then
        gui.OpenURL(url)
    end
end)

-- Image/Document Viewer client UI for hardcoded forge modules.
local function ixForgeImageViewerHtmlEscapeAttr(s)
    s = tostring(s or "")
    s = s:gsub("&", "&amp;")
    s = s:gsub("\"", "&quot;")
    s = s:gsub("<", "&lt;")
    s = s:gsub(">", "&gt;")
    return s
end

net.Receive("ixItemForgeImageViewerSound", function()
    local path = net.ReadString()
    if path and path ~= "" then
        surface.PlaySound(path)
    end
end)

local function ixForgeBuildViewerButtonPaint(btn)
    if btn.SetPaintBackground then btn:SetPaintBackground(false) end
    if btn.SetPaintBorderEnabled then btn:SetPaintBorderEnabled(false) end
    btn.Paint = function(self, w, h)
        if not self._ivText then
            self._ivText = self:GetText() or ""
            self:SetText("")
        end
        local bg = Color(48, 50, 58)
        if self:IsHovered() then
            bg = Color(78, 80, 92)
        end
        draw.RoundedBox(4, 0, 0, w, h, bg)
        local tc = self:IsHovered() and Color(255, 255, 255) or Color(210, 212, 225)
        draw.SimpleText(self._ivText or "", "ixSmallFont", w / 2, h / 2, tc, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

local function ixForgeCreateViewerFrame(viewPath, viewLocal, exitPath, exitLocal)
    if viewLocal and viewPath ~= "" then
        surface.PlaySound(viewPath)
    end

    if IsValid(ix.itemforge._ivFrame) then
        ix.itemforge._ivFrame:Remove()
    end

    local fr = vgui.Create("DFrame")
    ix.itemforge._ivFrame = fr
    fr:SetSize(ScrW(), ScrH())
    fr:SetPos(0, 0)
    fr:SetTitle("")
    fr:SetDraggable(false)
    fr:ShowCloseButton(false)
    fr:MakePopup()
    fr:SetKeyboardInputEnabled(true)
    fr.Paint = function(s, w, h)
        if draw.BlurPanel then
            draw.BlurPanel(s, nil, Color(0, 0, 0, 200))
        else
            draw.RoundedBox(0, 0, 0, w, h, Color(0, 0, 0, 230))
        end
    end

    local function doClose()
        if not IsValid(fr) then return end
        net.Start("ixItemForgeImageViewerExit")
        net.SendToServer()
        if exitPath ~= "" and exitLocal then
            surface.PlaySound(exitPath)
        end
        fr:Remove()
        ix.itemforge._ivFrame = nil
    end

    fr.OnKeyCodePressed = function(_, code)
        if code == KEY_ESCAPE then
            doClose()
        end
    end

    local bottom = fr:Add("DPanel")
    bottom:Dock(BOTTOM)
    bottom:SetTall(48)
    bottom:DockMargin(8, 4, 8, 8)
    bottom.Paint = function(s, w, h)
        local a = s:GetAlpha() / 255
        if a <= 0.01 then return end
        draw.RoundedBox(6, 0, 0, w, h, Color(30, 32, 38, math.floor(240 * a)))
    end

    local htmlHost = fr:Add("DPanel")
    htmlHost:Dock(FILL)
    htmlHost:DockMargin(8, 8, 8, 4)

    local dhtml = htmlHost:Add("DHTML")
    dhtml:Dock(FILL)
    dhtml:SetMouseInputEnabled(true)

    fr._ivBarAlpha = 255
    fr._ivBarTarget = 255
    fr._ivLastAct = CurTime()
    fr._ivLastMouse = nil
    fr.Think = function(s)
        if not IsValid(s) or not IsValid(bottom) then return end
        local mx, my = gui.MousePos()
        if not s._ivLastMouse then
            s._ivLastMouse = { x = mx, y = my }
            s._ivLastAct = CurTime()
        else
            local lm = s._ivLastMouse
            if math.abs(mx - lm.x) > 0 or math.abs(my - lm.y) > 0 then
                lm.x, lm.y = mx, my
                s._ivLastAct = CurTime()
                s._ivBarTarget = 255
            end
        end
        if CurTime() - s._ivLastAct > 0.5 then
            s._ivBarTarget = 0
        end
        local a = s._ivBarAlpha
        local t = s._ivBarTarget
        a = Lerp(FrameTime() * 10, a, t)
        if math.abs(a - t) < 0.5 then a = t end
        a = math.Clamp(a, 0, 255)
        s._ivBarAlpha = a
        local ia = math.Round(a)
        bottom:SetAlpha(ia)
        bottom:SetMouseInputEnabled(ia > 24)
    end

    local closeBtn = bottom:Add("DButton")
    closeBtn:SetText("Close")
    closeBtn:Dock(RIGHT)
    closeBtn:SetWide(96)
    closeBtn:DockMargin(8, 6, 8, 6)
    ixForgeBuildViewerButtonPaint(closeBtn)
    closeBtn.DoClick = doClose

    return fr, dhtml, bottom
end

net.Receive("ixItemForgeImageViewerOpen", function()
    local n = net.ReadUInt(8)
    if n < 1 then return end

    local urls = {}
    for i = 1, n do
        urls[i] = net.ReadString()
    end

    local viewPath = net.ReadString()
    local viewLocal = net.ReadBool()
    local exitPath = net.ReadString()
    local exitLocal = net.ReadBool()
    local stretchToFill = net.ReadBool()

    local fr, dhtml, bottom = ixForgeCreateViewerFrame(viewPath, viewLocal, exitPath, exitLocal)
    if not IsValid(fr) or not IsValid(dhtml) then return end

    local idx = 1
    local function showImage(at)
        local u = urls[at]
        if not u then return end
        local safe = ixForgeImageViewerHtmlEscapeAttr(u)
        local imgCss
        if stretchToFill then
            imgCss = "width:100%;height:100%;object-fit:fill;display:block;"
        else
            imgCss = "max-width:100%;max-height:100%;width:auto;height:auto;object-fit:contain;display:block;"
        end
        local body = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>"
            .. "html,body{margin:0;padding:0;width:100%;height:100%;overflow:hidden;background:transparent;box-sizing:border-box;}"
            .. ".wrap{display:flex;align-items:center;justify-content:center;width:100%;height:100%;min-height:0;box-sizing:border-box;}"
            .. "img{" .. imgCss .. "}"
            .. "</style></head><body><div class=\"wrap\"><img src=\"" .. safe .. "\"></div></body></html>"
        dhtml:SetHTML(body)
    end

    showImage(idx)

    if n > 1 and IsValid(bottom) then
        local back = bottom:Add("DButton")
        back:SetText("<")
        back:Dock(LEFT)
        back:SetWide(44)
        back:DockMargin(8, 6, 4, 6)
        ixForgeBuildViewerButtonPaint(back)

        local fwd = bottom:Add("DButton")
        fwd:SetText(">")
        fwd:Dock(LEFT)
        fwd:SetWide(44)
        fwd:DockMargin(0, 6, 8, 6)
        ixForgeBuildViewerButtonPaint(fwd)

        local lab = bottom:Add("DLabel")
        lab:Dock(FILL)
        lab:SetContentAlignment(5)
        lab:SetFont("ixSmallFont")
        lab:SetTextColor(Color(210, 212, 225))

        local function refreshCounter()
            lab:SetText(tostring(idx) .. " / " .. tostring(n))
        end
        refreshCounter()

        back.DoClick = function()
            fr._ivLastAct = CurTime()
            fr._ivBarTarget = 255
            idx = idx - 1
            if idx < 1 then idx = n end
            showImage(idx)
            refreshCounter()
        end
        fwd.DoClick = function()
            fr._ivLastAct = CurTime()
            fr._ivBarTarget = 255
            idx = idx + 1
            if idx > n then idx = 1 end
            showImage(idx)
            refreshCounter()
        end
    end
end)

net.Receive("ixItemForgeDocumentViewerOpen", function()
    local webUrl = net.ReadString()
    if not webUrl or webUrl == "" then return end

    local viewPath = net.ReadString()
    local viewLocal = net.ReadBool()
    local exitPath = net.ReadString()
    local exitLocal = net.ReadBool()
    local stretchToFill = net.ReadBool()

    local _, dhtml = ixForgeCreateViewerFrame(viewPath, viewLocal, exitPath, exitLocal)
    if not IsValid(dhtml) then return end

    local safe = ixForgeImageViewerHtmlEscapeAttr(webUrl)
    local iframeCss
    if stretchToFill then
        iframeCss = "width:100%;height:100%;border:0;display:block;"
    else
        iframeCss = "width:min(100%, 1280px);height:min(100%, 85vh);border:0;display:block;"
    end
    local body = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>"
        .. "html,body{margin:0;padding:0;width:100%;height:100%;overflow:hidden;background:transparent;box-sizing:border-box;}"
        .. ".wrap{display:flex;align-items:center;justify-content:center;width:100%;height:100%;min-height:0;box-sizing:border-box;}"
        .. "iframe{" .. iframeCss .. "}"
        .. "</style></head><body><div class=\"wrap\"><iframe src=\"" .. safe .. "\" allowfullscreen></iframe></div></body></html>"
    dhtml:SetHTML(body)
end)

-- Debug: run "itemforge_bodygroup_debug" in client console, then close console and open inventory. Results print to chat in ~4s.
concommand.Add("itemforge_bodygroup_debug", function()
    local function runReport()
        local root = vgui.GetWorldPanel()
        if not IsValid(root) then return 0, {} end
        local count = 0
        local lines = {}
        local maxReport = 5
        local function walk(p, depth)
            if count >= maxReport or depth > 15 then return end
            if not IsValid(p) then return end
            local it = p.GetItemTable and p:GetItemTable() or p.itemTable
            if it and (it.uniqueID or it.id) then
                count = count + 1
                local uid = it.uniqueID or (it.GetUniqueID and it:GetUniqueID())
                local def = uid and ix.item and ix.item.list and ix.item.list[uid]
                local tpl = uid and ix.itemforge and ix.itemforge.templates and ix.itemforge.templates[uid]
                local hasIcon = p.Icon and IsValid(p.Icon)
                local hasEnt = (p.Entity and IsValid(p.Entity)) or (hasIcon and p.Icon.Entity and IsValid(p.Icon.Entity))
                local defBg = def and istable(def.bodygroup) and not table.IsEmpty(def.bodygroup)
                local tplBg = tpl and istable(tpl.bodygroup) and not table.IsEmpty(tpl.bodygroup)
                lines[#lines + 1] = string.format("Slot %d: class=%s uid=%s Icon=%s Ent=%s defBg=%s tplBg=%s",
                    count, p.ClassName or "?", tostring(uid), tostring(hasIcon), tostring(hasEnt), tostring(defBg), tostring(tplBg))
            end
            for _, c in ipairs(p:GetChildren()) do
                walk(c, depth + 1)
            end
        end
        walk(root, 0)
        return count, lines
    end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    ply:ChatPrint("[ItemForge] Open your inventory (character menu) now. Results in 4 seconds...")
    timer.Simple(4, function()
        if not IsValid(LocalPlayer()) then return end
        local count, lines = runReport()
        if count == 0 then
            LocalPlayer():ChatPrint("[ItemForge] No item slots found. Run the command again and keep inventory open for 4 seconds.")
        else
            LocalPlayer():ChatPrint("[ItemForge] Bodygroup debug (" .. count .. " slot(s)):")
            for _, line in ipairs(lines) do
                LocalPlayer():ChatPrint("  " .. line)
            end
            LocalPlayer():ChatPrint("If Icon or Ent = false, inventory uses a different structure.")
        end
    end)
end)

-- Rebuild forge icons (called after ix_flushicon / ikon ready retry)
local function rebakeAllForgeIcons()
    if ix.itemforge and ix.itemforge.RebakeAllForgeIcons then
        ix.itemforge.RebakeAllForgeIcons()
    end
end

-- Run rebake when ikon is ready (retry a few times for load order)
local function rebakeAllForgeIconsWhenReady(retries)
    retries = retries or 0
    if ikon and ikon.RT then
        rebakeAllForgeIcons()
        return
    end
    if retries < 10 then
        timer.Simple(0.5 + retries * 0.3, function()
            rebakeAllForgeIconsWhenReady(retries + 1)
        end)
    end
end

-- After ix_flushicon runs, rebake forge icons so they reappear. Use Think so we run after the framework's flush (which clears cache).
ix.itemforge._flushRebakeAt = nil
hook.Add("Think", "ixItemForgeFlushRebake", function()
    local at = ix.itemforge._flushRebakeAt
    if not at or CurTime() - at < 0.6 then return end
    ix.itemforge._flushRebakeAt = nil
    rebakeAllForgeIconsWhenReady()
end)

-- Run when ix_flushicon is used: clear Helix + forge hash caches, then rebake.
concommand.Add("ix_flushicon", function()
	local schemaNameForFlush = (Schema and Schema.folder) or "schema"
	local root = "helix/icons/" .. schemaNameForFlush

	for _, v in pairs(file.Find(root .. "/*.png", "DATA") or {}) do
		file.Delete(root .. "/" .. v)
	end

	-- Forge / live-ikon namespaced folder (hash + legacy timestamp files).
	local forgeDir = getForgeIconDir and getForgeIconDir(schemaNameForFlush)
		or (root .. "/forge_" .. tostring(ix.itemforge.GetForgeIconNamespace and ix.itemforge.GetForgeIconNamespace() or "default"))

	for _, v in pairs(file.Find(forgeDir .. "/*.png", "DATA") or {}) do
		file.Delete(forgeDir .. "/" .. v)
	end

	ikon.cache = {}
	ix.itemforge._flushRebakeAt = CurTime()
end)

