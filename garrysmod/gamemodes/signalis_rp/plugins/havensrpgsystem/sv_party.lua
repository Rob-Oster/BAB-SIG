if (!SERVER) then return end

local rpg = ix.haven.rpg

util.AddNetworkString("ixSf2ePartySync")
util.AddNetworkString("ixSf2ePartyRequest")
util.AddNetworkString("ixSf2ePartyRespond")
util.AddNetworkString("ixSf2ePartyAction")
util.AddNetworkString("ixSf2ePartyVitals")

-- Legacy ix.data key; only read once to migrate file-based parties into the DB.
local PARTY_DATA_KEY = "sf2e_player_parties"
local PARTY_TABLE = "ix_sf2e_parties"

-- Player parties persist in `ix_sf2e_parties` (MySQL/SQLite via the Helix mysql
-- wrapper, so they are shared across servers on the same database). Members also
-- store the party slug + 16-char code on their character data, which lives in
-- ix_characters and persists per-character across servers.
rpg.parties = rpg.parties or {}
rpg.partyRequests = rpg.partyRequests or {} -- [leaderSteam] = { {id, fromSteam, fromCharId, fromName, partyId, expires}, ... }
rpg._sf2ePartiesLoaded = rpg._sf2ePartiesLoaded or false

local function dbReady()
	return mysql ~= nil and (!mysql.IsConnected or mysql:IsConnected())
end

local function ensurePartyTable(done)
	local finish = done or function() end

	if (!dbReady()) then
		finish(false)
		return
	end

	local q = mysql:Create(PARTY_TABLE)
		q:Create("party_code", "VARCHAR(16) NOT NULL")
		q:Create("data_json", "MEDIUMTEXT NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("party_code")
	q:Execute()

	finish(true)
end

--- Upsert one party row keyed by its unique code.
local function persistPartyRow(party, callback)
	if (!istable(party) or !isstring(party.code) or party.code == "" or !dbReady()) then
		if (callback) then callback(false) end
		return
	end

	local payload = util.TableToJSON(party) or "{}"
	local now = os.time()

	local function doInsert(done)
		local q = mysql:Insert(PARTY_TABLE)
			q:Insert("party_code", party.code)
			q:Insert("data_json", payload)
			q:Insert("updated_at", now)
			q:Callback(function()
				if (done) then done(true) end
			end)
		q:Execute()
	end

	local function doUpdate(done)
		local upd = mysql:Update(PARTY_TABLE)
			upd:Update("data_json", payload)
			upd:Update("updated_at", now)
			upd:Where("party_code", party.code)
			upd:Callback(function()
				if (done) then done(true) end
			end)
		upd:Execute()
	end

	local check = mysql:Select(PARTY_TABLE)
		check:Select("party_code")
		check:Where("party_code", party.code)
		check:Limit(1)
		check:Callback(function(result)
			if (istable(result) and result[1]) then
				doUpdate(callback)
			else
				doInsert(callback)
			end
		end)
	check:Execute()
end

local function deletePartyRow(code)
	code = rpg.party.NormalizeCode(code)

	if (code == "" or !dbReady()) then
		return
	end

	local q = mysql:Delete(PARTY_TABLE)
		q:Where("party_code", code)
		q:Execute()
end

--- JSON object keys decode as strings; member rows are keyed by numeric char id.
local function normalizePartyMembers(party)
	if (!istable(party) or !istable(party.members)) then
		return
	end

	local fixed = {}

	for key, row in pairs(party.members) do
		fixed[tonumber(key) or key] = row
	end

	party.members = fixed
end

local CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789" -- no 0/O/1/I/L ambiguity

math.randomseed(os.time() + math.floor(SysTime() * 1000))

local function findPartyByCode(raw)
	local code = rpg.party.NormalizeCode(raw)

	if (#code != rpg.PARTY_CODE_LEN) then
		return nil
	end

	for _, party in pairs(rpg.parties) do
		if (istable(party) and rpg.party.NormalizeCode(party.code) == code) then
			return party
		end
	end
end

local function generatePartyCode()
	for _ = 1, 200 do
		local chars = {}

		for i = 1, rpg.PARTY_CODE_LEN do
			local idx = math.random(1, #CODE_ALPHABET)
			chars[i] = string.sub(CODE_ALPHABET, idx, idx)
		end

		local candidate = table.concat(chars)

		if (!findPartyByCode(candidate)) then
			return candidate
		end
	end

	return nil
end

local function assignMissingCodes()
	for _, party in pairs(rpg.parties) do
		if (!istable(party)) then continue end

		if (!isstring(party.code) or party.code == "") then
			party.code = generatePartyCode()
		end
	end
end

--- One-time import of parties stored in the legacy per-server ix.data file.
local function loadLegacyParties()
	if (!ix or !ix.data or !ix.data.Get) then
		return {}
	end

	local stored = ix.data.Get(PARTY_DATA_KEY, {}, true, true, true)
	local migrated = {}

	if (!istable(stored)) then
		return migrated
	end

	for slug, party in pairs(stored) do
		if (istable(party)) then
			party.id = party.id or slug
			party.privacy = rpg.party.NormalizePrivacy(party.privacy)
			normalizePartyMembers(party)
			migrated[party.id] = party
		end
	end

	return migrated
end

local function loadPartiesFromDB()
	ensurePartyTable(function(ok)
		if (!ok) then
			-- No database: fall back to the legacy file so parties still work locally.
			rpg.parties = loadLegacyParties()
			assignMissingCodes()
			rpg._sf2ePartiesLoaded = true

			return
		end

		local q = mysql:Select(PARTY_TABLE)
			q:Select("party_code")
			q:Select("data_json")
			q:Callback(function(result)
				local loaded = {}

				if (istable(result)) then
					for _, row in ipairs(result) do
						local raw = row.data_json
						local data

						if (isstring(raw) and raw != "") then
							local ok, decoded = pcall(util.JSONToTable, raw)
							data = ok and decoded or nil
						end

						if (istable(data)) then
							data.id = data.id or rpg.party.SlugFromRaw(data.displayName or row.party_code)
							data.privacy = rpg.party.NormalizePrivacy(data.privacy)
							normalizePartyMembers(data)
							loaded[data.id] = data
						end
					end
				end

				local migrated = next(loaded) == nil

				-- Migrate legacy file parties only when the DB has none.
				if (migrated) then
					loaded = loadLegacyParties()
				end

				rpg.parties = loaded
				assignMissingCodes()

				if (migrated) then
					for _, party in pairs(rpg.parties) do
						persistPartyRow(party)
					end
				end

				rpg._sf2ePartiesLoaded = true
			end)
		q:Execute()
	end)
end

local partiesBooted = false

local function bootParties()
	if (partiesBooted) then
		return
	end

	partiesBooted = true
	rpg._sf2ePartiesLoaded = false
	loadPartiesFromDB()
end

hook.Add("DatabaseConnected", "ixSf2ePartyDb", bootParties)

-- DatabaseConnected can fire before this plugin's hooks exist (or after lua_refresh).
hook.Add("InitializedPlugins", "ixSf2ePartyDbInit", function()
	if (dbReady()) then
		bootParties()
	end
end)

hook.Add("InitPostEntity", "ixSf2ePartyDbPost", function()
	if (dbReady()) then
		bootParties()
	end
end)

--- Recompute and persist every party link stored on a character. A character
--- may belong to several parties; DATA_PARTY_CODES holds all of their codes,
--- DATA_ACTIVE_PARTY holds the active one, and the legacy single-party fields
--- mirror the first code for backward compatibility.
local function persistCharParty(character)
	if (!character) then
		return
	end

	local charId = character:GetID()
	local codes = {}

	if (charId) then
		for _, party in pairs(rpg.parties) do
			if (istable(party) and istable(party.members) and party.members[charId] and party.code) then
				codes[#codes + 1] = party.code
			end
		end

		table.sort(codes)
	end

	if (rpg.DATA_PARTY_CODES) then
		character:SetData(rpg.DATA_PARTY_CODES, #codes > 0 and codes or nil)
	end

	local first = codes[1] and findPartyByCode(codes[1]) or nil

	if (istable(first)) then
		character:SetData(rpg.DATA_PARTY_ID, first.id)

		if (rpg.DATA_PARTY_CODE) then
			character:SetData(rpg.DATA_PARTY_CODE, first.code)
		end
	else
		character:SetData(rpg.DATA_PARTY_ID, nil)

		if (rpg.DATA_PARTY_CODE) then
			character:SetData(rpg.DATA_PARTY_CODE, nil)
		end
	end
end

local function charIdOf(ply)
	local character = IsValid(ply) and ply:GetCharacter()

	return character and character:GetID() or nil
end

local function displayName(ply)
	local character = IsValid(ply) and ply:GetCharacter()

	if (character) then
		return character:GetName()
	end

	return IsValid(ply) and ply:Name() or "Unknown"
end

local function findPartyByCharId(charId)
	charId = tonumber(charId)

	if (!charId) then
		return nil
	end

	for id, party in pairs(rpg.parties) do
		if (istable(party) and istable(party.members) and party.members[charId]) then
			return party, id
		end
	end
end

local function findPartyById(partyId)
	partyId = rpg.party.SlugFromRaw(partyId)

	if (partyId == "") then
		return nil
	end

	return rpg.parties[partyId]
end

local function syncParty(party)
	if (!istable(party)) then
		return
	end

	local doc = rpg.party.SyncDoc and rpg.party.SyncDoc(party) or nil
	local root, leafMap

	if (rpg.party.SyncHashes) then
		root, leafMap = rpg.party.SyncHashes(party)
	end

	local payload = {
		id = party.id,
		code = party.code,
		doc = doc,
		hash = root,
		leafHashes = leafMap,
		displayName = party.displayName or party.id,
		privacy = rpg.party.NormalizePrivacy and rpg.party.NormalizePrivacy(party.privacy) or party.privacy,
		leaderCharId = party.leaderCharId,
		leaderName = party.leaderName,
		members = {}
	}

	for charId, row in pairs(party.members or {}) do
		payload.members[#payload.members + 1] = {
			charId = charId,
			name = row.name,
			steamid = row.steamid,
			role = rpg.party.MemberRole and rpg.party.MemberRole(party, charId) or "member",
			isLeader = charId == party.leaderCharId
		}
	end

	table.sort(payload.members, function(a, b)
		if (a.isLeader != b.isLeader) then
			return a.isLeader
		end

		return tostring(a.name) < tostring(b.name)
	end)

	for charId, _ in pairs(party.members or {}) do
		for _, other in ipairs(player.GetAll()) do
			if (charIdOf(other) == charId) then
				net.Start("ixSf2ePartySync")
					net.WriteBool(true)
					net.WriteTable(payload)
				net.Send(other)
			end
		end
	end
end

local function clearPartyClient(ply)
	if (!IsValid(ply)) then
		return
	end

	net.Start("ixSf2ePartySync")
		net.WriteBool(false)
	net.Send(ply)
end

local pushPartyStateFor -- defined below; used by removeMember

local function removeMember(party, charId, notifyPly)
	if (!istable(party) or !istable(party.members)) then
		return
	end

	charId = tonumber(charId)
	party.members[charId] = nil

	if (IsValid(notifyPly) and ix.log and ix.log.Add) then
		ix.log.Add(notifyPly, "sf2eParty", "member removed",
			tostring(party.displayName or party.id or party.code or "?"))
	end

	if (IsValid(notifyPly)) then
		persistCharParty(notifyPly:GetCharacter())
		pushPartyStateFor(notifyPly)
	end

	local remaining = 0

	for _ in pairs(party.members) do
		remaining = remaining + 1
	end

	if (remaining <= 0) then
		rpg.parties[party.id] = nil
		deletePartyRow(party.code)

		return
	end

	if (party.leaderCharId == charId) then
		local newLeaderChar, newLeaderRow

		for id, row in pairs(party.members) do
			newLeaderChar = id
			newLeaderRow = row
			break
		end

		party.leaderCharId = newLeaderChar
		party.leaderSteam = newLeaderRow and newLeaderRow.steamid
		party.leaderName = newLeaderRow and newLeaderRow.name or "Leader"
	end

	syncParty(party)
	persistPartyRow(party)
end

--- All parties the player's character belongs to, sorted by code for
--- deterministic "first party" fallbacks.
function rpg.party.GetPlayerParties(ply)
	local charId = charIdOf(ply)
	local list = {}

	if (!charId) then
		return list
	end

	for _, party in pairs(rpg.parties) do
		if (istable(party) and istable(party.members) and party.members[charId]) then
			list[#list + 1] = party
		end
	end

	table.sort(list, function(a, b)
		return tostring(a.code or a.id) < tostring(b.code or b.id)
	end)

	return list
end

--- The player's active party: the one matching their stored/session active
--- code, falling back to the first membership.
function rpg.party.GetPlayerParty(ply)
	local list = rpg.party.GetPlayerParties(ply)

	if (#list == 0) then
		return nil
	end

	local want = IsValid(ply) and ply._sf2eActivePartyCode or nil

	for _, party in ipairs(list) do
		if (party.code == want) then
			return party
		end
	end

	return list[1]
end

util.AddNetworkString("ixSf2ePartyActive")

local function sendActiveCode(ply, code)
	if (!IsValid(ply)) then
		return
	end

	net.Start("ixSf2ePartyActive")
		net.WriteString(code or "")
	net.Send(ply)
end

--- Push the player's current active party state (or clear them) after a
--- membership/active change.
pushPartyStateFor = function(ply)
	if (!IsValid(ply)) then
		return
	end

	local party = rpg.party.GetPlayerParty(ply)

	if (istable(party)) then
		ply._sf2eActivePartyCode = party.code
		syncParty(party)
		sendActiveCode(ply, party.code)
	else
		ply._sf2eActivePartyCode = nil
		clearPartyClient(ply)
	end
end

function rpg.party.GetOnlineMembers(party)
	local list = {}

	if (!istable(party) or !istable(party.members)) then
		return list
	end

	for charId, _ in pairs(party.members) do
		for _, ply in ipairs(player.GetAll()) do
			if (charIdOf(ply) == charId) then
				list[#list + 1] = ply
			end
		end
	end

	return list
end

--- Companions that should enter combat with `ent` (players or CENTs).
function rpg.party.CollectCombatCompanions(ent, opts)
	opts = opts or {}
	local list = {}

	if (!IsValid(ent)) then
		return list
	end

	if (opts.solo == true or rpg.party.ShouldSoloEngage(opts.attacker or ent, opts.target or ent, opts)) then
		return list
	end

	if (ent:IsPlayer()) then
		local party = rpg.party.GetPlayerParty(ent)

		for _, other in ipairs(rpg.party.GetOnlineMembers(party)) do
			if (other != ent and IsValid(other) and other:Alive()) then
				list[#list + 1] = other
			end
		end
	elseif (ent:GetClass() == "ix_haven_cent") then
		for _, other in ipairs(rpg.party.GetCentCompanions(ent)) do
			list[#list + 1] = other
		end
	end

	return list
end

local function allegianceFor(ent)
	if (IsValid(ent) and ent:IsPlayer()) then
		local character = ent:GetCharacter()

		if (character and rpg.GetAllegiance) then
			return rpg.GetAllegiance(character)
		end

		return rpg.DEFAULT_ALLEGIANCE_PLAYER
	end

	if (IsValid(ent) and ent.GetCombatSheet) then
		local sheet = ent:GetCombatSheet()

		if (istable(sheet) and sheet.allegiance) then
			return sheet.allegiance
		end
	end

	if (IsValid(ent) and ent.GetAllegiance) then
		return ent:GetAllegiance()
	end

	return rpg.DEFAULT_ALLEGIANCE_CENT
end

function rpg.combat.JoinEncounter(enc, ent, alleg)
	if (!enc or !IsValid(ent)) then
		return false
	end

	local existing = enc.combatants[ent:EntIndex()]

	if (existing and existing.left != true) then
		return true
	end

	-- Rejoining after Leave Combat: clear the stale left row so AddCombatant replaces it cleanly.
	if (existing and existing.left == true) then
		enc.combatants[ent:EntIndex()] = nil
	end

	alleg = alleg or allegianceFor(ent)
	rpg.combat.AddCombatant(enc, ent, alleg)

	if (ent:IsPlayer()) then
		ent:SetNWBool("ixSf2eInCombat", true)
		ent:SetNWInt("ixSf2eCombatId", enc.id)

		local character = ent:GetCharacter()

		if (character) then
			character:SetData("sf2e_combat_id", enc.id)
		end
	elseif (ent.SetCombatId) then
		ent:SetCombatId(enc.id)
	end

	return true
end

function rpg.party.PullCompanionsIntoEncounter(enc, sourceEnt, opts)
	if (!enc or !IsValid(sourceEnt)) then
		return 0
	end

	opts = opts or {}
	local added = 0

	for _, ally in ipairs(rpg.party.CollectCombatCompanions(sourceEnt, opts)) do
		if (rpg.combat.JoinEncounter(enc, ally, allegianceFor(ally))) then
			added = added + 1
		end
	end

	return added
end

local function createPlayerParty(ply, rawName)
	local partyId = rpg.party.SlugFromRaw(rawName)
	local partyDisplayName = rpg.party.DisplayNameFromRaw(rawName)
	local charId = charIdOf(ply)

	if (!rpg.party.IsValidId(partyId) or !charId or partyDisplayName == "") then
		return false, "Invalid party name."
	end

	if (rpg.party.IsCentOwnedId(partyId)) then
		return false, "That party id belongs to CENTs."
	end

	if (findPartyById(partyId) or findPartyByCode(rawName)) then
		return false, "exists"
	end

	local code = generatePartyCode()

	if (!code) then
		return false, "Could not allocate a unique party id. Try again."
	end

	local party = {
		id = partyId,
		code = code,
		displayName = partyDisplayName,
		privacy = rpg.PARTY_DEFAULT_PRIVACY or "restricted",
		kind = "player",
		leaderCharId = charId,
		leaderSteam = ply:SteamID64() or tostring(ply:SteamID()),
		leaderName = displayName(ply),
		members = {
			[charId] = {
				name = displayName(ply),
				steamid = ply:SteamID64() or tostring(ply:SteamID())
			}
		},
		created = CurTime()
	}

	rpg.parties[partyId] = party
	persistCharParty(ply:GetCharacter())

	-- A freshly created party becomes the creator's active party.
	ply._sf2eActivePartyCode = party.code

	if (rpg.DATA_ACTIVE_PARTY) then
		ply:GetCharacter():SetData(rpg.DATA_ACTIVE_PARTY, party.code)
	end

	syncParty(party)
	sendActiveCode(ply, party.code)
	persistPartyRow(party)

	return true, party
end

--- Queue a join request against a party. Notifies every online member who can
--- approve it (leader + officers). Requests are keyed by party id.
local function queueJoinRequest(party, fromPly)
	if (!istable(party) or !party.id or !IsValid(fromPly)) then
		return false
	end

	local fromSteam = fromPly:SteamID64() or tostring(fromPly:SteamID())
	local fromChar = charIdOf(fromPly)
	local queue = rpg.partyRequests[party.id] or {}

	rpg.partyRequests[party.id] = queue

	-- Replace duplicate pending from same character.
	for i = #queue, 1, -1 do
		local row = queue[i]

		if (row.fromCharId == fromChar or row.fromSteam == fromSteam) then
			table.remove(queue, i)
		end
	end

	local reqId = tostring(fromSteam) .. "_" .. tostring(math.floor(CurTime() * 1000))

	queue[#queue + 1] = {
		id = reqId,
		fromSteam = fromSteam,
		fromCharId = fromChar,
		fromName = displayName(fromPly),
		partyId = party.id,
		expires = CurTime() + 120
	}

	local label = party.displayName or party.id
	local notified = 0

	for charId, _ in pairs(party.members or {}) do
		if (rpg.party.MemberRank and rpg.party.MemberRank(party, charId) >= 2) then
			for _, other in ipairs(player.GetAll()) do
				if (charIdOf(other) == charId) then
					other:EmitSound("buttons/button15.wav", 60, 100, 0.45)

					net.Start("ixSf2ePartyRequest")
						net.WriteString(reqId)
						net.WriteString(displayName(fromPly))
						net.WriteString(label)
					net.Send(other)

					notified = notified + 1
					break
				end
			end
		end
	end

	return notified > 0
end

function rpg.party.TryCreateOrJoin(ply, rawId)
	if (!IsValid(ply)) then
		return false, "bad"
	end

	if (!rpg._sf2ePartiesLoaded) then
		return false, "Parties are still loading. Try again in a moment."
	end

	local partyId = rpg.party.SlugFromRaw(rawId)

	if (!rpg.party.IsValidId(partyId)) then
		return false, "Use /party <name> (letters, numbers, spaces)."
	end

	if (rpg.party.IsCentOwnedId(partyId)) then
		return false, "That party id belongs to CENTs."
	end

	-- Names join by slug; the 16-char party code also resolves to the party.
	local existing = findPartyById(partyId) or findPartyByCode(rawId)

	if (!existing) then
		local ok, partyOrErr = createPlayerParty(ply, rawId)

		if (!ok) then
			return false, partyOrErr
		end

		return true, "Created party '" .. partyOrErr.displayName .. "' (ID: "
			.. rpg.party.FormatCode(partyOrErr.code) .. "). You are the leader."
	end

	local charId = charIdOf(ply)

	if (existing.members[charId]) then
		return false, "You are already in that party."
	end

	if (!queueJoinRequest(existing, ply)) then
		return false, "No party officer is online to approve your request."
	end

	return true, "Join request sent to the " .. (existing.displayName or existing.id) .. " officers."
end

--- Leave a specific party (by code) or the active party when no code is given.
function rpg.party.Leave(ply, code)
	local charId = charIdOf(ply)
	local party

	code = rpg.party.NormalizeCode(code or "")

	if (code != "") then
		local candidate = findPartyByCode(code)

		if (istable(candidate) and candidate.members[charId]) then
			party = candidate
		end
	else
		party = rpg.party.GetPlayerParty(ply)
	end

	if (!party or !charId or !party.members[charId]) then
		pushPartyStateFor(ply)

		return false, "You are not in that party."
	end

	removeMember(party, charId, ply)

	return true, "Left party '" .. (party.displayName or party.id) .. "'."
end

function rpg.party.Kick(actor, targetName)
	local party = rpg.party.GetPlayerParty(actor)
	local actorChar = charIdOf(actor)
	local actorRank = rpg.party.MemberRank and rpg.party.MemberRank(party, actorChar) or 0

	if (!party or actorRank < 2) then
		return false, "Only officers and the leader can kick."
	end

	targetName = string.Trim(tostring(targetName or ""))

	if (targetName == "") then
		return false, "Usage: /party kick <name>"
	end

	local targetChar, targetPly

	for charId, row in pairs(party.members) do
		if (charId != actorChar and string.find(string.lower(row.name or ""), string.lower(targetName), 1, true)) then
			targetChar = charId

			for _, other in ipairs(player.GetAll()) do
				if (charIdOf(other) == charId) then
					targetPly = other
					break
				end
			end

			break
		end
	end

	if (!targetChar) then
		return false, "No matching party member."
	end

	local targetRank = rpg.party.MemberRank and rpg.party.MemberRank(party, targetChar) or 0

	if (targetRank >= actorRank) then
		return false, "You cannot kick them."
	end

	removeMember(party, targetChar, targetPly)

	if (IsValid(targetPly)) then
		targetPly:Notify("You were removed from party '" .. party.id .. "'.")
	end

	return true, "Removed from party."
end

net.Receive("ixSf2ePartyRespond", function(_, ply)
	if (!IsValid(ply)) then
		return
	end

	local reqId = net.ReadString()
	local accept = net.ReadBool()

	-- Requests are queued per party; the responder must be an eligible member
	-- (leader or officer) of that party.
	local req, reqQueue, reqIndex, reqParty

	for partyId, queue in pairs(rpg.partyRequests) do
		if (istable(queue)) then
			for i, row in ipairs(queue) do
				if (row.id == reqId) then
					req = row
					reqQueue = queue
					reqIndex = i
					reqParty = findPartyById(partyId)
					break
				end
			end
		end

		if (req) then
			break
		end
	end

	if (!req or !reqQueue) then
		return
	end

	local myChar = charIdOf(ply)

	if (!reqParty or !myChar or (rpg.party.MemberRank and rpg.party.MemberRank(reqParty, myChar) < 2)) then
		return
	end

	if (req.expires and req.expires < CurTime()) then
		table.remove(reqQueue, reqIndex)

		return
	end

	table.remove(reqQueue, reqIndex)

	local party = reqParty
	local fromPly

	for _, other in ipairs(player.GetAll()) do
		if ((other:SteamID64() or tostring(other:SteamID())) == req.fromSteam) then
			fromPly = other
			break
		end
	end

	if (!accept) then
		if (IsValid(fromPly)) then
			fromPly:Notify(displayName(ply) .. " declined your party request.")
		end

		return
	end

	if (!istable(party)) then
		if (IsValid(fromPly)) then
			fromPly:Notify("That party no longer exists.")
		end

		return
	end

	if (!IsValid(fromPly) or !fromPly:GetCharacter()) then
		return
	end

	local fromChar = charIdOf(fromPly)

	if (istable(party.members[fromChar])) then
		fromPly:Notify("You are already in that party.")

		return
	end

	if (rpg.party.IsCentOwnedId(party.id)) then
		ply:Notify("That party id now belongs to CENTs.")

		return
	end

	local hadParties = #rpg.party.GetPlayerParties(fromPly) > 0

	party.members[fromChar] = {
		name = displayName(fromPly),
		steamid = fromPly:SteamID64() or tostring(fromPly:SteamID())
	}

	if (ix.log and ix.log.Add) then
		ix.log.Add(fromPly, "sf2eParty", "joined",
			tostring(party.displayName or party.id or party.code or "?"))
	end

	persistCharParty(fromPly:GetCharacter())
	syncParty(party)
	persistPartyRow(party)

	-- First party becomes active; otherwise keep the existing active party.
	if (!hadParties) then
		fromPly._sf2eActivePartyCode = party.code

		if (rpg.DATA_ACTIVE_PARTY) then
			fromPly:GetCharacter():SetData(rpg.DATA_ACTIVE_PARTY, party.code)
		end

		sendActiveCode(fromPly, party.code)
	end

	fromPly:Notify("Joined party '" .. (party.displayName or party.id) .. "'.")
	ply:Notify(displayName(fromPly) .. " joined your party.")
end)

--[[--------------------------------------------------------------------------
	Party UI backend: manage actions, finder, hash-delta sync, chunked blobs.
---------------------------------------------------------------------------]]

util.AddNetworkString("ixSf2ePartyBlob")
util.AddNetworkString("ixSf2ePartyFinderQuery")
util.AddNetworkString("ixSf2ePartyJoin")
util.AddNetworkString("ixSf2ePartySyncRequest")
util.AddNetworkString("ixSf2ePartyOpenUI")

local BLOB_CHUNK_SIZE = 24000

--- Send one logical blob to a client as compressed, chunked net pieces.
--- The blob is a table with a `kind` field the client dispatches on.
local function sendPartyBlob(ply, tbl)
	if (!IsValid(ply) or !istable(tbl)) then
		return
	end

	local json = util.TableToJSON(tbl) or "{}"
	local compressed = util.Compress(json)

	if (!isstring(compressed) or compressed == "") then
		return
	end

	local total = math.max(1, math.ceil(#compressed / BLOB_CHUNK_SIZE))

	for i = 1, total do
		local startAt = (i - 1) * BLOB_CHUNK_SIZE + 1
		local piece = string.sub(compressed, startAt, math.min(#compressed, startAt + BLOB_CHUNK_SIZE - 1))
		local index = i

		timer.Simple((index - 1) * 0.03, function()
			if (!IsValid(ply)) then
				return
			end

			net.Start("ixSf2ePartyBlob")
				net.WriteUInt(index, 8)
				net.WriteUInt(total, 8)
				net.WriteUInt(#piece, 16)
				net.WriteData(piece, #piece)
			net.Send(ply)
		end)
	end
end

local function findMemberPly(party, charId)
	charId = tonumber(charId)

	if (!charId) then
		return nil
	end

	for _, other in ipairs(player.GetAll()) do
		if (charIdOf(other) == charId) then
			return other
		end
	end
end

local function rankOf(ply, party)
	return rpg.party.MemberRank and rpg.party.MemberRank(party, charIdOf(ply)) or 0
end

--- Resolve which party a manage action targets: an explicit code (the party
--- being viewed in the UI) or the player's active party.
local function resolveManagedParty(ply, code)
	local myChar = charIdOf(ply)

	if (!myChar) then
		return nil
	end

	code = rpg.party.NormalizeCode(code or "")

	if (code != "") then
		local candidate = findPartyByCode(code)

		if (istable(candidate) and istable(candidate.members[myChar])) then
			return candidate
		end

		return nil
	end

	return rpg.party.GetPlayerParty(ply)
end

--- Manage actions from the party UI. Returns ok, message.
local function manageParty(ply, action, arg, partyCode)
	local party = resolveManagedParty(ply, partyCode)
	local myChar = charIdOf(ply)
	local myRank = rankOf(ply, party)

	if (!party or !myChar) then
		return false, "You are not in a party."
	end

	if (action == "kick") then
		local targetChar = tonumber(arg)

		if (!targetChar or targetChar == myChar or !istable(party.members[targetChar])) then
			return false, "Invalid member."
		end

		local targetRank = rpg.party.MemberRank(party, targetChar)

		if (myRank < 2 or targetRank >= myRank) then
			return false, "You cannot kick them."
		end

		local targetPly = findMemberPly(party, targetChar)

		removeMember(party, targetChar, targetPly)

		if (IsValid(targetPly)) then
			targetPly:Notify("You were removed from party '" .. (party.displayName or party.id) .. "'.")
		end

		return true, "Removed from party."
	elseif (action == "officer" or action == "demote") then
		if (myRank < 3) then
			return false, "Only the leader can change ranks."
		end

		local targetChar = tonumber(arg)
		local row = targetChar and party.members[targetChar]

		if (!istable(row)) then
			return false, "Invalid member."
		end

		if (action == "officer") then
			if (rpg.party.MemberRank(party, targetChar) != 1) then
				return false, "Only regular members can be made officers."
			end

			row.role = "officer"
		else
			if (rpg.party.MemberRank(party, targetChar) != 2) then
				return false, "Only officers can be demoted."
			end

			row.role = nil
		end
	elseif (action == "setleader") then
		if (myRank < 3) then
			return false, "Only the leader can transfer leadership."
		end

		local targetChar = tonumber(arg)

		if (!targetChar or !istable(party.members[targetChar])) then
			return false, "Invalid member."
		end

		local oldRow = party.members[myChar]

		if (istable(oldRow)) then
			oldRow.role = nil
		end

		party.leaderCharId = targetChar
		party.leaderSteam = party.members[targetChar].steamid
		party.leaderName = party.members[targetChar].name or "Leader"
	elseif (action == "setprivacy") then
		if (myRank < 2) then
			return false, "Only officers and the leader can change privacy."
		end

		local privacy = rpg.party.NormalizePrivacy(arg)
		party.privacy = privacy

		persistPartyRow(party)
		syncParty(party)

		return true, "Party privacy set to " .. (rpg.PARTY_PRIVACY_LABEL and rpg.PARTY_PRIVACY_LABEL[privacy] or privacy) .. "."
	elseif (action == "invite") then
		if (myRank < 2) then
			return false, "Only officers and the leader can invite."
		end

		arg = string.Trim(tostring(arg or ""))

		if (arg == "") then
			return false, "Usage: invite <player name>"
		end

		local target

		for _, other in ipairs(player.GetAll()) do
			if (other ~= ply and string.find(string.lower(other:Name()), string.lower(arg), 1, true)) then
				target = other
				break
			end
		end

		if (!IsValid(target) or !target:GetCharacter()) then
			return false, "No online player matching that name."
		end

		if (istable(party.members[charIdOf(target)])) then
			return false, displayName(target) .. " is already in this party."
		end

		if (!queueJoinRequest(party, target)) then
			return false, "Could not deliver the invite."
		end

		return true, "Invite sent to " .. displayName(target) .. "."
	else
		return false, "Unknown action."
	end

	persistPartyRow(party)
	syncParty(party)

	return true, "Done."
end

--- Switch the player's active party (drives HUD vitals, combat companions,
--- and which roster /party leave acts on).
local function setActiveParty(ply, code)
	local charId = charIdOf(ply)
	local party = code and code != "" and findPartyByCode(code) or nil

	if (!party or !charId or !istable(party.members[charId])) then
		return false, "You are not in that party."
	end

	ply._sf2eActivePartyCode = party.code

	if (rpg.DATA_ACTIVE_PARTY) then
		ply:GetCharacter():SetData(rpg.DATA_ACTIVE_PARTY, party.code)
	end

	syncParty(party)
	sendActiveCode(ply, party.code)

	return true, "Active party set to '" .. (party.displayName or party.id) .. "'."
end

-- Per-player throttles so clients cannot force excessive party traffic.
local finderQueryAt = {}
local syncRequestAt = {}
local FINDER_QUERY_INTERVAL = 0.75
local SYNC_REQUEST_INTERVAL = 0.4

--- Build the Party Finder result set for a search string.
local function buildFinderResults(search)
	search = string.lower(string.Trim(tostring(search or "")))
	local results = {}

	for _, party in pairs(rpg.parties) do
		if (istable(party)) then
			local privacy = rpg.party.NormalizePrivacy(party.privacy)

			if (privacy != "private") then
				local online = rpg.party.GetOnlineMembers(party)

				if (#online > 0) then
					local name = string.lower(tostring(party.displayName or party.id or ""))
					local code = rpg.party.NormalizeCode(party.code)

					if (search == "" or string.find(name, search, 1, true) or string.find(code, search, 1, true)) then
						local row = {
							code = party.code,
							name = party.displayName or party.id,
							privacy = privacy
						}

						if (privacy == "open") then
							local names = {}

							for _, memberPly in ipairs(online) do
								names[#names + 1] = displayName(memberPly)
							end

							table.sort(names)
							row.members = names
							row.memberCount = #names
						end

						results[#results + 1] = row
					end
				end
			end
		end
	end

	table.sort(results, function(a, b)
		return tostring(a.name) < tostring(b.name)
	end)

	return results
end

net.Receive("ixSf2ePartyFinderQuery", function(_, ply)
	if (!IsValid(ply) or !rpg._sf2ePartiesLoaded) then
		return
	end

	local now = CurTime()

	if ((finderQueryAt[ply] or 0) + FINDER_QUERY_INTERVAL > now) then
		return
	end

	finderQueryAt[ply] = now

	local search = net.ReadString() or ""

	sendPartyBlob(ply, {
		v = 1,
		kind = "finder",
		search = search,
		results = buildFinderResults(search)
	})
end)

net.Receive("ixSf2ePartyJoin", function(_, ply)
	if (!IsValid(ply)) then
		return
	end

	local target = net.ReadString() or ""
	local ok, msg = rpg.party.TryCreateOrJoin(ply, target)

	if (msg) then
		ply:Notify(msg)
	end
end)

--- Hash-delta sync: client sends its cached leaf hashes per party; the server
--- replies with only changed leaves (or a full doc when there is no cache).
net.Receive("ixSf2ePartySyncRequest", function(_, ply)
	if (!IsValid(ply) or !rpg._sf2ePartiesLoaded) then
		return
	end

	local now = CurTime()

	if ((syncRequestAt[ply] or 0) + SYNC_REQUEST_INTERVAL > now) then
		return
	end

	syncRequestAt[ply] = now

	local manifest = net.ReadTable() or {}
	local myChar = charIdOf(ply)
	local updates = {}

	for _, party in pairs(rpg.parties) do
		if (istable(party) and myChar and istable(party.members[myChar])) then
			local root, leafMap = rpg.party.SyncHashes(party)
			local cached = manifest and manifest[party.code]
			local update = {
				code = party.code,
				id = party.id,
				root = root,
				leaves = leafMap
			}

			if (!istable(cached)) then
				update.full = rpg.party.SyncDoc(party)
			elseif (tostring(cached.root or "") == tostring(root)) then
				update.unchanged = true
			else
				local cachedLeaves = istable(cached.leaves) and cached.leaves or {}
				local scalarsChanged = cachedLeaves.s ~= leafMap.s
				local members = {}
				local removed = {}

				for uid, hash in pairs(leafMap) do
					if (tostring(cachedLeaves[uid] or "") != tostring(hash)) then
						if (uid == "s") then
							scalarsChanged = true
						elseif (string.sub(uid, 1, 2) == "m:") then
							local charId = tonumber(string.sub(uid, 3))
							local row = charId and party.members[charId]

							if (istable(row)) then
								members[charId] = {
									name = row.name,
									steamid = row.steamid,
									role = rpg.party.MemberRole(party, charId) == "officer" and "officer" or "member"
								}
							end
						end
					end
				end

				for uid, _ in pairs(cachedLeaves) do
					if (leafMap[uid] == nil and string.sub(uid, 1, 2) == "m:") then
						local charId = tonumber(string.sub(uid, 3))

						if (charId) then
							removed[#removed + 1] = charId
						end
					end
				end

				if (scalarsChanged) then
					local doc = rpg.party.SyncDoc(party)
					update.scalars = {
						displayName = doc.displayName,
						privacy = doc.privacy,
						leaderCharId = doc.leaderCharId,
						leaderName = doc.leaderName
					}
				end

				update.members = members
				update.removed = removed
			end

			updates[#updates + 1] = update
		end
	end

	-- Tell the client to drop cached docs for parties it is no longer in.
	local memberCodes = {}

	for _, party in pairs(rpg.parties) do
		if (istable(party) and party.code and myChar and istable(party.members[myChar])) then
			memberCodes[party.code] = true
		end
	end

	for code, _ in pairs(manifest or {}) do
		if (!memberCodes[code]) then
			updates[#updates + 1] = {code = code, gone = true}
		end
	end

	if (#updates > 0) then
		sendPartyBlob(ply, {
			v = 1,
			kind = "parties",
			updates = updates
		})
	end
end)

net.Receive("ixSf2ePartyAction", function(_, ply)
	if (!IsValid(ply)) then
		return
	end

	local action = string.lower(net.ReadString() or "")
	local arg = net.ReadString() or ""
	local partyCode = net.ReadString() or ""

	if (action == "leave") then
		local ok, msg = rpg.party.Leave(ply, partyCode ~= "" and partyCode or nil)

		if (msg) then
			ply:Notify(msg)
		end
	elseif (action == "refresh") then
		pushPartyStateFor(ply)
	elseif (action == "setactive") then
		local ok, msg = setActiveParty(ply, arg ~= "" and arg or partyCode)

		if (msg) then
			ply:Notify(msg)
		end
	elseif (action == "create") then
		local ok, msg = rpg.party.TryCreateOrJoin(ply, arg)

		if (msg) then
			ply:Notify(msg)
		end
	elseif (action == "invite") then
		local ok, msg = manageParty(ply, "invite", arg, partyCode)

		if (msg) then
			ply:Notify(msg)
		end
	else
		local ok, msg = manageParty(ply, action, arg, partyCode)

		if (msg) then
			ply:Notify(msg)
		end
	end
end)

local function attachCharacterToParty(ply, character, attempts)
	attempts = (attempts or 0) + 1

	if (!IsValid(ply) or !character or !rpg.DATA_PARTY_ID) then
		clearPartyClient(ply)

		return
	end

	-- Party roster loads asynchronously from the DB; retry briefly until it is ready.
	if (!rpg._sf2ePartiesLoaded) then
		if (attempts < 60) then
			timer.Simple(0.5, function()
				if (IsValid(ply) and ply:GetCharacter() == character) then
					attachCharacterToParty(ply, character, attempts)
				end
			end)
		else
			clearPartyClient(ply)
		end

		return
	end

	local charId = character:GetID()

	-- The roster is authoritative: gather every party this character actually
	-- belongs to. Stale character data pointing at parties the character left
	-- or was kicked from (possibly on another server) is ignored and cleared.
	local memberParties = {}

	for _, party in pairs(rpg.parties) do
		if (istable(party) and istable(party.members) and party.members[charId]) then
			memberParties[#memberParties + 1] = party
		end
	end

	table.sort(memberParties, function(a, b)
		return tostring(a.code or a.id) < tostring(b.code or b.id)
	end)

	if (#memberParties == 0) then
		persistCharParty(character)
		clearPartyClient(ply)

		return
	end

	for _, party in ipairs(memberParties) do
		party.members[charId] = {
			name = displayName(ply),
			steamid = ply:SteamID64() or tostring(ply:SteamID())
		}

		persistPartyRow(party)
	end

	persistCharParty(character)

	-- Restore the stored active party, falling back to the first membership.
	local wantActive = rpg.DATA_ACTIVE_PARTY
		and rpg.party.NormalizeCode(character:GetData(rpg.DATA_ACTIVE_PARTY, "")) or ""
	local activeParty

	for _, party in ipairs(memberParties) do
		if (party.code == wantActive) then
			activeParty = party
			break
		end
	end

	activeParty = activeParty or memberParties[1]
	ply._sf2eActivePartyCode = activeParty.code

	if (rpg.DATA_ACTIVE_PARTY) then
		character:SetData(rpg.DATA_ACTIVE_PARTY, activeParty.code)
	end

	for _, party in ipairs(memberParties) do
		syncParty(party)
	end

	sendActiveCode(ply, activeParty.code)
end

hook.Add("PlayerLoadedCharacter", "ixSf2ePartyRestore", function(ply, character)
	timer.Simple(0.2, function()
		if (!IsValid(ply) or ply:GetCharacter() != character) then
			return
		end

		attachCharacterToParty(ply, character)
	end)
end)

hook.Add("PlayerDisconnected", "ixSf2ePartyClear", function(ply)
	-- Party membership persists across sessions/restarts; only pending join
	-- requests are dropped. Offline members stay on the roster.
	local steam = IsValid(ply) and (ply:SteamID64() or tostring(ply:SteamID())) or nil

	if (steam) then
		for _, queue in pairs(rpg.partyRequests) do
			if (istable(queue)) then
				for i = #queue, 1, -1 do
					if (queue[i].fromSteam == steam) then
						table.remove(queue, i)
					end
				end
			end
		end
	end
end)

local function vitalsForPlayer(ply, party)
	local char = ply:GetCharacter()
	local charId = char and char:GetID()

	if (!char or !charId or !istable(party.members[charId])) then
		return nil
	end

	local maxHp = rpg.GetMaxHitPoints and rpg.GetMaxHitPoints(char) or ply:GetMaxHealth()
	local speedFeet = rpg.GetSpeedFeet and rpg.GetSpeedFeet(char) or 25
	local speedLeft = speedFeet

	if (ply:GetNWBool("ixSf2eInCombat", false)) then
		speedLeft = math.max(0, tonumber(ply:GetNW2Float("ixSf2eSpeedRem", speedFeet)) or 0)
	end

	return {
		charId = charId,
		name = char:GetName(),
		hp = math.max(0, ply:Health()),
		maxHp = math.max(1, maxHp),
		ac = rpg.GetArmorClass and rpg.GetArmorClass(char) or 10,
		speedFeet = speedFeet,
		speedRemaining = speedLeft,
		tempHp = math.max(0, rpg.GetTempHp and rpg.GetTempHp(char) or 0),
		online = true,
		isLeader = charId == party.leaderCharId
	}
end

--[[--------------------------------------------------------------------------
	Offline vitals snapshots.

	Current HP and remaining speed are runtime combat state and are NOT
	derivable from character data, so every online member periodically writes a
	snapshot into their character data (ix_characters.data JSON). Offline
	members' snapshots are read back from the loaded character object when
	available, or fetched from the database (cached) otherwise — this works on
	SQLite and shared MySQL alike.
---------------------------------------------------------------------------]]

local offlineSnapCache = {}
local OFFLINE_SNAP_TTL = 30

local function writeVitalsSnapshot(ply, vitals)
	local char = IsValid(ply) and ply:GetCharacter()

	if (!char or !char.SetData or !rpg.DATA_VITALS_SNAPSHOT) then
		return
	end

	local snap = {
		hp = vitals.hp,
		maxHp = vitals.maxHp,
		ac = vitals.ac,
		speedFeet = vitals.speedFeet,
		speedRemaining = vitals.speedRemaining,
		tempHp = vitals.tempHp
	}
	local last = char._sf2eVitalsSnap

	if (istable(last)
		and last.hp == snap.hp and last.maxHp == snap.maxHp and last.ac == snap.ac
		and last.speedFeet == snap.speedFeet and last.speedRemaining == snap.speedRemaining
		and last.tempHp == snap.tempHp) then
		return
	end

	char._sf2eVitalsSnap = snap
	char:SetData(rpg.DATA_VITALS_SNAPSHOT, snap)
end

--- Last-known vitals for an offline character, or nil while the DB fetch is
--- still in flight (the next 1s vitals tick picks it up).
local function offlineVitalsSnapshot(charId)
	charId = tonumber(charId)

	if (!charId or !rpg.DATA_VITALS_SNAPSHOT) then
		return nil
	end

	-- Loaded character objects persist in ix.char.loaded after disconnect.
	local character = ix.char and ix.char.loaded and ix.char.loaded[charId]

	if (istable(character) and character.GetData) then
		local snap = character:GetData(rpg.DATA_VITALS_SNAPSHOT)

		if (istable(snap)) then
			return snap
		end
	end

	local cached = offlineSnapCache[charId]

	if (istable(cached) and !cached.pending and CurTime() - (cached.at or 0) < OFFLINE_SNAP_TTL) then
		return cached.data
	end

	if (!istable(cached) or cached.pending or CurTime() - (cached.at or 0) >= OFFLINE_SNAP_TTL) then
		offlineSnapCache[charId] = {at = CurTime(), pending = true}

		local query = mysql:Select("ix_characters")
		query:Select("data")
		query:Where("id", charId)
		query:Callback(function(result)
			local snap
			local row = istable(result) and result[1]

			if (row and isstring(row.data) and row.data != "") then
				local ok, decoded = pcall(util.JSONToTable, row.data)

				if (ok and istable(decoded)) then
					local stored = decoded[rpg.DATA_VITALS_SNAPSHOT]

					if (istable(stored)) then
						snap = stored
					end
				end
			end

			offlineSnapCache[charId] = {at = CurTime(), data = snap}
		end)
		query:Execute()
	end

	return nil
end

local function syncPartyVitals(party)
	if (!istable(party)) then
		return
	end

	local rows = {}

	for charId, row in pairs(party.members or {}) do
		local online = false
		local vitals
		local onlinePly

		for _, ply in ipairs(player.GetAll()) do
			if (charIdOf(ply) == charId) then
				online = true
				vitals = vitalsForPlayer(ply, party)
				onlinePly = ply

				break
			end
		end

		if (online and vitals) then
			writeVitalsSnapshot(onlinePly, vitals)

			-- Members who have a different party set active show as "Inactive"
			-- to viewers of this party (their vitals stay hidden).
			local activeParty = rpg.party.GetPlayerParty(onlinePly)
			vitals.activeCode = activeParty and activeParty.code or nil
		elseif (!vitals) then
			local snap = offlineVitalsSnapshot(charId)

			vitals = {
				charId = charId,
				name = row.name or "?",
				online = false,
				isLeader = charId == party.leaderCharId,
				hp = snap and snap.hp,
				maxHp = snap and snap.maxHp,
				ac = snap and snap.ac,
				speedFeet = snap and snap.speedFeet,
				speedRemaining = snap and snap.speedRemaining,
				tempHp = snap and snap.tempHp
			}
		end

		rows[#rows + 1] = vitals
	end

	for charId, _ in pairs(party.members or {}) do
		for _, ply in ipairs(player.GetAll()) do
			if (charIdOf(ply) == charId) then
				net.Start("ixSf2ePartyVitals")
					net.WriteString(party.code or "")
					net.WriteTable(rows)
				net.Send(ply)
			end
		end
	end
end

timer.Create("ixSf2ePartyVitals", 1, 0, function()
	for _, party in pairs(rpg.parties or {}) do
		syncPartyVitals(party)
	end
end)
