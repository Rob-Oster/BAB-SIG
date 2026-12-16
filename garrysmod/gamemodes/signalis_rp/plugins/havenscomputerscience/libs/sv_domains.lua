--[[
	Domain directory: accounts, roles, authentication.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.domains = ix.cs.domains or {}

local function CountAdmins(domain)
	local n = 0

	for _, account in pairs(domain.accounts or {}) do
		if (ix.cs.AccountIsAdmin(account)) then
			n = n + 1
		end
	end

	return n
end

local function PublicAccount(account)
	if (!istable(account)) then
		return nil
	end

	local roleId = ix.cs.NormalizeRoleId(account.roleId or (account.isAdmin and "admin") or "user")
	local role = ix.cs.GetRole(roleId)

	return {
		username = account.username,
		displayName = account.displayName or account.username,
		roleId = roleId,
		roleName = role and role.name or roleId,
		isAdmin = ix.cs.AccountIsAdmin(account),
		mustChangePassword = account.mustChangePassword == true,
		createdAt = account.createdAt
	}
end

local function DefaultSettings()
	return {
		-- When true, anyone at a domain login screen can create a standard user.
		-- When false, only domain admins (Domain Controller tools) may create users.
		allowClientUserCreate = false
	}
end

--- Ensure a named domain exists (creates empty account table if missing).
function ix.cs.domains.Ensure(name)
	name = string.upper(string.Trim(tostring(name or "")))

	if (name == "") then
		return nil
	end

	for id, domain in pairs(ix.cs.domains.list or {}) do
		if (domain.name == name) then
			return id, domain
		end
	end

	ix.cs.domains.list = ix.cs.domains.list or {}
	local id = ix.cs.NewID("d")

	ix.cs.domains.list[id] = {
		id = id,
		name = name,
		accounts = {},
		sharedPrograms = {},
		settings = DefaultSettings(),
		controllerMachineId = nil,
		networkId = nil
	}

	ix.cs.domains._dirty = true

	return id, ix.cs.domains.list[id]
end

local function MarkDirty()
	ix.cs.domains._dirty = true
end

function ix.cs.domains.GetSettings(domainId)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return DefaultSettings()
	end

	domain.settings = domain.settings or DefaultSettings()

	return {
		allowClientUserCreate = domain.settings.allowClientUserCreate == true
	}
end

function ix.cs.domains.SetSettings(domainId, settings)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain or !istable(settings)) then
		return false, "Domain unavailable."
	end

	domain.settings = domain.settings or DefaultSettings()

	if (settings.allowClientUserCreate != nil) then
		domain.settings.allowClientUserCreate = settings.allowClientUserCreate == true
	end

	MarkDirty()
	return true, ix.cs.domains.GetSettings(domainId)
end

--- Snapshot for Helix world data (survives map change / restart).
function ix.cs.domains.Export()
	local out = {}

	for id, domain in pairs(ix.cs.domains.list or {}) do
		out[id] = {
			id = domain.id or id,
			name = domain.name,
			accounts = domain.accounts or {},
			sharedPrograms = domain.sharedPrograms or {},
			settings = domain.settings or DefaultSettings(),
			controllerMachineId = domain.controllerMachineId,
			networkId = domain.networkId
		}
	end

	return out
end

function ix.cs.domains.Import(blob)
	if (!istable(blob)) then
		return
	end

	ix.cs.domains.list = ix.cs.domains.list or {}

	for id, domain in pairs(blob) do
		if (!istable(domain)) then
			continue
		end

		ix.cs.domains.list[id] = {
			id = domain.id or id,
			name = domain.name,
			accounts = istable(domain.accounts) and domain.accounts or {},
			sharedPrograms = istable(domain.sharedPrograms) and domain.sharedPrograms or {},
			settings = istable(domain.settings) and domain.settings or DefaultSettings(),
			controllerMachineId = domain.controllerMachineId,
			networkId = domain.networkId
		}
	end
end

function ix.cs.domains.GetSharedPrograms(domainId)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return {}
	end

	domain.sharedPrograms = domain.sharedPrograms or {}
	return domain.sharedPrograms
end

function ix.cs.domains.ShareProgram(domainId, programId, meta)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain or !isstring(programId) or programId == "") then
		return false, "Domain unavailable."
	end

	if (!istable(meta)) then
		return false, "Invalid program."
	end

	domain.sharedPrograms = domain.sharedPrograms or {}
	local prev = domain.sharedPrograms[programId]
	local revision = 1

	if (istable(prev) and tonumber(prev.revision)) then
		revision = tonumber(prev.revision) + 1
	end

	domain.sharedPrograms[programId] = {
		name = isstring(meta.name) and meta.name or programId,
		prism = meta.prism == true,
		author = meta.author,
		size = tonumber(meta.size) or 0,
		bytecode = (meta.prism == true and isstring(meta.bytecode)) and meta.bytecode or nil,
		revision = revision,
		sharedAt = os.time()
	}

	MarkDirty()
	return true
end

function ix.cs.domains.UnshareProgram(domainId, programId)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false, "Domain unavailable."
	end

	domain.sharedPrograms = domain.sharedPrograms or {}
	domain.sharedPrograms[programId] = nil
	MarkDirty()

	return true
end

function ix.cs.domains.SetController(domainId, machineId, networkId)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false
	end

	domain.controllerMachineId = machineId
	domain.networkId = networkId
	MarkDirty()

	return true
end

function ix.cs.domains.Get(id)
	return ix.cs.domains.list and ix.cs.domains.list[id]
end

function ix.cs.domains.FindByName(name)
	name = string.upper(string.Trim(tostring(name or "")))

	for id, domain in pairs(ix.cs.domains.list or {}) do
		if (domain.name == name) then
			return id, domain
		end
	end

	return nil
end

function ix.cs.domains.AddAccount(domainId, account)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain or !istable(account)) then
		return false
	end

	account.roleId = ix.cs.NormalizeRoleId(account.roleId or (account.isAdmin and "admin") or "user")
	account.isAdmin = account.roleId == "admin" or account.isAdmin == true
	domain.accounts[account.username] = account
	MarkDirty()

	return true
end

function ix.cs.domains.Authenticate(domainId, username, password)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false, "Domain unavailable."
	end

	username = string.lower(string.Trim(tostring(username or "")))
	local account = domain.accounts[username]

	if (!account) then
		return false, "Unknown user."
	end

	if (!ix.cs.VerifyAccount(account, password)) then
		return false, "Incorrect password."
	end

	-- Heal legacy accounts that predate roles.
	if (!account.roleId) then
		account.roleId = account.isAdmin and "admin" or "user"
		account.isAdmin = account.roleId == "admin"
	end

	return true, account, domain
end

--- Sanitized directory for Domain Controller UI (never hashes).
function ix.cs.domains.GetDirectory(domainId)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return nil
	end

	local users = {}

	for _, account in pairs(domain.accounts or {}) do
		users[#users + 1] = PublicAccount(account)
	end

	table.sort(users, function(a, b)
		return tostring(a.username) < tostring(b.username)
	end)

	local roles = {}

	for _, role in ipairs(ix.cs.GetRoleList()) do
		roles[#roles + 1] = {
			id = role.id,
			name = role.name,
			description = role.description,
			permissions = role.permissions
		}
	end

	local shared = {}

	for programId, entry in pairs(domain.sharedPrograms or {}) do
		shared[#shared + 1] = {
			id = programId,
			name = istable(entry) and entry.name or programId,
			prism = istable(entry) and entry.prism == true or false,
			author = istable(entry) and entry.author or nil,
			size = istable(entry) and tonumber(entry.size) or 0,
			revision = istable(entry) and tonumber(entry.revision) or 1
		}
	end

	table.sort(shared, function(a, b)
		return tostring(a.name) < tostring(b.name)
	end)

	return {
		domainId = domain.id,
		name = domain.name,
		users = users,
		roles = roles,
		permissions = ix.cs.PERMISSIONS,
		sharedPrograms = shared,
		settings = ix.cs.domains.GetSettings(domainId),
		isControllerHost = domain.controllerMachineId != nil
	}
end

function ix.cs.domains.CreateUser(domainId, username, password, roleId, mustChangePassword)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false, "Domain unavailable."
	end

	username = string.lower(string.Trim(tostring(username or "")))

	if (domain.accounts[username]) then
		return false, "That username already exists."
	end

	local account, err = ix.cs.MakeAccount(username, password, roleId or "user")

	if (!account) then
		return false, err
	end

	account.mustChangePassword = mustChangePassword == true
	domain.accounts[account.username] = account
	MarkDirty()

	return true, PublicAccount(account)
end

function ix.cs.domains.SetUserPassword(domainId, username, password, mustChangePassword)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false, "Domain unavailable."
	end

	username = string.lower(string.Trim(tostring(username or "")))
	local account = domain.accounts[username]

	if (!account) then
		return false, "Unknown user."
	end

	local ok, err = ix.cs.SetAccountPassword(account, password)

	if (ok) then
		if (mustChangePassword != nil) then
			account.mustChangePassword = mustChangePassword == true
		end

		MarkDirty()
	end

	return ok, err
end

function ix.cs.domains.SetUserRole(domainId, username, roleId)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false, "Domain unavailable."
	end

	username = string.lower(string.Trim(tostring(username or "")))
	local account = domain.accounts[username]

	if (!account) then
		return false, "Unknown user."
	end

	roleId = ix.cs.NormalizeRoleId(roleId)
	local wasAdmin = ix.cs.AccountIsAdmin(account)

	if (wasAdmin and roleId != "admin" and CountAdmins(domain) <= 1) then
		return false, "Cannot demote the last domain administrator."
	end

	local ok, err = ix.cs.SetAccountRole(account, roleId)

	if (ok) then
		MarkDirty()
	end

	return ok, err
end

function ix.cs.domains.DeleteUser(domainId, username)
	local domain = ix.cs.domains.Get(domainId)

	if (!domain) then
		return false, "Domain unavailable."
	end

	username = string.lower(string.Trim(tostring(username or "")))
	local account = domain.accounts[username]

	if (!account) then
		return false, "Unknown user."
	end

	if (ix.cs.AccountIsAdmin(account) and CountAdmins(domain) <= 1) then
		return false, "Cannot delete the last domain administrator."
	end

	domain.accounts[username] = nil
	MarkDirty()

	return true
end
