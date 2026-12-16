-- Server: Player Core handbook index + chunked body delivery.

if (!SERVER) then return end

local HB = ix.handbook

HB.CHUNK_SIZE = 3072 -- ~3 KB payload per net message
HB.MAX_CONCURRENT_BODIES = 2

util.AddNetworkString("ixHandbookIndexReq")
util.AddNetworkString("ixHandbookIndexChunk")
util.AddNetworkString("ixHandbookBodyReq")
util.AddNetworkString("ixHandbookBodyChunk")

local function getLazyArticles()
	local out = {}

	for _, art in pairs(HB.list or {}) do
		if (HB.IsLazyBody(art)) then
			out[#out + 1] = art
		end
	end

	table.sort(out, function(a, b)
		if (a.sort == b.sort) then
			return (a.title or "") < (b.title or "")
		end

		return (a.sort or 0) < (b.sort or 0)
	end)

	return out
end

local function ensureHash(art)
	if (!istable(art)) then return nil end

	if (isstring(art.contentHash) and art.contentHash != "") then
		return art.contentHash
	end

	local body = (HB._lazyBodies and HB._lazyBodies[art.id]) or art.body or ""

	if (body != "" and util.SHA256) then
		art.contentHash = util.SHA256(body)
	end

	return art.contentHash
end

--- Send full lazy-article index to a client (chunked JSON rows).
function HB.SendIndexTo(client)
	if (!IsValid(client)) then return end

	local arts = getLazyArticles()
	local rows = {}

	for _, art in ipairs(arts) do
		ensureHash(art)
		rows[#rows + 1] = HB.BuildIndexEntry(art)
	end

	local payload = util.TableToJSON(rows) or "[]"
	local compressed = util.Compress(payload) or payload
	local useCompress = compressed != payload and #compressed < #payload
	local data = useCompress and compressed or payload
	local total = math.max(1, math.ceil(#data / HB.CHUNK_SIZE))

	for seq = 1, total do
		local startIdx = (seq - 1) * HB.CHUNK_SIZE + 1
		local chunk = string.sub(data, startIdx, startIdx + HB.CHUNK_SIZE - 1)

		net.Start("ixHandbookIndexChunk")
			net.WriteUInt(seq, 16)
			net.WriteUInt(total, 16)
			net.WriteBool(useCompress)
			net.WriteUInt(#chunk, 16)
			net.WriteData(chunk, #chunk)
		net.Send(client)
	end
end

local pendingBodies = {} -- [steamid64] = queue of ids

local function sendBodyChunks(client, id)
	local art = HB.Get(id)

	if (!art or !HB.IsLazyBody(art)) then
		return
	end

	local body = (HB._lazyBodies and HB._lazyBodies[id]) or art.body or ""
	local hash = ensureHash(art) or ""

	if (body == "") then
		return
	end

	local compressed = util.Compress(body) or body
	local useCompress = #compressed < #body
	local data = useCompress and compressed or body
	local total = math.max(1, math.ceil(#data / HB.CHUNK_SIZE))

	for seq = 1, total do
		local startIdx = (seq - 1) * HB.CHUNK_SIZE + 1
		local chunk = string.sub(data, startIdx, startIdx + HB.CHUNK_SIZE - 1)

		net.Start("ixHandbookBodyChunk")
			net.WriteString(id)
			net.WriteString(hash)
			net.WriteUInt(seq, 16)
			net.WriteUInt(total, 16)
			net.WriteBool(useCompress)
			net.WriteUInt(#chunk, 16)
			net.WriteData(chunk, #chunk)
		net.Send(client)
	end
end

local function pumpBodyQueue(client)
	if (!IsValid(client)) then return end

	local sid = client:SteamID64()
	local queue = pendingBodies[sid]

	if (!istable(queue) or #queue == 0) then
		return
	end

	local id = table.remove(queue, 1)
	sendBodyChunks(client, id)

	if (#queue > 0) then
		timer.Simple(0.05, function()
			if (IsValid(client)) then
				pumpBodyQueue(client)
			end
		end)
	end
end

net.Receive("ixHandbookIndexReq", function(_, client)
	if (!IsValid(client)) then return end

	HB.SendIndexTo(client)
end)

net.Receive("ixHandbookBodyReq", function(_, client)
	if (!IsValid(client)) then return end

	local count = net.ReadUInt(8)
	count = math.Clamp(count or 0, 0, 32)

	local sid = client:SteamID64()
	pendingBodies[sid] = pendingBodies[sid] or {}

	for _ = 1, count do
		local id = string.lower(string.Trim(net.ReadString() or ""))

		if (id != "" and HB.Get(id) and HB.IsLazyBody(HB.Get(id))) then
			local already = false

			for _, qid in ipairs(pendingBodies[sid]) do
				if (qid == id) then
					already = true
					break
				end
			end

			if (!already) then
				pendingBodies[sid][#pendingBodies[sid] + 1] = id
			end
		end
	end

	pumpBodyQueue(client)
end)
