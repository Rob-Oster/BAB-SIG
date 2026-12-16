if (!CLIENT) then return end

-- Out-of-combat: raised-weapon soft aim at players/CENTs (strike-style halo).
-- Click sends the haloed target to the server so engage matches what you see.

local rpg = ix.haven.rpg
local C = (ix.haven.sf2eUI and ix.haven.sf2eUI.colors) or {}

local ENGAGE_HIGHLIGHT = Color(220, 180, 80, 230)
local ENGAGE_HIGHLIGHT_ALLY = Color(90, 190, 110, 230)
local ENGAGE_HIGHLIGHT_HOSTILE = Color(230, 48, 52, 230)
local hovered
local lastSend = 0
local attackWasDown = false

local function shouldShowEngageAim()
	if (!ix.config.Get("havenRpgAttackStartsCombat", true)) then
		return false
	end

	local ply = LocalPlayer()

	if (!IsValid(ply) or !ply:Alive()) then
		return false
	end

	if (rpg._sf2eStrikeAiming or rpg._sf2eAutoFireAiming or rpg._sf2eConeAiming or rpg._sf2eHoverAiming) then
		return false
	end

	-- Stride / Step confirm owns LMB while the move preview is up.
	if (rpg._sf2eMovePreviewing) then
		return false
	end

	return rpg.CanEngageWithRaisedWeapon(ply) == true
end

local function viewerAllegianceRow()
	local ply = LocalPlayer()
	local character = IsValid(ply) and ply:GetCharacter() or nil
	local allegiance = rpg.GetAllegiance and rpg.GetAllegiance(character) or (rpg.GetDefaultPlayerAllegiance and rpg.GetDefaultPlayerAllegiance()) or "L85 Crew"
	local faction = nil

	if (character and character.GetFaction and ix.faction and ix.faction.indices) then
		local fac = ix.faction.indices[character:GetFaction()]
		faction = fac and (fac.name or fac.uniqueID) or nil
	end

	return {allegiance = allegiance, faction = faction}
end

local function targetAllegianceRow(ent)
	if (!IsValid(ent)) then
		return nil
	end

	if (ent:IsPlayer()) then
		local character = ent:GetCharacter()
		local allegiance = rpg.GetAllegiance and rpg.GetAllegiance(character) or "?"
		local faction = nil

		if (character and character.GetFaction and ix.faction and ix.faction.indices) then
			local fac = ix.faction.indices[character:GetFaction()]
			faction = fac and (fac.name or fac.uniqueID) or nil
		end

		return {allegiance = allegiance, faction = faction}
	end

	if (ent:GetClass() == "ix_haven_cent") then
		return {
			allegiance = ent.GetAllegiance and ent:GetAllegiance() or "Hostiles",
			faction = (rpg.GetCentFaction and rpg.GetCentFaction(ent)) or ent.CentFaction
		}
	end
end

local function engageHaloColor(ent)
	local viewer = viewerAllegianceRow()
	local target = targetAllegianceRow(ent)

	if (!istable(target) or !rpg.GetCombatantRelation) then
		return ENGAGE_HIGHLIGHT
	end

	local relation = rpg.GetCombatantRelation(viewer, target, nil)

	if (relation == "ally") then
		return ENGAGE_HIGHLIGHT_ALLY
	end

	if (relation == "hostile") then
		return ENGAGE_HIGHLIGHT_HOSTILE
	end

	return ENGAGE_HIGHLIGHT
end

local function sendEngage(ent)
	if (!IsValid(ent)) then
		return false
	end

	local now = CurTime()

	if (lastSend > now) then
		return true
	end

	lastSend = now + 0.25
	net.Start("ixSf2eEngageTarget")
		net.WriteEntity(ent)
	net.SendToServer()

	return true
end

hook.Add("Think", "ixSf2eEngageAim", function()
	if (!shouldShowEngageAim()) then
		hovered = nil
		rpg._sf2eEngageHovered = nil
		attackWasDown = LocalPlayer():KeyDown(IN_ATTACK)

		return
	end

	local ply = LocalPlayer()
	local possessOpts

	-- Possessing: wider soft-aim. Helix's normal look-trace is glued to our own CENT.
	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply)) then
		possessOpts = {padDeg = 14, screenPixels = 160}
	end

	local ent = select(1, rpg.FindEngageAimTarget(ply, possessOpts))

	if (IsValid(ent) and rpg.GetPossessedCent and ent == rpg.GetPossessedCent(ply)) then
		ent = nil
	end

	hovered = IsValid(ent) and ent or nil
	rpg._sf2eEngageHovered = hovered

	local down = LocalPlayer():KeyDown(IN_ATTACK)

	if (down and !attackWasDown and IsValid(hovered)) then
		sendEngage(hovered)
	end

	attackWasDown = down
end)

hook.Add("StartCommand", "ixSf2eEngageIntercept", function(ply, cmd)
	if (ply != LocalPlayer() or !cmd:KeyDown(IN_ATTACK)) then
		return
	end

	if (!IsValid(hovered) or !shouldShowEngageAim()) then
		return
	end

	cmd:RemoveKey(IN_ATTACK)
end)

hook.Add("PlayerBindPress", "ixSf2eEngageAim", function(ply, bind, pressed)
	if (!pressed or ply != LocalPlayer()) then
		return
	end

	bind = string.lower(tostring(bind or ""))

	if (!string.find(bind, "attack", 1, true) or string.find(bind, "attack2", 1, true)) then
		return
	end

	if (!IsValid(hovered) or !shouldShowEngageAim()) then
		return
	end

	sendEngage(hovered)

	return true
end)

hook.Add("PreDrawHalos", "ixSf2eEngageAim", function()
	if (!IsValid(hovered) or !shouldShowEngageAim()) then
		return
	end

	halo.Add({hovered}, engageHaloColor(hovered), 2, 2, 2, true, true)
end)

hook.Add("HUDPaint", "ixSf2eEngageAim", function()
	if (!IsValid(hovered) or !shouldShowEngageAim()) then
		return
	end

	local name

	if (hovered:IsPlayer()) then
		name = hovered:Name()
	elseif (hovered.GetDisplayNameFor) then
		name = hovered:GetDisplayNameFor(LocalPlayer())
	else
		name = "CENT"
	end

	local y = ScrH() * 0.16

	draw.SimpleText("ENGAGE", "ixSf2eTitle", ScrW() * 0.5, y,
		C.gold or Color(220, 180, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("Target: " .. tostring(name), "ixSf2eBody",
		ScrW() * 0.5, y + 28, C.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("Left click to start combat", "ixSf2eSmall",
		ScrW() * 0.5, y + 48, C.textDim or Color(180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
