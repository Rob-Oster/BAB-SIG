if (!CLIENT) then return end

-- Per-character hotbar: always visible in combat (via combat HUD), hold-C out of combat.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI and UI.colors or {}

local hotbarLayout = rpg.DefaultHotbarLayout and rpg.DefaultHotbarLayout() or {version = 1, rows = {}}
local oocBar
local holdingHotkey = false
local editMode = false
local downedCursor = false
local scheduleDownedVerify

CreateClientConVar("sf2e_hotbar_key", "c", true, false, "Key to hold for SF2e combat action bar out of combat (default C).")

net.Receive("ixSf2eHotbarSync", function()
	hotbarLayout = rpg.ValidateHotbarLayout(net.ReadTable())
end)

local function inCombat()
	local st = rpg._combatState

	if (!istable(st) or st.status == "ended") then
		return false
	end

	if (istable(st.order) and #st.order > 0) then
		return true
	end

	local me = LocalPlayer()

	if (!IsValid(me) or !istable(st.combatants)) then
		return false
	end

	local row = st.combatants[me:EntIndex()]

	return istable(row) and row.left != true
end

local function sendOoc(actionId, targetIndex, extra)
	net.Start("ixSf2eOocAction")
	net.WriteString(actionId or "")
	net.WriteUInt(tonumber(targetIndex) or 0, 16)
	net.WriteString(extra or "")
	net.SendToServer()
end

local function openOocSpellPicker(targetIndex)
	local character = LocalPlayer():GetCharacter()
	local spells = rpg.GetKnownSpells and rpg.GetKnownSpells(character) or {}

	if (#spells <= 0) then
		LocalPlayer():ChatPrint("You have no bioresonance spells.")
		return
	end

	local frame = vgui.Create("DFrame")

	if (UI and UI.SkinFrame) then
		UI.SkinFrame(frame, "Cast (OOC)", "Exploration casting")
	else
		frame:SetTitle("Cast (OOC)")
	end

	frame:SetSize(math.min(480, ScrW() * 0.42), math.min(520, ScrH() * 0.65))
	frame:Center()
	frame:MakePopup()

	local scroll = frame:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(12, 54, 12, 12)

	for _, spell in ipairs(spells) do
		local btn = scroll:Add("DButton")
		btn:Dock(TOP)
		btn:DockMargin(0, 0, 0, 4)
		btn:SetTall(36)
		btn:SetText(spell.name or spell.id)
		btn.DoClick = function()
			sendOoc("cast_spell", targetIndex, spell.id)
			frame:Remove()
		end
	end
end

local function destroyOocBar()
	if (IsValid(oocBar)) then
		oocBar:Remove()
	end

	oocBar = nil
end

--- Hold-C owns the mouse. HUD-parented bars sit under g_ContextMenu and never click.
local function attachOocBarToContext()
	if (!IsValid(oocBar)) then
		return
	end

	local parent = IsValid(g_ContextMenu) and g_ContextMenu or nil

	if (parent) then
		oocBar:SetParent(parent)
	end

	oocBar:SetMouseInputEnabled(true)
	oocBar:SetKeyboardInputEnabled(false)
	oocBar:MoveToFront()

	for _, child in ipairs(oocBar:GetChildren()) do
		if (IsValid(child)) then
			child:SetMouseInputEnabled(true)
			child:MoveToFront()
		end
	end
end

local function detachOocBarFromContext()
	if (!IsValid(oocBar)) then
		return
	end

	oocBar:ParentToHUD()
	oocBar:SetMouseInputEnabled(true)
end

-- Set after Respawn/Permadeath click so lagging DeathChoice NW cannot rebuild the UI.
local deathChoicePendingClear = false

local function localDyingAmount()
	local character = LocalPlayer():GetCharacter()

	if (!character or !character.GetData or !rpg.DATA_DYING) then
		return nil
	end

	return math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0))
end

local function downedChrome()
	local ply = LocalPlayer()

	if (!IsValid(ply)) then
		return nil
	end

	if (ply:GetNWBool("ixSf2eDeathChoice", false)) then
		-- Player already confirmed; wait for NW clear instead of recreating Respawn/Permadeath.
		if (deathChoicePendingClear) then
			return nil
		end

		return "dead"
	end

	deathChoicePendingClear = false

	if (ply:GetNWBool("ixSf2eKnockedOut", false) and !inCombat()) then
		local dying = localDyingAmount()

		-- Character data is authoritative. Stale KnockedOut NW after recovery must not stick UI.
		if (dying != nil and dying <= 0) then
			-- Nonlethal KO outside combat: wake-timer chrome (not Death Save).
			return "unconscious"
		end

		return "dying"
	end
end

local function keepDownedBarOnHud()
	if (!IsValid(oocBar) or !oocBar.ixDownedUi) then
		return
	end

	-- HUD-parented panels never receive clicks. A popup does, without holding C or Alt.
	local world = vgui.GetWorldPanel()

	if (oocBar:GetParent() != world) then
		oocBar:SetParent(world)
	end

	if (!oocBar.ixPopup or oocBar:GetParent() != world) then
		oocBar:MakePopup()
		oocBar.ixPopup = true
		downedCursor = true
	end

	oocBar:SetKeyboardInputEnabled(false)
	oocBar:SetMouseInputEnabled(true)
end

local function catalogById(id)
	for _, action in ipairs(rpg._combatHudActions or {}) do
		if (action.id == id) then
			return action
		end
	end

	local def = rpg.combatActions and rpg.combatActions.list and rpg.combatActions.list[id]

	if (def) then
		return {
			id = id,
			label = def.name or id,
			glyph = string.upper(string.sub(def.name or id, 1, 1)),
			cost = tonumber(def.cost) or 1,
			targeted = false,
			help = def.description or "",
			combatOnly = rpg.HOTBAR_COMBAT_ONLY and rpg.HOTBAR_COMBAT_ONLY[id]
		}
	end

	return nil
end

local function buildOocBar()
	destroyOocBar()

	if (LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
		local pad = 8
		local buttonWide, btnH = 168, 46
		local width = pad * 2 + buttonWide * 2 + 4
		local height = pad * 2 + btnH

		oocBar = vgui.Create("DPanel")
		oocBar:SetSize(width, height)
		oocBar:SetPos((ScrW() - width) * 0.5, ScrH() - height - 18)
		oocBar:ParentToHUD()
		oocBar:SetMouseInputEnabled(true)
		oocBar.ixDeathChoice = true
		oocBar.ixDownedUi = true
		oocBar.Paint = function(_, w, h)
			if (UI and UI.PaintPlate) then
				UI.PaintPlate(w, h, {fill = C.panel or Color(30, 30, 34, 220), corners = 10})
			else
				surface.SetDrawColor(30, 30, 34, 220)
				surface.DrawRect(0, 0, w, h)
			end
		end

		local function addChoice(index, label, confirm)
			local btn = oocBar:Add("DButton")

			btn:SetSize(buttonWide, btnH)
			btn:SetPos(pad + (index - 1) * (buttonWide + 4), pad)
			btn:SetText("")
			btn.Paint = function(me, w, h)
				surface.SetDrawColor(me:IsHovered() and Color(78, 26, 26) or Color(44, 18, 18))
				surface.DrawRect(0, 0, w, h)
				surface.SetDrawColor(C.crimson or Color(160, 40, 40))
				surface.DrawOutlinedRect(0, 0, w, h)
				draw.SimpleText(label, "ixSf2eSmallBold", w * 0.5, h * 0.5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
			btn.DoClick = function()
				if (confirm) then
					Derma_Query(
						"Permadeath bans this character. It is not deleted, but you cannot play them again.",
						"Permadeath",
						"Yes, ban this character",
						function()
							net.Start("ixSf2eDeathChoice")
							net.WriteString("permadeath")
							net.SendToServer()
							deathChoicePendingClear = true
							destroyOocBar()
							scheduleDownedVerify()
						end,
						"No"
					)

					return
				end

				net.Start("ixSf2eDeathChoice")
				net.WriteString("respawn")
				net.SendToServer()
				deathChoicePendingClear = true
				destroyOocBar()
				scheduleDownedVerify()
			end
		end

		addChoice(1, "Respawn", false)
		addChoice(2, "Permadeath", true)
		keepDownedBarOnHud()

		return
	end

	if (downedChrome() == "unconscious") then
		local pad = 8
		local buttonWide, btnH = 420, 78
		local width = buttonWide + pad * 2
		local height = btnH + pad * 2

		oocBar = vgui.Create("DPanel")
		oocBar:SetSize(width, height)
		oocBar:SetPos((ScrW() - width) * 0.5, ScrH() - height - 18)
		oocBar:ParentToHUD()
		oocBar:SetMouseInputEnabled(true)
		oocBar.ixDownedUi = true
		oocBar.ixUnconscious = true
		oocBar.Paint = function(_, w, h)
			if (UI and UI.PaintPlate) then
				UI.PaintPlate(w, h, {fill = C.panel or Color(30, 30, 34, 220), corners = 10})
			else
				surface.SetDrawColor(30, 30, 34, 220)
				surface.DrawRect(0, 0, w, h)
			end
		end

		local btn = oocBar:Add("DButton")

		btn:SetSize(buttonWide, btnH)
		btn:SetPos(pad, pad)
		btn:SetText("")
		btn:SetEnabled(false)
		btn:SetCursor("arrow")
		btn.DoClick = function() end
		btn.Paint = function(me, w, h)
			surface.SetDrawColor(Color(36, 28, 22))
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.crimson or Color(160, 40, 40))
			surface.DrawOutlinedRect(0, 0, w, h)

			local remain = math.max(0, tonumber(LocalPlayer():GetNWFloat("ixSf2eUnconsciousRemain", 0)) or 0)
			local mins = math.floor(remain / 60)
			local secs = math.floor(remain % 60)
			local timerText = string.format("%d:%02d", mins, secs)
			local faint = Color(200, 180, 160)

			draw.SimpleText(string.upper(timerText), "ixSf2eSmallBold", w * 0.5, 14,
				Color(216, 150, 146), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("You will awaken in 5 minutes, when someone uses the Stabilize", "ixSf2eTiny", w * 0.5, 38,
				faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("action on you, or someone restores health to you.", "ixSf2eTiny", w * 0.5, 54,
				faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		keepDownedBarOnHud()

		return
	end

	if (downedChrome() == "dying") then
		local pad = 8
		local buttonWide, btnH = 248, 64
		local width = buttonWide + pad * 2
		local height = btnH + pad * 2

		oocBar = vgui.Create("DPanel")
		oocBar:SetSize(width, height)
		oocBar:SetPos((ScrW() - width) * 0.5, ScrH() - height - 18)
		oocBar:ParentToHUD()
		oocBar:SetMouseInputEnabled(true)
		oocBar.ixDownedUi = true
		oocBar.ixDeathSave = true
		oocBar.Paint = function(_, w, h)
			if (UI and UI.PaintPlate) then
				UI.PaintPlate(w, h, {fill = C.panel or Color(30, 30, 34, 220), corners = 10})
			else
				surface.SetDrawColor(30, 30, 34, 220)
				surface.DrawRect(0, 0, w, h)
			end
		end

		local btn = oocBar:Add("DButton")

		btn:SetSize(buttonWide, btnH)
		btn:SetPos(pad, pad)
		btn:SetText("")
		btn.Paint = function(me, w, h)
			surface.SetDrawColor(me:IsHovered() and Color(78, 26, 26) or Color(44, 18, 18))
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.crimson or Color(160, 40, 40))
			surface.DrawOutlinedRect(0, 0, w, h)

			local dying = 0
			local character = LocalPlayer():GetCharacter()

			if (character and character.GetData and rpg.DATA_DYING) then
				dying = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0))
			end

			local label = dying > 0 and ("Death Save (" .. dying .. ")") or "Death Save"
			local dc = 10 + math.max(dying, 1)

			draw.SimpleText(label, "ixSf2eSmallBold", w * 0.5, h * 0.28, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("Roll when appropriate.", "ixSf2eTiny", w * 0.5, h * 0.52, Color(220, 200, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("DC " .. dc, "ixSf2eTiny", w * 0.5, h * 0.76, Color(200, 180, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		btn.DoClick = function()
			net.Start("ixSf2eOocDeathSave")
			net.SendToServer()
		end

		keepDownedBarOnHud()

		return
	end

	local slots = {}

	for _, row in ipairs(hotbarLayout.rows or {}) do
		for _, slot in ipairs(row) do
			if (istable(slot) and slot.type == "action" and rpg.HOTBAR_OOC_ALLOWED[slot.id]) then
				-- "stand" is absorbed into the drop_prone toggle button.
				local slotId = slot.id == "stand" and "drop_prone" or slot.id
				slots[#slots + 1] = catalogById(slotId) or {id = slotId, label = slotId, glyph = "?", cost = 1}
			end
		end
	end

	if (#slots == 0) then
		slots = {
			catalogById("cast_spell"),
			catalogById("battle_medicine"),
			catalogById("interact")
		}
	end

	local pad = 8
	local buttonWide, btnH = 72, 50
	local width = pad * 2 + #slots * buttonWide + math.max(0, #slots - 1) * 4
	local height = pad * 2 + btnH

	oocBar = vgui.Create("DPanel")
	oocBar:SetSize(width, height)
	oocBar:SetPos((ScrW() - width) * 0.5, ScrH() - height - 18)
	oocBar:ParentToHUD()
	oocBar:SetMouseInputEnabled(true)
	oocBar.Paint = function(_, w, h)
		if (UI and UI.PaintPlate) then
			UI.PaintPlate(w, h, {fill = C.panel or Color(30, 30, 34, 220), corners = 10})
		else
			surface.SetDrawColor(30, 30, 34, 220)
			surface.DrawRect(0, 0, w, h)
		end
	end

	for i, action in ipairs(slots) do
		if (!action) then
			continue
		end

		local btn = oocBar:Add("DButton")
		btn:SetSize(buttonWide, btnH)
		btn:SetPos(pad + (i - 1) * (buttonWide + 4), pad)
		btn:SetText("")
		btn.Paint = function(me, w, h)
			local prone = LocalPlayer():GetNWBool("ixSf2eProne", false)
			local toggleLabel = action.id == "drop_prone" and (prone and "Stand Up" or "Drop Prone")
				or (action.label or action.id)
			local toggleGlyph = action.id == "drop_prone" and (prone and "▲" or "▼") or (action.glyph or "?")

			surface.SetDrawColor(me:IsHovered() and Color(60, 28, 28) or Color(44, 18, 18))
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.crimson or Color(160, 40, 40))
			surface.DrawOutlinedRect(0, 0, w, h)
			draw.SimpleText(toggleGlyph, "ixSf2eMonogram", w * 0.5, 14, C.crimsonBright or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(toggleLabel, "ixSf2eTiny", w * 0.5, h - 10, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		btn.DoClick = function()
			local target = LocalPlayer():GetEyeTrace().Entity
			local idx = IsValid(target) and target:EntIndex() or LocalPlayer():EntIndex()

			if (action.id == "cast_spell") then
				openOocSpellPicker(idx)
				return
			end

			local sendId = action.id == "drop_prone"
				and (LocalPlayer():GetNWBool("ixSf2eProne", false) and "stand" or "drop_prone")
				or action.id

			sendOoc(sendId, idx, "")
		end
	end

	attachOocBarToContext()
end

local function setHolding(on)
	holdingHotkey = on == true

	-- Dying and dead players keep their buttons up. Releasing C must not hide them.
	if (downedChrome()) then
		if (!IsValid(oocBar) or !oocBar.ixDownedUi) then
			buildOocBar()
		else
			keepDownedBarOnHud()
		end

		return
	end

	-- Combat action bar while holding C is handled by cl_party_hud + cl_combat_hud.
	destroyOocBar()
end

local lastDownedMode = nil
local downedVerifyGen = 0

local function applyDownedChromeUi()
	local mode = downedChrome()

	if (mode) then
		local wrong = !IsValid(oocBar) or !oocBar.ixDownedUi
			or (mode == "dead" and !oocBar.ixDeathChoice)
			or (mode == "dying" and (!oocBar.ixDeathSave or oocBar.ixUnconscious))
			or (mode == "unconscious" and (!oocBar.ixUnconscious or oocBar.ixDeathSave))

		if (wrong) then
			buildOocBar()
		elseif (IsValid(oocBar)) then
			keepDownedBarOnHud()
		end
	else
		if (IsValid(oocBar) and oocBar.ixDownedUi) then
			destroyOocBar()
		end

		if (downedCursor) then
			gui.EnableScreenClicker(false)
			downedCursor = false
		end
	end

	return mode
end

--- Lag can leave Death Save / Respawn UI stuck after the server already cleared dying/dead.
--- Re-poll NW + character data several times for a few seconds after enter OR leave.
scheduleDownedVerify = function()
	downedVerifyGen = downedVerifyGen + 1
	local gen = downedVerifyGen

	for _, delay in ipairs({0.15, 0.4, 0.8, 1.4, 2.2, 3.5}) do
		timer.Simple(delay, function()
			if (gen != downedVerifyGen) then
				return
			end

			-- NW finally cleared after Respawn/Permadeath click.
			if (deathChoicePendingClear and IsValid(LocalPlayer())
				and !LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
				deathChoicePendingClear = false
			end

			applyDownedChromeUi()
		end)
	end
end

hook.Add("Think", "ixSf2eDeathChoiceBar", function()
	local mode = applyDownedChromeUi()

	if (mode != lastDownedMode) then
		lastDownedMode = mode
		-- Entering or leaving dead/dying: keep re-checking while net/character catch up.
		scheduleDownedVerify()
	end
end)

local function ensureDownedNwWatch()
	local ply = LocalPlayer()

	if (!IsValid(ply) or ply.ixSf2eDownedNwWatch) then
		return
	end

	ply.ixSf2eDownedNwWatch = true

	ply:SetNWVarProxy("ixSf2eKnockedOut", function()
		scheduleDownedVerify()
		applyDownedChromeUi()
	end)

	ply:SetNWVarProxy("ixSf2eDeathChoice", function()
		if (!LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
			deathChoicePendingClear = false
		end

		scheduleDownedVerify()
		applyDownedChromeUi()
	end)
end

-- Immediate refresh when dying/dead NW flags flip.
hook.Add("InitPostEntity", "ixSf2eDownedNwWatch", ensureDownedNwWatch)
hook.Add("CharacterLoaded", "ixSf2eDownedNwWatch", function()
	ensureDownedNwWatch()
	scheduleDownedVerify()
end)

hook.Add("CharacterVarChanged", "ixSf2eDownedChromeDying", function(character, key)
	if (character != LocalPlayer():GetCharacter()) then
		return
	end

	if (key != rpg.DATA_DYING and key != rpg.DATA_UNCONSCIOUS_REMAIN) then
		return
	end

	scheduleDownedVerify()
	applyDownedChromeUi()
end)

net.Receive("ixSf2eCancelHelixDeath", function()
	if (IsValid(ix.gui.deathScreen)) then
		ix.gui.deathScreen:Remove()
	end
end)

hook.Add("OnContextMenuOpen", "ixSf2eHotbarHoldC", function()
	-- Dying / dead buttons stay on the HUD. Don't tuck them under the context menu.
	if (downedChrome()) then
		keepDownedBarOnHud()
		return
	end

	-- Default C opens context menu; treat that as our hold key when convar is c.
	local key = string.lower(GetConVar("sf2e_hotbar_key"):GetString() or "c")

	if (key == "c" or key == "") then
		setHolding(true)
	else
		attachOocBarToContext()
	end
end)

hook.Add("OnContextMenuClose", "ixSf2eHotbarHoldC", function()
	local key = string.lower(GetConVar("sf2e_hotbar_key"):GetString() or "c")

	if (key == "c" or key == "") then
		setHolding(false)
	else
		detachOocBarFromContext()
	end
end)

hook.Add("PlayerButtonDown", "ixSf2eHotbarAltKey", function(_, button)
	local key = string.lower(GetConVar("sf2e_hotbar_key"):GetString() or "c")

	if (key == "c" or key == "") then
		return
	end

	if (input.GetKeyCode(key) == button) then
		setHolding(true)
	end
end)

hook.Add("PlayerButtonUp", "ixSf2eHotbarAltKey", function(_, button)
	local key = string.lower(GetConVar("sf2e_hotbar_key"):GetString() or "c")

	if (key == "c" or key == "") then
		return
	end

	if (input.GetKeyCode(key) == button) then
		setHolding(false)
	end
end)

concommand.Add("sf2e_hotbar_edit", function()
	editMode = !editMode
	LocalPlayer():ChatPrint(editMode and "Hotbar edit: use sf2e_hotbar_save after changing layout data." or "Hotbar edit off.")

	-- Minimal editor: reset to default and sync.
	if (editMode) then
		hotbarLayout = rpg.DefaultHotbarLayout()
		net.Start("ixSf2eHotbarSave")
			net.WriteTable(hotbarLayout)
		net.SendToServer()
		LocalPlayer():ChatPrint("Hotbar reset to default layout and saved.")
		editMode = false
	end
end)

-- Expose layout for combat HUD consumers.
function rpg.GetClientHotbarLayout()
	return hotbarLayout
end

-- Combat HUD hold-C bar reuses the OOC Cast picker.
function rpg.OpenOocSpellPicker(targetIndex)
	openOocSpellPicker(targetIndex)
end

local function onDeathScreen()
	local ply = LocalPlayer()

	if (IsValid(ix.gui.deathScreen)) then
		return true
	end

	return IsValid(ply) and !ply:Alive() and ply:GetNWBool("ixSf2eShowDeathStatus", false)
end

-- Hide Helix chat while the death screen / SF2e death status is up.
hook.Add("Think", "ixSf2eHideChatOnDeath", function()
	local chatPanel = ix.gui.chat

	if (!IsValid(chatPanel)) then
		return
	end

	if (onDeathScreen()) then
		if (chatPanel:IsVisible()) then
			chatPanel.ixSf2eHiddenForDeath = true
			chatPanel:SetVisible(false)
		end

		if (chatPanel.GetActive and chatPanel:GetActive() and chatPanel.SetActive) then
			chatPanel:SetActive(false)
		end
	elseif (chatPanel.ixSf2eHiddenForDeath) then
		chatPanel.ixSf2eHiddenForDeath = nil
		chatPanel:SetVisible(true)
	end
end)

hook.Add("StartChat", "ixSf2eBlockChatOnDeath", function()
	if (onDeathScreen()) then
		return true
	end
end)

-- Permadeath: swap Helix's "YOU ARE DEAD" for bright-red story-end copy.
hook.Add("Think", "ixSf2ePermadeathDeathScreen", function()
	local screen = ix.gui.deathScreen

	if (!IsValid(screen) or !IsValid(screen.label) or screen.ixSf2ePermadeathPatched) then
		return
	end

	if (!LocalPlayer():GetNWBool("ixSf2ePermadeathEnding", false)) then
		return
	end

	screen.ixSf2ePermadeathPatched = true

	local text = string.utf8upper("Your story has come to an end.")

	surface.SetFont("ixMenuButtonHugeFont")
	local textW, textH = surface.GetTextSize(text)
	local scrW, scrH = ScrW(), ScrH()

	screen.label:SetText(text)
	screen.label:SetTextColor(Color(255, 48, 48))
	screen.label:SizeToContents()
	screen.label:SetPos(scrW * 0.5 - textW * 0.5, scrH * 0.5 - textH * 0.5)
end)

-- Respawn only: quiet bottom status instead of Helix's "RESPAWNING..." action bar.
hook.Add("HUDPaint", "ixSf2eDeathStatusText", function()
	local ply = LocalPlayer()

	if (!IsValid(ply) or ply:Alive() or !ply:GetNWBool("ixSf2eShowDeathStatus", false)) then
		return
	end

	-- Belt-and-suspenders: never leave Helix's respawn progress bar visible.
	if ((ix.bar.actionEnd or 0) > CurTime()) then
		ix.bar.actionStart = 0
		ix.bar.actionEnd = 0
		ix.bar.actionText = ""
	end

	if (ply:GetNWBool("ixSf2ePermadeathEnding", false)) then
		return
	end

	draw.SimpleText("You will respawn shortly...", "ixSf2eBody", ScrW() * 0.5, ScrH() - 48,
		C.textDim or Color(180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
