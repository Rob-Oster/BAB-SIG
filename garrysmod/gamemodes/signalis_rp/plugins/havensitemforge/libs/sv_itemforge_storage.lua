-- SERVER: Item Forge library (templates, backup, qualities, functions) in MySQL/SQLite.
-- Keys: templates | backup | qualities | functions — each row stores a full JSON object (see PersistKVKey).
-- Per-inventory item instance fields (e.g. data.quality, data.stack) and world positions are persisted by Helix's
-- own tables (e.g. ix_items / inventories), same as non-forge items. ix_itemforge_kv only stores the template library.
-- Forge world drops use the same ix_items rows; templates must be registered (ix.item.list) before those rows restore.
-- Legacy JSON under data/itemforge/*.json is migrated once when DB rows are empty.

ix.itemforge = ix.itemforge or {}

local TABLE_NAME = "ix_itemforge_kv"

local FILE_TEMPLATES = "itemforge/templates.json"
local FILE_BACKUP = "itemforge/backup.json"
local FILE_QUALITIES = "itemforge/qualities.json"
local FILE_FUNCTIONS = "itemforge/functions.json"

local MYSQL_QUERY_TIMEOUT = 30

local function adapter()
	return ix.db and ix.db.config and ix.db.config.adapter or "sqlite"
end

local function isSQLite()
	return adapter() == "sqlite"
end

local function isMySQL()
	return not isSQLite() and mysql and mysql.RawQuery ~= nil
end

--- Inter-server forge sync is mysqloo-only. Never allow sqlite/sv.db nodes to send or apply peer resyncs.
function ix.itemforge.CanUseInterServerLibrarySync()
	if adapter() == "sqlite" or isSQLite() then
		return false
	end

	if adapter() ~= "mysqloo" then
		return false
	end

	if not mysql or mysql.module ~= "mysqloo" or not mysql.RawQuery then
		return false
	end

	return true
end

--- Let mysqloo (or Helix's query queue) process while we wait on an async callback.
local function serviceMySQL()
	if mysql.module == "mysqloo" and mysql.connection and mysql.connection.poll then
		mysql.connection:poll()
	elseif mysql.Think then
		mysql:Think()
	end
end

--- RawQuery with a timeout. Helix/mysqloo do not invoke the callback on query error; without a timeout,
--- a failed SELECT during boot would hang forever if something blocked the poll loop.
local function rawQueryAsync(query, callback, timeout)
	timeout = timeout or MYSQL_QUERY_TIMEOUT
	local finished = false

	local function finish(result, ...)
		if finished then return end
		finished = true
		callback(result, ...)
	end

	mysql:RawQuery(query, finish)

	timer.Simple(timeout, function()
		if not finished then
			ErrorNoHalt("[ItemForge] Timed out waiting for MySQL query (" .. tostring(timeout) .. "s).\n")
			finish(false)
		end
	end)
end

function ix.itemforge.EnsureItemForgeKVTable(done)
	if isSQLite() then
		sql.Query([[
			CREATE TABLE IF NOT EXISTS `ix_itemforge_kv` (
				`store_key` VARCHAR(32) NOT NULL PRIMARY KEY,
				`store_value` TEXT NOT NULL
			)
		]])
		if done then done(true) end
		return
	end

	if not isMySQL() then
		if done then done(false) end
		return
	end

	rawQueryAsync([[
		CREATE TABLE IF NOT EXISTS `ix_itemforge_kv` (
			`store_key` VARCHAR(32) NOT NULL,
			`store_value` LONGTEXT NOT NULL,
			PRIMARY KEY (`store_key`)
		)
	]], function(result)
		-- false = error/timeout; anything else means CREATE finished (table exists or was created).
		if done then done(result ~= false) end
	end)
end

local function escapeSqlString(s)
	if isSQLite() then
		return sql.SQLStr(tostring(s))
	end
	if mysql and mysql.Escape then
		return "'" .. mysql:Escape(tostring(s)) .. "'"
	end
	return "'" .. string.gsub(tostring(s), "'", "''") .. "'"
end

--- Read legacy data/*.json into memory if present (used when DB has no row yet).
local function loadLegacyFile(path)
	if not file.Exists(path, "DATA") then return nil end
	local js = file.Read(path, "DATA")
	if not js or js == "" then return nil end
	local ok, data = pcall(util.JSONToTable, js)
	if ok and data then return data end
	return nil
end

--- Prefer autosave mirrors (written on successful Persist) over stale root JSON.
local function loadLegacyFilePreferAutosave(key, path)
	local autosavePath = "itemforge/autosave/" .. tostring(key) .. ".json"
	local auto = loadLegacyFile(autosavePath)

	if istable(auto) and next(auto) ~= nil then
		return auto
	end

	return loadLegacyFile(path)
end

--- After a successful DB read, if a bucket is empty, pull from disk once and persist to DB.
--- Never force-writes empty `{}` files. Never persists when DB read failed (could clobber a good row).
function ix.itemforge.MigrateLegacyFilesToDatabaseIfNeeded()
	local allowPersist = ix.itemforge._forgeKvLoadOk == true

	local function migrateKey(key, path, getTbl, setTbl)
		local t = getTbl()
		if t and next(t) ~= nil then return end

		local legacy = loadLegacyFilePreferAutosave(key, path)
		-- Empty `{}` is a valid JSON table — must not force-REPLACE the DB with nothing.
		if not legacy or not istable(legacy) or next(legacy) == nil then return end

		setTbl(legacy)

		if allowPersist then
			ix.itemforge.PersistKVKey(key, legacy, { force = true })
		end
	end

	migrateKey("templates", FILE_TEMPLATES, function() return ix.itemforge.templates end, function(v) ix.itemforge.templates = v end)
	migrateKey("backup", FILE_BACKUP, function() return ix.itemforge.backup end, function(v) ix.itemforge.backup = v end)
	migrateKey("qualities", FILE_QUALITIES, function() return ix.itemforge.qualities end, function(v) ix.itemforge.qualities = v end)
	migrateKey("functions", FILE_FUNCTIONS, function() return ix.itemforge.functions end, function(v) ix.itemforge.functions = v end)
end

local function countEntries(tbl)
	local n = 0
	if not istable(tbl) then return 0 end
	for _ in pairs(tbl) do
		n = n + 1
	end
	return n
end

--- Apply rows from SELECT store_key, store_value.
--- replace=true clears live buckets first (peer resync must drop deleted entries).
local function applyKVRows(rows, replace)
	if not istable(rows) then return true end

	if replace then
		ix.itemforge.templates = {}
		ix.itemforge.backup = {}
		ix.itemforge.qualities = {}
		ix.itemforge.functions = {}
	else
		ix.itemforge.templates = ix.itemforge.templates or {}
		ix.itemforge.backup = ix.itemforge.backup or {}
		ix.itemforge.qualities = ix.itemforge.qualities or {}
		ix.itemforge.functions = ix.itemforge.functions or {}
	end

	local sawTemplatesRow = false

	for _, row in ipairs(rows) do
		local key = row.store_key or row.Store_Key
		local val = row.store_value or row.Store_Value
		if isstring(key) and isstring(val) then
			local ok, data = pcall(util.JSONToTable, val)
			if ok and istable(data) then
				if key == "templates" then
					sawTemplatesRow = true
					for uid, t in pairs(data) do
						if istable(t) then
							t.weight = tonumber(t.weight) or nil
							ix.itemforge.templates[tostring(uid)] = t
						end
					end
				elseif key == "backup" then
					for uid, t in pairs(data) do
						if istable(t) then
							t.weight = tonumber(t.weight) or nil
							ix.itemforge.backup[tostring(uid)] = t
						end
					end
				elseif key == "qualities" then
					for id, q in pairs(data) do
						ix.itemforge.qualities[tostring(id)] = q
					end
				elseif key == "functions" then
					for id, fn in pairs(data) do
						ix.itemforge.functions[tostring(id)] = fn
					end
				end
			else
				ErrorNoHalt("[ItemForge] Failed to parse ix_itemforge_kv JSON for key '" .. tostring(key)
					.. "' (len=" .. tostring(#val) .. ").\n")
				if key == "templates" then
					sawTemplatesRow = true
					ix.itemforge._forgeTemplatesParseFailed = true
				end
			end
		end
	end

	local tCount = countEntries(ix.itemforge.templates)
	local bCount = countEntries(ix.itemforge.backup)
	ix.itemforge._forgeTemplatesLoadedCount = tCount
	ix.itemforge._forgeTemplatesPersistedCount = tCount
	ix.itemforge._forgeBackupLoadedCount = bCount
	ix.itemforge._forgeBackupPersistedCount = bCount

	MsgN(string.format("[ItemForge] KV applied: templates=%d backup=%d qualities=%d functions=%d",
		tCount, bCount, countEntries(ix.itemforge.qualities), countEntries(ix.itemforge.functions)))

	-- A templates row that failed to parse must not unlock writes (would REPLACE a full catalog with {}).
	if sawTemplatesRow and ix.itemforge._forgeTemplatesParseFailed then
		return false
	end

	-- Non-templates parse errors are logged but do not block the whole forge load.
	return true
end

local function normalizeSqlRows(rows)
	if rows == false then return {} end
	if not istable(rows) then return {} end
	-- Single-row results may be one object instead of { row1, row2, ... }
	if rows[1] == nil and rows.store_key ~= nil then
		return { rows }
	end
	return rows
end

local function anyForgeDataLoaded()
	return (next(ix.itemforge.templates or {}) ~= nil)
		or (next(ix.itemforge.backup or {}) ~= nil)
		or (next(ix.itemforge.qualities or {}) ~= nil)
		or (next(ix.itemforge.functions or {}) ~= nil)
end

local SNAPSHOT_KEEP = 12

local function ensureItemforgeDataDirs()
	if not file.IsDir("itemforge", "DATA") then file.CreateDir("itemforge", "DATA") end
	if not file.IsDir("itemforge/autosave", "DATA") then file.CreateDir("itemforge/autosave", "DATA") end
	if not file.IsDir("itemforge/snapshots", "DATA") then file.CreateDir("itemforge/snapshots", "DATA") end
end

local function pruneSnapshots(key)
	local files = file.Find("itemforge/snapshots/" .. tostring(key) .. "_*.json", "DATA") or {}

	if #files <= SNAPSHOT_KEEP then return end

	table.sort(files)

	for i = 1, #files - SNAPSHOT_KEEP do
		file.Delete("itemforge/snapshots/" .. files[i])
	end
end

--- Timestamped copy before a risky templates/backup write (keeps last SNAPSHOT_KEEP).
local function writeRotatingSnapshot(key, js)
	if key != "templates" and key != "backup" then return end
	if not js or js == "" then return end

	ensureItemforgeDataDirs()
	local stamp = os.date("%Y%m%d_%H%M%S")
	file.Write("itemforge/snapshots/" .. tostring(key) .. "_" .. stamp .. ".json", js)
	pruneSnapshots(key)
end

--- Mirror non-empty KV buckets to data/itemforge/autosave/<key>.json (recovery if DB misconfigured).
local function mirrorKVToAutosave(key, tbl)
	if not istable(tbl) or next(tbl) == nil then return end
	ensureItemforgeDataDirs()
	local js = util.TableToJSON(tbl)
	if js and js ~= "" then
		file.Write("itemforge/autosave/" .. tostring(key) .. ".json", js)
	end
end

local function notePersistedCount(key, count)
	count = tonumber(count) or 0

	if key == "templates" then
		ix.itemforge._forgeTemplatesLoadedCount = count
		ix.itemforge._forgeTemplatesPersistedCount = count
	elseif key == "backup" then
		ix.itemforge._forgeBackupLoadedCount = count
		ix.itemforge._forgeBackupPersistedCount = count
	end
end

local function lastPersistedCount(key)
	if key == "templates" then
		return tonumber(ix.itemforge._forgeTemplatesPersistedCount)
			or tonumber(ix.itemforge._forgeTemplatesLoadedCount)
			or 0
	end

	if key == "backup" then
		return tonumber(ix.itemforge._forgeBackupPersistedCount)
			or tonumber(ix.itemforge._forgeBackupLoadedCount)
			or 0
	end

	return 0
end

function ix.itemforge.LoadForgeDataFromDatabaseSync()
	if not isSQLite() then return false end
	ix.itemforge.EnsureItemForgeKVTable()
	ix.itemforge._forgeTemplatesParseFailed = false
	local q = "SELECT `store_key`, `store_value` FROM `" .. TABLE_NAME .. "`"
	local rows = sql.Query(q)
	if rows == false then
		ErrorNoHalt("[ItemForge] Failed to read KV table: " .. tostring(sql.LastError and sql.LastError() or "?") .. "\n")
		return false
	end
	return applyKVRows(normalizeSqlRows(rows), false) == true
end

local function loadForgeDataFromDatabaseMySQLAsync(done, replace)
	if not isMySQL() then
		if done then done(false) end
		return
	end

	ix.itemforge.EnsureItemForgeKVTable(function(createOk)
		if createOk == false then
			ErrorNoHalt("[ItemForge] Failed to ensure ix_itemforge_kv table (MySQL).\n")
			if done then done(false) end
			return
		end

		ix.itemforge._forgeTemplatesParseFailed = false
		rawQueryAsync("SELECT `store_key`, `store_value` FROM `" .. TABLE_NAME .. "`", function(result)
			if result == false then
				ErrorNoHalt("[ItemForge] MySQL query failed reading ix_itemforge_kv.\n")
				if done then done(false) end
				return
			end

			local applied = applyKVRows(normalizeSqlRows(result or {}), replace == true)
			if done then done(applied == true) end
		end)
	end)
end

function ix.itemforge.LoadForgeDataFromDatabaseAsync(done, replace)
	if isSQLite() then
		-- SQLite path has no shared multi-node KV; still support replace for tools.
		if replace then
			ix.itemforge.templates = {}
			ix.itemforge.backup = {}
			ix.itemforge.qualities = {}
			ix.itemforge.functions = {}
		end
		local ok = ix.itemforge.LoadForgeDataFromDatabaseSync()
		if done then done(ok) end
		return
	end

	loadForgeDataFromDatabaseMySQLAsync(done, replace)
end

--- Live memory for each KV bucket (always re-read at write time — never use a stale snapshot).
local function liveBucket(key)
	if key == "templates" then return ix.itemforge.templates or {} end
	if key == "backup" then return ix.itemforge.backup or {} end
	if key == "qualities" then return ix.itemforge.qualities or {} end
	if key == "functions" then return ix.itemforge.functions or {} end
	return nil
end

--- Per-key MySQL write queue. Each PersistKVKey used to fire REPLACE with a frozen JSON snapshot;
--- overlapping async writes meant an older catalog could finish last and erase newer templates.
local kvWriteState = {}

local function getKvWriteState(key)
	local st = kvWriteState[key]
	if not st then
		st = { gen = 0, inflight = false, pending = false, force = false }
		kvWriteState[key] = st
	end
	return st
end

local function flushKvWrite(key)
	local st = getKvWriteState(key)
	if st.inflight or not st.pending then return end

	local tbl = liveBucket(key)
	if tbl == nil then
		st.pending = false
		return
	end

	local opts = { force = st.force == true }
	st.force = false
	st.pending = false

	if not opts.force and ix.itemforge._forgeKvLoadOk == false then
		ErrorNoHalt("[ItemForge] PersistKVKey('" .. key .. "') skipped: forge KV load was not confirmed OK (prevents writing empty data over a good database).\n")
		return
	end

	if not opts.force and ix.itemforge._forgeTemplatesParseFailed and key == "templates" then
		ErrorNoHalt("[ItemForge] PersistKVKey('templates') skipped: boot JSON parse failed for templates.\n")
		return
	end

	local js = util.TableToJSON(tbl)
	if not js then
		ErrorNoHalt("[ItemForge] PersistKVKey('" .. key .. "') TableToJSON failed.\n")
		return
	end

	local newCount = countEntries(tbl)
	local prev = lastPersistedCount(key)

	if (key == "templates" or key == "backup") and prev > 0 and newCount < prev then
		writeRotatingSnapshot(key, js)
	end

	MsgN(string.format("[ItemForge] PersistKVKey('%s') writing %d entries (was %d)%s",
		key, newCount, prev, opts.force and " [force]" or ""))

	local genAtStart = st.gen
	st.inflight = true

	local escKey = escapeSqlString(key)
	local escVal = escapeSqlString(js)
	rawQueryAsync("REPLACE INTO `" .. TABLE_NAME .. "` (`store_key`, `store_value`) VALUES (" .. escKey .. ", " .. escVal .. ")", function(result)
		st.inflight = false

		if result == false then
			ErrorNoHalt("[ItemForge] PersistKVKey MySQL REPLACE failed for '" .. key .. "'.\n")
		else
			notePersistedCount(key, countEntries(liveBucket(key)))
			mirrorKVToAutosave(key, liveBucket(key))
		end

		-- Another Persist arrived while we were writing — flush again from live memory.
		if st.gen ~= genAtStart or st.pending then
			st.pending = true
			flushKvWrite(key)
		end
	end)
end

--- Persist one logical key (templates / backup / qualities / functions) as JSON.
--- opts.force = true bypasses the "load OK" gate (used only for legacy migration from disk → DB).
--- Always persists the live bucket for that key (tbl arg is ignored for content; kept for call-site compat).
function ix.itemforge.PersistKVKey(key, tbl, opts)
	opts = opts or {}
	key = tostring(key or "")
	if key == "" then return false end

	local live = liveBucket(key)
	if live == nil then
		-- Unknown key: fall through with provided tbl (migration / tools).
		live = istable(tbl) and tbl or {}
	end

	if not opts.force and ix.itemforge._forgeKvLoadOk == false then
		ErrorNoHalt("[ItemForge] PersistKVKey('" .. key .. "') skipped: forge KV load was not confirmed OK (prevents writing empty data over a good database).\n")
		return false
	end

	if not opts.force and ix.itemforge._forgeTemplatesParseFailed and key == "templates" then
		ErrorNoHalt("[ItemForge] PersistKVKey('templates') skipped: boot JSON parse failed for templates.\n")
		return false
	end

	local js = util.TableToJSON(live)
	if not js then return false end

	local newCount = countEntries(live)
	local prev = lastPersistedCount(key)

	if (key == "templates" or key == "backup") and prev > 0 and newCount < prev then
		writeRotatingSnapshot(key, js)
	end

	if isSQLite() then
		ix.itemforge.EnsureItemForgeKVTable()
		local escKey = escapeSqlString(key)
		local escVal = escapeSqlString(js)
		-- Atomic upsert — never DELETE then INSERT (a failed INSERT used to leave the key missing).
		local ins = sql.Query("INSERT OR REPLACE INTO `" .. TABLE_NAME .. "` (`store_key`, `store_value`) VALUES (" .. escKey .. ", " .. escVal .. ")")
		if ins == false then
			ErrorNoHalt("[ItemForge] PersistKVKey SQLite INSERT OR REPLACE failed for '" .. key .. "': " .. tostring(sql.LastError and sql.LastError() or "?") .. "\n")
			return false
		end
		notePersistedCount(key, newCount)
		MsgN(string.format("[ItemForge] PersistKVKey('%s') wrote %d entries (was %d)", key, newCount, prev))
		mirrorKVToAutosave(key, live)
		return true
	end

	if isMySQL() then
		local st = getKvWriteState(key)
		st.gen = st.gen + 1
		st.pending = true
		if opts.force then st.force = true end
		flushKvWrite(key)
		return true
	end

	return false
end

-- Replace shared file-based saves (called from sh_* libs on SERVER).
function ix.itemforge.PersistTemplates()
	ix.itemforge.PersistKVKey("templates", ix.itemforge.templates or {})
end

function ix.itemforge.PersistBackup()
	ix.itemforge.PersistKVKey("backup", ix.itemforge.backup or {})
end

function ix.itemforge.PersistQualities()
	ix.itemforge.PersistKVKey("qualities", ix.itemforge.qualities or {})
end

function ix.itemforge.PersistFunctions()
	ix.itemforge.PersistKVKey("functions", ix.itemforge.functions or {})
end

--- Admin: force-persist a KV bucket (bypasses load-OK gate).
function ix.itemforge.ForcePersistKVKey(key)
	return ix.itemforge.PersistKVKey(tostring(key or ""), nil, { force = true })
end

--- Admin: write rotating snapshots of current templates + backup to data/itemforge/snapshots/.
function ix.itemforge.SnapshotCatalogNow()
	ensureItemforgeDataDirs()
	local keys = { "templates", "backup" }

	for _, key in ipairs(keys) do
		local tbl = liveBucket(key)
		if istable(tbl) and next(tbl) ~= nil then
			local js = util.TableToJSON(tbl)
			if js and js ~= "" then
				writeRotatingSnapshot(key, js)
				mirrorKVToAutosave(key, tbl)
			end
		end
	end

	return true
end

--- Admin: reload templates from autosave into memory and force-persist (recovery).
function ix.itemforge.RestoreTemplatesFromAutosave()
	local legacy = loadLegacyFilePreferAutosave("templates", FILE_TEMPLATES)

	if not legacy or not istable(legacy) or next(legacy) == nil then
		return false, "No non-empty templates autosave/legacy JSON found under data/itemforge/."
	end

	ix.itemforge.templates = legacy
	ix.itemforge._forgeKvLoadOk = true
	ix.itemforge._forgeTemplatesParseFailed = false
	notePersistedCount("templates", 0)
	ix.itemforge.PersistKVKey("templates", legacy, { force = true })
	notePersistedCount("templates", countEntries(legacy))

	if ix.itemforge.RegisterTemplate then
		for _, t in pairs(legacy) do
			if istable(t) and t.uniqueID then
				ix.itemforge.RegisterTemplate(t)
			end
		end
	end

	return true, countEntries(legacy)
end

function ix.itemforge.GetCatalogStatus()
	return {
		loadOk = ix.itemforge._forgeKvLoadOk == true,
		parseFailed = ix.itemforge._forgeTemplatesParseFailed == true,
		templates = countEntries(ix.itemforge.templates),
		backup = countEntries(ix.itemforge.backup),
		qualities = countEntries(ix.itemforge.qualities),
		functions = countEntries(ix.itemforge.functions),
		templatesPersisted = tonumber(ix.itemforge._forgeTemplatesPersistedCount) or 0,
		backupPersisted = tonumber(ix.itemforge._forgeBackupPersistedCount) or 0
	}
end

function ix.itemforge.LoadForgeDataFromFilesOnly()
	ix.itemforge._LoadTemplatesFromDisk()
	ix.itemforge._LoadBackupFromDisk()
	ix.itemforge._LoadQualitiesFromDisk()
	ix.itemforge._LoadFunctionsFromDisk()
end

--- Called from PLUGIN:LoadData after shared libs define _Load*FromDisk helpers.
--- Never clears in-memory tables before a successful read: clearing + failed query + SaveData used to wipe ix_itemforge_kv.
--- onComplete runs after templates are registered (MySQL: async; SQLite: sync).
function ix.itemforge.ServerLoadForgeDataFromDatabase(registerAll, onComplete)
	onComplete = onComplete or function() end
	ix.itemforge._forgeKvLoadOk = false
	ix.itemforge._forgeDataLoadedFromDB = false

	local function finishAfterLoad()
		ix.itemforge.MigrateLegacyFilesToDatabaseIfNeeded()
		ix.itemforge._forgeDataLoadedFromDB = true
		if registerAll then registerAll() end
		-- Used by sv_plugin RunLoadData wrapper: skip re-reading KV on PostCleanupMap / second RunLoadData.
		ix.itemforge._forgeKvHydratedThisProcess = true

		-- Boot snapshot of a healthy catalog (recovery breadcrumb before any later bad write).
		if ix.itemforge._forgeKvLoadOk == true and next(ix.itemforge.templates or {}) ~= nil then
			ix.itemforge.SnapshotCatalogNow()
		end

		-- Lets RPG quality ladder (etc.) upsert after KV is in memory — Persist only if _forgeKvLoadOk.
		if ix.itemforge.InvalidateForgeCacheTree then
			ix.itemforge.InvalidateForgeCacheTree()
		end
		hook.Run("ItemForgeKVHydrated")
		onComplete()
	end

	local function handleLoadResult(ok)
		if ok then
			ix.itemforge._forgeKvLoadOk = true
			finishAfterLoad()
			return
		end

		-- Disk fallback hydrates memory for RegisterTemplate only — never unlock DB writes.
		-- anyForgeDataLoaded() used to set _forgeKvLoadOk true from partial JSON and allow
		-- Persist to REPLACE a good (temporarily unreadable) templates row with a smaller catalog.
		ErrorNoHalt("[ItemForge] MySQL/SQLite KV read failed — loading data/itemforge/*.json into memory only; DB writes stay disabled until a successful read.\n")
		ix.itemforge.LoadForgeDataFromFilesOnly()
		ix.itemforge._forgeKvLoadOk = false

		if not anyForgeDataLoaded() then
			ErrorNoHalt("[ItemForge] No forge data in memory (DB unreadable and no JSON).\n")
		end

		finishAfterLoad()
	end

	if isSQLite() then
		local ok = ix.itemforge.LoadForgeDataFromDatabaseSync()
		if ok then
			ix.itemforge._forgeKvLoadOk = true
			finishAfterLoad()
		else
			ErrorNoHalt("[ItemForge] SQLite KV read failed — loading data/itemforge/*.json into memory only; DB writes stay disabled until restart fixes the database.\n")
			ix.itemforge.LoadForgeDataFromFilesOnly()
			ix.itemforge._forgeKvLoadOk = false

			if not anyForgeDataLoaded() then
				ErrorNoHalt("[ItemForge] No forge data in memory (DB unreadable and no JSON).\n")
			end

			finishAfterLoad()
		end
		return
	end

	if not isMySQL() then
		ErrorNoHalt("[ItemForge] Database adapter '" .. tostring(adapter()) .. "' is not supported for forge KV (use sqlite or mysqloo).\n")
		ix.itemforge.LoadForgeDataFromFilesOnly()
		ix.itemforge._forgeKvLoadOk = false
		finishAfterLoad()
		return
	end

	local function beginLoad()
		loadForgeDataFromDatabaseMySQLAsync(handleLoadResult)
	end

	-- RunLoadData is normally invoked from DatabaseConnected; if we get here earlier, wait for the connection.
	if mysql.IsConnected and mysql:IsConnected() then
		beginLoad()
		return
	end

	local waited = 0
	local maxWait = 15
	timer.Create("ixItemForgeWaitMySQL", 0.1, maxWait * 10, function()
		waited = waited + 0.1
		serviceMySQL()

		if mysql.IsConnected and mysql:IsConnected() then
			timer.Remove("ixItemForgeWaitMySQL")
			beginLoad()
		elseif waited >= maxWait then
			timer.Remove("ixItemForgeWaitMySQL")
			ErrorNoHalt("[ItemForge] MySQL still not connected after wait — loading data/itemforge/*.json into memory only; DB writes stay disabled until MySQL is available.\n")
			ix.itemforge.LoadForgeDataFromFilesOnly()
			ix.itemforge._forgeKvLoadOk = false
			finishAfterLoad()
		end
	end)
end

function ix.itemforge.IsKVWriteBusy(key)
	key = tostring(key or "")
	if key == "" then return false end
	local st = kvWriteState[key]
	return istable(st) and (st.inflight == true or st.pending == true)
end

-- ---------------------------------------------------------------------------
-- Inter-server library resync (MySQL shared ix_itemforge_kv + ISL hub)
-- Origin node: persist → wait for KV write idle → notify peers.
-- Peer nodes: reload KV with replace, re-register, push to local clients.
-- ---------------------------------------------------------------------------

local peerNotifyPending
local peerResyncBusy = false
local peerResyncQueued

local function collectUidKeys(map)
	local out = {}
	for uid in pairs(map or {}) do
		out[tostring(uid)] = true
	end
	return out
end

local function registerLoadedForgeLibrary()
	if not ix.itemforge.RegisterTemplate then return end

	for _, t in pairs(ix.itemforge.templates or {}) do
		if istable(t) and t.uniqueID then
			ix.itemforge.RegisterTemplate(t)
		end
	end

	for _, t in pairs(ix.itemforge.backup or {}) do
		if istable(t) and t.uniqueID then
			ix.itemforge.RegisterTemplate(t)
		end
	end
end

local function pushPeerResyncToLocalClients(info, removedTemplateUIDs)
	info = istable(info) and info or {}
	local reason = tostring(info.reason or "")
	local uid = tostring(info.uniqueID or "")

	if reason == "qualities" then
		if ix.itemforge.SyncQualitiesToClients then
			ix.itemforge.SyncQualitiesToClients()
		end
		return
	end

	if reason == "functions" then
		if ix.itemforge.SyncFunctionsToClients then
			ix.itemforge.SyncFunctionsToClients()
		end
		if ix.itemforge.RebuildAllTemplates then
			ix.itemforge.RebuildAllTemplates()
		end
		return
	end

	for removedUid in pairs(removedTemplateUIDs or {}) do
		if ix.item.list and ix.item.list[removedUid] and ix.item.list[removedUid].isForgeItem == true then
			ix.item.list[removedUid] = nil
		end
		if ix.itemforge.SyncDeleteToClients then
			ix.itemforge.SyncDeleteToClients(removedUid)
		end
	end

	if reason == "delete" or reason == "backup" or next(removedTemplateUIDs or {}) then
		if ix.itemforge.SyncBackupListToClients then
			ix.itemforge.SyncBackupListToClients()
		end
	end

	if uid ~= "" and ix.itemforge.templates and ix.itemforge.templates[uid] then
		if reason == "restore" and ix.itemforge.SyncRestoreToClients then
			ix.itemforge.SyncRestoreToClients(uid)
		elseif ix.itemforge.SyncTemplateToClients then
			ix.itemforge.SyncTemplateToClients(ix.itemforge.templates[uid])
		end
		return
	end

	-- Broad change: push every active template (rare; still cheaper than a full cold join stream).
	if ix.itemforge.SyncTemplateToClients then
		for _, t in pairs(ix.itemforge.templates or {}) do
			if istable(t) and t.uniqueID then
				ix.itemforge.SyncTemplateToClients(t)
			end
		end
	end

	if ix.itemforge.SyncBackupListToClients then
		ix.itemforge.SyncBackupListToClients()
	end
end

local function flushPeerLibraryNotify()
	local pending = peerNotifyPending
	if not pending then return end

	for _, key in ipairs(pending.keys or {}) do
		if ix.itemforge.IsKVWriteBusy(key) then
			timer.Create("ixItemForgePeerNotifyFlush", 0.5, 1, flushPeerLibraryNotify)
			return
		end
	end

	peerNotifyPending = nil

	local isl = ix.plugin.Get("havensinterserverlink")
	if isl and isl.NotifyItemForgeResync then
		isl:NotifyItemForgeResync(pending)
	end
end

--- Queue an ISL notify after local forge KV writes settle (mysqloo shared DB only).
function ix.itemforge.SchedulePeerLibraryNotify(info)
	if ix.itemforge._forgeIgnorePeerNotify then return end
	if not ix.itemforge.CanUseInterServerLibrarySync or not ix.itemforge.CanUseInterServerLibrarySync() then
		return
	end
	if not ix.itemforge._forgeKvLoadOk then return end

	info = istable(info) and info or {}
	local pending = peerNotifyPending or {
		reason = tostring(info.reason or "save"),
		uniqueID = tostring(info.uniqueID or ""),
		keys = {},
		keySet = {},
	}

	if info.reason and info.reason ~= "" then
		pending.reason = tostring(info.reason)
	end
	if info.uniqueID and tostring(info.uniqueID) ~= "" then
		pending.uniqueID = tostring(info.uniqueID)
	end

	for _, key in ipairs(info.keys or {"templates"}) do
		key = tostring(key or "")
		if key ~= "" and not pending.keySet[key] then
			pending.keySet[key] = true
			pending.keys[#pending.keys + 1] = key
		end
	end

	peerNotifyPending = pending
	timer.Create("ixItemForgePeerNotifyFlush", 1, 1, flushPeerLibraryNotify)
end

--- Peer node: pull shared DB truth, rebuild in-memory library, push to local clients.
function ix.itemforge.ApplyRemoteLibraryResync(info)
	-- Absolute refuse on sqlite/sv.db or any non-mysqloo adapter.
	if not ix.itemforge.CanUseInterServerLibrarySync or not ix.itemforge.CanUseInterServerLibrarySync() then
		ErrorNoHalt("[ItemForge] Refusing inter-server library resync: adapter must be mysqloo (got '"
			.. tostring(adapter()) .. "').\n")
		return
	end
	if peerResyncBusy then
		peerResyncQueued = istable(info) and info or true
		return
	end

	peerResyncBusy = true
	info = istable(info) and info or {}

	-- Tiny delay so the origin node's MySQL REPLACE is visible before we SELECT.
	timer.Simple(0.35, function()
	-- Re-check after delay in case DB config flipped (should never happen mid-session).
	if not ix.itemforge.CanUseInterServerLibrarySync() then
		peerResyncBusy = false
		ErrorNoHalt("[ItemForge] Aborted delayed inter-server library resync: not on mysqloo.\n")
		return
	end

	local oldTemplates = collectUidKeys(ix.itemforge.templates)

	ix.itemforge.LoadForgeDataFromDatabaseAsync(function(ok)
		if not ok then
			ErrorNoHalt("[ItemForge] Peer library resync failed to read ix_itemforge_kv.\n")
			peerResyncBusy = false
			if peerResyncQueued then
				local queued = peerResyncQueued
				peerResyncQueued = nil
				ix.itemforge.ApplyRemoteLibraryResync(queued)
			end
			return
		end

		if ix.itemforge.InvalidateForgeCacheTree then
			ix.itemforge.InvalidateForgeCacheTree()
		end

		local removed = {}
		for uid in pairs(oldTemplates) do
			if not (ix.itemforge.templates and ix.itemforge.templates[uid]) then
				removed[uid] = true
			end
		end

		ix.itemforge._forgeIgnorePeerNotify = true
		registerLoadedForgeLibrary()
		pushPeerResyncToLocalClients(info, removed)

		if info.reason == "delete" then
			hook.Run("OnItemForgeTemplateDeleted", tostring(info.uniqueID or ""), nil)
		elseif info.reason == "restore" then
			hook.Run("OnItemForgeTemplateRestored", tostring(info.uniqueID or ""), nil)
		elseif info.reason == "save" then
			local row = ix.itemforge.templates and ix.itemforge.templates[tostring(info.uniqueID or "")]
			hook.Run("OnItemForgeTemplateSaved", row or {uniqueID = info.uniqueID}, nil)
		end
		ix.itemforge._forgeIgnorePeerNotify = false

		MsgN(string.format("[ItemForge] Peer library resync applied from %s (%s).",
			tostring(info.fromTag or "?"), tostring(info.reason or "save")))

		peerResyncBusy = false
		if peerResyncQueued then
			local queued = peerResyncQueued
			peerResyncQueued = nil
			ix.itemforge.ApplyRemoteLibraryResync(queued)
		end
	end, true)
	end)
end

-- Only runs when Helix wipes the schema (e.g. ix_wipedb). Intentionally destroys forge KV with the rest of the DB.
hook.Add("OnWipeTables", "ixItemForgeKV", function()
	ix.itemforge._forgeKvHydratedThisProcess = false
	if isSQLite() then
		sql.Query("DROP TABLE IF EXISTS `" .. TABLE_NAME .. "`")
	elseif isMySQL() then
		mysql:RawQuery("DROP TABLE IF EXISTS `" .. TABLE_NAME .. "`")
	end
end)
