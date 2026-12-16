--[[
	Inter-server teledoor highway (SERVER).
	Merges remote network doors into the travel list and runs ISL clear-check + handoff.
]]

local PLUGIN = PLUGIN

local function ISL()
	return ix.plugin.Get("havensinterserverlink")
end

local function exitFromDoor(ent)
	if (!IsValid(ent)) then return nil end

	local pos = ent.TeleExitPos or ent:GetPos()
	local ang = ent.TeleExitAng or ent:GetAngles()

	return {
		id = tostring(ent.ixTeleDoorID or ""),
		x = pos.x, y = pos.y, z = pos.z,
		pitch = ang.p, yaw = ang.y, roll = ang.r or 0,
		pos = {x = pos.x, y = pos.y, z = pos.z},
		ang = {p = ang.p, y = ang.y, r = ang.r or 0}
	}
end

function PLUGIN:BuildRemoteExitList(doorID)
	local ent = self:FindByTeleId(tostring(doorID or ""))
	if (!IsValid(ent) or ent:GetTDHidden()) then
		return {}
	end

	-- Primary TeleExitPos first, then /teledoorbackupexit poses (ISL tries each if occupied).
	local exits = {}
	local candidates = self.GetExitCandidates and self:GetExitCandidates(ent) or nil

	if (istable(candidates) and #candidates > 0) then
		for index, cand in ipairs(candidates) do
			local p, a = cand.pos, cand.ang or angle_zero
			if (!p) then continue end

			exits[#exits + 1] = {
				id = tostring(ent.ixTeleDoorID or "") .. ((index > 1) and ("_b" .. (index - 1)) or ""),
				x = p.x, y = p.y, z = p.z,
				pitch = a.p, yaw = a.y, roll = a.r or 0,
				pos = {x = p.x, y = p.y, z = p.z},
				ang = {p = a.p, y = a.y, r = a.r or 0}
			}
		end

		return exits
	end

	local one = exitFromDoor(ent)
	if (one) then
		exits[1] = one
	end

	return exits
end

function PLUGIN:BuildNetworkDirectoryForISL(network, excludeDoorID)
	local out = {}
	local isl = ISL()
	local tag = isl and isl.GetLocalTag and isl:GetLocalTag() or ""
	local host, port = "", 0

	if (isl and isl.GetConnectEndpoint) then
		host, port = isl:GetConnectEndpoint()
	end

	network = tostring(network or "")
	excludeDoorID = tostring(excludeDoorID or "")

	for _, e in ipairs(ents.FindByClass(TELEDOOR.CLASS)) do
		if (!IsValid(e) or e:GetTDHidden()) then continue end
		if (e:GetTDNetwork() ~= network) then continue end

		local id = tostring(e.ixTeleDoorID or "")
		if (id == "" or (excludeDoorID ~= "" and id == excludeDoorID)) then continue end

		local msg = e:TD_GetAccessMsg() or ""
		if (msg == "" and not e:GetTDAccessible()) then
			msg = "This door is inaccessible."
		end

		local exits = self:BuildRemoteExitList(id)
		local first = exits[1]

		out[#out + 1] = {
			id = id,
			name = e:GetTDName(),
			desc = e:GetTDDesc(),
			hasPassword = e:GetTDHasPassword(),
			accessible = e:GetTDAccessible(),
			accessMsg = msg,
			hidden = false,
			network = network,
			tag = tag,
			map = game.GetMap(),
			exits = exits,
			destX = first and first.x or 0,
			destY = first and first.y or 0,
			destZ = first and first.z or 0,
			destPitch = first and first.pitch or 0,
			destYaw = first and first.yaw or 0,
			destRoll = first and first.roll or 0,
			connectHost = host,
			connectPort = port
		}
	end

	return out
end

local function formatRemoteDest(row)
	row = istable(row) and row or {}
	local tag = tostring(row.tag or "")
	local id = tostring(row.id or "")

	return {
		id = "remote:" .. tag .. ":" .. id,
		remoteTag = tag,
		remoteDoorID = id,
		name = (row.name or "Remote Door") .. " [" .. tag .. "]",
		desc = row.desc or "",
		hasPassword = row.hasPassword == true,
		accessible = row.accessible != false,
		accessMsg = row.accessMsg or "",
		exits = istable(row.exits) and row.exits or {},
		map = row.map or "",
		connectHost = row.connectHost or "",
		connectPort = tonumber(row.connectPort) or 0,
		isRemote = true
	}
end

function PLUGIN:MergeRemoteDestinations(entrance, localList, remoteRows)
	local out = {}

	for _, e in ipairs(localList or {}) do
		out[#out + 1] = e
	end

	local localIds = {}
	for _, e in ipairs(localList or {}) do
		if (IsValid(e) and e.ixTeleDoorID) then
			localIds[tostring(e.ixTeleDoorID)] = true
		end
	end

	for _, row in ipairs(remoteRows or {}) do
		local id = tostring(row.id or "")
		if (id ~= "" and not localIds[id]) then
			out[#out + 1] = formatRemoteDest(row)
		end
	end

	return out
end

function PLUGIN:SanitizeDestListForNet(fromEnt, dests)
	local out = {}

	for _, entry in ipairs(dests or {}) do
		if (istable(entry) and entry.isRemote) then
			out[#out + 1] = {
				id = entry.id,
				name = entry.name,
				desc = entry.desc,
				hasPassword = entry.hasPassword,
				accessible = entry.accessible,
				accessMsg = entry.accessMsg,
				isRemote = true,
				remoteTag = entry.remoteTag,
				map = entry.map
			}
		elseif (IsValid(entry)) then
			local msg = entry:TD_GetAccessMsg() or ""
			if (msg == "" and not entry:GetTDAccessible()) then
				msg = "This door is inaccessible."
			end
			out[#out + 1] = {
				id = entry.ixTeleDoorID or "",
				name = entry:GetTDName(),
				desc = entry:GetTDDesc(),
				hasPassword = entry:GetTDHasPassword(),
				accessible = entry:GetTDAccessible(),
				accessMsg = msg
			}
		end
	end

	return out
end

function PLUGIN:OpenTravelMenuMerged(ply, entrance, remoteRows)
	if (!IsValid(ply) or !IsValid(entrance)) then return end

	local localDests = self:GetDestinations(entrance, ply)
	local merged = self:MergeRemoteDestinations(entrance, localDests, remoteRows)

	if (#merged == 0) then
		ply:Notify("No destinations on this network.")
		return
	end

	if (#merged == 1) then
		local d = merged[1]

		if (istable(d) and d.isRemote) then
			if (d.hasPassword) then
				self:OpenRemotePasswordPrompt(ply, entrance, d)
				return
			end
			self:StartRemoteTeleport(ply, entrance, d)
			return
		end

		if (IsValid(d)) then
			if (self:DestNeedsExtraPassword(entrance, d)) then
				net.Start("ixTeleDoor_PasswordOpen")
					net.WriteEntity(entrance)
					net.WriteEntity(d)
					net.WriteBool(true)
					net.WriteString(d.ixTeleDoorID or "")
				net.Send(ply)
				return
			end
			self:StartTeleport(ply, entrance, d)
			return
		end
	end

	net.Start("ixTeleDoor_TravelOpen")
		net.WriteEntity(entrance)
		net.WriteTable(self:SanitizeDestListForNet(entrance, merged))
	net.Send(ply)
end

function PLUGIN:IsDebugDoorTestArmed(ply)
	if (!IsValid(ply)) then return false end

	local untilTime = tonumber(ply.ixTeleDoorDebugLoopUntil) or 0
	if (untilTime <= CurTime()) then
		ply.ixTeleDoorDebugLoopUntil = nil
		return false
	end

	return true
end

function PLUGIN:PlayerDisconnected(ply)
	self:DisarmDebugDoorTest(ply)
end

function PLUGIN:ArmDebugDoorTest(ply, seconds)
	if (!IsValid(ply)) then return false end

	seconds = math.Clamp(tonumber(seconds) or 60, 5, 300)
	ply.ixTeleDoorDebugLoopUntil = CurTime() + seconds
	return true, seconds
end

function PLUGIN:DisarmDebugDoorTest(ply)
	if (!IsValid(ply)) then return end
	ply.ixTeleDoorDebugLoopUntil = nil
end

-- One-shot: consume arm and run full ISL travel against THIS door on THIS node.
function PLUGIN:TryConsumeDebugDoorTest(ply, ent)
	if (!self:IsDebugDoorTestArmed(ply)) then
		return false
	end

	-- Consume immediately so a failed attempt cannot leave the player permanently looped.
	self:DisarmDebugDoorTest(ply)

	if (!IsValid(ent) or ent:GetClass() ~= TELEDOOR.CLASS) then
		return true
	end

	local isl = ISL()
	local tag = isl and isl.GetLocalTag and isl:GetLocalTag() or ""
	local doorID = tostring(ent.ixTeleDoorID or "")

	if (!isl or tag == "" or doorID == "") then
		ply:Notify("Debug door test aborted (missing ISL tag or door id).")
		return true
	end

	local host, port = "", 0
	if (isl.GetConnectEndpoint) then
		host, port = isl:GetConnectEndpoint()
	end

	local exits = self:BuildRemoteExitList(doorID)
	if (#exits == 0) then
		ply:Notify("Debug door test aborted (door has no exit pose).")
		return true
	end

	-- Door password is verified by clear-check on the destination path; supply live password for self-loop.
	local password = tostring(ent.TelePassword or "")

	ply:Notify("Debug door test: full ISL loop to this node / door " .. doorID .. "…")

	self:StartRemoteTeleport(ply, ent, {
		id = "remote:" .. tag .. ":" .. doorID,
		remoteTag = tag,
		remoteDoorID = doorID,
		name = (ent:GetTDName() or "TeleDoor") .. " [DEBUG SELF]",
		desc = ent:GetTDDesc() or "",
		hasPassword = password != "",
		accessible = true,
		accessMsg = "",
		exits = exits,
		map = game.GetMap(),
		connectHost = host,
		connectPort = port,
		isRemote = true,
		isDebugSelfLoop = true
	}, password)

	return true
end

function PLUGIN:InternalUseAfterUnlock(ply, ent)
	local char = ply:GetCharacter()
	if (!char) then return end

	-- Armed debug only — normal E-use never self-loops just because SERV-C allows same-tag routing.
	if (self:TryConsumeDebugDoorTest(ply, ent)) then
		return
	end

	local isl = ISL()
	local network = ent:GetTDNetwork()
	local excludeID = tostring(ent.ixTeleDoorID or "")

	if (isl and isl.BeginTeleDoorNetworkLookup and isl:GetLocalTag() ~= "") then
		isl:BeginTeleDoorNetworkLookup(network, excludeID, function(result)
			if (!IsValid(ply) or !IsValid(ent)) then return end
			self:OpenTravelMenuMerged(ply, ent, istable(result) and result.doors or {})
		end)
		return
	end

	self:OpenTravelMenuMerged(ply, ent, {})
end

function PLUGIN:OpenRemotePasswordPrompt(ply, entrance, remoteDest)
	if (!IsValid(ply) or !IsValid(entrance) or !istable(remoteDest)) then return end

	net.Start("ixTeleDoor_PasswordOpen")
		net.WriteEntity(entrance)
		net.WriteEntity(entrance)
		net.WriteBool(true)
		net.WriteString(tostring(remoteDest.id or ""))
	net.Send(ply)
end

function PLUGIN:StartRemoteTeleport(ply, entrance, remoteDest, password)
	if (!IsValid(ply) or !IsValid(entrance) or !istable(remoteDest)) then return end
	if (!self:InUseRange(ply, entrance)) then return end
	if (!entrance:GetTDAccessible()) then return end

	local char = ply:GetCharacter()
	if (!char) then return end

	local isl = ISL()
	if (!isl or isl:GetLocalTag() == "") then
		ply:Notify("Inter-server travel is unavailable (no ISL tag).")
		return
	end

	local targetTag = tostring(remoteDest.remoteTag or "")
	local doorID = tostring(remoteDest.remoteDoorID or "")
	local exits = istable(remoteDest.exits) and remoteDest.exits or {}
	password = tostring(password or "")

	if (targetTag == "" or doorID == "") then
		ply:Notify("Invalid remote destination.")
		return
	end

	if (!remoteDest.accessible) then
		ply:Notify(remoteDest.accessMsg ~= "" and remoteDest.accessMsg or "That destination is not available.")
		return
	end

	if (remoteDest.hasPassword and password == "") then
		self:OpenRemotePasswordPrompt(ply, entrance, remoteDest)
		return
	end

	ply:Notify("Checking destination availability…")

	isl:BeginTravelSpawnClearCheck(targetTag, doorID, exits, function(clearResult)
		if (!IsValid(ply)) then return end

		if (!clearResult or clearResult.clear != true) then
			local reason = tostring(clearResult and clearResult.reason or "")
			if (reason == "bad_password") then
				ply:Notify("Wrong password.")
			elseif (reason == "unavailable") then
				ply:Notify("That destination is not available.")
			elseif (reason == "target_offline" or reason == "timeout") then
				ply:Notify("Destination node is not responding.")
			else
				ply:Notify("All exits at that destination are blocked right now.")
			end
			return
		end

		local useExits = istable(clearResult.exits) and #clearResult.exits > 0 and clearResult.exits or exits
		if (#useExits == 0) then
			ply:Notify("Destination reported no usable exits.")
			return
		end

		-- Snapshot before mutating so a failed handoff never blanks last-pos / locationKey.
		local rollbackSnapshot = {
			locationKey = isl.GetCharacterLocationKey and isl:GetCharacterLocationKey(char) or "",
			pos = char:GetData("pos"),
			posValid = char:GetData("posValid"),
			islTravelArrival = char:GetData("islTravelArrival"),
			islSkipLastPos = char:GetData("islSkipLastPos")
		}

		local function rollbackTravel()
			if (!char) then return end

			if (isl.SetCharacterLocationKey) then
				local restoreKey = rollbackSnapshot.locationKey
				if (restoreKey == nil or restoreKey == "") then
					restoreKey = isl:GetLocalTag()
				end
				isl:SetCharacterLocationKey(char, restoreKey, true)
			end

			char:SetData("islTravelArrival", rollbackSnapshot.islTravelArrival, true)
			char:SetData("islSkipLastPos", rollbackSnapshot.islSkipLastPos, true)
			char:SetData("pos", rollbackSnapshot.pos, true)
			char:SetData("posValid", rollbackSnapshot.posValid, true)
			char.ixISLBlockPosSave = nil
			char:Save()
		end

		-- Stamp locationKey + arrival payload into the shared DB before the client reconnects.
		if (isl.SetCharacterLocationKey) then
			isl:SetCharacterLocationKey(char, targetTag, true)
		end

		char:SetData("islTravelArrival", {
			fromTag = isl:GetLocalTag(),
			doorID = doorID,
			map = remoteDest.map or "",
			exits = useExits,
			requestId = tostring(clearResult.requestId or "")
		}, true)
		char:SetData("islSkipLastPos", true, true)
		char:SetData("pos", nil, true)
		char:SetData("posValid", nil, true)
		-- Block Spawn Saver from writing this node's live coords over the travel stamp.
		char.ixISLBlockPosSave = true

		local function afterSave()
			char.ixISLBlockPosSave = nil
			if (!IsValid(ply)) then return end

			isl:BeginTravelHandoff({
				targetTag = targetTag,
				steamid64 = ply:SteamID64(),
				charID = tostring(char:GetID()),
				doorID = doorID,
				map = remoteDest.map or game.GetMap(),
				exits = useExits
			}, function(ack)
				if (!IsValid(ply)) then return end

				if (!ack or ack.ok == false) then
					ply:Notify("Destination node rejected the transfer (" .. tostring(ack and ack.reason or "nack") .. ").")
					rollbackTravel()
					return
				end

				local host = isstring(ack.connectHost) and ack.connectHost or remoteDest.connectHost
				local port = tonumber(ack.connectPort) or tonumber(remoteDest.connectPort) or 0
				local password = isstring(ack.connectPassword) and ack.connectPassword or ""

				if (!host or host == "" or port <= 0) then
					ply:Notify("Destination did not provide a complete connect address (IP/port).")
					rollbackTravel()
					return
				end

				ply:Notify("Transferring to " .. targetTag .. "…")
				if (!isl:TellClientConnect(ply, host, port, password)) then
					ply:Notify("Failed to start the client connect.")
					rollbackTravel()
				end
			end)
		end

		if (char.Save) then
			char:Save(afterSave)
		else
			afterSave()
		end
	end, password)
end

function PLUGIN:HandleTravelPick(client, entrance, destId)
	if (!IsValid(entrance) or entrance:GetClass() ~= TELEDOOR.CLASS) then return end
	if (!entrance:GetTDAccessible()) then return end
	if (!self:InUseRange(client, entrance)) then return end

	local char = client:GetCharacter()
	if (!char or (entrance.TelePassword and entrance.TelePassword ~= "" and not (entrance.TeleSessions and entrance.TeleSessions[char:GetID()]))) then
		return
	end

	if (isstring(destId) and string.StartWith(destId, "remote:")) then
		local parts = string.Explode(":", destId)
		local tag = parts[2] or ""
		local doorID = table.concat(parts, ":", 3)
		local isl = ISL()

		if (!isl or !isl.BeginTeleDoorNetworkLookup) then
			client:Notify("Inter-server travel is unavailable.")
			return
		end

		isl:BeginTeleDoorNetworkLookup(entrance:GetTDNetwork(), tostring(entrance.ixTeleDoorID or ""), function(result)
			if (!IsValid(client) or !IsValid(entrance)) then return end

			local found
			for _, row in ipairs(istable(result) and result.doors or {}) do
				if (tostring(row.tag or "") == tag and tostring(row.id or "") == doorID) then
					found = formatRemoteDest(row)
					break
				end
			end

			if (!found) then
				client:Notify("That remote destination is no longer available.")
				return
			end

			if (found.hasPassword) then
				self:OpenRemotePasswordPrompt(client, entrance, found)
				return
			end

			self:StartRemoteTeleport(client, entrance, found)
		end)
		return
	end

	local dest = self:FindByTeleId(destId)
	if (!IsValid(dest)) then return end
	if (dest:GetTDNetwork() ~= entrance:GetTDNetwork()) then return end
	if (dest:GetTDHidden()) then return end
	if (!dest:GetTDAccessible()) then
		local msg = dest:TD_GetAccessMsg()
		if (msg and msg ~= "") then client:Notify(msg) else client:Notify("That destination is not available.") end
		return
	end
	if (self:DestNeedsExtraPassword(entrance, dest)) then
		net.Start("ixTeleDoor_PasswordOpen")
			net.WriteEntity(entrance)
			net.WriteEntity(dest)
			net.WriteBool(true)
			net.WriteString(dest.ixTeleDoorID or "")
		net.Send(client)
		return
	end
	self:StartTeleport(client, entrance, dest)
end
