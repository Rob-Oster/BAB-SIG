--[[
	Server-side filesystem nodes for machines and portable volumes.
	Clients never receive the full tree — only requested paths in an open app.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.fs = ix.cs.fs or {}

local function adapter()
	return ix.db and ix.db.config and ix.db.config.adapter or "sqlite"
end

local function isSQLite()
	return adapter() == "sqlite"
end

local function encode(tbl)
	return util.TableToJSON(tbl or {}) or "{}"
end

local function decode(str)
	if (!isstring(str) or str == "") then
		return {}
	end

	return util.JSONToTable(str) or {}
end

--- Normalize paths to forward-slash, rooted form: /Documents/file.txt
function ix.cs.fs.NormalizePath(path)
	path = tostring(path or "/")
	path = string.gsub(path, "\\", "/")
	path = string.gsub(path, "/+", "/")

	if (!string.StartWith(path, "/")) then
		path = "/" .. path
	end

	if (#path > 1 and string.EndsWith(path, "/")) then
		path = string.sub(path, 1, -2)
	end

	return path
end

function ix.cs.fs.WriteNode(ownerKind, ownerId, path, kind, data, callback)
	ownerKind = ownerKind or "machine"
	path = ix.cs.fs.NormalizePath(path)
	kind = kind or "file"
	local nodeId = util.SHA256(ownerKind .. ":" .. ownerId .. ":" .. path):sub(1, 32)
	local now = os.time()
	local payload = encode(data)

	if (isSQLite()) then
		sql.Query(string.format([[
			INSERT OR REPLACE INTO `ix_cs_fs_nodes`
			(`node_id`,`owner_kind`,`owner_id`,`path`,`kind`,`data_json`,`updated_at`)
			VALUES (%s,%s,%s,%s,%s,%s,%d)
		]],
			sql.SQLStr(nodeId),
			sql.SQLStr(ownerKind),
			sql.SQLStr(ownerId),
			sql.SQLStr(path),
			sql.SQLStr(kind),
			sql.SQLStr(payload),
			now
		))

		if (callback) then callback(true, nodeId) end
		return
	end

	-- Async Delete+Insert races when EnsureRoot / WriteNode run twice for the same path.
	-- Upsert matches SQLite INSERT OR REPLACE.
	mysql:RawQuery(string.format([[
		INSERT INTO `ix_cs_fs_nodes`
		(`node_id`,`owner_kind`,`owner_id`,`path`,`kind`,`data_json`,`updated_at`)
		VALUES ('%s','%s','%s','%s','%s','%s',%d)
		ON DUPLICATE KEY UPDATE
			`owner_kind`=VALUES(`owner_kind`),
			`owner_id`=VALUES(`owner_id`),
			`path`=VALUES(`path`),
			`kind`=VALUES(`kind`),
			`data_json`=VALUES(`data_json`),
			`updated_at`=VALUES(`updated_at`)
	]],
		mysql:Escape(nodeId),
		mysql:Escape(ownerKind),
		mysql:Escape(ownerId),
		mysql:Escape(path),
		mysql:Escape(kind),
		mysql:Escape(payload),
		now
	), function()
		if (callback) then callback(true, nodeId) end
	end)
end

function ix.cs.fs.ReadNode(ownerKind, ownerId, path, callback)
	ownerKind = ownerKind or "machine"
	path = ix.cs.fs.NormalizePath(path)

	local function pack(row)
		if (!row) then
			return nil
		end

		return {
			nodeId = row.node_id,
			ownerKind = row.owner_kind,
			ownerId = row.owner_id,
			path = row.path,
			kind = row.kind,
			data = decode(row.data_json)
		}
	end

	if (isSQLite()) then
		local rows = sql.Query(string.format(
			"SELECT * FROM `ix_cs_fs_nodes` WHERE `owner_kind` = %s AND `owner_id` = %s AND `path` = %s LIMIT 1",
			sql.SQLStr(ownerKind), sql.SQLStr(ownerId), sql.SQLStr(path)
		))

		if (callback) then
			callback(istable(rows) and pack(rows[1]) or nil)
		end

		return
	end

	local q = mysql:Select("ix_cs_fs_nodes")
		q:Where("owner_kind", ownerKind)
		q:Where("owner_id", ownerId)
		q:Where("path", path)
		q:Limit(1)
		q:Callback(function(result)
			if (callback) then
				callback(istable(result) and pack(result[1]) or nil)
			end
		end)
	q:Execute()
end

function ix.cs.fs.ListChildren(ownerKind, ownerId, parentPath, callback)
	ownerKind = ownerKind or "machine"
	parentPath = ix.cs.fs.NormalizePath(parentPath)
	local prefix = parentPath == "/" and "/" or (parentPath .. "/")

	local function finish(rows)
		local out = {}

		if (!istable(rows)) then
			if (callback) then callback(out) end
			return
		end

		for _, row in ipairs(rows) do
			local p = row.path or ""

			if (p == parentPath) then
				continue
			end

			if (!string.StartWith(p, prefix)) then
				continue
			end

			local rest = string.sub(p, #prefix + 1)
			if (string.find(rest, "/", 1, true)) then
				continue -- deeper than one level
			end

			local data = decode(row.data_json)

			out[#out + 1] = {
				path = p,
				kind = row.kind,
				name = (isstring(data.label) and data.label != "" and data.label) or rest,
				programId = data.programId,
				executable = data.executable == true,
				size = tonumber(data.size)
			}
		end

		if (callback) then callback(out) end
	end

	if (isSQLite()) then
		local rows = sql.Query(string.format(
			"SELECT `path`,`kind`,`data_json` FROM `ix_cs_fs_nodes` WHERE `owner_kind` = %s AND `owner_id` = %s AND `path` LIKE %s",
			sql.SQLStr(ownerKind), sql.SQLStr(ownerId), sql.SQLStr(prefix .. "%")
		))
		finish(rows)
		return
	end

	local q = mysql:Select("ix_cs_fs_nodes")
		q:Where("owner_kind", ownerKind)
		q:Where("owner_id", ownerId)
		q:WhereLike("path", prefix .. "%")
		q:Callback(function(result)
			finish(result)
		end)
	q:Execute()
end

function ix.cs.fs.JoinPath(cwd, rel)
	cwd = ix.cs.fs.NormalizePath(cwd or "/")
	rel = tostring(rel or "")

	if (rel == "" or rel == ".") then
		return cwd
	end

	if (string.StartWith(rel, "/") or string.StartWith(rel, "\\")) then
		return ix.cs.fs.NormalizePath(rel)
	end

	if (rel == "..") then
		if (cwd == "/") then
			return "/"
		end

		local trimmed = string.gsub(cwd, "/+$", "")
		local slash = string.find(string.reverse(trimmed), "/", 1, true)

		if (!slash) then
			return "/"
		end

		local parent = string.sub(trimmed, 1, #trimmed - slash)

		return parent == "" and "/" or parent
	end

	return ix.cs.fs.NormalizePath((cwd == "/" and "/" or (cwd .. "/")) .. rel)
end

function ix.cs.fs.IsProtectedPath(path)
	path = ix.cs.fs.NormalizePath(path)

	if (path == "/" or path == "/System" or path == "/Programs") then
		return true
	end

	if (string.StartWith(path, "/System/")) then
		return true
	end

	return false
end

--- Ensure a directory exists (creates intermediate folders).
function ix.cs.fs.EnsureDir(ownerKind, ownerId, path, callback)
	ownerKind = ownerKind or "machine"
	path = ix.cs.fs.NormalizePath(path)

	if (path == "/") then
		if (callback) then callback(true) end
		return
	end

	local parts = {}

	for part in string.gmatch(path, "[^/]+") do
		parts[#parts + 1] = part
	end

	local function writeAt(index, built)
		if (index > #parts) then
			if (callback) then callback(true) end
			return
		end

		built = built .. "/" .. parts[index]
		ix.cs.fs.WriteNode(ownerKind, ownerId, built, "dir", {label = parts[index]}, function()
			writeAt(index + 1, built)
		end)
	end

	writeAt(1, "")
end

function ix.cs.fs.Mkdir(ownerKind, ownerId, path, callback)
	path = ix.cs.fs.NormalizePath(path)

	if (path == "/") then
		if (callback) then callback(false, "Cannot create root.") end
		return
	end

	ix.cs.fs.ReadNode(ownerKind, ownerId, path, function(existing)
		if (existing) then
			if (callback) then callback(false, "Already exists.") end
			return
		end

		ix.cs.fs.EnsureDir(ownerKind, ownerId, path, function()
			if (callback) then callback(true) end
		end)
	end)
end

function ix.cs.fs.DeletePath(ownerKind, ownerId, path, callback)
	path = ix.cs.fs.NormalizePath(path)

	if (ix.cs.fs.IsProtectedPath(path)) then
		if (callback) then callback(false, "Access denied.") end
		return
	end

	ix.cs.fs.ReadNode(ownerKind, ownerId, path, function(node)
		if (!node) then
			if (callback) then callback(false, "Path not found.") end
			return
		end

		ix.cs.fs.DeleteByPrefix(ownerKind, ownerId, path, function()
			if (callback) then callback(true) end
		end)
	end)
end

function ix.cs.fs.ReadText(ownerKind, ownerId, path, callback, opts)
	path = ix.cs.fs.NormalizePath(path)
	opts = opts or {}

	ix.cs.fs.ReadNode(ownerKind, ownerId, path, function(node)
		if (!node) then
			if (callback) then callback(false, "File not found.") end
			return
		end

		if (node.kind != "file") then
			if (callback) then callback(false, "Is a directory.") end
			return
		end

		local data = node.data or {}
		local text = data.content or data.text

		if (!isstring(text) or text == "") then
			if (data.executable) then
				text = string.format("[binary executable: %s]", tostring(data.programId or path))
			else
				text = "(empty)"
			end
		end

		-- Cap payload for networking unless caller needs the full file (IDE load).
		if (!opts.noTruncate and #text > 8000) then
			text = string.sub(text, 1, 8000) .. "\n...[truncated]"
		end

		if (callback) then callback(true, text, node) end
	end)
end

--- Sum stored file bytes for capacity accounting (packages are tracked separately on items).
function ix.cs.fs.SumFileBytes(ownerKind, ownerId, callback)
	ownerKind = ownerKind or "machine"

	local function finish(rows)
		local used = 0

		if (istable(rows)) then
			for _, row in ipairs(rows) do
				if (row.kind == "file") then
					local data = decode(row.data_json)
					local size = tonumber(data.size)

					if (!size or size <= 0) then
						local text = data.content or data.text
						size = isstring(text) and #text or 0
					end

					used = used + size
				end
			end
		end

		if (callback) then callback(used) end
	end

	if (isSQLite()) then
		local rows = sql.Query(string.format(
			"SELECT `kind`,`data_json` FROM `ix_cs_fs_nodes` WHERE `owner_kind` = %s AND `owner_id` = %s",
			sql.SQLStr(ownerKind), sql.SQLStr(ownerId)
		))
		finish(rows)
		return
	end

	local q = mysql:Select("ix_cs_fs_nodes")
		q:Where("owner_kind", ownerKind)
		q:Where("owner_id", ownerId)
		q:Callback(function(result)
			finish(result)
		end)
	q:Execute()
end

function ix.cs.fs.WriteText(ownerKind, ownerId, path, text, callback)
	path = ix.cs.fs.NormalizePath(path)
	text = tostring(text or "")

	if (#text > 16000) then
		if (callback) then callback(false, "File too large.") end
		return
	end

	local parent = ix.cs.fs.JoinPath(path, "..")

	if (parent == path) then
		parent = "/"
	end

	-- path /foo/bar.txt -> parent /foo via stripping last segment
	do
		local trimmed = path
		local slash = string.find(string.reverse(trimmed), "/", 1, true)

		if (slash and #trimmed > 1) then
			parent = string.sub(trimmed, 1, #trimmed - slash)
			if (parent == "") then parent = "/" end
		else
			parent = "/"
		end
	end

	local name = string.match(path, "([^/]+)$") or "file"

	ix.cs.fs.EnsureDir(ownerKind, ownerId, parent, function()
		ix.cs.fs.WriteNode(ownerKind, ownerId, path, "file", {
			label = name,
			content = text,
			size = #text
		}, function()
			if (callback) then callback(true) end
		end)
	end)
end

--- Safe single path segment from a program display name / id.
function ix.cs.fs.SanitizeName(name, fallback)
	name = tostring(name or "")
	name = string.gsub(name, "[^%w%-%._ ]", "")
	name = string.gsub(name, "%s+", " ")
	name = string.Trim(name)

	if (name == "") then
		name = tostring(fallback or "Program")
	end

	return name
end

function ix.cs.fs.ProgramFolderPath(programId)
	local prog = ix.cs.GetProgram(programId)

	if (!prog) then
		return "/Programs/" .. ix.cs.fs.SanitizeName(programId, programId)
	end

	return "/Programs/" .. ix.cs.fs.SanitizeName(prog.name, prog.id)
end

function ix.cs.fs.DeleteByPrefix(ownerKind, ownerId, prefix, callback)
	ownerKind = ownerKind or "machine"
	prefix = ix.cs.fs.NormalizePath(prefix)

	local function done()
		if (callback) then callback(true) end
	end

	if (isSQLite()) then
		sql.Query(string.format(
			"DELETE FROM `ix_cs_fs_nodes` WHERE `owner_kind` = %s AND `owner_id` = %s AND (`path` = %s OR `path` LIKE %s)",
			sql.SQLStr(ownerKind),
			sql.SQLStr(ownerId),
			sql.SQLStr(prefix),
			sql.SQLStr(prefix .. "/%")
		))
		done()
		return
	end

	-- MySQL: delete exact + children. Two deletes keep the query simple.
	local delExact = mysql:Delete("ix_cs_fs_nodes")
		delExact:Where("owner_kind", ownerKind)
		delExact:Where("owner_id", ownerId)
		delExact:Where("path", prefix)
	delExact:Execute()

	local delKids = mysql:Delete("ix_cs_fs_nodes")
		delKids:Where("owner_kind", ownerKind)
		delKids:Where("owner_id", ownerId)
		delKids:WhereLike("path", prefix .. "/%")
		delKids:Callback(function()
			done()
		end)
	delKids:Execute()
end

--- Place installed program files under /Programs/<Name>/ so Explorer can see them.
function ix.cs.fs.InstallProgramFiles(machineId, programId, callback)
	local prog = ix.cs.GetProgram(programId)

	if (!machineId or !prog or prog.system) then
		if (callback) then callback(false) end
		return
	end

	local folder = ix.cs.fs.ProgramFolderPath(programId)
	local exeName = ix.cs.fs.SanitizeName(prog.id, "app") .. ".exe"
	local exePath = folder .. "/" .. exeName
	local size = ix.cs.GetProgramInstallSize(programId)

	ix.cs.fs.WriteNode("machine", machineId, "/Programs", "dir", {label = "Programs"}, function()
		ix.cs.fs.WriteNode("machine", machineId, folder, "dir", {
			label = prog.name,
			programId = programId
		}, function()
			ix.cs.fs.WriteNode("machine", machineId, exePath, "file", {
				label = exeName,
				programId = programId,
				executable = true,
				size = size
			}, function()
				if (callback) then callback(true) end
			end)
		end)
	end)
end

--- Stub FS entries for a compiled PRISM app (bytecode lives in machine.installed, not in the file).
function ix.cs.fs.InstallPrismProgramFiles(machineId, programId, displayName, size, callback)
	if (!machineId or !programId) then
		if (callback) then callback(false) end
		return
	end

	displayName = tostring(displayName or programId)
	local folder = "/Programs/" .. ix.cs.fs.SanitizeName(displayName, programId)
	local exeName = ix.cs.fs.SanitizeName(displayName, programId) .. ".exe"
	local exePath = folder .. "/" .. exeName

	ix.cs.fs.WriteNode("machine", machineId, "/Programs", "dir", {label = "Programs"}, function()
		ix.cs.fs.WriteNode("machine", machineId, folder, "dir", {
			label = displayName,
			programId = programId,
			prism = true
		}, function()
			ix.cs.fs.WriteNode("machine", machineId, exePath, "file", {
				label = exeName,
				programId = programId,
				executable = true,
				prism = true,
				size = tonumber(size) or 0
			}, function()
				if (callback) then callback(true) end
			end)
		end)
	end)
end

function ix.cs.fs.ProgramFolderPathForName(displayName, programId)
	return "/Programs/" .. ix.cs.fs.SanitizeName(displayName, programId or "app")
end

function ix.cs.fs.UninstallProgramFiles(machineId, programId, callback)
	if (!machineId or !programId) then
		if (callback) then callback(false) end
		return
	end

	-- Built-in path; also try name-based folder for PRISM apps (best-effort via id sanitize).
	ix.cs.fs.DeleteByPrefix("machine", machineId, ix.cs.fs.ProgramFolderPath(programId), function()
		local alt = "/Programs/" .. ix.cs.fs.SanitizeName(programId, programId)
		ix.cs.fs.DeleteByPrefix("machine", machineId, alt, callback)
	end)
end

--- Seed / heal standard folders. Safe to call repeatedly.
function ix.cs.fs.EnsureMachineRoot(machineId, callback)
	ix.cs.fs.WriteNode("machine", machineId, "/", "dir", {label = "Root"}, function()
		ix.cs.fs.WriteNode("machine", machineId, "/Desktop", "dir", {})
		ix.cs.fs.WriteNode("machine", machineId, "/Documents", "dir", {})
		ix.cs.fs.WriteNode("machine", machineId, "/Projects", "dir", {label = "Projects"})
		ix.cs.fs.WriteNode("machine", machineId, "/Programs", "dir", {label = "Programs"}, function()
			ix.cs.fs.WriteText("machine", machineId, "/Documents/readme.txt",
				"Drei-Sterne-OS\n\nUse Command Prompt (cmd) for ipconfig, ping, dir, type, and more.\nControl Panel changes the computer name.\nInstall Telescope Studio to write PRISM programs.\n",
				function() end)
			ix.cs.fs.WriteText("machine", machineId, "/Projects/main.prm",
				"// PRISM sample — open in Telescope Studio\nfn main() {\n    print(\"Hello from PRISM\");\n}\n",
				function() end)

			-- Stub system tools so Explorer always has something under /System.
			ix.cs.fs.WriteNode("machine", machineId, "/System", "dir", {label = "System"}, function()
				local systemProgs = {}

				for _, prog in pairs(ix.cs.GetPrograms() or {}) do
					if (prog.system) then
						systemProgs[#systemProgs + 1] = prog
					end
				end

				if (#systemProgs == 0) then
					if (callback) then callback(true) end
					return
				end

				local left = #systemProgs

				for _, prog in ipairs(systemProgs) do
					local name = ix.cs.fs.SanitizeName(prog.id, prog.id) .. ".exe"
					ix.cs.fs.WriteNode("machine", machineId, "/System/" .. name, "file", {
						label = name,
						programId = prog.id,
						executable = true,
						system = true
					}, function()
						left = left - 1

						if (left <= 0 and callback) then
							callback(true)
						end
					end)
				end
			end)
		end)
	end)
end
