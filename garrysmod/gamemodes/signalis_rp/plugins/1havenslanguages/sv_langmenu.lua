if (!SERVER) then return end

util.AddNetworkString("ixLangMenuOpen")
util.AddNetworkString("ixLangMenuApply")
util.AddNetworkString("ixLangMenuApplyBulk")
util.AddNetworkString("ixLangMenuApplyMulti")

local function syncAdminFloor(char, uid, val)
	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.SyncLanguageAdminFloorFromLangMenu) then
		rpg.SyncLanguageAdminFloorFromLangMenu(char, uid, val)
	end
end

local function finishLangMenuEdit(char)
	if (!char) then
		return
	end

	if (char.HavenRpgSyncLanguagesBlobFromState) then
		char:HavenRpgSyncLanguagesBlobFromState()
	end

	if (char.Save) then
		char:Save(function()
			local targetClient = char:GetPlayer()

			if (IsValid(targetClient) and char.Sync) then
				char:Sync(targetClient)
			end
		end)

		return
	end

	local targetClient = char:GetPlayer()

	if (IsValid(targetClient) and char.Sync) then
		char:Sync(targetClient)
	end
end

--- Batched per-uid clear/pct (one or more chunks per flush). Used by client langmenu queue.
net.Receive("ixLangMenuApplyMulti", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local target = net.ReadEntity()
	if (!IsValid(target) or !target:IsPlayer()) then
		return
	end

	local char = target:GetCharacter()
	if (!char) then
		client:Notify("Target has no character loaded.")
		return
	end

	local n = net.ReadUInt(12)
	if (n == 0 or n > 4096) then
		return
	end

	local all = ix.languages:GetAll() or {}

	for i = 1, n do
		local uid = net.ReadString()
		local clear = net.ReadBool()
		local pct = net.ReadUInt(8)
		uid = isstring(uid) and uid:Trim() or ""
		if (uid != "" and all[uid]) then
			local val = clear and -1 or math.Clamp(pct, 0, 100)
			local ok, err = ix.languages.ApplyCharacterFluency(char, uid, val, {
				demoteFromSpeak = true,
				force = true,
			})
			if (!ok) then
				client:Notify("Language update failed (" .. uid .. "): " .. tostring(err or "unknown"))
			else
				syncAdminFloor(char, uid, val)
			end
		end
	end

	finishLangMenuEdit(char)
end)

net.Receive("ixLangMenuApplyBulk", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local target = net.ReadEntity()
	if (!IsValid(target) or !target:IsPlayer()) then
		return
	end

	local char = target:GetCharacter()
	if (!char) then
		client:Notify("Target has no character loaded.")
		return
	end

	local n = net.ReadUInt(16)
	if (n == 0 or n > 2048) then
		return
	end

	local uids = {}
	for i = 1, n do
		uids[i] = net.ReadString()
	end

	local clear = net.ReadBool()
	local pct = net.ReadUInt(8)
	local val = clear and -1 or math.Clamp(pct, 0, 100)
	local all = ix.languages:GetAll() or {}

	for _, uid in ipairs(uids) do
		uid = isstring(uid) and uid:Trim() or ""
		if (uid != "" and all[uid]) then
			local ok, err = ix.languages.ApplyCharacterFluency(char, uid, val, {
				demoteFromSpeak = true,
				force = true,
			})
			if (!ok) then
				client:Notify("Language update failed (" .. uid .. "): " .. tostring(err or "unknown"))
			else
				syncAdminFloor(char, uid, val)
			end
		end
	end

	finishLangMenuEdit(char)
end)

net.Receive("ixLangMenuApply", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local target = net.ReadEntity()
	local uid = net.ReadString()
	local clear = net.ReadBool()
	local pct = net.ReadUInt(8)

	uid = isstring(uid) and uid:Trim() or ""
	if (uid == "" or !ix.languages:GetAll()[uid]) then
		client:Notify("Invalid language.")
		return
	end

	if (!IsValid(target) or !target:IsPlayer()) then
		return
	end

	local char = target:GetCharacter()
	if (!char) then
		client:Notify("Target has no character loaded.")
		return
	end

	local val = clear and -1 or math.Clamp(pct, 0, 100)
	local ok, err = ix.languages.ApplyCharacterFluency(char, uid, val, {
		demoteFromSpeak = true,
		force = true,
	})

	if (!ok) then
		client:Notify("Language update failed: " .. tostring(err or "unknown"))
		return
	end

	syncAdminFloor(char, uid, val)
	finishLangMenuEdit(char)
end)
