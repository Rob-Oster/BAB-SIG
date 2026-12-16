--[[
	Shared-DB mailboxes: real user@DOMAIN addresses.

	Accounts and messages live in MySQL/SQLite so any of the four game servers
	can deliver to the same address. Email Server role on a machine owns
	registration for its domain.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.mail = ix.cs.mail or {}

local function isSQLite()
	return (ix.db and ix.db.config and ix.db.config.adapter or "sqlite") == "sqlite"
end

local function NewId(prefix)
	return (ix.cs.NewID and ix.cs.NewID(prefix)) or (prefix .. string.sub(util.SHA256(tostring(SysTime()) .. math.random()), 1, 12))
end

local function NormDomain(domain)
	return string.upper(string.Trim(tostring(domain or "")))
end

local function NormUser(user)
	return string.lower(string.Trim(tostring(user or "")))
end

local function ParseAddress(addr)
	addr = string.Trim(tostring(addr or ""))
	local user, domain = string.match(addr, "^([^@]+)@(.+)$")

	if (!user or !domain) then
		return nil, nil
	end

	return NormUser(user), NormDomain(domain)
end

function ix.cs.mail.FormatAddress(username, domain)
	return NormUser(username) .. "@" .. NormDomain(domain)
end

function ix.cs.mail.HasEmailServer(state)
	return istable(state) and istable(state.services) and istable(state.services.emailServer)
		and state.services.emailServer.enabled == true
end

function ix.cs.mail.EnableServer(state, domain)
	domain = NormDomain(domain or (state.setup and state.setup.domainName) or "")

	if (domain == "") then
		return false, "Email Server requires a domain name (join or create a domain first)."
	end

	state.services = state.services or {}
	state.services.emailServer = {
		enabled = true,
		domain = domain,
		machineId = state.machineId
	}

	if (ix.cs.machines and ix.cs.machines.Persist) then
		ix.cs.machines.Persist(state.machineId)
	end

	return true, domain
end

local function RowToAccount(row)
	if (!row) then
		return nil
	end

	return {
		accountId = row.account_id,
		domain = row.domain,
		username = row.username,
		displayName = row.display_name,
		nickname = row.nickname,
		designation = row.designation,
		pkz = row.pkz,
		department = row.department,
		charId = tonumber(row.char_id) or 0,
		hostMachine = row.host_machine,
		salt = row.salt,
		hash = row.hash,
		address = ix.cs.mail.FormatAddress(row.username, row.domain)
	}
end

function ix.cs.mail.GetAccount(username, domain, callback)
	username, domain = NormUser(username), NormDomain(domain)

	if (username == "" or domain == "") then
		if (callback) then callback(nil) end
		return
	end

	if (isSQLite()) then
		local rows = sql.Query(string.format(
			"SELECT * FROM `ix_cs_mail_accounts` WHERE `username` = %s AND `domain` = %s LIMIT 1",
			sql.SQLStr(username), sql.SQLStr(domain)
		))
		if (callback) then callback(istable(rows) and RowToAccount(rows[1]) or nil) end
		return
	end

	local q = mysql:Select("ix_cs_mail_accounts")
		q:Where("username", username)
		q:Where("domain", domain)
		q:Limit(1)
		q:Callback(function(result)
			if (callback) then callback(istable(result) and RowToAccount(result[1]) or nil) end
		end)
	q:Execute()
end

function ix.cs.mail.GetAccountById(accountId, callback)
	if (!isstring(accountId) or accountId == "") then
		if (callback) then callback(nil) end
		return
	end

	if (isSQLite()) then
		local rows = sql.Query("SELECT * FROM `ix_cs_mail_accounts` WHERE `account_id` = " .. sql.SQLStr(accountId) .. " LIMIT 1")
		if (callback) then callback(istable(rows) and RowToAccount(rows[1]) or nil) end
		return
	end

	local q = mysql:Select("ix_cs_mail_accounts")
		q:Where("account_id", accountId)
		q:Limit(1)
		q:Callback(function(result)
			if (callback) then callback(istable(result) and RowToAccount(result[1]) or nil) end
		end)
	q:Execute()
end

function ix.cs.mail.Authenticate(address, password, callback)
	local user, domain = ParseAddress(address)

	if (!user) then
		if (callback) then callback(false, "Use a full address: user@DOMAIN") end
		return
	end

	ix.cs.mail.GetAccount(user, domain, function(account)
		if (!account) then
			if (callback) then callback(false, "Unknown address.") end
			return
		end

		if (ix.cs.HashPassword(password, account.salt) != account.hash) then
			if (callback) then callback(false, "Incorrect password.") end
			return
		end

		-- Never ship hashes to callers of Authenticate success path externally.
		account.salt, account.hash = nil, nil
		if (callback) then callback(true, account) end
	end)
end

--- Register on the Email Server machine. Requires designation and/or PKZ.
function ix.cs.mail.Register(state, data, charId, callback)
	if (!ix.cs.mail.HasEmailServer(state)) then
		if (callback) then callback(false, "This machine is not running Email Server.") end
		return
	end

	local domain = NormDomain(state.services.emailServer.domain)
	local username = NormUser(data.username)
	local password = tostring(data.password or "")
	local designation = string.sub(string.Trim(tostring(data.designation or "")), 1, 64)
	local pkz = string.sub(string.Trim(tostring(data.pkz or "")), 1, 64)
	local nickname = string.sub(string.Trim(tostring(data.nickname or "")), 1, 64)
	local department = string.sub(string.Trim(tostring(data.department or "")), 1, 96)
	local displayName = string.sub(string.Trim(tostring(data.displayName or username)), 1, 128)

	if (username == "" or !string.match(username, "^[%w_%-%.]+$") or #username < 2) then
		if (callback) then callback(false, "Invalid username.") end
		return
	end

	if (#password < 3) then
		if (callback) then callback(false, "Password too short.") end
		return
	end

	if (designation == "" and pkz == "") then
		if (callback) then callback(false, "Provide a designation or PKZ.") end
		return
	end

	ix.cs.mail.GetAccount(username, domain, function(existing)
		if (existing) then
			if (callback) then callback(false, "Address already registered.") end
			return
		end

		local salt = ix.cs.NewPasswordSalt()
		local hash = ix.cs.HashPassword(password, salt)
		local accountId = NewId("ma")
		local now = os.time()

		if (isSQLite()) then
			sql.Query(string.format([[
				INSERT INTO `ix_cs_mail_accounts`
				(`account_id`,`domain`,`username`,`salt`,`hash`,`display_name`,`nickname`,`designation`,`pkz`,`department`,`char_id`,`host_machine`,`meta_json`,`updated_at`)
				VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%d,%s,%s,%d)
			]],
				sql.SQLStr(accountId), sql.SQLStr(domain), sql.SQLStr(username),
				sql.SQLStr(salt), sql.SQLStr(hash), sql.SQLStr(displayName),
				sql.SQLStr(nickname), sql.SQLStr(designation), sql.SQLStr(pkz),
				sql.SQLStr(department), tonumber(charId) or 0, sql.SQLStr(state.machineId),
				sql.SQLStr("{}"), now
			))

			if (callback) then
				callback(true, {
					accountId = accountId,
					address = ix.cs.mail.FormatAddress(username, domain),
					domain = domain,
					username = username
				})
			end
			return
		end

		local q = mysql:Insert("ix_cs_mail_accounts")
			q:Insert("account_id", accountId)
			q:Insert("domain", domain)
			q:Insert("username", username)
			q:Insert("salt", salt)
			q:Insert("hash", hash)
			q:Insert("display_name", displayName)
			q:Insert("nickname", nickname)
			q:Insert("designation", designation)
			q:Insert("pkz", pkz)
			q:Insert("department", department)
			q:Insert("char_id", tonumber(charId) or 0)
			q:Insert("host_machine", state.machineId)
			q:Insert("meta_json", "{}")
			q:Insert("updated_at", now)
			q:Callback(function()
				if (callback) then
					callback(true, {
						accountId = accountId,
						address = ix.cs.mail.FormatAddress(username, domain),
						domain = domain,
						username = username
					})
				end
			end)
		q:Execute()
	end)
end

--- Directory search within a domain (Email Server tool).
function ix.cs.mail.SearchDirectory(domain, query, callback)
	domain = NormDomain(domain)
	query = string.lower(string.Trim(tostring(query or "")))

	local function finish(rows)
		local out = {}

		for _, row in ipairs(rows or {}) do
			local acc = RowToAccount(row)

			if (!acc) then continue end

			if (query != "") then
				local blob = string.lower(table.concat({
					acc.username, acc.displayName, acc.nickname, acc.designation, acc.pkz, acc.department
				}, " "))

				if (!string.find(blob, query, 1, true)) then
					continue
				end
			end

			out[#out + 1] = {
				address = acc.address,
				username = acc.username,
				displayName = acc.displayName,
				nickname = acc.nickname,
				designation = acc.designation,
				pkz = acc.pkz,
				department = acc.department
			}
		end

		table.sort(out, function(a, b)
			return tostring(a.username) < tostring(b.username)
		end)

		if (callback) then callback(out) end
	end

	if (isSQLite()) then
		local rows = sql.Query("SELECT * FROM `ix_cs_mail_accounts` WHERE `domain` = " .. sql.SQLStr(domain)) or {}
		finish(rows)
		return
	end

	local q = mysql:Select("ix_cs_mail_accounts")
		q:Where("domain", domain)
		q:Callback(function(result)
			finish(result or {})
		end)
	q:Execute()
end

function ix.cs.mail.InsertMessage(accountId, folder, fromAddr, toAddr, subject, body, attachment, callback)
	local msgId = NewId("mm")
	local now = os.time()
	local attachJson = istable(attachment) and (util.TableToJSON(attachment) or "{}") or ""

	if (isSQLite()) then
		sql.Query(string.format([[
			INSERT INTO `ix_cs_mail_messages`
			(`msg_id`,`account_id`,`folder`,`from_addr`,`to_addr`,`subject`,`body`,`attachment_json`,`is_read`,`created_at`)
			VALUES (%s,%s,%s,%s,%s,%s,%s,%s,0,%d)
		]],
			sql.SQLStr(msgId), sql.SQLStr(accountId), sql.SQLStr(folder),
			sql.SQLStr(fromAddr), sql.SQLStr(toAddr), sql.SQLStr(subject),
			sql.SQLStr(body), sql.SQLStr(attachJson), now
		))
		if (callback) then callback(true, msgId) end
		return
	end

	local q = mysql:Insert("ix_cs_mail_messages")
		q:Insert("msg_id", msgId)
		q:Insert("account_id", accountId)
		q:Insert("folder", folder)
		q:Insert("from_addr", fromAddr)
		q:Insert("to_addr", toAddr)
		q:Insert("subject", subject)
		q:Insert("body", body)
		q:Insert("attachment_json", attachJson)
		q:Insert("is_read", 0)
		q:Insert("created_at", now)
		q:Callback(function()
			if (callback) then callback(true, msgId) end
		end)
	q:Execute()
end

--- Deliver to a real mailbox address (cross-server via shared DB).
function ix.cs.mail.DeliverToAddress(fromAddr, toAddr, subject, body, attachment, callback)
	local user, domain = ParseAddress(toAddr)

	if (!user) then
		if (callback) then callback(false, "Recipient must be user@DOMAIN") end
		return
	end

	subject = string.sub(tostring(subject or "(no subject)"), 1, 160)
	body = string.sub(tostring(body or ""), 1, 8000)
	fromAddr = tostring(fromAddr or "unknown@LOCAL")

	ix.cs.mail.GetAccount(user, domain, function(account)
		if (!account) then
			if (callback) then callback(false, "Address not found on the Nation mail network.") end
			return
		end

		ix.cs.mail.InsertMessage(account.accountId, "Inbox", fromAddr, account.address, subject, body, attachment, function(ok, msgId)
			if (callback) then callback(ok == true, msgId) end
		end)
	end)
end

function ix.cs.mail.ListFolder(accountId, folder, callback)
	folder = string.gsub(tostring(folder or "Inbox"), "[^%w]", "")
	if (folder == "") then folder = "Inbox" end

	local function finish(rows)
		local out = {}

		for _, row in ipairs(rows or {}) do
			out[#out + 1] = {
				id = row.msg_id,
				from = row.from_addr,
				to = row.to_addr,
				subject = row.subject,
				time = tonumber(row.created_at) or 0,
				read = tonumber(row.is_read) == 1,
				preview = string.sub(tostring(row.body or ""), 1, 80)
			}
		end

		table.sort(out, function(a, b)
			return (a.time or 0) > (b.time or 0)
		end)

		if (callback) then callback(out) end
	end

	if (isSQLite()) then
		local rows = sql.Query(string.format(
			"SELECT `msg_id`,`from_addr`,`to_addr`,`subject`,`body`,`is_read`,`created_at` FROM `ix_cs_mail_messages` WHERE `account_id` = %s AND `folder` = %s",
			sql.SQLStr(accountId), sql.SQLStr(folder)
		)) or {}
		finish(rows)
		return
	end

	local q = mysql:Select("ix_cs_mail_messages")
		q:Where("account_id", accountId)
		q:Where("folder", folder)
		q:Callback(function(result)
			finish(result or {})
		end)
	q:Execute()
end

function ix.cs.mail.ReadMessage(accountId, msgId, callback)
	if (isSQLite()) then
		local rows = sql.Query(string.format(
			"SELECT * FROM `ix_cs_mail_messages` WHERE `msg_id` = %s AND `account_id` = %s LIMIT 1",
			sql.SQLStr(msgId), sql.SQLStr(accountId)
		))
		local row = istable(rows) and rows[1]

		if (!row) then
			if (callback) then callback(nil) end
			return
		end

		sql.Query(string.format(
			"UPDATE `ix_cs_mail_messages` SET `is_read` = 1 WHERE `msg_id` = %s",
			sql.SQLStr(msgId)
		))

		if (callback) then
			callback({
				id = row.msg_id,
				from = row.from_addr,
				to = row.to_addr,
				subject = row.subject,
				body = row.body,
				attachment = util.JSONToTable(row.attachment_json or "") or nil,
				time = tonumber(row.created_at) or 0,
				read = true
			})
		end
		return
	end

	local q = mysql:Select("ix_cs_mail_messages")
		q:Where("msg_id", msgId)
		q:Where("account_id", accountId)
		q:Limit(1)
		q:Callback(function(result)
			local row = istable(result) and result[1]

			if (!row) then
				if (callback) then callback(nil) end
				return
			end

			local upd = mysql:Update("ix_cs_mail_messages")
				upd:Update("is_read", 1)
				upd:Where("msg_id", msgId)
			upd:Execute()

			if (callback) then
				callback({
					id = row.msg_id,
					from = row.from_addr,
					to = row.to_addr,
					subject = row.subject,
					body = row.body,
					attachment = util.JSONToTable(row.attachment_json or "") or nil,
					time = tonumber(row.created_at) or 0,
					read = true
				})
			end
		end)
	q:Execute()
end
