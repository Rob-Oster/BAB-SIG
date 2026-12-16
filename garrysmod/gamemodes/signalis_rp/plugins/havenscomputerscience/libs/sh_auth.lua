--[[
	Auth helpers for Drei-Sterne-OS.
	Machines must be configured standalone OR joined to a domain before use.
]]

ix.cs = ix.cs or {}

function ix.cs.HashPassword(password, salt)
	return util.SHA256(tostring(salt) .. ":" .. tostring(password))
end

function ix.cs.NewPasswordSalt()
	return string.sub(util.SHA256(tostring(SysTime()) .. ":" .. tostring(math.random()) .. ":salt"), 1, 16)
end

--- Create a local/domain account.
-- @tparam[opt] string|table roleOrOpts role id, or {roleId=, isAdmin=}
function ix.cs.MakeAccount(username, password, roleOrOpts)
	username = string.lower(string.Trim(tostring(username or "")))
	password = tostring(password or "")

	if (username == "" or #username < 2 or #username > 24) then
		return nil, "Username must be 2–24 characters."
	end

	if (#password < 3) then
		return nil, "Password must be at least 3 characters."
	end

	if (!string.match(username, "^[%w_%-%.]+$")) then
		return nil, "Username may only contain letters, numbers, _ - ."
	end

	local roleId = "user"
	local forceAdmin = false

	if (isstring(roleOrOpts)) then
		roleId = roleOrOpts
	elseif (istable(roleOrOpts)) then
		roleId = roleOrOpts.roleId or roleOrOpts.role or "user"
		forceAdmin = roleOrOpts.isAdmin == true
	end

	if (forceAdmin) then
		roleId = "admin"
	end

	roleId = ix.cs.NormalizeRoleId and ix.cs.NormalizeRoleId(roleId) or roleId

	local salt = ix.cs.NewPasswordSalt()
	local isAdmin = forceAdmin or roleId == "admin"

	return {
		username = username,
		displayName = username,
		salt = salt,
		hash = ix.cs.HashPassword(password, salt),
		roleId = roleId,
		isAdmin = isAdmin,
		createdAt = os.time()
	}
end

function ix.cs.SetAccountPassword(account, password)
	if (!istable(account)) then
		return false, "Invalid account."
	end

	password = tostring(password or "")

	if (#password < 3) then
		return false, "Password must be at least 3 characters."
	end

	account.salt = ix.cs.NewPasswordSalt()
	account.hash = ix.cs.HashPassword(password, account.salt)

	return true
end

function ix.cs.SetAccountRole(account, roleId)
	if (!istable(account)) then
		return false, "Invalid account."
	end

	roleId = ix.cs.NormalizeRoleId and ix.cs.NormalizeRoleId(roleId) or tostring(roleId or "user")
	account.roleId = roleId
	account.isAdmin = roleId == "admin"

	return true
end

function ix.cs.VerifyAccount(account, password)
	if (!istable(account) or !account.hash or !account.salt) then
		return false
	end

	return account.hash == ix.cs.HashPassword(tostring(password or ""), account.salt)
end
