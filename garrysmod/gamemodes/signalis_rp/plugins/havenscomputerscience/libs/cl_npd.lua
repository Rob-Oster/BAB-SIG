--[[
	Client-side National Personnel Database index cache.

	Server pushes only rows the seated character's clearance can view
	(view_level ≤ clearance). Search / sort / page run locally — same idea
	as the detailed-descriptions roster cache.
]]

if (!CLIENT) then return end

ix.cs = ix.cs or {}
ix.cs.npdClient = ix.cs.npdClient or {}

local PAGE_SIZE = 40

local cache = {
	rows = {},
	clearance = 0,
	canManagePayroll = false,
	synced = false,
	syncing = false,
	error = nil,
	revision = 0,
	pending = {},
	charId = 0
}

local SORT_GET = {
	name = function(r) return string.lower(tostring(r.name or "")) end,
	pay = function(r) return tonumber(r.payPerPeriod) or -1 end,
	view = function(r) return tonumber(r.viewAccessLevel) or 0 end,
	edit = function(r) return tonumber(r.editAccessLevel) or 0 end,
	charges = function(r) return tonumber(r.criminalCharges) or 0 end,
	strikes = function(r) return tonumber(r.criminalStrikes) or 0 end
}

function ix.cs.npdClient.Clear()
	cache.rows = {}
	cache.clearance = 0
	cache.canManagePayroll = false
	cache.synced = false
	cache.syncing = false
	cache.error = nil
	cache.pending = {}
	cache.revision = cache.revision + 1
end

--- Drop cache when the local character changes (clearance is per-character).
function ix.cs.npdClient.EnsureForLocalCharacter()
	local char = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()
	local id = char and char:GetID() or 0

	if (cache.charId != id) then
		ix.cs.npdClient.Clear()
		cache.charId = id
	end
end

function ix.cs.npdClient.GetMeta()
	ix.cs.npdClient.EnsureForLocalCharacter()

	return {
		clearance = cache.clearance,
		canManagePayroll = cache.canManagePayroll == true,
		synced = cache.synced,
		syncing = cache.syncing,
		error = cache.error,
		status = cache.status,
		total = #cache.rows,
		revision = cache.revision,
		charId = cache.charId
	}
end

--- Filter / sort / page the cached index. No network.
function ix.cs.npdClient.Query(opts)
	ix.cs.npdClient.EnsureForLocalCharacter()
	opts = opts or {}
	local query = string.lower(string.Trim(tostring(opts.query or "")))
	local sortId = opts.sort or "name"
	local desc = opts.desc == true
	local page = math.max(1, math.floor(tonumber(opts.page) or 1))
	local getter = SORT_GET[sortId] or SORT_GET.name

	local filtered = {}

	for _, row in ipairs(cache.rows) do
		if (query != "") then
			-- Nickname / AKA only if present on the dossier index (Helix/F3 nicknames are stripped server-side).
			local blob = string.lower(table.concat({
				tostring(row.name or ""),
				tostring(row.nickname or ""),
				table.concat(istable(row.aka) and row.aka or {}, " "),
				tostring(row.pkz or ""),
				tostring(row.designation or ""),
				tostring(row.department or "")
			}, " "))

			if (!string.find(blob, query, 1, true)) then
				continue
			end
		end

		filtered[#filtered + 1] = row
	end

	table.sort(filtered, function(a, b)
		local av, bv = getter(a), getter(b)

		if (isstring(av) or isstring(bv)) then
			av, bv = tostring(av or ""), tostring(bv or "")
			if (desc) then return av > bv end
			return av < bv
		end

		av, bv = tonumber(av) or 0, tonumber(bv) or 0
		if (desc) then return av > bv end
		return av < bv
	end)

	local total = #filtered
	local pages = math.max(1, math.ceil(total / PAGE_SIZE))
	page = math.Clamp(page, 1, pages)

	local startIdx = (page - 1) * PAGE_SIZE + 1
	local chunk = {}

	for i = startIdx, math.min(startIdx + PAGE_SIZE - 1, total) do
		chunk[#chunk + 1] = filtered[i]
	end

	return {
		ok = cache.synced and cache.error == nil,
		error = cache.error,
		syncing = cache.syncing,
		synced = cache.synced,
		clearance = cache.clearance,
		canManagePayroll = cache.canManagePayroll == true,
		page = page,
		pageSize = PAGE_SIZE,
		total = total,
		pages = pages,
		sort = sortId,
		desc = desc,
		rows = chunk,
		revision = cache.revision
	}
end

-- Different characters have different clearances — drop the cache on switch.
hook.Add("PlayerLoadedCharacter", "ixCSNpdClientClear", function(client)
	if (client != LocalPlayer()) then
		return
	end

	ix.cs.npdClient.Clear()
end)

-- Admin/staff changed this character's NPD clearance — wipe the privileged index.
net.Receive("ixCSNpdClearanceChanged", function()
	local level = net.ReadUInt(3)
	ix.cs.npdClient.Clear()
	cache.clearance = level
	hook.Run("ixCSNpdClearanceChanged", level)
end)

net.Receive("ixCSNpdIndexSync", function()
	local phase = net.ReadString()

	if (phase == "begin") then
		local ok = net.ReadBool()
		local err = net.ReadString()
		local clearance = net.ReadUInt(3)
		local _total = net.ReadUInt(16)
		local canManagePayroll = net.ReadBool()

		-- Always replace the local index for the clearance being synced.
		cache.syncing = true
		cache.synced = false
		cache.clearance = clearance
		cache.canManagePayroll = canManagePayroll == true
		cache.pending = {}
		cache.rows = {}
		cache.error = nil

		if (!ok) then
			cache.error = (err != "" and err) or "NPD sync failed."
		elseif (err != "") then
			-- Soft status (e.g. dossier backfill in progress) — not a hard failure.
			cache.error = nil
			cache.status = err
		else
			cache.error = nil
			cache.status = nil
		end

		hook.Run("ixCSNpdIndexProgress", ix.cs.npdClient.GetMeta())
		return
	end

	if (phase == "chunk") then
		local batch = net.ReadTable() or {}

		for _, row in ipairs(batch) do
			if (istable(row) and row.profileId) then
				cache.pending[#cache.pending + 1] = row
			end
		end

		hook.Run("ixCSNpdIndexProgress", ix.cs.npdClient.GetMeta())
		return
	end

	if (phase == "end") then
		cache.rows = cache.pending
		cache.pending = {}
		cache.syncing = false
		cache.synced = cache.error == nil
		cache.revision = cache.revision + 1

		hook.Run("ixCSNpdIndexUpdated", ix.cs.npdClient.GetMeta())
	end
end)
