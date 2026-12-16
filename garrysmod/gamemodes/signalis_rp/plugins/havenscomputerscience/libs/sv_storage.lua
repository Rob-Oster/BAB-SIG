--[[
	Database persistence for machines, filesystems, and (later) volumes / networks.

	Tables (created on DatabaseConnected):
	  ix_cs_machines  — durable machine records (installed programs, hostname, net stubs)
	  ix_cs_volumes   — portable storage (diskettes) keyed for cross-server transfer
	  ix_cs_fs_nodes  — filesystem nodes belonging to a machine or volume

	Heavy blobs stay here. Never stream whole trees to clients.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.storage = ix.cs.storage or {}

local function adapter()
	return ix.db and ix.db.config and ix.db.config.adapter or "sqlite"
end

local function isSQLite()
	return adapter() == "sqlite"
end

-- Always create via Helix's `mysql` wrapper (sqlite + mysqloo). Raw sql.Query
-- and mysql:Select must hit the same store — splitting adapters caused missing tables.
function ix.cs.storage.EnsureTables(done)
	local finish = done or function() end

	if (!mysql) then
		finish(false)
		return
	end

	local q = mysql:Create("ix_cs_machines")
		q:Create("machine_id", "VARCHAR(48) NOT NULL")
		q:Create("hostname", "VARCHAR(64) NOT NULL")
		q:Create("installed", "TEXT NOT NULL")
		q:Create("windows", "TEXT NOT NULL")
		q:Create("wallpaper", "VARCHAR(64) NOT NULL")
		q:Create("net_json", "TEXT NOT NULL")
		q:Create("meta_json", "TEXT NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("machine_id")
	q:Execute()

	q = mysql:Create("ix_cs_volumes")
		q:Create("volume_id", "VARCHAR(48) NOT NULL")
		q:Create("label", "VARCHAR(64) NOT NULL")
		q:Create("kind", "VARCHAR(32) NOT NULL")
		q:Create("meta_json", "TEXT NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("volume_id")
	q:Execute()

	q = mysql:Create("ix_cs_fs_nodes")
		q:Create("node_id", "VARCHAR(48) NOT NULL")
		q:Create("owner_kind", "VARCHAR(16) NOT NULL")
		q:Create("owner_id", "VARCHAR(48) NOT NULL")
		q:Create("path", "VARCHAR(512) NOT NULL")
		q:Create("kind", "VARCHAR(16) NOT NULL")
		q:Create("data_json", "MEDIUMTEXT")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("node_id")
	q:Execute()

	q = mysql:Create("ix_cs_mail_accounts")
		q:Create("account_id", "VARCHAR(48) NOT NULL")
		q:Create("domain", "VARCHAR(64) NOT NULL")
		q:Create("username", "VARCHAR(64) NOT NULL")
		q:Create("salt", "VARCHAR(32) NOT NULL")
		q:Create("hash", "VARCHAR(128) NOT NULL")
		q:Create("display_name", "VARCHAR(128) NOT NULL")
		q:Create("nickname", "VARCHAR(64) NOT NULL")
		q:Create("designation", "VARCHAR(64) NOT NULL")
		q:Create("pkz", "VARCHAR(64) NOT NULL")
		q:Create("department", "VARCHAR(96) NOT NULL")
		q:Create("char_id", "INT(11) UNSIGNED NOT NULL")
		q:Create("host_machine", "VARCHAR(48) NOT NULL")
		q:Create("meta_json", "TEXT NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("account_id")
	q:Execute()

	q = mysql:Create("ix_cs_mail_messages")
		q:Create("msg_id", "VARCHAR(48) NOT NULL")
		q:Create("account_id", "VARCHAR(48) NOT NULL")
		q:Create("folder", "VARCHAR(32) NOT NULL")
		q:Create("from_addr", "VARCHAR(160) NOT NULL")
		q:Create("to_addr", "VARCHAR(160) NOT NULL")
		q:Create("subject", "VARCHAR(160) NOT NULL")
		q:Create("body", "MEDIUMTEXT")
		q:Create("attachment_json", "MEDIUMTEXT")
		q:Create("is_read", "TINYINT(1) NOT NULL")
		q:Create("created_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("msg_id")
	q:Execute()

	q = mysql:Create("ix_cs_npd_profiles")
		q:Create("profile_id", "VARCHAR(48) NOT NULL")
		q:Create("char_id", "INT(11) UNSIGNED NOT NULL")
		q:Create("name", "VARCHAR(128) NOT NULL")
		q:Create("nickname", "VARCHAR(64) NOT NULL")
		q:Create("pkz", "VARCHAR(64) NOT NULL")
		q:Create("designation", "VARCHAR(64) NOT NULL")
		q:Create("department", "VARCHAR(96) NOT NULL")
		q:Create("pay_period", "INT(11) NOT NULL")
		q:Create("view_level", "INT(11) NOT NULL")
		q:Create("edit_level", "INT(11) NOT NULL")
		q:Create("charge_count", "INT(11) NOT NULL")
		q:Create("strike_sum", "INT(11) NOT NULL")
		q:Create("settings_json", "TEXT NOT NULL")
		q:Create("basic_json", "TEXT NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("profile_id")
	q:Execute()

	q = mysql:Create("ix_cs_npd_criminal")
		q:Create("entry_id", "VARCHAR(48) NOT NULL")
		q:Create("profile_id", "VARCHAR(48) NOT NULL")
		q:Create("tier", "INT(11) NOT NULL")
		q:Create("family", "VARCHAR(64) NOT NULL")
		q:Create("tags", "TEXT NOT NULL")
		q:Create("folder", "VARCHAR(160) NOT NULL")
		q:Create("title", "VARCHAR(160) NOT NULL")
		q:Create("notes", "TEXT NOT NULL")
		q:Create("clearance_level", "INT(11) NOT NULL")
		q:Create("created_at", "INT(11) UNSIGNED NOT NULL")
		q:Create("created_by", "VARCHAR(64) NOT NULL")
		q:PrimaryKey("entry_id")
	q:Execute()

	q = mysql:Create("ix_cs_npd_service")
		q:Create("entry_id", "VARCHAR(48) NOT NULL")
		q:Create("profile_id", "VARCHAR(48) NOT NULL")
		q:Create("title", "VARCHAR(160) NOT NULL")
		q:Create("body", "TEXT NOT NULL")
		q:Create("clearance_level", "INT(11) NOT NULL")
		q:Create("created_at", "INT(11) UNSIGNED NOT NULL")
		q:Create("created_by", "VARCHAR(64) NOT NULL")
		q:PrimaryKey("entry_id")
	q:Execute()

	q = mysql:Create("ix_cs_ua")
		q:Create("uaid", "VARCHAR(10) NOT NULL")
		q:Create("char_id", "INT(11) UNSIGNED NOT NULL")
		q:Create("salt", "VARCHAR(32) NOT NULL")
		q:Create("hash", "VARCHAR(128) NOT NULL")
		q:Create("password_set", "TINYINT(1) NOT NULL")
		q:Create("chess_name", "VARCHAR(32) NOT NULL")
		q:Create("elo", "INT(11) NOT NULL")
		q:Create("elo_games", "INT(11) NOT NULL")
		q:Create("token_epoch", "INT(11) UNSIGNED NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("uaid")
	q:Execute()

	q = mysql:Create("ix_cs_npd_log")
		q:Create("log_id", "VARCHAR(48) NOT NULL")
		q:Create("profile_id", "VARCHAR(48) NOT NULL")
		q:Create("actor", "VARCHAR(128) NOT NULL")
		q:Create("actor_char_id", "INT(11) UNSIGNED NOT NULL")
		q:Create("actor_redacted", "TINYINT(1) NOT NULL")
		q:Create("admin_locked", "TINYINT(1) NOT NULL")
		q:Create("action", "VARCHAR(64) NOT NULL")
		q:Create("detail", "TEXT NOT NULL")
		q:Create("heimat_json", "TEXT NOT NULL")
		q:Create("created_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("log_id")
	q:Execute()

	-- Best-effort migrate columns for tables that predate the current schema.
	-- Only ALTER columns that are actually missing: MySQL rejects duplicate
	-- columns, and TEXT columns cannot carry DEFAULT values. Runs once per
	-- session — EnsureTables fires on every WithTables call.
	if (!ix.cs.storage._npdColsChecked) then
		ix.cs.storage._npdColsChecked = true

		local migrations = {
			["ix_cs_npd_log"] = {
				admin_locked = "TINYINT(1) NOT NULL DEFAULT 0",
				heimat_json = "TEXT NOT NULL",
			},
			["ix_cs_npd_criminal"] = {
				clearance_level = "INT(11) NOT NULL DEFAULT 0",
				tags = "TEXT NOT NULL",
				folder = "VARCHAR(160) NOT NULL DEFAULT ''",
			},
			["ix_cs_npd_service"] = {
				clearance_level = "INT(11) NOT NULL DEFAULT 0",
			},
		}

		-- SHOW COLUMNS is MySQL-only; SQLite uses the ALTER ADD COLUMN block below.
		if (!isSQLite() and mysql.RawQuery) then
			local pending = 0
			local finished = false

			local function maybeFinish()
				pending = pending - 1

				if (pending <= 0 and !finished) then
					finished = true
					finish(true)
				end
			end

			-- Failsafe: never let a failed SHOW COLUMNS wedge WithTables forever.
			timer.Simple(15, function()
				if (!finished) then
					finished = true
					finish(true)
				end
			end)

			for tbl, wanted in pairs(migrations) do
				pending = pending + 1

				mysql:RawQuery("SHOW COLUMNS FROM `" .. tbl .. "`", function(result)
					local have = {}

					if (istable(result)) then
						for _, row in pairs(result) do
							local name = row.Field or row.field

							if (isstring(name)) then
								have[name] = true
							end
						end
					end

					for col, def in pairs(wanted) do
						if (!have[col]) then
							local alter = mysql:Alter(tbl)

							if (alter and alter.Add) then
								alter:Add(col, def)
								pcall(function() alter:Execute() end)
							end
						end
					end

					maybeFinish()
				end)
			end
		else
			finish(true)
		end
	else
		finish(true)
	end

	-- SQLite installs that predate newer NPD columns (duplicate ADD is harmless via pcall).
	if (isSQLite() and !ix.cs.storage._npdSqliteColsMigrated) then
		ix.cs.storage._npdSqliteColsMigrated = true

		pcall(function()
			sql.Query("ALTER TABLE `ix_cs_npd_criminal` ADD COLUMN `tags` TEXT NOT NULL DEFAULT '[]'")
		end)
		pcall(function()
			sql.Query("ALTER TABLE `ix_cs_npd_criminal` ADD COLUMN `folder` VARCHAR(160) NOT NULL DEFAULT ''")
		end)
		pcall(function()
			sql.Query("ALTER TABLE `ix_cs_npd_criminal` ADD COLUMN `clearance_level` INTEGER NOT NULL DEFAULT 0")
		end)
		pcall(function()
			sql.Query("ALTER TABLE `ix_cs_npd_log` ADD COLUMN `heimat_json` TEXT NOT NULL DEFAULT ''")
		end)
		pcall(function()
			sql.Query("ALTER TABLE `ix_cs_npd_log` ADD COLUMN `admin_locked` INTEGER NOT NULL DEFAULT 0")
		end)
		pcall(function()
			sql.Query("ALTER TABLE `ix_cs_npd_service` ADD COLUMN `clearance_level` INTEGER NOT NULL DEFAULT 0")
		end)
	end

	ix.cs.storage._tablesReady = true
	finish(true)
end

--- Idempotent gate: CREATE IF NOT EXISTS, then run callback.
--- Always runs EnsureTables — cheap, and survives missed DatabaseConnected hooks.
function ix.cs.storage.WithTables(callback)
	ix.cs.storage.EnsureTables(function(ok)
		if (callback) then callback(ok != false) end
	end)
end

local function encodeList(tbl)
	return util.TableToJSON(tbl or {}) or "[]"
end

local function decodeList(str)
	if (!isstring(str) or str == "") then
		return {}
	end

	return util.JSONToTable(str) or {}
end

local function PackMachineRow(row, machineId)
	if (!row) then
		return nil
	end

	local metaBlob = decodeList(row.meta_json)
	-- Legacy rows stored arbitrary meta only; new rows nest durable fields.
	local hasNested = istable(metaBlob.setup) or istable(metaBlob.accounts)
		or istable(metaBlob.drives) or istable(metaBlob.storage)
		or istable(metaBlob.rememberedLogins) or istable(metaBlob.services)
		or istable(metaBlob.desktopIcons) or istable(metaBlob.prismServices)
		or istable(metaBlob.windowLayouts) or istable(metaBlob.audio)

	local setup = hasNested and metaBlob.setup or nil

	-- Treat nested setup with configured=true even if other nests were missing.
	if (!setup and istable(metaBlob.setup)) then
		setup = metaBlob.setup
	end

	return {
		machineId = row.machine_id or machineId,
		hostname = row.hostname or "DESKTOP",
		installed = decodeList(row.installed),
		windows = decodeList(row.windows),
		wallpaper = (ix.cs.NormalizeWallpaperId and ix.cs.NormalizeWallpaperId(row.wallpaper)) or row.wallpaper or "default",
		net = decodeList(row.net_json),
		accounts = hasNested and (metaBlob.accounts or {}) or (istable(metaBlob.accounts) and metaBlob.accounts or {}),
		setup = setup,
		storage = hasNested and metaBlob.storage or metaBlob.storage,
		desktopIcons = hasNested and metaBlob.desktopIcons or metaBlob.desktopIcons,
		drives = hasNested and metaBlob.drives or metaBlob.drives,
		services = hasNested and (metaBlob.services or {}) or (metaBlob.services or {}),
		mailRules = hasNested and (metaBlob.mailRules or {}) or (metaBlob.mailRules or {}),
		prismServices = hasNested and (metaBlob.prismServices or {}) or (metaBlob.prismServices or {}),
		windowLayouts = istable(metaBlob.windowLayouts) and metaBlob.windowLayouts or {},
		audio = istable(metaBlob.audio) and metaBlob.audio or nil,
		rememberedLogins = istable(metaBlob.rememberedLogins) and metaBlob.rememberedLogins or {},
		isHandheld = metaBlob.isHandheld == true,
		noFloppy = metaBlob.noFloppy == true or metaBlob.isHandheld == true,
		itemID = metaBlob.itemID,
		agent = (istable(metaBlob.agent) or istable(metaBlob.virus)) and {
			keylogOn = (metaBlob.agent or metaBlob.virus).keylogOn == true,
			residentId = (metaBlob.agent or metaBlob.virus).residentId,
			buffer = "",
			actions = {}
		} or nil,
		meta = hasNested and (metaBlob.extra or {}) or (metaBlob.extra or {})
	}
end

local function IsFactoryBlank(state)
	if (!istable(state)) then
		return true
	end

	if (istable(state.setup) and state.setup.configured == true) then
		return false
	end

	if (istable(state.accounts) and next(state.accounts) != nil) then
		return false
	end

	if (istable(state.installed) and next(state.installed) != nil) then
		return false
	end

	return true
end

--- Persist machine state. Always Helix `mysql` (sqlite + mysqloo) after EnsureTables.
--- Refuses to overwrite a configured DB row with a factory-blank in-memory state.
function ix.cs.storage.SaveMachine(state, callback)
	if (!istable(state) or !isstring(state.machineId) or state.machineId == "") then
		if (callback) then callback(false) end
		return
	end

	ix.cs.storage.WithTables(function(ok)
		if (!ok or !mysql) then
			ErrorNoHalt("[Haven CS] SaveMachine aborted — tables unavailable for " .. tostring(state.machineId) .. "\n")
			if (callback) then callback(false) end
			return
		end

		local now = os.time()
		local hostname = state.hostname or "DESKTOP"
		local installed = encodeList(state.installed)
		local windows = encodeList(state.windows)
		local wallpaper = (ix.cs.NormalizeWallpaperId and ix.cs.NormalizeWallpaperId(state.wallpaper)) or state.wallpaper or "default"
		local netJson = encodeList(state.net)
		local metaJson = encodeList({
			accounts = state.accounts or {},
			setup = state.setup or {},
			storage = state.storage or {},
			desktopIcons = state.desktopIcons or {},
			drives = state.drives or {count = 1, slots = {}},
			services = state.services or {},
			mailRules = state.mailRules or {},
			prismServices = state.prismServices or {},
			windowLayouts = state.windowLayouts or {},
			audio = state.audio or {volume = 0.7, muted = false},
			rememberedLogins = state.rememberedLogins or {},
			isHandheld = state.isHandheld == true,
			noFloppy = state.noFloppy == true or state.isHandheld == true,
			itemID = state.itemID,
			agent = istable(state.agent) and {
				keylogOn = state.agent.keylogOn == true,
				residentId = state.agent.residentId
			} or (istable(state.virus) and {
				keylogOn = state.virus.keylogOn == true,
				residentId = state.virus.residentId
			}) or nil,
			extra = state.meta or {}
		})

		local function doInsert(done)
			local q = mysql:Insert("ix_cs_machines")
				q:Insert("machine_id", state.machineId)
				q:Insert("hostname", hostname)
				q:Insert("installed", installed)
				q:Insert("windows", windows)
				q:Insert("wallpaper", wallpaper)
				q:Insert("net_json", netJson)
				q:Insert("meta_json", metaJson)
				q:Insert("updated_at", now)
				q:Callback(function()
					if (done) then done(true) end
				end)
			q:Execute()
		end

		local function doUpdate(done)
			local upd = mysql:Update("ix_cs_machines")
				upd:Update("hostname", hostname)
				upd:Update("installed", installed)
				upd:Update("windows", windows)
				upd:Update("wallpaper", wallpaper)
				upd:Update("net_json", netJson)
				upd:Update("meta_json", metaJson)
				upd:Update("updated_at", now)
				upd:Where("machine_id", state.machineId)
				upd:Callback(function()
					if (done) then done(true) end
				end)
			upd:Execute()
		end

		local check = mysql:Select("ix_cs_machines")
			check:Where("machine_id", state.machineId)
			check:Limit(1)
			check:Callback(function(result)
				local existing = istable(result) and result[1] or nil

				if (existing) then
					-- Never clobber a configured machine with a factory-blank shadow.
					if (IsFactoryBlank(state)) then
						local packed = PackMachineRow(existing, state.machineId)

						if (packed and !IsFactoryBlank(packed)) then
							ErrorNoHalt("[Haven CS] Refusing to overwrite configured machine " .. state.machineId .. " with blank state.\n")
							if (callback) then callback(false) end
							return
						end
					end

					doUpdate(callback)
				else
					doInsert(callback)
				end
			end)
		check:Execute()
	end)
end

function ix.cs.storage.LoadMachine(machineId, callback)
	if (!isstring(machineId) or machineId == "") then
		if (callback) then callback(nil) end
		return
	end

	ix.cs.storage.WithTables(function(ok)
		if (!ok or !mysql) then
			ErrorNoHalt("[Haven CS] LoadMachine aborted — tables unavailable for " .. tostring(machineId) .. "\n")
			if (callback) then callback(nil) end
			return
		end

		local q = mysql:Select("ix_cs_machines")
			q:Where("machine_id", machineId)
			q:Limit(1)
			q:Callback(function(result)
				if (callback) then
					callback(istable(result) and PackMachineRow(result[1], machineId) or nil)
				end
			end)
		q:Execute()
	end)
end

hook.Add("DatabaseConnected", "ixCSEnsureTables", function()
	ix.cs.storage._tablesReady = false
	ix.cs.storage.EnsureTables()
end)

hook.Add("OnLoadDatabaseTables", "ixCSEnsureTables", function()
	ix.cs.storage._tablesReady = false
	ix.cs.storage.EnsureTables()
end)

-- DatabaseConnected often fires before this plugin's hooks exist (or after lua_refresh).
hook.Add("InitializedPlugins", "ixCSEnsureTables", function()
	timer.Simple(1, function()
		if (ix.cs.storage and ix.cs.storage.EnsureTables) then
			ix.cs.storage.EnsureTables()
		end
	end)
end)

if (mysql and mysql.IsConnected and mysql:IsConnected()) then
	timer.Simple(0, function()
		if (ix.cs.storage and ix.cs.storage.EnsureTables) then
			ix.cs.storage.EnsureTables()
		end
	end)
end
