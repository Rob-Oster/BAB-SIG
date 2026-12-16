-- CENT preset catalog hashing + client disk cache (itemforge-inspired).
-- Probe root hash first; only pull changed preset bodies in chunks.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.CENT_CACHE_VERSION = 1
rpg.CENT_CACHE_CHUNK = 8 -- presets per net chunk

local function cacheSchemaId()
	local name = (Schema and (Schema.folder or Schema.name)) or engine.ActiveGamemode() or "helix"
	name = string.lower(tostring(name))
	name = string.gsub(name, "[^%w_%-]", "_")

	return name != "" and name or "helix"
end

function rpg.GetCentCacheRoot()
	return "helix/cent_preset_cache/" .. cacheSchemaId()
end

local function stripVolatile(value)
	local kind = type(value)

	if (kind == "function") then
		return nil
	end

	if (kind != "table") then
		return value
	end

	local out = {}

	for k, v in pairs(value) do
		if (type(k) != "function" and type(v) != "function") then
			local key = tostring(k)

			-- Runtime / editor-only noise must not thrash hashes.
			if (key != "persistId" and key != "pos" and key != "angles"
				and key != "_editEntIndex" and key != "_presetId" and key != "hp") then
				local sv = stripVolatile(v)

				if (sv != nil) then
					out[k] = sv
				end
			end
		end
	end

	return out
end

local function canon(value)
	local kind = type(value)

	if (kind == "table") then
		local keys = {}

		for k in pairs(value) do
			keys[#keys + 1] = k
		end

		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)

		local parts = {}

		for _, key in ipairs(keys) do
			parts[#parts + 1] = canon(key) .. "=" .. canon(value[key])
		end

		return "{" .. table.concat(parts, ",") .. "}"
	end

	if (kind == "string") then
		return string.format("%q", value)
	end

	return tostring(value)
end

function rpg.HashCentPreset(preset)
	return tostring(util.CRC(canon(stripVolatile(preset))))
end

function rpg.BuildCentPresetHashMap(presetMap)
	local map = {}

	for id, preset in pairs(presetMap or {}) do
		id = tostring(id or "")

		if (id != "" and istable(preset)) then
			map[id] = rpg.HashCentPreset(preset)
		end
	end

	return map
end

function rpg.BuildCentPresetRootHash(hashMap)
	local ids = {}

	for id in pairs(hashMap or {}) do
		ids[#ids + 1] = id
	end

	table.sort(ids)

	local parts = {}

	for _, id in ipairs(ids) do
		parts[#parts + 1] = id .. ":" .. tostring(hashMap[id])
	end

	return tostring(util.CRC(table.concat(parts, "|")))
end

--- Folder-scoped roots so a single changed preset can refresh one folder.
function rpg.BuildCentFolderHashMap(presetMap, hashMap)
	local folders = {}

	for id, preset in pairs(presetMap or {}) do
		local folder = istable(preset) and string.Trim(tostring(preset.folder or "")) or ""
		local contentHash = hashMap and hashMap[id] or (istable(preset) and rpg.HashCentPreset(preset))

		folders[folder] = folders[folder] or {}
		folders[folder][#folders[folder] + 1] = tostring(id) .. ":" .. tostring(contentHash)
	end

	local out = {}

	for folder, parts in pairs(folders) do
		table.sort(parts)
		out[folder] = tostring(util.CRC(table.concat(parts, "|")))
	end

	return out
end

if (CLIENT) then
	local function indexPath()
		return rpg.GetCentCacheRoot() .. "/index.json"
	end

	local function bodyPath(id)
		return rpg.GetCentCacheRoot() .. "/presets/" .. tostring(util.CRC(tostring(id))) .. ".json"
	end

	function rpg.LoadCentCacheIndex()
		local raw = file.Read(indexPath(), "DATA")

		if (!isstring(raw) or raw == "") then
			return {v = rpg.CENT_CACHE_VERSION, hashes = {}, root = ""}
		end

		local ok, decoded = pcall(util.JSONToTable, raw)

		if (!ok or !istable(decoded)) then
			return {v = rpg.CENT_CACHE_VERSION, hashes = {}, root = ""}
		end

		decoded.hashes = istable(decoded.hashes) and decoded.hashes or {}
		decoded.root = tostring(decoded.root or "")
		decoded.folders = istable(decoded.folders) and decoded.folders or {}

		return decoded
	end

	function rpg.SaveCentCacheIndex(index)
		index = istable(index) and index or {}
		index.v = rpg.CENT_CACHE_VERSION
		file.CreateDir(rpg.GetCentCacheRoot())
		file.CreateDir(rpg.GetCentCacheRoot() .. "/presets")
		file.Write(indexPath(), util.TableToJSON(index, false) or "{}")
	end

	function rpg.LoadCentCachedPreset(id)
		local raw = file.Read(bodyPath(id), "DATA")

		if (!isstring(raw) or raw == "") then
			return nil
		end

		local ok, decoded = pcall(util.JSONToTable, raw)

		if (!ok or !istable(decoded) or !istable(decoded.data)) then
			return nil
		end

		return decoded.data
	end

	function rpg.StoreCentCachedPreset(id, preset, contentHash)
		if (!isstring(id) or id == "" or !istable(preset)) then
			return
		end

		file.CreateDir(rpg.GetCentCacheRoot())
		file.CreateDir(rpg.GetCentCacheRoot() .. "/presets")
		file.Write(bodyPath(id), util.TableToJSON({
			id = id,
			hash = contentHash or rpg.HashCentPreset(preset),
			data = stripVolatile(preset)
		}, false) or "{}")
	end

	function rpg.HydrateCentPresetsFromCache(hashMap)
		local presets = {}

		for id, wantHash in pairs(hashMap or {}) do
			local data = rpg.LoadCentCachedPreset(id)

			if (istable(data) and rpg.HashCentPreset(data) == tostring(wantHash)) then
				presets[id] = data
			end
		end

		return presets
	end

	function rpg.ApplyCentCatalogLocal(catalogRows, presets)
		rpg._centCatalogRows = istable(catalogRows) and catalogRows or {}
		rpg._centPresetMap = istable(presets) and presets or (rpg._centPresetMap or {})
		rpg._centCatalogFolders = rpg.GetCentPresetFolders and rpg.GetCentPresetFolders(rpg._centPresetMap) or {}
		hook.Run("ixSf2eCentCatalogUpdated", {
			catalog = rpg._centCatalogRows,
			presets = rpg._centPresetMap
		})
	end
end
