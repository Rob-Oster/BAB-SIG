--[[
	National Personnel Database — always-on shared store (MySQL/SQLite).

	Access from terminals requires BNCD nation uplink (dnsNation / uplink).
	Index rows are light; full profiles load on demand. Search results are chunked.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.npd = ix.cs.npd or {}

util.AddNetworkString("ixCSNpdIndexSync")
util.AddNetworkString("ixCSNpdClearanceChanged")

local PAGE_SIZE = 40
local INDEX_CHUNK = 40

local function BuildCriminalEntry(r, withNotes)
	local tags = ix.cs.npd.DecodeTags(r.tags, r.family)
	local notes = tostring(r.notes or "")
	local tierMin = tonumber(ix.cs.npd.BRAND_TIER_MIN) or -1
	local tierMax = tonumber(ix.cs.npd.BRAND_TIER_MAX) or 4
	local entry = {
		id = r.entry_id,
		tier = math.Clamp(math.floor(tonumber(r.tier) or 0), tierMin, tierMax),
		tags = tags,
		family = tags[1] or tostring(r.family or ""),
		folder = ix.cs.npd.NormalizeFolder(r.folder),
		title = r.title,
		hasNotes = notes != "",
		clearanceLevel = math.max(0, math.floor(tonumber(r.clearance_level) or 0)),
		createdAt = tonumber(r.created_at) or 0,
		createdBy = r.created_by
	}

	-- Notes ship only on expand/edit fetch so fat dossiers stay chunk-friendly.
	if (withNotes) then
		entry.notes = notes
	end

	return entry
end

local function isSQLite()
	return (ix.db and ix.db.config and ix.db.config.adapter or "sqlite") == "sqlite"
end

local function NewId(prefix)
	return (ix.cs.NewID and ix.cs.NewID(prefix)) or (prefix .. string.sub(util.SHA256(tostring(SysTime()) .. math.random()), 1, 12))
end

--- Strip 'nickname' quotes from Helix display names for the Name column.
function ix.cs.npd.CleanName(name)
	name = tostring(name or "")
	name = string.gsub(name, "%s*'[^']*'%s*", " ")
	name = string.gsub(name, "%s+", " ")
	return string.Trim(name)
end

function ix.cs.npd.ExtractNickname(name)
	return string.match(tostring(name or ""), "'([^']+)'") or ""
end

function ix.cs.npd.HasBncdUplink(state)
	if (!istable(state) or !istable(state.net)) then
		return false
	end

	if ((isstring(state.net.dnsNation) and state.net.dnsNation != "")
		or (isstring(state.net.uplink) and state.net.uplink != "")) then
		return true
	end

	local iface = state.net.interfaces and state.net.interfaces[1]

	if (!istable(iface)) then
		return false
	end

	return (isstring(iface.dnsNation) and iface.dnsNation != "")
		or (isstring(iface.uplink) and iface.uplink != "")
end

ix.cs.npd.MAX_CLEARANCE = 6
ix.cs.npd.DATA_CLEARANCE = "npdClearance"
--- Floor clearances for privileged dossier actions (separate from per-dossier edit_level).
ix.cs.npd.SETTINGS_CLEARANCE = 2
--- ENCT-4+: redact access-log actor names. ENCT-4+ also peeks redacted names (styled).
ix.cs.npd.REDACT_CLEARANCE = 4
ix.cs.npd.PEEK_REDACT_CLEARANCE = 4
--- ENCT-5 (Inspektor): delete / admin-lock access log rows.
ix.cs.npd.INSPECTOR_CLEARANCE = 5
--- Skip repeat "view" logs from the same actor on the same dossier within this window.
ix.cs.npd.MUNDANE_VIEW_COOLDOWN = 120
--- Clearance 6 is admin-granted only (CharSetNpdClearance). Hides Unsorted/staff dossiers from players.
ix.cs.npd.DEFAULT_VIEW_LEVEL = 1
ix.cs.npd.DEFAULT_EDIT_LEVEL = 2
ix.cs.npd.STAFF_ACCESS_LEVEL = 6
ix.cs.npd.UNSORTED_FACTION_NAME = "Unsorted"

--- Dossier view gate. Clearance 0 never browses other people (own file only).
-- view_level 0 in the DB is treated as the default: MySQL NOT NULL columns
-- default to 0, which previously made the entire roster world-readable at clr 0.
function ix.cs.npd.EffectiveViewLevel(viewLevel)
	viewLevel = math.floor(tonumber(viewLevel) or ix.cs.npd.DEFAULT_VIEW_LEVEL)

	if (viewLevel < 1) then
		return ix.cs.npd.DEFAULT_VIEW_LEVEL
	end

	return math.Clamp(viewLevel, 1, ix.cs.npd.MAX_CLEARANCE)
end

function ix.cs.npd.EffectiveEditLevel(editLevel)
	editLevel = math.floor(tonumber(editLevel) or ix.cs.npd.DEFAULT_EDIT_LEVEL)

	if (editLevel < 1) then
		return ix.cs.npd.DEFAULT_EDIT_LEVEL
	end

	return math.Clamp(editLevel, 1, ix.cs.npd.MAX_CLEARANCE)
end

function ix.cs.npd.CanBrowseDossier(clearance, viewLevel, isSelf)
	if (isSelf) then
		return true
	end

	clearance = math.floor(tonumber(clearance) or 0)

	-- No Nation clearance → no roster browsing (own dossier is the isSelf path).
	if (clearance < 1) then
		return false
	end

	return clearance >= ix.cs.npd.EffectiveViewLevel(viewLevel)
end

function ix.cs.npd.IsUnsortedFaction(factionRef)
	if (factionRef == nil) then
		return false
	end

	if (isnumber(factionRef)) then
		if (FACTION_UNSORTED != nil and factionRef == FACTION_UNSORTED) then
			return true
		end

		local fac = ix.faction and ix.faction.indices and ix.faction.indices[factionRef]

		return fac and (fac.name == ix.cs.npd.UNSORTED_FACTION_NAME or fac.uniqueID == "unsorted") or false
	end

	if (isstring(factionRef)) then
		return string.lower(factionRef) == "unsorted" or factionRef == ix.cs.npd.UNSORTED_FACTION_NAME
	end

	if (istable(factionRef)) then
		if (factionRef.GetFaction) then
			return ix.cs.npd.IsUnsortedFaction(factionRef:GetFaction())
		end

		return ix.cs.npd.IsUnsortedFaction(factionRef.faction or factionRef.Faction)
	end

	return false
end

--- Default view/edit for a subject (Unsorted / staff-temp → 6).
function ix.cs.npd.DefaultAccessLevels(isUnsorted)
	if (isUnsorted) then
		return ix.cs.npd.STAFF_ACCESS_LEVEL, ix.cs.npd.STAFF_ACCESS_LEVEL
	end

	return ix.cs.npd.DEFAULT_VIEW_LEVEL, ix.cs.npd.DEFAULT_EDIT_LEVEL
end

--- Infer manual flags for dossiers created before viewLevelManual / editLevelManual existed.
local function InferLegacyManualFlags(viewLevel, editLevel, settings)
	settings = istable(settings) and settings or {}
	local v = math.floor(tonumber(viewLevel) or 0)
	local e = math.floor(tonumber(editLevel) or 0)
	local staff = ix.cs.npd.STAFF_ACCESS_LEVEL
	local viewManual, editManual

	-- Pre-flag era: above civilian floors counts as intentional; staff default (6) does not.
	if (settings.viewLevelManual == nil) then
		viewManual = v >= 2 and v != staff
	else
		viewManual = settings.viewLevelManual == true
	end

	if (settings.editLevelManual == nil) then
		editManual = e >= 2 and e != ix.cs.npd.DEFAULT_EDIT_LEVEL and e != staff
	else
		editManual = settings.editLevelManual == true
	end

	return viewManual, editManual
end

--- Character Nation security clearance (0–6). Used by NPD Viewer for view/edit gates.
function ix.cs.npd.GetCharacterClearance(character)
	if (!character) then
		return 0
	end

	return math.Clamp(math.floor(tonumber(character:GetData(ix.cs.npd.DATA_CLEARANCE, 0)) or 0), 0, ix.cs.npd.MAX_CLEARANCE)
end

function ix.cs.npd.SetCharacterClearance(character, level)
	if (!character) then
		return false, "No character."
	end

	level = math.Clamp(math.floor(tonumber(level) or 0), 0, ix.cs.npd.MAX_CLEARANCE)
	character:SetData(ix.cs.npd.DATA_CLEARANCE, level)

	local charId = character.GetID and character:GetID() or 0

	-- Update every CS session signed in as this character's UAID (not "whoever is seated").
	if (ix.cs.machines and ix.cs.machines.ForEachSession) then
		ix.cs.machines.ForEachSession(function(client, session)
			if (!(istable(session.ua) and session.ua.authenticated == true)) then
				return
			end

			if ((tonumber(session.ua.charId) or 0) != charId) then
				return
			end

			session.ua.clearance = level

			if (IsValid(client)) then
				if (ix.cs.machines.SyncSession) then
					ix.cs.machines.SyncSession(client)
				end

				net.Start("ixCSNpdClearanceChanged")
					net.WriteUInt(level, 3)
				net.Send(client)
			end
		end)
	else
		local client = character.GetPlayer and character:GetPlayer() or nil

		if (IsValid(client)) then
			local session = ix.cs.machines and ix.cs.machines.PeekSession and ix.cs.machines.PeekSession(client)

			if (session and istable(session.ua) and session.ua.authenticated == true
				and (tonumber(session.ua.charId) or 0) == charId) then
				session.ua.clearance = level

				if (ix.cs.machines.SyncSession) then
					ix.cs.machines.SyncSession(client)
				end
			end

			net.Start("ixCSNpdClearanceChanged")
				net.WriteUInt(level, 3)
			net.Send(client)
		end
	end

	return true, level
end

--- Clearance for a Helix character id (live sheet, or offline data blob).
function ix.cs.npd.ResolveClearanceForCharId(charId, callback)
	charId = math.floor(tonumber(charId) or 0)
	callback = callback or function() end

	if (charId < 1) then
		callback(0)
		return
	end

	local live = ix.char and ix.char.loaded and ix.char.loaded[charId]

	if (live) then
		callback(ix.cs.npd.GetCharacterClearance(live))
		return
	end

	-- Owner may be offline (another character is seated) — read npdClearance from DB.
	local function fromData(raw)
		local data = raw

		if (isstring(data)) then
			data = util.JSONToTable(data) or {}
		end

		if (!istable(data)) then
			return 0
		end

		return math.Clamp(math.floor(tonumber(data[ix.cs.npd.DATA_CLEARANCE]) or 0), 0, ix.cs.npd.MAX_CLEARANCE)
	end

	if (isSQLite()) then
		local rows = sql.Query("SELECT `data` FROM `ix_characters` WHERE `id` = " .. tonumber(charId) .. " LIMIT 1")
		callback(fromData(rows and rows[1] and rows[1].data))
		return
	end

	if (!mysql) then
		callback(0)
		return
	end

	local q = mysql:Select("ix_characters")
		q:Select("data")
		q:Where("id", charId)
		q:Limit(1)
		q:Callback(function(result)
			callback(fromData(istable(result) and result[1] and result[1].data))
		end)
	q:Execute()
end

--- Operator clearance while using NPD (0–6).
-- Based on the signed-in Universal Account's owning character — never the seated
-- Helix character. Terminals only know UAID identity.
function ix.cs.npd.OperatorClearance(session, client)
	if (!(session and istable(session.ua) and session.ua.authenticated == true)) then
		return 0
	end

	local uaCharId = tonumber(session.ua.charId) or 0
	local live = uaCharId > 0 and ix.char and ix.char.loaded and ix.char.loaded[uaCharId]

	if (live) then
		local level = ix.cs.npd.GetCharacterClearance(live)
		session.ua.clearance = level
		return level
	end

	local level = tonumber(session.ua.clearance)

	if (level != nil) then
		return math.Clamp(math.floor(level), 0, ix.cs.npd.MAX_CLEARANCE)
	end

	return 0
end

--- Gestalt → PKZ label; Replika / Servant (Imperial Replika) → Designation.
function ix.cs.npd.SubjectKindFromAncestry(ancestryId)
	ancestryId = string.lower(tostring(ancestryId or ""))

	if (ancestryId == "gestalt") then
		return "gestalt"
	end

	if (ancestryId == "replika" or ancestryId == "servant") then
		return "replika"
	end

	return "other"
end

function ix.cs.npd.NameFieldLabel(kind)
	if (kind == "gestalt") then
		return "PKZ"
	end

	if (kind == "replika") then
		return "Designation"
	end

	return "Name"
end

local function MirrorIdentityColumns(name, kind)
	name = tostring(name or "")

	if (kind == "gestalt") then
		return name, ""
	end

	if (kind == "replika") then
		return "", name
	end

	return "", ""
end

--- AKA list only — never seed from nickname / Helix quotes (manual entry only).
local function NormalizeAkaList(list)
	local out, seen = {}, {}

	local function push(value)
		value = string.Trim(tostring(value or ""))

		if (value == "") then
			return
		end

		value = string.sub(value, 1, 64)
		local key = string.lower(value)

		if (seen[key]) then
			return
		end

		seen[key] = true
		out[#out + 1] = value
	end

	if (istable(list)) then
		for _, value in ipairs(list) do
			push(value)
		end
	end

	return out
end

local function NicknameIfInAka(nickname, aka)
	nickname = string.Trim(tostring(nickname or ""))

	if (nickname == "" or !istable(aka)) then
		return ""
	end

	local key = string.lower(nickname)

	for _, entry in ipairs(aka) do
		if (string.lower(tostring(entry)) == key) then
			return tostring(entry)
		end
	end

	-- Orphan / auto-extracted nicknames are ignored until set via AKA → SET NICK.
	return ""
end

local function FormatPayCountdown(nextPayUnix)
	nextPayUnix = tonumber(nextPayUnix) or 0

	if (nextPayUnix <= 0) then
		return "Ready"
	end

	local remaining = nextPayUnix - os.time()

	if (remaining <= 0) then
		return "Ready"
	end

	local days = math.floor(remaining / 86400)
	local hours = math.floor((remaining % 86400) / 3600)
	local mins = math.floor((remaining % 3600) / 60)
	local secs = remaining % 60

	return string.format("%d:%02d:%02d:%02d", days, hours, mins, secs)
end

local function FormatWageTimestamp(timestamp)
	timestamp = tonumber(timestamp) or 0

	if (timestamp <= 0) then
		return "Never"
	end

	local wages = ix.plugin and ix.plugin.Get and ix.plugin.Get("havenswages")

	if (wages and wages.FormatTimestamp) then
		return wages:FormatTimestamp(timestamp)
	end

	return os.date("%m/%d/%Y %H:%M", timestamp) or "Never"
end

--- Live (or offline-unavailable) Haven Wages fields for a dossier subject.
local function WageFieldsForCharId(charId)
	charId = tonumber(charId) or 0
	local empty = {
		payPerPeriod = 0,
		payFrequencyDays = nil,
		payFrequency = "—",
		bonusesAwaiting = 0,
		lastPaidUnix = 0,
		lastPaid = "Never",
		nextPayUnix = 0,
		timeUntilNextCheck = "—"
	}

	if (charId < 1) then
		return empty
	end

	local character = ix.char and ix.char.loaded and ix.char.loaded[charId]

	if (!character or !character.GetData) then
		return empty
	end

	local payAmount = math.max(0, math.floor(tonumber(character:GetData("wagePayAmount")) or 0))
	local payRate = tonumber(character:GetData("wagePayRate")) or 0
	local nextBonus = math.max(0, math.floor(tonumber(character:GetData("wageNextBonus")) or 0))
	local lastPaid = tonumber(character:GetData("wageLastPaid")) or 0
	local nextPay = tonumber(character:GetData("wageNextPay")) or 0
	local frequency = "—"

	if (payRate > 0) then
		if (payRate == 1) then
			frequency = "Every 1 day"
		else
			frequency = string.format("Every %s days", tostring(payRate))
		end
	end

	local untilNext = "—"

	if (payAmount > 0 and payRate > 0) then
		untilNext = FormatPayCountdown(nextPay)
	end

	return {
		payPerPeriod = payAmount,
		payFrequencyDays = payRate > 0 and payRate or nil,
		payFrequency = frequency,
		bonusesAwaiting = nextBonus,
		lastPaidUnix = lastPaid,
		lastPaid = FormatWageTimestamp(lastPaid),
		nextPayUnix = nextPay,
		timeUntilNextCheck = untilNext
	}
end

local function AncestryIdFromSource(dataOrCharacter)
	if (istable(dataOrCharacter) and dataOrCharacter.GetData) then
		return dataOrCharacter:GetData("sf2e_ancestry")
	end

	if (istable(dataOrCharacter)) then
		return dataOrCharacter.sf2e_ancestry
	end
end

--- Active UA on this CS session (authenticated).
function ix.cs.npd.SessionUa(session)
	if (session and istable(session.ua) and session.ua.authenticated == true) then
		return session.ua
	end
end

local function RowToIndex(row)
	local basic = util.JSONToTable(row.basic_json or "") or {}
	local aka = NormalizeAkaList(basic.aka)
	-- Only dossier-set nicknames (must appear in AKA). Never expose Helix/F3 nicknames here.
	local nickname = NicknameIfInAka(row.nickname, aka)

	return {
		profileId = row.profile_id,
		charId = tonumber(row.char_id) or 0,
		name = ix.cs.npd.CleanName(row.name),
		nickname = nickname,
		aka = aka,
		pkz = row.pkz or "",
		designation = row.designation or "",
		department = row.department or "",
		payPerPeriod = tonumber(row.pay_period) or 0,
		viewAccessLevel = ix.cs.npd.EffectiveViewLevel(row.view_level),
		editAccessLevel = ix.cs.npd.EffectiveEditLevel(row.edit_level),
		criminalCharges = tonumber(row.charge_count) or 0,
		criminalStrikes = tonumber(row.strike_sum) or 0,
		hidePay = false
	}
end

local function ApplySettingsHidePay(indexRow, settingsJson, opts)
	opts = opts or {}
	local settings = util.JSONToTable(settingsJson or "") or {}

	if (settings.hidePay == true) then
		indexRow.hidePay = true

		-- Payroll clerks still see pay on the roster even when the column is restricted.
		if (opts.canManagePayroll != true) then
			indexRow.payPerPeriod = nil
		end
	end
end

--- Pay-per-period for NPD comes from Haven Wages paycheck amount.
function ix.cs.npd.PayFromWageData(dataOrCharacter)
	local amount

	if (istable(dataOrCharacter) and dataOrCharacter.GetData) then
		amount = dataOrCharacter:GetData("wagePayAmount")
	elseif (istable(dataOrCharacter)) then
		amount = dataOrCharacter.wagePayAmount
	end

	return math.max(0, math.floor(tonumber(amount) or 0))
end

local function WithNpdTables(callback)
	if (ix.cs.storage and ix.cs.storage.WithTables) then
		ix.cs.storage.WithTables(callback)
		return
	end

	if (callback) then callback(false) end
end

--- Whether this character's dossier grants Payroll Management rights.
function ix.cs.npd.LoadCanManagePayroll(charId, callback)
	charId = tonumber(charId) or 0

	if (charId < 1) then
		if (callback) then callback(false) end
		return
	end

	WithNpdTables(function(ok)
		if (!ok) then
			if (callback) then callback(false) end
			return
		end

		local function finish(row)
			local settings = util.JSONToTable((row and row.settings_json) or "") or {}
			if (callback) then callback(settings.canManagePayroll == true) end
		end

		if (isSQLite()) then
			local rows = sql.Query("SELECT `settings_json` FROM `ix_cs_npd_profiles` WHERE `char_id` = " .. tostring(charId) .. " LIMIT 1")
			finish(istable(rows) and rows[1] or nil)
			return
		end

		local q = mysql:Select("ix_cs_npd_profiles")
			q:Select("settings_json")
			q:Where("char_id", charId)
			q:Limit(1)
			q:Callback(function(result)
				finish(istable(result) and result[1] or nil)
			end)
		q:Execute()
	end)
end

--- One-time: lift legacy Settings PKZ/Designation into Name when kind was never stored.
local function ResolveIdentityName(name, kind, pkz, des, basic)
	name = tostring(name or "")
	pkz = string.Trim(tostring(pkz or ""))
	des = string.Trim(tostring(des or ""))
	basic = istable(basic) and basic or {}

	-- Already on the new model — Name is authoritative.
	if (basic.kind == "gestalt" or basic.kind == "replika" or basic.kind == "other") then
		return name
	end

	if (kind == "gestalt" and pkz != "") then
		return pkz
	end

	if (kind == "replika" and des != "") then
		return des
	end

	return name
end

--- Keep pkz/designation mirror columns + subject kind aligned with the Name field.
local function TouchSubjectMeta(profileId, kind, name, callback)
	profileId = tostring(profileId or "")
	kind = tostring(kind or "other")
	name = tostring(name or "")

	local function finish()
		if (callback) then callback(true) end
	end

	if (profileId == "") then
		finish()
		return
	end

	WithNpdTables(function(ok)
		if (!ok) then
			finish()
			return
		end

		local function applyRow(row)
			row = row or {}
			local basic = util.JSONToTable(row.basic_json or "") or {}
			local resolved = ResolveIdentityName(name != "" and name or row.name, kind, row.pkz, row.designation, basic)
			local pkz, des = MirrorIdentityColumns(resolved, kind)
			basic.kind = kind
			basic.aka = NormalizeAkaList(basic.aka)
			basic.occupation = tostring(basic.occupation or "")
			basic.notes = tostring(basic.notes or "")
			local json = util.TableToJSON(basic) or "{}"

			if (isSQLite()) then
				sql.Query(string.format(
					"UPDATE `ix_cs_npd_profiles` SET `name` = %s, `pkz` = %s, `designation` = %s, `basic_json` = %s, `updated_at` = %d WHERE `profile_id` = %s",
					sql.SQLStr(resolved), sql.SQLStr(pkz), sql.SQLStr(des), sql.SQLStr(json),
					os.time(), sql.SQLStr(profileId)
				))
				finish()
				return
			end

			local upd = mysql:Update("ix_cs_npd_profiles")
				upd:Update("name", resolved)
				upd:Update("pkz", pkz)
				upd:Update("designation", des)
				upd:Update("basic_json", json)
				upd:Update("updated_at", os.time())
				upd:Where("profile_id", profileId)
				upd:Callback(finish)
			upd:Execute()
		end

		if (isSQLite()) then
			local rows = sql.Query("SELECT `name`, `pkz`, `designation`, `basic_json` FROM `ix_cs_npd_profiles` WHERE `profile_id` = " .. sql.SQLStr(profileId) .. " LIMIT 1")
			applyRow(rows and rows[1])
			return
		end

		local q = mysql:Select("ix_cs_npd_profiles")
			q:Where("profile_id", profileId)
			q:Limit(1)
			q:Callback(function(result)
				applyRow(istable(result) and result[1])
			end)
		q:Execute()
	end)
end

local function UpsertProfile(charId, name, payPeriod, kind, callback, isUnsorted)
	charId = tonumber(charId) or 0
	name = tostring(name or "Unknown")
	payPeriod = math.max(0, math.floor(tonumber(payPeriod) or 0))
	kind = tostring(kind or "other")
	local pkz, des = MirrorIdentityColumns(name, kind)
	local defView, defEdit = ix.cs.npd.DefaultAccessLevels(isUnsorted == true)

	if (charId <= 0) then
		if (callback) then callback(nil) end
		return
	end

	WithNpdTables(function(ok)
		if (!ok) then
			if (callback) then callback(nil) end
			return
		end

		-- Always Helix mysql (sqlite + mysqloo) — same path as EnsureTables.
		local q = mysql:Select("ix_cs_npd_profiles")
			q:Where("char_id", charId)
			q:Limit(1)
			q:Callback(function(result)
				if (istable(result) and result[1]) then
					local profileId = result[1].profile_id
					local existingName = tostring(result[1].name or name)
					-- Pay sync only. Name / nickname / AKA are dossier-edited (or set on insert).
					local upd = mysql:Update("ix_cs_npd_profiles")
						upd:Update("pay_period", payPeriod)
						upd:Update("updated_at", os.time())
						upd:Where("profile_id", profileId)
						upd:Callback(function()
							TouchSubjectMeta(profileId, kind, existingName, function()
								if (callback) then callback(profileId, RowToIndex(result[1])) end
							end)
						end)
					upd:Execute()
					return
				end

				local profileId = NewId("np")
				local now = os.time()
				local basicJson = util.TableToJSON({
					occupation = "",
					notes = "",
					aka = {},
					kind = kind
				}) or "{}"
				local ins = mysql:Insert("ix_cs_npd_profiles")
					ins:Insert("profile_id", profileId)
					ins:Insert("char_id", charId)
					ins:Insert("name", name)
					ins:Insert("nickname", "")
					ins:Insert("pkz", pkz)
					ins:Insert("designation", des)
					ins:Insert("department", "")
					ins:Insert("pay_period", payPeriod)
					ins:Insert("view_level", defView)
					ins:Insert("edit_level", defEdit)
					ins:Insert("charge_count", 0)
					ins:Insert("strike_sum", 0)
					ins:Insert("settings_json", util.TableToJSON({
						hidePay = false,
						logMundaneAccess = false,
						canManagePayroll = false,
						viewLevelManual = false,
						editLevelManual = false
					}) or "{}")
					ins:Insert("basic_json", basicJson)
					ins:Insert("updated_at", now)
					ins:Callback(function()
						if (callback) then callback(profileId) end
					end)
				ins:Execute()
			end)
		q:Execute()
	end)
end

function ix.cs.npd.EnsureForCharacter(character, callback)
	if (!character) then
		if (callback) then callback(nil) end
		return
	end

	local full = character:GetName() or "Unknown"
	local kind = ix.cs.npd.SubjectKindFromAncestry(AncestryIdFromSource(character))
	UpsertProfile(
		character:GetID(),
		ix.cs.npd.CleanName(full),
		ix.cs.npd.PayFromWageData(character),
		kind,
		callback,
		ix.cs.npd.IsUnsortedFaction(character)
	)
end

--- Sync pay (and name) from a live character after payroll changes.
function ix.cs.npd.SyncPayFromCharacter(character, callback)
	ix.cs.npd.EnsureForCharacter(character, callback)
end

--- Build/update a dossier from a raw ix_characters row (offline-safe).
function ix.cs.npd.EnsureFromDatabaseRow(row, callback)
	if (!istable(row)) then
		if (callback) then callback(nil) end
		return
	end

	local charId = tonumber(row.id or row.char_id) or 0
	local full = tostring(row.name or "Unknown")
	local data = row.data

	if (isstring(data)) then
		data = util.JSONToTable(data) or {}
	elseif (!istable(data)) then
		data = {}
	end

	local kind = ix.cs.npd.SubjectKindFromAncestry(AncestryIdFromSource(data))
	local factionRef = row.faction != nil and row.faction or data.faction
	UpsertProfile(
		charId,
		ix.cs.npd.CleanName(full),
		ix.cs.npd.PayFromWageData(data),
		kind,
		callback,
		ix.cs.npd.IsUnsortedFaction(factionRef)
	)
end

local function NormalizeQueryRows(result)
	local list = {}

	if (!istable(result)) then
		return list
	end

	-- Helix/mysqloo rows are usually sequential; use pairs so sparse/odd shapes still count.
	for _, row in pairs(result) do
		if (istable(row) and (row.id != nil or row.char_id != nil or row.profile_id != nil or row.name != nil)) then
			list[#list + 1] = row
		end
	end

	return list
end

--- Server boot / admin: ensure every Helix character has an NPD row.
--- Uses Helix's `mysql` wrapper (works for both sqlite + mysqloo adapters).
function ix.cs.npd.RebuildAllFromCharacters(callback)
	local schema = Schema and Schema.folder or "helix"
	local created = 0
	local done = false
	local BATCH = 12

	local function finish(ok)
		if (done) then return end
		done = true
		if (callback) then callback(ok != false, created) end
	end

	local function upsertRows(rows)
		rows = rows or {}

		-- Always fold in currently loaded characters (covers filter misses / fresh creates).
		local seen = {}

		for _, row in ipairs(rows) do
			local id = tonumber(row.id or row.char_id) or 0
			if (id > 0) then seen[id] = true end
		end

		for charId, character in pairs(ix.char.loaded or {}) do
			local id = tonumber(charId) or (character.GetID and character:GetID()) or 0

			if (id > 0 and !seen[id] and character.GetName) then
				rows[#rows + 1] = {
					id = id,
					name = character:GetName(),
					data = {
						wagePayAmount = character.GetData and character:GetData("wagePayAmount", 0) or 0
					}
				}
				seen[id] = true
			end
		end

		if (#rows == 0) then
			MsgN("[Haven CS] NPD rebuild: no characters found (schema '" .. tostring(schema) .. "').")
			finish(true)
			return
		end

		local index = 1

		local function nextBatch()
			if (index > #rows) then
				MsgN("[Haven CS] NPD rebuild finished: " .. tostring(created) .. " dossier(s) (schema '" .. tostring(schema) .. "').")
				finish(true)
				return
			end

			local batchEnd = math.min(index + BATCH - 1, #rows)
			local remaining = batchEnd - index + 1

			for i = index, batchEnd do
				local row = rows[i]

				ix.cs.npd.EnsureFromDatabaseRow(row, function()
					created = created + 1
					remaining = remaining - 1

					if (remaining <= 0) then
						index = batchEnd + 1
						timer.Simple(0.05, nextBatch)
					end
				end)
			end
		end

		nextBatch()
	end

	local function fetchCharacters(filterSchema)
		-- Always go through Helix mysql so we hit the same DB characters live in.
		local q = mysql:Select("ix_characters")
			q:Select("id")
			q:Select("name")
			q:Select("data")

			if (filterSchema) then
				q:Where("schema", schema)
			end

			q:Callback(function(result)
				local rows = NormalizeQueryRows(result)

				if (filterSchema and #rows == 0) then
					MsgN("[Haven CS] NPD rebuild: no characters for schema '" .. tostring(schema) .. "' — retrying without schema filter.")
					fetchCharacters(false)
					return
				end

				upsertRows(rows)
			end)
		q:Execute()
	end

	WithNpdTables(function(ok)
		if (!ok) then
			MsgN("[Haven CS] NPD rebuild aborted — tables unavailable.")
			finish(false)
			return
		end

		fetchCharacters(true)
	end)
end

--- How many NPD profile rows exist (any clearance).
function ix.cs.npd.CountProfiles(callback)
	WithNpdTables(function(ok)
		if (!ok) then
			if (callback) then callback(0) end
			return
		end

		local q = mysql:Select("ix_cs_npd_profiles")
			q:Select("profile_id")
			q:Callback(function(result)
				if (callback) then
					callback(#NormalizeQueryRows(result))
				end
			end)
		q:Execute()
	end)
end

local SORT_KEYS = {
	name = "name",
	pay = "pay_period",
	view = "view_level",
	edit = "edit_level",
	charges = "charge_count",
	strikes = "strike_sum"
}

--- Light index rows the operator is allowed to see (view_level ≤ clearance).
-- Clearance 0: own dossier only. Clearance 1+: dossiers with effective view_level ≤ clearance.
-- @tparam[opt] number selfCharId when set, own dossier is always included for UA self-view.
function ix.cs.npd.BuildVisibleIndex(clearance, callback, selfCharId, opts)
	clearance = tonumber(clearance) or 0
	selfCharId = tonumber(selfCharId) or 0
	opts = opts or {}
	local canManagePayroll = opts.canManagePayroll == true

	local function finish(rows)
		local out = {}

		for _, row in ipairs(NormalizeQueryRows(rows)) do
			local viewLevel = ix.cs.npd.EffectiveViewLevel(row.view_level)
			local rowChar = tonumber(row.char_id) or 0
			local isSelf = selfCharId > 0 and rowChar == selfCharId
			local canBrowse = ix.cs.npd.CanBrowseDossier(clearance, viewLevel, isSelf)

			-- Payroll clerks can still see higher-classification dossiers (payroll-only open).
			if (!canBrowse and !(canManagePayroll and !isSelf)) then
				continue
			end

			local index = RowToIndex(row)
			index.viewAccessLevel = viewLevel
			index.isSelf = isSelf == true
			index.payrollOnly = (!canBrowse and canManagePayroll and !isSelf) or nil
			ApplySettingsHidePay(index, row.settings_json, {canManagePayroll = canManagePayroll})

			if (index.hidePay and canManagePayroll != true) then
				index.payPerPeriod = nil
			elseif (index.hidePay and canManagePayroll and index.payPerPeriod == nil) then
				-- ApplySettingsHidePay already preserved pay for clerks when present.
			end

			out[#out + 1] = index
		end

		table.sort(out, function(a, b)
			return tostring(a.name or "") < tostring(b.name or "")
		end)

		if (callback) then
			callback(out)
		end
	end

	WithNpdTables(function(ok)
		if (!ok) then
			finish({})
			return
		end

		local q = mysql:Select("ix_cs_npd_profiles")
			q:Callback(function(result)
				finish(result or {})
			end)
		q:Execute()
	end)
end

--- Roster-style push: clearance-filtered index chunks to one client.
function ix.cs.npd.PushIndexToClient(client, state)
	if (!IsValid(client)) then
		return
	end

	local function sendBegin(ok, err, clearance, total, canManagePayroll)
		net.Start("ixCSNpdIndexSync")
			net.WriteString("begin")
			net.WriteBool(ok == true)
			net.WriteString(tostring(err or ""))
			net.WriteUInt(math.Clamp(tonumber(clearance) or 0, 0, 7), 3)
			net.WriteUInt(math.min(math.max(0, tonumber(total) or 0), 65535), 16)
			net.WriteBool(canManagePayroll == true)
		net.Send(client)
	end

	local function sendEnd()
		if (!IsValid(client)) then
			return
		end

		net.Start("ixCSNpdIndexSync")
			net.WriteString("end")
		net.Send(client)
	end

	local function sendRows(clearance, rows, canManagePayroll)
		if (!IsValid(client)) then
			return
		end

		rows = rows or {}
		canManagePayroll = canManagePayroll == true

		-- Non-clerks only receive pay on their own roster row (own-dossier exception).
		if (!canManagePayroll) then
			for _, row in ipairs(rows) do
				if (row.isSelf != true) then
					row.payPerPeriod = nil
					row.hidePay = true
				end
			end
		end

		local total = #rows
		sendBegin(true, "", clearance, total, canManagePayroll)

		local index = 1

		local function sendNext()
			if (!IsValid(client)) then
				return
			end

			if (index > total) then
				sendEnd()
				return
			end

			local batch = {}

			while (index <= total and #batch < INDEX_CHUNK) do
				batch[#batch + 1] = rows[index]
				index = index + 1
			end

			net.Start("ixCSNpdIndexSync")
				net.WriteString("chunk")
				net.WriteTable(batch)
			net.Send(client)

			timer.Simple(0.05, sendNext)
		end

		sendNext()
	end

	if (!ix.cs.npd.HasBncdUplink(state)) then
		sendBegin(false, "No BNCD nation uplink. Connect through a BNCD first.", 0, 0, false)
		sendEnd()
		return
	end

	local session = ix.cs.machines and ix.cs.machines.PeekSession and ix.cs.machines.PeekSession(client)
	local ua = ix.cs.npd.SessionUa(session)

	if (!ua) then
		sendBegin(false, "Sign in with a Universal Account to use NPD.", 0, 0, false)
		sendEnd()
		return
	end

	local clearance = ix.cs.npd.OperatorClearance(session, client)
	local selfCharId = tonumber(ua.charId) or 0

	ix.cs.npd.LoadCanManagePayroll(selfCharId, function(canManagePayroll)
		if (!IsValid(client)) then
			return
		end

		canManagePayroll = canManagePayroll == true
		local indexOpts = {canManagePayroll = canManagePayroll}

		local function buildAndSend(allowRebuild)
			ix.cs.npd.BuildVisibleIndex(clearance, function(rows)
				if (!IsValid(client)) then
					return
				end

				rows = rows or {}

				-- Empty index → dossiers were never backfilled. Build from Helix chars, then re-push.
				if (#rows == 0 and allowRebuild) then
					sendBegin(true, "Building NPD dossiers from character database…", clearance, 0, canManagePayroll)

					ix.cs.npd.RebuildAllFromCharacters(function()
						if (!IsValid(client)) then
							return
						end

						buildAndSend(false)
					end)

					return
				end

				sendRows(clearance, rows, canManagePayroll)
			end, selfCharId, indexOpts)
		end

		buildAndSend(true)
	end)
end

function ix.cs.npd.Search(opts, clearance, callback)
	opts = opts or {}
	clearance = tonumber(clearance) or 0
	local query = string.lower(string.Trim(tostring(opts.query or "")))
	local sortKey = SORT_KEYS[opts.sort] or "name"
	local desc = opts.desc == true
	local page = math.max(1, math.floor(tonumber(opts.page) or 1))

	local function finish(rows)
		local filtered = {}

		for _, row in ipairs(rows or {}) do
			local viewLevel = ix.cs.npd.EffectiveViewLevel(row.view_level)

			if (!ix.cs.npd.CanBrowseDossier(clearance, viewLevel, false)) then
				continue
			end

			local index = RowToIndex(row)
			index.viewAccessLevel = viewLevel
			ApplySettingsHidePay(index, row.settings_json)

			if (query != "") then
				local blob = string.lower(table.concat({
					index.name,
					index.nickname,
					table.concat(index.aka or {}, " "),
					index.pkz,
					index.designation,
					index.department
				}, " "))

				if (!string.find(blob, query, 1, true)) then
					continue
				end
			end

			-- Hide pay if restricted and viewer lacks edit-level access.
			if (index.hidePay and clearance < (tonumber(row.edit_level) or 0)) then
				index.payPerPeriod = nil
			elseif (index.hidePay) then
				-- still hide from list unless they can edit
				index.payPerPeriod = nil
			end

			filtered[#filtered + 1] = {row = row, index = index}
		end

		table.sort(filtered, function(a, b)
			local av = a.row[sortKey]
			local bv = b.row[sortKey]

			if (sortKey == "name") then
				av, bv = tostring(av or ""), tostring(bv or "")
				if (desc) then return av > bv end
				return av < bv
			end

			av, bv = tonumber(av) or 0, tonumber(bv) or 0
			if (desc) then return av > bv end
			return av < bv
		end)

		local total = #filtered
		local startIdx = (page - 1) * PAGE_SIZE + 1
		local chunk = {}

		for i = startIdx, math.min(startIdx + PAGE_SIZE - 1, total) do
			chunk[#chunk + 1] = filtered[i].index
		end

		if (callback) then
			callback({
				ok = true,
				page = page,
				pageSize = PAGE_SIZE,
				total = total,
				pages = math.max(1, math.ceil(total / PAGE_SIZE)),
				sort = opts.sort or "name",
				desc = desc,
				rows = chunk
			})
		end
	end

	if (isSQLite()) then
		finish(sql.Query("SELECT * FROM `ix_cs_npd_profiles`") or {})
		return
	end

	local q = mysql:Select("ix_cs_npd_profiles")
		q:Callback(function(result)
			finish(result or {})
		end)
	q:Execute()
end

local function FormatLogRow(r, clearance)
	clearance = tonumber(clearance) or 0
	local redacted = tonumber(r.actor_redacted) == 1
	local locked = tonumber(r.admin_locked) == 1
	local actorName = tostring(r.actor or "")
	local canRedact = clearance >= ix.cs.npd.REDACT_CLEARANCE
	local canPeek = clearance >= ix.cs.npd.PEEK_REDACT_CLEARANCE
	local display

	if (redacted and !canPeek) then
		display = "[REDACTED]"
	else
		display = actorName
	end

	local createdAt = tonumber(r.created_at) or 0

	return {
		id = r.log_id,
		actor = display,
		actorTrue = (canRedact or canPeek) and actorName or nil,
		actorRedacted = redacted,
		adminLocked = locked,
		actorCharId = tonumber(r.actor_char_id) or 0,
		action = r.action,
		detail = r.detail,
		createdAt = createdAt,
		heimatJson = tostring(r.heimat_json or ""),
		createdHeimat = ix.cs.npd.FormatHeimatStamp(r.heimat_json, createdAt)
	}
end

local function FetchLogRow(logId, callback)
	if (isSQLite()) then
		local rows = sql.Query("SELECT * FROM `ix_cs_npd_log` WHERE `log_id` = " .. sql.SQLStr(logId) .. " LIMIT 1")
		if (callback) then callback(istable(rows) and rows[1] or nil) end
		return
	end

	local q = mysql:Select("ix_cs_npd_log")
		q:Where("log_id", logId)
		q:Limit(1)
		q:Callback(function(result)
			if (callback) then callback(istable(result) and result[1] or nil) end
		end)
	q:Execute()
end

function ix.cs.npd.AppendLog(profileId, actor, actorCharId, action, detail, callback)
	local logId = NewId("nl")
	local now = os.time()
	local heimatJson = ix.cs.npd.CaptureHeimatJson()
	actor = string.sub(tostring(actor or "Unknown"), 1, 128)
	action = string.sub(tostring(action or "action"), 1, 64)
	detail = string.sub(tostring(detail or ""), 1, 2000)
	actorCharId = tonumber(actorCharId) or 0

	if (isSQLite()) then
		sql.Query(string.format([[
			INSERT INTO `ix_cs_npd_log`
			(`log_id`,`profile_id`,`actor`,`actor_char_id`,`actor_redacted`,`admin_locked`,`action`,`detail`,`heimat_json`,`created_at`)
			VALUES (%s,%s,%s,%d,0,0,%s,%s,%s,%d)
		]],
			sql.SQLStr(logId), sql.SQLStr(profileId), sql.SQLStr(actor),
			actorCharId, sql.SQLStr(action), sql.SQLStr(detail), sql.SQLStr(heimatJson), now
		))
		if (callback) then callback(true, logId, heimatJson, now) end
		return
	end

	local q = mysql:Insert("ix_cs_npd_log")
		q:Insert("log_id", logId)
		q:Insert("profile_id", profileId)
		q:Insert("actor", actor)
		q:Insert("actor_char_id", actorCharId)
		q:Insert("actor_redacted", 0)
		q:Insert("admin_locked", 0)
		q:Insert("action", action)
		q:Insert("detail", detail)
		q:Insert("heimat_json", heimatJson)
		q:Insert("created_at", now)
		q:Callback(function()
			if (callback) then callback(true, logId, heimatJson, now) end
		end)
	q:Execute()
end

--- When dossier setting logMundaneAccess is on, record a "view" for opens (not edits).
-- Debounced so save→reopen cycles do not flood the log.
local mundaneViewStamp = {}

function ix.cs.npd.MaybeLogMundaneView(payload, actor, actorCharId, callback)
	if (!payload or !payload.ok or !payload.profile) then
		if (callback) then callback(false) end
		return
	end

	local p = payload.profile

	if (p.selfViewOnly or p.isSelf or p.payrollOnly) then
		if (callback) then callback(false) end
		return
	end

	local settings = istable(p.settings) and p.settings or {}

	if (settings.logMundaneAccess != true) then
		if (callback) then callback(false) end
		return
	end

	local profileId = tostring(p.profileId or "")
	actorCharId = tonumber(actorCharId) or 0
	local key = profileId .. ":" .. tostring(actorCharId)
	local now = os.time()
	local cooldown = tonumber(ix.cs.npd.MUNDANE_VIEW_COOLDOWN) or 120
	local last = mundaneViewStamp[key] or 0

	if (now - last < cooldown) then
		if (callback) then callback(false) end
		return
	end

	mundaneViewStamp[key] = now
	actor = tostring(actor or "Unknown")

	ix.cs.npd.AppendLog(profileId, actor, actorCharId, "view", "Opened dossier", function(ok, logId, heimatJson, createdAt)
		if (ok and logId) then
			payload.log = payload.log or {}
			table.insert(payload.log, 1, FormatLogRow({
				log_id = logId,
				actor = actor,
				actor_char_id = actorCharId,
				actor_redacted = 0,
				admin_locked = 0,
				action = "view",
				detail = "Opened dossier",
				heimat_json = heimatJson or "",
				created_at = createdAt or now
			}, tonumber(p.operatorClearance) or 0))
		end

		if (callback) then callback(ok == true, logId) end
	end)
end

--- Toggle actor-name redaction on a single log row. Clearance >= REDACT_CLEARANCE required.
function ix.cs.npd.ToggleLogActorRedact(profileId, logId, clearance, callback)
	clearance = tonumber(clearance) or 0

	if (clearance < ix.cs.npd.REDACT_CLEARANCE) then
		if (callback) then callback(false, "Clearance " .. ix.cs.npd.REDACT_CLEARANCE .. "+ required to redact names.") end
		return
	end

	FetchLogRow(logId, function(row)
		if (!row or tostring(row.profile_id) != tostring(profileId)) then
			if (callback) then callback(false, "Log entry not found.") end
			return
		end

		local nextVal = tonumber(row.actor_redacted) == 1 and 0 or 1

		if (isSQLite()) then
			sql.Query(string.format(
				"UPDATE `ix_cs_npd_log` SET `actor_redacted` = %d WHERE `log_id` = %s",
				nextVal, sql.SQLStr(logId)
			))
			if (callback) then callback(true, nextVal == 1) end
			return
		end

		local upd = mysql:Update("ix_cs_npd_log")
			upd:Update("actor_redacted", nextVal)
			upd:Where("log_id", logId)
			upd:Callback(function()
				if (callback) then callback(true, nextVal == 1) end
			end)
		upd:Execute()
	end)
end

--- Inspektor (5): mark a log so only clearance 5 may delete it.
function ix.cs.npd.ToggleLogAdminLock(profileId, logId, clearance, callback)
	clearance = tonumber(clearance) or 0

	if (clearance < ix.cs.npd.INSPECTOR_CLEARANCE) then
		if (callback) then callback(false, "Clearance 5 (Inspektor) required.") end
		return
	end

	FetchLogRow(logId, function(row)
		if (!row or tostring(row.profile_id) != tostring(profileId)) then
			if (callback) then callback(false, "Log entry not found.") end
			return
		end

		local nextVal = tonumber(row.admin_locked) == 1 and 0 or 1

		if (isSQLite()) then
			sql.Query(string.format(
				"UPDATE `ix_cs_npd_log` SET `admin_locked` = %d WHERE `log_id` = %s",
				nextVal, sql.SQLStr(logId)
			))
			if (callback) then callback(true, nextVal == 1) end
			return
		end

		local upd = mysql:Update("ix_cs_npd_log")
			upd:Update("admin_locked", nextVal)
			upd:Where("log_id", logId)
			upd:Callback(function()
				if (callback) then callback(true, nextVal == 1) end
			end)
		upd:Execute()
	end)
end

--- Delete a log row. Clearance 5 required. Admin-locked rows require clearance 5 (and stay locked until a 5 unlocks if you want a soft gate — locked still deletable by 5).
function ix.cs.npd.DeleteLogEntry(profileId, logId, clearance, callback)
	clearance = tonumber(clearance) or 0

	if (clearance < ix.cs.npd.INSPECTOR_CLEARANCE) then
		if (callback) then callback(false, "Clearance 5 (Inspektor) required to delete log entries.") end
		return
	end

	FetchLogRow(logId, function(row)
		if (!row or tostring(row.profile_id) != tostring(profileId)) then
			if (callback) then callback(false, "Log entry not found.") end
			return
		end

		-- Admin-locked: only Inspektor (5) may delete — already gated above.
		-- (Flag exists so lower tools cannot wipe protected rows if delete is ever widened.)
		if (tonumber(row.admin_locked) == 1 and clearance < ix.cs.npd.INSPECTOR_CLEARANCE) then
			if (callback) then callback(false, "This entry is Inspektor-locked.") end
			return
		end

		if (isSQLite()) then
			sql.Query("DELETE FROM `ix_cs_npd_log` WHERE `log_id` = " .. sql.SQLStr(logId))
			if (callback) then callback(true) end
			return
		end

		local q = mysql:Delete("ix_cs_npd_log")
			q:Where("log_id", logId)
			q:Callback(function()
				if (callback) then callback(true) end
			end)
		q:Execute()
	end)
end

function ix.cs.npd.GetProfile(profileId, clearance, callback, opts)
	clearance = tonumber(clearance) or 0
	opts = opts or {}
	local selfCharId = tonumber(opts.selfCharId) or 0
	local selfViewOnly = opts.selfViewOnly == true

	local function entryClearance(r)
		return math.max(0, math.floor(tonumber(r.clearance_level) or 0))
	end

	local function maySeeEntry(level)
		if (selfViewOnly) then
			-- Own-file UA peek: only unmarked (clearance 0) service/criminal rows.
			return level < 1
		end

		return clearance >= level
	end

	local function loadLists(profile, row)
		local criminal, service, log = {}, {}, {}
		local opClearance = tonumber(profile.operatorClearance) or clearance

		local function done()
			table.sort(log, function(a, b)
				return (a.createdAt or 0) > (b.createdAt or 0)
			end)

			if (callback) then
				callback({
					ok = true,
					profile = profile,
					criminal = criminal,
					service = service,
					log = log
				})
			end
		end

		if (isSQLite()) then
			for _, r in ipairs(sql.Query("SELECT * FROM `ix_cs_npd_criminal` WHERE `profile_id` = " .. sql.SQLStr(profileId)) or {}) do
				local lvl = entryClearance(r)

				if (!maySeeEntry(lvl)) then
					continue
				end

				local entry = BuildCriminalEntry(r)
				entry.clearanceLevel = lvl
				criminal[#criminal + 1] = entry
			end

			for _, r in ipairs(sql.Query("SELECT * FROM `ix_cs_npd_service` WHERE `profile_id` = " .. sql.SQLStr(profileId)) or {}) do
				local lvl = entryClearance(r)

				if (!maySeeEntry(lvl)) then
					continue
				end

				service[#service + 1] = {
					id = r.entry_id,
					title = r.title,
					body = r.body,
					clearanceLevel = lvl,
					createdAt = tonumber(r.created_at) or 0,
					createdBy = r.created_by
				}
			end

			for _, r in ipairs(sql.Query("SELECT * FROM `ix_cs_npd_log` WHERE `profile_id` = " .. sql.SQLStr(profileId)) or {}) do
				log[#log + 1] = FormatLogRow(r, opClearance)
			end

			done()
			return
		end

		local pending = 3
		local function tick()
			pending = pending - 1
			if (pending <= 0) then done() end
		end

		local qc = mysql:Select("ix_cs_npd_criminal")
			qc:Where("profile_id", profileId)
			qc:Callback(function(result)
				for _, r in ipairs(result or {}) do
					local lvl = entryClearance(r)

					if (!maySeeEntry(lvl)) then
						continue
					end

					local entry = BuildCriminalEntry(r)
					entry.clearanceLevel = lvl
					criminal[#criminal + 1] = entry
				end
				tick()
			end)
		qc:Execute()

		local qs = mysql:Select("ix_cs_npd_service")
			qs:Where("profile_id", profileId)
			qs:Callback(function(result)
				for _, r in ipairs(result or {}) do
					local lvl = entryClearance(r)

					if (!maySeeEntry(lvl)) then
						continue
					end

					service[#service + 1] = {
						id = r.entry_id,
						title = r.title,
						body = r.body,
						clearanceLevel = lvl,
						createdAt = tonumber(r.created_at) or 0,
						createdBy = r.created_by
					}
				end
				tick()
			end)
		qs:Execute()

		local ql = mysql:Select("ix_cs_npd_log")
			ql:Where("profile_id", profileId)
			ql:Callback(function(result)
				for _, r in ipairs(result or {}) do
					log[#log + 1] = FormatLogRow(r, opClearance)
				end
				tick()
			end)
		ql:Execute()
	end

	local function afterRow(row)
		if (!row) then
			if (callback) then callback({ok = false, error = "Profile not found."}) end
			return
		end

		local viewLevel = ix.cs.npd.EffectiveViewLevel(row.view_level)
		local rowCharId = tonumber(row.char_id) or 0
		local isSelf = selfCharId > 0 and rowCharId == selfCharId
		local canBrowse = ix.cs.npd.CanBrowseDossier(clearance, viewLevel, isSelf)

		local function continueWithFlags(operatorCanManagePayroll)
			operatorCanManagePayroll = operatorCanManagePayroll == true
			local payrollOnly = false

			if (!canBrowse) then
				if (operatorCanManagePayroll and !isSelf) then
					payrollOnly = true
				else
					if (callback) then callback({ok = false, error = "Insufficient view access."}) end
					return
				end
			end

			-- Own dossier without clearance: limited self-view (basic + clearance-0 logs).
			if (isSelf and clearance < viewLevel) then
				selfViewOnly = true
			end

			local settings = util.JSONToTable(row.settings_json or "") or {}
			local basic = util.JSONToTable(row.basic_json or "") or {}
			local viewManual, editManual = InferLegacyManualFlags(row.view_level, row.edit_level, settings)
			settings.viewLevelManual = viewManual
			settings.editLevelManual = editManual
			settings.hidePay = settings.hidePay == true
			settings.logMundaneAccess = settings.logMundaneAccess == true
			settings.canManagePayroll = settings.canManagePayroll == true
			local editLevel = ix.cs.npd.EffectiveEditLevel(row.edit_level)
			local canEdit = !payrollOnly and !selfViewOnly and clearance >= editLevel
			local canSettings = !payrollOnly and !selfViewOnly and clearance >= ix.cs.npd.SETTINGS_CLEARANCE and canEdit
			local canRedact = !payrollOnly and !selfViewOnly and clearance >= ix.cs.npd.REDACT_CLEARANCE
			local canPeekRedacted = !payrollOnly and !selfViewOnly and clearance >= ix.cs.npd.PEEK_REDACT_CLEARANCE
			local canInspector = !payrollOnly and !selfViewOnly and clearance >= ix.cs.npd.INSPECTOR_CLEARANCE
			local canForceUaReset = !payrollOnly and !selfViewOnly and clearance >= (ix.cs.ua and ix.cs.ua.FORCE_RESET_CLEARANCE or 3)
			local canUsePayrollUi = operatorCanManagePayroll and !isSelf
			local wages = WageFieldsForCharId(rowCharId)
			local pay = wages.payPerPeriod

			if (pay <= 0) then
				pay = tonumber(row.pay_period) or 0
				wages.payPerPeriod = pay
			end

			-- Pay is for: own dossier, payroll clerks, or editors when hidePay is off.
			-- Strangers without payroll rights never see others' wage figures.
			local canSeePay = isSelf or canUsePayrollUi or (canEdit and !settings.hidePay)

			if (!canSeePay) then
				pay = nil
				wages = {
					payPerPeriod = nil,
					payFrequencyDays = nil,
					payFrequency = "(restricted)",
					bonusesAwaiting = nil,
					lastPaidUnix = nil,
					lastPaid = "(restricted)",
					nextPayUnix = nil,
					timeUntilNextCheck = "(restricted)"
				}
			end

			local kind = basic.kind

			if (kind != "gestalt" and kind != "replika") then
				local live = ix.char and ix.char.loaded and ix.char.loaded[rowCharId]
				kind = ix.cs.npd.SubjectKindFromAncestry(live and AncestryIdFromSource(live) or nil)
			end

			local aka = NormalizeAkaList(basic.aka)
			local nickname = NicknameIfInAka(row.nickname, aka)
			local basicNotesMax = tonumber(ix.cs.npd.BASIC_NOTES_MAX) or 2000
			basic.aka = aka
			basic.kind = kind
			basic.occupation = tostring(basic.occupation or "")
			basic.notes = string.sub(tostring(basic.notes or ""), 1, basicNotesMax)

			if (payrollOnly) then
				-- Strip non-payroll dossier fields for under-clearance payroll clerks.
				basic = {kind = kind, occupation = "", notes = "", aka = {}}
				aka = {}
				nickname = ""
			end

			local profile = {
				profileId = row.profile_id,
				charId = rowCharId,
				name = row.name,
				nickname = nickname,
				aka = aka,
				subjectKind = kind,
				nameFieldLabel = ix.cs.npd.NameFieldLabel(kind),
				department = payrollOnly and "" or row.department,
				payPerPeriod = pay,
				payFrequency = wages.payFrequency,
				payFrequencyDays = wages.payFrequencyDays,
				bonusesAwaiting = wages.bonusesAwaiting,
				lastPaid = wages.lastPaid,
				lastPaidUnix = wages.lastPaidUnix,
				timeUntilNextCheck = wages.timeUntilNextCheck,
				nextPayUnix = wages.nextPayUnix,
				payRate = canSeePay and (tonumber((ix.char.loaded[rowCharId] and ix.char.loaded[rowCharId]:GetData("wagePayRate")) or 0) or 0) or nil,
				nextBonus = canSeePay and (tonumber((ix.char.loaded[rowCharId] and ix.char.loaded[rowCharId]:GetData("wageNextBonus")) or 0) or 0) or nil,
				viewAccessLevel = viewLevel,
				editAccessLevel = editLevel,
				criminalCharges = payrollOnly and 0 or (tonumber(row.charge_count) or 0),
				criminalStrikes = payrollOnly and 0 or (tonumber(row.strike_sum) or 0),
				settings = (selfViewOnly or payrollOnly) and {
					canManagePayroll = settings.canManagePayroll,
					hidePay = settings.hidePay,
					logMundaneAccess = settings.logMundaneAccess
				} or settings,
				basic = basic,
				canEdit = canEdit,
				canSettings = canSettings,
				canRedact = canRedact,
				canPeekRedacted = canPeekRedacted,
				canInspector = canInspector,
				canForceUaReset = canForceUaReset,
				canManagePayroll = canUsePayrollUi,
				payrollOnly = payrollOnly,
				operatorCanManagePayroll = operatorCanManagePayroll,
				selfViewOnly = selfViewOnly,
				isSelf = isSelf,
				uaid = ix.cs.ua and ix.cs.ua.IdFromCharId and ix.cs.ua.IdFromCharId(rowCharId) or nil,
				operatorClearance = clearance
			}

			if (payrollOnly) then
				if (callback) then
					callback({
						ok = true,
						profile = profile,
						criminal = {},
						service = {},
						log = {}
					})
				end

				return
			end

			loadLists(profile, row)
		end

		ix.cs.npd.LoadCanManagePayroll(selfCharId, continueWithFlags)
	end

	if (isSQLite()) then
		local rows = sql.Query("SELECT * FROM `ix_cs_npd_profiles` WHERE `profile_id` = " .. sql.SQLStr(profileId) .. " LIMIT 1")
		afterRow(istable(rows) and rows[1] or nil)
		return
	end

	local q = mysql:Select("ix_cs_npd_profiles")
		q:Where("profile_id", profileId)
		q:Limit(1)
		q:Callback(function(result)
			afterRow(istable(result) and result[1] or nil)
		end)
	q:Execute()
end

local function RecalcCriminal(profileId, callback)
	local function apply(count, strikes)
		if (isSQLite()) then
			sql.Query(string.format(
				"UPDATE `ix_cs_npd_profiles` SET `charge_count` = %d, `strike_sum` = %d, `updated_at` = %d WHERE `profile_id` = %s",
				count, strikes, os.time(), sql.SQLStr(profileId)
			))
			if (callback) then callback(true) end
			return
		end

		local upd = mysql:Update("ix_cs_npd_profiles")
			upd:Update("charge_count", count)
			upd:Update("strike_sum", strikes)
			upd:Update("updated_at", os.time())
			upd:Where("profile_id", profileId)
			upd:Callback(function()
				if (callback) then callback(true) end
			end)
		upd:Execute()
	end

	local function tally(rows)
		local count, strikes = 0, 0

		for _, r in ipairs(rows or {}) do
			local tier = math.floor(tonumber(r.tier) or 0)

			-- Charges = actual infractions (tier 1+). Tier 0 / -1 are not charges.
			if (tier >= 1) then
				count = count + 1
			end

			-- Strikes sum tiers; commendations (-1) reduce the total.
			strikes = strikes + tier
		end

		return count, math.max(0, strikes)
	end

	if (isSQLite()) then
		local rows = sql.Query("SELECT `tier` FROM `ix_cs_npd_criminal` WHERE `profile_id` = " .. sql.SQLStr(profileId)) or {}
		local count, strikes = tally(rows)
		apply(count, strikes)
		return
	end

	local q = mysql:Select("ix_cs_npd_criminal")
		q:Where("profile_id", profileId)
		q:Callback(function(result)
			local count, strikes = tally(result)
			apply(count, strikes)
		end)
	q:Execute()
end

local function ClampBrandFields(data, clearance)
	clearance = math.Clamp(math.floor(tonumber(clearance) or 0), 0, ix.cs.npd.MAX_CLEARANCE)
	local tierMin = tonumber(ix.cs.npd.BRAND_TIER_MIN) or -1
	local tierMax = tonumber(ix.cs.npd.BRAND_TIER_MAX) or 4
	local tierRaw = data.tier
	local tier = (tierRaw == nil or tierRaw == "") and 0 or math.floor(tonumber(tierRaw) or 0)
	tier = math.Clamp(tier, tierMin, tierMax)
	local tags = ix.cs.npd.NormalizeTags(data.tags or data.family)
	local family = string.sub(tostring(tags[1] or ""), 1, 64)
	local tagsJson = ix.cs.npd.EncodeTags(tags)
	local title = string.sub(tostring(data.title or "Entry"), 1, 160)
	local folder = ix.cs.npd.NormalizeFolder(data.folder)
	local notesMax = tonumber(ix.cs.npd.ENTRY_NOTES_MAX) or 10000
	local notes = string.sub(tostring(data.notes or ""), 1, notesMax)
	local entryClearance = math.Clamp(math.floor(tonumber(data.clearanceLevel) or 0), 0, clearance)

	return {
		tier = tier,
		tags = tags,
		family = family,
		tagsJson = tagsJson,
		title = title,
		folder = folder,
		notes = notes,
		entryClearance = entryClearance
	}
end

function ix.cs.npd.AddCriminal(profileId, data, createdBy, clearance, callback)
	ix.cs.npd.GetProfile(profileId, clearance, function(payload)
		if (!payload or !payload.ok or !payload.profile or !payload.profile.canEdit) then
			if (callback) then callback(false, "Cannot edit this profile.") end
			return
		end

		local entryId = NewId("nc")
		local fields = ClampBrandFields(data, clearance)
		local now = os.time()
		local actorCharId = tonumber(data.actorCharId) or 0

		local function afterInsert()
			RecalcCriminal(profileId, function()
				ix.cs.npd.AppendLog(profileId, createdBy, actorCharId, "criminal_add",
					string.format("Added B.R.A.N.D. entry [T%d] %s", fields.tier, fields.title), function()
						if (callback) then callback(true, entryId) end
					end)
			end)
		end

		if (isSQLite()) then
			sql.Query(string.format([[
				INSERT INTO `ix_cs_npd_criminal`
				(`entry_id`,`profile_id`,`tier`,`family`,`tags`,`folder`,`title`,`notes`,`clearance_level`,`created_at`,`created_by`)
				VALUES (%s,%s,%d,%s,%s,%s,%s,%s,%d,%d,%s)
			]],
				sql.SQLStr(entryId), sql.SQLStr(profileId), fields.tier,
				sql.SQLStr(fields.family), sql.SQLStr(fields.tagsJson), sql.SQLStr(fields.folder),
				sql.SQLStr(fields.title), sql.SQLStr(fields.notes),
				fields.entryClearance, now, sql.SQLStr(tostring(createdBy or ""))
			))
			afterInsert()
			return
		end

		local q = mysql:Insert("ix_cs_npd_criminal")
			q:Insert("entry_id", entryId)
			q:Insert("profile_id", profileId)
			q:Insert("tier", fields.tier)
			q:Insert("family", fields.family)
			q:Insert("tags", fields.tagsJson)
			q:Insert("folder", fields.folder)
			q:Insert("title", fields.title)
			q:Insert("notes", fields.notes)
			q:Insert("clearance_level", fields.entryClearance)
			q:Insert("created_at", now)
			q:Insert("created_by", tostring(createdBy or ""))
			q:Callback(afterInsert)
		q:Execute()
	end)
end

function ix.cs.npd.UpdateCriminal(profileId, data, createdBy, clearance, callback)
	data = istable(data) and data or {}
	local entryId = tostring(data.entryId or data.id or "")

	if (entryId == "") then
		if (callback) then callback(false, "Missing entry id.") end
		return
	end

	ix.cs.npd.GetProfile(profileId, clearance, function(payload)
		if (!payload or !payload.ok or !payload.profile or !payload.profile.canEdit) then
			if (callback) then callback(false, "Cannot edit this profile.") end
			return
		end

		local fields = ClampBrandFields(data, clearance)
		local actorCharId = tonumber(data.actorCharId) or 0

		local function afterUpdate()
			RecalcCriminal(profileId, function()
				ix.cs.npd.AppendLog(profileId, createdBy, actorCharId, "criminal_edit",
					string.format("Updated B.R.A.N.D. entry [T%d] %s", fields.tier, fields.title), function()
						if (callback) then callback(true, entryId) end
					end)
			end)
		end

		local function applyIfOwned(row)
			if (!row or tostring(row.profile_id) != tostring(profileId)) then
				if (callback) then callback(false, "Entry not found.") end
				return
			end

			if (isSQLite()) then
				sql.Query(string.format([[
					UPDATE `ix_cs_npd_criminal` SET
					`tier` = %d, `family` = %s, `tags` = %s, `folder` = %s, `title` = %s,
					`notes` = %s, `clearance_level` = %d
					WHERE `entry_id` = %s
				]],
					fields.tier, sql.SQLStr(fields.family), sql.SQLStr(fields.tagsJson),
					sql.SQLStr(fields.folder), sql.SQLStr(fields.title), sql.SQLStr(fields.notes),
					fields.entryClearance, sql.SQLStr(entryId)
				))
				afterUpdate()
				return
			end

			local upd = mysql:Update("ix_cs_npd_criminal")
				upd:Update("tier", fields.tier)
				upd:Update("family", fields.family)
				upd:Update("tags", fields.tagsJson)
				upd:Update("folder", fields.folder)
				upd:Update("title", fields.title)
				upd:Update("notes", fields.notes)
				upd:Update("clearance_level", fields.entryClearance)
				upd:Where("entry_id", entryId)
				upd:Callback(afterUpdate)
			upd:Execute()
		end

		if (isSQLite()) then
			local rows = sql.Query("SELECT * FROM `ix_cs_npd_criminal` WHERE `entry_id` = " .. sql.SQLStr(entryId) .. " LIMIT 1")
			applyIfOwned(istable(rows) and rows[1] or nil)
			return
		end

		local q = mysql:Select("ix_cs_npd_criminal")
			q:Where("entry_id", entryId)
			q:Limit(1)
			q:Callback(function(result)
				applyIfOwned(istable(result) and result[1] or nil)
			end)
		q:Execute()
	end)
end

--- Full BRAND row (with notes) for expand / edit. Clearance-gated like list visibility.
function ix.cs.npd.GetCriminalEntry(profileId, entryId, clearance, callback, opts)
	clearance = tonumber(clearance) or 0
	opts = opts or {}
	entryId = tostring(entryId or "")
	profileId = tostring(profileId or "")

	ix.cs.npd.GetProfile(profileId, clearance, function(payload)
		if (!payload or !payload.ok or !payload.profile) then
			if (callback) then callback({ok = false, error = "Profile not found."}) end
			return
		end

		local selfViewOnly = payload.profile.selfViewOnly == true

		local function maySee(level)
			if (selfViewOnly) then
				return level < 1
			end

			return clearance >= level
		end

		local function finish(row)
			if (!row or tostring(row.profile_id) != profileId) then
				if (callback) then callback({ok = false, error = "Entry not found."}) end
				return
			end

			local lvl = math.max(0, math.floor(tonumber(row.clearance_level) or 0))

			if (!maySee(lvl)) then
				if (callback) then callback({ok = false, error = "Insufficient clearance."}) end
				return
			end

			if (callback) then
				callback({ok = true, entry = BuildCriminalEntry(row, true)})
			end
		end

		if (isSQLite()) then
			local rows = sql.Query("SELECT * FROM `ix_cs_npd_criminal` WHERE `entry_id` = " .. sql.SQLStr(entryId) .. " LIMIT 1")
			finish(istable(rows) and rows[1] or nil)
			return
		end

		local q = mysql:Select("ix_cs_npd_criminal")
			q:Where("entry_id", entryId)
			q:Limit(1)
			q:Callback(function(result)
				finish(istable(result) and result[1] or nil)
			end)
		q:Execute()
	end, opts)
end

function ix.cs.npd.AddService(profileId, data, createdBy, clearance, callback)
	ix.cs.npd.GetProfile(profileId, clearance, function(payload)
		if (!payload or !payload.ok or !payload.profile or !payload.profile.canEdit) then
			if (callback) then callback(false, "Cannot edit this profile.") end
			return
		end

		local entryId = NewId("ns")
		local title = string.sub(tostring(data.title or "Entry"), 1, 160)
		local bodyMax = tonumber(ix.cs.npd.ENTRY_BODY_MAX) or 10000
		local body = string.sub(tostring(data.body or ""), 1, bodyMax)
		local entryClearance = math.Clamp(math.floor(tonumber(data.clearanceLevel) or 0), 0, ix.cs.npd.MAX_CLEARANCE)
		local now = os.time()
		local actorCharId = tonumber(data.actorCharId) or 0

		local function afterInsert()
			ix.cs.npd.AppendLog(profileId, createdBy, actorCharId, "service_add",
				string.format("Added service entry: %s", title), function()
					if (callback) then callback(true, entryId) end
				end)
		end

		if (isSQLite()) then
			sql.Query(string.format([[
				INSERT INTO `ix_cs_npd_service`
				(`entry_id`,`profile_id`,`title`,`body`,`clearance_level`,`created_at`,`created_by`)
				VALUES (%s,%s,%s,%s,%d,%d,%s)
			]],
				sql.SQLStr(entryId), sql.SQLStr(profileId),
				sql.SQLStr(title), sql.SQLStr(body), entryClearance, now, sql.SQLStr(tostring(createdBy or ""))
			))
			afterInsert()
			return
		end

		local q = mysql:Insert("ix_cs_npd_service")
			q:Insert("entry_id", entryId)
			q:Insert("profile_id", profileId)
			q:Insert("title", title)
			q:Insert("body", body)
			q:Insert("clearance_level", entryClearance)
			q:Insert("created_at", now)
			q:Insert("created_by", tostring(createdBy or ""))
			q:Callback(afterInsert)
		q:Execute()
	end)
end

function ix.cs.npd.UpdateSettings(profileId, settings, createdBy, clearance, callback)
	ix.cs.npd.GetProfile(profileId, clearance, function(payload)
		if (!payload or !payload.ok or !payload.profile) then
			if (callback) then callback(false, "Profile not found.") end
			return
		end

		if (!payload.profile.canSettings) then
			if (callback) then
				callback(false, "Clearance " .. ix.cs.npd.SETTINGS_CLEARANCE .. "+ required to change dossier settings.")
			end
			return
		end

		local merged = payload.profile.settings or {}
		local viewManual = merged.viewLevelManual == true
		local editManual = merged.editLevelManual == true
		local prevView = math.floor(tonumber(payload.profile.viewAccessLevel) or ix.cs.npd.DEFAULT_VIEW_LEVEL)
		local prevEdit = math.floor(tonumber(payload.profile.editAccessLevel) or ix.cs.npd.DEFAULT_EDIT_LEVEL)

		if (settings.hidePay != nil) then merged.hidePay = settings.hidePay == true end
		if (settings.logMundaneAccess != nil) then merged.logMundaneAccess = settings.logMundaneAccess == true end
		if (settings.canManagePayroll != nil) then merged.canManagePayroll = settings.canManagePayroll == true end
		if (settings.viewAccessLevel != nil) then
			-- Minimum 1: stored 0 was MySQL's default and made dossiers world-readable.
			local newView = math.Clamp(math.floor(tonumber(settings.viewAccessLevel) or ix.cs.npd.DEFAULT_VIEW_LEVEL), 1, math.max(1, clearance))
			merged._view = newView

			-- Stamp manual only when the value actually changes (form always posts both fields).
			if (newView != prevView) then
				viewManual = true
			end
		end
		if (settings.editAccessLevel != nil) then
			local newEdit = math.Clamp(math.floor(tonumber(settings.editAccessLevel) or ix.cs.npd.DEFAULT_EDIT_LEVEL), 1, math.max(1, clearance))
			merged._edit = newEdit

			if (newEdit != prevEdit) then
				editManual = true
			end
		end
		if (settings.payPerPeriod != nil) then
			merged._pay = math.max(0, math.floor(tonumber(settings.payPerPeriod) or 0))
		end
		if (isstring(settings.department)) then merged._dept = string.sub(settings.department, 1, 96) end

		local viewLevel = merged._view or payload.profile.viewAccessLevel
		local editLevel = merged._edit or payload.profile.editAccessLevel
		local pay = merged._pay
		if (pay == nil) then pay = payload.profile.payPerPeriod or 0 end
		local dept = merged._dept or payload.profile.department or ""
		local storeSettings = {
			hidePay = merged.hidePay == true,
			logMundaneAccess = merged.logMundaneAccess == true,
			canManagePayroll = merged.canManagePayroll == true,
			viewLevelManual = viewManual,
			editLevelManual = editManual
		}
		local json = util.TableToJSON(storeSettings) or "{}"
		local actorCharId = tonumber(settings.actorCharId) or 0

		local function afterSave()
			ix.cs.npd.AppendLog(profileId, createdBy, actorCharId, "settings",
				"Updated dossier settings", function()
					if (callback) then callback(true) end
				end)
		end

		if (isSQLite()) then
			sql.Query(string.format([[
				UPDATE `ix_cs_npd_profiles` SET
				`settings_json` = %s, `view_level` = %d, `edit_level` = %d, `pay_period` = %d,
				`department` = %s, `updated_at` = %d
				WHERE `profile_id` = %s
			]],
				sql.SQLStr(json), viewLevel, editLevel, pay,
				sql.SQLStr(dept), os.time(), sql.SQLStr(profileId)
			))
			afterSave()
			return
		end

		local upd = mysql:Update("ix_cs_npd_profiles")
			upd:Update("settings_json", json)
			upd:Update("view_level", viewLevel)
			upd:Update("edit_level", editLevel)
			upd:Update("pay_period", pay)
			upd:Update("department", dept)
			upd:Update("updated_at", os.time())
			upd:Where("profile_id", profileId)
			upd:Callback(afterSave)
		upd:Execute()
	end)
end

--- Payroll Management from NPD (requires operator's own dossier canManagePayroll flag).
function ix.cs.npd.SetPayroll(profileId, data, createdBy, clearance, operatorCharId, callback)
	data = istable(data) and data or {}
	operatorCharId = tonumber(operatorCharId) or 0
	clearance = tonumber(clearance) or 0

	ix.cs.npd.LoadCanManagePayroll(operatorCharId, function(canManage)
		if (!canManage) then
			if (callback) then callback(false, "You are not authorized for Payroll Management.") end
			return
		end

		ix.cs.npd.GetProfile(profileId, clearance, function(payload)
			if (!payload or !payload.ok or !payload.profile) then
				if (callback) then callback(false, "Profile not found.") end
				return
			end

			local p = payload.profile

			if (p.isSelf or p.selfViewOnly) then
				if (callback) then callback(false, "You cannot edit your own payroll.") end
				return
			end

			if (!p.canManagePayroll) then
				if (callback) then callback(false, "Payroll Management is not available for this dossier.") end
				return
			end

			local targetCharId = tonumber(p.charId) or 0
			local targetCharacter = ix.char and ix.char.loaded and ix.char.loaded[targetCharId]

			if (!targetCharacter) then
				if (callback) then callback(false, "Target character is not loaded.") end
				return
			end

			local payRate = tonumber(data.payRate) or 0
			local payAmount = tonumber(data.payAmount) or 0
			local nextBonus = tonumber(data.nextBonus) or 0

			if (payRate <= 0 or payAmount <= 0) then
				if (callback) then callback(false, "Pay rate and pay amount must be greater than zero.") end
				return
			end

			if (nextBonus < 0) then
				if (callback) then callback(false, "Next paycheck bonus cannot be negative.") end
				return
			end

			local wages = ix.plugin and ix.plugin.Get and ix.plugin.Get("havenswages")

			local function applyPayroll()
				if (wages and wages.IsEligibleForPayrollSetup and !wages:IsEligibleForPayrollSetup(targetCharacter)) then
					if (callback) then callback(false, "That character still has an ID card on them.") end
					return
				end

				if (ix.currency and ix.currency.NormalizeAmount) then
					payAmount = ix.currency.NormalizeAmount(payAmount)
					nextBonus = ix.currency.NormalizeAmount(nextBonus)
				end

				payRate = math.Round(payRate, 4)
				targetCharacter:SetData("wagePayRate", payRate)
				targetCharacter:SetData("wagePayAmount", payAmount)

				if (nextBonus > 0) then
					targetCharacter:SetData("wageNextBonus", nextBonus)
				else
					targetCharacter:SetData("wageNextBonus", nil)
				end

				if (targetCharacter.Save) then
					targetCharacter:Save()
				end

				hook.Run("WagePayrollUpdated", targetCharacter, payRate, payAmount)

				-- Keep NPD pay_period column in sync for roster display.
				local function afterPaySync()
					ix.cs.npd.AppendLog(profileId, createdBy, operatorCharId, "payroll",
						string.format("Updated payroll (rate %s, amount %s)", tostring(payRate), tostring(payAmount)), function()
							if (callback) then callback(true) end
						end)
				end

				if (isSQLite()) then
					sql.Query(string.format(
						"UPDATE `ix_cs_npd_profiles` SET `pay_period` = %d, `updated_at` = %d WHERE `profile_id` = %s",
						math.floor(payAmount), os.time(), sql.SQLStr(profileId)
					))
					afterPaySync()
					return
				end

				local upd = mysql:Update("ix_cs_npd_profiles")
					upd:Update("pay_period", math.floor(payAmount))
					upd:Update("updated_at", os.time())
					upd:Where("profile_id", profileId)
					upd:Callback(afterPaySync)
				upd:Execute()
			end

			if (wages and wages.EnsureCharacterContainersLoaded) then
				wages:EnsureCharacterContainersLoaded(targetCharacter, applyPayroll)
			else
				applyPayroll()
			end
		end, {selfCharId = operatorCharId})
	end)
end

--- Edit Basic Information (name/PKZ/Designation, AKA, nickname, occupation, notes, department).
function ix.cs.npd.UpdateBasic(profileId, data, createdBy, clearance, callback)
	data = istable(data) and data or {}

	ix.cs.npd.GetProfile(profileId, clearance, function(payload)
		if (!payload or !payload.ok or !payload.profile) then
			if (callback) then callback(false, "Profile not found.") end
			return
		end

		if (!payload.profile.canEdit) then
			if (callback) then callback(false, "Insufficient edit access for this dossier.") end
			return
		end

		local p = payload.profile
		local kind = p.subjectKind or "other"
		local name = isstring(data.name) and string.sub(string.Trim(data.name), 1, 128) or tostring(p.name or "")
		local dept = isstring(data.department) and string.sub(string.Trim(data.department), 1, 96) or tostring(p.department or "")
		local occupation = isstring(data.occupation) and string.sub(tostring(data.occupation), 1, 160) or tostring((p.basic and p.basic.occupation) or "")
		local notesMax = tonumber(ix.cs.npd.BASIC_NOTES_MAX) or 2000
		local notes = isstring(data.notes) and string.sub(tostring(data.notes), 1, notesMax) or tostring((p.basic and p.basic.notes) or "")
		notes = string.sub(notes, 1, notesMax)
		local aka = NormalizeAkaList(istable(data.aka) and data.aka or (p.aka or {}))
		local requestedNick = string.Trim(tostring(data.nickname != nil and data.nickname or ""))
		local nickname = NicknameIfInAka(requestedNick, aka)

		if (requestedNick != "" and nickname == "") then
			if (callback) then callback(false, "Nickname must be one of the AKA entries.") end
			return
		end

		local pkz, des = MirrorIdentityColumns(name, kind)
		local basicJson = util.TableToJSON({
			occupation = occupation,
			notes = notes,
			aka = aka,
			kind = kind
		}) or "{}"
		local actorCharId = tonumber(data.actorCharId) or 0

		local function afterSave()
			ix.cs.npd.AppendLog(profileId, createdBy, actorCharId, "basic",
				"Updated basic information", function()
					if (callback) then callback(true) end
				end)
		end

		if (isSQLite()) then
			sql.Query(string.format([[
				UPDATE `ix_cs_npd_profiles` SET
				`name` = %s, `nickname` = %s, `department` = %s, `pkz` = %s, `designation` = %s,
				`basic_json` = %s, `updated_at` = %d
				WHERE `profile_id` = %s
			]],
				sql.SQLStr(name), sql.SQLStr(nickname), sql.SQLStr(dept),
				sql.SQLStr(pkz), sql.SQLStr(des), sql.SQLStr(basicJson),
				os.time(), sql.SQLStr(profileId)
			))
			afterSave()
			return
		end

		local upd = mysql:Update("ix_cs_npd_profiles")
			upd:Update("name", name)
			upd:Update("nickname", nickname)
			upd:Update("department", dept)
			upd:Update("pkz", pkz)
			upd:Update("designation", des)
			upd:Update("basic_json", basicJson)
			upd:Update("updated_at", os.time())
			upd:Where("profile_id", profileId)
			upd:Callback(afterSave)
		upd:Execute()
	end)
end

hook.Add("CharacterLoaded", "ixCSNpdEnsure", function(character)
	if (ix.cs.npd and ix.cs.npd.EnsureForCharacter) then
		ix.cs.npd.EnsureForCharacter(character)
	end
end)

--- Keep NPD pay column aligned when Haven Wages updates payroll.
hook.Add("WagePayrollUpdated", "ixCSNpdPaySync", function(character, _payRate, _payAmount)
	if (ix.cs.npd and ix.cs.npd.SyncPayFromCharacter) then
		ix.cs.npd.SyncPayFromCharacter(character)
	end
end)

--- Build char_id → unsorted map from Helix characters (for access defaults).
local function LoadUnsortedCharMap(callback)
	local map = {}

	local function finish(rows)
		for _, row in ipairs(rows or {}) do
			local id = tonumber(row.id) or 0

			if (id > 0 and ix.cs.npd.IsUnsortedFaction(row.faction)) then
				map[id] = true
			end
		end

		if (callback) then callback(map) end
	end

	if (isSQLite()) then
		finish(sql.Query("SELECT `id`, `faction` FROM `ix_characters`") or {})
		return
	end

	if (!mysql) then
		if (callback) then callback(map) end
		return
	end

	local q = mysql:Select("ix_characters")
		q:Select("id")
		q:Select("faction")
		q:Callback(function(result)
			finish(result or {})
		end)
	q:Execute()
end

--- Apply current access defaults to dossiers that were never manually edited.
-- Unsorted faction → view/edit 6. Persists manual flags so future default changes
-- skip intentional overrides.
function ix.cs.npd.ApplyDefaultAccessLevels(callback)
	WithNpdTables(function(ok)
		if (!ok) then
			if (callback) then callback(false, 0) end
			return
		end

		LoadUnsortedCharMap(function(unsortedMap)
		local function process(rows)
			rows = NormalizeQueryRows(rows or {})
			local total = #rows
			local remaining = total
			local changed = 0

			if (total == 0) then
				if (callback) then callback(true, 0) end
				return
			end

			local function tick(didChange)
				if (didChange) then
					changed = changed + 1
				end

				remaining = remaining - 1

				if (remaining <= 0 and callback) then
					callback(true, changed)
				end
			end

			for _, row in ipairs(rows) do
				local settings = util.JSONToTable(row.settings_json or "") or {}
				local viewManual, editManual = InferLegacyManualFlags(row.view_level, row.edit_level, settings)
				local viewLevel = math.floor(tonumber(row.view_level) or 0)
				local editLevel = math.floor(tonumber(row.edit_level) or 0)
				local charId = tonumber(row.char_id) or 0
				local isUnsorted = unsortedMap[charId] == true
				local defView, defEdit = ix.cs.npd.DefaultAccessLevels(isUnsorted)
				local newView = viewLevel
				local newEdit = editLevel
				local dirty = false

				if (!viewManual) then
					if (viewLevel != defView) then
						newView = defView
						dirty = true
					end
				elseif (viewLevel < 1) then
					newView = defView
					dirty = true
				end

				if (!editManual) then
					if (editLevel != defEdit) then
						newEdit = defEdit
						dirty = true
					end
				elseif (editLevel < 1) then
					newEdit = defEdit
					dirty = true
				end

				if (settings.viewLevelManual != viewManual or settings.editLevelManual != editManual
					or settings.hidePay == nil) then
					dirty = true
				end

				if (!dirty) then
					tick(false)
					continue
				end

				local storeSettings = {
					hidePay = settings.hidePay == true,
					logMundaneAccess = settings.logMundaneAccess == true,
					canManagePayroll = settings.canManagePayroll == true,
					viewLevelManual = viewManual,
					editLevelManual = editManual
				}
				local json = util.TableToJSON(storeSettings) or "{}"
				local profileId = row.profile_id

				if (isSQLite()) then
					sql.Query(string.format(
						"UPDATE `ix_cs_npd_profiles` SET `view_level` = %d, `edit_level` = %d, `settings_json` = %s, `updated_at` = %d WHERE `profile_id` = %s",
						newView, newEdit, sql.SQLStr(json), os.time(), sql.SQLStr(profileId)
					))
					tick(true)
				else
					local upd = mysql:Update("ix_cs_npd_profiles")
						upd:Update("view_level", newView)
						upd:Update("edit_level", newEdit)
						upd:Update("settings_json", json)
						upd:Update("updated_at", os.time())
						upd:Where("profile_id", profileId)
						upd:Callback(function()
							tick(true)
						end)
					upd:Execute()
				end
			end
		end

		if (isSQLite()) then
			process(sql.Query("SELECT `profile_id`, `char_id`, `view_level`, `edit_level`, `settings_json` FROM `ix_cs_npd_profiles`") or {})
			return
		end

		local q = mysql:Select("ix_cs_npd_profiles")
			q:Callback(function(result)
				process(result or {})
			end)
		q:Execute()
		end) -- LoadUnsortedCharMap
	end)
end

-- Back-compat alias for older boot hooks / admin calls.
ix.cs.npd.RepairDefaultAccessLevels = ix.cs.npd.ApplyDefaultAccessLevels

hook.Add("InitializedPlugins", "ixCSNpdBackfill", function()
	-- Full schema backfill so offline characters appear in NPD (pay searchable/sortable).
	-- Delayed until after Helix DB connect + EnsureTables.
	timer.Create("ixCSNpdBackfill", 8, 1, function()
		if (!ix.cs.npd or !ix.cs.npd.RebuildAllFromCharacters) then return end

		ix.cs.npd.ApplyDefaultAccessLevels(function(_, changed)
			MsgN("[Haven CS] NPD access defaults applied (" .. tostring(changed or 0) .. " dossier(s) updated).")
			ix.cs.npd.RebuildAllFromCharacters(function(ok, count)
				MsgN("[Haven CS] NPD boot backfill: " .. tostring(count or 0) .. " dossier(s).")
			end)
		end)
	end)
end)

hook.Add("DatabaseConnected", "ixCSNpdBackfillOnDb", function()
	timer.Create("ixCSNpdBackfillDb", 5, 1, function()
		if (!ix.cs.npd or !ix.cs.npd.RebuildAllFromCharacters) then return end

		ix.cs.npd.ApplyDefaultAccessLevels(function(_, changed)
			ix.cs.npd.CountProfiles(function(count)
				if ((tonumber(count) or 0) > 0) then
					MsgN("[Haven CS] NPD has " .. tostring(count) .. " dossier(s); defaults synced on "
						.. tostring(changed or 0) .. ".")
					return
				end

				ix.cs.npd.RebuildAllFromCharacters(function(_, built)
					MsgN("[Haven CS] NPD empty — backfilled " .. tostring(built or 0) .. " dossier(s).")
				end)
			end)
		end)
	end)
end)

----------------------------------------------------------------
-- Universal Account persistence
----------------------------------------------------------------

ix.cs.ua = ix.cs.ua or {}

local function UaWithTables(cb)
	WithNpdTables(cb)
end

local function UaRowPublic(row)
	if (!row) then return nil end

	return {
		uaid = row.uaid,
		char_id = tonumber(row.char_id) or 0,
		password_set = row.password_set == true or tonumber(row.password_set) == 1,
		chess_name = row.chess_name or "",
		elo = tonumber(row.elo) or ix.cs.ua.STARTING_ELO,
		elo_games = tonumber(row.elo_games) or 0,
		token_epoch = tonumber(row.token_epoch) or 0,
		salt = row.salt,
		hash = row.hash
	}
end

local function NormalizeUaid(uaid)
	return string.gsub(tostring(uaid or ""), "%D", "")
end

--- Rewrite a drifted UA primary key (e.g. signed-32 overflow leftovers) to the canonical UAID.
local function MigrateUaidPrimaryKey(oldUaid, newUaid, callback)
	oldUaid = NormalizeUaid(oldUaid)
	newUaid = NormalizeUaid(newUaid)

	if (#oldUaid != 10 or #newUaid != 10 or oldUaid == newUaid) then
		if (callback) then callback(true) end
		return
	end

	UaWithTables(function(ok)
		if (!ok) then
			if (callback) then callback(false) end
			return
		end

		-- Canonical key already present — leave the legacy row alone.
		local probe = mysql:Select("ix_cs_ua")
			probe:Where("uaid", newUaid)
			probe:Limit(1)
			probe:Callback(function(existing)
				if (istable(existing) and existing[1]) then
					if (callback) then callback(true) end
					return
				end

				local upd = mysql:Update("ix_cs_ua")
					upd:Update("uaid", newUaid)
					upd:Update("updated_at", os.time())
					upd:Where("uaid", oldUaid)
					upd:Callback(function()
						if (callback) then callback(true) end
					end)
				upd:Execute()
			end)
		probe:Execute()
	end)
end

function ix.cs.ua.Load(uaid, callback)
	uaid = NormalizeUaid(uaid)

	if (#uaid != 10) then
		if (callback) then callback(nil) end
		return
	end

	UaWithTables(function(ok)
		if (!ok) then
			if (callback) then callback(nil) end
			return
		end

		local q = mysql:Select("ix_cs_ua")
			q:Where("uaid", uaid)
			q:Limit(1)
			q:Callback(function(result)
				if (callback) then callback(UaRowPublic(istable(result) and result[1] or nil)) end
			end)
		q:Execute()
	end)
end

--- Load UA row by Helix character id (survives UAID string mismatches / missing display).
function ix.cs.ua.LoadByCharId(charId, callback)
	charId = math.floor(tonumber(charId) or 0)

	if (charId < 1) then
		if (callback) then callback(nil) end
		return
	end

	UaWithTables(function(ok)
		if (!ok) then
			if (callback) then callback(nil) end
			return
		end

		local q = mysql:Select("ix_cs_ua")
			q:Where("char_id", charId)
			q:Limit(1)
			q:Callback(function(result)
				if (callback) then callback(UaRowPublic(istable(result) and result[1] or nil)) end
			end)
		q:Execute()
	end)
end

local function UaEnsureRow(uaid, charId, callback)
	uaid = NormalizeUaid(uaid)
	charId = math.floor(tonumber(charId) or 0)

	if (#uaid != 10 or charId < 1) then
		if (callback) then callback(nil) end
		return
	end

	local canonical = (ix.cs.ua.IdFromCharId and ix.cs.ua.IdFromCharId(charId)) or uaid

	ix.cs.ua.Load(canonical, function(row)
		if (row) then
			if (callback) then callback(row) end
			return
		end

		-- Existing row under this character with a different UAID key (legacy / drift).
		ix.cs.ua.LoadByCharId(charId, function(byChar)
			if (byChar) then
				local oldKey = NormalizeUaid(byChar.uaid)

				if (oldKey != "" and oldKey != canonical) then
					MigrateUaidPrimaryKey(oldKey, canonical, function()
						ix.cs.ua.Load(canonical, function(migrated)
							if (callback) then callback(migrated or byChar) end
						end)
					end)
					return
				end

				if (callback) then callback(byChar) end
				return
			end

			local now = os.time()
			local salt = ix.cs.NewPasswordSalt()
			local q = mysql:Insert("ix_cs_ua")
				q:Insert("uaid", canonical)
				q:Insert("char_id", charId)
				q:Insert("salt", salt)
				q:Insert("hash", "")
				q:Insert("password_set", 0)
				q:Insert("chess_name", "")
				q:Insert("elo", ix.cs.ua.STARTING_ELO)
				q:Insert("elo_games", 0)
				q:Insert("token_epoch", 0)
				q:Insert("updated_at", now)
				q:Callback(function()
					ix.cs.ua.Load(canonical, callback)
				end)
			q:Execute()
		end)
	end)
end

function ix.cs.ua.SetPassword(uaid, password, client, callback)
	uaid = NormalizeUaid(uaid)
	password = tostring(password or "")
	local char = IsValid(client) and client:GetCharacter() or nil
	local myId = char and ix.cs.ua.IdFromCharacter(char)
	local session = ix.cs.machines and ix.cs.machines.PeekSession and ix.cs.machines.PeekSession(client)
	local signedInAs = session and istable(session.ua) and session.ua.authenticated == true
		and NormalizeUaid(session.ua.uaid) == uaid
	local ownsUa = myId and myId == uaid

	-- First-time create: owning Helix character only. Later changes: owner or signed-in UA.
	if (#uaid != 10 or (!ownsUa and !signedInAs)) then
		if (callback) then callback(false, "UAID must match your character, or sign in as that UA first.") end
		return
	end

	if (#password < 3) then
		if (callback) then callback(false, "Password must be at least 3 characters.") end
		return
	end

	local ownerCharId = ownsUa and char:GetID() or (tonumber(session.ua.charId) or 0)

	local function applyPassword(row)
		if (!row) then
			if (callback) then callback(false, "Could not create UA.") end
			return
		end

		local salt = ix.cs.NewPasswordSalt()
		local hash = ix.cs.HashPassword(password, salt)
		local epoch = (tonumber(row.token_epoch) or 0) + 1
		local upd = mysql:Update("ix_cs_ua")
			upd:Update("salt", salt)
			upd:Update("hash", hash)
			upd:Update("password_set", 1)
			upd:Update("token_epoch", epoch)
			upd:Update("updated_at", os.time())
			upd:Where("uaid", uaid)
			upd:Callback(function()
				if (ix.cs.machines and ix.cs.machines.InvalidateUaSessions) then
					ix.cs.machines.InvalidateUaSessions(uaid, epoch)
				end

				if (callback) then callback(true) end
			end)
		upd:Execute()
	end

	if (ownsUa) then
		UaEnsureRow(uaid, ownerCharId, applyPassword)
	else
		ix.cs.ua.Load(uaid, applyPassword)
	end
end

local function FinishUaSessionProps(uaid, row, callback)
	local ownerCharId = tonumber(row.char_id) or 0

	ix.cs.npd.ResolveClearanceForCharId(ownerCharId, function(clearance)
		if (callback) then
			callback(true, {
				uaid = uaid,
				charId = ownerCharId,
				clearance = clearance,
				chessName = row.chess_name or "",
				elo = tonumber(row.elo) or ix.cs.ua.STARTING_ELO,
				tokenEpoch = tonumber(row.token_epoch) or 0
			})
		end
	end)
end

--- Rebuild a UA session from OS-account remember-me (token_epoch must still match).
-- Identity is the remembered UAID only — not the Helix character currently seated.
function ix.cs.ua.RestoreRemember(uaid, tokenEpoch, client, callback)
	uaid = NormalizeUaid(uaid)
	tokenEpoch = tonumber(tokenEpoch) or 0

	if (#uaid != 10) then
		if (callback) then callback(false, "Invalid UAID.") end
		return
	end

	if (!IsValid(client) or !client:GetCharacter()) then
		if (callback) then callback(false, "No character.") end
		return
	end

	ix.cs.ua.Load(uaid, function(row)
		if (!row) then
			if (callback) then callback(false, "UA not found.") end
			return
		end

		if (!(row.password_set == true or row.password_set == 1) or row.hash == "") then
			if (callback) then callback(false, "Password reset required.") end
			return
		end

		if ((tonumber(row.token_epoch) or 0) != tokenEpoch) then
			if (callback) then callback(false, "Remember-me expired.") end
			return
		end

		FinishUaSessionProps(uaid, row, callback)
	end)
end

--- Sign in with UAID + password. Any operator who knows the credentials may sign in;
-- terminals do not check which Helix character is seated.
function ix.cs.ua.Authenticate(uaid, password, client, callback)
	uaid = NormalizeUaid(uaid)
	password = tostring(password or "")
	local char = IsValid(client) and client:GetCharacter() or nil

	if (!char) then
		if (callback) then callback(false, "No character.") end
		return
	end

	if (#uaid != 10) then
		if (callback) then callback(false, "Invalid UAID.") end
		return
	end

	local function afterRow(row)
		if (!row) then
			if (callback) then callback(false, "UA not found.") end
			return
		end

		if (!(row.password_set == true or row.password_set == 1) or row.hash == "") then
			if (callback) then callback(false, "CREATE_PASSWORD") end
			return
		end

		if (ix.cs.HashPassword(password, row.salt) != row.hash) then
			if (callback) then callback(false, "Incorrect password.") end
			return
		end

		FinishUaSessionProps(uaid, row, callback)
	end

	ix.cs.ua.Load(uaid, function(row)
		if (row) then
			afterRow(row)
			return
		end

		-- Brand-new UA row: only the Helix character that owns this UAID may create it.
		local myId = ix.cs.ua.IdFromCharacter(char)

		if (!myId or myId != uaid) then
			if (callback) then callback(false, "UA not found.") end
			return
		end

		UaEnsureRow(uaid, char:GetID(), function(created)
			afterRow(created)
		end)
	end)
end

function ix.cs.ua.SetChessName(uaid, name, callback)
	local okName, err = ix.cs.ua.ValidateChessName(name)

	if (!okName) then
		if (callback) then callback(false, err) end
		return
	end

	local upd = mysql:Update("ix_cs_ua")
		upd:Update("chess_name", okName)
		upd:Update("updated_at", os.time())
		upd:Where("uaid", uaid)
		upd:Callback(function()
			if (callback) then callback(true, okName) end
		end)
	upd:Execute()
end

function ix.cs.ua.ForceResetPassword(uaid, callback, charId)
	uaid = NormalizeUaid(uaid)
	charId = math.floor(tonumber(charId) or 0)

	if (#uaid != 10 and charId < 1) then
		if (callback) then callback(false, "Invalid UAID.") end
		return
	end

	-- Prefer the deterministic UAID for this character when NPD provides charId.
	if (charId >= 1 and ix.cs.ua.IdFromCharId) then
		uaid = ix.cs.ua.IdFromCharId(charId) or uaid
	end

	local function applyReset(row)
		if (!row) then
			if (callback) then callback(false, "UA not found.") end
			return
		end

		local rowUaid = NormalizeUaid(row.uaid or uaid)
		local epoch = (tonumber(row.token_epoch) or 0) + 1
		local upd = mysql:Update("ix_cs_ua")
			upd:Update("hash", "")
			upd:Update("password_set", 0)
			upd:Update("token_epoch", epoch)
			upd:Update("updated_at", os.time())
			upd:Where("uaid", rowUaid)
			upd:Callback(function()
				-- Sign out UA apps / remember-me; old password tokens are dead.
				if (ix.cs.machines and ix.cs.machines.InvalidateUaSessions) then
					ix.cs.machines.InvalidateUaSessions(rowUaid, epoch, "Your Universal Account password was reset. Sign in again.")
				end

				if (callback) then callback(true) end
			end)
		upd:Execute()
	end

	-- Ensure a row exists (NPD always shows a UAID; the DB row may not until first sign-in).
	if (charId >= 1 and #uaid == 10) then
		UaEnsureRow(uaid, charId, applyReset)
		return
	end

	ix.cs.ua.Load(uaid, function(row)
		if (row) then
			applyReset(row)
			return
		end

		if (charId >= 1) then
			ix.cs.ua.LoadByCharId(charId, applyReset)
			return
		end

		if (callback) then callback(false, "UA not found.") end
	end)
end

function ix.cs.ua.ApplyElo(uaid, newElo, callback)
	ix.cs.ua.Load(uaid, function(row)
		if (!row) then
			if (callback) then callback(false) end
			return
		end

		local u = mysql:Update("ix_cs_ua")
			u:Update("elo", math.max(100, math.floor(tonumber(newElo) or row.elo)))
			u:Update("elo_games", (tonumber(row.elo_games) or 0) + 1)
			u:Update("updated_at", os.time())
			u:Where("uaid", uaid)
			u:Callback(function()
				if (callback) then callback(true) end
			end)
		u:Execute()
	end)
end

hook.Add("CharacterLoaded", "ixCSUaIdCard", function(character)
	if (!character) then return end

	local uaid = ix.cs.ua.IdFromCharacter(character)

	if (!uaid) then return end

	character:SetData("csUaid", uaid)

	local inv = character:GetInventory()

	if (!inv) then return end

	for _, item in pairs(inv:GetItems() or {}) do
		local match = item.isIDCard == true
			or (item.base == "base_cards")
			or (item.GetData and item:GetData("charId") == character:GetID())

		if (match and item.SetData) then
			item:SetData("uaid", uaid)
		end
	end
end)
