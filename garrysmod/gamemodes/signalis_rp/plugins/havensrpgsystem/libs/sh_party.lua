-- SF2e party helpers (shared). Player parties persist via ix.data + per-character party id.
-- CENT party IDs live on the entity (NW2 + ExtraData) and persist with presets.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.party = rpg.party or {}
rpg.PARTY_ID_MAX = 32
rpg.PARTY_CODE_LEN = 16

--- Normalize a typed party code for lookup: uppercase alphanumerics only.
function rpg.party.NormalizeCode(raw)
	if (raw == nil) then
		return ""
	end

	local code = string.upper(tostring(raw))
	code = string.gsub(code, "[^%w]", "")

	return code
end

--- Display form of a party code: XXXX-XXXX-XXXX-XXXX.
function rpg.party.FormatCode(code)
	code = rpg.party.NormalizeCode(code)

	if (#code != rpg.PARTY_CODE_LEN) then
		return code
	end

	return string.sub(code, 1, 4) .. "-" .. string.sub(code, 5, 8) .. "-"
		.. string.sub(code, 9, 12) .. "-" .. string.sub(code, 13, 16)
end

--- Normalize a typed party id (CENT / legacy). Empty string = invalid.
function rpg.party.NormalizeId(raw)
	if (raw == nil) then
		return ""
	end

	local id = string.lower(string.Trim(tostring(raw)))
	id = string.gsub(id, "%s+", "_")
	id = string.gsub(id, "[^%w_%-]", "")

	if (#id > rpg.PARTY_ID_MAX) then
		id = string.sub(id, 1, rpg.PARTY_ID_MAX)
	end

	return id
end

--- Display name for player parties (spaces allowed).
function rpg.party.DisplayNameFromRaw(raw)
	if (raw == nil) then
		return ""
	end

	local name = string.Trim(tostring(raw))
	name = string.gsub(name, "%s+", " ")

	if (#name > rpg.PARTY_ID_MAX) then
		name = string.sub(name, 1, rpg.PARTY_ID_MAX)
	end

	return name
end

--- Storage slug for player parties (unique key; spaces → underscores).
function rpg.party.SlugFromRaw(raw)
	if (raw == nil) then
		return ""
	end

	local slug = string.lower(rpg.party.DisplayNameFromRaw(raw))
	slug = string.gsub(slug, "%s", "_")
	slug = string.gsub(slug, "[^%w_%-]", "")

	if (#slug > rpg.PARTY_ID_MAX) then
		slug = string.sub(slug, 1, rpg.PARTY_ID_MAX)
	end

	return slug
end

function rpg.party.IsValidId(id)
	local slug = rpg.party.SlugFromRaw(id)

	return slug != "" and #slug >= 1
end

--- Hookable: return true to skip pulling companions when this pair enters combat.
--- Not wired to gameplay yet beyond StartBetween opts.solo / this hook.
function rpg.party.ShouldSoloEngage(attacker, target, context)
	local override = hook.Run("Sf2ePartySoloEngage", attacker, target, context or {})

	if (override == true) then
		return true
	end

	return false
end

function rpg.party.GetCentPartyId(ent)
	if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
		return ""
	end

	if (ent.GetPartyId) then
		return rpg.party.NormalizeId(ent:GetPartyId())
	end

	local nw = ent.GetNW2String and ent:GetNW2String("ixCentPartyId", "") or ""

	return rpg.party.NormalizeId(nw)
end

function rpg.party.SetCentPartyId(ent, partyId)
	if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
		return false
	end

	partyId = rpg.party.NormalizeId(partyId)

	if (ent.SetPartyId) then
		ent:SetPartyId(partyId)
	elseif (ent.SetNW2String) then
		ent:SetNW2String("ixCentPartyId", partyId)
	end

	ent.ExtraData = istable(ent.ExtraData) and ent.ExtraData or {}
	ent.ExtraData.partyId = partyId

	return true
end

--- Any living CENT currently using this party id (blocks player party creation/join).
function rpg.party.IsCentOwnedId(partyId)
	partyId = rpg.party.NormalizeId(partyId)

	if (partyId == "") then
		return false
	end

	for _, ent in ipairs(ents.FindByClass("ix_haven_cent")) do
		if (IsValid(ent) and !(rpg.IsCentDead and rpg.IsCentDead(ent)) and rpg.party.GetCentPartyId(ent) == partyId) then
			return true, ent
		end
	end

	return false
end

--- Living CENT companions sharing a party id (excludes self).
function rpg.party.GetCentCompanions(ent)
	local list = {}
	local partyId = rpg.party.GetCentPartyId(ent)

	if (partyId == "" or !IsValid(ent)) then
		return list
	end

	for _, other in ipairs(ents.FindByClass("ix_haven_cent")) do
		if (IsValid(other) and other != ent and !(rpg.IsCentDead and rpg.IsCentDead(other))
			and rpg.party.GetCentPartyId(other) == partyId) then
			list[#list + 1] = other
		end
	end

	return list
end

--[[--------------------------------------------------------------------------
	Party privacy + roles + sync hashing (shared).

	Privacy:
	  private    - never appears in Party Finder.
	  restricted - appears in finder, but roster and size are hidden.
	  open       - appears in finder with roster and size (requires an online member).

	Ranks: leader (3) > officer (2) > member (1). Officers cannot kick or
	moderate the leader or other officers, but can kick members and invite.
---------------------------------------------------------------------------]]

rpg.PARTY_PRIVACY = {"private", "restricted", "open"}
rpg.PARTY_PRIVACY_LABEL = {
	private = "Private",
	restricted = "Restricted",
	open = "Open"
}
rpg.PARTY_DEFAULT_PRIVACY = "restricted"

function rpg.party.NormalizePrivacy(raw)
	local p = string.lower(tostring(raw or ""))

	for _, valid in ipairs(rpg.PARTY_PRIVACY) do
		if (p == valid) then
			return valid
		end
	end

	return rpg.PARTY_DEFAULT_PRIVACY
end

--- Effective rank of a character in a party: 3 leader, 2 officer, 1 member, 0 none.
function rpg.party.MemberRank(party, charId)
	if (!istable(party) or !istable(party.members)) then
		return 0
	end

	charId = tonumber(charId)

	if (!charId) then
		return 0
	end

	if (party.leaderCharId == charId) then
		return 3
	end

	local row = party.members[charId]

	if (!istable(row)) then
		return 0
	end

	return row.role == "officer" and 2 or 1
end

--- Role label for sync payloads / UI: "leader" | "officer" | "member".
function rpg.party.MemberRole(party, charId)
	local rank = rpg.party.MemberRank(party, charId)

	if (rank >= 3) then
		return "leader"
	elseif (rank == 2) then
		return "officer"
	end

	return "member"
end

--[[--------------------------------------------------------------------------
	Canonical hashing for party sync (Merkle-style leaf diffing, same approach
	as the ItemForge cache: key-sorted encoding + util.CRC).
---------------------------------------------------------------------------]]

local function canon(value)
	local kind = type(value)

	if (kind == "table") then
		local keys = {}

		for k in pairs(value) do
			keys[#keys + 1] = k
		end

		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)

		local parts = {}

		for _, key in ipairs(keys) do
			parts[#parts + 1] = canon(key) .. "=" .. canon(value[key])
		end

		return "{" .. table.concat(parts, ",") .. "}"
	end

	if (kind == "string") then
		return string.format("%q", value)
	end

	return tostring(value)
end

function rpg.party.HashValue(value)
	return util.CRC(canon(value))
end

--- Canonical sync document for a player party. This is what gets hashed,
--- cached client-side, and sent as `full` when the client has no cache.
function rpg.party.SyncDoc(party)
	local doc = {
		id = party.id,
		code = party.code,
		displayName = party.displayName or party.id,
		privacy = rpg.party.NormalizePrivacy(party.privacy),
		leaderCharId = party.leaderCharId,
		leaderName = party.leaderName,
		members = {}
	}

	for charId, row in pairs(party.members or {}) do
		charId = tonumber(charId) or charId

		doc.members[charId] = {
			name = row.name,
			steamid = row.steamid,
			role = rpg.party.MemberRole(party, charId) == "officer" and "officer" or "member"
		}
	end

	return doc
end

local PARTY_HASH_FANOUT = 8

--- Merkle root + leaf hash map for a party's sync doc.
--- Leaves: "s" = scalars, "m:<charId>" = one per member.
--- Returns root (string CRC), leafMap ({uid = hash}), leafList (sorted).
function rpg.party.SyncHashes(party)
	local doc = rpg.party.SyncDoc(party)
	local leafMap = {}
	local leafList = {}

	local scalars = {
		id = doc.id,
		code = doc.code,
		displayName = doc.displayName,
		privacy = doc.privacy,
		leaderCharId = doc.leaderCharId,
		leaderName = doc.leaderName
	}

	leafMap.s = rpg.party.HashValue(scalars)
	leafList[#leafList + 1] = {uid = "s", hash = leafMap.s}

	for charId, row in pairs(doc.members) do
		local uid = "m:" .. tostring(charId)
		local hash = rpg.party.HashValue(row)

		leafMap[uid] = hash
		leafList[#leafList + 1] = {uid = uid, hash = hash}
	end

	table.sort(leafList, function(a, b)
		return a.uid < b.uid
	end)

	local level = {}

	for i = 1, #leafList do
		level[i] = util.CRC(leafList[i].uid .. ":" .. tostring(leafList[i].hash))
	end

	while (#level > 1) do
		local nextLevel = {}

		for i = 1, #level, PARTY_HASH_FANOUT do
			local parts = {}

			for j = i, math.min(#level, i + PARTY_HASH_FANOUT - 1) do
				parts[#parts + 1] = level[j]
			end

			nextLevel[#nextLevel + 1] = util.CRC(table.concat(parts, "|"))
		end

		level = nextLevel
	end

	return level[1] or util.CRC("empty"), leafMap, leafList
end
