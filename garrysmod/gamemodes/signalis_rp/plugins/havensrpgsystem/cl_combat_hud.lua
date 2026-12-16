if (!CLIENT) then return end

-- Combat HUD: initiative rail (+ GM strip) across the top, vitals and action-economy
-- diamonds at the bottom, and a clickable action bar (fighter or GM).

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI.colors

local state
local actionBar
local actionBarMode
local combatIntentStrip
local railChips = {}
local spellPicker
local actionFolder
local activateCombatAction -- set before buildActionBar; used by folder picker
local sendOocAction -- defined later; used by folder picker OOC path
local endVoteFrame
local tacticalCam = false
local camHeight = 320

-- Per-character combat intent toggles (lethal/nonlethal, future docks). Cookie-backed.
local INTENT_COOKIE = "ixSf2eCombatIntent_"

local function combatIntentCharKey()
	local character = LocalPlayer():GetCharacter()

	return character and tostring(character:GetID()) or "0"
end

local function getCombatIntents()
	local raw = cookie.GetString(INTENT_COOKIE .. combatIntentCharKey(), "")
	local data = util.JSONToTable(raw)

	if (!istable(data)) then
		data = {}
	end

	-- Default lethal (red), matching BG3-style "on until you toggle off".
	if (data.lethal == nil) then
		data.lethal = true
	end

	-- Default passthrough denied (red): others may not move through your space.
	if (data.passthrough == nil) then
		data.passthrough = false
	end

	return data
end

local function setCombatIntent(key, value)
	local data = getCombatIntents()
	data[key] = value
	cookie.Set(INTENT_COOKIE .. combatIntentCharKey(), util.TableToJSON(data) or "{}")
end

local function isStrikeLethalIntent()
	return getCombatIntents().lethal != false
end

local function toggleStrikeLethalIntent()
	setCombatIntent("lethal", !isStrikeLethalIntent())
end

local function isPassthroughIntent()
	return getCombatIntents().passthrough == true
end

local function syncPassthroughIntent()
	local on = isPassthroughIntent()

	net.Start("ixSf2ePassthroughIntent")
		net.WriteBool(on)
	net.SendToServer()
end

local function togglePassthroughIntent()
	setCombatIntent("passthrough", !isPassthroughIntent())
	syncPassthroughIntent()
end

hook.Add("InitPostEntity", "ixSf2ePassthroughIntentSync", function()
	timer.Simple(1, syncPassthroughIntent)
end)

hook.Add("CharacterLoaded", "ixSf2ePassthroughIntentSync", function()
	timer.Simple(0.25, syncPassthroughIntent)
end)

-- Optimistic Party Combat flag until character data replicates.
local partyCombatOptimistic = nil

local function isPartyCombatEnabled()
	if (partyCombatOptimistic != nil) then
		return partyCombatOptimistic == true
	end

	local character = LocalPlayer():GetCharacter()

	if (!character or !rpg.DATA_PARTY_COMBAT) then
		return false
	end

	return character:GetData(rpg.DATA_PARTY_COMBAT, false) == true
end

local function togglePartyCombat()
	local enabled = !isPartyCombatEnabled()

	partyCombatOptimistic = enabled
	net.Start("ixSf2ePartyCombatToggle")
	net.WriteBool(enabled)
	net.SendToServer()
end

--- Append Strike-only lethal/nonlethal intent onto the combat-action extra string.
local function appendStrikeIntentExtra(extra)
	local intent = isStrikeLethalIntent() and "lethal" or "nonlethal"
	extra = tostring(extra or "")

	if (extra == "") then
		return "intent:" .. intent
	end

	return extra .. "|intent:" .. intent
end

local function combatantDisplayName(combatant)
	if (rpg.combat and rpg.combat.GetDisplayName) then
		return rpg.combat.GetDisplayName(combatant, LocalPlayer())
	end

	if (!istable(combatant)) then
		return "?"
	end

	return combatant.name or "?"
end

--- Default actions offered on the bar (also seeds hotbar defaults). `cost` is display only.
-- Folder children (Step, Area Fire, athletics attacks, …) live under Strike/Stride/Feat
-- Combo folders stay off the top bar as nested children.
local ACTIONS = {
	{id = "strike", label = "Strike", glyph = "S", cost = 1, targeted = true, combatOnly = true,
		folder = "strike", folderMode = "combo",
		help = "Left click: Strike (confirm target; right click cancels aim). Right click: attack folder (Grapple, Trip, Area Fire, Power Strike, ...). MAP applies to repeats. L/NL toggle sets lethal intent."},
	{id = "stride", label = "Stride", glyph = "→", cost = 1, combatOnly = true,
		folder = "stride", folderMode = "combo",
		help = "Left click: Stride (move budget, confirm/cancel). Right click: movement folder (Step, Tumble Through, Climb, Fly, Swim)."},
	{id = "take_cover", label = "Cover", glyph = "C", cost = 1, combatOnly = true,
		help = "Claim cover for this fight and hunker until your next turn."},
	{id = "reload", label = "Reload", glyph = "R", cost = 1, combatOnly = true,
		help = "Reload the weapon in your hands."},
	{id = "parry", label = "Parry", glyph = "P", cost = 1, combatOnly = true,
		folder = "parry", folderMode = "combo",
		help = "Left click: Parry (+1 AC with a Parry weapon or Inorganic fists; trained+). Right click: defensive folder (Raise a Shield)."},
	{id = "feat", label = "Feat", glyph = "★", cost = 0, combatOnly = true,
		folder = "feat", folderMode = "folder",
		help = "Feat & technique actions: Aim, Cast, Sustain, Broken Chord, Mental Ward, Advisor, and more."},
	{id = "hide", label = "Hide", glyph = "K", cost = 1, combatOnly = true,
		help = "Stealth check to become hidden from observers."},
	{id = "seek", label = "Seek", glyph = "E", cost = 1, combatOnly = true,
		help = "Perception check to find hidden creatures."},
	{id = "aid", label = "Aid", glyph = "+", cost = 1, targeted = true, combatOnly = true,
		help = "Aid an ally so their next check gains your help."},
	{id = "stabilize", label = "Stabilize", glyph = "†", cost = 2, targeted = true, combatOnly = true,
		help = "Reduce a dying ally's dying value, or awaken an unconscious ally knocked out by nonlethal damage."},
	{id = "battle_medicine", label = "Med", glyph = "M", cost = 1, targeted = true,
		help = "Battle Medicine (once per target per day)."},
	{id = "interact", label = "Interact", glyph = "I", cost = 1,
		help = "Use an item, stim, or grenade you are holding."},
	{id = "ready", label = "Ready", glyph = "Y", cost = 2, combatOnly = true,
		help = "Ready a reaction to Strike the next hostile who acts."},
	{id = "delay", label = "Delay", glyph = "…", cost = 0, combatOnly = true,
		help = "Free action at the start of your turn. Act later, before your next turn. Your initiative becomes the count you step in on."},
	{id = "drop_prone", label = "Drop Prone", glyph = "▼", cost = 1,
		help = "Fall prone. While prone this becomes Stand Up."}
}

-- Overlay help/glyphs for folder children that are not on the top ACTIONS bar.
local FOLDER_ACTION_META = {
	step = {label = "Step", glyph = "•", cost = 1, targeted = false, combatOnly = true,
		help = "5-foot adjustment that does not provoke. Move, then left click to confirm or right click to cancel."},
	area_fire = {label = "Area Fire", glyph = "A", cost = 2, targeted = false, combatOnly = true,
		help = "Cone or burst Area Fire. Thrown splash weapons place a burst within the first range increment."},
	automatic_fire = {label = "Auto-Fire", glyph = "F", cost = 2, targeted = false, combatOnly = true,
		help = "Automatic: half-range cone (2 actions). Assault weapons morph this into Spray."},
	spray = {label = "Spray", glyph = "P", cost = 1, targeted = false, combatOnly = true,
		help = "Assault Spray: 1/3 range cone, DC-2, MAP on DC, 4 rounds per target, no area crits."},
	demoralize = {label = "Demoralize", glyph = "D", cost = 1, targeted = true, combatOnly = true,
		help = "Intimidate a foe; success inflicts frightened."},
	feint = {label = "Feint", glyph = "Ƒ", cost = 1, targeted = true, combatOnly = true,
		help = "Deception check to make a foe off-guard."},
	grapple = {label = "Grapple", glyph = "G", cost = 1, targeted = true, combatOnly = true,
		help = "Athletics attack to grab a creature."},
	shove = {label = "Shove", glyph = "W", cost = 1, targeted = true, combatOnly = true,
		help = "Athletics attack to push a creature 5 feet (10 on a crit). On success you may Stride the same distance after them for free."},
	trip = {label = "Trip", glyph = "T", cost = 1, targeted = true, combatOnly = true,
		help = "Athletics attack to knock a creature prone."},
	disarm = {label = "Disarm", glyph = "X", cost = 1, targeted = true, combatOnly = true,
		help = "Athletics attack to knock an item from a creature's grasp."},
	reposition = {label = "Reposition", glyph = "↔", cost = 1, targeted = true, combatOnly = true,
		help = "Athletics attack: pick a creature, then choose a space within your reach (5 ft, or 10 ft on a crit)."},
	escape = {label = "Escape", glyph = "⎋", cost = 1, targeted = false, combatOnly = true,
		help = "Athletics or Acrobatics to break free from grabbed or restrained."},
	point_blank_shot = {label = "Point-Blank", glyph = "B", cost = 1, targeted = true, combatOnly = true,
		help = "Point-Blank Shot with an area-fire weapon."},
	double_tap = {label = "Double Tap", glyph = "2", cost = 2, targeted = true, combatOnly = true,
		feat = "double_tap",
		help = "Soldier flourish (2 actions): Aim, then two ranged Strikes vs the same target. Requires a ranged weapon."},
	power_strike = {label = "Power Strike", glyph = "!", cost = 2, targeted = true, combatOnly = true,
		feat = "power_strike",
		help = "Soldier flourish (2 actions): one melee Strike (fists ok) that counts as two attacks for MAP and adds extra weapon dice on a hit."},
	aim = {label = "Aim", glyph = "Å", cost = 1, targeted = false, combatOnly = true,
		help = "Aim: circumstance bonus and treat cover one step worse on your next Strike."},
	cast_spell = {label = "Cast", glyph = "Ψ", cost = 2, targeted = true, combatOnly = false,
		help = "Cast a bioresonance spell or cantrip at your aim target."},
	sustain = {label = "Sustain", glyph = "∞", cost = 1, targeted = false, combatOnly = true,
		help = "Sustain a spell or Mental Ward."},
	dismiss = {label = "Dismiss", glyph = "✕", cost = 1, targeted = false, combatOnly = true,
		help = "Dismiss a sustained spell or effect."},
	broken_chord = {label = "Broken Chord", glyph = "♫", cost = 2, targeted = false, combatOnly = true, feat = "broken_chord",
		help = "Broken Chord: mental damage in a 15-foot cone (30 ft as Empyrean). Song deals 4d4, others TdT (bioresonance tier). Will save vs your DC; crit fails are deafened 1 round."},
	mental_ward = {label = "Mental Ward", glyph = "◎", cost = 1, targeted = false, combatOnly = true, feat = "mental_ward",
		help = "Raise a Resonant Mental Ward aura (Sustain to keep)."},
	advisor = {label = "Advisor", glyph = "A", cost = 1, targeted = true, combatOnly = true, feat = "advisor",
		help = "Advise an ally; they gain a +1 status bonus to their next attack or skill check."},
	direct = {label = "Direct", glyph = "D", cost = 1, targeted = true, combatOnly = true, feat = "advisor",
		help = "Direct an ally (Advisor)."},
	tumble_through = {label = "Tumble Through", glyph = "∿", cost = 1, targeted = false, combatOnly = true,
		help = "Move up to your Speed (Land/Fly/Swim/Climb). Entering within 4 ft of an unwilling creature requires Acrobatics; success treats their space as difficult terrain."},
	climb = {label = "Climb", glyph = "⇈", cost = 1, targeted = false, combatOnly = true,
		help = "Move using your Climb Speed. Greyed out without one."},
	fly = {label = "Fly", glyph = "✈", cost = 1, targeted = false, combatOnly = true,
		help = "Move using your Flying Speed. Greyed out without one."},
	swim = {label = "Swim", glyph = "≋", cost = 1, targeted = false, combatOnly = true,
		help = "Move using your Swim Speed. Greyed out without one."},
	raise_shield = {label = "Raise a Shield", glyph = "H", cost = 1, targeted = false, combatOnly = true,
		help = "Raise an equipped shield for its AC bonus and Shield Block."},
}

rpg._combatHudActions = ACTIONS

--- Prone state is mirrored to an NWBool on the player (OOC and combat), so
--- this works for both action bars without touching combatant tables.
local function localIsProne()
	return IsValid(LocalPlayer()) and LocalPlayer():GetNWBool("ixSf2eProne", false)
end

--- The action id a bar button should actually send. Drop Prone toggles into
--- Stand while prone, and Stride becomes Crawl (the only move actions allowed
--- while prone are Crawl and Stand).
local function effectiveActionId(id)
	if (id == "drop_prone") then
		return localIsProne() and "stand" or "drop_prone"
	end

	if (id == "stride") then
		return localIsProne() and "crawl" or "stride"
	end

	return id
end

local function resolveActionDisplay(id)
	id = tostring(id or "")

	for _, action in ipairs(ACTIONS) do
		if (action.id == id) then
			return action
		end
	end

	local meta = FOLDER_ACTION_META[id]
	local def = rpg.combatActions and rpg.combatActions.list and rpg.combatActions.list[id]
	local label = (meta and meta.label) or (def and def.name) or id
	local glyph = (meta and meta.glyph) or string.upper(string.sub(label, 1, 1))

	return {
		id = id,
		label = label,
		glyph = glyph,
		cost = (meta and meta.cost) or (def and tonumber(def.cost)) or 1,
		targeted = (meta and meta.targeted) or (def and def.map == true) or false,
		combatOnly = (meta and meta.combatOnly != nil) and meta.combatOnly or true,
		help = (meta and meta.help) or (def and def.description) or "",
		feat = (meta and meta.feat) or (def and def.feat),
	}
end

local function possessedCentIndex()
	local rpgRef = ix.haven and ix.haven.rpg

	if (!rpgRef or !rpgRef.GetPossessedCentIndex) then
		return 0
	end

	return rpgRef.GetPossessedCentIndex(LocalPlayer()) or 0
end

local function localCombatant()
	if (!state or !state.combatants) then
		return nil
	end

	local possessIdx = possessedCentIndex()

	if (possessIdx > 0) then
		local row = state.combatants[possessIdx] or state.combatants[tostring(possessIdx)]

		if (istable(row) and row.left != true) then
			return row
		end
	end

	local me = LocalPlayer():EntIndex()

	return state.combatants[me] or state.combatants[tostring(me)]
end

local shouldShowCombatUI

local function wantsCombatActionBar()
	if (shouldShowCombatUI(state)) then
		return true
	end

	if (!IsValid(LocalPlayer()) or !LocalPlayer():GetCharacter()
		or LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
		return false
	end

	if (rpg._sf2eHoldCActionBar == true) then
		return true
	end

	-- Folder open + C still held: keep the OOC bar even if Hold-C lagged one tick on focus steal.
	if (rpg._sf2eActionFolderOpen == true and input.IsKeyDown(KEY_C)
		and !LocalPlayer():GetNWBool("ixSf2eInCombat", false)) then
		return true
	end

	return false
end

local function actionBarCombatant()
	local row = localCombatant()

	if (istable(row)) then
		return row
	end

	if (rpg._sf2eHoldCActionBar and rpg.BuildOocCombatantRow) then
		return rpg.BuildOocCombatantRow()
	end

	return nil
end

local function combatHasStarted()
	return istable(state) and state.started == true
end

local function isMyTurn()
	if (!state or !state.order or !combatHasStarted()) then
		return false
	end

	local currentIndex = tonumber(state.order[state.turnIndex]) or state.order[state.turnIndex]
	local possessIdx = possessedCentIndex()

	if (possessIdx > 0 and currentIndex == possessIdx) then
		return true
	end

	return currentIndex == LocalPlayer():EntIndex()
end

local function equippedWeaponItem()
	local weaponItem = rpg.GetEquippedWeaponItem and rpg.GetEquippedWeaponItem(LocalPlayer())
	local possessIdx = possessedCentIndex()

	if (possessIdx > 0 and rpg.GetCentWeaponItem) then
		local cent = Entity(possessIdx)

		if (IsValid(cent)) then
			weaponItem = rpg.GetCentWeaponItem(cent)
		end
	end

	return weaponItem
end

local function alternateMoveSpeedFeet(kind)
	local row = localCombatant()
	local possessIdx = possessedCentIndex()

	if (kind == "fly") then
		if (possessIdx > 0 and rpg.GetCentFlyingSpeed) then
			return math.max(0, math.floor(tonumber(rpg.GetCentFlyingSpeed(Entity(possessIdx))) or 0))
		end

		return math.max(0, math.floor(tonumber(row and (row.flyingSpeedFeet or row.flyingSpeed)) or 0))
	end

	if (kind == "climb") then
		return math.max(0, math.floor(tonumber(row and (row.climbSpeedFeet or row.climbSpeed)) or 0))
	end

	if (kind == "swim") then
		return math.max(0, math.floor(tonumber(row and (row.swimSpeedFeet or row.swimSpeed)) or 0))
	end

	return 0
end

--- Shared availability for bar Think + folder greying (weapon rules, prone, speeds, feats).
local function actionIsAvailable(actionId)
	local id = tostring(actionId or "")
	local action = resolveActionDisplay(id)
	local weaponItem = equippedWeaponItem()
	local prone = localIsProne()
	local allowed = true

	if (id == "strike") then
		local mode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem)
		allowed = mode != "blocked_area"
	elseif (id == "area_fire") then
		local isThrow = rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem)
		allowed = (rpg.IsAreaOnlyWeapon and rpg.IsAreaOnlyWeapon(weaponItem))
			or isThrow
			or (rpg.IsThrownGrenade and rpg.IsThrownGrenade(weaponItem))
			or (rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem))
	elseif (id == "automatic_fire") then
		allowed = rpg.IsAutomaticWeapon and rpg.IsAutomaticWeapon(weaponItem) == true
	elseif (id == "spray") then
		allowed = rpg.IsAssaultWeapon and rpg.IsAssaultWeapon(weaponItem) == true
	elseif (id == "step" or id == "tumble_through") then
		allowed = !prone
	elseif (id == "climb") then
		allowed = !prone and alternateMoveSpeedFeet("climb") >= 5
	elseif (id == "fly") then
		allowed = !prone and alternateMoveSpeedFeet("fly") >= 5
	elseif (id == "swim") then
		allowed = !prone and alternateMoveSpeedFeet("swim") >= 5
	elseif (id == "stride") then
		allowed = true
	elseif (id == "parry") then
		local character = LocalPlayer():GetCharacter()
		local fist = rpg.GetUnarmedWeaponItem and rpg.GetUnarmedWeaponItem(character) or nil
		local checkItem = istable(weaponItem) and weaponItem or fist

		allowed = rpg.CanParryWith and rpg.CanParryWith(checkItem, character) == true
	elseif (id == "raise_shield") then
		if (possessedCentIndex() > 0) then
			allowed = true
		else
			allowed = rpg.GetEquippedShieldItem and rpg.GetEquippedShieldItem(LocalPlayer()) != nil
		end
	elseif (id == "double_tap") then
		local mode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem)
		allowed = mode == "ranged"
	elseif (id == "power_strike") then
		local mode = rpg.GetWeaponStrikeMode and rpg.GetWeaponStrikeMode(weaponItem)
		allowed = mode == "melee" or mode == "unarmed" or !istable(weaponItem)
	end

	if (action.feat and rpg.HasFeat) then
		local character = LocalPlayer():GetCharacter()
		allowed = allowed and character ~= nil and rpg.HasFeat(character, action.feat) == true
	end

	return allowed
end

--- Combo buttons stay clickable when the primary is grey but a folder child is usable (e.g. Parry → Shield).
local function comboFolderHasAvailable(folderId)
	local ids = rpg.ResolveActionFolderIds and rpg.ResolveActionFolderIds(folderId) or {}

	for _, id in ipairs(ids) do
		if (actionIsAvailable(id)) then
			return true
		end
	end

	return false
end

--- True when this client should show combat HUD / action bar for the given sync.
--- Driven by payload membership so we do not race NetworkedBool replication.
function shouldShowCombatUI(payload)
	payload = payload or state

	if (!istable(payload)) then
		return false
	end

	if (payload.status == rpg.COMBAT_STATUS.ENDED or payload.status == "ended") then
		return false
	end

	if (!istable(payload.order)) then
		return false
	end

	local possessIdx = possessedCentIndex()

	if (possessIdx > 0) then
		local row = payload.combatants and (payload.combatants[possessIdx] or payload.combatants[tostring(possessIdx)])

		if (istable(row) and row.left != true) then
			return true
		end
	end

	local ply = LocalPlayer()

	if (!IsValid(ply)) then
		return false
	end

	if (ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return false
	end

	local me = ply:EntIndex()
	local row = payload.combatants and (payload.combatants[me] or payload.combatants[tostring(me)])

	return istable(row) and row.left != true
end

local function inCombat()
	return shouldShowCombatUI(state)
end

--- net.WriteTable may stringify sparse numeric keys; normalize back to numbers.
local function normalizeCombatPayload(payload)
	if (!istable(payload)) then
		return nil
	end

	if (istable(payload.order)) then
		for i, idx in ipairs(payload.order) do
			payload.order[i] = tonumber(idx) or idx
		end
	end

	if (istable(payload.combatants)) then
		local combatants = {}

		for key, row in pairs(payload.combatants) do
			local idx = tonumber(key) or key

			if (istable(row)) then
				row.entIndex = tonumber(row.entIndex) or row.entIndex or idx
				combatants[idx] = row
			end
		end

		payload.combatants = combatants
	end

	return payload
end

local function sendAction(actionId, targetIndex, extra, aimPos)
	local row = localCombatant and localCombatant() or nil

	if (istable(row) and row.movePreview == true) then
		LocalPlayer():Notify("Confirm or cancel your movement first (left/right click).")
		return
	end

	net.Start("ixSf2eCombatAction")
	net.WriteString(actionId or "")
	net.WriteUInt(tonumber(targetIndex) or 0, 16)
	net.WriteString(extra or "")
	net.WriteBool(isvector(aimPos))

	if (isvector(aimPos)) then
		net.WriteVector(aimPos)
	end

	net.SendToServer()
end

local openCombatVoteFrame -- defined below; used by the spell picker's overcharge prompt

local function openSpellPicker(targetIndex)
	local character = LocalPlayer():GetCharacter()
	local spells = rpg.GetKnownSpells(character)

	if (#spells <= 0) then
		LocalPlayer():ChatPrint("You have no bioresonance spells.")
		return
	end

	if (IsValid(spellPicker)) then
		spellPicker:Remove()
	end

	spellPicker = vgui.Create("DFrame")
	UI.SkinFrame(spellPicker, "Cast", "Choose a bioresonance effect")
	spellPicker:SetSize(math.min(520, ScrW() * 0.46), math.min(560, ScrH() * 0.7))
	spellPicker:Center()
	spellPicker:MakePopup()

	local scroll = spellPicker:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(14, 58, 14, 14)

	-- Unease feat: once per combat, picking a target here adds a free-action
	-- Frightened 1 Will save when the spell resolves.
	local uneaseCombo
	local actorRow = localCombatant()
	local canUnease = character and rpg.HasFeat and rpg.HasFeat(character, "unease")
		and (!istable(actorRow) or actorRow.uneaseUsed ~= true)

	-- Synaptic Overcharge: once per day, offer to heighten a rank 1-3
	-- bioresonance spell by 1 without spending a higher slot.
	local overchargeDaily = character and character.GetData
		and character:GetData("sf2e_feat_daily", {})["synaptic_overcharge"] == os.date("%Y-%m-%d")
	local canOvercharge = character and rpg.HasFeat and rpg.HasFeat(character, "synaptic_overcharge")
		and !overchargeDaily

	if (canUnease and state and istable(state.combatants)) then
		local myIdx = istable(actorRow) and actorRow.entIndex or LocalPlayer():EntIndex()
		local targets = {}

		for idx, row in pairs(state.combatants) do
			local entIdx = tonumber(row and row.entIndex) or tonumber(idx)

			if (istable(row) and entIdx and entIdx ~= myIdx
				and row.observer ~= true and row.left ~= true) then
				targets[#targets + 1] = {idx = entIdx, name = combatantDisplayName(row)}
			end
		end

		table.sort(targets, function(a, b)
			return string.lower(a.name) < string.lower(b.name)
		end)

		if (#targets > 0) then
			uneaseCombo = scroll:Add("DComboBox")
			uneaseCombo:Dock(TOP)
			uneaseCombo:DockMargin(0, 0, 0, 8)
			uneaseCombo:SetTall(26)
			uneaseCombo:SetValue("Unease: no target")
			uneaseCombo:AddChoice("Unease: no target", 0, true)

			local defaultIdx = tonumber(targetIndex) or 0

			for _, t in ipairs(targets) do
				uneaseCombo:AddChoice("Unease: " .. t.name, t.idx, t.idx == defaultIdx)
			end
		end
	end

	for _, spell in ipairs(spells) do
		local card = UI.Card(scroll, {
			title = spell.name,
			subtitle = spell.cantrip and "Cantrip" or (spell.focus and "Focus" or ("Rank " .. spell.rank)),
			body = spell.description,
			accent = C.violet,
			tall = 86,
			onClick = function()
				local extra = spell.id

				if (IsValid(uneaseCombo)) then
					local _, data = uneaseCombo:GetSelected()
					local uneaseIdx = tonumber(data) or 0

					if (uneaseIdx > 0) then
						extra = spell.id .. "|unease=" .. uneaseIdx
					end
				end

				local function send(extraId)
					sendAction("cast_spell", targetIndex, extraId)

					if (IsValid(spellPicker)) then
						spellPicker:Remove()
					end
				end

				local rank = tonumber(spell.rank) or 0
				local isBioSpell = spell.tradition == "bioresonance"

				for _, trait in ipairs(spell.traits or {}) do
					if (trait == "bioresonance") then isBioSpell = true end
				end

				local heightenable = canOvercharge and isBioSpell
					and rank >= 1 and rank <= 3
					and !spell.cantrip and !spell.focus
					and spell.cost ~= "focus"

				if (heightenable) then
					openCombatVoteFrame({
						prompt = string.format(
							"Heighten %s by 1 rank with Synaptic Overcharge? (Once per day; you become Drained 1 afterward.)",
							spell.name or spell.id),
						title = "SYNAPTIC OVERCHARGE",
						subtitle = "Once per day",
						frameW = 480,
						onYes = function()
							send(extra .. "|overcharge")
						end,
						onNo = function()
							send(extra)
						end
					})
				else
					send(extra)
				end
			end
		})

		card:Dock(TOP)
		card:DockMargin(0, 0, 0, 6)
	end
end

local function closeActionFolder()
	if (IsValid(actionFolder)) then
		actionFolder:Remove()
	end

	actionFolder = nil
	rpg._sf2eActionFolderOpen = false
end

local function focusIsInsideActionFolder()
	local focus = vgui.GetKeyboardFocus()

	if (!IsValid(focus) or !IsValid(actionFolder)) then
		return false
	end

	while (IsValid(focus)) do
		if (focus == actionFolder) then
			return true
		end

		focus = focus:GetParent()
	end

	return false
end

--- Hold-C treats any keyboard focus as "typing" and drops the OOC bar. Folder search
--- must not count, or the picker dies the frame the search box / frame takes focus.
function rpg.HoldCFocusBlocksActionBar()
	local focus = vgui.GetKeyboardFocus()

	if (!IsValid(focus)) then
		return false
	end

	if (focusIsInsideActionFolder() or rpg._sf2eActionFolderOpen == true) then
		return false
	end

	return true
end

local function openActionFolder(folderId)
	local folder = rpg.ACTION_FOLDERS and rpg.ACTION_FOLDERS[folderId]

	if (!istable(folder)) then
		return
	end

	closeActionFolder()

	local ids = rpg.ResolveActionFolderIds and rpg.ResolveActionFolderIds(folderId) or {}
	local rows = {}

	for _, id in ipairs(ids) do
		local action = resolveActionDisplay(id)
		local available = actionIsAvailable(id)

		if (!inCombat()) then
			available = available and rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED[id] == true
		end

		rows[#rows + 1] = {
			id = id,
			action = action,
			title = action.label,
			subtitle = string.format("%d action%s", action.cost, action.cost == 1 and "" or "s"),
			body = action.help,
			canTake = available,
			available = available,
		}
	end

	-- Flag BEFORE MakePopup: Hold-C Think can run as soon as the frame takes focus.
	rpg._sf2eActionFolderOpen = true

	actionFolder = vgui.Create("DFrame")
	UI.SkinFrame(actionFolder, folder.title or "Actions", folder.subtitle or "Choose an action")
	actionFolder:SetSize(math.min(520, ScrW() * 0.46), math.min(560, ScrH() * 0.7))
	actionFolder:Center()
	actionFolder:SetDeleteOnClose(true)
	actionFolder:SetKeyboardInputEnabled(true)
	actionFolder:SetMouseInputEnabled(true)
	-- Independent popup — do NOT parent under g_ContextMenu. Context rebuilds wipe children
	-- and that was killing the OOC folder after the first rendered frame.
	actionFolder:MakePopup()
	actionFolder:MoveToFront()

	actionFolder.OnRemove = function(pnl)
		-- Only clear if this is still the active folder (re-open can race Remove).
		if (actionFolder == pnl) then
			actionFolder = nil
			rpg._sf2eActionFolderOpen = false
		end
	end

	local search = actionFolder:Add("DTextEntry")
	search:Dock(TOP)
	search:DockMargin(14, 58, 14, 6)
	search:SetTall(28)
	search:SetFont("ixSf2eSmall")
	search:SetUpdateOnType(true)
	search:SetAllowNonAsciiCharacters(true)

	if (search.SetPlaceholderText) then
		search:SetPlaceholderText("Search actions...")
	end

	-- Don't auto-focus search; clicking into it is fine (Hold-C exempts folder focus).
	if (search.KillFocus) then
		timer.Simple(0, function()
			if (IsValid(search) and search.KillFocus) then
				search:KillFocus()
			end

			if (IsValid(actionFolder) and actionFolder.KillFocus) then
				actionFolder:KillFocus()
			end
		end)
	end

	local scroll = actionFolder:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(14, 0, 14, 14)

	local function rebuild()
		scroll:Clear()

		local ordered = UI.OrderedPicks and UI.OrderedPicks(search:GetValue(), rows) or rows

		if (!UI.OrderedPicks) then
			table.sort(ordered, function(a, b)
				if (a.available != b.available) then
					return a.available and !b.available
				end

				return string.lower(a.title or "") < string.lower(b.title or "")
			end)
		end

		for _, row in ipairs(ordered) do
			local available = row.available == true
			local card = UI.Card(scroll, {
				title = row.title,
				subtitle = available and row.subtitle or "Unavailable",
				body = row.body,
				accent = available and C.brass or C.textFaint,
				tall = 78,
				locked = !available,
				onClick = function()
					if (!available) then
						return
					end

					closeActionFolder()

					if (!inCombat()) then
						if (row.id == "cast_spell") then
							local target = LocalPlayer():GetEyeTrace().Entity
							local targetIndex = IsValid(target) and target:EntIndex() or LocalPlayer():EntIndex()

							if (rpg.OpenOocSpellPicker) then
								rpg.OpenOocSpellPicker(targetIndex)
							else
								LocalPlayer():ChatPrint("OOC casting is unavailable.")
							end

							return
						end

						if (rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED[row.id]) then
							if (row.id == "battle_medicine" or row.id == "interact"
								or row.id == "strike" or row.id == "stabilize" or row.id == "aid") then
								beginHoverAction(row.action, function(idx)
									sendOocAction(row.id, idx, "")
								end)
							else
								sendOocAction(row.id, LocalPlayer():EntIndex(), "")
							end
						end

						return
					end

					if (isfunction(activateCombatAction)) then
						activateCombatAction(row.action)
					end
				end
			})

			card:Dock(TOP)
			card:DockMargin(0, 0, 0, 6)

			if (IsValid(card) and row.body and row.body != "") then
				UI.SetTooltip(card, {
					string.format("%s (%s)", row.title, row.subtitle or ""),
					row.body,
				})
			end
		end
	end

	search.OnValueChange = function()
		rebuild()
	end

	rebuild()
end

local function releaseCombatPanel(panel)
	if (!IsValid(panel)) then
		return
	end

	-- A popup that is deleted while it owns the mouse leaves every later
	-- button unable to take clicks. Step off the popup layer first.
	panel.ixAltPopup = nil
	panel:SetKeyboardInputEnabled(false)

	if (panel.MouseCapture) then
		panel:MouseCapture(false)
	end

	if (panel.KillFocus) then
		panel:KillFocus()
	end

	panel:ParentToHUD()
end

local function destroyRailChips()
	for _, chip in ipairs(railChips) do
		releaseCombatPanel(chip)

		if (IsValid(chip)) then
			chip:Remove()
		end
	end

	railChips = {}
	rpg._sf2eCardHoverEnt = nil
end

local function destroyActionBar(closeFolders)
	releaseCombatPanel(actionBar)

	if (IsValid(combatIntentStrip)) then
		combatIntentStrip:Remove()
	end

	combatIntentStrip = nil

	if (IsValid(actionBar)) then
		actionBar:Remove()
	end

	actionBar = nil
	actionBarMode = nil

	if (IsValid(spellPicker)) then
		spellPicker:Remove()
	end

	-- Hold-C / mode rebuilds call this often; closing the folder there makes OOC RMB flash one frame.
	if (closeFolders != false) then
		closeActionFolder()
	end
end

local function localDyingValue(combatant)
	if (LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
		return 0
	end

	-- Prefer the lower of character vs combat sync so a successful Death Save cannot
	-- stick the Death Save bar while one side still lags.
	local character = LocalPlayer():GetCharacter()
	local fromChar, fromCombat

	if (character and character.GetData and rpg.DATA_DYING) then
		fromChar = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0))
	end

	if (combatant and combatant.entIndex == LocalPlayer():EntIndex()) then
		fromCombat = math.max(0, math.floor(tonumber(combatant.dying) or 0))
	end

	if (fromChar != nil and fromCombat != nil) then
		return math.min(fromChar, fromCombat)
	end

	if (fromChar != nil) then
		return fromChar
	end

	if (fromCombat != nil) then
		return fromCombat
	end

	return 0
end

local function localUnconsciousRemain(combatant)
	local remain = math.max(0, tonumber(LocalPlayer():GetNWFloat("ixSf2eUnconsciousRemain", 0)) or 0)

	if (remain <= 0 and combatant and combatant.entIndex == LocalPlayer():EntIndex()) then
		remain = math.max(0, tonumber(combatant.unconsciousRemain) or 0)
	end

	local character = LocalPlayer():GetCharacter()

	if (remain <= 0 and character and character.GetData and rpg.DATA_UNCONSCIOUS_REMAIN) then
		remain = math.max(0, tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0)
	end

	return remain
end

local function formatUnconsciousTimer(remainSeconds)
	remainSeconds = math.max(0, tonumber(remainSeconds) or 0)

	if (combatHasStarted()) then
		local slice = math.max(1, tonumber(rpg.SECONDS_PER_ROUND) or 6)
		local rounds = math.max(0, math.ceil(remainSeconds / slice))

		if (rounds == 1) then
			return "1 round"
		end

		return rounds .. " rounds"
	end

	local mins = math.floor(remainSeconds / 60)
	local secs = math.floor(remainSeconds % 60)

	return string.format("%d:%02d", mins, secs)
end

local function resolveActionBarMode()
	if (possessedCentIndex() > 0) then
		return "fighter"
	end

	local combatant = actionBarCombatant()

	if (combatant and combatant.observer == true) then
		return "gm"
	end

	if (LocalPlayer():GetNWBool("ixSf2eDeathChoice", false)) then
		return "fighter"
	end

	-- Dying value alone drives the Death Save bar (ignore stale downed flags once dying is 0).
	if (combatant and combatant.left != true and localDyingValue(combatant) > 0) then
		return "dying"
	end

	-- Nonlethal KO: same pose as dying, but wake-timer UI instead of Death Save.
	if (combatant and combatant.left != true
		and LocalPlayer():GetNWBool("ixSf2eKnockedOut", false)
		and localDyingValue(combatant) <= 0) then
		return "unconscious"
	end

	if (combatant and combatant.left != true and combatant.delaying) then
		return "delay"
	end

	return "fighter"
end

local function listGmCombatants()
	local list = {}

	if (!state or !istable(state.combatants)) then
		return list
	end

	for _, row in pairs(state.combatants) do
		if (istable(row) and row.observer == true and row.left != true and row.isCent != true) then
			list[#list + 1] = row
		end
	end

	table.sort(list, function(a, b)
		return string.lower(combatantDisplayName(a)) < string.lower(combatantDisplayName(b))
	end)

	return list
end

local function playerCombatRow()
	if (!state or !istable(state.combatants)) then
		return nil
	end

	local me = LocalPlayer():EntIndex()

	return state.combatants[me] or state.combatants[tostring(me)]
end

local function canConfirmStartCombat()
	if (!inCombat() or combatHasStarted()) then
		return false
	end

	-- Fighter we're controlling (CENT while possessing, else our body).
	local actor = localCombatant()

	if (!actor or actor.left == true) then
		return false
	end

	if (!rpg.combat.AllInitiativeRolled(state)) then
		return false
	end

	local gms = listGmCombatants()
	local staffRow = playerCombatRow()

	-- When a GM observer is present, only GMs may Start Combat.
	-- Possessing uses the CENT as localCombatant(), so check the staff body row.
	if (#gms > 0) then
		return istable(staffRow) and staffRow.observer == true and staffRow.left != true
	end

	-- No GM: any fighter (including a possessed CENT) can start.
	return true
end

local function requestSetObserver(entIndex, wantObserver)
	net.Start("ixSf2eCombatSetObserver")
		net.WriteUInt(tonumber(entIndex) or 0, 16)
		net.WriteBool(wantObserver == true)
	net.SendToServer()
end

local function requestEndCombat()
	net.Start("ixSf2eCombatRequestEnd")
	net.SendToServer()
end

local function requestLeaveCombat()
	net.Start("ixSf2eCombatRequestLeave")
	net.SendToServer()
end

local function requestConfirmStartCombat()
	net.Start("ixSf2eCombatConfirmStart")
	net.SendToServer()
end

-- Only write mouse/keyboard input state when it actually changes; calling
-- SetMouseInputEnabled every frame makes hovered buttons flicker between
-- clickable and not.
local function setMouseInputOnce(panel, enabled)
	if (panel._sf2eMouseInput ~= enabled) then
		panel._sf2eMouseInput = enabled
		panel:SetMouseInputEnabled(enabled)
	end
end

local function setKbdInputOnce(panel, enabled)
	if (panel._sf2eKbdInput ~= enabled) then
		panel._sf2eKbdInput = enabled
		panel:SetKeyboardInputEnabled(enabled)
	end
end

local function placeCombatIntentStrip()
	if (!IsValid(combatIntentStrip) or !IsValid(actionBar)) then
		return
	end

	local ax, ay = actionBar:GetPos()

	combatIntentStrip:SetPos(ax, ay - combatIntentStrip:GetTall() - 4)
	setMouseInputOnce(combatIntentStrip, true)
	setKbdInputOnce(combatIntentStrip, false)
	combatIntentStrip:MoveToFront()
end

local function placeActionBar()
	if (!IsValid(actionBar)) then
		return
	end

	local width, height = actionBar:GetWide(), actionBar:GetTall()
	local newX, newY = (ScrW() - width) * 0.5, ScrH() - height - 18

	-- Only move when the target actually changed; a same-value SetPos every
	-- Think makes hovered buttons flicker between clickable and not.
	if (actionBar._sf2eBarX ~= newX or actionBar._sf2eBarY ~= newY) then
		actionBar._sf2eBarX, actionBar._sf2eBarY = newX, newY
		actionBar:SetPos(newX, newY)
	end

	setMouseInputOnce(actionBar, true)
	setKbdInputOnce(actionBar, false)
	actionBar:MoveToFront()
	placeCombatIntentStrip()
end

--- Context menu (hold C) owns the mouse. HUD-parented panels sit under it and never
--- see hover/click, so reparent the bar onto g_ContextMenu while C is held.
local function armCombatClickPanel(panel)
	if (!IsValid(panel)) then
		return
	end

	setMouseInputOnce(panel, true)
	setKbdInputOnce(panel, false)

	if (panel.SetWorldClicker) then
		panel:SetWorldClicker(false)
	end

	for _, child in ipairs(panel:GetChildren() or {}) do
		if (IsValid(child)) then
			setMouseInputOnce(child, true)
			setKbdInputOnce(child, false)

			if (child.SetWorldClicker) then
				child:SetWorldClicker(false)
			end
		end
	end

	panel:MoveToFront()
end

local function attachCombatHudToContext()
	local parent = IsValid(g_ContextMenu) and g_ContextMenu or nil

	if (!parent) then
		return
	end

	for _, chip in ipairs(railChips) do
		if (IsValid(chip)) then
			if (chip:GetParent() != parent) then
				chip:SetParent(parent)
				chip._sf2eCtxArmed = nil
			end

			if (chip._sf2eCtxArmed ~= true) then
				chip.ixAltPopup = nil
				armCombatClickPanel(chip)
				chip._sf2eCtxArmed = true
			end
		end
	end

	if (IsValid(actionBar)) then
		if (actionBar:GetParent() != parent) then
			actionBar:SetParent(parent)
			actionBar._sf2eCtxArmed = nil
		end

		if (actionBar._sf2eCtxArmed ~= true) then
			actionBar.ixAltPopup = nil
			placeActionBar()
			armCombatClickPanel(actionBar)
			actionBar._sf2eCtxArmed = true
		end
	end

	if (IsValid(combatIntentStrip)) then
		if (combatIntentStrip:GetParent() != parent) then
			combatIntentStrip:SetParent(parent)
			combatIntentStrip._sf2eCtxArmed = nil
		end

		if (combatIntentStrip._sf2eCtxArmed ~= true) then
			combatIntentStrip.ixAltPopup = nil
			placeCombatIntentStrip()
			armCombatClickPanel(combatIntentStrip)
			combatIntentStrip._sf2eCtxArmed = true
		end
	end
end

local function detachCombatHudFromContext()
	for _, chip in ipairs(railChips) do
		if (IsValid(chip)) then
			chip:ParentToHUD()
			chip:SetMouseInputEnabled(true)
			chip._sf2eCtxArmed = nil
			chip._sf2eCtxSilenced = nil
		end
	end

	if (IsValid(actionBar)) then
		actionBar:ParentToHUD()
		placeActionBar()
		actionBar:SetMouseInputEnabled(true)
		actionBar._sf2eCtxArmed = nil
		actionBar._sf2eCtxSilenced = nil
	end

	if (IsValid(combatIntentStrip)) then
		combatIntentStrip:ParentToHUD()
		placeCombatIntentStrip()
		combatIntentStrip:SetMouseInputEnabled(true)
		combatIntentStrip._sf2eCtxArmed = nil
		combatIntentStrip._sf2eCtxSilenced = nil
	end
end

local function paintGlyphButton(me, w, h, glyph, label, enabledColor, outlineColor)
	local enabled = me:IsEnabled()
	local hovered = me:IsHovered() and enabled

	surface.SetDrawColor(hovered and C.panelLight or (enabled and Color(50, 20, 20) or C.panelDark))
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(outlineColor or C.crimson)
	surface.DrawOutlinedRect(0, 0, w, h)
	draw.SimpleText(glyph or "?", "ixSf2eMonogram", w * 0.5, 16,
		enabledColor or C.crimsonBright, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(label or "", "ixSf2eTiny", w * 0.5, h - 12,
		enabled and C.text or C.textFaint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function addEndCombatButton(parent, x, y, buttonWide, rowH)
	local button = UI.Button(parent, "", "ghost", requestEndCombat)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, {
		"End Combat",
		"GMs end immediately. Otherwise GMs are asked to allow, or all players vote Yes if no GM is present."
	})
	button.Paint = function(me, w, h)
		local hovered = me:IsHovered()

		surface.SetDrawColor(hovered and C.panelLight or C.panelDark)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.brassDim)
		surface.DrawOutlinedRect(0, 0, w, h)
		-- Compact stop square (◎ was too wide and collided with the two-line label).
		local stop = C.crimsonBright or C.danger or Color(200, 60, 60)
		local sw = 10
		surface.SetDrawColor(stop)
		surface.DrawRect(math.floor((w - sw) * 0.5), 8, sw, sw)
		draw.SimpleText("End", "ixSf2eTiny", w * 0.5, h - 22, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Combat", "ixSf2eTiny", w * 0.5, h - 10, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

local function addLeaveCombatButton(parent, x, y, buttonWide, rowH)
	local button = UI.Button(parent, "", "ghost", requestLeaveCombat)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, {
		"Leave Combat",
		"GMs leave immediately. Otherwise GMs are asked to allow, or all players vote Yes if no GM is present. Combat ends on its own if nobody remains."
	})
	button.Paint = function(me, w, h)
		local hovered = me:IsHovered()

		surface.SetDrawColor(hovered and C.panelLight or C.panelDark)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.brassDim)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("⇢", "ixSf2eMonogram", w * 0.5, 14, C.verdigris or C.azure, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Leave", "ixSf2eTiny", w * 0.5, h - 22, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Combat", "ixSf2eTiny", w * 0.5, h - 10, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

local function addStartCombatButton(parent, x, y, buttonWide, rowH)
	local button = UI.Button(parent, "", "ghost", requestConfirmStartCombat)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, {
		"Start Combat",
		"Locks initiative and opens the first turn once everyone has rolled. If a GM is present, only a GM can press this."
	})
	button.Paint = function(me, w, h)
		local hovered = me:IsHovered()

		surface.SetDrawColor(hovered and C.panelLight or Color(36, 48, 28))
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.verdigris or C.brassBright)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("▶", "ixSf2eMonogram", w * 0.5, 16, C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Start Combat", "ixSf2eTiny", w * 0.5, h - 12, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

local xpFrame

local function openSetXpPrompt()
	if (IsValid(xpFrame)) then
		xpFrame:Remove()
	end

	local ranks = {"trivial", "low", "moderate", "severe", "extreme", "legendary"}

	xpFrame = vgui.Create("DFrame")
	UI.SkinFrame(xpFrame, "Encounter XP", "Combat awards nothing until you set this")
	xpFrame:SetSize(380, 120 + (#ranks * 40) + 90)
	xpFrame:Center()
	xpFrame:MakePopup()

	local function sendXp(rank, amount)
		net.Start("ixSf2eCombatSetXp")
		net.WriteString(rank or "")
		net.WriteUInt(math.Clamp(math.floor(tonumber(amount) or 0), 0, 10000), 16)
		net.SendToServer()

		if (IsValid(xpFrame)) then
			xpFrame:Remove()
		end
	end

	local list = xpFrame:Add("DPanel")
	list:Dock(TOP)
	list:DockMargin(14, 58, 14, 0)
	list:SetTall(#ranks * 40)
	list.Paint = function() end

	for _, id in ipairs(ranks) do
		local def = rpg.XP_RANKS[id] or {label = id, xp = 0}
		local btn = UI.Button(list, string.format("%s (%d XP)", def.label, def.xp), "ghost", function()
			sendXp(id, 0)
		end)

		btn:Dock(TOP)
		btn:DockMargin(0, 0, 0, 4)
	end

	local customRow = xpFrame:Add("DPanel")
	customRow:Dock(TOP)
	customRow:DockMargin(14, 8, 14, 0)
	customRow:SetTall(36)
	customRow.Paint = function() end

	local entry = customRow:Add("DTextEntry")
	entry:Dock(FILL)
	entry:DockMargin(0, 0, 8, 0)
	entry:SetFont("ixSf2eBody")
	entry:SetNumeric(true)
	entry:SetPlaceholderText("Custom XP")

	local useCustom = UI.Button(customRow, "Set", "primary", function()
		local amount = math.floor(tonumber(entry:GetValue()) or 0)

		if (amount <= 0) then
			return
		end

		sendXp("", amount)
	end)
	useCustom:Dock(RIGHT)
	useCustom:SetWide(72)

	local clear = UI.Button(xpFrame, "No XP", "danger", function()
		sendXp("", 0)
	end)
	clear:Dock(BOTTOM)
	clear:DockMargin(14, 8, 14, 12)
end

local function addSetXpButton(parent, x, y, buttonWide, rowH)
	local current = "No XP"

	if (state and state.awardXp) then
		local amount = math.floor(tonumber(state.xpAmount) or 0)

		if (amount > 0) then
			current = amount .. " XP"
		else
			local rank = rpg.XP_RANKS[state.xpRank or ""]
			current = rank and (rank.label .. " (" .. rank.xp .. ")") or "Set"
		end
	end

	local button = UI.Button(parent, "", "ghost", openSetXpPrompt)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, {"Set XP", "Current: " .. current, "Players gain this when combat ends."})
	button.Paint = function(me, w, h)
		local hovered = me:IsHovered()

		surface.SetDrawColor(hovered and C.panelLight or C.panelDark)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.gold or C.brass)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("XP", "ixSf2eMonogram", w * 0.5, 16, C.gold or C.brassBright, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Set XP", "ixSf2eTiny", w * 0.5, h - 12, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

local function addAoeEffectButton(parent, x, y, buttonWide, rowH)
	local button = UI.Button(parent, "", "ghost", function()
		if (rpg.OpenGmAoeEffectPrompt) then
			rpg.OpenGmAoeEffectPrompt()
		else
			LocalPlayer():Notify("AOE Effect UI is unavailable.")
		end
	end)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, {
		"AOE Effect",
		"Place a freeform burst or cone.",
		"Deal damage, set HP, or apply/remove conditions — no action cost."
	})
	button.Paint = function(me, w, h)
		local hovered = me:IsHovered()

		surface.SetDrawColor(hovered and C.panelLight or C.panelDark)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.azure or C.brass)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("◈", "ixSf2eMonogram", w * 0.5, 16, C.azure or C.brassBright, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("AOE", "ixSf2eTiny", w * 0.5, h - 22, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Effect", "ixSf2eTiny", w * 0.5, h - 10, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

local function isAutoPossessOnForMe()
	return istable(state) and (tonumber(state.autoPossessGm) or 0) == LocalPlayer():EntIndex()
end

local function requestAutoPossessCents(wantOn)
	net.Start("ixSf2eCombatAutoPossessCents")
		net.WriteBool(wantOn == true)
	net.SendToServer()
end

local function addAutoPossessCentsButton(parent, x, y, buttonWide, rowH)
	local on = isAutoPossessOnForMe()
	local button = UI.Button(parent, "", "ghost", function()
		requestAutoPossessCents(!isAutoPossessOnForMe())
	end)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, {
		"Automatically Possess CENTs",
		on and "ON — you take control of each CENT when its turn starts."
			or "OFF — defaults off. Turning this on disables it for every other GM in this fight."
	})
	button.Paint = function(me, w, h)
		local active = isAutoPossessOnForMe()
		local hovered = me:IsHovered()
		local fill = active and Color(36, 52, 40) or (hovered and C.panelLight or C.panelDark)
		local border = active and (C.verdigris or C.gold) or C.brassDim
		local accent = active and (C.gold or C.brassBright) or C.textDim

		surface.SetDrawColor(fill)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(border)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText(active and "ON" or "OFF", "ixSf2eMonogram", w * 0.5, 14, accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Auto Possess", "ixSf2eTiny", w * 0.5, h - 12, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	return button
end

local function requestEndTurn()
	local row = localCombatant and localCombatant() or nil

	if (istable(row) and row.movePreview == true) then
		LocalPlayer():Notify("Confirm or cancel your movement first (left/right click).")
		return
	end

	net.Start("ixSf2eCombatEndTurn")
	net.SendToServer()
end

local function addEndTurnButton(parent, x, y, buttonWide, rowH, opts)
	opts = opts or {}
	local force = opts.force == true
	local label = opts.label or (force and "End Current Turn" or "End Turn")
	local tooltip = opts.tooltip or (force and "Force the active combatant to end their turn." or "Pass to the next combatant.")

	local button = UI.Button(parent, "", "danger", requestEndTurn)

	button:SetSize(buttonWide, rowH - 8)
	button:SetPos(x, y)
	UI.SetTooltip(button, tooltip)
	button.Think = function(me)
		if (force) then
			me:SetEnabled(combatHasStarted())
		else
			me:SetEnabled(isMyTurn())
		end
	end
	button.Paint = function(me, w, h)
		paintGlyphButton(me, w, h, "■", label, C.crimsonBright, C.crimson)
	end

	return button
end

--- Compact 2×3 dock above the action bar's top-left (no on-screen title).
--- Sibling of the bar so it isn't clipped. (1,1) L/NL, (1,2) Party Combat.
local function buildCombatIntentStrip()
	if (IsValid(combatIntentStrip)) then
		combatIntentStrip:Remove()
	end

	local cell = 22
	local gap = 3
	local cols, rows = 3, 2
	local pad = 4
	local wide = pad * 2 + cols * cell + (cols - 1) * gap
	local tall = pad * 2 + rows * cell + (rows - 1) * gap

	combatIntentStrip = vgui.Create("DPanel")
	combatIntentStrip:SetSize(wide, tall)
	combatIntentStrip:ParentToHUD()
	combatIntentStrip:SetMouseInputEnabled(true)
	combatIntentStrip:SetKeyboardInputEnabled(false)
	combatIntentStrip.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {
			fill = Color(C.panel.r, C.panel.g, C.panel.b, 230),
			corners = 6
		})
	end

	local function addToggle(col, row, glyphOn, glyphOff, isOnFn, onToggle, tipLines)
		local btn = vgui.Create("DButton", combatIntentStrip)

		btn:SetSize(cell, cell)
		btn:SetPos(pad + col * (cell + gap), pad + row * (cell + gap))
		btn:SetText("")
		btn:SetMouseInputEnabled(true)
		btn:SetCursor("hand")
		btn:SetKeyboardInputEnabled(false)

		btn.DoClick = function()
			onToggle()
		end

		btn.Paint = function(me, w, h)
			local on = isOnFn()
			local hovered = me:IsHovered()
			-- Green = on / nonlethal-style; red = off / lethal-style.
			local fill = on
				and (hovered and Color(36, 72, 48, 240) or Color(24, 52, 36, 230))
				or (hovered and Color(96, 28, 30, 240) or Color(68, 20, 22, 230))
			local border = on
				and (hovered and Color(140, 190, 150) or (C.success or Color(110, 150, 112)))
				or (hovered and (C.crimsonBright or Color(230, 52, 58)) or (C.danger or Color(210, 48, 52)))
			local text = on
				and Color(150, 210, 160)
				or (C.crimsonBright or Color(230, 52, 58))

			surface.SetDrawColor(fill)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(border)
			surface.DrawOutlinedRect(0, 0, w, h)

			draw.SimpleText(on and glyphOn or glyphOff, "ixSf2eTiny", w * 0.5, h * 0.5,
				text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		UI.SetTooltip(btn, tipLines)

		return btn
	end

	-- Slot (0,0): lethal (red) / nonlethal (green). "On" here means nonlethal.
	addToggle(0, 0, "NL", "L", function()
		return !isStrikeLethalIntent()
	end, toggleStrikeLethalIntent, {
		"Lethal / Nonlethal",
		"Applies to Strike only. Mismatching your weapon's default takes a -2 circumstance penalty to the attack roll.",
	})

	-- Slot (1,0): Party Combat preference (character data).
	addToggle(1, 0, "PC", "PC", isPartyCombatEnabled, togglePartyCombat, {
		"Party Combat",
		"Toggle whether you are available for party combat.",
	})

	-- Slot (2,0): passthrough. Green = allow others through your space; red (default) = deny.
	addToggle(2, 0, "PT", "PT", isPassthroughIntent, togglePassthroughIntent, {
		"Passthrough",
		"Green: other creatures may move through your space. Red (default): they cannot enter within 4 ft unless they Tumble Through.",
	})

	placeCombatIntentStrip()

	if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
		attachCombatHudToContext()
	else
		armCombatClickPanel(combatIntentStrip)
	end

	-- While Alt cursor is up, the next Think showAltCursor pass reparents via eachCombatPanel.
end

local function aimTargetEntity()
	local ply = LocalPlayer()
	local ent = rpg.GetPossessAimEntity and select(1, rpg.GetPossessAimEntity())
		or ply:GetEyeTrace().Entity

	if (!IsValid(ent) and rpg.FindCombatStrikeTarget) then
		ent = select(1, rpg.FindCombatStrikeTarget(ply, {
			useMouse = vgui.CursorVisible(),
			screenPixels = 140
		}))
	end

	if (!IsValid(ent)) then
		return nil
	end

	if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
		return nil
	end

	local row = state and istable(state.combatants)
		and (state.combatants[ent:EntIndex()] or state.combatants[tostring(ent:EntIndex())])

	if (row and row.observer == true) then
		return nil
	end

	return ent
end

local function targetCombatantRow(ent)
	if (!IsValid(ent) or !state or !istable(state.combatants)) then
		return nil
	end

	return state.combatants[ent:EntIndex()] or state.combatants[tostring(ent:EntIndex())]
end

sendOocAction = function(actionId, targetIndex, extra)
	net.Start("ixSf2eOocAction")
		net.WriteString(actionId or "")
		net.WriteUInt(tonumber(targetIndex) or 0, 16)
		net.WriteString(extra or "")
	net.SendToServer()
end

-- Folder chrome: saturated signal blue so it reads against grey disabled and red brass.
local FOLDER_BLUE = Color(0, 108, 212)
local FOLDER_BLUE_BRIGHT = Color(64, 156, 255)

local function wrapCombatActionPaint(button, action)
	local oldPaint = button.Paint
	local isFolder = action.folder != nil

	button.sf2eFolder = isFolder == true

	button.Paint = function(me, w, h)
		-- Folder hosts: grey chrome when the primary tip is unavailable, even if
		-- the button stays enabled so RMB can open the folder.
		local primaryLive = me.sf2ePrimaryLive == true
		local lookLive = me:IsEnabled() and (!isFolder or primaryLive)

		if (isFolder and me:IsEnabled() and !lookLive) then
			surface.SetDrawColor(C.panelDark)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.textFaint)
			surface.DrawOutlinedRect(0, 0, w, h)
		else
			oldPaint(me, w, h)
		end

		local folderOpenable = isFolder and (me.sf2eFolderLive == true or me:IsEnabled())
		local colText = lookLive and C.text or C.textFaint
		local glyphCol = lookLive and (folderOpenable and FOLDER_BLUE_BRIGHT or C.gold) or C.textFaint
		local pipCol = lookLive and (folderOpenable and FOLDER_BLUE or C.brass) or C.textFaint
		local lines = me.sf2eLabelLines

		if (isFolder and lookLive) then
			surface.SetDrawColor(FOLDER_BLUE)
			surface.DrawOutlinedRect(0, 0, w, h)
			surface.DrawOutlinedRect(1, 1, w - 2, h - 2)
		end

		draw.SimpleText(me.sf2eGlyph or "?", "ixSf2eMonogram", w * 0.5, lines and 10 or 14,
			glyphCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		if (istable(lines) and #lines >= 2) then
			draw.SimpleText(lines[1], "ixSf2eTiny", w * 0.5, h - 22, colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(lines[2], "ixSf2eTiny", w * 0.5, h - 10, colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		else
			draw.SimpleText(me.sf2eLabel or "", "ixSf2eTiny", w * 0.5, h - 14,
				colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		local costCount = math.min(3, tonumber(me.sf2eCostOverride) or tonumber(action.cost) or 0)

		for n = 1, costCount do
			surface.SetDrawColor(pipCol)
			surface.DrawRect(w - 10 - (costCount - n) * 6, 4, 4, 4)
		end

		-- Folder pip stays blue even when the host tip is greyed out.
		if (isFolder) then
			surface.SetDrawColor(FOLDER_BLUE)
			surface.DrawRect(5, 4, 7, 2)
			surface.DrawRect(6, 6, 5, 2)
			surface.DrawRect(7, 8, 3, 2)
		end
	end
end

--- Hover targeting for Interact / Battle Medicine: left click confirms on the
--- hovered target, right click cancels, middle click targets yourself.
local hoverAction = nil
local hoverDispatch = nil
local hoverTarget = nil
local hoverArmedAt = 0
local hoverWasCombat = false

local function endHoverAction()
	hoverAction = nil
	hoverDispatch = nil
	hoverTarget = nil
	rpg._sf2eCardHoverEnt = nil
	rpg._sf2eHoverAiming = false
end

local function confirmHoverAction(targetIndex)
	if (!hoverAction or !isfunction(hoverDispatch)) then
		return
	end

	local dispatch = hoverDispatch

	endHoverAction()
	dispatch(targetIndex)
end

local function beginHoverAction(action, dispatch)
	endHoverAction()

	hoverAction = action
	hoverDispatch = dispatch
	hoverWasCombat = inCombat()
	hoverArmedAt = CurTime() + 0.18
	rpg._sf2eHoverAiming = true
end

--- True when the cursor is over one of our combat panels — clicks there belong
--- to the button, not the hover confirm.
local function hoverClickOnCombatUi()
	local panel = vgui.GetHoveredPanel()

	while (IsValid(panel)) do
		if (panel == actionBar or panel == combatIntentStrip or panel == spellPicker or panel == actionFolder) then
			return true
		end

		for _, chip in ipairs(railChips) do
			if (panel == chip) then
				return true
			end
		end

		panel = panel:GetParent()
	end

	return false
end

--- Hold-C out of combat: the full action grid stays visible, but only the
--- OOC-allowed actions (Cast / Battle Medicine / Interact) are live. They route
--- through ixSf2eOocAction; everything else is greyed out until a real encounter.
local function buildOocActionBar()
	local buttonWide = 72
	local rowH = 58
	local rows = 2
	local perRow = math.ceil(#ACTIONS / rows)
	local width = perRow * (buttonWide + 4) + 8
	local height = rowH * rows + 10

	actionBar = vgui.Create("DPanel")
	actionBar:SetSize(width, height)
	actionBar:ParentToHUD()
	placeActionBar()
	actionBarMode = "ooc"

	if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
		attachCombatHudToContext()
	end

	actionBar.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
	end

	for i, action in ipairs(ACTIONS) do
		local button = UI.Button(actionBar, "", "ghost", function()
			local oocOk = rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED[action.id] == true
			local folderShield = action.folder == "parry"
				and rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED.raise_shield == true
			local folderHasOoc = false

			if (action.folder) then
				local ids = rpg.ResolveActionFolderIds and rpg.ResolveActionFolderIds(action.folder) or {}

				for _, id in ipairs(ids) do
					if (rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED[id]) then
						folderHasOoc = true
						break
					end
				end
			end

			if (!oocOk and !(folderShield and actionIsAvailable("raise_shield")) and !folderHasOoc
				and action.folderMode != "folder") then
				return
			end

			if (action.folder and (action.folderMode == "folder" or !oocOk
				or (action.id == "parry" and !actionIsAvailable("parry")))) then
				openActionFolder(action.folder)
				return
			end

			local target = LocalPlayer():GetEyeTrace().Entity
			local targetIndex = IsValid(target) and target:EntIndex() or LocalPlayer():EntIndex()

			if (action.id == "cast_spell") then
				if (rpg.OpenOocSpellPicker) then
					rpg.OpenOocSpellPicker(targetIndex)
				else
					LocalPlayer():ChatPrint("OOC casting is unavailable.")
				end

				return
			end

			if (action.id == "battle_medicine" or action.id == "interact"
				or action.id == "strike" or action.id == "stabilize" or action.id == "aid") then
				beginHoverAction(action, function(idx)
					sendOocAction(action.id, idx, "")
				end)
				return
			end

			sendOocAction(effectiveActionId(action.id), targetIndex, "")
		end)

		if (action.folder) then
			button.DoRightClick = function()
				openActionFolder(action.folder)
			end
		end

		local col = (i - 1) % perRow
		local actionRow = math.floor((i - 1) / perRow)

		button:SetSize(buttonWide, rowH - 8)
		button:SetPos(6 + col * (buttonWide + 4), 6 + actionRow * rowH)
		button.sf2eGlyph = action.glyph
		button.sf2eLabel = action.label
		button.sf2eLabelLines = nil
		button.sf2eCostOverride = nil
		button.sf2eHelp = action.help
		UI.SetTooltip(button, {
			string.format("%s (%d action%s)", action.label, action.cost, action.cost == 1 and "" or "s"),
			action.help,
		})
		button.Think = function(me)
			local primaryOk = rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED[action.id] == true
			local folderOk = false

			if (action.folder) then
				local ids = rpg.ResolveActionFolderIds and rpg.ResolveActionFolderIds(action.folder) or {}

				for _, id in ipairs(ids) do
					if (rpg.HOTBAR_OOC_ALLOWED and rpg.HOTBAR_OOC_ALLOWED[id] and actionIsAvailable(id)) then
						folderOk = true
						break
					end
				end
			end

			if (action.id == "parry") then
				primaryOk = actionIsAvailable("parry")
			end

			if (action.folderMode == "folder") then
				primaryOk = false
			end

			local allowed = primaryOk or folderOk

			if (allowed and action.id == "drop_prone") then
				local prone = localIsProne()
				me.sf2eLabel = prone and "Stand Up" or "Drop Prone"
				me.sf2eGlyph = prone and "▲" or "▼"
				me.sf2eLabelLines = nil
			end

			me.sf2ePrimaryLive = primaryOk == true
			me.sf2eFolderLive = action.folder != nil and (primaryOk or folderOk)
			me:SetEnabled(allowed)
		end

		wrapCombatActionPaint(button, action)
	end
end

local function buildActionBar()
	-- Keep an open action folder across Hold-C / mode rebuilds.
	destroyActionBar(false)

	-- Hold-C out of combat: full grid, only OOC-allowed actions live.
	if (!inCombat()) then
		buildOocActionBar()
		return
	end

	local mode = resolveActionBarMode()
	local buttonWide = 72
	local rowH = 58
	local started = combatHasStarted()
	local start = (!started and canConfirmStartCombat()) and ":start" or ""
	local auto = ":" .. tostring(istable(state) and (tonumber(state.autoPossessGm) or 0) or 0)
	-- Must match actionBarModeKey exactly or the bar rebuilds every frame and clicks never land.
	-- (Do not call actionBarModeKey here — it is a later local and would resolve as a nil global.)
	actionBarMode = mode .. (started and ":live" or ":prep") .. start .. auto

	if (!started) then
		local startW = buttonWide + 48
		local endW = buttonWide
		local leaveW = buttonWide
		local autoW = buttonWide + 48
		local showStart = canConfirmStartCombat()
		local showAuto = mode == "gm"
		local width = (showStart and (startW + 4) or 0) + endW + 4 + leaveW
			+ (showAuto and (autoW + 4) or 0) + 16
		local height = rowH + 10
		local x = 6

		actionBar = vgui.Create("DPanel")
		actionBar:SetSize(width, height)
		actionBar:ParentToHUD()
		placeActionBar()
		actionBar.Paint = function(_, w, h)
			UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
		end

		if (showStart) then
			addStartCombatButton(actionBar, x, 6, startW, rowH)
			x = x + startW + 4
		end

		addEndCombatButton(actionBar, x, 6, endW, rowH)
		x = x + endW + 4
		addLeaveCombatButton(actionBar, x, 6, leaveW, rowH)
		x = x + leaveW + 4

		-- GM prep bar: auto-possess toggle (same exclusive control as live GM bar).
		if (showAuto) then
			addAutoPossessCentsButton(actionBar, x, 6, autoW, rowH)
		end

		if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
			attachCombatHudToContext()
		end

		return
	end

	if (mode == "gm") then
		local endTurnW = buttonWide + 56
		local endW = buttonWide
		local leaveW = buttonWide
		local xpW = buttonWide + 28
		local aoeW = buttonWide + 8
		local autoW = buttonWide + 48
		local width = endTurnW + endW + leaveW + xpW + aoeW + autoW + 36
		local height = rowH + 10

		actionBar = vgui.Create("DPanel")
		actionBar:SetSize(width, height)
		actionBar:ParentToHUD()
		placeActionBar()
		actionBar.Paint = function(_, w, h)
			UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
		end

		local x = 6

		addEndTurnButton(actionBar, x, 6, endTurnW, rowH, {
			force = true,
			label = "End Current Turn",
			tooltip = "Force the active combatant to end their turn."
		})
		x = x + endTurnW + 4
		addEndCombatButton(actionBar, x, 6, endW, rowH)
		x = x + endW + 4
		addLeaveCombatButton(actionBar, x, 6, leaveW, rowH)
		x = x + leaveW + 4
		addSetXpButton(actionBar, x, 6, xpW, rowH)
		x = x + xpW + 4
		addAoeEffectButton(actionBar, x, 6, aoeW, rowH)
		x = x + aoeW + 4
		addAutoPossessCentsButton(actionBar, x, 6, autoW, rowH)

		if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
			attachCombatHudToContext()
		end

		return
	end

	if (mode == "unconscious") then
		local pad = 8
		local wide = 420
		local height = 92

		actionBar = vgui.Create("DPanel")
		actionBar:SetSize(wide, height)
		actionBar:ParentToHUD()
		placeActionBar()

		if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
			attachCombatHudToContext()
		end

		actionBar.Paint = function(_, w, h)
			UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
		end

		-- Non-interactive status plate (looks like a button, does nothing).
		local button = actionBar:Add("DButton")
		button:SetSize(wide - pad * 2, height - pad * 2)
		button:SetPos(pad, pad)
		button:SetText("")
		button:SetEnabled(false)
		button:SetCursor("arrow")
		button.DoClick = function() end
		button.Paint = function(me, w, h)
			surface.SetDrawColor(Color(36, 28, 22))
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(C.crimson or Color(160, 40, 40))
			surface.DrawOutlinedRect(0, 0, w, h)

			local remain = localUnconsciousRemain(localCombatant())
			local timerText = formatUnconsciousTimer(remain)
			local faint = Color(200, 180, 160)

			draw.SimpleText(string.upper(timerText), "ixSf2eSmallBold", w * 0.5, 14,
				Color(216, 150, 146), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("Your turn will be skipped in combat.", "ixSf2eTiny", w * 0.5, 36,
				faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("You will awaken in 5 minutes, when someone uses the Stabilize", "ixSf2eTiny", w * 0.5, 54,
				faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("action on you, or someone restores health to you.", "ixSf2eTiny", w * 0.5, 68,
				faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		return
	end

	if (mode == "dying" or mode == "delay") then
		local pad = 8
		local btnH = mode == "dying" and 56 or (rowH - 8)
		local wide = mode == "dying" and 248 or 200
		local height = btnH + pad * 2
		local label = mode == "dying" and "Death Save" or "Act Now"
		local actionId = mode == "dying" and "death_save" or "return_from_delay"

		actionBar = vgui.Create("DPanel")
		actionBar:SetSize(wide, height)
		actionBar:ParentToHUD()
		placeActionBar()

		if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
			attachCombatHudToContext()
		end

		actionBar.Paint = function(_, w, h)
			UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
		end

		local button = UI.Button(actionBar, label, mode == "dying" and "danger" or "primary", function()
			if (mode == "dying" and !isMyTurn()) then
				return
			end

			sendAction(actionId, 0, "")
		end)

		button:SetSize(wide - pad * 2, btnH)
		button:SetPos(pad, pad)

		if (mode == "dying") then
			button.Paint = function(me, w, h)
				local hovered = me:IsHovered() and me:IsEnabled()
				local fill = hovered and Color(78, 26, 26) or Color(50, 20, 20)
				local border = hovered and (C.crimsonBright or Color(200, 60, 60)) or (C.crimson or Color(160, 40, 40))
				local textColor = hovered and C.text or Color(216, 150, 146)

				if (!me:IsEnabled()) then
					fill = C.panelDark or Color(20, 20, 22)
					border = C.textFaint or Color(90, 90, 90)
					textColor = C.textFaint or Color(90, 90, 90)
				end

				surface.SetDrawColor(fill)
				surface.DrawRect(0, 0, w, h)
				surface.SetDrawColor(border)
				surface.DrawOutlinedRect(0, 0, w, h)

				local dying = localDyingValue(localCombatant())
				local title = dying > 0 and ("Death Save (" .. dying .. ")") or "Death Save"
				local dc = 10 + math.max(dying, 1)

				draw.SimpleText(string.upper(title), "ixSf2eSmallBold", w * 0.5, h * 0.36,
					textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				draw.SimpleText("DC " .. dc, "ixSf2eTiny", w * 0.5, h * 0.72,
					me:IsEnabled() and Color(200, 180, 160) or textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end

		button.Think = function(me)
			me:SetEnabled(mode != "dying" or isMyTurn())
		end

		return
	end

	local staffRow = playerCombatRow()
	local showAutoPossess = possessedCentIndex() > 0
		and istable(staffRow) and staffRow.observer == true and staffRow.left != true
	-- End Combat, Leave Combat, End Turn, optional auto-possess.
	local extraButtons = 3 + (showAutoPossess and 1 or 0)
	local rows = 2
	local perRow = math.ceil((#ACTIONS + extraButtons) / rows)
	local width = perRow * (buttonWide + 4) + 8
	local height = rowH * rows + 10

	actionBar = vgui.Create("DPanel")
	actionBar:SetSize(width, height)
	actionBar:ParentToHUD()
	placeActionBar()

	if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
		attachCombatHudToContext()
	end

	actionBar.Paint = function(_, w, h)
		UI.PaintPlate(w, h, {fill = C.panel, corners = 10})
	end

	local function dispatchAction(action, targetIndex, extra, aimPos)
		sendAction(effectiveActionId(action.id), targetIndex, extra, aimPos)
	end

	local function finishTargetedAction(action, targetIndex, aimPos)
		local target = Entity(tonumber(targetIndex) or 0)
		local row = IsValid(target) and targetCombatantRow(target) or nil
		local needsCover = action.id == "strike" or action.id == "area_fire"
			or action.id == "automatic_fire" or action.id == "spray"
			or action.id == "point_blank_shot" or action.id == "double_tap"
			or action.id == "power_strike"

		local function packExtra(base)
			if (action.id == "strike" or action.id == "power_strike" or action.id == "double_tap") then
				return appendStrikeIntentExtra(base)
			end

			return base
		end

		if (needsCover and row and row.tookCoverThisCombat and rpg.PromptStrikeCover) then
			rpg.PromptStrikeCover(row, function(grade)
				dispatchAction(action, targetIndex, packExtra("cover:" .. grade), aimPos)
			end)
			return
		end

		dispatchAction(action, targetIndex, packExtra(nil), aimPos)
	end

	local function beginCreatureAim(action)
		if (rpg.BeginStrikeAim) then
			rpg.BeginStrikeAim({
				onConfirm = function(aimTargetIndex)
					finishTargetedAction(action, aimTargetIndex)
				end
			})
			return
		end

		local target = aimTargetEntity()

		if (!IsValid(target)) then
			return
		end

		finishTargetedAction(action, target:EntIndex())
	end

	activateCombatAction = function(action)
		if (!istable(action) or !action.id) then
			return
		end

		if (!actionIsAvailable(action.id) and action.id != "stride" and action.id != "drop_prone") then
			-- Stride/Crawl and Drop/Stand keep dynamic availability inside their handlers.
			if (action.id != "strike") then
				LocalPlayer():ChatPrint((action.label or action.id) .. " is unavailable.")
				return
			end
		end

		local targetIndex = 0

		if (action.id == "cast_spell") then
			if (rpg.BeginStrikeAim) then
				rpg.BeginStrikeAim({
					onConfirm = function(aimTargetIndex)
						openSpellPicker(aimTargetIndex or LocalPlayer():EntIndex())
					end
				})
			else
				local target = aimTargetEntity()
				openSpellPicker(IsValid(target) and target:EntIndex() or LocalPlayer():EntIndex())
			end

			return
		end

		if (action.id == "take_cover") then
			if (rpg.PromptTakeCover) then
				rpg.PromptTakeCover(function(grade)
					dispatchAction(action, 0, grade)
				end)
			else
				dispatchAction(action, 0, "standard")
			end

			return
		end

		-- Strike / Double Tap / Power Strike / athletics attacks: confirm a creature first.
		if (action.id == "strike" or action.id == "double_tap" or action.id == "power_strike"
			or action.id == "point_blank_shot" or action.id == "grapple" or action.id == "shove"
			or action.id == "trip" or action.id == "disarm" or action.id == "demoralize"
			or action.id == "feint" or action.id == "advisor" or action.id == "direct") then
			beginCreatureAim(action)
			return
		end

		if (action.id == "tumble_through") then
			if (rpg.PromptTumbleMode) then
				rpg.PromptTumbleMode(function(modeId)
					dispatchAction(action, 0, "mode:" .. tostring(modeId or "land"))
				end)
			else
				dispatchAction(action, 0, "mode:land")
			end

			return
		end

		-- Reposition: pick creature now; destination is offered only after a successful check.
		if (action.id == "reposition") then
			beginCreatureAim(action)
			return
		end

		-- Auto-Fire / Spray / Area Fire: cone/burst preview first. Left click fires, right click cancels.
		if (action.id == "automatic_fire" or action.id == "spray" or action.id == "area_fire") then
			local beginAim = rpg.BeginConeAim or rpg.BeginAutoFireAim
			local weaponItem = equippedWeaponItem()
			local fireAction = action
			local aimMode = "auto"

			if (action.id == "area_fire") then
				aimMode = "area"
			elseif (action.id == "spray"
				or (action.id == "automatic_fire" and rpg.IsAssaultWeapon and rpg.IsAssaultWeapon(weaponItem))) then
				aimMode = "assault"
				fireAction = {id = "spray", label = "Spray", cost = 1}
			end

			if (beginAim) then
				beginAim({
					mode = aimMode,
					onConfirm = function(aimTargetIndex, aimPos)
						finishTargetedAction(fireAction, aimTargetIndex, aimPos)
					end
				})
			else
				LocalPlayer():ChatPrint("Cone aim is unavailable.")
			end

			return
		end

		if (action.id == "broken_chord") then
			local character = LocalPlayer():GetCharacter()
			local subclass = character and rpg.GetCharacterSubclass and rpg.GetCharacterSubclass(character) or ""
			local rangeFeet = string.lower(tostring(subclass)) == "empyrean" and 30 or 15

			if (rpg.BeginFreeformAreaAim) then
				rpg.BeginFreeformAreaAim({
					shape = "cone",
					rangeFeet = rangeFeet,
					coneDeg = 90,
					onConfirm = function(aimTargetIndex, aimPos)
						sendAction("broken_chord", aimTargetIndex or 0, "", aimPos)
					end
				})
			else
				LocalPlayer():ChatPrint("Cone aim is unavailable.")
			end

			return
		end

		if (action.id == "battle_medicine" or action.id == "interact" or action.id == "aid"
			or action.id == "stabilize") then
			beginHoverAction(action, function(idx)
				sendAction(action.id, idx, "")
			end)
			return
		end

		if (action.targeted) then
			beginCreatureAim(action)
			return
		end

		dispatchAction(action, targetIndex)
	end

	for i, action in ipairs(ACTIONS) do
		local button = UI.Button(actionBar, "", "ghost", function()
			if (action.folderMode == "folder") then
				openActionFolder(action.folder)
				return
			end

			-- Combo with unavailable primary but usable folder child (Parry → Shield).
			if (action.folder and action.folderMode == "combo"
				and !actionIsAvailable(action.id) and comboFolderHasAvailable(action.folder)) then
				openActionFolder(action.folder)
				return
			end

			activateCombatAction(action)
		end)

		if (action.folder) then
			button.DoRightClick = function()
				openActionFolder(action.folder)
			end
		end

		local col = (i - 1) % perRow
		local row = math.floor((i - 1) / perRow)

		button:SetSize(buttonWide, rowH - 8)
		button:SetPos(6 + col * (buttonWide + 4), 6 + row * rowH)
		button.sf2eGlyph = action.glyph
		button.sf2eLabel = action.label
		button.sf2eLabelLines = nil
		button.sf2eCostOverride = nil
		button.sf2eHelp = action.help
		UI.SetTooltip(button, {
			string.format("%s (%d action%s)", action.label, action.cost, action.cost == 1 and "" or "s"),
			action.help,
		})
		button.Think = function(me)
			local weaponItem = equippedWeaponItem()
			local primaryOk = actionIsAvailable(action.id)
			local folderOk = action.folder and comboFolderHasAvailable(action.folder) or false
			local allowed = primaryOk or folderOk

			-- Dynamic labels: Throw / Improvised / Unarmed Strike.
			if (action.id == "strike") then
				local character = LocalPlayer():GetCharacter()

				if (rpg.GetStrikeActionLabel) then
					local label, lines = rpg.GetStrikeActionLabel(weaponItem, character)
					me.sf2eLabel = label or "Strike"
					me.sf2eLabelLines = lines
				else
					local improvised = rpg.WeaponStrikeIsImprovised and rpg.WeaponStrikeIsImprovised(weaponItem)
					local unarmed = !istable(weaponItem)
					me.sf2eLabel = unarmed and "Unarmed Strike" or (improvised and "Improvised Strike" or "Strike")
					me.sf2eLabelLines = (unarmed and {"Unarmed", "Strike"})
						or (improvised and {"Improvised", "Strike"})
						or nil
				end

				local tipKey = tostring(me.sf2eLabel) .. ":" .. tostring(me.sf2eLabelLines and me.sf2eLabelLines[1] or "")

				if (me.sf2eTipKey != tipKey and rpg.GetUnarmedWeaponItem and (!istable(weaponItem) or rpg.IsUnarmedWeaponItem(weaponItem))) then
					me.sf2eTipKey = tipKey
					local fist = rpg.GetUnarmedWeaponItem(character)
					local traits = table.concat(fist and fist.sfTraits or {}, ", ")
					UI.SetTooltip(me, {
						string.format("%s (%d action%s)", me.sf2eLabel or "Strike", action.cost, action.cost == 1 and "" or "s"),
						string.format("%s %s - %s. %s",
							fist and fist.sfDamage or "1d4",
							fist and fist.sfDamageType or "bludgeoning",
							traits,
							action.help or ""),
					})
				end
			end

			-- Prone: Drop Prone becomes Stand Up, Stride becomes Crawl.
			local prone = localIsProne()

			if (action.id == "drop_prone") then
				me.sf2eLabel = prone and "Stand Up" or "Drop Prone"
				me.sf2eGlyph = prone and "▲" or "▼"
				me.sf2eLabelLines = nil
				me.sf2eCostOverride = nil
			elseif (action.id == "stride") then
				me.sf2eLabel = prone and "Crawl" or "Stride"
				me.sf2eGlyph = prone and "≈" or "→"
				me.sf2eLabelLines = nil
				me.sf2eCostOverride = nil
			end

			-- Folder-only hosts (Feat) have no primary tip; stay live when any child is.
			if (action.folderMode == "folder") then
				primaryOk = false
				allowed = folderOk
			end

			-- Combo stays clickable when a folder child is available; paint greys the host
			-- unless the primary tip itself is live (blue folder pip still draws either way).
			me.sf2ePrimaryLive = primaryOk == true
			me.sf2eFolderLive = action.folder != nil and (primaryOk or folderOk)
			me:SetEnabled(isMyTurn() and allowed)
		end

		wrapCombatActionPaint(button, action)
	end

	local extraStart = #ACTIONS
	local endCombatCol = extraStart % perRow
	local endCombatRow = math.floor(extraStart / perRow)

	addEndCombatButton(
		actionBar,
		6 + endCombatCol * (buttonWide + 4),
		6 + endCombatRow * rowH,
		buttonWide,
		rowH
	)

	local leaveCombatCol = (extraStart + 1) % perRow
	local leaveCombatRow = math.floor((extraStart + 1) / perRow)

	addLeaveCombatButton(
		actionBar,
		6 + leaveCombatCol * (buttonWide + 4),
		6 + leaveCombatRow * rowH,
		buttonWide,
		rowH
	)

	local endTurnCol = (extraStart + 2) % perRow
	local endTurnRow = math.floor((extraStart + 2) / perRow)

	addEndTurnButton(
		actionBar,
		6 + endTurnCol * (buttonWide + 4),
		6 + endTurnRow * rowH,
		buttonWide,
		rowH
	)

	-- While possessing as a combat GM, keep the exclusive auto-possess toggle reachable.
	if (showAutoPossess) then
		local autoCol = (extraStart + 3) % perRow
		local autoRow = math.floor((extraStart + 3) / perRow)

		addAutoPossessCentsButton(
			actionBar,
			6 + autoCol * (buttonWide + 4),
			6 + autoRow * rowH,
			buttonWide,
			rowH
		)
	end

	buildCombatIntentStrip()
end

local function monogramBase(name)
	name = tostring(name or "?")
	local first = string.upper(string.match(name, "%a") or string.sub(name, 1, 1))

	if (first == "") then
		first = "?"
	end

	local second = string.match(name, "%s+(%a)")

	if (second) then
		return first .. string.upper(second)
	end

	return first
end

--- Shared initials become S1, S2, S3 in turn order, then GM row order.
local function assignMonograms()
	local entries = {}

	local seenMono = {}

	local function addMono(combatant, fallback)
		if (!combatant) then
			return
		end

		local key = tostring(combatant.entIndex or fallback or "")

		if (key == "" or seenMono[key]) then
			return
		end

		seenMono[key] = true
		entries[#entries + 1] = {
			key = key,
			name = combatantDisplayName(combatant)
		}
	end

	for _, entIndex in ipairs(state and state.order or {}) do
		entIndex = tonumber(entIndex) or entIndex
		local combatant = state.combatants and (state.combatants[entIndex] or state.combatants[tostring(entIndex)])

		addMono(combatant, entIndex)
	end

	local pending = {}

	for _, row in pairs(state and state.combatants or {}) do
		if (istable(row) and row.left != true and row.observer != true and row.initiativePending == true) then
			pending[#pending + 1] = row
		end
	end

	table.sort(pending, function(a, b)
		return (tonumber(a.entIndex) or 0) < (tonumber(b.entIndex) or 0)
	end)

	for _, row in ipairs(pending) do
		addMono(row, row.entIndex)
	end

	for _, combatant in ipairs(listGmCombatants()) do
		entries[#entries + 1] = {
			key = tostring(combatant.entIndex or combatantDisplayName(combatant)),
			name = combatantDisplayName(combatant)
		}
	end

	local groups = {}

	for _, entry in ipairs(entries) do
		local base = monogramBase(entry.name)
		groups[base] = groups[base] or {}
		groups[base][#groups[base] + 1] = entry.key
	end

	local out = {}

	for base, keys in pairs(groups) do
		if (#keys == 1) then
			out[keys[1]] = base
		else
			for n, key in ipairs(keys) do
				out[key] = base .. n
			end
		end
	end

	return out
end

local function cardsPerRow(cardW, gap)
	local stride = cardW + gap

	return math.max(1, math.floor((ScrW() - 32 + gap) / stride))
end

local function placeCardRows(count, originY, cardW, cardH, gap, rowGap)
	local perRow = cardsPerRow(cardW, gap)
	local stride = cardW + gap
	local columns = math.min(math.max(count, 1), perRow)
	local originX = (ScrW() - (columns * stride - gap)) * 0.5
	local slots = {}

	if (count <= 0) then
		return {}, originY
	end

	for i = 1, count do
		local column = (i - 1) % perRow
		local row = math.floor((i - 1) / perRow)

		slots[i] = {
			x = originX + column * stride,
			y = originY + row * (cardH + rowGap)
		}
	end

	local rows = math.max(1, math.ceil(count / perRow))

	return slots, originY + rows * (cardH + rowGap)
end

--- Pending rollers sit in front of the sorted turn order so their cards stay on screen.
local function fighterEntries()
	local entries, seen = {}, {}

	if (!state or !istable(state.combatants)) then
		return entries
	end

	for _, row in pairs(state.combatants) do
		if (istable(row) and row.left != true and row.observer != true and row.initiativePending == true) then
			local entIndex = tonumber(row.entIndex) or row.entIndex

			if (entIndex and !seen[entIndex]) then
				seen[entIndex] = true
				entries[#entries + 1] = {entIndex = entIndex, pending = true}
			end
		end
	end

	for i, entIndex in ipairs(state.order or {}) do
		entIndex = tonumber(entIndex) or entIndex

		if (entIndex and !seen[entIndex]) then
			seen[entIndex] = true
			entries[#entries + 1] = {entIndex = entIndex, orderIndex = i, pending = false}
		end
	end

	table.sort(entries, function(a, b)
		if (a.pending != b.pending) then
			return a.pending == true
		end

		if (a.pending) then
			return (tonumber(a.entIndex) or 0) < (tonumber(b.entIndex) or 0)
		end

		return (a.orderIndex or 0) < (b.orderIndex or 0)
	end)

	return entries
end

local function railLayout()
	local fighters = fighterEntries()
	local cardW, cardH, gap = 176, 62, 6
	local rowGap = 16
	local bannerH = 20
	local y = 14 + bannerH + 10
	local slots, afterFighters = placeCardRows(#fighters, y, cardW, cardH, gap, rowGap)

	for i, entry in ipairs(fighters) do
		local slot = slots[i]

		if (slot) then
			entry.x = slot.x
			entry.y = slot.y
		end
	end

	local gms = listGmCombatants()
	local gmY = afterFighters + 8
	local gmSlots = {}

	if (#gms > 0) then
		gmSlots, _ = placeCardRows(#gms, gmY, cardW, cardH, gap, rowGap)
	end

	return {
		cardW = cardW,
		cardH = cardH,
		gap = gap,
		bannerH = bannerH,
		y = y,
		slots = slots,
		fighters = fighters,
		gmY = gmY,
		gmSlots = gmSlots,
		gms = gms,
		monograms = assignMonograms()
	}
end

local initFrame

local function openInitiativePrompt(combatant)
	if (!istable(combatant)) then
		return
	end

	if (IsValid(initFrame)) then
		initFrame:Remove()
	end

	local entIndex = tonumber(combatant.entIndex) or combatant.entIndex
	local isAdmin = LocalPlayer():IsAdmin()
	local pending = combatant.initiativePending == true
	local height = 210

	if (pending) then
		height = height + 40
	end

	if (isAdmin and combatHasStarted()) then
		height = height + 40
	end

	initFrame = vgui.Create("DFrame")
	UI.SkinFrame(initFrame, "Initiative", combatantDisplayName(combatant))
	initFrame:SetSize(360, height)
	initFrame:Center()
	initFrame:MakePopup()
	initFrame:DockPadding(16, 74, 16, 14)

	local entry = initFrame:Add("DTextEntry")
	entry:Dock(TOP)
	entry:SetTall(28)
	entry:SetNumeric(true)
	entry:SetValue(tostring(combatant.initiative or 0))

	local function send(mode, value)
		net.Start("ixSf2eCombatInitiative")
			net.WriteUInt(tonumber(entIndex) or 0, 16)
			net.WriteString(mode)
			net.WriteInt(math.floor(tonumber(value) or 0), 16)
		net.SendToServer()

		if (IsValid(initFrame)) then
			initFrame:Remove()
		end
	end

	if (pending) then
		local rollBtn = UI.Button(initFrame, "Roll initiative", "primary", function()
			send("roll", 0)
		end)
		rollBtn:Dock(TOP)
		rollBtn:DockMargin(0, 10, 0, 0)
	end

	local setBtn = UI.Button(initFrame, "Set initiative", pending and "ghost" or "primary", function()
		send("set", entry:GetValue())
	end)
	setBtn:Dock(TOP)
	setBtn:DockMargin(0, pending and 8 or 10, 0, 0)

	local reroll = UI.Button(initFrame, "Force reroll", "danger", function()
		send("reroll", 0)
	end)
	reroll:Dock(TOP)
	reroll:DockMargin(0, 8, 0, 0)

	-- Admins get this even outside GM/observer mode.
	if (isAdmin and combatHasStarted()) then
		local forceEnd = UI.Button(initFrame, "Force End Turn", "danger", function()
			if (IsValid(initFrame)) then
				initFrame:Remove()
			end

			requestEndTurn()
		end)
		forceEnd:Dock(TOP)
		forceEnd:DockMargin(0, 8, 0, 0)
	end
end

local function rebuildRailChips()
	destroyRailChips()

	if (!shouldShowCombatUI(state)) then
		return
	end

	local isAdmin = LocalPlayer():IsAdmin()
	local layout = railLayout()

	local function addChip(x, y, w, h, label, tooltip, onClick, hoveredColor, idleColor, textColor)
		local btn = vgui.Create("DButton")
		btn:SetSize(w, h)
		btn:SetPos(x, y)
		btn:SetText("")
		btn:SetTooltip(tooltip)
		btn:ParentToHUD()
		btn:SetMouseInputEnabled(true)
		btn:SetKeyboardInputEnabled(false)
		btn.DoClick = onClick
		btn.Paint = function(me, bw, bh)
			surface.SetDrawColor(me:IsHovered() and hoveredColor or idleColor)
			surface.DrawRect(0, 0, bw, bh)
			draw.SimpleText(label, "ixSf2eTiny", bw * 0.5, bh * 0.5, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		railChips[#railChips + 1] = btn

		return btn
	end

	local function sendInitiative(entIndex, mode, value)
		net.Start("ixSf2eCombatInitiative")
			net.WriteUInt(tonumber(entIndex) or 0, 16)
			net.WriteString(mode or "roll")
			net.WriteInt(math.floor(tonumber(value) or 0), 16)
		net.SendToServer()
	end

	local function bindCardHover(btn, entIndex)
		if (!IsValid(btn)) then
			return
		end

		btn.OnCursorEntered = function()
			rpg._sf2eCardHoverEnt = tonumber(entIndex) or entIndex
		end

		btn.OnCursorExited = function()
			if (rpg._sf2eCardHoverEnt == (tonumber(entIndex) or entIndex)) then
				rpg._sf2eCardHoverEnt = nil
			end
		end
	end

	-- Full-card hitboxes first (hover halo for everyone; click for roll/edit when allowed).
	for _, entry in ipairs(layout.fighters or {}) do
		local entIndex = entry.entIndex
		local combatant = state.combatants[entIndex] or state.combatants[tostring(entIndex)]
		local possessIdx = possessedCentIndex()
		local isLocal = entIndex == LocalPlayer():EntIndex()
			or (possessIdx > 0 and entIndex == possessIdx)
		local canRoll = isLocal and combatant and combatant.initiativePending == true
		local canEdit = isAdmin

		if (combatant and entry.x) then
			-- Match drawCombatantCard footprint so the whole card is the hit target.
			local isCurrent = combatHasStarted()
				and entry.orderIndex != nil
				and entry.orderIndex == state.turnIndex
			local cy = isCurrent and (entry.y - 6) or entry.y
			local ch = isCurrent and (layout.cardH + 10) or layout.cardH
			local tooltip = (canRoll or canEdit)
				and (canEdit
					and (canRoll and "Click for initiative options (includes Roll)." or "Click for initiative options.")
					or "Click to roll initiative.")
				or "Hover to find this combatant in the world."

			local btn = addChip(
				entry.x, cy, layout.cardW, ch,
				"",
				tooltip,
				function()
					if (canRoll and !canEdit) then
						sendInitiative(entIndex, "roll", 0)
						return
					end

					if (canRoll or canEdit) then
						openInitiativePrompt(combatant)
					end
				end,
				Color(0, 0, 0, 0), Color(0, 0, 0, 0), C.gold
			)

			if (IsValid(btn)) then
				bindCardHover(btn, entIndex)

				btn.Paint = function(me, bw, bh)
					if (!me:IsHovered()) then
						return
					end

					surface.SetDrawColor(C.brass.r, C.brass.g, C.brass.b, 40)
					surface.DrawRect(0, 0, bw, bh)
					surface.SetDrawColor(C.brass)
					surface.DrawOutlinedRect(0, 0, bw, bh)
				end

				if (canEdit) then
					btn.DoRightClick = function()
						openInitiativePrompt(combatant)
					end
				end
			end
		end
	end

	for i, combatant in ipairs(layout.gms or {}) do
		local slot = layout.gmSlots and layout.gmSlots[i]
		local entIndex = combatant and (tonumber(combatant.entIndex) or combatant.entIndex)

		if (combatant and slot and entIndex) then
			local btn = addChip(
				slot.x, slot.y, layout.cardW, layout.cardH,
				"",
				"Hover to find this GM in the world.",
				function() end,
				Color(0, 0, 0, 0), Color(0, 0, 0, 0), C.azure
			)

			bindCardHover(btn, entIndex)
		end
	end

	for _, entry in ipairs(layout.fighters or {}) do
		local entIndex = entry.entIndex
		local combatant = state.combatants[entIndex] or state.combatants[tostring(entIndex)]

		if (isAdmin and combatant and entry.x and combatant.isCent != true) then
			-- Must match drawCombatantCard: no current highlight until Start Combat.
			local isCurrent = combatHasStarted()
				and entry.orderIndex != nil
				and entry.orderIndex == state.turnIndex
			local cy = isCurrent and (entry.y - 6) or entry.y
			local ch = isCurrent and (layout.cardH + 10) or layout.cardH
			-- Same bottom row as AC (left) and "You" (right).
			local chipW, chipH = 28, 12
			local chipX = entry.x + (layout.cardW - chipW) * 0.5
			local chipY = cy + ch - chipH - 4

			local gmChip = addChip(
				chipX, chipY, chipW, chipH,
				"GM",
				"Move this player to the GM section (no turn).",
				function()
					requestSetObserver(entIndex, true)
				end,
				C.brassBright, C.brass, C.panelDark
			)

			if (IsValid(gmChip)) then
				gmChip:MoveToFront()
			end
		end
	end

	for i, combatant in ipairs(layout.gms) do
		if (!isAdmin) then
			break
		end

		local slot = layout.gmSlots[i]

		if (!slot) then
			continue
		end

		-- Same slot as the GM chip: centered on the bottom row, between AC and the name tag.
		local chipW, chipH = 44, 12
		local chipX = slot.x + (layout.cardW - chipW) * 0.5
		local chipY = slot.y + layout.cardH - chipH - 4

		local fightChip = addChip(
			chipX, chipY, chipW, chipH,
			"FIGHT",
			"Return this GM to the turn order.",
			function()
				requestSetObserver(combatant.entIndex, false)
			end,
			C.verdigris, C.brassDim, C.text
		)

		if (IsValid(fightChip)) then
			fightChip:MoveToFront()
		end
	end

	if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()) then
		attachCombatHudToContext()
	end
end

local function clearCombatUI()
	state = nil
	rpg._combatState = nil
	tacticalCam = false
	destroyActionBar()
	destroyRailChips()

	if (IsValid(endVoteFrame)) then
		endVoteFrame:Remove()
	end

	endVoteFrame = nil
end

local function actionBarModeKey()
	if (rpg._sf2eHoldCActionBar == true and !inCombat()) then
		return "ooc"
	end

	local start = (!combatHasStarted() and canConfirmStartCombat()) and ":start" or ""
	local auto = ":" .. tostring(istable(state) and (tonumber(state.autoPossessGm) or 0) or 0)

	return resolveActionBarMode() .. (combatHasStarted() and ":live" or ":prep") .. start .. auto
end

local combatMouseStale = false
local combatUiRefreshQueued = false

local actionBarVerifyGen = 0
local lastActionBarDyingKey = nil
local applyCombatUiVisibility

local function scheduleActionBarVerify()
	actionBarVerifyGen = actionBarVerifyGen + 1
	local gen = actionBarVerifyGen

	for _, delay in ipairs({0.15, 0.4, 0.8, 1.4, 2.2, 3.5}) do
		timer.Simple(delay, function()
			if (gen != actionBarVerifyGen) then
				return
			end

			if (applyCombatUiVisibility) then
				applyCombatUiVisibility()
			end
		end)
	end
end

applyCombatUiVisibility = function()
	if (wantsCombatActionBar()) then
		local mode = actionBarModeKey()

		if (!IsValid(actionBar) or actionBarMode != mode) then
			-- Never close an open folder on Hold-C / mode rebuilds.
			buildActionBar()
		end

		if (shouldShowCombatUI(state)) then
			rebuildRailChips()
		else
			destroyRailChips()
		end

		combatMouseStale = true

		-- Re-check a few times after entering OR leaving dying/dead so lag cannot stick UI.
		local dyingKey = resolveActionBarMode()
			.. ":" .. tostring(localDyingValue(actionBarCombatant()))
			.. ":" .. tostring(LocalPlayer():GetNWBool("ixSf2eKnockedOut", false))
			.. ":" .. tostring(LocalPlayer():GetNWBool("ixSf2eDeathChoice", false))

		if (dyingKey != lastActionBarDyingKey) then
			lastActionBarDyingKey = dyingKey
			scheduleActionBarVerify()
		end
	else
		-- Keep the folder alive for one more tick if C is still down (focus race).
		if (rpg._sf2eActionFolderOpen == true and input.IsKeyDown(KEY_C)
			and !LocalPlayer():GetNWBool("ixSf2eInCombat", false)) then
			return
		end

		destroyActionBar(true)
		destroyRailChips()
	end
end

--- Never rebuild buttons inside the Roll click. Removing the panel that owns
--- the mouse in DoClick leaves every later button unable to take a click.
local function refreshActionBarVisibility()
	if (combatUiRefreshQueued) then
		return
	end

	combatUiRefreshQueued = true

	timer.Simple(0, function()
		combatUiRefreshQueued = false
		applyCombatUiVisibility()
	end)
end

rpg._sf2eRefreshCombatActionBar = refreshActionBarVisibility

hook.Add("OnContextMenuOpen", "ixSf2eCombatActionBar", function()
	attachCombatHudToContext()
end)

hook.Add("ContextMenuOpened", "ixSf2eCombatActionBar", function()
	attachCombatHudToContext()
end)

hook.Add("OnContextMenuClose", "ixSf2eCombatActionBar", function()
	detachCombatHudFromContext()
end)

net.Receive("ixSf2eCombatSync", function()
	local payload = normalizeCombatPayload(net.ReadTable())

	if (!istable(payload)) then
		return
	end

	local incomingId = tonumber(payload.id)
	local currentId = istable(state) and tonumber(state.id) or nil
	local ended = payload.status == rpg.COMBAT_STATUS.ENDED or payload.status == "ended"
	local showIncoming = istable(payload.order) and shouldShowCombatUI(payload)

	-- Admins receive syncs for every encounter. A sync for some other fight must
	-- never tear down the HUD for the fight we are actually in.
	if (ended or !showIncoming) then
		if (currentId and incomingId and currentId != incomingId and shouldShowCombatUI(state)) then
			return
		end

		clearCombatUI()
		return
	end

	state = payload
	rpg._combatState = payload
	refreshActionBarVisibility()
end)

local aooFrame

local function closeAooFrame()
	if (IsValid(aooFrame)) then
		aooFrame:Remove()
	end

	aooFrame = nil
end

local function seatAooFrame()
	if (!IsValid(aooFrame)) then
		return
	end

	local parent = IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() and g_ContextMenu or nil

	if (parent) then
		aooFrame:SetParent(parent)
		aooFrame:MoveToFront()
	end

	aooFrame:SetMouseInputEnabled(true)

	for _, child in ipairs(aooFrame:GetChildren()) do
		if (IsValid(child)) then
			child:SetMouseInputEnabled(true)
		end
	end
end

hook.Add("OnContextMenuOpen", "ixSf2eAooFrameSeat", function()
	seatAooFrame()
end)

net.Receive("ixSf2eAooHold", function()
	rpg._sf2eAooHolding = net.ReadBool()
end)

net.Receive("ixSf2eAooOffer", function()
	local open = net.ReadBool()

	if (!open) then
		closeAooFrame()
		return
	end

	local offerId = net.ReadUInt(16)
	local encId = net.ReadUInt(16)
	local moverName = net.ReadString()

	if (moverName == "") then
		moverName = "Someone"
	end

	closeAooFrame()

	aooFrame = vgui.Create("DFrame")
	UI.SkinFrame(aooFrame, "Attack of Opportunity", "Reaction")
	aooFrame:SetSize(560, 230)
	aooFrame:Center()
	aooFrame:MakePopup()
	aooFrame:DockPadding(16, 74, 16, 14)

	local body = aooFrame:Add("DLabel")
	body:Dock(TOP)
	body:SetWrap(true)
	body:SetFont("ixSf2eSmall")
	body:SetTextColor(C.text)
	body:SetText(string.format("%s is attempting to leave your melee range. Attack of opportunity using your equipped weapon?", moverName))
	body:SetWide(528)
	body:SizeToContentsY()

	local row = aooFrame:Add("DPanel")
	row:Dock(BOTTOM)
	row:SetTall(36)
	row:SetPaintBackground(false)

	local function answer(accept)
		net.Start("ixSf2eAooAnswer")
			net.WriteUInt(offerId, 16)
			net.WriteUInt(encId, 16)
			net.WriteBool(accept)
		net.SendToServer()
		closeAooFrame()
	end

	local yes = row:Add("DButton")
	yes:Dock(LEFT)
	yes:SetWide(250)
	yes:SetText("Attack")
	yes.DoClick = function()
		answer(true)
	end

	local no = row:Add("DButton")
	no:Dock(RIGHT)
	no:SetWide(250)
	no:SetText("Let them pass")
	no.DoClick = function()
		answer(false)
	end

	seatAooFrame()
end)

openCombatVoteFrame = function(opts)
	opts = opts or {}

	if (IsValid(endVoteFrame)) then
		endVoteFrame:Remove()
	end

	local encId = tonumber(opts.encId) or 0
	local prompt = tostring(opts.prompt or "Vote?")
	local title = tostring(opts.title or "Combat Vote")
	local subtitle = tostring(opts.subtitle or "Vote")
	local voteNet = opts.voteNet and tostring(opts.voteNet) or nil
	local frameW = math.min(tonumber(opts.frameW) or 520, ScrW() - 32)
	local pad = 16
	local textW = frameW - pad * 2

	surface.SetFont("ixSf2eSmall")

	local lineH = select(2, surface.GetTextSize("Ag"))
	local lines = 1
	local line = ""

	for _, word in ipairs(string.Explode(" ", prompt)) do
		local trial = (line == "") and word or (line .. " " .. word)

		if (surface.GetTextSize(trial) > textW and line != "") then
			lines = lines + 1
			line = word
		else
			line = trial
		end
	end

	local textH = math.max(lineH, lines * lineH)
	local frameH = math.min(74 + textH + 14 + 44 + 16, ScrH() - 48)
	local frameY = math.Clamp((ScrH() - frameH) * 0.5, 16, math.max(16, ScrH() - frameH - 16))

	endVoteFrame = vgui.Create("DFrame")
	UI.SkinFrame(endVoteFrame, title, subtitle)
	endVoteFrame:SetSize(frameW, frameH)
	endVoteFrame:SetPos((ScrW() - frameW) * 0.5, frameY)
	endVoteFrame:MakePopup()
	endVoteFrame:SetSizable(false)

	local body = endVoteFrame:Add("DLabel")
	body:SetPos(pad, 74)
	body:SetSize(textW, textH)
	body:SetWrap(true)
	body:SetFont("ixSf2eSmall")
	body:SetTextColor(C.text)
	body:SetText(prompt)

	local yes = UI.Button(endVoteFrame, "Yes", "primary", function()
		if (isfunction(opts.onYes)) then
			opts.onYes()
		elseif (voteNet) then
			net.Start(voteNet)
				net.WriteUInt(encId, 16)
				net.WriteBool(true)
			net.SendToServer()
		end

		if (IsValid(endVoteFrame)) then
			endVoteFrame:Remove()
		end
	end)

	yes:SetPos(pad, frameH - 16 - 38)
	yes:SetSize(140, 38)

	local no = UI.Button(endVoteFrame, "No", "danger", function()
		if (isfunction(opts.onNo)) then
			opts.onNo()
		elseif (voteNet) then
			net.Start(voteNet)
				net.WriteUInt(encId, 16)
				net.WriteBool(false)
			net.SendToServer()
		end

		if (IsValid(endVoteFrame)) then
			endVoteFrame:Remove()
		end
	end)

	no:SetPos(frameW - pad - 140, frameH - 16 - 38)
	no:SetSize(140, 38)
end

net.Receive("ixSf2eCombatEndQuery", function()
	local encId = net.ReadUInt(16)
	local prompt = net.ReadString() or "End combat?"
	net.ReadString() -- mode

	openCombatVoteFrame({
		encId = encId,
		prompt = prompt,
		title = "End Combat",
		voteNet = "ixSf2eCombatEndVote",
		frameW = 520
	})
end)

net.Receive("ixSf2eCombatLeaveQuery", function()
	local encId = net.ReadUInt(16)
	local prompt = net.ReadString() or "Leave combat?"
	net.ReadString() -- mode

	openCombatVoteFrame({
		encId = encId,
		prompt = prompt,
		title = "Leave Combat",
		voteNet = "ixSf2eCombatLeaveVote",
		frameW = 640
	})
end)

-- OOC Strike consent: another player wants to hit you outside combat.
net.Receive("ixSf2eOocStrikeReq", function()
	local reqId = net.ReadString()
	local strikerName = net.ReadString()

	openCombatVoteFrame({
		prompt = string.format(
			"%s is attempting to strike you outside the confines of combat. Sometimes this is done as a means of accenting torture, IC beatings, or some other IC action. Do you consent to this Strike?",
			tostring(strikerName or "Someone")),
		title = "OOC STRIKE REQUEST",
		subtitle = "Consent Required",
		frameW = 580,
		onYes = function()
			net.Start("ixSf2eOocStrikeResp")
				net.WriteString(reqId)
				net.WriteBool(true)
			net.SendToServer()
		end,
		onNo = function()
			net.Start("ixSf2eOocStrikeResp")
				net.WriteString(reqId)
				net.WriteBool(false)
			net.SendToServer()
		end
	})
end)

-- Interact-permit flow for inventory/equipment actions in combat. The client
-- asks consent, pre-pays the Interact action(s) server-side, then performs
-- the real action; the server consumes the permit when it validates.
local pendingInteractPermit = nil

net.Receive("ixSf2eInteractPermitResult", function()
	local permitId = net.ReadString()
	local ok = net.ReadBool()
	local reason = net.ReadString()

	local pending = pendingInteractPermit
	pendingInteractPermit = nil

	if (ok and pending and pending.onGrant) then
		pending.onGrant()
	elseif (!ok and reason ~= "") then
		LocalPlayer():Notify(reason)
	end
end)

local PERMIT_OP_LABEL = {
	equip = "equip this item",
	move = "move this item",
	drop = "drop this item",
	take = "pick up this item"
}

function rpg.RequestInteractPermit(op, params, onGrant)
	local ply = LocalPlayer()

	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eInCombat", false)) then
		if (onGrant) then onGrant() end
		return
	end

	openCombatVoteFrame({
		prompt = string.format(
			"This costs Interact action(s) while in combat. Do you want to %s?",
			PERMIT_OP_LABEL[op] or "perform this action"),
		title = "INTERACT ACTION",
		subtitle = "Combat Action Cost",
		frameW = 480,
		onYes = function()
			pendingInteractPermit = {onGrant = onGrant}
			net.Start("ixSf2eInteractPermit")
				net.WriteString(op)
				net.WriteTable(params or {})
			net.SendToServer()
		end,
		onNo = function() end
	})
end

-- Server blocked E-use on a world item: ask Interact consent, then take via entity action.
net.Receive("ixSf2eCombatPickupAsk", function()
	local ent = net.ReadEntity()
	local itemID = net.ReadUInt(32)

	if (!IsValid(ent) or itemID <= 0) then
		return
	end

	rpg.RequestInteractPermit("take", {
		itemID = itemID,
		entIndex = ent:EntIndex()
	}, function()
		if (!IsValid(ent)) then
			LocalPlayer():Notify("Item is no longer available.")
			return
		end

		net.Start("ixItemEntityAction")
			net.WriteString("take")
			net.WriteEntity(ent)
		net.SendToServer()
	end)
end)

-- Server-initiated feat offers (reactions / free actions). Shows the same
-- consent vote frame as Interact permits; the answer goes back by offer id.
net.Receive("ixSf2eFeatOffer", function()
	local oid = net.ReadString()
	local kind = net.ReadString()
	local prompt = net.ReadString()
	local data = net.ReadTable() or {}

	local labels = {
		reassuring_empath = "Reassuring Empath",
		selfless_embrace = "Selfless Embrace",
		aegis_counteract = "Aegis of the Archon"
	}

	openCombatVoteFrame({
		prompt = prompt,
		title = labels[kind] or "FEAT",
		subtitle = "Feat Reaction",
		frameW = 480,
		onYes = function()
			net.Start("ixSf2eFeatOfferResult")
				net.WriteString(oid)
				net.WriteBool(true)
				net.SendToServer()
		end,
		onNo = function()
			net.Start("ixSf2eFeatOfferResult")
				net.WriteString(oid)
				net.WriteBool(false)
				net.SendToServer()
		end
	})
end)

-- Catch NWBool / possession races if a sync was processed out of order.
-- Possessing a CENT must swap the GM bar for the fighter action bar without waiting on a new sync.
hook.Add("Think", "ixSf2eCombatActionBarSync", function()
	local want = wantsCombatActionBar()
	local have = IsValid(actionBar)
	local mode = want and actionBarModeKey() or nil

	if (want == have and (!want or actionBarMode == mode)) then
		return
	end

	refreshActionBarVisibility()
end)

local function ensureCombatDownedNwWatch()
	local ply = LocalPlayer()

	if (!IsValid(ply) or ply.ixSf2eCombatDownedNwWatch) then
		return
	end

	ply.ixSf2eCombatDownedNwWatch = true

	ply:SetNWVarProxy("ixSf2eKnockedOut", function()
		scheduleActionBarVerify()
		refreshActionBarVisibility()
	end)
end

hook.Add("InitPostEntity", "ixSf2eCombatDownedNwWatch", ensureCombatDownedNwWatch)
hook.Add("CharacterLoaded", "ixSf2eCombatDownedNwWatch", function()
	ensureCombatDownedNwWatch()
	scheduleActionBarVerify()
end)

hook.Add("CharacterVarChanged", "ixSf2eCombatActionBarDying", function(character, key)
	if (character != LocalPlayer():GetCharacter()) then
		return
	end

	if (key != rpg.DATA_DYING and key != rpg.DATA_UNCONSCIOUS_REMAIN) then
		return
	end

	scheduleActionBarVerify()
	refreshActionBarVisibility()
end)

-- Painting -----------------------------------------------------------------------

local function drawCombatantCard(combatant, x, y, cardW, cardH, opts)
	opts = opts or {}
	local isCurrent = opts.isCurrent == true
	local isLocal = opts.isLocal == true
	local isAimed = opts.isAimed == true
	local dead = combatant.downed or combatant.left
	local isGm = opts.isGm == true
	local myCombatant = localCombatant()
	local relation = (myCombatant and rpg.GetCombatantRelation and rpg.GetCombatantRelation(myCombatant, combatant, rpg._combatState)) or "other"
	local friendly = relation == "ally"
	local accent = dead and C.textFaint
		or (isGm and C.azure
		or (friendly and C.verdigris
		or (relation == "hostile" and C.crimsonBright or C.crimson)))
	local cy = isCurrent and y - 6 or y
	local ch = isCurrent and cardH + 10 or cardH
	local aimAccent = C.gold or C.brassBright or Color(220, 180, 80)

	surface.SetDrawColor(isAimed and Color(48, 40, 22) or (isCurrent and C.panelLight or C.panelDark))
	surface.DrawRect(x, cy, cardW, ch)
	surface.SetDrawColor(isAimed and aimAccent or (isCurrent and C.brassBright or accent))
	surface.DrawOutlinedRect(x, cy, cardW, ch)

	if (isAimed) then
		surface.SetDrawColor(aimAccent.r, aimAccent.g, aimAccent.b, 70)
		surface.DrawRect(x, cy, cardW, ch)
		surface.SetDrawColor(aimAccent)
		surface.DrawOutlinedRect(x + 1, cy + 1, cardW - 2, ch - 2)
	end

	surface.SetDrawColor(isAimed and aimAccent or accent)
	surface.DrawRect(x, cy, cardW, 3)

	if (isCurrent or isAimed) then
		UI.DrawCorner(x + 3, cy + 5, 12, false, false, isAimed and aimAccent or C.brassBright)
		UI.DrawCorner(x + cardW - 4, cy + ch - 4, 12, true, true, isAimed and aimAccent or C.brassBright)
	end

	local name = combatantDisplayName(combatant)
	local initText = tostring(combatant.initiative or 0)

	if (combatant.initiativePending) then
		initText = opts.isLocal and "Roll" or "—"
	end

	surface.SetFont("ixSf2eSmallBold")
	local initW = surface.GetTextSize(initText)
	local nameX = x + 44 + initW + 8
	local nameBudget = math.max(24, (x + cardW - 10) - nameX)

	surface.SetFont("ixSf2eSmall")

	while (surface.GetTextSize(name) > nameBudget and #name > 3) do
		name = string.sub(name, 1, #name - 2)
	end

	UI.PaintMonogram(x + 6, cy + 8, 32, name, accent, opts.monogram)

	draw.SimpleText(initText, "ixSf2eSmallBold",
		x + 44, cy + 16, C.gold, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	draw.SimpleText(name, "ixSf2eSmall", nameX, cy + 16,
		dead and C.textFaint or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	local maxHp = math.max(1, combatant.maxHp or 1)
	local tempHp = math.max(0, math.floor(tonumber(combatant.tempHp or 0) or 0))

	UI.PaintMeter(x + 44, cy + 28, cardW - 52, 9,
		math.max(0, combatant.hp or 0) / maxHp, accent)

	if (tempHp > 0) then
		draw.SimpleText("+" .. tempHp, "ixSf2eTiny", x + cardW - 8, cy + 32,
			C.gold, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	draw.SimpleText(string.format("AC %d", combatant.ac or 10), "ixSf2eTiny",
		x + 9, cy + ch - 10, C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	if (dead) then
		local mark = combatant.left and "LEFT" or "DOWN"
		local dyingN = math.floor(tonumber(combatant.dying) or 0)
		local woundedN = math.floor(tonumber(combatant.wounded) or 0)

		if (!combatant.left and dyingN > 0) then
			mark = "DYING " .. dyingN
		elseif (!combatant.left and combatant.downed) then
			mark = "UNCONSCIOUS"
		end

		draw.SimpleText(mark, "ixSf2eTiny",
			x + cardW - 9, cy + ch - 10, C.danger, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

		if (!combatant.left and woundedN > 0) then
			draw.SimpleText("W" .. woundedN, "ixSf2eTiny",
				x + 9, cy + ch - 22, C.danger, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	elseif (isGm) then
		draw.SimpleText("GM", "ixSf2eTiny", x + cardW - 9, cy + ch - 10,
			C.azure, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	elseif (isLocal) then
		draw.SimpleText("You", "ixSf2eTiny", x + cardW - 9, cy + ch - 10,
			C.gold, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	if (combatant.downed and !combatant.left) then
		surface.SetDrawColor(196, 32, 36, 230)

		for offset = -5, 5 do
			surface.DrawLine(x + 8, cy + 8 + offset, x + cardW - 8, cy + ch - 8 + offset)
			surface.DrawLine(x + cardW - 8, cy + 8 + offset, x + 8, cy + ch - 8 + offset)
		end
	end
end

--- Initiative rail: turn order on top, GM observers beneath.
local function drawInitiativeRail()
	local layout = railLayout()
	local cardW, cardH = layout.cardW, layout.cardH

	local banner = combatHasStarted()
		and string.format("ROUND %d", state.round or 1)
		or "INITIATIVE"

	surface.SetFont("ixSf2eSmallBold")

	local bannerW = surface.GetTextSize(banner) + 28
	local bannerX = (ScrW() - bannerW) * 0.5
	local bannerY = 12

	surface.SetDrawColor(C.panel)
	surface.DrawRect(bannerX, bannerY, bannerW, layout.bannerH)
	surface.SetDrawColor(C.brass)
	surface.DrawOutlinedRect(bannerX, bannerY, bannerW, layout.bannerH)

	draw.SimpleText(banner, "ixSf2eSmallBold", ScrW() * 0.5, bannerY + layout.bannerH * 0.5,
		C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	local aimSet = (rpg.GetCombatAimHighlightIndices and rpg.GetCombatAimHighlightIndices()) or {}

	for _, entry in ipairs(layout.fighters or {}) do
		local entIndex = entry.entIndex
		local combatant = state.combatants[entIndex] or state.combatants[tostring(entIndex)]

		if (combatant and entry.x) then
			local possessIdx = possessedCentIndex()
			local idx = tonumber(combatant.entIndex) or tonumber(entIndex) or 0

			drawCombatantCard(combatant, entry.x, entry.y, cardW, cardH, {
				isCurrent = combatHasStarted() and entry.orderIndex != nil and entry.orderIndex == state.turnIndex,
				isLocal = entIndex == LocalPlayer():EntIndex()
					or (possessIdx > 0 and entIndex == possessIdx),
				isAimed = aimSet[idx] == true,
				monogram = layout.monograms[tostring(combatant.entIndex or entIndex)]
			})
		end
	end

	local gms = layout.gms

	if (#gms <= 0) then
		return
	end

	draw.SimpleText("GM", "ixSf2eTiny", ScrW() * 0.5, layout.gmY - 10,
		C.azure, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	for i, combatant in ipairs(gms) do
		local slot = layout.gmSlots[i]

		if (slot) then
			local idx = tonumber(combatant.entIndex) or 0

			drawCombatantCard(combatant, slot.x, slot.y, cardW, cardH, {
				isLocal = combatant.entIndex == LocalPlayer():EntIndex(),
				isGm = true,
				isAimed = aimSet[idx] == true,
				monogram = layout.monograms[tostring(combatant.entIndex or combatantDisplayName(combatant))]
			})
		end
	end
end

--- Action economy: three diamonds plus a reaction pip, BG3 style.
local function drawActionEconomy(combatant)
	local size = 26
	local gap = 10
	local maxActions = math.max(1, math.floor(tonumber(ix.config.Get("havenRpgCombatActionsPerTurn", 3)) or 3))
	local total = maxActions * (size + gap) - gap + 46
	local x = (ScrW() - total) * 0.5
	local y = ScrH() - 196

	draw.NoTexture()

	for i = 1, maxActions do
		local spent = i > (combatant.actions or 0)
		local cx = x + (i - 1) * (size + gap) + size * 0.5
		local cy = y + size * 0.5

		surface.SetDrawColor(spent and C.panelDark or C.gold)
		surface.DrawPoly({
			{x = cx, y = cy - size * 0.5},
			{x = cx + size * 0.5, y = cy},
			{x = cx, y = cy + size * 0.5},
			{x = cx - size * 0.5, y = cy}
		})

		surface.SetDrawColor(spent and C.textFaint or C.brassBright)
		surface.DrawPoly({
			{x = cx, y = cy - size * 0.5},
			{x = cx + 2, y = cy},
			{x = cx, y = cy + size * 0.5},
			{x = cx - 2, y = cy}
		})
	end

	-- Reaction pip.
	local rx = x + maxActions * (size + gap) + 8

	surface.SetDrawColor(combatant.reaction and C.azure or C.panelDark)
	surface.DrawRect(rx, y + 6, 16, 16)
	surface.SetDrawColor(combatant.reaction and C.text or C.textFaint)
	surface.DrawOutlinedRect(rx, y + 6, 16, 16)

	draw.SimpleText("R", "ixSf2eTiny", rx + 8, y + 14,
		combatant.reaction and C.text or C.textFaint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Vitals plate bottom-left: HP, AC, movement left, and the attack penalty.
local function drawVitals(combatant)
	local w, h = 236, 108
	local x, y = 24, ScrH() - h - 160

	surface.SetDrawColor(C.panel)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(C.brass)
	surface.DrawOutlinedRect(x, y, w, h)

	UI.DrawCorner(x + 3, y + 3, 14, false, false)
	UI.DrawCorner(x + w - 4, y + h - 4, 14, true, true)

	draw.SimpleText(combatantDisplayName(combatant), "ixSf2eSubheader", x + 12, y + 16,
		C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	local maxHp = math.max(1, combatant.maxHp or 1)
	local hp = math.max(0, combatant.hp or 0)
	local tempHp = math.max(0, math.floor(tonumber(combatant.tempHp or 0) or 0))
	local hpLabel = string.format("%d / %d HP", hp, maxHp)

	if (tempHp > 0) then
		hpLabel = string.format("%d / %d HP +%d", hp, maxHp, tempHp)
	end

	UI.PaintMeter(x + 12, y + 32, w - 24, 16, hp / maxHp, C.crimson, hpLabel)

	local speedMax = math.max(1, combatant.speedFeet or 25)
	local speedLeft = math.max(0, combatant.speedRemaining or 0)

	UI.PaintMeter(x + 12, y + 54, w - 24, 12, speedLeft / speedMax, C.verdigris,
		string.format("%d / %d ft", math.floor(speedLeft), math.floor(speedMax)))

	draw.SimpleText(string.format("AC %d", combatant.ac or 10), "ixSf2eSmallBold",
		x + 12, y + h - 16, C.azure, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	local map = math.floor(tonumber(combatant.map) or 0)

	if (map > 0) then
		local mapWeapon = nil
		local isLocalCard = tonumber(combatant.entIndex) == LocalPlayer():EntIndex()
			or (possessedCentIndex() > 0 and tonumber(combatant.entIndex) == possessedCentIndex())

		if (isLocalCard) then
			mapWeapon = rpg.combat and rpg.combat.GetMapDisplayWeapon
				and rpg.combat.GetMapDisplayWeapon(LocalPlayer())
				or equippedWeaponItem()
		end

		local penalty = (rpg.combat and rpg.combat.MapPenalty)
			and rpg.combat.MapPenalty({map = map}, mapWeapon)
			or (map == 1 and -5 or -10)

		draw.SimpleText(string.format("Attack penalty %d", penalty),
			"ixSf2eSmallBold", x + w - 12, y + h - 16, C.danger, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	else
		draw.SimpleText(string.format("Allegiance: %s", combatant.allegiance or "?"),
			"ixSf2eTiny", x + w - 12, y + h - 16, C.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	local cond = combatant.conditions
	local tags = {}

	if (istable(cond)) then
		if (cond.hidden) then tags[#tags + 1] = "Hidden" end
		if (cond.taking_cover) then tags[#tags + 1] = "Cover" end
		if (cond.raised_shield) then tags[#tags + 1] = "Shield" end
		if (cond.frightened) then tags[#tags + 1] = "Frightened" end
		if (cond.ready_strike) then tags[#tags + 1] = "Ready" end
	end

	local hintY = y + h + 14

	draw.SimpleText("Hold Alt to use your mouse cursor.", "ixSf2eTiny", x + 12, hintY,
		C.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	if (#tags > 0) then
		draw.SimpleText(table.concat(tags, "  ·  "), "ixSf2eTiny", x + 12, hintY + 16,
			C.gold, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

local altCursorOn = false
local altCursorLatched = false
local altLeft = false
local altRight = false
-- After a click, the key poll can stay "down" even though Alt was released.
local ignoreAltPoll = false

local function contextMenuOpen()
	return IsValid(g_ContextMenu) and g_ContextMenu:IsVisible()
end

local function altPhysicallyDown()
	if (ignoreAltPoll) then
		return altLeft or altRight
	end

	return altLeft or altRight or input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)
end

local function altCursorWanted()
	local ply = LocalPlayer()

	if (!IsValid(ply)) then
		return false
	end

	-- In combat, the death-save button is on the action bar. Keep the cursor up
	-- without Alt. Respawn / Permadeath uses its own HUD cursor.
	if (inCombat() and ply:GetNWBool("ixSf2eKnockedOut", false) and !ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return true
	end

	if (!altPhysicallyDown()) then
		return false
	end

	return inCombat()
end

--- One popup for the whole combat UI. MakePopup on every button, especially a
--- button created while Alt is still held, turns the cursor on again and a
--- click can swallow the Alt release so it never turns back off.
local altOverlay

local function eachCombatPanel(callback)
	if (IsValid(actionBar)) then
		callback(actionBar)
	end

	if (IsValid(combatIntentStrip)) then
		callback(combatIntentStrip)
	end

	for _, chip in ipairs(railChips) do
		if (IsValid(chip)) then
			callback(chip)
		end
	end
end

local function silenceCombatPanel(panel)
	if (!IsValid(panel)) then
		return
	end

	panel:SetKeyboardInputEnabled(false)
	panel:SetMouseInputEnabled(true)

	for _, child in ipairs(panel:GetChildren() or {}) do
		if (IsValid(child)) then
			child:SetKeyboardInputEnabled(false)
			child:SetMouseInputEnabled(true)
		end
	end
end

local function parentKeepingScreenPos(panel, parent)
	if (!IsValid(panel)) then
		return
	end

	if (!IsValid(parent) or panel:GetParent() == parent) then
		if (panel._sf2eCtxSilenced ~= true) then
			panel._sf2eCtxSilenced = true
			silenceCombatPanel(panel)
		end
		return
	end

	panel._sf2eCtxSilenced = nil
	panel._sf2eCtxArmed = nil

	local screenX, screenY = panel:LocalToScreen(0, 0)
	local parentX, parentY = parent:LocalToScreen(0, 0)

	panel:SetParent(parent)
	panel:SetPos(screenX - parentX, screenY - parentY)
	silenceCombatPanel(panel)
	panel._sf2eCtxSilenced = true
	panel:MoveToFront()
end

local function parkCombatPanelOnHud(panel)
	if (!IsValid(panel)) then
		return
	end

	if (IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() and panel:GetParent() == g_ContextMenu) then
		silenceCombatPanel(panel)
		return
	end

	local screenX, screenY = panel:LocalToScreen(0, 0)

	panel._sf2eCtxArmed = nil
	panel._sf2eCtxSilenced = nil

	if (panel.MouseCapture) then
		panel:MouseCapture(false)
	end

	panel:SetKeyboardInputEnabled(false)
	panel:ParentToHUD()
	panel:SetPos(screenX, screenY)
	panel:SetMouseInputEnabled(true)
	silenceCombatPanel(panel)
	panel._sf2eCtxSilenced = true
end

local function destroyAltOverlay()
	eachCombatPanel(parkCombatPanelOnHud)

	if (!IsValid(altOverlay)) then
		altOverlay = nil
		return
	end

	altOverlay:SetKeyboardInputEnabled(false)
	altOverlay:SetMouseInputEnabled(false)

	if (altOverlay.MouseCapture) then
		altOverlay:MouseCapture(false)
	end

	altOverlay:Remove()
	altOverlay = nil
end

local function ensureAltOverlay()
	if (IsValid(altOverlay)) then
		altOverlay:SetKeyboardInputEnabled(false)
		return
	end

	altOverlay = vgui.Create("DPanel")
	altOverlay:SetPos(0, 0)
	altOverlay:SetSize(ScrW(), ScrH())
	altOverlay:SetPaintBackground(false)
	altOverlay.Paint = function() end
	altOverlay:MakePopup()
	altOverlay:SetKeyboardInputEnabled(false)
	altOverlay:SetMouseInputEnabled(true)

	-- Empty space still clicks the world. The buttons are children and take their own clicks.
	if (altOverlay.SetWorldClicker) then
		altOverlay:SetWorldClicker(true)
	end
end

local function hideAltCursor()
	destroyAltOverlay()
	altCursorOn = false

	if (contextMenuOpen()) then
		attachCombatHudToContext()
		return
	end

	-- The overlay's popup, plus one extra if the click itself turned the cursor on.
	-- Only while it is actually visible, so a second hide cannot drive the count negative.
	local guard = 0

	while (vgui.CursorVisible() and guard < 3) do
		gui.EnableScreenClicker(false)
		guard = guard + 1
	end

	if (!vgui.CursorVisible()) then
		altCursorLatched = false
	end
end

local function showAltCursor()
	if (contextMenuOpen()) then
		eachCombatPanel(function(panel)
			parentKeepingScreenPos(panel, g_ContextMenu)
		end)
		attachCombatHudToContext()

		if (IsValid(altOverlay)) then
			altOverlay:SetMouseInputEnabled(false)
			altOverlay:SetKeyboardInputEnabled(false)
			altOverlay:Remove()
			altOverlay = nil
		end

		return
	end

	ensureAltOverlay()
	altCursorLatched = true
	altCursorOn = true

	eachCombatPanel(function(panel)
		parentKeepingScreenPos(panel, altOverlay)
	end)

	placeActionBar()
	placeCombatIntentStrip()
	silenceCombatPanel(altOverlay)
	altOverlay:SetMouseInputEnabled(true)
end

hook.Add("Think", "ixSf2eAltCursor", function()
	local releasedLeft = input.WasKeyReleased(KEY_LALT)
	local releasedRight = input.WasKeyReleased(KEY_RALT)

	if (input.WasKeyPressed(KEY_LALT)) then
		altLeft = true
	end

	if (input.WasKeyPressed(KEY_RALT)) then
		altRight = true
	end

	if (releasedLeft) then
		altLeft = false
	end

	if (releasedRight) then
		altRight = false
	end

	-- A click can leave IsKeyDown(Alt) true and swallow PlayerButtonUp.
	-- The release edge is enough. Ignore the stuck poll until it reads false.
	if ((releasedLeft or releasedRight) and !altLeft and !altRight) then
		ignoreAltPoll = true
		hideAltCursor()
	end

	if (ignoreAltPoll and !input.IsKeyDown(KEY_LALT) and !input.IsKeyDown(KEY_RALT)) then
		ignoreAltPoll = false
		altLeft = false
		altRight = false
	end

	if (combatMouseStale) then
		combatMouseStale = false
	end

	if (altCursorWanted() or contextMenuOpen()) then
		showAltCursor()
	elseif (altCursorOn or IsValid(altOverlay)) then
		hideAltCursor()
	end
end)

hook.Add("PlayerButtonDown", "ixSf2eAltCursor", function(ply, button)
	if (ply != LocalPlayer()) then
		return
	end

	if (button == KEY_LALT) then
		altLeft = true
	elseif (button == KEY_RALT) then
		altRight = true
	end
end)

hook.Add("PlayerButtonUp", "ixSf2eAltCursor", function(ply, button)
	if (ply != LocalPlayer()) then
		return
	end

	if (button == KEY_LALT) then
		altLeft = false
	elseif (button == KEY_RALT) then
		altRight = false
	else
		return
	end

	if (altLeft or altRight) then
		return
	end

	-- The click can leave the poll stuck "down". Trust the release either way.
	ignoreAltPoll = true

	-- A tap also runs this when a previous click left the cursor up.
	if (altCursorOn or altCursorLatched) then
		hideAltCursor()
	end
end)

--- Turn banner shown while it is your move.
local function drawTurnBanner()
	local text = "YOUR TURN"

	surface.SetFont("ixSf2eTitle")

	local tw = surface.GetTextSize(text)
	local x = (ScrW() - tw) * 0.5
	local y = ScrH() * 0.24
	local pulse = 0.55 + math.abs(math.sin(CurTime() * 1.6)) * 0.45

	draw.SimpleText(text, "ixSf2eTitle", ScrW() * 0.5, y,
		ColorAlpha(C.gold, 255 * pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	surface.SetDrawColor(ColorAlpha(C.brass, 200 * pulse))
	surface.DrawRect(x - 40, y + 22, tw + 80, 1)
end

hook.Add("HUDPaint", "ixSf2eCombatHUD", function()
	if (!inCombat()) then
		return
	end

	drawInitiativeRail()

	local combatant = localCombatant()

	if (rpg._sf2eAooHolding or (combatant and combatant.aooHold)) then
		draw.SimpleText("Offering attack of opportunity...", "ixSf2eTitle", ScrW() * 0.5, ScrH() * 0.42,
			C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	if (!combatant) then
		return
	end

	local possessing = possessedCentIndex() > 0

	if (!combatHasStarted()) then
		if (combatant.initiativePending) then
			draw.SimpleText(possessing
				and "Click the CENT's card to roll initiative."
				or "Click your card to roll initiative.", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
				C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif (!rpg.combat.AllInitiativeRolled(state)) then
			draw.SimpleText("Waiting for everyone to roll initiative.", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
				C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif (canConfirmStartCombat()) then
			draw.SimpleText("Everyone has rolled. Press Start Combat.", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
				C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif (#listGmCombatants() > 0) then
			draw.SimpleText("Waiting for a GM to Start Combat.", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
				C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		else
			draw.SimpleText("Waiting for Start Combat.", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
				C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	elseif (combatant.initiativePending) then
		draw.SimpleText(possessing
			and "Click the CENT's card to roll initiative."
			or "Click your card to roll initiative.", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
			C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif (combatant.observer == true and !possessing) then
		draw.SimpleText("Observing combat", "ixSf2eBody", ScrW() * 0.5, ScrH() - 168,
			C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif (isMyTurn()) then
		drawActionEconomy(combatant)
		drawTurnBanner()
	else
		-- Off-turn: still show action/reaction economy so you can see if a reaction remains.
		drawActionEconomy(combatant)

		local current = state.combatants[state.order[state.turnIndex] or 0]

		draw.SimpleText(string.format("Waiting on %s", current and combatantDisplayName(current) or "the next combatant"),
			"ixSf2eBody", ScrW() * 0.5, ScrH() - 230, C.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)

-- Hide the default crosshair-ish HUD elements that make no sense in turn combat.
hook.Add("HUDShouldDraw", "ixSf2eCombatHideCrosshair", function(name)
	if (name == "CHudCrosshair" and inCombat() and !isMyTurn()) then
		return false
	end
end)

-- Tactical camera ----------------------------------------------------------------

hook.Add("CalcView", "ixSf2eTacticalCam", function(client, origin, angles, fov)
	if (!tacticalCam or !inCombat() or !ix.config.Get("havenRpgCombatTacticalCam", true)) then
		return
	end

	local target = origin + Vector(0, 0, camHeight)
	local trace = util.TraceLine({
		start = origin,
		endpos = target,
		filter = client,
		mask = MASK_SOLID_BRUSHONLY
	})

	if (trace.Hit) then
		target = trace.HitPos - Vector(0, 0, 8)
	end

	return {
		origin = target,
		angles = Angle(75, angles.y, 0),
		fov = fov,
		drawviewer = true
	}
end)

hook.Add("PlayerBindPress", "ixSf2eTacticalCamZoom", function(client, bind, pressed)
	if (!tacticalCam or !inCombat() or !pressed) then
		return
	end

	if (bind == "invnext") then
		camHeight = math.Clamp(camHeight + 60, 180, 900)
		return true
	end

	if (bind == "invprev") then
		camHeight = math.Clamp(camHeight - 60, 180, 900)
		return true
	end
end)

-- Card hover → world halo so you can match a rail card to a body.
hook.Add("PreDrawHalos", "ixSf2eCardHoverHalo", function()
	local idx = tonumber(rpg._sf2eCardHoverEnt) or 0

	if (idx <= 0) then
		return
	end

	local ent = Entity(idx)

	if (!IsValid(ent)) then
		return
	end

	local color = C.gold or Color(220, 180, 80)
	halo.Add({ent}, color, 2, 2, 2, true, true)
end)

-- Entity menu ---------------------------------------------------------------------

--- Helix builds the player entity menu client-side. The value must be a function;
--- returning nothing lets ix.menu network the choice to the server, where
--- OnPlayerOptionSelected in sv_combat.lua handles it.
hook.Add("GetPlayerEntityMenu", "ixSf2eStartCombat", function(target, options)
	if (!IsValid(target) or target == LocalPlayer()) then
		return
	end

	-- Use the networked flag, not local HUD state — stale combat sync was leaving
	-- "Pull Into Combat" stuck forever after the first fight.
	if (LocalPlayer():GetNWBool("ixSf2eInCombat", false)) then
		options["Pull Into Combat"] = function() end
	else
		options["Start Combat"] = function() end
	end
end)

-- If the server clears combat NW while a leftover sync payload remains, drop HUD state.
hook.Add("Think", "ixSf2eCombatClearStaleHud", function()
	if (!state) then
		return
	end

	if (!LocalPlayer():GetNWBool("ixSf2eInCombat", false) and possessedCentIndex() <= 0) then
		-- Admins may still receive syncs for fights they aren't in; only clear if
		-- we aren't actually a living combatant in the payload.
		if (!shouldShowCombatUI(state)) then
			clearCombatUI()
		end
	end
end)

-- Hover targeting (Interact / Battle Medicine) ---------------------------------

hook.Add("Think", "ixSf2eHoverAction", function()
	if (!hoverAction) then
		return
	end

	-- Combat state flipped under the aim (ended, or started mid-aim OOC): drop it.
	if (inCombat() != hoverWasCombat) then
		endHoverAction()
		return
	end

	-- Another aim mode (Strike / cone / GM AoE) took over: yield to it.
	if (rpg._sf2eStrikeAiming or rpg._sf2eAutoFireAiming or rpg._sf2eConeAiming) then
		endHoverAction()
		return
	end

	hoverTarget = aimTargetEntity()

	if (hoverAction.id == "battle_medicine" and IsValid(hoverTarget) and !hoverTarget:IsPlayer()) then
		hoverTarget = nil
	end

	rpg._sf2eCardHoverEnt = IsValid(hoverTarget) and hoverTarget:EntIndex() or nil
end)

hook.Add("GUIMousePressed", "ixSf2eHoverAction", function(mouseCode)
	if (!hoverAction or CurTime() < hoverArmedAt or hoverClickOnCombatUi()) then
		return
	end

	if (mouseCode == MOUSE_RIGHT) then
		endHoverAction()
		return
	end

	if (mouseCode == MOUSE_MIDDLE) then
		confirmHoverAction(LocalPlayer():EntIndex())
		return
	end

	if (mouseCode == MOUSE_LEFT) then
		if (!IsValid(hoverTarget)) then
			LocalPlayer():Notify("Aim at a target first.")
			return
		end

		confirmHoverAction(hoverTarget:EntIndex())
	end
end)

-- No cursor up: fall back to attack binds (+attack3 is middle click where bound).
hook.Add("PlayerBindPress", "ixSf2eHoverAction", function(ply, bind, pressed)
	if (!hoverAction or ply != LocalPlayer() or !pressed or CurTime() < hoverArmedAt) then
		return
	end

	bind = string.lower(tostring(bind or ""))

	if (string.find(bind, "attack3", 1, true)) then
		confirmHoverAction(LocalPlayer():EntIndex())
		return true
	end

	if (string.find(bind, "attack2", 1, true)) then
		endHoverAction()
		return true
	end

	if (string.find(bind, "attack", 1, true)) then
		if (!IsValid(hoverTarget)) then
			LocalPlayer():Notify("Aim at a target first.")
			return true
		end

		confirmHoverAction(hoverTarget:EntIndex())
		return true
	end
end)

hook.Add("HUDPaint", "ixSf2eHoverActionHint", function()
	if (!hoverAction) then
		return
	end

	local label = hoverAction.label or "Target"
	local targetName = "—"

	if (IsValid(hoverTarget)) then
		targetName = hoverTarget:IsPlayer() and hoverTarget:Name() or "target"
	end

	draw.SimpleText(label .. ": " .. targetName, "ixSf2eSmallBold", ScrW() * 0.5, ScrH() - 262,
		C.gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("Left click confirm · Right click cancel · Middle click self", "ixSf2eTiny",
		ScrW() * 0.5, ScrH() - 244, C.textDim or Color(140, 140, 140), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

-- Interact Consent: radio messages sent during combat cost an Interact action --

local RADIO_COMMANDS = {
	radio = true, radiowhisper = true, radioyell = true, radioscream = true,
	r = true, ry = true, rw = true, rs = true
}

local function isRadioChatText(text)
	local cmd = string.lower(string.match(tostring(text or ""), "^%s*/(%w+)") or "")

	return RADIO_COMMANDS[cmd] == true
end

local function canUseInteractAction()
	if (!inCombat() or !combatHasStarted()) then
		return false
	end

	local row = localCombatant()

	if (!isMyTurn() or !istable(row) or row.left == true or row.movePreview == true) then
		return false
	end

	return (tonumber(row.actions) or 0) >= 1
end

local function sendRadioChatText(text)
	net.Start("ixChatMessage")
		net.WriteString(text)
	net.SendToServer()
end

local pendingRadioText = nil

--- Wrap the chatbox send path once it exists. /radio & friends are plain chat
--- text that becomes an ix.command server-side, so the consent check has to
--- happen before ixChatMessage leaves the client.
local function maybeWrapChatboxForRadioConsent()
	local chat = ix.gui.chat

	if (!IsValid(chat) or chat.ixSf2eRadioWrapped) then
		return
	end

	chat.ixSf2eRadioWrapped = true

	local oldOnMessageSent = chat.OnMessageSent

	chat.OnMessageSent = function(self)
		local text = self.entry and self.entry:GetText() or ""

		if (!inCombat() or !isRadioChatText(text)) then
			oldOnMessageSent(self)
			return
		end

		-- Same history bookkeeping as the stock sender, minus the actual send.
		ix.chat.history = ix.chat.history or {}

		local lastEntry = ix.chat.history[#ix.chat.history]

		if (lastEntry != text) then
			if (#ix.chat.history >= 20) then
				table.remove(ix.chat.history, 1)
			end

			ix.chat.history[#ix.chat.history + 1] = text
		end

		pendingRadioText = text
		self:SetActive(false)

		openCombatVoteFrame({
			prompt = "Because the action you are attempting to do in combat involves using an item or ability in some way, doing this will require the use of an Interact action. Do you consent to this usage?",
			title = "Interact Consent",
			subtitle = "Interact",
			frameW = 560,
			onYes = function()
				if (!canUseInteractAction()) then
					LocalPlayer():Notify("No Interact action available.")
					pendingRadioText = nil
					return
				end

				sendAction("interact", 0, "radio")

				if (pendingRadioText) then
					sendRadioChatText(pendingRadioText)
					pendingRadioText = nil
				end
			end,
			onNo = function()
				pendingRadioText = nil
			end
		})
	end

	-- entry.OnEnter was bound to the original method at creation; rebind it.
	if (IsValid(chat.entry)) then
		chat.entry.OnEnter = function()
			chat:OnMessageSent()
		end
	end
end

hook.Add("Think", "ixSf2eRadioConsentWrap", maybeWrapChatboxForRadioConsent)

hook.Add("ShutDown", "ixSf2eCombatCleanup", clearCombatUI)
