if (!CLIENT) then return end

-- Client side of CENT preset hash cache + catalog request helper.

local rpg = ix.haven.rpg

local pendingBodies = {}
local syncing = false

local function rebuildIndexFromMap(presets, serverHashes)
	local hashes = {}

	for id, preset in pairs(presets or {}) do
		local hash = (serverHashes and serverHashes[id]) or rpg.HashCentPreset(preset)
		hashes[id] = hash
		rpg.StoreCentCachedPreset(id, preset, hash)
	end

	local index = {
		v = rpg.CENT_CACHE_VERSION,
		hashes = hashes,
		root = rpg.BuildCentPresetRootHash(hashes),
		folders = rpg.BuildCentFolderHashMap(presets, hashes)
	}

	rpg.SaveCentCacheIndex(index)

	return index
end

local function requestCatalogSync()
	if (syncing) then
		return
	end

	syncing = true
	pendingBodies = {}

	local index = rpg.LoadCentCacheIndex and rpg.LoadCentCacheIndex() or {hashes = {}, root = ""}

	-- Hydrate from disk first so the toolgun isn't empty while waiting on net.
	if (rpg.HydrateCentPresetsFromCache and rpg.ApplyCentCatalogLocal) then
		local hydrated = rpg.HydrateCentPresetsFromCache(index.hashes or {})
		local rows = {}

		for id, preset in pairs(hydrated) do
			rows[#rows + 1] = {
				id = id,
				faction = rpg.GetCentFaction and rpg.GetCentFaction(preset) or "Unsorted",
				name = preset.name or id,
				allegiance = preset.allegiance or "Hostiles",
				partyId = preset.partyId or "",
				archived = preset.archived == true,
				folder = preset.folder or ""
			}
		end

		table.sort(rows, function(a, b)
			return string.lower(a.name or "") < string.lower(b.name or "")
		end)

		rpg.ApplyCentCatalogLocal(rows, hydrated)
	end

	net.Start("ixSf2eCentCacheReport")
		net.WriteString(tostring(index.root or ""))
		net.WriteTable(index.hashes or {})
	net.SendToServer()

	timer.Simple(8, function()
		syncing = false
	end)
end

rpg.RequestCentPresetCatalog = requestCatalogSync

net.Receive("ixSf2eCentPresetCatalog", function()
	local meta = net.ReadTable() or {}
	local catalogRows = meta.catalog or {}
	local serverHashes = meta.hashes or {}
	local index = rpg.LoadCentCacheIndex and rpg.LoadCentCacheIndex() or {hashes = {}}

	-- Keep bodies we already trust; drop orphans.
	local presets = rpg.HydrateCentPresetsFromCache(serverHashes) or {}

	for id, hash in pairs(index.hashes or {}) do
		if (!serverHashes[id]) then
			-- orphaned local entry; ignore
		end
	end

	rpg._centPendingServerHashes = serverHashes
	rpg._centPendingRoot = meta.root
	rpg._centCatalogFolders = meta.folders or rpg.GetCentPresetFolders(presets)
	rpg.ApplyCentCatalogLocal(catalogRows, presets)

	-- Chunks may follow; syncing clears when the final chunk arrives.
end)

net.Receive("ixSf2eCentPresetChunk", function()
	local done = net.ReadBool()
	local batch = net.ReadTable() or {}

	for id, preset in pairs(batch) do
		if (istable(preset)) then
			pendingBodies[id] = preset
		end
	end

	local map = table.Copy(rpg._centPresetMap or {})

	for id, preset in pairs(pendingBodies) do
		map[id] = preset
	end

	rpg._centPresetMap = map

	if (done) then
		local hashes = rpg._centPendingServerHashes or rpg.BuildCentPresetHashMap(map)
		rebuildIndexFromMap(map, hashes)
		rpg.ApplyCentCatalogLocal(rpg._centCatalogRows or {}, map)
		pendingBodies = {}
		syncing = false
	end
end)

-- First admin spawn / tool use.
hook.Add("InitPostEntity", "ixSf2eCentCacheBoot", function()
	timer.Simple(2, function()
		if (LocalPlayer():IsAdmin()) then
			requestCatalogSync()
		end
	end)
end)
