if (!SERVER) then return end

local rpg = ix.haven.rpg

rpg.ooc = rpg.ooc or {}

util.AddNetworkString("ixSf2eOocStrikeReq")
util.AddNetworkString("ixSf2eOocStrikeResp")

-- Timed OOC action states (seconds).
rpg.OOC_AID_SECONDS = 60
rpg.OOC_HIDDEN_SECONDS = 60
rpg.OOC_SHIELD_SECONDS = 60

--- Grant Aid to a player: their next check inside the window resolves an aid
--- check (same modifier they are using) and folds in the degree-scaled bonus.
--- Consumed on use or expires with a notify (see the sweep timer below).
function rpg.GrantAid(target, byName, seconds)
	if (!IsValid(target) or !target:IsPlayer()) then
		return false
	end

	target._sf2eAid = {
		by = tostring(byName or "?"),
		expires = CurTime() + math.max(1, tonumber(seconds) or rpg.OOC_AID_SECONDS)
	}

	return true
end

net.Receive("ixSf2eHotbarSave", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	local layout = net.ReadTable()
	layout = rpg.ValidateHotbarLayout(layout)
	character:SetData(rpg.DATA_HOTBAR, layout)

	net.Start("ixSf2eHotbarSync")
		net.WriteTable(layout)
	net.Send(client)
end)

hook.Add("PlayerLoadedCharacter", "ixSf2eHotbarSync", function(client, character)
	if (!IsValid(client) or !character) then
		return
	end

	timer.Simple(0.5, function()
		if (!IsValid(client) or client:GetCharacter() != character) then
			return
		end

		net.Start("ixSf2eHotbarSync")
			net.WriteTable(rpg.GetHotbarLayout(character))
		net.Send(client)
	end)
end)

-- OOC action flavor text used to broadcast "[HSF2e] ..." lines to nearby
-- chat, which bloated chat. Kept as a no-op so call sites stay intact; the
-- dice/check announcements and Notify() popups still report outcomes.
local function partyNotify(origin, message)
end

local OOC_STRIKE_RANGE_SQR = 1200 * 1200
local OOC_STRIKE_REQ_TTL = 60
local oocStrikeReqSeq = 0

--- OOC Strike damage: melee weapon parts + STR, applied directly (no attack
--- roll — the target consented to being hit for IC purposes).
local function performOocStrike(attacker, target)
	if (!IsValid(attacker) or !attacker:IsPlayer() or !IsValid(target) or !target:IsPlayer()) then
		return
	end

	if (attacker:GetNWBool("ixSf2eInCombat", false) or target:GetNWBool("ixSf2eInCombat", false)) then
		return
	end

	if (attacker:GetPos():DistToSqr(target:GetPos()) > OOC_STRIKE_RANGE_SQR) then
		attacker:Notify("Too far to strike.")
		return
	end

	local char = attacker:GetCharacter()
	local weaponItem = rpg.GetEquippedWeaponItem and rpg.GetEquippedWeaponItem(attacker) or nil

	if (weaponItem and rpg.ResolveWeaponCombatItem) then
		weaponItem = rpg.ResolveWeaponCombatItem(weaponItem)
	end

	if (!weaponItem and rpg.GetUnarmedWeaponItem) then
		weaponItem = rpg.GetUnarmedWeaponItem(char)
	end

	local strMod = char and rpg.GetAttributeModifier and rpg.GetAttributeModifier(char, "str") or 0
	local dmg = 0
	local dmgType = "bludgeoning"
	local strikeProfile = rpg.GetWeaponStrikeProfile and rpg.GetWeaponStrikeProfile(weaponItem) or nil

	-- Only melee profiles deal OOC strike damage; ranged weapons punch at close
	-- range, so fall back to the melee/improvised/unarmed profile for those.
	if (strikeProfile and !strikeProfile.isMelee) then
		strikeProfile = rpg.GetWeaponMeleeStrikeProfile and rpg.GetWeaponMeleeStrikeProfile(weaponItem) or nil
	end

	if (weaponItem and rpg.GetWeaponDamageParts and rpg.RollDamageParts and rpg.RollDice) then
		local parts = rpg.GetWeaponDamageParts(weaponItem, {
			damage = (strikeProfile and strikeProfile.damage) or weaponItem.sfMeleeDamage or weaponItem.sfDamage or "1d4",
			damageType = (strikeProfile and strikeProfile.damageType) or weaponItem.sfMeleeDamageType or weaponItem.sfDamageType or "bludgeoning",
			mode = (strikeProfile and strikeProfile.mode) or "melee",
			improvised = strikeProfile and strikeProfile.improvised == true,
			applyGrade = !(strikeProfile and strikeProfile.improvised)
				and !(rpg.IsUnarmedWeaponItem and rpg.IsUnarmedWeaponItem(weaponItem))
		})

		dmg = rpg.RollDamageParts(parts, rpg.RollDice)
		dmgType = (istable(parts) and parts[1] and parts[1].damageType) or dmgType
	elseif (rpg.RollDice) then
		dmg = rpg.RollDice((strikeProfile and strikeProfile.damage) or "1d4")
	end

	dmg = math.max(1, dmg + strMod)
	target:SetHealth(math.max(0, target:Health() - dmg))

	if (target:Health() <= 0) then
		rpg.ApplyDying(target, nil)
	end

	partyNotify(attacker, string.format("%s strikes %s for %d %s.",
		attacker:Name(), target:Name(), dmg, dmgType))
end

net.Receive("ixSf2eOocStrikeResp", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local reqId = net.ReadString()
	local accept = net.ReadBool()
	local req = client._sf2eOocStrikeReq

	if (!istable(req) or req.id != reqId) then
		return
	end

	client._sf2eOocStrikeReq = nil
	local striker = req.from

	if (accept) then
		if (IsValid(client) and client:GetNWBool("ixSf2eInCombat", false)) then
			if (IsValid(striker) and striker:IsPlayer()) then
				striker:Notify(client:Name() .. " is in combat — strike them there.")
			end
		else
			performOocStrike(striker, client)
		end
	elseif (IsValid(striker) and striker:IsPlayer()) then
		striker:Notify(client:Name() .. " declined your strike.")
	end
end)

--- Out-of-combat Cast / Battle Medicine / Interact. No encounter actions spent.
function rpg.ooc.TryAction(client, actionId, targetEnt, extraId)
	if (!IsValid(client) or client:GetNWBool("ixSf2eInCombat", false)) then
		return false
	end

	if (!rpg.HOTBAR_OOC_ALLOWED[actionId]) then
		if (IsValid(client)) then
			client:Notify("That action requires an encounter.")
		end

		return false
	end

	local char = client:GetCharacter()

	if (!char) then
		return false
	end

	if (actionId == "cast_spell") then
		extraId = rpg.NormalizeSpellId and rpg.NormalizeSpellId(extraId) or extraId
		local spell = rpg.spells.list[extraId]

		if (!spell) then
			client:Notify("Choose a spell from the Cast list.")
			return false
		end

		if (rpg.CharacterCanAccessSpell and !rpg.CharacterCanAccessSpell(char, spell)) then
			client:Notify("Your specialisation cannot cast that spell.")
			return false
		end

		local traits = spell.traits or {}
		local isCantrip = spell.cantrip or (tonumber(spell.rank) or 0) <= 0
		local isFocus = spell.focus or spell.cost == "focus"

		for _, trait in ipairs(traits) do
			if (trait == "cantrip") then
				isCantrip = true
			end

			if (trait == "focus") then
				isFocus = true
			end
		end

		if (isFocus and rpg.GetFocusPoints(char) <= 0) then
			client:Notify("No Focus Points remaining.")
			return false
		end

		if (!isCantrip and !isFocus) then
			local rank = math.max(1, math.floor(tonumber(spell.rank) or 1))
			local slots = rpg.GetSpellSlots(char)
			local remaining = tonumber(slots[rank] or slots[tostring(rank)]) or 0

			if (remaining <= 0) then
				client:Notify("No slots remaining for that rank.")
				return false
			end

			slots[rank] = remaining - 1
			char:SetData(rpg.DATA_SPELL_SLOTS, slots)
		elseif (isFocus) then
			char:SetData(rpg.DATA_FOCUS_POINTS, math.max(0, rpg.GetFocusPoints(char) - 1))
		end

		if (!IsValid(targetEnt)) then
			targetEnt = client
		end

		local dc = rpg.GetClassDC(char)
		local tChar = targetEnt:IsPlayer() and targetEnt:GetCharacter() or nil
		local saveKey = spell.save or ((spell.damage and !spell.healing) and "will" or nil)
		local degree = 2

		if (saveKey and IsValid(targetEnt) and targetEnt != client) then
			local saveMod = tChar and rpg.GetSaveModifier(tChar, saveKey) or 4
			local roll, total = rpg.RollCheck(tChar or targetEnt, saveMod)
			degree = rpg.DegreeOfSuccess(roll, total, dc)

			if (rpg.AnnounceCheckResult and IsValid(targetEnt) and targetEnt:IsPlayer()) then
				local saveLabel = (saveKey == "fort" and "Fortitude save")
					or (saveKey == "ref" and "Reflex save")
					or (saveKey == "will" and "Will save")
					or (tostring(saveKey) .. " save")

				rpg.AnnounceCheckResult(targetEnt, saveLabel, roll, total, dc, degree)
			end
		end

		local casterMod = rpg.GetSpellcastingModifier and rpg.GetSpellcastingModifier(char) or 0

		if (spell.healing) then
			if (spell.requiresTargetAncestry == "organic" and (!tChar or !(rpg.IsOrganicAncestry and rpg.IsOrganicAncestry(tChar)))) then
				client:Notify("That spell only soothes Organic ancestry.")
				return false
			end

			if (spell.requiresTargetAncestry == "inorganic") then
				local isObject = !targetEnt:IsPlayer()
				local inorganicOk = tChar and rpg.IsInorganicAncestry and rpg.IsInorganicAncestry(tChar)

				if (!inorganicOk and !(spell.tripleHealOnObject and isObject)) then
					client:Notify("That spell only affects Inorganic ancestry (or objects, for Weave Inorganic).")
					return false
				end
			end

			local heal = (rpg.RollDice and rpg.RollDice(spell.healing) or 4) + casterMod

			if (spell.adaptiveMend and rpg.GetAdaptiveMendHealMultiplier) then
				heal = heal * rpg.GetAdaptiveMendHealMultiplier(char, tChar)
			end

			if (spell.tripleHealOnObject and !targetEnt:IsPlayer()) then
				heal = heal * 3
			end

			local maxHp = tChar and rpg.GetMaxHitPoints(tChar) or targetEnt:GetMaxHealth()
			targetEnt:SetHealth(math.min(maxHp, targetEnt:Health() + heal))
			partyNotify(client, string.format("%s casts %s (heals %d).", client:Name(), spell.name or extraId, heal))
		elseif (spell.damage and degree <= 1) then
			local diceExpr = spell.damage

			if (spell.damageDiceFromBioTier and rpg.GetCharacterBioresonanceTier) then
				local tier = math.max(1, rpg.GetCharacterBioresonanceTier(char) or 1)
				local _, sides = string.match(tostring(spell.damage or "1d8"), "^(%d+)d(%d+)$")

				sides = tonumber(sides) or 8
				diceExpr = string.format("%dd%d", tier, sides)
			elseif (isCantrip and rpg.GetScaledCantripDamage) then
				diceExpr = rpg.GetScaledCantripDamage(char, spell) or diceExpr
			end

			local damage

			if (isCantrip) then
				damage = (rpg.RollDice and rpg.RollDice(diceExpr) or 4) + casterMod
			else
				damage = (rpg.RollDice and rpg.RollDice(diceExpr) or 4) + math.floor(rpg.GetLevel(char) / 2)
			end

			if (degree <= 0) then
				damage = damage * 2
			elseif (degree == 2) then
				damage = math.floor(damage / 2)
			end

			targetEnt:SetHealth(math.max(0, targetEnt:Health() - damage))

			if (targetEnt:Health() <= 0) then
				rpg.ApplyDying(targetEnt, nil)
			end

			partyNotify(client, string.format("%s casts %s (%d damage).", client:Name(), spell.name or extraId, damage))
		else
			partyNotify(client, string.format("%s casts %s.", client:Name(), spell.name or extraId))
		end

		return true
	end

	if (actionId == "battle_medicine") then
		if (!IsValid(targetEnt) or !targetEnt:IsPlayer()) then
			targetEnt = client
		end

		-- Out of combat Med is just Treat Wounds: no feat requirement, no daily cap.
		if (rpg.TreatWounds) then
			rpg.TreatWounds(client, targetEnt)
		end

		partyNotify(client, string.format("%s uses Battle Medicine.", client:Name()))
		return true
	end

	if (actionId == "stand" or actionId == "drop_prone") then
		local wantProne = actionId == "drop_prone"
		local conds = rpg.GetPersistedConditions and rpg.GetPersistedConditions(char) or {}
		local isProne = conds.prone ~= nil and conds.prone ~= false

		if (wantProne == isProne) then
			client:Notify(wantProne and "You are already prone." or "You are already standing.")
			return false
		end

		if (rpg.SetPersistedCondition) then
			rpg.SetPersistedCondition(char, "prone", wantProne)
		end

		rpg.SyncConditionsToCharacter(client)
		client:SetNWBool("ixSf2eProne", wantProne)
		partyNotify(client, string.format("%s %s.", client:Name(), wantProne and "drops prone" or "stands up"))
		return true
	end

	if (actionId == "interact") then
		partyNotify(client, string.format("%s Interacts with an item.", client:Name()))
		return true
	end

	if (actionId == "strike") then
		if (!IsValid(targetEnt) or targetEnt == client) then
			client:Notify("Aim at a target first.")
			return false
		end

		if (targetEnt:IsPlayer()) then
			if (targetEnt:GetNWBool("ixSf2eInCombat", false)) then
				client:Notify("They're already in combat.")
				return false
			end

			if (client:GetPos():DistToSqr(targetEnt:GetPos()) > OOC_STRIKE_RANGE_SQR) then
				client:Notify("Too far to strike.")
				return false
			end

			oocStrikeReqSeq = oocStrikeReqSeq + 1
			local reqId = "oocstrike:" .. oocStrikeReqSeq
			targetEnt._sf2eOocStrikeReq = {id = reqId, from = client, at = CurTime()}

			net.Start("ixSf2eOocStrikeReq")
				net.WriteString(reqId)
				net.WriteString(client:Name())
			net.Send(targetEnt)

			client:Notify("Strike request sent to " .. targetEnt:Name() .. ".")
			return true
		end

		-- CENTs / NPCs can't consent: the strike pulls you into combat instead.
		if (rpg.combat and rpg.combat.StartBetween) then
			rpg.combat.StartBetween(client, targetEnt)
		end

		return true
	end

	if (actionId == "stabilize") then
		if (!IsValid(targetEnt) or !targetEnt:IsPlayer() or targetEnt == client) then
			client:Notify("Aim at a dying or unconscious ally.")
			return false
		end

		local tChar = targetEnt:GetCharacter()
		local dying = tChar and (tonumber(tChar:GetData(rpg.DATA_DYING, 0)) or 0) or 0
		local pureUnconscious = targetEnt:GetNWBool("ixSf2eKnockedOut", false) and dying <= 0
			and !targetEnt:GetNWBool("ixSf2eDeathChoice", false)

		if (dying <= 0 and !pureUnconscious) then
			client:Notify("Aim at a dying or unconscious ally.")
			return false
		end

		if (pureUnconscious) then
			rpg.WakeFromUnconscious(targetEnt, nil, "stabilize")
		elseif (tChar) then
			tChar:SetData(rpg.DATA_DYING, math.max(0, dying - 1))

			if ((tonumber(tChar:GetData(rpg.DATA_DYING, 0)) or 0) <= 0) then
				local wounded = (tonumber(tChar:GetData(rpg.DATA_WOUNDED, 0)) or 0) + 1
				tChar:SetData(rpg.DATA_WOUNDED, wounded)
				rpg.ConvertDyingToUnconscious(targetEnt, nil)
			end
		end

		partyNotify(client, string.format("%s Stabilizes %s.", client:Name(), targetEnt:Name()))
		return true
	end

	if (actionId == "aid") then
		if (!IsValid(targetEnt) or !targetEnt:IsPlayer() or targetEnt == client) then
			client:Notify("Aim at an ally.")
			return false
		end

		if (targetEnt:GetNWBool("ixSf2eInCombat", false)) then
			client:Notify("They're already in combat — Aid them there.")
			return false
		end

		if (rpg.GrantAid) then
			rpg.GrantAid(targetEnt, client:Name(), rpg.OOC_AID_SECONDS)
		end

		targetEnt:Notify(client:Name() .. " is aiding you for " .. rpg.OOC_AID_SECONDS .. " seconds.")
		partyNotify(client, string.format("%s readies Aid for %s.", client:Name(), targetEnt:Name()))
		return true
	end

	if (actionId == "seek") then
		local mod = char and rpg.GetPerceptionModifier and rpg.GetPerceptionModifier(char) or 0
		local roll = math.random(1, 20)
		local total = roll + mod
		local dc = 15
		local degree = rpg.DegreeOfSuccess(roll, total, dc)

		if (rpg.AnnounceCheckResult) then
			rpg.AnnounceCheckResult(client, "Seek", roll, total, dc, degree)
		end

		local found = {}
		local rangeSqr = 2048 * 2048

		if (degree >= 2) then
			for _, ply in ipairs(player.GetAll()) do
				local hid = ply._sf2eHiddenOoc

				if (ply != client and istable(hid) and (hid.expiry or 0) > CurTime()
					and ply:GetPos():DistToSqr(client:GetPos()) <= rangeSqr) then
					ply._sf2eHiddenOoc = nil
					ply:SetNWBool("ixSf2eHiddenOoc", false)
					found[#found + 1] = ply
					ply:Notify(client:Name() .. " found you.")
				end
			end
		end

		if (#found > 0) then
			local names = {}

			for _, ply in ipairs(found) do
				names[#names + 1] = ply:Name()
			end

			partyNotify(client, string.format("%s Seeks and finds %s.", client:Name(), table.concat(names, ", ")))
		else
			partyNotify(client, string.format("%s Seeks and finds nothing.", client:Name()))
		end

		return true
	end

	if (actionId == "hide") then
		local mod = char and rpg.GetSkillModifier and rpg.GetSkillModifier(char, "stealth") or 0
		local roll = math.random(1, 20)
		local total = roll + mod
		local dc = 15
		local degree = rpg.DegreeOfSuccess(roll, total, dc)

		if (rpg.AnnounceCheckResult) then
			rpg.AnnounceCheckResult(client, "Hide", roll, total, dc, degree)
		end

		if (degree >= 2) then
			client._sf2eHiddenOoc = {expiry = CurTime() + rpg.OOC_HIDDEN_SECONDS, total = total}
			client:SetNWBool("ixSf2eHiddenOoc", true)
			partyNotify(client, string.format("%s Hides (Stealth %d vs DC %d).", client:Name(), total, dc))
		else
			partyNotify(client, string.format("%s fails to Hide (Stealth %d vs DC %d).", client:Name(), total, dc))
		end

		return true
	end

	if (actionId == "parry") then
		local char = client:GetCharacter()
		local parryWeapon = rpg.GetEquippedWeaponItem and rpg.GetEquippedWeaponItem(client) or nil

		if (!parryWeapon and rpg.GetUnarmedWeaponItem) then
			parryWeapon = rpg.GetUnarmedWeaponItem(char)
		end

		if (!(rpg.CanParryWith and rpg.CanParryWith(parryWeapon, char))) then
			client:Notify("You need a Parry weapon (trained+) or Inorganic fists to Parry.")
			return false
		end

		client._sf2eShieldOoc = {
			expiry = CurTime() + rpg.OOC_SHIELD_SECONDS,
			acBonus = 1,
			hardness = 0,
			parry = true
		}
		client:SetNWBool("ixSf2eShieldRaised", true)
		partyNotify(client, string.format("%s Parries (+1 AC for %d seconds).",
			client:Name(), rpg.OOC_SHIELD_SECONDS))
		return true
	end

	if (actionId == "raise_shield") then
		local shieldItem = rpg.GetEquippedShieldItem and rpg.GetEquippedShieldItem(client) or nil

		if (!shieldItem) then
			client:Notify("You need an equipped shield to Raise a Shield.")
			return false
		end

		local acBonus = tonumber(shieldItem.sfAcBonus or shieldItem.sfShieldBonus) or 2
		local hardness = tonumber(shieldItem.sfHardness) or 5

		client._sf2eShieldOoc = {
			expiry = CurTime() + rpg.OOC_SHIELD_SECONDS,
			acBonus = acBonus,
			hardness = hardness
		}
		client:SetNWBool("ixSf2eShieldRaised", true)
		partyNotify(client, string.format("%s raises their shield (+%d AC for %d seconds).",
			client:Name(), acBonus, rpg.OOC_SHIELD_SECONDS))
		return true
	end

	return false
end

net.Receive("ixSf2eOocAction", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local actionId = net.ReadString()
	local targetIdx = net.ReadUInt(16)
	local extraId = net.ReadString()

	rpg.ooc.TryAction(client, actionId, Entity(targetIdx), extraId)
end)

-- Expire timed OOC states (Aid notify, hidden, raised shield) and stale
-- strike-consent requests.
timer.Create("ixSf2eOocStateSweep", 1, 0, function()
	local now = CurTime()

	for _, ply in ipairs(player.GetAll()) do
		if (!IsValid(ply)) then
			continue
		end

		local aid = ply._sf2eAid

		if (istable(aid) and now >= (aid.expires or 0)) then
			ply._sf2eAid = nil
			ply:Notify("The Aid from " .. tostring(aid.by or "?") .. " has expired.")
		end

		local hid = ply._sf2eHiddenOoc

		if (istable(hid) and now >= (hid.expiry or 0)) then
			ply._sf2eHiddenOoc = nil
			ply:SetNWBool("ixSf2eHiddenOoc", false)
		end

		local sh = ply._sf2eShieldOoc

		if (istable(sh) and now >= (sh.expiry or 0)) then
			ply._sf2eShieldOoc = nil
			ply:SetNWBool("ixSf2eShieldRaised", false)
		end

		local req = ply._sf2eOocStrikeReq

		if (istable(req) and now - (req.at or 0) > OOC_STRIKE_REQ_TTL) then
			ply._sf2eOocStrikeReq = nil

			if (IsValid(req.from) and req.from:IsPlayer()) then
				req.from:Notify("Your strike request to " .. ply:Name() .. " expired.")
			end
		end
	end
end)
