ix.spy = ix.spy or {}

-- Lossless cold-storage for intercept logs.
--
-- A "store" is any table with a growing `.logs` list (FST-82 bucket, radio channel,
-- NVS archive). A plain array is expensive to JSON-encode on every SetData and can
-- overflow the join sync, so keep a small live buffer and fold old lines into cold chunks:
--
--   store.logs       = recent entries, plain
--   store.coldChunks = base64(Compress(json(CHUNK_SIZE entries)))
--   store.coldCount  = lines in coldChunks, so counting never decompresses
--
-- Cold chunks are opaque strings: they ride through JSON storage and SaveData and are
-- only decompressed when a player opens the log to read it. Nothing is dropped; the
-- high ceiling is just a runaway backstop.

ix.spy.LOG_CHUNK_SIZE = 100      -- lines per cold chunk; fold takes exactly this many
ix.spy.LOG_LIVE_MAX = 100        -- fold the oldest CHUNK_SIZE once the live buffer passes this
ix.spy.LOG_HARD_CEILING = 250000 -- runaway backstop only
ix.spy.LOG_BYTE_BUDGET = 45000   -- per-store byte cap; keeps item.data under the 64KB ix_items TEXT column
ix.spy.RECEIVER_ENTITY_BYTE_BUDGET = 2000000 -- A3s persist to the save file, not ix_items; no column wall

-- entries -> JSON-safe string. util.Compress is binary, so base64 it or it corrupts in JSON storage.
function ix.spy.CompressLogChunk(entries)
	local json = util.TableToJSON(entries or {})

	if (!isstring(json) or json == "") then
		return ""
	end

	return util.Base64Encode(util.Compress(json), true)
end

-- inverse of CompressLogChunk; always returns a table.
function ix.spy.DecompressLogChunk(blob)
	if (!isstring(blob) or blob == "") then
		return {}
	end

	local packed = util.Base64Decode(blob)

	if (!isstring(packed) or packed == "") then
		return {}
	end

	local json = util.Decompress(packed, ix.spy.LOG_CHUNK_SIZE * 4096) -- cap so a corrupt blob can't bomb memory

	if (!isstring(json) or json == "") then
		return {}
	end

	local decoded = util.JSONToTable(json)

	return istable(decoded) and decoded or {}
end

-- total lines without touching cold chunks.
function ix.spy.LogStoreCount(store)
	if (!istable(store)) then
		return 0
	end

	return (tonumber(store.coldCount) or 0) + #(store.logs or {})
end

-- fold the oldest CHUNK_SIZE live lines into a cold chunk. cold chunks are always
-- full; any short remainder stays in the live buffer.
function ix.spy.LogStoreFold(store, chunkSize)
	if (!istable(store)) then
		return
	end

	chunkSize = chunkSize or ix.spy.LOG_CHUNK_SIZE
	local logs = store.logs or {}

	if (#logs <= chunkSize) then
		return
	end

	local slice = {}

	for i = 1, chunkSize do
		slice[i] = logs[i]
	end

	store.coldChunks = store.coldChunks or {}
	store.coldChunks[#store.coldChunks + 1] = ix.spy.CompressLogChunk(slice)
	store.coldCount = (tonumber(store.coldCount) or 0) + chunkSize

	local kept = {}

	for i = chunkSize + 1, #logs do
		kept[#kept + 1] = logs[i]
	end

	store.logs = kept

	-- runaway backstop: drop oldest cold chunk if we blow past the ceiling. only lossy path; should never fire.
	while (ix.spy.LogStoreCount(store) > ix.spy.LOG_HARD_CEILING and #store.coldChunks > 0) do
		table.remove(store.coldChunks, 1)
		store.coldCount = math.max(0, (tonumber(store.coldCount) or 0) - chunkSize)
	end
end

-- serialized weight of a store: cold chunk strings + live buffer as JSON.
function ix.spy.LogStoreBytes(store)
	if (!istable(store)) then
		return 0
	end

	local total = 0

	for _, blob in ipairs(store.coldChunks or {}) do
		total = total + #blob
	end

	local logs = store.logs or {}

	if (#logs > 0) then
		local ok, json = pcall(util.TableToJSON, logs)

		if (ok and isstring(json)) then
			total = total + #json
		end
	end

	return total
end

-- append one entry, folding to cold storage when the live buffer fills.
-- returns false (entry NOT stored) once the store hits the byte budget.
function ix.spy.LogStoreAppend(store, entry, liveMax, chunkSize, byteBudget)
	if (!istable(store) or !istable(entry)) then
		return false
	end

	if (ix.spy.LogStoreBytes(store) >= (byteBudget or ix.spy.LOG_BYTE_BUDGET)) then
		return false
	end

	liveMax = liveMax or ix.spy.LOG_LIVE_MAX
	chunkSize = chunkSize or ix.spy.LOG_CHUNK_SIZE

	store.logs = store.logs or {}
	store.logs[#store.logs + 1] = entry

	if (#store.logs > liveMax) then
		ix.spy.LogStoreFold(store, chunkSize)
	end

	return true
end

-- full ordered list (cold chunks oldest-first, then live buffer).
-- ONLY function that decompresses; call only when viewing/exporting.
function ix.spy.LogStoreReadAll(store)
	if (!istable(store)) then
		return {}
	end

	local out = {}

	for _, blob in ipairs(store.coldChunks or {}) do
		local chunk = ix.spy.DecompressLogChunk(blob)

		for j = 1, #chunk do
			out[#out + 1] = chunk[j]
		end
	end

	for _, entry in ipairs(store.logs or {}) do
		out[#out + 1] = entry
	end

	return out
end

-- wipe every line, live and cold.
function ix.spy.LogStoreClear(store)
	if (!istable(store)) then
		return
	end

	store.logs = {}
	store.coldChunks = nil
	store.coldCount = nil
end

-- legacy data: a store loaded from disk with a huge plain `.logs` (old uncapped format)
-- gets its overflow folded into cold chunks instead of dropped. returns true if changed.
-- safe to call repeatedly; no-op once live buffer is back under LIVE_MAX.
function ix.spy.LogStoreCompact(store, liveMax, chunkSize)
	if (!istable(store) or !istable(store.logs)) then
		return false
	end

	liveMax = liveMax or ix.spy.LOG_LIVE_MAX
	chunkSize = chunkSize or ix.spy.LOG_CHUNK_SIZE

	if (#store.logs <= liveMax) then
		return false
	end

	while (#store.logs > liveMax) do
		local before = #store.logs
		ix.spy.LogStoreFold(store, chunkSize)

		if (#store.logs >= before) then
			break -- guard against stuck loop if chunkSize >= liveMax
		end
	end

	return true
end

-- compress everything into cold chunks, empty the live buffer. for write-once storage
-- (NVS archives). returns true if it folded anything.
function ix.spy.LogStoreFreeze(store, chunkSize)
	if (!istable(store) or !istable(store.logs) or #store.logs == 0) then
		return false
	end

	chunkSize = chunkSize or ix.spy.LOG_CHUNK_SIZE
	local logs = store.logs

	store.coldChunks = store.coldChunks or {}

	for i = 1, #logs, chunkSize do
		local slice = {}

		for j = i, math.min(i + chunkSize - 1, #logs) do
			slice[#slice + 1] = logs[j]
		end

		store.coldChunks[#store.coldChunks + 1] = ix.spy.CompressLogChunk(slice)
		store.coldCount = (tonumber(store.coldCount) or 0) + #slice
	end

	store.logs = {}

	return true
end

-- replace all lines with a new full list. old cold chunks are discarded (the new list
-- IS the complete content). freeze=true compresses the whole list for cold storage;
-- otherwise it re-folds to a live buffer. used by translate/notate write-back.
function ix.spy.LogStoreReplaceAll(store, list, freeze)
	if (!istable(store)) then
		return
	end

	store.logs = istable(list) and list or {}
	store.coldChunks = nil
	store.coldCount = nil

	if (freeze) then
		ix.spy.LogStoreFreeze(store)
	else
		ix.spy.LogStoreCompact(store)
	end
end
