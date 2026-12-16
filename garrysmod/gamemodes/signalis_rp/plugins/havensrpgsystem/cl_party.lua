if (!CLIENT) then return end

-- Party sync + join-request toasts. Bottom-left roster lives in cl_party_hud.lua.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = (UI and UI.colors) or {}

local requestPanels = {}

local REQUEST_W = 340
local REQUEST_H = 78
local REQUEST_GAP = 4
local REQUEST_MARGIN = 18

-- Forward declarations: the sync receiver below runs at message time and needs
-- these upvalues, which are assigned later in the file.
local refreshPartyState
local writePartyCache

net.Receive("ixSf2ePartySync", function()
	local has = net.ReadBool()

	if (!has) then
		rpg._sf2ePartyState = nil
		rpg._sf2ePartyVitals = {}
		rpg._sf2ePartyVitalsByCode = {}
		rpg._sf2ePartyDocs = {}
		rpg._sf2ePartyLeafHashes = {}
		rpg._sf2eActivePartyCode = nil
	else
		local payload = net.ReadTable() or {}
		local doc = payload.doc

		if (istable(doc) and doc.code) then
			-- Multi-party: every push carries one party's doc; the HUD state is
			-- always derived from the active doc in refreshPartyState().
			rpg._sf2ePartyDocs[doc.code] = doc
			rpg._sf2ePartyLeafHashes[doc.code] = {
				root = payload.hash,
				leaves = payload.leafHashes or {}
			}

			writePartyCache(doc.code)
			refreshPartyState()
		else
			rpg._sf2ePartyState = payload
		end
	end
end)

net.Receive("ixSf2ePartyActive", function()
	rpg._sf2eActivePartyCode = net.ReadString()

	if (rpg._sf2eActivePartyCode == "") then
		rpg._sf2eActivePartyCode = nil
	end

	refreshPartyState()
end)

local function layoutRequests()
	local y = ScrH() - REQUEST_MARGIN

	for i = 1, #requestPanels do
		local panel = requestPanels[i]

		if (IsValid(panel)) then
			y = y - REQUEST_H
			panel:MoveTo(panel:GetX(), y, 0.15, 0, 0.3)
			y = y - REQUEST_GAP
		end
	end
end

local function removeRequestPanel(panel)
	for i = #requestPanels, 1, -1 do
		if (requestPanels[i] == panel) then
			table.remove(requestPanels, i)
		end
	end

	if (IsValid(panel)) then
		panel:AlphaTo(0, 0.12, 0, function()
			if (IsValid(panel)) then
				panel:Remove()
			end
		end)
	end

	layoutRequests()
end

local function respond(reqId, accept)
	net.Start("ixSf2ePartyRespond")
		net.WriteString(reqId or "")
		net.WriteBool(accept == true)
	net.SendToServer()
end

net.Receive("ixSf2ePartyRequest", function()
	local reqId = net.ReadString()
	local charName = net.ReadString()
	local partyId = net.ReadString()

	surface.PlaySound("buttons/button15.wav")

	local panel = vgui.Create("DPanel")
	panel:SetSize(REQUEST_W, REQUEST_H)
	panel:SetPos((ScrW() - REQUEST_W) * 0.5, ScrH() + REQUEST_H)
	panel:SetAlpha(0)
	panel:ParentToHUD()
	panel:SetMouseInputEnabled(true)
	panel.ixReqId = reqId
	panel:MakePopup()
	panel:SetKeyboardInputEnabled(false)

	-- Truncate a line so it never runs under the Yes/No buttons.
	local function fitText(text, maxW)
		surface.SetFont("ixSf2eTiny")
		text = tostring(text or "")

		if (surface.GetTextSize(text) <= maxW) then
			return text
		end

		while (#text > 1 and surface.GetTextSize(text .. "…") > maxW) do
			text = string.sub(text, 1, #text - 1)
		end

		return text .. "…"
	end

	panel.Paint = function(_, w, h)
		if (UI and UI.PaintPlate) then
			UI.PaintPlate(w, h, {fill = C.panel or Color(14, 10, 12), border = C.crimson or Color(168, 28, 36), corners = 8})
		else
			surface.SetDrawColor(14, 10, 12, 240)
			surface.DrawRect(0, 0, w, h)
		end

		draw.SimpleText(fitText(charName .. " wants to join your party.", w - 180), "ixSf2eTiny",
			10, 14, C.text or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(fitText("Party: " .. tostring(partyId), w - 180), "ixSf2eTiny",
			10, 32, C.textDim or Color(180, 180, 180), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	local accept = panel:Add("DButton")
	accept:SetSize(64, 26)
	accept:SetPos(REQUEST_W - 64 - 8 - 64 - 6, REQUEST_H - 26 - 8)
	accept:SetText("")
	accept.Paint = function(me, w, h)
		surface.SetDrawColor(me:IsHovered() and Color(40, 70, 48) or Color(28, 48, 34))
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.success or Color(110, 150, 112))
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("YES", "ixSf2eTiny", w * 0.5, h * 0.5, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	accept.DoClick = function()
		respond(reqId, true)
		removeRequestPanel(panel)
	end

	local deny = panel:Add("DButton")
	deny:SetSize(64, 26)
	deny:SetPos(REQUEST_W - 64 - 8, REQUEST_H - 26 - 8)
	deny:SetText("")
	deny.Paint = function(me, w, h)
		surface.SetDrawColor(me:IsHovered() and Color(78, 26, 26) or Color(50, 20, 20))
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.crimson or Color(168, 28, 36))
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("NO", "ixSf2eTiny", w * 0.5, h * 0.5, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	deny.DoClick = function()
		respond(reqId, false)
		removeRequestPanel(panel)
	end

	requestPanels[#requestPanels + 1] = panel
	panel:AlphaTo(255, 0.15, 0)
	layoutRequests()

	timer.Simple(120, function()
		if (IsValid(panel)) then
			removeRequestPanel(panel)
		end
	end)
end)

hook.Add("CharacterLoaded", "ixSf2ePartyRefresh", function()
	timer.Simple(0.5, function()
		if (!IsValid(LocalPlayer()) or !LocalPlayer():GetCharacter()) then
			return
		end

		net.Start("ixSf2ePartyAction")
			net.WriteString("refresh")
			net.WriteString("")
			net.WriteString("")
		net.SendToServer()
	end)
end)

--[[--------------------------------------------------------------------------
	Party sync cache + delta protocol.

	Each party the character belongs to is cached as a "doc" in the client's
	data folder (sf2e_party_cache/<crc>.json) with its Merkle root and leaf
	hashes. The client sends those hashes back on ixSf2ePartySyncRequest and the
	server replies (chunked, compressed) with only the leaves that changed.
---------------------------------------------------------------------------]]

local CACHE_DIR = "sf2e_party_cache"

rpg._sf2ePartyDocs = rpg._sf2ePartyDocs or {}          -- [code] = sync doc
rpg._sf2ePartyLeafHashes = rpg._sf2ePartyLeafHashes or {} -- [code] = {root, leaves}
rpg._sf2eActivePartyCode = rpg._sf2eActivePartyCode or nil
rpg._sf2eFinderResults = rpg._sf2eFinderResults or nil
rpg._sf2eFinderSearch = rpg._sf2eFinderSearch or ""

local function cacheFileFor(code)
	return CACHE_DIR .. "/" .. util.CRC(tostring(code)) .. ".json"
end

local function loadPartyCaches()
	local files = file.Find(CACHE_DIR .. "/*.json", "DATA") or {}

	for _, name in ipairs(files) do
		local raw = file.Read(CACHE_DIR .. "/" .. name, "DATA")
		local ok, decoded = isstring(raw) and raw != "" and pcall(util.JSONToTable, raw) or nil

		if (ok and istable(decoded) and istable(decoded.doc)) then
			local code = decoded.doc.code or decoded.code

			if (code) then
				rpg._sf2ePartyDocs[code] = decoded.doc
				rpg._sf2ePartyLeafHashes[code] = {
					root = decoded.root,
					leaves = decoded.leaves or {}
				}
			end
		end
	end
end

loadPartyCaches()

--- Convert a sync doc into the array payload shape the HUD expects.
local function docToState(doc)
	if (!istable(doc)) then
		return nil
	end

	local members = {}

	for charId, row in pairs(doc.members or {}) do
		charId = tonumber(charId) or charId

		members[#members + 1] = {
			charId = charId,
			name = row.name,
			steamid = row.steamid,
			role = row.role or "member",
			isLeader = charId == doc.leaderCharId
		}
	end

	table.sort(members, function(a, b)
		if (a.isLeader != b.isLeader) then
			return a.isLeader
		end

		return tostring(a.name) < tostring(b.name)
	end)

	return {
		id = doc.id,
		code = doc.code,
		displayName = doc.displayName or doc.id,
		privacy = doc.privacy,
		leaderCharId = doc.leaderCharId,
		leaderName = doc.leaderName,
		members = members
	}
end

rpg.PartyDocToState = docToState

rpg.GetPartyDocs = function()
	return rpg._sf2ePartyDocs
end
rpg.SetActivePartyCode = function(code)
	rpg._sf2eActivePartyCode = code
	refreshPartyState()

	-- Tell the server which party is active (drives vitals + party actions).
	if (code) then
		net.Start("ixSf2ePartyAction")
			net.WriteString("setactive")
			net.WriteString(code)
			net.WriteString("")
		net.SendToServer()
	end
end
rpg.GetActivePartyCode = function()
	if (rpg._sf2eActivePartyCode and rpg._sf2ePartyDocs[rpg._sf2eActivePartyCode]) then
		return rpg._sf2eActivePartyCode
	end

	for code, _ in pairs(rpg._sf2ePartyDocs) do
		return code
	end

	return nil
end

local function activeDoc()
	local code = rpg._sf2eActivePartyCode

	if (code and istable(rpg._sf2ePartyDocs[code])) then
		return rpg._sf2ePartyDocs[code]
	end

	-- Deterministic fallback: lowest code.
	local bestCode, bestDoc

	for docCode, doc in pairs(rpg._sf2ePartyDocs) do
		if (!bestCode or tostring(docCode) < tostring(bestCode)) then
			bestCode = docCode
			bestDoc = doc
		end
	end

	return bestDoc
end

refreshPartyState = function()
	local doc = activeDoc()
	rpg._sf2ePartyState = doc and docToState(doc) or nil

	if (rpg.SyncPartyVitalsActive) then
		rpg.SyncPartyVitalsActive()
	end
end

--- Vitals arrive per party; the flat _sf2ePartyVitals array always mirrors the
--- active party so the HUD keeps working unchanged.
rpg.SyncPartyVitalsActive = function()
	local map = rpg._sf2ePartyVitalsByCode or {}
	local code = rpg.GetActivePartyCode and rpg.GetActivePartyCode()

	rpg._sf2ePartyVitals = (code and map[code]) or {}
end

local function storePartyDoc(doc, root, leaves)
	if (!istable(doc) or !doc.code) then
		return
	end

	rpg._sf2ePartyDocs[doc.code] = doc

	if (!rpg._sf2ePartyLeafHashes[doc.code]) then
		rpg._sf2ePartyLeafHashes[doc.code] = {}
	end

	rpg._sf2ePartyLeafHashes[doc.code].root = root
	rpg._sf2ePartyLeafHashes[doc.code].leaves = leaves or {}

	if (!rpg._sf2eActivePartyCode) then
		rpg._sf2eActivePartyCode = doc.code
	end

	writePartyCache(doc.code)
	refreshPartyState()
end

writePartyCache = function(code)
	local hashes = rpg._sf2ePartyLeafHashes[code]
	local doc = rpg._sf2ePartyDocs[code]

	if (!hashes or !istable(doc)) then
		return
	end

	file.CreateDir(CACHE_DIR)

	local ok, raw = pcall(util.TableToJSON, {
		code = code,
		root = hashes.root,
		leaves = hashes.leaves or {},
		doc = doc
	})

	if (ok and isstring(raw)) then
		file.Write(cacheFileFor(code), raw)
	end
end

local function removePartyDoc(code)
	rpg._sf2ePartyDocs[code] = nil
	rpg._sf2ePartyLeafHashes[code] = nil
	file.Delete(cacheFileFor(code))

	if (rpg._sf2eActivePartyCode == code) then
		rpg._sf2eActivePartyCode = nil
		refreshPartyState()
	end
end

--- Apply one delta update from the server.
local function applyPartyUpdate(update)
	if (!istable(update) or !update.code) then
		return
	end

	local code = update.code

	if (update.gone) then
		removePartyDoc(code)
		return
	end

	if (update.full) then
		storePartyDoc(update.full, update.root, update.leaves)
		return
	end

	if (update.unchanged) then
		if (!rpg._sf2ePartyLeafHashes[code]) then
			rpg._sf2ePartyLeafHashes[code] = {}
		end

		if (update.root) then
			rpg._sf2ePartyLeafHashes[code].root = update.root
		end

		if (istable(update.leaves)) then
			rpg._sf2ePartyLeafHashes[code].leaves = update.leaves
		end

		return
	end

	local doc = rpg._sf2ePartyDocs[code]

	if (!istable(doc)) then
		-- No local doc to merge into; the next sync request will fetch full.
		return
	end

	if (istable(update.scalars)) then
		for k, v in pairs(update.scalars) do
			doc[k] = v
		end
	end

	doc.members = doc.members or {}

	for charId, row in pairs(update.members or {}) do
		doc.members[tonumber(charId) or charId] = row
	end

	for _, charId in ipairs(update.removed or {}) do
		doc.members[tonumber(charId) or charId] = nil
	end

	if (!rpg._sf2ePartyLeafHashes[code]) then
		rpg._sf2ePartyLeafHashes[code] = {}
	end

	rpg._sf2ePartyLeafHashes[code].root = update.root
	rpg._sf2ePartyLeafHashes[code].leaves = update.leaves or {}

	writePartyCache(code)
	refreshPartyState()
end

local blobPieces = {}

net.Receive("ixSf2ePartyBlob", function()
	local index = net.ReadUInt(8)
	local total = net.ReadUInt(8)
	local size = net.ReadUInt(16)
	local piece = net.ReadData(size)

	blobPieces[index] = piece

	for i = 1, total do
		if (!isstring(blobPieces[i])) then
			return
		end
	end

	local compressed = table.concat(blobPieces, "", 1, total)
	blobPieces = {}

	local json = util.Decompress(compressed)
	local blob = isstring(json) and util.JSONToTable(json) or nil

	if (!istable(blob)) then
		return
	end

	if (blob.kind == "parties" and istable(blob.updates)) then
		for _, update in ipairs(blob.updates) do
			applyPartyUpdate(update)
		end
	elseif (blob.kind == "finder") then
		rpg._sf2eFinderResults = blob.results or {}
		rpg._sf2eFinderSearch = blob.search or ""

		if (rpg.RefreshPartyUIFinder) then
			rpg.RefreshPartyUIFinder()
		end
	end
end)

net.Receive("ixSf2ePartyOpenUI", function()
	if (rpg.OpenPartyUI) then
		rpg.OpenPartyUI()
	end
end)

--- Ask the server for hash deltas for every cached party doc.
function rpg.RequestPartySync()
	local manifest = {}

	for code, hashes in pairs(rpg._sf2ePartyLeafHashes) do
		if (istable(hashes)) then
			manifest[code] = {
				root = hashes.root,
				leaves = hashes.leaves or {}
			}
		end
	end

	net.Start("ixSf2ePartySyncRequest")
		net.WriteTable(manifest)
	net.SendToServer()
end

hook.Add("CharacterLoaded", "ixSf2ePartySyncRequest", function()
	timer.Simple(1, function()
		if (IsValid(LocalPlayer()) and LocalPlayer():GetCharacter()) then
			rpg.RequestPartySync()
		end
	end)
end)

timer.Create("ixSf2ePartySyncHeartbeat", 45, 0, function()
	if (IsValid(LocalPlayer()) and LocalPlayer():GetCharacter()) then
		rpg.RequestPartySync()
	end
end)