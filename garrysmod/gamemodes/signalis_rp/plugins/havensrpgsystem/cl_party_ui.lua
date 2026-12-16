if (!CLIENT) then return end

-- SF2e party UI: "Your Parties" roster/manage + "Party Finder" search.
-- Opened by bare /party (server sends ixSf2ePartyOpenUI).

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = (UI and UI.colors) or {}

local FRAME_W = 800
local FRAME_H = 520
local RAIL_W = 148
local TAB_H = 34

local partyFrame
local contentPanel
local railButtons = {}
local activeTab = "yours"
local viewedCode -- party code currently shown in "Your Parties"

local function myCharId()
	local character = IsValid(LocalPlayer()) and LocalPlayer():GetCharacter()

	return character and character:GetID() or nil
end

local function myRankIn(doc)
	return rpg.party.MemberRank and rpg.party.MemberRank(doc, myCharId()) or 0
end

local function targetRankIn(doc, charId)
	return rpg.party.MemberRank and rpg.party.MemberRank(doc, charId) or 0
end

local function memberRow(doc, charId)
	return istable(doc) and istable(doc.members) and doc.members[charId] or nil
end

--- Live vitals row for a member, or a greyscale "last known" row built from
--- the client's vitals history when they are offline. Returns nil online flag
--- distinguishes "offline with data" from "offline, never seen".
local function vitalsFor(doc, charId)
	local map = rpg._sf2ePartyVitalsByCode or {}
	local rows = (istable(doc) and map[doc.code])
		or ((istable(doc) and doc.code == rpg.GetActivePartyCode()) and rpg._sf2ePartyVitals)
		or {}

	for _, vit in ipairs(rows) do
		if (vit.charId == charId) then
			-- A live row with no vitals fields must not shadow the last-known
			-- snapshot, or the card flickers between "OFFLINE" and stale
			-- HP/AC every sync.
			if (vit.online == true or vit.hp ~= nil or vit.ac ~= nil or vit.speedFeet ~= nil) then
				return vit
			end
		end
	end

	-- Offline: fall back to the last online snapshot so the card can still
	-- show HP/AC/speed (greyscale) instead of missing data.
	local hist = rpg._sf2eVitalsHistory and rpg._sf2eVitalsHistory[charId]

	if (istable(hist)) then
		return {
			charId = charId,
			name = hist.name,
			online = false,
			hp = hist.hp,
			maxHp = hist.maxHp,
			ac = hist.ac,
			speedFeet = hist.speedFeet,
			speedRemaining = hist.speedRemaining
		}
	end

	return {charId = charId, online = false}
end

--- Online member who has a different party set active: shown as "Inactive"
--- with vitals hidden, same treatment as Offline. Self is exempt — you always
--- see your own vitals. A missing activeCode (older server) means "active".
local function vitIsInactive(doc, charId, vit)
	if (!istable(vit) or vit.online != true or charId == myCharId()) then
		return false
	end

	return vit.activeCode ~= nil and vit.activeCode ~= (istable(doc) and doc.code or nil)
end

local function sendPartyAction(action, arg, partyCode)
	net.Start("ixSf2ePartyAction")
		net.WriteString(action or "")
		net.WriteString(arg or "")
		net.WriteString(partyCode or "")
	net.SendToServer()
end

local function sendPartyJoin(target)
	net.Start("ixSf2ePartyJoin")
		net.WriteString(target or "")
	net.SendToServer()
end

local function sendFinderQuery(search)
	net.Start("ixSf2ePartyFinderQuery")
		net.WriteString(search or "")
	net.SendToServer()
end

--[[--------------------------------------------------------------------------
	Small SF2e-styled widgets
---------------------------------------------------------------------------]]

local function paintPlate(w, h, opts)
	if (UI and UI.PaintPlate) then
		UI.PaintPlate(w, h, opts or {})
	end
end

local function makeButton(parent, text, w, h, onClick)
	local btn = parent:Add("DButton")
	btn:SetSize(w or 90, h or 26)
	btn:SetText("")
	btn._label = text
	btn._enabled = true
	btn.DoClick = onClick

	btn.Paint = function(me, bw, bh)
		local enabled = me._enabled ~= false
		local hovered = me:IsHovered() and enabled
		local accent = me._accent or C.gold or Color(196, 72, 64)

		surface.SetDrawColor(hovered and Color(78, 26, 26) or (enabled and Color(44, 18, 18) or Color(24, 12, 14)))
		surface.DrawRect(0, 0, bw, bh)
		surface.SetDrawColor(enabled and accent or Color(70, 60, 60))
		surface.DrawOutlinedRect(0, 0, bw, bh)

		draw.SimpleText(tostring(me._label or ""), "ixSf2eTiny", bw * 0.5, bh * 0.5,
			enabled and color_white or Color(120, 110, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return btn
end

local function setButtonLabel(btn, label)
	if (IsValid(btn)) then
		btn._label = label
	end
end

local function textWidth(text, font)
	surface.SetFont(font or "ixSf2eTiny")

	return surface.GetTextSize(tostring(text or ""))
end

--- Auto-width a makeButton() label: call after setting _label.
local function fitButton(btn, pad)
	pad = pad or 12
	btn:SetSize(textWidth(btn._label, "ixSf2eTiny") + pad * 2, btn:GetTall())
end

--[[--------------------------------------------------------------------------
	Right-click member menu (custom, SF2e styled)
---------------------------------------------------------------------------]]

local contextMenu

local function closeContextMenu()
	if (IsValid(contextMenu)) then
		contextMenu:Remove()
	end

	contextMenu = nil
end

local function openMemberMenu(doc, member, x, y)
	closeContextMenu()

	local myRank = myRankIn(doc)
	local targetChar = member.charId
	local targetRank = targetRankIn(doc, targetChar)
	local isSelf = targetChar == myCharId()

	local items = {}

	if (myRank >= 2 and !isSelf and targetRank < myRank) then
		items[#items + 1] = {label = "Kick", run = function()
			sendPartyAction("kick", tostring(targetChar), doc.code)
		end}
	end

	if (myRank >= 3 and !isSelf) then
		if (targetRank == 1) then
			items[#items + 1] = {label = "Promote to Officer", run = function()
				sendPartyAction("officer", tostring(targetChar), doc.code)
			end}
		elseif (targetRank == 2) then
			items[#items + 1] = {label = "Demote to Member", run = function()
				sendPartyAction("demote", tostring(targetChar), doc.code)
			end}
		end

		if (targetRank >= 1 and targetRank < 3) then
			items[#items + 1] = {label = "Make Leader", run = function()
				sendPartyAction("setleader", tostring(targetChar), doc.code)
			end}
		end
	end

	if (#items == 0) then
		items[#items + 1] = {label = "(no actions)", disabled = true}
	end

	local menuH = #items * 26 + 8

	contextMenu = vgui.Create("DPanel")
	contextMenu:SetSize(170, menuH)
	contextMenu:SetPos(math.Clamp(x, 0, ScrW() - 170), math.Clamp(y, 0, ScrH() - menuH))
	contextMenu:MakePopup()
	contextMenu:SetKeyboardInputEnabled(false)
	contextMenu.Paint = function(_, w, h)
		paintPlate(w, h, {fill = Color(14, 10, 12, 245), border = C.crimson or Color(168, 28, 36), corners = 6})
	end

	for i, item in ipairs(items) do
		local btn = contextMenu:Add("DButton")
		btn:SetPos(4, 4 + (i - 1) * 26)
		btn:SetSize(162, 22)
		btn:SetText("")
		btn._label = item.label
		btn._enabled = item.disabled ~= true
		btn.DoClick = function()
			closeContextMenu()

			if (item.run) then
				item.run()
			end
		end

		btn.Paint = function(me, w, h)
			local enabled = me._enabled ~= false
			local hovered = me:IsHovered() and enabled

			surface.SetDrawColor(hovered and Color(78, 26, 26) or Color(30, 16, 18))
			surface.DrawRect(0, 0, w, h)
			draw.SimpleText(me._label, "ixSf2eTiny", 8, h * 0.5,
				enabled and color_white or Color(110, 100, 100), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	timer.Simple(0.05, function()
		if (IsValid(contextMenu)) then
			contextMenu:MoveToFront()
		end
	end)
end

hook.Add("Think", "ixSf2ePartyContextMenu", function()
	if (IsValid(contextMenu) and input.IsMouseDown(MOUSE_LEFT) and !contextMenu:IsHovered()) then
		closeContextMenu()
	end
end)

--[[--------------------------------------------------------------------------
	Your Parties tab
---------------------------------------------------------------------------]]

local PRIVACY_ORDER = {"private", "restricted", "open"}

local function buildPrivacyRow(parent, doc)
	local row = parent:Add("DPanel")
	row:Dock(TOP)
	row:SetTall(28)
	row:DockMargin(0, 0, 0, 8)
	row.Paint = function() end

	local label = row:Add("DLabel")
	label:SetPos(0, 4)
	label:SetText("Privacy:")
	label:SetTextColor(C.textDim or Color(150, 150, 150))
	label:SetFont("ixSf2eTiny")
	label:SizeToContents()

	local canEdit = myRankIn(doc) >= 2
	local x = label:GetWide() + 10

	for _, priv in ipairs(PRIVACY_ORDER) do
		local isCurrent = doc.privacy == priv
		local btn = makeButton(row, (rpg.PARTY_PRIVACY_LABEL and rpg.PARTY_PRIVACY_LABEL[priv]) or priv, 0, 22, function()
			if (doc.privacy ~= priv) then
				sendPartyAction("setprivacy", priv, doc.code)
			end
		end)

		btn._enabled = canEdit
		btn._accent = isCurrent and (C.gold or Color(196, 72, 64)) or Color(90, 70, 70)
		fitButton(btn)
		btn:SetPos(x, 3)
		x = x + btn:GetWide() + 6
	end
end

--- Word-wrap helper for card names. Returns nothing; draws up to maxLines
--- lines of `text` starting at (x, y), ellipsizing the last line on overflow.
local function drawWrappedName(text, font, x, y, color, maxW, maxLines)
	surface.SetFont(font)

	local words = string.Explode(" ", string.upper(tostring(text or "?")))
	local lines, line, truncated = {}, "", false

	for _, word in ipairs(words) do
		local test = line == "" and word or (line .. " " .. word)

		if (line != "" and surface.GetTextSize(test) > maxW) then
			if (#lines + 1 >= maxLines) then
				truncated = true
				break
			end

			lines[#lines + 1] = line
			line = word
		else
			line = test
		end
	end

	if (!truncated) then
		if (line != "") then
			if (#lines + 1 > maxLines) then
				truncated = true
			else
				lines[#lines + 1] = line
			end
		end
	else
		lines[#lines + 1] = line
	end

	if (#lines == 0) then
		lines[1] = ""
	end

	if (truncated) then
		local last = lines[#lines] or ""

		while (#last > 0 and surface.GetTextSize(last .. "...") > maxW) do
			last = string.sub(last, 1, -2)
		end

		lines[#lines] = last .. "..."
	end

	for i, l in ipairs(lines) do
		draw.SimpleText(l, font, x, y + (i - 1) * 14, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end

local CARD_W = 208
local CARD_H = 118

local function buildMemberCard(parent, doc, member)
	local card = parent:Add("DPanel")
	card:SetSize(CARD_W, CARD_H)
	card._member = member
	card._doc = doc
	card.Paint = function(me, w, h)
		local vit = vitalsFor(me._doc, member.charId)
		local online = istable(vit) and vit.online == true
		local inactive = vitIsInactive(me._doc, member.charId, vit)
		local hasData = istable(vit) and (vit.hp ~= nil or vit.ac ~= nil or vit.speedFeet ~= nil)

		paintPlate(w, h, {
			fill = (online and !inactive) and Color(20, 14, 16, 235) or Color(16, 12, 14, 220),
			border = member.isLeader and (C.gold or Color(196, 72, 64)) or (C.crimson or Color(120, 30, 34)),
			corners = 6
		})

		local grey = Color(120, 115, 115)
		local dim = (online and !inactive) and (C.textDim or Color(170, 170, 170)) or grey

		-- Wrapped name so long names fold instead of clipping; width is capped
		-- short of the star column so the two can never collide.
		drawWrappedName(member.name, "ixSf2eSmallBold",
			10, 8, (online and !inactive) and color_white or grey,
			w - 66, 3)

		-- Role stars pinned top-right so they never collide with the name.
		local stars = member.isLeader and "★★" or (member.role == "officer" and "★" or "")

		if (stars != "") then
			draw.SimpleText(stars, "ixSf2eTiny", w - 10, 10,
				member.isLeader and (C.gold or Color(220, 180, 90))
					or Color(140, 170, 220),
				TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end

		if (inactive) then
			draw.SimpleText("INACTIVE", "ixSf2eSubheader", w * 0.5, h * 0.62,
				grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif (!online and !hasData) then
			draw.SimpleText("OFFLINE", "ixSf2eSubheader", w * 0.5, h * 0.62,
				grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif (istable(vit)) then
			draw.SimpleText("HP " .. tostring(vit.hp or 0) .. "/" .. tostring(vit.maxHp or 0), "ixSf2eTiny",
				10, 68, online and (C.text or color_white) or grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText("AC " .. tostring(vit.ac or "-"), "ixSf2eTiny",
				10, 84, dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText("SPD " .. tostring(vit.speedRemaining or vit.speedFeet or "-") .. "ft", "ixSf2eTiny",
				10, 100, dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	end

	card.OnMousePressed = function(me, mcode)
		if (mcode == MOUSE_RIGHT) then
			openMemberMenu(doc, member, gui.MouseX(), gui.MouseY())
		end
	end

	return card
end

local function buildYourPartiesTab(parent)
	local docs = rpg.GetPartyDocs and rpg.GetPartyDocs() or {}
	local sorted = {}

	for code, doc in pairs(docs) do
		sorted[#sorted + 1] = doc
	end

	table.sort(sorted, function(a, b)
		return tostring(a.displayName or a.id) < tostring(b.displayName or b.id)
	end)

	if (#sorted == 0) then
		local empty = parent:Add("DPanel")
		empty:Dock(FILL)
		empty.Paint = function(_, w, h)
			paintPlate(w, h, {fill = Color(14, 10, 12, 200), border = C.panelBorder or Color(60, 30, 32), corners = 8})
			draw.SimpleText("You are not in a party.", "ixSf2eSmall", w * 0.5, h * 0.4,
				C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("Create one below, or find a party in the Party Finder tab.", "ixSf2eTiny",
				w * 0.5, h * 0.4 + 24, C.textDim or Color(150, 150, 150), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		local createRow = parent:Add("DPanel")
		createRow:Dock(BOTTOM)
		createRow:SetTall(44)
		createRow.Paint = function() end

		local entry = createRow:Add("DTextEntry")
		entry:Dock(LEFT)
		entry:SetWide(260)
		entry:DockMargin(0, 8, 8, 8)
		entry:SetPlaceholderText("New party name…")
		entry:SetFont("ixSf2eTiny")

		local createBtn = makeButton(createRow, "CREATE PARTY", 140, 28, function()
			local name = string.Trim(entry:GetValue() or "")

			if (name != "") then
				sendPartyAction("create", name)
			end
		end)
		createBtn:Dock(RIGHT)
		createBtn:DockMargin(0, 8, 0, 8)

		return
	end

	-- Party tabs row: click to VIEW a party; the active party is marked gold.
	local activeCode = rpg.GetActivePartyCode()

	if (!viewedCode or !rpg._sf2ePartyDocs[viewedCode]) then
		viewedCode = activeCode or sorted[1].code
	end

	local tabsRow = parent:Add("DPanel")
	tabsRow:Dock(TOP)
	tabsRow:SetTall(34)
	tabsRow.Paint = function() end

	local x = 0

	for _, doc in ipairs(sorted) do
		local isActive = doc.code == activeCode
		local isViewed = doc.code == viewedCode
		local tab = makeButton(tabsRow, string.upper(tostring(doc.displayName or doc.id)), 0, 28, function()
			viewedCode = doc.code

			if (IsValid(partyFrame) and partyFrame._rebuild) then
				partyFrame._rebuild()
			end
		end)

		tab._accent = isActive and (C.gold or Color(196, 72, 64))
			or (isViewed and (C.crimson or Color(168, 28, 36))) or Color(90, 70, 70)
		fitButton(tab)
		tab:SetPos(x, 3)
		x = x + tab:GetWide() + 6
	end

	-- Resolve the viewed doc.
	local viewedDoc

	for _, doc in ipairs(sorted) do
		if (doc.code == viewedCode) then
			viewedDoc = doc
			break
		end
	end

	viewedDoc = viewedDoc or sorted[1]
	viewedCode = viewedDoc.code

	if (istable(viewedDoc)) then
		-- Header: viewed party name/ID + Set Active Party when needed.
		local header = parent:Add("DPanel")
		header:Dock(TOP)
		header:SetTall(30)
		header:DockMargin(0, 0, 0, 4)
		header.Paint = function() end

		local title = header:Add("DLabel")
		title:Dock(LEFT)
		title:SetWide(430)
		title:SetText(string.upper(tostring(viewedDoc.displayName or viewedDoc.id))
			.. "  ·  ID " .. tostring(rpg.party.FormatCode and rpg.party.FormatCode(viewedDoc.code) or viewedDoc.code))
		title:SetTextColor(C.gold or Color(220, 180, 90))
		title:SetFont("ixSf2eSmallBold")
		title:DockMargin(0, 5, 0, 0)

		if (viewedDoc.code ~= activeCode) then
			local setActive = makeButton(header, "SET ACTIVE PARTY", 150, 24, function()
				rpg.SetActivePartyCode(viewedDoc.code)
				rpg.RequestPartySync()

				if (IsValid(partyFrame) and partyFrame._rebuild) then
					partyFrame._rebuild()
				end
			end)
			setActive:Dock(RIGHT)
			setActive:DockMargin(0, 3, 0, 0)
		end

		if (#sorted > 1) then
			local hint = parent:Add("DLabel")
			hint:Dock(TOP)
			hint:SetTall(16)
			hint:SetText("Click a party tab to view it. Right-click a member for actions.")
			hint:SetTextColor(C.textDim or Color(140, 140, 140))
			hint:SetFont("ixSf2eTiny")
			hint:DockMargin(0, 0, 0, 4)
		end

		buildPrivacyRow(parent, viewedDoc)

		local scroll = parent:Add("DScrollPanel")
		scroll:Dock(FILL)
		scroll.Paint = function(_, w, h)
			paintPlate(w, h, {fill = Color(14, 10, 12, 190), border = C.panelBorder or Color(60, 30, 32), corners = 6})
		end

		local wrap = scroll:GetCanvas()

		local memberList = {}

		for charId, row in pairs(viewedDoc.members or {}) do
			charId = tonumber(charId) or charId
			local vit = vitalsFor(viewedDoc, charId)
			local online = istable(vit) and vit.online == true
				and !vitIsInactive(viewedDoc, charId, vit)

			memberList[#memberList + 1] = {
				charId = charId,
				name = row.name,
				steamid = row.steamid,
				role = row.role or "member",
				online = online,
				isLeader = charId == viewedDoc.leaderCharId
			}
		end

		table.sort(memberList, function(a, b)
			if (a.online != b.online) then
				return a.online -- online first, offline sorted to the bottom
			end

			if (a.isLeader != b.isLeader) then
				return a.isLeader
			end

			if ((a.role == "officer") != (b.role == "officer")) then
				return a.role == "officer"
			end

			return tostring(a.name) < tostring(b.name)
		end)

		-- Manual grid so cards wrap instead of forcing horizontal scroll.
		local cards = {}

		for _, member in ipairs(memberList) do
			cards[#cards + 1] = buildMemberCard(wrap, viewedDoc, member)
		end

		local function layoutGrid()
			local gw = wrap:GetWide()

			if (gw < 50 or #cards == 0) then
				return
			end

			local cols = math.max(1, math.floor((gw - 8) / (CARD_W + 8)))

			for i, card in ipairs(cards) do
				if (IsValid(card)) then
					local col = (i - 1) % cols
					local rowI = math.floor((i - 1) / cols)

					card:SetPos(4 + col * (CARD_W + 8), 4 + rowI * (CARD_H + 8))
				end
			end

			local needed = 8 + math.ceil(#cards / cols) * (CARD_H + 8)

			if (wrap:GetTall() != needed) then
				wrap:SetTall(needed)
			end
		end

		wrap.OnSizeChanged = function()
			layoutGrid()
		end

		timer.Simple(0, layoutGrid)
	end
end

--[[--------------------------------------------------------------------------
	Party Finder tab
---------------------------------------------------------------------------]]

local finderList
local finderEntry
local finderSearchBtn

local function buildFinderResultRow(parent, result)
	local row = parent:Add("DPanel")
	row:Dock(TOP)
	row:SetTall(52)
	row:DockMargin(0, 0, 0, 6)

	local privacyLabel = (rpg.PARTY_PRIVACY_LABEL and rpg.PARTY_PRIVACY_LABEL[result.privacy]) or result.privacy
	local detail = privacyLabel

	if (result.privacy == "open") then
		detail = detail .. " · " .. tostring(result.memberCount or 0) .. " online"

		if (istable(result.members) and #result.members > 0) then
			detail = detail .. ": " .. table.concat(result.members, ", ")
		end
	elseif (result.privacy == "restricted") then
		detail = detail .. " · roster hidden"
	end

	row.Paint = function(_, w, h)
		paintPlate(w, h, {fill = Color(16, 12, 14, 230), border = C.panelBorder or Color(60, 30, 32), corners = 6})
		draw.SimpleText(string.upper(tostring(result.name or "?")), "ixSf2eSmallBold", 12, 10,
			C.gold or Color(220, 180, 90), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(detail, "ixSf2eTiny", 12, 30, C.textDim or Color(160, 160, 160),
			TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	local joinBtn = makeButton(row, "JOIN", 70, 24, function()
		sendPartyJoin(result.code)
	end)
	joinBtn:Dock(RIGHT)
	joinBtn:DockMargin(8, 14, 8, 14)

	return row
end

local function rebuildFinderResults()
	if (!IsValid(finderList)) then
		return
	end

	finderList:Clear()

	local results = rpg._sf2eFinderResults or {}

	if (#results == 0) then
		local empty = finderList:Add("DLabel")
		empty:Dock(TOP)
		empty:SetTall(40)
		empty:SetText("No parties found" .. (rpg._sf2eFinderSearch and rpg._sf2eFinderSearch != "" and (" for '" .. rpg._sf2eFinderSearch .. "'") or "") .. ".")
		empty:SetTextColor(C.textDim or Color(150, 150, 150))
		empty:SetFont("ixSf2eTiny")

		return
	end

	for _, result in ipairs(results) do
		buildFinderResultRow(finderList, result)
	end
end

rpg.RefreshPartyUIFinder = rebuildFinderResults

local function buildPartyFinderTab(parent)
	local searchRow = parent:Add("DPanel")
	searchRow:Dock(TOP)
	searchRow:SetTall(40)
	searchRow.Paint = function() end

	finderEntry = searchRow:Add("DTextEntry")
	finderEntry:Dock(LEFT)
	finderEntry:SetWide(280)
	finderEntry:DockMargin(0, 6, 8, 6)
	finderEntry:SetPlaceholderText("Search parties by name or ID…")
	finderEntry:SetFont("ixSf2eTiny")
	finderEntry:SetUpdateOnType(false)

	finderEntry.OnEnter = function()
		sendFinderQuery(finderEntry:GetValue() or "")
	end

	finderSearchBtn = makeButton(searchRow, "SEARCH", 90, 28, function()
		sendFinderQuery(finderEntry:GetValue() or "")
	end)
	finderSearchBtn:Dock(LEFT)
	finderSearchBtn:DockMargin(0, 6, 0, 6)

	local hint = parent:Add("DLabel")
	hint:Dock(TOP)
	hint:SetTall(18)
	hint:SetText("Only parties with someone online appear. Restricted parties hide their roster.")
	hint:SetTextColor(C.textDim or Color(140, 140, 140))
	hint:SetFont("ixSf2eTiny")
	hint:DockMargin(0, 0, 0, 6)

	local scroll = parent:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll.Paint = function(_, w, h)
		paintPlate(w, h, {fill = Color(14, 10, 12, 190), border = C.panelBorder or Color(60, 30, 32), corners = 6})
	end

	finderList = scroll:GetCanvas()

	if (istable(rpg._sf2eFinderResults)) then
		rebuildFinderResults()
	end
end

--[[--------------------------------------------------------------------------
	Frame
---------------------------------------------------------------------------]]

local function selectTab(name)
	activeTab = name

	for btnName, btn in pairs(railButtons) do
		btn._active = btnName == name
	end

	if (IsValid(contentPanel)) then
		contentPanel:Clear()

		if (name == "finder") then
			buildPartyFinderTab(contentPanel)
		else
			buildYourPartiesTab(contentPanel)
		end

		contentPanel:InvalidateLayout(true)
	end
end

local function buildRailButton(rail, name, label, y)
	local btn = rail:Add("DButton")
	btn:SetPos(6, y)
	btn:SetSize(RAIL_W - 12, 34)
	btn:SetText("")
	btn._label = label
	btn._active = activeTab == name
	btn.DoClick = function()
		selectTab(name)
	end

	btn.Paint = function(me, w, h)
		local active = me._active == true
		local hovered = me:IsHovered()

		surface.SetDrawColor(active and Color(78, 26, 26) or (hovered and Color(40, 20, 22) or Color(24, 14, 16)))
		surface.DrawRect(0, 0, w, h)

		if (active) then
			surface.SetDrawColor(C.gold or Color(196, 72, 64))
			surface.DrawRect(0, 0, 3, h)
		end

		draw.SimpleText(me._label, "ixSf2eSmallBold", 12, h * 0.5,
			active and color_white or (C.textDim or Color(160, 160, 160)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	railButtons[name] = btn

	return btn
end

function rpg.OpenPartyUI()
	if (IsValid(partyFrame)) then
		partyFrame:MakePopup()
		partyFrame:MoveToFront()
		return
	end

	partyFrame = vgui.Create("DFrame")
	partyFrame:SetSize(FRAME_W, FRAME_H)
	partyFrame:Center()
	partyFrame:SetTitle("")
	partyFrame:SetDraggable(true)
	partyFrame:ShowCloseButton(true)
	partyFrame:MakePopup()

	-- DFrame's title label defaults to "Label"; we draw our own caption.
	if (IsValid(partyFrame.lblTitle)) then
		partyFrame.lblTitle:SetText("")
		partyFrame.lblTitle:SetVisible(false)
	end

	-- Same minimize-style close button the inventory bags use.
	if (ix.haven.invShell and ix.haven.invShell.CustomizeInventoryCloseButton) then
		ix.haven.invShell.CustomizeInventoryCloseButton(partyFrame)
	end

	partyFrame.Paint = function(_, w, h)
		paintPlate(w, h, {fill = Color(12, 9, 11, 250), border = C.crimson or Color(140, 26, 32), corners = 10})
		draw.SimpleText("PARTY MANAGEMENT", "ixSf2eSmallBold", 18, 14, C.gold or Color(220, 180, 90),
			TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	local rail = partyFrame:Add("DPanel")
	rail:Dock(LEFT)
	rail:SetWide(RAIL_W)
	rail:DockMargin(14, 52, 0, 14)
	rail.Paint = function(_, w, h)
		paintPlate(w, h, {fill = Color(16, 11, 13, 235), border = C.panelBorder or Color(60, 30, 32), corners = 6})
	end

	buildRailButton(rail, "yours", "YOUR PARTIES", 8)
	buildRailButton(rail, "finder", "PARTY FINDER", 48)

	contentPanel = partyFrame:Add("DPanel")
	contentPanel:Dock(FILL)
	contentPanel:DockMargin(16, 52, 14, 14)
	contentPanel.Paint = function() end

	partyFrame._rebuild = function()
		selectTab(activeTab)
	end

	-- Rebuild when any party doc's Merkle root changes (privacy, roster, etc.)
	-- so controls like the privacy buttons reflect server state immediately.
	partyFrame._seenRoots = nil

	timer.Create("ixSf2ePartyUiSync", 0.5, 0, function()
		if (!IsValid(partyFrame)) then
			timer.Remove("ixSf2ePartyUiSync")
			return
		end

		if (!partyFrame:IsVisible()) then
			return
		end

		local roots = {}

		for code, hashes in pairs(rpg._sf2ePartyLeafHashes or {}) do
			roots[code] = istable(hashes) and hashes.root or nil
		end

		local seen = partyFrame._seenRoots
		local changed = !istable(seen)

		if (!changed) then
			for code, root in pairs(roots) do
				if (seen[code] ~= root) then
					changed = true
					break
				end
			end
		end

		if (!changed) then
			for code, _ in pairs(seen) do
				if (roots[code] == nil) then
					changed = true
					break
				end
			end
		end

		if (changed) then
			partyFrame._seenRoots = roots

			if (partyFrame._rebuild) then
				partyFrame._rebuild()
			end
		end
	end)

	selectTab("yours")
end

hook.Add("OnScreenSizeChanged", "ixSf2ePartyUi", function()
	if (IsValid(partyFrame)) then
		partyFrame:Center()
	end
end)