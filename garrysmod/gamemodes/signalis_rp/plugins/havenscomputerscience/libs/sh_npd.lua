--[[
	Shared NPD constants (BRAND tags, entry text caps).
]]

ix.cs = ix.cs or {}
ix.cs.npd = ix.cs.npd or {}

ix.cs.npd.MAX_CLEARANCE = ix.cs.npd.MAX_CLEARANCE or 6

--- Max characters for BRAND notes and Service Record details (server truncates).
ix.cs.npd.ENTRY_NOTES_MAX = 10000
ix.cs.npd.ENTRY_BODY_MAX = 10000
--- Max characters for dossier Basic Information notes (client + server).
ix.cs.npd.BASIC_NOTES_MAX = 2000
--- Infraction tiers: -1 commendation (reduces strikes), 0 note, 1–4 crimes (charges).
ix.cs.npd.BRAND_TIER_MIN = -1
ix.cs.npd.BRAND_TIER_MAX = 4
ix.cs.npd.FOLDER_MAX = 160

--- Folder path: "Case/Homicides" → nested folders. Trim, strip empties, cap length.
function ix.cs.npd.NormalizeFolder(path)
	path = string.gsub(tostring(path or ""), "\\", "/")
	local parts = {}

	for segment in string.gmatch(path, "[^/]+") do
		segment = string.Trim(segment)

		if (segment != "") then
			parts[#parts + 1] = string.sub(segment, 1, 48)
		end

		if (#parts >= 8) then
			break
		end
	end

	local joined = table.concat(parts, "/")

	return string.sub(joined, 1, tonumber(ix.cs.npd.FOLDER_MAX) or 160)
end

function ix.cs.npd.FolderSegments(path)
	path = ix.cs.npd.NormalizeFolder(path)
	local parts = {}

	if (path == "") then
		return parts
	end

	for segment in string.gmatch(path, "[^/]+") do
		parts[#parts + 1] = segment
	end

	return parts
end

--- Preset tags selectable when filing a B.R.A.N.D. entry.
ix.cs.npd.BRAND_TAGS = {
	"Criminal Offense",
	"Incident",
	"Interrogation",
	"Note",
	"Commendation",
	"Award",
	"Service Record"
}

--- Dossier stream pacing (shared reliable channel with index sync / image bands / UI).
-- Keep payloads small and spaced so other CS net traffic is not starved.
ix.cs.npd.PROFILE_CHUNK_BYTES = 8000
ix.cs.npd.PROFILE_CHUNK_MAX_ROWS = 5
ix.cs.npd.PROFILE_CHUNK_DELAY = 0.10

--- Normalize a tag list from net/UI/DB (dedupe, trim, cap count/length).
function ix.cs.npd.NormalizeTags(raw)
	local out, seen = {}, {}
	local list = raw

	if (isstring(raw) and raw != "") then
		local decoded = util.JSONToTable(raw)
		list = istable(decoded) and decoded or {raw}
	elseif (!istable(raw)) then
		list = {}
	end

	for _, tag in ipairs(list) do
		tag = string.Trim(tostring(tag or ""))

		if (tag == "" or #tag > 48) then
			continue
		end

		local key = string.lower(tag)

		if (seen[key]) then
			continue
		end

		seen[key] = true
		out[#out + 1] = tag

		if (#out >= 8) then
			break
		end
	end

	return out
end

function ix.cs.npd.EncodeTags(tags)
	return util.TableToJSON(ix.cs.npd.NormalizeTags(tags)) or "[]"
end

function ix.cs.npd.DecodeTags(tagsJson, legacyFamily)
	local tags = ix.cs.npd.NormalizeTags(tagsJson)

	if (#tags == 0 and isstring(legacyFamily) and legacyFamily != "") then
		-- Legacy single "family" string → one tag.
		tags = ix.cs.npd.NormalizeTags({legacyFamily})
	end

	return tags
end

function ix.cs.npd.FormatTags(tags)
	tags = ix.cs.npd.NormalizeTags(tags)

	if (#tags == 0) then
		return ""
	end

	return table.concat(tags, ", ")
end

--- Snapshot current in-game Heimat date for durable log stamps.
function ix.cs.npd.CaptureHeimatJson()
	if (!ix.date or !ix.date.GetSerialized) then
		return ""
	end

	return util.TableToJSON(ix.date.GetSerialized()) or ""
end

--- Resolve a Heimat date object from stored JSON, or approximate from a unix stamp.
function ix.cs.npd.ResolveHeimatDate(heimatJson, unixFallback)
	if (isstring(heimatJson) and heimatJson != "" and ix.date and ix.date.Construct) then
		local decoded = util.JSONToTable(heimatJson)

		if (istable(decoded)) then
			local ok, date = pcall(ix.date.Construct, decoded)

			if (ok and date) then
				return date
			end
		end
	end

	unixFallback = tonumber(unixFallback) or 0

	-- Legacy rows: walk the live Heimat clock back by real elapsed time / timescale.
	if (unixFallback > 0 and ix.date and ix.date.Get and ix.date.timeScale) then
		local realDelta = os.time() - unixFallback
		local scale = tonumber(ix.date.timeScale) or 60

		if (scale < 1) then
			scale = 60
		end

		local gameMinutes = realDelta / scale
		local ok, past = pcall(function()
			return ix.date.Get():copy():addminutes(-gameMinutes)
		end)

		if (ok and past) then
			return past
		end
	end
end

--- Display stamp matching the desktop tray clock (date + MHST/NHST/HST).
function ix.cs.npd.FormatHeimatStamp(heimatJson, unixFallback)
	local date = ix.cs.npd.ResolveHeimatDate(heimatJson, unixFallback)

	if (!date) then
		return "?"
	end

	local datePart = (ix.date.GetFormatted and ix.date.GetFormatted("%d/%m/%Y", date))
		or (date.fmt and date:fmt("%d/%m/%Y"))
		or "?"
	local timePart = (ix.date.GetHeimatTimeString and ix.date.GetHeimatTimeString(false, date)) or "?"

	return datePart .. " · " .. timePart
end
