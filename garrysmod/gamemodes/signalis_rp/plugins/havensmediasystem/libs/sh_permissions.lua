ix.havenMedia = ix.havenMedia or {}
ix.havenMedia.permissions = ix.havenMedia.permissions or {}

ix.havenMedia.permissionActions = {
	"queue_add",
	"skip",
	"serverwide_play",
	"jukebox_manage"
}

function ix.havenMedia.GetIdentity(client)
	return {
		steamID = IsValid(client) and client:SteamID() or nil,
		steamID64 = IsValid(client) and client:SteamID64() or nil,
		steamName = IsValid(client) and client:Name() or "Unknown"
	}
end

function ix.havenMedia.IsMusicStaff(client)
	if not IsValid(client) then return false end
	if client:IsSuperAdmin() then return true end

	if client:IsAdmin() and ix.config.Get("havenmedia_canAdminsPlayMusic", true) then
		return true
	end

	local group = string.lower(client:GetUserGroup() or "")
	if (group == "moderator" or group == "mod" or group == "operator")
		and ix.config.Get("havenmedia_canModeratorsPlayMusic", true) then
		return true
	end

	return false
end

function ix.havenMedia.CanUseAction(client, action)
	if not IsValid(client) then
		return false
	end

	if client:IsSuperAdmin() then
		return true
	end

	local sid = client:SteamID()
	local explicit = ix.havenMedia.permissions[sid]
	if istable(explicit) and explicit[action] ~= nil then
		return explicit[action] == true
	end

	if action == "serverwide_play" or action == "skip" or action == "jukebox_manage" then
		return ix.havenMedia.IsMusicStaff(client)
	end

	if action == "queue_add" then
		return ix.havenMedia.IsMusicStaff(client)
	end

	return false
end

function ix.havenMedia.CanUseJukebox(client, jukebox)
	if not IsValid(client) then return false end
	if ix.havenMedia.IsMusicStaff(client) then return true end
	if ix.havenMedia.CanUseAction(client, "jukebox_manage") then return true end

	if IsValid(jukebox) and jukebox.GetLocked and jukebox:GetLocked() then
		return false
	end

	return ix.config.Get("havenmedia_anyoneCanUseJukebox", true) == true
end
