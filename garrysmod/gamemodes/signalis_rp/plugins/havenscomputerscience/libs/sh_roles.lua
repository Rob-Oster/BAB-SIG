--[[
	Roles are permission presets (Windows-style).
	Administrator grants every permission via "*".
]]

ix.cs = ix.cs or {}

--- Atomic permissions used by programs and domain tools.
ix.cs.PERMISSIONS = {
	{id = "users.manage", label = "Manage users", description = "Create and delete accounts."},
	{id = "users.password", label = "Reset passwords", description = "Change passwords for other accounts."},
	{id = "roles.assign", label = "Assign roles", description = "Change an account's role."},
	{id = "domain.manage", label = "Domain management", description = "Open Domain Controller tools and publish shared programs."},
	{id = "cmd.run", label = "Command Prompt", description = "Run an elevated command shell."},
	{id = "software.install", label = "Install software", description = "Install programs for all users on this machine (UAC if you lack this permission)."},
	{id = "software.uninstall", label = "Uninstall software", description = "Remove installed programs from this machine."}
}

local ROLE_DEFS = {
	admin = {
		id = "admin",
		name = "Administrator",
		description = "Full control of this machine and domain (all permissions).",
		permissions = {"*"}
	},
	poweruser = {
		id = "poweruser",
		name = "Power User",
		description = "Can install software and use elevated tools that are not full admin.",
		permissions = {"software.install", "software.uninstall", "cmd.run"}
	},
	user = {
		id = "user",
		name = "Standard User",
		description = "Interactive login only. Privileged tools require an administrator.",
		permissions = {}
	}
}

function ix.cs.GetRole(roleId)
	roleId = string.lower(tostring(roleId or "user"))

	return ROLE_DEFS[roleId]
end

function ix.cs.GetRoles()
	return ROLE_DEFS
end

function ix.cs.GetRoleList()
	local out = {}

	for _, id in ipairs({"admin", "poweruser", "user"}) do
		out[#out + 1] = ROLE_DEFS[id]
	end

	return out
end

function ix.cs.NormalizeRoleId(roleId)
	roleId = string.lower(tostring(roleId or "user"))

	if (!ROLE_DEFS[roleId]) then
		return "user"
	end

	return roleId
end

function ix.cs.RoleHasPermission(roleId, permission)
	local role = ix.cs.GetRole(roleId)

	if (!role) then
		return false
	end

	for _, perm in ipairs(role.permissions or {}) do
		if (perm == "*" or perm == permission) then
			return true
		end
	end

	return false
end

function ix.cs.AccountIsAdmin(account)
	if (!istable(account)) then
		return false
	end

	if (account.isAdmin == true) then
		return true
	end

	return ix.cs.RoleHasPermission(account.roleId or "user", "*")
		or ix.cs.NormalizeRoleId(account.roleId) == "admin"
end

function ix.cs.AccountHasPermission(account, permission)
	if (!istable(account) or !isstring(permission) or permission == "") then
		return false
	end

	if (ix.cs.AccountIsAdmin(account)) then
		return true
	end

	return ix.cs.RoleHasPermission(account.roleId or "user", permission)
end

--- Effective permission check for a logged-in / elevated session blob.
function ix.cs.SessionHasPermission(loggedIn, permission)
	if (!istable(loggedIn)) then
		return false
	end

	if (loggedIn.isAdmin == true) then
		return true
	end

	if (istable(loggedIn.permissions)) then
		for _, perm in ipairs(loggedIn.permissions) do
			if (perm == "*" or perm == permission) then
				return true
			end
		end
	end

	return ix.cs.RoleHasPermission(loggedIn.roleId or "user", permission)
end

function ix.cs.BuildSessionIdentity(account, mode, domainName)
	if (!istable(account)) then
		return nil
	end

	local roleId = ix.cs.NormalizeRoleId(account.roleId or (account.isAdmin and "admin") or "user")
	local role = ix.cs.GetRole(roleId)
	local isAdmin = ix.cs.AccountIsAdmin(account) or roleId == "admin"

	return {
		username = account.username,
		mode = mode,
		domainName = domainName,
		roleId = roleId,
		roleName = role and role.name or roleId,
		isAdmin = isAdmin,
		permissions = (role and role.permissions) or {}
	}
end
