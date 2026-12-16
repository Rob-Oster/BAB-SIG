-- Client: hashed DATA cache + reassembly of chunked Player Core handbook bodies.

if (!CLIENT) then return end

local HB = ix.handbook

HB.CACHE_ROOT = "helix/handbook/player_core"
HB.CACHE_MANIFEST = HB.CACHE_ROOT .. "/manifest.json"

local indexBuffers = {} -- [total] assembling
local bodyBuffers = {} -- [id] = {hash, total, chunks={}, compressed=bool}
local pendingRequests = {}
local fetchQueue = {}
local fetching = false
local onBodyReadyCallbacks = {} -- [id] = {fn, ...}

local function ensureCacheDir()
	if (!file.IsDir("helix", "DATA")) then
		file.CreateDir("helix")
	end

	if (!file.IsDir("helix/handbook", "DATA")) then
		file.CreateDir("helix/handbook")
	end

	if (!file.IsDir(HB.CACHE_ROOT, "DATA")) then
		file.CreateDir(HB.CACHE_ROOT)
	end
end

local function readManifest()
	ensureCacheDir()

	if (!file.Exists(HB.CACHE_MANIFEST, "DATA")) then
		return {}
	end

	local raw = file.Read(HB.CACHE_MANIFEST, "DATA") or ""
	local ok, data = pcall(util.JSONToTable, raw)

	if (ok and istable(data)) then
		return data
	end

	return {}
end

local function writeManifest(manifest)
	ensureCacheDir()
	file.Write(HB.CACHE_MANIFEST, util.TableToJSON(manifest or {}, true) or "{}")
end

local function bodyPath(id)
	return HB.CACHE_ROOT .. "/" .. id .. ".txt"
end

function HB.GetCachedBody(id)
	if (!isstring(id) or id == "") then
		return nil
	end

	id = string.lower(id)
	local art = HB.Get(id)
	local expected = art and art.contentHash or nil
	local manifest = readManifest()
	local localHash = manifest[id] and (istable(manifest[id]) and manifest[id].hash or manifest[id]) or nil

	if (expected and localHash and localHash != expected) then
		return nil
	end

	if (!file.Exists(bodyPath(id), "DATA")) then
		return nil
	end

	local body = file.Read(bodyPath(id), "DATA")

	if (!isstring(body) or body == "") then
		return nil
	end

	if (expected and util.SHA256 and util.SHA256(body) != expected) then
		file.Delete(bodyPath(id))
		manifest[id] = nil
		writeManifest(manifest)
		return nil
	end

	return body
end

function HB.IsBodyCached(id)
	return HB.GetCachedBody(id) != nil
end

local function saveBody(id, hash, body)
	ensureCacheDir()
	file.Write(bodyPath(id), body)

	local manifest = readManifest()
	manifest[id] = {hash = hash, fetchedAt = os.time()}
	writeManifest(manifest)

	local art = HB.Get(id)

	if (art) then
		art._cachedBody = body
	end

	local cbs = onBodyReadyCallbacks[id]

	if (istable(cbs)) then
		onBodyReadyCallbacks[id] = nil

		for _, fn in ipairs(cbs) do
			if (isfunction(fn)) then
				fn(body)
			end
		end
	end

	hook.Run("ixHandbookBodyReady", id, body)
end

function HB.WhenBodyReady(id, callback)
	if (!isfunction(callback)) then
		return
	end

	local body = HB.GetCachedBody(id)

	if (body) then
		callback(body)
		return
	end

	onBodyReadyCallbacks[id] = onBodyReadyCallbacks[id] or {}
	onBodyReadyCallbacks[id][#onBodyReadyCallbacks[id] + 1] = callback
	HB.RequestBodies({id})
end

local function pumpFetchQueue()
	if (fetching or #fetchQueue == 0) then
		return
	end

	fetching = true
	local batch = {}

	while (#batch < 2 and #fetchQueue > 0) do
		local id = table.remove(fetchQueue, 1)

		if (id and !pendingRequests[id] and !HB.IsBodyCached(id)) then
			pendingRequests[id] = true
			batch[#batch + 1] = id
		end
	end

	if (#batch == 0) then
		fetching = false
		return
	end

	net.Start("ixHandbookBodyReq")
		net.WriteUInt(#batch, 8)

		for _, id in ipairs(batch) do
			net.WriteString(id)
		end
	net.SendToServer()

	-- Allow another batch after a beat (chunks may still be in flight).
	timer.Simple(0.35, function()
		fetching = false
		pumpFetchQueue()
	end)
end

function HB.RequestBodies(ids)
	if (!istable(ids)) then
		return
	end

	for _, id in ipairs(ids) do
		id = string.lower(tostring(id or ""))

		if (id != "" and !HB.IsBodyCached(id) and !pendingRequests[id]) then
			local exists = false

			for _, qid in ipairs(fetchQueue) do
				if (qid == id) then
					exists = true
					break
				end
			end

			if (!exists) then
				fetchQueue[#fetchQueue + 1] = id
			end
		end
	end

	pumpFetchQueue()
end

function HB.RequestIndex()
	net.Start("ixHandbookIndexReq")
	net.SendToServer()
end

local function mergeIndexRows(rows)
	if (!istable(rows)) then
		return
	end

	HB.RegisterCategory("player_core", "Player Core", 20)

	local stale = {}

	for _, row in ipairs(rows) do
		if (istable(row) and isstring(row.id)) then
			local id = string.lower(row.id)
			local existing = HB.list[id] or {}

			HB.list[id] = {
				id = id,
				title = row.title or existing.title or id,
				category = row.category or "player_core",
				categoryName = row.categoryName or "Player Core",
				sort = tonumber(row.sort) or existing.sort or 100,
				keywords = row.keywords or "",
				icon = row.icon or HB.DEFAULT_ICON,
				sourceUrl = row.sourceUrl,
				contentHash = row.contentHash,
				lazyBody = true,
				body = "",
				tables = existing.tables,
			}

			if (!HB.IsBodyCached(id)) then
				stale[#stale + 1] = id
			end
		end
	end

	-- Prefetch nothing automatically for the whole catalog (too heavy);
	-- UI requests bodies on open. Keep stale list available.
	HB._staleLazyIds = stale
	hook.Run("ixHandbookIndexReady", rows)
end

net.Receive("ixHandbookIndexChunk", function()
	local seq = net.ReadUInt(16)
	local total = net.ReadUInt(16)
	local compressed = net.ReadBool()
	local len = net.ReadUInt(16)
	local chunk = net.ReadData(len)

	indexBuffers[total] = indexBuffers[total] or {compressed = compressed, parts = {}}
	local buf = indexBuffers[total]
	buf.compressed = compressed
	buf.parts[seq] = chunk

	local have = 0

	for i = 1, total do
		if (buf.parts[i]) then
			have = have + 1
		end
	end

	if (have < total) then
		return
	end

	local data = table.concat(buf.parts, "")
	indexBuffers[total] = nil

	if (compressed) then
		data = util.Decompress(data) or data
	end

	local ok, rows = pcall(util.JSONToTable, data)

	if (ok) then
		mergeIndexRows(rows)
	end
end)

net.Receive("ixHandbookBodyChunk", function()
	local id = string.lower(net.ReadString() or "")
	local hash = net.ReadString() or ""
	local seq = net.ReadUInt(16)
	local total = net.ReadUInt(16)
	local compressed = net.ReadBool()
	local len = net.ReadUInt(16)
	local chunk = net.ReadData(len)

	if (id == "") then
		return
	end

	bodyBuffers[id] = bodyBuffers[id] or {hash = hash, total = total, compressed = compressed, parts = {}}
	local buf = bodyBuffers[id]
	buf.hash = hash
	buf.total = total
	buf.compressed = compressed
	buf.parts[seq] = chunk

	local have = 0

	for i = 1, total do
		if (buf.parts[i]) then
			have = have + 1
		end
	end

	if (have < total) then
		return
	end

	local data = table.concat(buf.parts, "")
	bodyBuffers[id] = nil
	pendingRequests[id] = nil

	if (compressed) then
		data = util.Decompress(data) or ""
	end

	if (hash != "" and util.SHA256 and util.SHA256(data) != hash) then
		ErrorNoHalt("[Haven Handbook] Body hash mismatch for " .. id .. "\n")
		return
	end

	saveBody(id, hash, data)
end)

hook.Add("InitPostEntity", "ixHandbookRequestIndex", function()
	timer.Simple(2, function()
		HB.RequestIndex()
	end)
end)

-- Re-request index when opening help in case of late registration.
hook.Add("CreateMenuButtons", "ixHandbookRefreshIndex", function()
	HB.RequestIndex()
end)
