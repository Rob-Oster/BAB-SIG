-- Local Itemforge library cache (schema-scoped) with Merkle-style tiered hashing.
-- Designed for libraries up to ~3000+ templates: probe roots first, then coarse
-- UID-bounded range hashes, then leaf hashes only for mismatched ranges.

ix.itemforge = ix.itemforge or {}

-- Fanout 16 → ~3-4 Merkle levels at 3000 leaves. Coarse span = fanout^2 so a
-- full mismatch reply is ~12 range hashes instead of thousands of leaf CRCs.
ix.itemforge.CACHE_TREE_FANOUT = 16
ix.itemforge.CACHE_TREE_COARSE = 256
ix.itemforge.CACHE_TREE_VERSION = 2

function ix.itemforge.GetCacheSchemaId()
	local name = (Schema and (Schema.folder or Schema.name)) or engine.ActiveGamemode() or "helix"
	name = string.lower(tostring(name))
	name = string.gsub(name, "[^%w_%-]", "_")
	name = string.gsub(name, "_+", "_")
	name = string.gsub(name, "^_+", "")
	name = string.gsub(name, "_+$", "")

	if (name == "") then
		name = "helix"
	end

	return name
end

function ix.itemforge.GetCacheRoot()
	return "helix/itemforge_cache/" .. ix.itemforge.GetCacheSchemaId()
end

--- Drop functions so the hashed payload matches what net.WriteTable can send.
function ix.itemforge.StripForgeFunctions(value)
	local kind = type(value)

	if (kind == "function") then
		return nil
	end

	if (kind ~= "table") then
		return value
	end

	local out = {}

	for k, v in pairs(value) do
		if (type(k) ~= "function" and type(v) ~= "function") then
			local sv = ix.itemforge.StripForgeFunctions(v)

			if (sv ~= nil) then
				out[k] = sv
			end
		end
	end

	return out
end

--- Key-sorted encoding so hashes do not depend on Lua pairs() order.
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

function ix.itemforge.HashForgeValue(value)
	return util.CRC(canon(ix.itemforge.StripForgeFunctions(value)))
end

local function leafNodeHash(uid, contentHash)
	return util.CRC(tostring(uid) .. ":" .. tostring(contentHash))
end

local function joinHash(parts)
	return util.CRC(table.concat(parts, "|"))
end

--- Sorted leaf list from uid→contentHash map.
function ix.itemforge.BuildCacheLeaves(hashMap)
	local leaves = {}

	for uid, contentHash in pairs(hashMap or {}) do
		uid = tostring(uid or "")

		if (uid ~= "" and contentHash ~= nil) then
			leaves[#leaves + 1] = {
				uid = uid,
				hash = tostring(contentHash),
				node = leafNodeHash(uid, contentHash),
			}
		end
	end

	table.sort(leaves, function(a, b)
		return a.uid < b.uid
	end)

	return leaves
end

function ix.itemforge.MerkleRoot(leaves, fanout)
	fanout = math.max(2, tonumber(fanout) or ix.itemforge.CACHE_TREE_FANOUT)
	leaves = leaves or {}

	if (#leaves == 0) then
		return util.CRC("empty")
	end

	local level = {}

	for i = 1, #leaves do
		level[i] = leaves[i].node
	end

	while (#level > 1) do
		local nextLevel = {}

		for i = 1, #level, fanout do
			local chunk = {}

			for j = i, math.min(#level, i + fanout - 1) do
				chunk[#chunk + 1] = level[j]
			end

			nextLevel[#nextLevel + 1] = joinHash(chunk)
		end

		level = nextLevel
	end

	return level[1]
end

--- Coarse UID-bounded ranges over a sorted leaf list (span items each).
function ix.itemforge.BuildCacheRanges(leaves, span)
	span = math.max(1, tonumber(span) or ix.itemforge.CACHE_TREE_COARSE)
	leaves = leaves or {}
	local ranges = {}

	if (#leaves == 0) then
		return ranges
	end

	for i = 1, #leaves, span do
		local last = math.min(#leaves, i + span - 1)
		local nodes = {}

		for j = i, last do
			nodes[#nodes + 1] = leaves[j].node
		end

		ranges[#ranges + 1] = {
			a = leaves[i].uid,
			b = leaves[last].uid,
			n = last - i + 1,
			h = joinHash(nodes),
		}
	end

	return ranges
end

function ix.itemforge.LeafMapFromLeaves(leaves, firstIndex, lastIndex)
	local out = {}
	firstIndex = math.max(1, tonumber(firstIndex) or 1)
	lastIndex = math.min(#leaves, tonumber(lastIndex) or #leaves)

	for i = firstIndex, lastIndex do
		local leaf = leaves[i]
		out[leaf.uid] = leaf.hash
	end

	return out
end

function ix.itemforge.LeafMapForRangeIndices(leaves, span, indices)
	span = math.max(1, tonumber(span) or ix.itemforge.CACHE_TREE_COARSE)
	leaves = leaves or {}
	local out = {}

	for _, index in ipairs(indices or {}) do
		index = tonumber(index) or 0

		if (index > 0) then
			local first = (index - 1) * span + 1
			local last = math.min(#leaves, index * span)
			local piece = ix.itemforge.LeafMapFromLeaves(leaves, first, last)

			for uid, hash in pairs(piece) do
				out[uid] = hash
			end
		end
	end

	return out
end

local treeCache = {
	key = nil,
	templateLeaves = nil,
	backupLeaves = nil,
	functions = nil,
	qualities = nil,
	creatorNames = nil,
}

function ix.itemforge.InvalidateForgeCacheTree()
	treeCache.key = nil
	treeCache.templateLeaves = nil
	treeCache.backupLeaves = nil
end

local function contentHashMap(source)
	local out = {}

	for uid, row in pairs(source or {}) do
		if (uid and row) then
			out[tostring(uid)] = ix.itemforge.HashForgeValue(row)
		end
	end

	return out
end

local function ensureTreeCache()
	if (treeCache.key and treeCache.templateLeaves and treeCache.backupLeaves) then
		return treeCache
	end

	treeCache.key = true
	treeCache.templateLeaves = ix.itemforge.BuildCacheLeaves(contentHashMap(ix.itemforge.templates or {}))
	treeCache.backupLeaves = ix.itemforge.BuildCacheLeaves(contentHashMap(ix.itemforge.backup or {}))
	treeCache.functions = ix.itemforge.HashForgeValue(ix.itemforge.functions or {})
	treeCache.qualities = ix.itemforge.HashForgeValue(ix.itemforge.qualities or {})
	treeCache.creatorNames = ix.itemforge.HashForgeValue(ix.itemforge.creatorNames or {})

	return treeCache
end

function ix.itemforge.GetCacheTreeLeaves(bucket)
	local cache = ensureTreeCache()

	if (bucket == "backup") then
		return cache.backupLeaves
	end

	return cache.templateLeaves
end

--- Tiny join probe: roots + counts + part hashes. No per-item hashes.
function ix.itemforge.BuildCacheProbe()
	local cache = ensureTreeCache()
	local fanout = ix.itemforge.CACHE_TREE_FANOUT

	return {
		v = ix.itemforge.CACHE_TREE_VERSION,
		kind = "probe",
		schema = ix.itemforge.GetCacheSchemaId(),
		fanout = fanout,
		span = ix.itemforge.CACHE_TREE_COARSE,
		templates = {
			root = ix.itemforge.MerkleRoot(cache.templateLeaves, fanout),
			count = #cache.templateLeaves,
		},
		backup = {
			root = ix.itemforge.MerkleRoot(cache.backupLeaves, fanout),
			count = #cache.backupLeaves,
		},
		functions = cache.functions,
		qualities = cache.qualities,
		creatorNames = cache.creatorNames,
	}
end

local function buildBucketRanges(bucket)
	local leaves = ix.itemforge.GetCacheTreeLeaves(bucket)
	local span = ix.itemforge.CACHE_TREE_COARSE

	return {
		span = span,
		count = #leaves,
		ranges = ix.itemforge.BuildCacheRanges(leaves, span),
	}
end

local function buildBucketLeaves(bucket, indices)
	local leaves = ix.itemforge.GetCacheTreeLeaves(bucket)
	local span = ix.itemforge.CACHE_TREE_COARSE
	local rangeCount = math.max(1, math.ceil(math.max(#leaves, 1) / span))
	local badCount = #(indices or {})
	-- Cold / mostly-wrong clients: one full leaf map beats dozens of range replies.
	local sendFull = #leaves == 0 or badCount >= rangeCount or (badCount > 8 and badCount >= rangeCount * 0.5)
	local leafMap = sendFull
		and ix.itemforge.LeafMapFromLeaves(leaves, 1, #leaves)
		or ix.itemforge.LeafMapForRangeIndices(leaves, span, indices)
	local bounds = {}

	if (not sendFull) then
		for _, index in ipairs(indices or {}) do
			index = tonumber(index) or 0

			if (index > 0) then
				local first = (index - 1) * span + 1
				local last = math.min(#leaves, index * span)

				if (first <= last) then
					bounds[#bounds + 1] = {
						a = leaves[first].uid,
						b = leaves[last].uid,
					}
				end
			end
		end
	end

	return {
		full = sendFull,
		leaves = leafMap,
		bounds = bounds,
	}
end

--- One net blob may carry templates and/or backup ranges together.
function ix.itemforge.BuildCacheRangesMessage(need)
	need = istable(need) and need or {}

	local msg = {
		v = ix.itemforge.CACHE_TREE_VERSION,
		kind = "ranges",
		schema = ix.itemforge.GetCacheSchemaId(),
	}

	if (need.templates) then
		msg.templates = buildBucketRanges("templates")
	end

	if (need.backup) then
		msg.backup = buildBucketRanges("backup")
	end

	return msg
end

function ix.itemforge.BuildCacheLeavesMessage(need)
	need = istable(need) and need or {}

	local msg = {
		v = ix.itemforge.CACHE_TREE_VERSION,
		kind = "leaves",
		schema = ix.itemforge.GetCacheSchemaId(),
	}

	if (need.templates) then
		msg.templates = buildBucketLeaves("templates", need.templateBad or need.templatesBad or {})
	end

	if (need.backup) then
		msg.backup = buildBucketLeaves("backup", need.backupBad or {})
	end

	return msg
end

-- Back-compat name used by older call sites; returns probe (not a flat leaf dump).
function ix.itemforge.BuildCacheManifest()
	return ix.itemforge.BuildCacheProbe()
end

if (CLIENT) then
	local function cacheFileName(uid)
		return util.CRC(tostring(uid)) .. ".json"
	end

	local function readJson(path)
		local raw = file.Read(path, "DATA")

		if (not isstring(raw) or raw == "") then
			return nil
		end

		local ok, decoded = pcall(util.JSONToTable, raw)

		if (not ok or not istable(decoded)) then
			return nil
		end

		return decoded
	end

	local function writeJson(path, tbl)
		local ok, raw = pcall(util.TableToJSON, tbl)

		if (not ok or not isstring(raw)) then
			return
		end

		file.Write(path, raw)
	end

	local function indexPath(bucket)
		return ix.itemforge.GetCacheRoot() .. "/index_" .. bucket .. ".json"
	end

	local function loadIndex(bucket)
		local data = readJson(indexPath(bucket))

		return istable(data) and data or {}
	end

	local function saveIndex(bucket, index)
		file.CreateDir(ix.itemforge.GetCacheRoot())
		writeJson(indexPath(bucket), index or {})
	end

	function ix.itemforge.CacheStoreEntry(bucket, uid, data)
		if (not uid or uid == "" or not istable(data)) then
			return
		end

		uid = tostring(uid)
		local stripped = ix.itemforge.StripForgeFunctions(data)
		local root = ix.itemforge.GetCacheRoot() .. "/" .. bucket
		file.CreateDir(root)
		writeJson(root .. "/" .. cacheFileName(uid), {
			uid = uid,
			data = stripped,
		})

		local index = loadIndex(bucket)
		index[uid] = ix.itemforge.HashForgeValue(stripped)
		saveIndex(bucket, index)
	end

	function ix.itemforge.CacheStorePart(part, data)
		if (part ~= "functions" and part ~= "qualities" and part ~= "creatorNames") then
			return
		end

		local root = ix.itemforge.GetCacheRoot() .. "/parts"
		file.CreateDir(root)
		writeJson(root .. "/" .. part .. ".json", ix.itemforge.StripForgeFunctions(data or {}))
	end

	function ix.itemforge.CacheDeleteEntry(bucket, uid)
		if (not uid or uid == "") then
			return
		end

		uid = tostring(uid)
		file.Delete(ix.itemforge.GetCacheRoot() .. "/" .. bucket .. "/" .. cacheFileName(uid))
		local index = loadIndex(bucket)
		index[uid] = nil
		saveIndex(bucket, index)
	end

	local function loadEntry(bucket, uid)
		local row = readJson(ix.itemforge.GetCacheRoot() .. "/" .. bucket .. "/" .. cacheFileName(uid))

		if (not istable(row) or not istable(row.data)) then
			return nil
		end

		return row.data
	end

	--- Public on-demand disk load (warm reconnect: index matches, JSON stays on disk until needed).
	function ix.itemforge.CacheLoadEntry(bucket, uid)
		if (not bucket or not uid or uid == "") then
			return nil
		end

		return loadEntry(tostring(bucket), tostring(uid))
	end

	--- Seed content hashes from the local index without reading every template JSON.
	local function seedHashesFromIndex(bucket)
		local index = loadIndex(bucket)
		local n = 0

		ix.itemforge._clientTemplateHash = ix.itemforge._clientTemplateHash or {}

		for uid, expected in pairs(index) do
			uid = tostring(uid or "")

			if (uid ~= "") then
				ix.itemforge._clientTemplateHash[uid] = tostring(expected or "")
				n = n + 1
			end
		end

		ix.itemforge._diskIndexReady = ix.itemforge._diskIndexReady or {}
		ix.itemforge._diskIndexReady[bucket] = true

		return n
	end

	local function registerCached(bucket, uid, data, deferRegister)
		if (not istable(data)) then
			return false
		end

		if (not data.uniqueID or data.uniqueID == "") then
			data.uniqueID = uid
		end

		if (bucket == "templates") then
			ix.itemforge.templates = ix.itemforge.templates or {}
			ix.itemforge.templates[uid] = data

			if (deferRegister) then
				return true
			end

			if (ix.itemforge.EnsureTemplateRegisteredClient) then
				return ix.itemforge.EnsureTemplateRegisteredClient(data) == true
			elseif (ix.itemforge.RegisterTemplateClient) then
				ix.itemforge.RegisterTemplateClient(data)
				return true
			end
		else
			ix.itemforge.backup = ix.itemforge.backup or {}
			ix.itemforge.backup[uid] = data

			if (not ix.itemforge.templates or not ix.itemforge.templates[uid]) then
				if (deferRegister) then
					return true
				end

				if (ix.itemforge.EnsureTemplateRegisteredClient) then
					return ix.itemforge.EnsureTemplateRegisteredClient(data) == true
				elseif (ix.itemforge.RegisterTemplateClient) then
					ix.itemforge.RegisterTemplateClient(data)
					return true
				end
			end
		end

		return false
	end

	--- Load disk cache into memory. When merkle already matched the server, trust the index
	-- hashes (skip re-CRC) and spread file IO + RegisterTemplateClient across frames.
	-- @param bucket string
	-- @param opts table|nil {trustIndex, register, burst, budget, interval}
	local function hydrateAllFromIndex(bucket, opts)
		opts = istable(opts) and opts or {}
		local trustIndex = opts.trustIndex == true
		-- Default: store rows for lazy TryEnsure; optional background register keeps tooltips warm.
		local doRegister = opts.register != false
		local index = loadIndex(bucket)
		local work = {}

		for uid, expected in pairs(index) do
			uid = tostring(uid or "")

			if (uid ~= "") then
				work[#work + 1] = {
					uid = uid,
					expected = tostring(expected or ""),
				}
			end
		end

		if (#work == 0) then
			return 0
		end

		-- Stable order keeps hitch patterns predictable while spreading.
		table.sort(work, function(a, b)
			return a.uid < b.uid
		end)

		local idx = 1
		local have = 0
		local timerName = "ixItemForgeHydrate_" .. tostring(bucket)
		local interval = math.max(0.05, tonumber(opts.interval) or 0.05)
		local perTick = math.max(1, tonumber(opts.budget) or (doRegister and 8 or 12))

		local function processOne(job)
			if (not job) then
				return
			end

			-- Already parked in memory from a prior pass / priority stream.
			local existingRow = (bucket == "backup")
				and (ix.itemforge.backup and ix.itemforge.backup[job.uid])
				or (ix.itemforge.templates and ix.itemforge.templates[job.uid])

			if (istable(existingRow)) then
				ix.itemforge._clientTemplateHash = ix.itemforge._clientTemplateHash or {}
				ix.itemforge._clientTemplateHash[job.uid] = job.expected
				have = have + 1
				return
			end

			local data = loadEntry(bucket, job.uid)

			if (not istable(data)) then
				ix.itemforge.CacheDeleteEntry(bucket, job.uid)
				return
			end

			if (not trustIndex) then
				if (ix.itemforge.HashForgeValue(data) ~= job.expected) then
					ix.itemforge.CacheDeleteEntry(bucket, job.uid)
					return
				end
			end

			-- Always park the row in templates/backup for on-demand register.
			registerCached(bucket, job.uid, data, true)
			have = have + 1

			if (not doRegister or not CLIENT) then
				ix.itemforge._clientTemplateHash = ix.itemforge._clientTemplateHash or {}
				ix.itemforge._clientTemplateHash[job.uid] = job.expected
				return
			end

			local existing = ix.item and ix.item.list and ix.item.list[job.uid]
			local tracked = ix.itemforge._clientTemplateHash and ix.itemforge._clientTemplateHash[job.uid]

			if (existing and existing.isForgeItem == true and existing._ixForgeStub != true and tracked == job.expected) then
				return
			end

			if (ix.itemforge.EnsureTemplateRegisteredClient) then
				ix.itemforge.EnsureTemplateRegisteredClient(data, {knownHash = job.expected})
			elseif (ix.itemforge.RegisterTemplateClient) then
				ix.itemforge.RegisterTemplateClient(data)
				ix.itemforge._clientTemplateHash = ix.itemforge._clientTemplateHash or {}
				ix.itemforge._clientTemplateHash[job.uid] = job.expected
			end
		end

		-- Default burst 0: do not hitch the connecting frame / main menu.
		local burst = math.min(math.max(0, tonumber(opts.burst) or 0), #work)

		while (idx <= burst) do
			processOne(work[idx])
			idx = idx + 1
		end

		if (idx > #work) then
			ix.itemforge._diskHydrateDone = ix.itemforge._diskHydrateDone or {}
			ix.itemforge._diskHydrateDone[bucket] = true
			return have
		end

		timer.Remove(timerName)
		timer.Create(timerName, interval, 0, function()
			local budget = perTick

			while (budget > 0 and idx <= #work) do
				processOne(work[idx])
				idx = idx + 1
				budget = budget - 1
			end

			if (idx > #work) then
				timer.Remove(timerName)
				ix.itemforge._diskHydrateDone = ix.itemforge._diskHydrateDone or {}
				ix.itemforge._diskHydrateDone[bucket] = true
			end
		end)

		return #work
	end

	--- Soft disk hydrate after character load (never on main-menu connect).
	function ix.itemforge.StartBackgroundDiskHydrate(opts)
		if (not CLIENT) then
			return
		end

		opts = istable(opts) and opts or {}

		if (ix.itemforge._backgroundHydrateStarted and opts.force != true) then
			return
		end

		ix.itemforge._backgroundHydrateStarted = true
		hydrateAllFromIndex("templates", {
			trustIndex = true,
			register = false,
			burst = 0,
			budget = 6,
			interval = 0.1,
		})
		hydrateAllFromIndex("backup", {
			trustIndex = true,
			register = false,
			burst = 0,
			budget = 4,
			interval = 0.12,
		})
	end

	local function localLeaves(bucket)
		return ix.itemforge.BuildCacheLeaves(loadIndex(bucket))
	end

	local function missingPartsFromProbe(probe)
		local root = ix.itemforge.GetCacheRoot()
		local missing = {}

		for _, part in ipairs({"functions", "qualities", "creatorNames"}) do
			local path = root .. "/parts/" .. part .. ".json"
			local data = readJson(path)
			local expected = probe[part]

			if (istable(data) and expected and ix.itemforge.HashForgeValue(data) == expected) then
				ix.itemforge[part] = data
			else
				if (file.Exists(path, "DATA")) then
					file.Delete(path)
				end

				missing[#missing + 1] = part
			end
		end

		return missing
	end

	--- Compare local disk tree to the server probe. Either fully hydrate or ask for ranges.
	function ix.itemforge.ApplyCacheProbe(probe)
		probe = istable(probe) and probe or {}

		if (probe.schema ~= ix.itemforge.GetCacheSchemaId() or tonumber(probe.v) ~= ix.itemforge.CACHE_TREE_VERSION) then
			return {
				kind = "final",
				fullTemplates = true,
				fullBackup = true,
				templates = {},
				backup = {},
				parts = {"functions", "qualities", "creatorNames"},
			}
		end

		local fanout = tonumber(probe.fanout) or ix.itemforge.CACHE_TREE_FANOUT
		local templateInfo = istable(probe.templates) and probe.templates or {}
		local backupInfo = istable(probe.backup) and probe.backup or {}
		local localTemplateLeaves = localLeaves("templates")
		local localBackupLeaves = localLeaves("backup")
		local templateRoot = ix.itemforge.MerkleRoot(localTemplateLeaves, fanout)
		local backupRoot = ix.itemforge.MerkleRoot(localBackupLeaves, fanout)
		local serverTemplateCount = tonumber(templateInfo.count) or 0
		local serverBackupCount = tonumber(backupInfo.count) or 0
		local needTemplates = templateRoot ~= tostring(templateInfo.root or "") or #localTemplateLeaves ~= serverTemplateCount
		local needBackup = backupRoot ~= tostring(backupInfo.root or "") or #localBackupLeaves ~= serverBackupCount
		local parts = missingPartsFromProbe(probe)

		-- Empty / nearly empty local cache: skip the range walk and pull wholesale.
		-- Empty local cache: skip the range walk and request wholesale payloads.
		if ((serverTemplateCount > 0 and #localTemplateLeaves == 0)
			or (serverBackupCount > 0 and #localBackupLeaves == 0 and #localTemplateLeaves == 0)) then
			return {
				kind = "final",
				fullTemplates = serverTemplateCount > 0,
				fullBackup = serverBackupCount > 0 and #localBackupLeaves == 0,
				templates = {},
				backup = {},
				parts = parts,
			}
		end

		-- Merkle match on connect: seed hashes only. Do NOT read thousands of JSON files
		-- while the character menu is up — that was the multi-second menu hitch.
		-- Background hydrate starts after CharacterLoaded; TryEnsure loads single UIDs on demand.
		if (not needTemplates) then
			seedHashesFromIndex("templates")
		end

		if (not needBackup) then
			seedHashesFromIndex("backup")
		elseif (serverBackupCount > 0 and #localBackupLeaves == 0 and not needTemplates) then
			return {
				kind = "final",
				fullTemplates = false,
				templates = {},
				fullBackup = true,
				backup = {},
				parts = parts,
			}
		end

		if (needTemplates or needBackup) then
			return {
				kind = "need",
				templates = needTemplates,
				backup = needBackup,
				parts = parts,
			}
		end

		return {
			kind = "final",
			fullTemplates = false,
			templates = {},
			fullBackup = false,
			backup = {},
			parts = parts,
			cachedTemplates = #localTemplateLeaves,
			cachedBackup = #localBackupLeaves,
		}
	end

	--- Mark coarse ranges whose local UID-bounded hash does not match the server.
	function ix.itemforge.CompareCacheRanges(bucket, msg)
		msg = istable(msg) and msg or {}
		local ranges = msg.ranges or {}
		local index = loadIndex(bucket)
		local leaves = ix.itemforge.BuildCacheLeaves(index)
		local bad = {}
		local serverCount = tonumber(msg.count) or 0

		-- Extra/missing entries outside individual range windows still break the root.
		-- Force a full leaf reveal so orphans get deleted.
		if (#leaves ~= serverCount) then
			for rangeIndex = 1, math.max(#ranges, 1) do
				bad[#bad + 1] = rangeIndex
			end

			return bad
		end

		for rangeIndex, range in ipairs(ranges) do
			local a = tostring(range.a or "")
			local b = tostring(range.b or "")
			local expectedN = tonumber(range.n) or 0
			local nodes = {}

			for i = 1, #leaves do
				local uid = leaves[i].uid

				if (uid >= a and uid <= b) then
					nodes[#nodes + 1] = leaves[i].node
				elseif (uid > b) then
					break
				end
			end

			local localHash = (#nodes > 0) and joinHash(nodes) or util.CRC("empty")

			if (#nodes ~= expectedN or localHash ~= tostring(range.h or "")) then
				bad[#bad + 1] = rangeIndex
			else
				-- Range is good: hydrate those entries from disk now.
				for i = 1, #leaves do
					local uid = leaves[i].uid

					if (uid >= a and uid <= b) then
						local data = loadEntry(bucket, uid)

						if (istable(data)) then
							registerCached(bucket, uid, data)
						end
					elseif (uid > b) then
						break
					end
				end
			end
		end

		return bad
	end

	--- Apply a (partial or full) leaf hash map, hydrate matches, list misses.
	function ix.itemforge.ApplyCacheLeaves(bucket, msg)
		msg = istable(msg) and msg or {}
		local want = istable(msg.leaves) and msg.leaves or {}
		local root = ix.itemforge.GetCacheRoot()
		local index = loadIndex(bucket)
		local missing = {}
		local have = 0
		local into = (bucket == "backup") and (ix.itemforge.backup or {}) or (ix.itemforge.templates or {})

		if (bucket == "backup") then
			ix.itemforge.backup = into
		else
			ix.itemforge.templates = into
		end

		-- Drop obsolete local entries covered by this leaf reply.
		if (msg.full) then
			for uid in pairs(index) do
				if (want[uid] == nil) then
					ix.itemforge.CacheDeleteEntry(bucket, uid)
					into[uid] = nil
				end
			end

			index = loadIndex(bucket)
		else
			local function inBounds(uid)
				for _, bound in ipairs(msg.bounds or {}) do
					local a = tostring(bound.a or "")
					local b = tostring(bound.b or "")

					if (uid >= a and uid <= b) then
						return true
					end
				end

				return false
			end

			for uid in pairs(index) do
				if (inBounds(uid) and want[uid] == nil) then
					ix.itemforge.CacheDeleteEntry(bucket, uid)
					into[uid] = nil
					index[uid] = nil
				elseif (want[uid] and tostring(index[uid]) ~= tostring(want[uid])) then
					ix.itemforge.CacheDeleteEntry(bucket, uid)
					into[uid] = nil
					index[uid] = nil
				end
			end
		end

		for uid, expected in pairs(want) do
			uid = tostring(uid)
			expected = tostring(expected)
			local data = loadEntry(bucket, uid)

			if (istable(data) and ix.itemforge.HashForgeValue(data) == expected) then
				registerCached(bucket, uid, data)
				index[uid] = expected
				have = have + 1
			else
				if (file.Exists(root .. "/" .. bucket .. "/" .. cacheFileName(uid), "DATA")) then
					file.Delete(root .. "/" .. bucket .. "/" .. cacheFileName(uid))
				end

				index[uid] = nil
				into[uid] = nil
				missing[#missing + 1] = uid
			end
		end

		saveIndex(bucket, index)

		local total = table.Count(want)

		return {
			missing = missing,
			have = have,
			full = msg.full == true or (total > 0 and (#missing > 48 or #missing > total * 0.5)),
		}
	end

	-- Legacy entry used when a flat leaf manifest is still received.
	function ix.itemforge.ApplyCacheFromManifest(manifest)
		manifest = istable(manifest) and manifest or {}

		if (manifest.kind == "probe" or manifest.templates and manifest.templates.root) then
			return ix.itemforge.ApplyCacheProbe(manifest)
		end

		local result = ix.itemforge.ApplyCacheLeaves("templates", {
			leaves = manifest.templates or {},
			full = true,
		})
		local backupResult = ix.itemforge.ApplyCacheLeaves("backup", {
			leaves = manifest.backup or {},
			full = true,
		})
		local parts = missingPartsFromProbe(manifest)

		return {
			kind = "final",
			templates = result.missing,
			backup = backupResult.missing,
			parts = parts,
			fullTemplates = result.full,
			fullBackup = backupResult.full,
			cachedTemplates = result.have,
			cachedBackup = backupResult.have,
		}
	end
end
