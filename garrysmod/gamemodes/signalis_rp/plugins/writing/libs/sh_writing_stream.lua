-- Paper open/send helpers.
-- Small docs use a captured raw netstream.Start (never wrap the global — that hung
-- the server with spy's wrapper). Large docs use JSON string chunks over native net.

ix.writing = ix.writing or {}

ix.writing.VIEW_PAPER_NET_BUDGET = 28000
ix.writing.VIEW_PAPER_STREAM_DELAY = 0.05
ix.writing.VIEW_PAPER_STRING_CHUNK = 24000

ix.writing.VIEW_PAPER_STREAM = {
	META = 0,
	PAGES = 1,
	DONE = 2,
}

function ix.writing.EstimateTableNetBytes(tbl)
	if (tbl == nil) then
		return 0
	end

	local ok, json = pcall(util.TableToJSON, tbl)

	if (ok and isstring(json)) then
		return #json
	end

	return 0
end

-- Always return a fresh numeric-keyed pages table (never the live shadow reference).
function ix.writing.CopyPagesNumeric(pages)
	local out = {}

	for idx, content in pairs(pages or {}) do
		local numIdx = tonumber(idx)

		if (numIdx != nil) then
			out[numIdx] = content
		end
	end

	return out
end

function ix.writing.BuildViewPaperMeta(maxPages, startFromPage0, backgroundPhoto, itemID, bEditable)
	return {
		maxPages = math.max(1, tonumber(maxPages) or 1),
		startFromPage0 = startFromPage0 == true or startFromPage0 == 1,
		backgroundPhoto = backgroundPhoto,
		itemID = tonumber(itemID) or 0,
		bEditable = bEditable == true or bEditable == 1,
	}
end

if (SERVER) then
	util.AddNetworkString("ixWritingViewPaperStream")

	-- Capture before zzhavenspyequipment (or anyone else) wraps netstream.Start.
	if (!isfunction(ix.writing._rawNetstreamStart)) then
		ix.writing._rawNetstreamStart = netstream.Start
	end

	ix.writing._viewPaperQueue = ix.writing._viewPaperQueue or {}
	ix.writing._viewPaperQueueBusy = ix.writing._viewPaperQueueBusy or {}
	ix.writing._viewPaperPumpScheduled = ix.writing._viewPaperPumpScheduled or {}

	local function streamClientIndex(client)
		return IsValid(client) and client:EntIndex() or 0
	end

	local function pumpViewPaperQueue(client)
		if (!IsValid(client)) then
			return
		end

		local idx = streamClientIndex(client)

		if (ix.writing._viewPaperQueueBusy[idx]) then
			return
		end

		local queue = ix.writing._viewPaperQueue[idx]

		if (!queue or #queue == 0) then
			return
		end

		local job = table.remove(queue, 1)

		ix.writing._viewPaperQueueBusy[idx] = true

		local ok, err = pcall(job.fn)

		if (!ok) then
			ErrorNoHalt("[writing] View paper stream part failed: " .. tostring(err) .. "\n")
			ix.writing._viewPaperQueue[idx] = {}
			ix.writing._viewPaperQueueBusy[idx] = nil

			return
		end

		timer.Simple(job.delay or ix.writing.VIEW_PAPER_STREAM_DELAY, function()
			ix.writing._viewPaperQueueBusy[idx] = nil

			if (IsValid(client)) then
				pumpViewPaperQueue(client)
			end
		end)
	end

	local function scheduleViewPaperPump(client)
		if (!IsValid(client)) then
			return
		end

		local idx = streamClientIndex(client)

		if (ix.writing._viewPaperPumpScheduled[idx]) then
			return
		end

		ix.writing._viewPaperPumpScheduled[idx] = true

		timer.Simple(0, function()
			ix.writing._viewPaperPumpScheduled[idx] = nil

			if (IsValid(client)) then
				pumpViewPaperQueue(client)
			end
		end)
	end

	local function queueViewPaperSend(client, fn, delay)
		if (!IsValid(client) or !isfunction(fn)) then
			return
		end

		local idx = streamClientIndex(client)
		ix.writing._viewPaperQueue[idx] = ix.writing._viewPaperQueue[idx] or {}
		ix.writing._viewPaperQueue[idx][#ix.writing._viewPaperQueue[idx] + 1] = {
			fn = fn,
			delay = delay or ix.writing.VIEW_PAPER_STREAM_DELAY,
		}
	end

	local function sendViewPaperStreamPart(client, phase, payload)
		if (!IsValid(client)) then
			return
		end

		net.Start("ixWritingViewPaperStream")
			net.WriteUInt(phase or ix.writing.VIEW_PAPER_STREAM.META, 4)
			net.WriteString(isstring(payload) and payload or util.TableToJSON(payload or {}) or "{}")
		net.Send(client)
	end

	local function splitJsonString(json)
		json = tostring(json or "")
		local chunkSize = ix.writing.VIEW_PAPER_STRING_CHUNK
		local chunks = {}

		if (json == "") then
			return { "" }
		end

		for i = 1, #json, chunkSize do
			chunks[#chunks + 1] = string.sub(json, i, i + chunkSize - 1)
		end

		return chunks
	end

	function ix.writing.StreamViewPaper(client, maxPages, startFromPage0, backgroundPhoto, itemID, pages, bEditable)
		if (!IsValid(client)) then
			return
		end

		pages = ix.writing.CopyPagesNumeric(pages)
		local meta = ix.writing.BuildViewPaperMeta(maxPages, startFromPage0, backgroundPhoto, itemID, bEditable)
		local editableBit = meta.bEditable and 1 or 0
		local payloadBytes = ix.writing.EstimateTableNetBytes(meta) + ix.writing.EstimateTableNetBytes(pages)
		local rawStart = ix.writing._rawNetstreamStart

		-- Normal papers/books: one netstream message via the pre-wrapper function.
		if (payloadBytes <= ix.writing.VIEW_PAPER_NET_BUDGET and isfunction(rawStart)) then
			rawStart(
				client,
				"ixViewPaper",
				meta.maxPages,
				meta.startFromPage0,
				meta.backgroundPhoto,
				meta.itemID,
				pages,
				editableBit
			)

			return
		end

		-- Large payloads: JSON string chunks (avoids net.WriteTable key/type loss).
		local ok, pagesJson = pcall(util.TableToJSON, pages)

		if (!ok or !isstring(pagesJson)) then
			ErrorNoHalt("[writing] Failed to encode pages for item " .. tostring(itemID) .. "\n")
			pagesJson = "{}"
		end

		local idx = streamClientIndex(client)
		ix.writing._viewPaperQueue[idx] = {}
		ix.writing._viewPaperQueueBusy[idx] = nil

		queueViewPaperSend(client, function()
			sendViewPaperStreamPart(client, ix.writing.VIEW_PAPER_STREAM.META, meta)
		end)

		for _, piece in ipairs(splitJsonString(pagesJson)) do
			queueViewPaperSend(client, function()
				sendViewPaperStreamPart(client, ix.writing.VIEW_PAPER_STREAM.PAGES, piece)
			end)
		end

		queueViewPaperSend(client, function()
			sendViewPaperStreamPart(client, ix.writing.VIEW_PAPER_STREAM.DONE, {})
		end)

		scheduleViewPaperPump(client)
	end

	function ix.writing.OpenPaperForClient(client, maxPages, startFromPage0, backgroundPhoto, itemID, pages, bEditable)
		if (!IsValid(client)) then
			return
		end

		-- Snapshot pages now — do not let a later shadow mutate what we send.
		pages = ix.writing.CopyPagesNumeric(pages)

		timer.Simple(0, function()
			if (IsValid(client)) then
				ix.writing.StreamViewPaper(client, maxPages, startFromPage0, backgroundPhoto, itemID, pages, bEditable)
			end
		end)
	end
end

if (CLIENT) then
	ix.writing._pendingViewPaper = ix.writing._pendingViewPaper or {}

	local function resetPendingViewPaper()
		ix.writing._pendingViewPaper = {
			meta = nil,
			json = "",
		}
	end

	function ix.writing.OpenViewPaperUI(maxPages, startFromPage0, backgroundPhoto, itemID, pages, bEditable)
		local plugin = ix.plugin.Get("writing")

		if (!plugin) then
			return
		end

		bEditable = tobool(bEditable)
		startFromPage0 = tobool(startFromPage0)
		pages = ix.writing.CopyPagesNumeric(pages)

		if (plugin.NormalizeWritingPages) then
			pages = plugin:NormalizeWritingPages(pages, startFromPage0)
		end

		if (bEditable and plugin.PlayerHasWritingTool and !plugin:PlayerHasWritingTool(LocalPlayer())) then
			LocalPlayer():Notify("You need a pen or pencil to write on that.")

			return
		end

		if (bEditable) then
			local panel = vgui.Create("ixPaperEdit")
			panel.maxPages = maxPages
			panel.startFromPage0 = startFromPage0
			panel:SetPages(table.Copy(pages))
			panel:SetEditable(bEditable)
			panel:SetItemID(itemID)
		else
			local panel = vgui.Create("ixPaperView")
			panel.pages = table.Copy(pages)
			panel.maxPages = maxPages
			panel.startFromPage0 = startFromPage0

			if (backgroundPhoto) then
				panel.img_bg:SetImage(backgroundPhoto)
			end

			panel:SetItemID(itemID)
			panel:OpenToFirstPage()
		end
	end

	local function finalizePendingViewPaper()
		local pending = ix.writing._pendingViewPaper
		local meta = pending and pending.meta

		if (!istable(meta)) then
			resetPendingViewPaper()

			return
		end

		local pages = {}
		local ok, decoded = pcall(util.JSONToTable, pending.json or "{}")

		if (ok and istable(decoded)) then
			pages = ix.writing.CopyPagesNumeric(decoded)
		end

		resetPendingViewPaper()

		ix.writing.OpenViewPaperUI(
			meta.maxPages,
			meta.startFromPage0,
			meta.backgroundPhoto,
			meta.itemID,
			pages,
			meta.bEditable
		)
	end

	net.Receive("ixWritingViewPaperStream", function()
		local phase = net.ReadUInt(4)
		local payload = net.ReadString() or ""

		if (phase == ix.writing.VIEW_PAPER_STREAM.META) then
			resetPendingViewPaper()

			local ok, meta = pcall(util.JSONToTable, payload)

			ix.writing._pendingViewPaper.meta = (ok and istable(meta)) and meta or {}

			return
		end

		if (!istable(ix.writing._pendingViewPaper.meta)) then
			return
		end

		if (phase == ix.writing.VIEW_PAPER_STREAM.PAGES) then
			ix.writing._pendingViewPaper.json = (ix.writing._pendingViewPaper.json or "") .. payload

			return
		end

		if (phase == ix.writing.VIEW_PAPER_STREAM.DONE) then
			finalizePendingViewPaper()
		end
	end)
end
