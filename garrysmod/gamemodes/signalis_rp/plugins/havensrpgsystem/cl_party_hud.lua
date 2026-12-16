if (!CLIENT) then return end

-- Bottom-left party roster + personal vitals (ESO-style). Hold C for Leave + full combat action bar OOC.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = (UI and UI.colors) or {}

rpg._sf2ePartyVitals = rpg._sf2ePartyVitals or {}
rpg._sf2eVitalsHistory = rpg._sf2eVitalsHistory or {} -- [charId] = last online vitals row
rpg._sf2eHoldCActionBar = false

local FULL_W, FULL_H = 236, 108
local COMPACT_W, COMPACT_H = 220, 72
local PANEL_PAD = 24

local holdingC = false
local leaveBtn
local attachLeaveButtonToContext

function rpg.BuildOocCombatantRow()
	local combatRow

	if (rpg._combatState and istable(rpg._combatState.combatants)) then
		local me = LocalPlayer():EntIndex()
		combatRow = rpg._combatState.combatants[me] or rpg._combatState.combatants[tostring(me)]
	end

	if (istable(combatRow)) then
		return combatRow
	end

	local char = LocalPlayer():GetCharacter()

	if (!char) then
		return nil
	end

	local speedFeet = rpg.GetSpeedFeet and rpg.GetSpeedFeet(char) or 25

	return {
		name = char:GetName(),
		hp = LocalPlayer():Health(),
		maxHp = rpg.GetMaxHitPoints and rpg.GetMaxHitPoints(char) or LocalPlayer():GetMaxHealth(),
		ac = rpg.GetArmorClass and rpg.GetArmorClass(char) or 10,
		speedFeet = speedFeet,
		speedRemaining = speedFeet,
		tempHp = rpg.GetTempHp and rpg.GetTempHp(char) or 0,
		allegiance = rpg.GetAllegiance and rpg.GetAllegiance(char) or "?",
		map = 0
	}
end

local function selfCombatantRow()
	return rpg.BuildOocCombatantRow()
end

--- Truncate `text` to maxW pixels with an ellipsis so names can't run off
--- the plate. Used by both the vitals plate and the offline status plate.
local function fitPlateText(text, font, maxW)
	surface.SetFont(font)
	text = string.upper(tostring(text or "?"))

	if (surface.GetTextSize(text) <= maxW) then
		return text
	end

	while (#text > 0 and surface.GetTextSize(text .. "...") > maxW) do
		text = string.sub(text, 1, -2)
	end

	return text .. "..."
end

function rpg.DrawVitalsPlate(opts)
	opts = opts or {}
	local UIRef = UI
	local compact = opts.compact == true
	local w = opts.width or (compact and COMPACT_W or FULL_W)
	local h = opts.height or (compact and COMPACT_H or FULL_H)
	local x = opts.x or PANEL_PAD
	local y = opts.y or (ScrH() - h - PANEL_PAD)
	local row = opts.combatant

	if (!istable(row)) then
		return y
	end

	local showAllegiance = opts.showAllegiance == true
	local faded = opts.faded == true
	local nameFont = compact and "ixSf2eTiny" or "ixSf2eSubheader"
	local acFont = compact and "ixSf2eTiny" or "ixSf2eSmallBold"
	local textColor = faded and (C.textFaint or Color(120, 120, 120)) or (C.text or color_white)

	surface.SetDrawColor(C.panel or Color(20, 20, 22))
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(C.brass or Color(160, 40, 40))
	surface.DrawOutlinedRect(x, y, w, h)

	if (UIRef and UIRef.DrawCorner) then
		UIRef.DrawCorner(x + 3, y + 3, compact and 10 or 14, false, false)
		UIRef.DrawCorner(x + w - 4, y + h - 4, compact and 10 or 14, true, true)
	end

	local name = fitPlateText(row.name, nameFont, w - 20)
	local nameY = compact and (y + 10) or (y + 16)

	draw.SimpleText(name, nameFont, x + 10, nameY, textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	local maxHp = math.max(1, tonumber(row.maxHp) or 1)
	local hp = math.max(0, tonumber(row.hp) or 0)
	local tempHp = math.max(0, math.floor(tonumber(row.tempHp or 0) or 0))
	local hpLabel = string.format("%d / %d HP", hp, maxHp)

	if (tempHp > 0) then
		hpLabel = string.format("%d / %d HP +%d", hp, maxHp, tempHp)
	end

	local meterY = compact and (y + 22) or (y + 32)
	local meterH = compact and 10 or 16
	local hpFrac = hp / maxHp

	if (UIRef and UIRef.PaintMeter) then
		UIRef.PaintMeter(x + 10, meterY, w - 20, meterH, hpFrac, C.crimson, hpLabel)
	else
		draw.SimpleText(hpLabel, "ixSf2eTiny", x + w * 0.5, meterY + meterH * 0.5,
			textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local speedMax = math.max(1, tonumber(row.speedFeet) or 25)
	local speedLeft = math.max(0, tonumber(row.speedRemaining) or 0)
	local speedY = compact and (y + 38) or (y + 54)
	local speedH = compact and 8 or 12

	if (UIRef and UIRef.PaintMeter) then
		UIRef.PaintMeter(x + 10, speedY, w - 20, speedH, speedLeft / speedMax, C.verdigris,
			string.format("%d / %d ft", math.floor(speedLeft), math.floor(speedMax)))
	end

	draw.SimpleText(string.format("AC %d", tonumber(row.ac) or 10), acFont,
		x + 10, y + h - (compact and 9 or 16), C.azure or Color(150, 180, 220),
		TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	if (showAllegiance) then
		local map = math.floor(tonumber(row.map) or 0)

		if (map > 0) then
			local mapWeapon = rpg.combat and rpg.combat.GetMapDisplayWeapon
				and rpg.combat.GetMapDisplayWeapon(LocalPlayer())
				or nil
			local penalty = (rpg.combat and rpg.combat.MapPenalty)
				and rpg.combat.MapPenalty({map = map}, mapWeapon)
				or (map == 1 and -5 or -10)

			draw.SimpleText(string.format("Attack penalty %d", penalty),
				acFont, x + w - 10, y + h - (compact and 9 or 16), C.danger or Color(220, 80, 80),
				TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		else
			draw.SimpleText(string.format("Allegiance: %s", row.allegiance or "?"),
				"ixSf2eTiny", x + w - 10, y + h - (compact and 9 or 16), C.textDim or Color(140, 140, 140),
				TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	return y
end

function rpg.SetHoldCActionBar(on)
	rpg._sf2eHoldCActionBar = on == true

	if (rpg._sf2eRefreshCombatActionBar) then
		rpg._sf2eRefreshCombatActionBar()
	end
end

local function hotkeyName()
	return string.lower(GetConVar("sf2e_hotbar_key") and GetConVar("sf2e_hotbar_key"):GetString() or "c")
end

local function isHotkeyDown()
	local key = hotkeyName()

	if (key == "c") then
		return input.IsKeyDown(KEY_C)
	end

	local code = input.GetKeyCode and input.GetKeyCode(key)

	if (code) then
		return input.IsKeyDown(code)
	end

	return input.IsKeyDown(KEY_C)
end

local function inLiveCombat()
	if (rpg._combatState and rpg._combatState.status != rpg.COMBAT_STATUS.ENDED and rpg._combatState.status != "ended") then
		local me = LocalPlayer():EntIndex()
		local row = rpg._combatState.combatants
			and (rpg._combatState.combatants[me] or rpg._combatState.combatants[tostring(me)])

		if (istable(row) and row.left != true) then
			return true
		end
	end

	return LocalPlayer():GetNWBool("ixSf2eInCombat", false)
end

local function updateHoldC()
	-- Typing (chat, text entries) must not count as holding C — same guard the
	-- action bar uses, applied to the vitals panel + leave button as well.
	-- Action-folder search focus is exempt: otherwise Hold-C drops and kills the picker.
	local focusBlocks = true

	if (rpg.HoldCFocusBlocksActionBar) then
		focusBlocks = rpg.HoldCFocusBlocksActionBar()
	else
		focusBlocks = vgui.GetKeyboardFocus() != nil
	end

	local down = isHotkeyDown() and !focusBlocks
	local wantBar = down and !inLiveCombat()
		and !LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)
		and LocalPlayer():GetCharacter() != nil
		and !focusBlocks

	-- Keep the OOC bar up while a folder is open and C is still held, even if
	-- the folder briefly steals keyboard focus before the exempt check runs.
	if (!wantBar and isHotkeyDown() and rpg._sf2eActionFolderOpen == true and !inLiveCombat()
		and LocalPlayer():GetCharacter() != nil
		and !LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
		wantBar = true
		down = true
	end

	if (down != holdingC) then
		holdingC = down
	end

	if (rpg._sf2eHoldCActionBar != wantBar) then
		rpg.SetHoldCActionBar(wantBar)
	end

	if (IsValid(leaveBtn)) then
		leaveBtn:SetVisible(holdingC and !inLiveCombat() and istable(rpg._sf2ePartyState) and vgui.GetKeyboardFocus() == nil)
		attachLeaveButtonToContext()
	end
end

local function ensureLeaveButton()
	if (IsValid(leaveBtn)) then
		return
	end

	leaveBtn = vgui.Create("DButton")
	leaveBtn:SetSize(220, 22)
	leaveBtn:SetText("")
	leaveBtn:SetVisible(false)
	leaveBtn:ParentToHUD()
	leaveBtn.Paint = function(me, w, h)
		surface.SetDrawColor(me:IsHovered() and Color(78, 26, 26) or Color(44, 18, 18))
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.crimson or Color(160, 40, 40))
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("LEAVE PARTY", "ixSf2eTiny", w * 0.5, h * 0.5, color_white,
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	leaveBtn.DoClick = function()
		net.Start("ixSf2ePartyAction")
			net.WriteString("leave")
			net.WriteString("")
			net.WriteString("")
		net.SendToServer()
	end
end

attachLeaveButtonToContext = function()
	if (!IsValid(leaveBtn) or !leaveBtn:IsVisible()) then
		return
	end

	local parent = IsValid(g_ContextMenu) and g_ContextMenu or nil
	if (!parent) then
		return
	end

	if (leaveBtn:GetParent() != parent) then
		leaveBtn:SetParent(parent)
	end

	-- Only write input state on change; doing it every Think makes the hovered
	-- button flicker between clickable and not.
	if (leaveBtn._sf2eMouseInput ~= true) then
		leaveBtn._sf2eMouseInput = true
		leaveBtn:SetMouseInputEnabled(true)
	end

	if (leaveBtn._sf2eKbdInput ~= false) then
		leaveBtn._sf2eKbdInput = false
		leaveBtn:SetKeyboardInputEnabled(false)
	end
end

local function detachLeaveButtonFromContext()
	if (!IsValid(leaveBtn)) then
		return
	end

	leaveBtn:ParentToHUD()
	leaveBtn:SetMouseInputEnabled(true)
end

hook.Add("Think", "ixSf2ePartyHoldC", updateHoldC)

hook.Add("OnContextMenuOpen", "ixSf2ePartyHoldC", function()
	if (hotkeyName() == "c" or hotkeyName() == "") then
		updateHoldC()
	end

	attachLeaveButtonToContext()
end)

hook.Add("OnContextMenuClose", "ixSf2ePartyHoldC", function()
	if (hotkeyName() == "c" or hotkeyName() == "") then
		updateHoldC()
	end

	detachLeaveButtonFromContext()
end)

net.Receive("ixSf2ePartyVitals", function()
	local code = net.ReadString()
	local rows = net.ReadTable() or {}

	rpg._sf2ePartyVitalsByCode = rpg._sf2ePartyVitalsByCode or {}
	rpg._sf2ePartyVitalsByCode[code] = rows

	for _, vit in ipairs(rows) do
		if (istable(vit) and vit.online == true) then
			rpg._sf2eVitalsHistory[vit.charId] = vit
		end
	end

	if (rpg.SyncPartyVitalsActive) then
		rpg.SyncPartyVitalsActive()
	end
end)

local SF2E_STAR = "\226\152\133" -- ★

local function rankStars(member)
	if (!istable(member)) then
		return ""
	end

	if (member.isLeader or member.role == "leader") then
		return "  " .. SF2E_STAR .. SF2E_STAR
	end

	if (member.role == "officer") then
		return "  " .. SF2E_STAR
	end

	return ""
end

--- Compact plate for an offline/inactive member: name + big status instead of vitals.
local function drawStatusPlate(x, y, w, h, name, status)
	surface.SetDrawColor(C.panel or Color(20, 20, 22))
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(C.brass or Color(160, 40, 40))
	surface.DrawOutlinedRect(x, y, w, h)

	if (UI and UI.DrawCorner) then
		UI.DrawCorner(x + 3, y + 3, 10, false, false)
		UI.DrawCorner(x + w - 4, y + h - 4, 10, true, true)
	end

	draw.SimpleText(fitPlateText(name, "ixSf2eTiny", w - 20), "ixSf2eTiny",
		x + 10, y + 12, C.textFaint or Color(120, 120, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(status or "OFFLINE", "ixSf2eSubheader", x + w * 0.5, y + h * 0.62,
		C.textFaint or Color(110, 110, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Online vitals row counts as "here" only if this party is their active one.
--- Missing activeCode (older server payload) is treated as active.
local function vitIsActiveHere(vit, partyCode)
	if (!istable(vit) or vit.online != true) then
		return false
	end

	return vit.activeCode == nil or vit.activeCode == partyCode
end

hook.Add("HUDPaint", "ixSf2ePartyVitalsHud", function()
	if (!IsValid(LocalPlayer()) or !LocalPlayer():GetCharacter()) then
		return
	end

	local myCharId = LocalPlayer():GetCharacter():GetID()
	local x = PANEL_PAD
	local combat = inLiveCombat()
	local party = rpg._sf2ePartyState

	ensureLeaveButton()

	if (IsValid(leaveBtn)) then
		leaveBtn:SetVisible(!combat and holdingC and istable(party) and vgui.GetKeyboardFocus() == nil)
		attachLeaveButtonToContext()
	end

	-- OOC the whole panel only appears while holding C; the hint stays up.
	if (!combat and !holdingC) then
		draw.SimpleText("Hold C for actions", "ixSf2eTiny",
			x + 10, ScrH() - 14, C.textDim or Color(120, 120, 120),
			TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		return
	end

	local y = ScrH() - PANEL_PAD

	-- Leave Party sits at the very bottom while holding C.
	if (!combat and IsValid(leaveBtn) and leaveBtn:IsVisible()) then
		local nx, ny = x, y - 22

		if (leaveBtn._sf2eBX ~= nx or leaveBtn._sf2eBY ~= ny) then
			leaveBtn._sf2eBX, leaveBtn._sf2eBY = nx, ny
			leaveBtn:SetPos(nx, ny)
		end

		y = y - 28
	end

	-- Self vitals card (hold C OOC, or always during live combat).
	local selfRow = selfCombatantRow()

	if (selfRow) then
		y = rpg.DrawVitalsPlate({
			combatant = selfRow,
			x = x,
			y = y - FULL_H,
			width = FULL_W,
			height = FULL_H,
			showAllegiance = combat,
			compact = false
		}) - 6
	end

	if (!party or !istable(party.members)) then
		return
	end
	-- Build the member list: vitals rows merged with roster-only members,
	-- online first, offline sorted to the bottom, leader/officer/name tiebreak.
	local vitals = rpg._sf2ePartyVitals or {}
	local byCharId = {}

	for _, vit in ipairs(vitals) do
		if (istable(vit) and vit.charId != myCharId) then
			byCharId[vit.charId] = vit
		end
	end

	local rows = {}

	for _, member in ipairs(party.members or {}) do
		if (member.charId != myCharId) then
			local vit = byCharId[member.charId]

			rows[#rows + 1] = {
				charId = member.charId,
				name = member.name or (vit and vit.name) or "?",
				vit = vit,
				online = vitIsActiveHere(vit, party.code),
				inactive = istable(vit) and vit.online == true and !vitIsActiveHere(vit, party.code),
				isLeader = member.isLeader == true or member.charId == party.leaderCharId,
				role = member.isLeader and "leader" or (member.role or "member")
			}
		end
	end

	for charId, vit in pairs(byCharId) do
		local found = false

		for _, row in ipairs(rows) do
			if (row.charId == charId) then
				found = true
				break
			end
		end

		if (!found) then
			rows[#rows + 1] = {
				charId = charId,
				name = vit.name or "?",
				vit = vit,
				online = vitIsActiveHere(vit, party.code),
				inactive = vit.online == true and !vitIsActiveHere(vit, party.code),
				isLeader = charId == party.leaderCharId,
				role = charId == party.leaderCharId and "leader" or "member"
			}
		end
	end

	table.sort(rows, function(a, b)
		if (a.online != b.online) then
			return a.online
		end

		if (a.isLeader != b.isLeader) then
			return a.isLeader
		end

		if ((a.role == "officer") != (b.role == "officer")) then
			return a.role == "officer"
		end

		return tostring(a.name) < tostring(b.name)
	end)

	-- Draw bottom-up so offline members land at the bottom of the stack.
	for i = #rows, 1, -1 do
		local row = rows[i]

		if (row.online and istable(row.vit)) then
			local vitRow = table.Copy(row.vit)
			vitRow.name = tostring(vitRow.name or row.name or "?") .. rankStars(row)

			rpg.DrawVitalsPlate({
				combatant = vitRow,
				x = x,
				y = y - COMPACT_H,
				width = COMPACT_W,
				height = COMPACT_H,
				compact = true,
				faded = false,
				showAllegiance = false
			})
		else
			drawStatusPlate(x, y - COMPACT_H, COMPACT_W, COMPACT_H,
				tostring(row.name or "?") .. rankStars(row),
				row.inactive and "INACTIVE" or "OFFLINE")
		end

		y = y - COMPACT_H - 4
	end

	-- Captstone: the party name sits on top of the member stack.
	draw.SimpleText(string.upper(tostring(party.displayName or party.id or "PARTY")),
		"ixSf2eSmallBold", x + 10, y - 12, C.gold or Color(196, 72, 64),
		TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)