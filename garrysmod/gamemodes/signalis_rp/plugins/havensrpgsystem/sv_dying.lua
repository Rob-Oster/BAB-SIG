if (!SERVER) then return end

local PLUGIN = PLUGIN
local rpg = ix.haven.rpg

-- Inventory Transfer failures during Kill→Spawn conversion spam Helix notAllowed.
-- Swallow only those two phrases while HoldDying is set.
do
	local meta = FindMetaTable("Player")
	local oldNotifyLocalized = meta.NotifyLocalized

	function meta:NotifyLocalized(key, ...)
		if (self.ixSf2eHoldDying) then
			local phrase = isstring(key) and key:gsub("^@", "") or key

			if (phrase == "notAllowed" or phrase == "noPerm") then
				return
			end
		end

		return oldNotifyLocalized(self, key, ...)
	end
end

--- SF2e falling: bludgeoning equal to half the distance fallen, in feet.
--- No damage at 5 feet or less. Speed is the impact velocity in Hammer units.
function rpg.ComputeFallDamage(speed)
	speed = math.abs(tonumber(speed) or 0)

	if (speed <= 0) then
		return 0
	end

	local gravity = 600
	local cv = GetConVar("sv_gravity")

	if (cv) then
		gravity = tonumber(cv:GetFloat()) or gravity
	end

	if (gravity < 1) then
		gravity = 600
	end

	local unitsPerFoot = (rpg.UNITS_PER_FOOT or 12)
	local feet = (speed * speed) / (2 * gravity) / unitsPerFoot

	if (feet <= 5) then
		return 0
	end

	return math.floor(feet * 0.5)
end

--- One blow equal to or greater than double maximum HP kills outright.
function rpg.IsMassiveDamage(char, damage)
	damage = math.floor(tonumber(damage) or 0)

	if (damage <= 0 or !char or !rpg.GetMaxHitPoints) then
		return false
	end

	local maxHp = math.max(1, math.floor(tonumber(rpg.GetMaxHitPoints(char)) or 1))

	return damage >= (maxHp * 2)
end

local function queueOocDown(target, damage)
	target.ixSf2eOocDownAmount = math.max(tonumber(target.ixSf2eOocDownAmount) or 0, math.floor(damage))

	if (target.ixSf2eOocDownQueued) then
		return
	end

	target.ixSf2eOocDownQueued = true

	timer.Simple(0, function()
		if (!IsValid(target) or target.ixSf2eAllowHelixDeath) then
			return
		end

		local amount = tonumber(target.ixSf2eOocDownAmount) or 0

		target.ixSf2eOocDownQueued = nil
		target.ixSf2eOocDownAmount = nil

		if (target:GetNWBool("ixSf2eDeathChoice", false)) then
			return
		end

		local char = target:GetCharacter()

		if (char and rpg.IsMassiveDamage(char, amount)) then
			if (rpg.AnnounceNotice) then
				rpg.AnnounceNotice(target, target:Name() .. " takes massive damage and dies outright.")
			end

			if (rpg.EnterDeathChoice) then
				rpg.EnterDeathChoice(target, nil)
			end

			return
		end

		if (rpg.ApplyDying) then
			rpg.ApplyDying(target, nil)
		end
	end)
end

--- Force Award character hardness reduces FPS damage outside combat.
hook.Add("EntityTakeDamage", "ixSf2eCharacterHardness", function(target, dmg)
	if (!IsValid(target) or !target:IsPlayer() or !dmg) then
		return
	end

	if (target:GetNWBool("ixSf2eInCombat", false)) then
		return
	end

	local char = target:GetCharacter()
	local hardness = char and rpg.GetCharacterHardness and rpg.GetCharacterHardness(char) or 0

	if (hardness <= 0) then
		return
	end

	local amount = tonumber(dmg:GetDamage()) or 0

	if (amount <= 0) then
		return
	end

	dmg:SetDamage(math.max(0, amount - hardness))
end)

--- Keep Helix's death path for an intentional respawn only.
--- A blow that would drop someone to 0 HP outside combat becomes SF2e dying instead.
hook.Add("EntityTakeDamage", "ixSf2eOocDying", function(target, dmg)
	if (!IsValid(target) or !target:IsPlayer() or !dmg) then
		return
	end

	if (target.ixSf2eAllowHelixDeath) then
		return
	end

	if (target:GetNWBool("ixSf2eInCombat", false)) then
		dmg:SetDamage(0)
		return true
	end

	if (target:GetNWBool("ixSf2eKnockedOut", false) or target:GetNWBool("ixSf2eDeathChoice", false)) then
		dmg:SetDamage(0)
		return true
	end

	local amount = math.floor(tonumber(dmg:GetDamage()) or 0)

	if (amount <= 0) then
		return
	end

	if (target:Health() - amount > 0) then
		return
	end

	dmg:SetDamage(0)
	queueOocDown(target, amount)

	return true
end)

-- While knocked out (dying), do not take further FPS damage or re-enter ApplyDying.
hook.Add("EntityTakeDamage", "ixSf2eKnockoutProtect", function(target, dmg)
	if (!IsValid(target) or !target:IsPlayer()) then
		return
	end

	if (target.ixSf2eAllowHelixDeath) then
		return
	end

	if (target:GetNWBool("ixSf2eKnockedOut", false)) then
		dmg:SetDamage(0)
		return true
	end
end)

-- Block Helix death path unless we explicitly allow it (dying track maxed).
hook.Add("CanPlayerSuicide", "ixSf2eKnockout", function(client)
	if (IsValid(client) and client:GetNWBool("ixSf2eKnockedOut", false) and !client.ixSf2eAllowHelixDeath) then
		return false
	end
end)

local function reassertDyingPose(client, delay)
	timer.Simple(delay, function()
		if (!IsValid(client) or client.ixSf2eAllowHelixDeath) then
			return
		end

		if (!client:GetNWBool("ixSf2eKnockedOut", false) and !client:GetNWBool("ixSf2eDeathChoice", false)) then
			return
		end

		if (client:GetNWBool("ixSf2eGmDyingMove", false) or !client:Alive()) then
			return
		end

		if (rpg.PoseDying) then
			rpg.PoseDying(client)
		end
	end)
end

-- Helix CharacterPreSave writes Alive() and Health() — while Dead/Dying that is 0 and
-- poisons the next loadout. Clear it after Helix finishes the save.
function PLUGIN:CharacterPreSave(character)
	local client = character and character:GetPlayer()

	if (!IsValid(client)) then
		return
	end

	if (!client:GetNWBool("ixSf2eKnockedOut", false) and !client:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	timer.Simple(0, function()
		if (character) then
			character:SetData("health", nil)
		end
	end)
end

--- PLUGIN methods run in Helix HOOKS_CACHE before hook.Add (ixStripClip) and GM.
--- Returning a value skips Helix ragdoll / death screen / auto-respawn.
function PLUGIN:DoPlayerDeath(client)
	if (!IsValid(client)) then
		return
	end

	if (client.ixSf2eAllowHelixDeath) then
		client:SetNWBool("ixSf2eKnockedOut", false)
		return
	end

	return true
end

function PLUGIN:PlayerDeath(client)
	if (!IsValid(client)) then
		return
	end

	if (client.ixSf2eAllowHelixDeath) then
		client.ixSf2eAllowHelixDeath = nil
		client.ixSf2eSkipDeathSound = true

		local char = client:GetCharacter()

		if (char) then
			char:SetData("health", nil)
			char:SetData(rpg.DATA_DYING, 0)
			char:SetData(rpg.DATA_WOUNDED, 0)
			rpg.SetPersistedCondition(char, "dead", false)
			rpg.SetPersistedCondition(char, "prone", false)
			rpg.SyncConditionsToCharacter(client)
		end

		client:SetNWBool("ixSf2eProne", false)

		-- Helix DoPlayerDeath already queued "@respawning"; replace it with our status line.
		timer.Simple(0, function()
			if (IsValid(client)) then
				client:SetAction(false)
			end
		end)

		return
	end

	-- Any unauthorized Kill (ULX slay, FPS death, warmth, etc.) becomes SF2e dying.
	client.ixSf2eHoldDying = true

	local pos = client:GetPos()
	local ang = client:EyeAngles()
	local char = client:GetCharacter()
	local alreadyDying = client:GetNWBool("ixSf2eKnockedOut", false)
		or client:GetNWBool("ixSf2eDeathChoice", false)
		or (char and (tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0) > 0)

	timer.Simple(0, function()
		if (!IsValid(client) or client.ixSf2eAllowHelixDeath) then
			client.ixSf2eHoldDying = nil
			return
		end

		client:SetNetVar("deathTime", nil)
		client:SetNetVar("deathStartTime", nil)
		client:SetAction(false)

		net.Start("ixSf2eCancelHelixDeath")
		net.Send(client)

		if (!client:Alive()) then
			client:SetNWBool("ixSf2eKnockedOut", true)
			client:Spawn()
			client:SetPos(pos)
			client:SetEyeAngles(ang)
		end

		client:SetHealth(0)
		client:SetNWBool("ixSf2eKnockedOut", true)

		if (client:GetNWBool("ixSf2eDeathChoice", false)) then
			if (rpg.PoseDying) then
				rpg.PoseDying(client)
			end
		elseif (alreadyDying) then
			-- Already on the dying track; do not bump dying again from the engine Kill.
			if (rpg.PoseDying) then
				rpg.PoseDying(client)
			end
		elseif (rpg.ApplyDying) then
			rpg.ApplyDying(client, nil)
		end

		-- Loadout / SetModel clear ForceSequence; re-assert after spawn settles.
		reassertDyingPose(client, 0.05)
		reassertDyingPose(client, 0.25)
		reassertDyingPose(client, 0.6)

		client.ixSf2eHoldDying = nil
	end)

	return true
end

-- hook.Add so we do not overwrite PLUGIN:PostPlayerLoadout in sh_plugin.lua.
hook.Add("PostPlayerLoadout", "ixSf2eDyingPoseAfterLoadout", function(client)
	if (!IsValid(client)) then
		return
	end

	if (client.ixSf2eHoldDying or client:GetNWBool("ixSf2eKnockedOut", false) or client:GetNWBool("ixSf2eDeathChoice", false)) then
		client:SetHealth(0)
		reassertDyingPose(client, 0)
		reassertDyingPose(client, 0.2)
	end
end)

-- Admin SetHealth(0) without Kill, and any other path that leaves a living player at 0 HP.
hook.Add("PlayerTick", "ixSf2eZeroHpToDying", function(ply)
	if (!IsValid(ply) or !ply:Alive() or !ply:GetCharacter()) then
		return
	end

	if (ply.ixSf2eAllowHelixDeath or ply.ixSf2eHoldDying or ply.ixSf2eOocDownQueued) then
		return
	end

	-- Fresh Respawn: loadout can briefly leave HP at the saved 0 before stats refresh.
	if ((ply.ixSf2eRespawnGrace or 0) > CurTime()) then
		return
	end

	if (ply:GetNWBool("ixSf2eKnockedOut", false) or ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	if (ply:GetNWBool("ixSf2eInCombat", false)) then
		return
	end

	if (ply:Health() > 0) then
		return
	end

	if (rpg.ApplyDying) then
		rpg.ApplyDying(ply, nil)
	end
end)

hook.Add("PlayerSpawn", "ixSf2eDyingSpawnClear", function(client)
	if (!IsValid(client)) then
		return
	end

	-- Spawning back into the dying track (engine Kill undo). Keep knockout.
	if (client.ixSf2eHoldDying or client:GetNWBool("ixSf2eKnockedOut", false) or client:GetNWBool("ixSf2eDeathChoice", false)) then
		timer.Simple(0, function()
			if (!IsValid(client)) then
				return
			end

			if (client.ixSf2eHoldDying or client:GetNWBool("ixSf2eKnockedOut", false) or client:GetNWBool("ixSf2eDeathChoice", false)) then
				client:SetHealth(0)

				if (rpg.PoseDying and !client:GetNWBool("ixSf2eGmDyingMove", false)) then
					rpg.PoseDying(client)
				end
			end
		end)

		return
	end

	timer.Simple(0, function()
		if (!IsValid(client)) then
			return
		end

		client:SetNWBool("ixSf2eShowDeathStatus", false)
		client:SetNWBool("ixSf2ePermadeathEnding", false)
		client.ixSf2ePermadeathEnding = nil

		local char = client:GetCharacter()

		if (!char) then
			return
		end

		-- Respawn from Dead phase: wipe dying/wounded and restore HP.
		-- Helix loadout reuses character health data — while Dead that was often 0, which
		-- immediately re-fired ApplyDying / death saves after clicking Respawn.
		if (client.ixSf2eClearWoundedOnSpawn) then
			client.ixSf2eClearWoundedOnSpawn = nil
			char:SetData(rpg.DATA_DYING, 0)
			char:SetData(rpg.DATA_WOUNDED, 0)
			char:SetData("health", nil)

			local maxHp = (rpg.GetMaxHitPoints and rpg.GetMaxHitPoints(char))
				or client:GetMaxHealth()
				or 100

			maxHp = math.max(1, math.floor(tonumber(maxHp) or 100))
			client:SetMaxHealth(maxHp)
			client:SetHealth(maxHp)
			client.ixSf2eRespawnGrace = CurTime() + 2
		end

		-- Stale dying flags after a real respawn: clear so UI cannot soft-lock.
		if (!client:GetNWBool("ixSf2eKnockedOut", false) and !client:GetNWBool("ixSf2eDeathChoice", false)
			and (tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0) > 0) then
			if (client:Alive() and client:Health() > 0) then
				char:SetData(rpg.DATA_DYING, 0)
			end
		end
	end)
end)

-- Catch dying values that passed the limit without opening the death choice.
hook.Add("PlayerTick", "ixSf2eDyingFatalCheck", function(ply)
	if (!IsValid(ply) or ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	if (!ply:GetNWBool("ixSf2eKnockedOut", false)) then
		return
	end

	if (rpg.TryEnterDeathFromDying) then
		rpg.TryEnterDeathFromDying(ply, nil)
	end
end)

-- Healing to 1+ HP clears dying / unconscious.
-- Spawn/loadout can briefly restore HP while we are converting a Kill into dying; never
-- treat that as a real heal.
hook.Add("PlayerTick", "ixSf2eDyingHealClear", function(ply)
	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eKnockedOut", false)) then
		return
	end

	if (ply:Health() < 1) then
		return
	end

	if (ply.ixSf2eHoldDying or ply.ixSf2eOocDownQueued or ply:GetNWBool("ixSf2eDeathChoice", false)) then
		ply:SetHealth(0)
		return
	end

	if (ply:GetNWBool("ixSf2eGmDyingMove", false)) then
		return
	end

	local char = ply:GetCharacter()
	local dying = char and (tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0) or 0
	local enc, combatant = rpg.combat.FindForEntity(ply)

	if (dying > 0 and char) then
		local wounded = (tonumber(char:GetData(rpg.DATA_WOUNDED, 0)) or 0) + 1

		char:SetData(rpg.DATA_WOUNDED, wounded)
		char:SetData(rpg.DATA_DYING, 0)

		if (rpg.AnnounceNotice) then
			rpg.AnnounceNotice(ply, ply:Name() .. " is no longer dying. Wounded " .. wounded .. ".")
		end
	elseif (dying <= 0 and rpg.WakeFromUnconscious) then
		-- Nonlethal KO: heal restores HP and ends the wake timer.
		rpg.WakeFromUnconscious(ply, combatant, "heal")

		return
	end

	ply:SetNWBool("ixSf2eKnockedOut", false)

	if (combatant) then
		rpg.ClearKnockout(ply, combatant)

		if (enc and rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	else
		if (rpg.ClearUnconsciousTimer) then
			rpg.ClearUnconsciousTimer(ply, nil)
		end

		if (rpg.ClearDyingPose) then
			rpg.ClearDyingPose(ply)
		end
	end
end)

-- OOC / outside live combat: wake timer drains in real seconds.
-- Live combat uses one SECONDS_PER_ROUND tick at the start of each unconscious turn instead.
local nextUnconsciousTick = 0

hook.Add("Think", "ixSf2eUnconsciousRealtime", function()
	local now = CurTime()

	if (now < nextUnconsciousTick) then
		return
	end

	nextUnconsciousTick = now + 0.5

	if (!rpg.TickUnconsciousRemain or !rpg.IsPureUnconscious) then
		return
	end

	for _, ply in ipairs(player.GetAll()) do
		if (!IsValid(ply) or !rpg.IsPureUnconscious(ply)) then
			continue
		end

		local enc, combatant = rpg.combat.FindForEntity(ply)

		if (enc and enc.started == true and enc.status != rpg.COMBAT_STATUS.ENDED) then
			local row = enc.combatants and enc.combatants[ply:EntIndex()]

			if (row and row.left != true) then
				continue
			end
		end

		local last = tonumber(ply.ixSf2eUnconsciousLastTick) or now
		local delta = math.Clamp(now - last, 0, 2)

		ply.ixSf2eUnconsciousLastTick = now

		if (delta > 0) then
			rpg.TickUnconsciousRemain(ply, combatant, delta)
		end
	end
end)

hook.Add("PlayerLoadedCharacter", "ixSf2eUnconsciousRemainSync", function(client, character)
	if (!IsValid(client) or !character or !rpg.DATA_UNCONSCIOUS_REMAIN) then
		return
	end

	local remain = math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0))
	client:SetNWFloat("ixSf2eUnconsciousRemain", remain)
	client.ixSf2eUnconsciousLastTick = CurTime()
end)

util.AddNetworkString("ixSf2eDeathChoice")
util.AddNetworkString("ixSf2eOocDeathSave")
util.AddNetworkString("ixSf2eCancelHelixDeath")

--- Dying max is 4, plus Diehard and similar. Doomed lowers the threshold.
function rpg.GetMaxDying(char)
	local maxDying = 4
	local feats = rpg.GetFeatList and rpg.GetFeatList(char) or {}

	if (!istable(feats)) then
		return maxDying
	end

	local list = rpg.feats and rpg.feats.list

	for _, featId in ipairs(feats) do
		local feat = list and list[featId]

		if (feat and feat.dyingMaxBonus) then
			maxDying = maxDying + (tonumber(feat.dyingMaxBonus) or 0)
		end
	end

	return math.max(1, math.floor(maxDying))
end

function rpg.IsDyingFatal(char, dyingValue)
	dyingValue = math.max(0, math.floor(tonumber(dyingValue) or 0))

	if (dyingValue <= 0) then
		return false
	end

	local doomed = 0

	if (char and char.GetData and rpg.DATA_DOOMED) then
		doomed = math.max(0, math.floor(tonumber(char:GetData(rpg.DATA_DOOMED, 0)) or 0))
	end

	return (dyingValue + doomed) >= rpg.GetMaxDying(char)
end

--- If dying has already passed the limit, open Respawn / Permadeath.
function rpg.TryEnterDeathFromDying(ply, combatant)
	if (!IsValid(ply) or !ply:IsPlayer() or ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return false
	end

	local char = ply:GetCharacter()

	if (!char) then
		return false
	end

	local dying = math.max(0, math.floor(tonumber(char:GetData(rpg.DATA_DYING, 0)) or 0))

	if (dying <= 0 and combatant) then
		dying = math.max(0, math.floor(tonumber(combatant.dying) or 0))
	end

	if (!rpg.IsDyingFatal(char, dying)) then
		return false
	end

	if (!combatant and rpg.combat and rpg.combat.FindForEntity) then
		combatant = select(2, rpg.combat.FindForEntity(ply))
	end

	rpg.EnterDeathChoice(ply, combatant)

	return true
end


--- Dying / death-choice: play laying_down. No ragdoll until Respawn / Permadeath.
--- Pose is enforced every frame via PLUGIN:CalcMainActivity in libs/sh_dying_pose.lua.
function rpg.PoseDying(ply)
	if (!IsValid(ply) or !ply:IsPlayer() or !ply:Alive()) then
		return
	end

	if (ply:GetNWBool("ixSf2eGmDyingMove", false)) then
		return
	end

	-- Never use fallover ragdoll here; that is only for Helix death after they choose.
	if (IsValid(ply.ixRagdoll) and ply.SetRagdolled) then
		ply.ixRagdoll.ixIgnoreDelete = true
		ply:SetRagdolled(false)
	end

	ply:SetLocalVar("blur", 25)
	ply.ixSf2eDyingPosed = true
	ply.ixSf2eDyingRagdoll = nil
	ply:SetMoveType(MOVETYPE_NONE)
	ply:SetNoDraw(false)
	ply:SetNotSolid(false)
	ply:SetVelocity(vector_origin)
	ply:SetLocalVelocity(vector_origin)

	-- Do NOT set actEnterAngle: Helix thirdperson refuses to run while it is set,
	-- which left people in first-person eye cams on a standing hull (mouth cam).
	ply:SetNetVar("actEnterAngle", nil)
	ply.ixUntimedSequence = nil

	if (rpg.ApplyDyingViewOffset) then
		rpg.ApplyDyingViewOffset(ply)
	end

	-- Always re-resolve; older builds cached wrong names (dying/sit/slump) on ixSf2eDyingSeq.
	ply:SetNWString("ixSf2eDyingSeq", "")

	local sequence = rpg.FindLyingSequence and rpg.FindLyingSequence(ply) or nil

	if (sequence and rpg.IsLyingSequenceName and !rpg.IsLyingSequenceName(sequence)) then
		sequence = nil
	end

	if (sequence) then
		ply:SetNWString("ixSf2eDyingSeq", sequence)
	end

	if (sequence and ply.ForceSequence) then
		timer.Remove("ixSeq" .. ply:EntIndex())
		-- time 0 = hold until LeaveSequence. CalcMainActivity still re-asserts by name.
		ply:ForceSequence(sequence, nil, 0, false)

		local seqId = ply:LookupSequence(sequence)

		if (seqId and seqId > 0) then
			ply:SetNetVar("forcedSequence", seqId)
			ply:SetCycle(0)
			ply:SetPlaybackRate(1)
		end
	else
		ply:SetNetVar("forcedSequence", nil)
	end
end

function rpg.ClearDyingPose(ply)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	ply:SetLocalVar("blur", nil)
	ply.ixUntimedSequence = nil
	ply:SetNetVar("actEnterAngle", nil)
	ply:SetNWString("ixSf2eDyingSeq", "")

	if (rpg.ClearDyingViewOffset) then
		rpg.ClearDyingViewOffset(ply)
	end

	if (ply.ixSf2eDyingPosed and ply.LeaveSequence) then
		ply:LeaveSequence()
	elseif (ply.LeaveSequence and ply:GetNetVar("forcedSequence")) then
		ply:LeaveSequence()
	else
		ply:SetNetVar("forcedSequence", nil)
	end

	-- Only clear a leftover fallover ragdoll from older builds; never create one here.
	if (IsValid(ply.ixRagdoll) and ply.ixSf2eDyingRagdoll and ply.SetRagdolled) then
		ply.ixRagdoll.ixIgnoreDelete = nil
		ply:SetRagdolled(false)
	end

	ply.ixSf2eDyingPosed = nil
	ply.ixSf2eDyingRagdoll = nil

	if (ply:GetMoveType() == MOVETYPE_NONE) then
		ply:SetMoveType(MOVETYPE_WALK)
	end

	ply:SetNoDraw(false)
	ply:SetNotSolid(false)
end

--- Dying track is maxed. Leave the fight, keep them able to type, and wait for Respawn or Permadeath.
function rpg.EnterDeathChoice(ply, combatant, skipEmbrace)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	local char = ply:GetCharacter()

	-- Already dead. A later hit must not leave a new dying value behind.
	if (ply:GetNWBool("ixSf2eDeathChoice", false)) then
		if (char) then
			char:SetData(rpg.DATA_DYING, 0)
		end

		if (combatant) then
			combatant.dying = 0
			combatant.downed = true
			combatant.left = true
		end

		return
	end

	-- Selfless Embrace: an ally's reaction can pull them back from death.
	if (!skipEmbrace and rpg.OfferSelflessEmbrace and rpg.OfferSelflessEmbrace(ply, combatant)) then
		return
	end

	if (char) then
		-- Dying track is over. Do not carry dying into Dead; Wounded is cleared on Respawn.
		char:SetData(rpg.DATA_DYING, 0)
		rpg.SetPersistedCondition(char, "dead", true)
	end

	if (rpg.ClearUnconsciousTimer) then
		rpg.ClearUnconsciousTimer(ply, combatant)
	end

	if (combatant) then
		combatant.downed = true
		combatant.hp = 0
		combatant.dying = 0
		combatant.left = true
		rpg.RemoveCondition(combatant, "dying")
		rpg.RemoveCondition(combatant, "unconscious")
	end

	ply:SetNWBool("ixSf2eDeathChoice", true)
	ply:SetNWBool("ixSf2eKnockedOut", true)
	ply:SetHealth(0)

	local enc = rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(ply))
	local wasCurrent = enc and combatant and rpg.combat.Current(enc) == combatant

	if (enc and rpg.combat.RemoveCombatant) then
		rpg.combat.RemoveCombatant(enc, ply, false)
		rpg.combat.BroadcastMsg(enc, function(viewer)
			local name = "Someone"

			if (combatant and rpg.combat.GetDisplayName) then
				name = rpg.combat.GetDisplayName(combatant, viewer)
			end

			return tostring(name) .. " has died."
		end)

		if (rpg.combat.RefreshOrder) then
			rpg.combat.RefreshOrder(enc)
		end

		if (rpg.combat.ShouldEnd and rpg.combat.ShouldEnd(enc)) then
			rpg.combat.AwardAndEnd(enc)
		elseif (wasCurrent and rpg.combat.ActivateTurn) then
			rpg.combat.ActivateTurn(enc)
		elseif (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	end

	rpg.PoseDying(ply)
	reassertDyingPose(ply, 0.15)
	reassertDyingPose(ply, 0.5)

	-- Scream on Dead phase entry, not when they later hit Respawn.
	if (Schema and Schema.PlayPlayerDeathSound) then
		Schema:PlayPlayerDeathSound(ply)
	end

	ply:Notify("You have died. Choose Respawn or Permadeath.")
end

local function chooseRespawn(ply)
	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	local char = ply:GetCharacter()

	-- Respawn is a clean slate: leftover Wounded was making the next down instant-Dead
	-- because ApplyDying seeds dying as bump + wounded. Also clear saved Helix HP so
	-- loadout does not restore the 0 we held while Dead (that re-opened death saves).
	if (char) then
		char:SetData(rpg.DATA_DYING, 0)
		char:SetData(rpg.DATA_WOUNDED, 0)
		char:SetData("health", nil)
		rpg.SetPersistedCondition(char, "dead", false)
		rpg.SetPersistedCondition(char, "prone", false)
		rpg.SyncConditionsToCharacter(ply)
	end

	ply:SetNWBool("ixSf2eDeathChoice", false)
	ply:SetNWBool("ixSf2eKnockedOut", false)
	ply:SetNWBool("ixSf2eProne", false)
	ply:SetNWBool("ixSf2ePermadeathEnding", false)
	ply:SetNWBool("ixSf2eShowDeathStatus", true)
	rpg.ClearDyingPose(ply)
	ply.ixSf2eSkipDeathSound = true
	ply.ixSf2eClearWoundedOnSpawn = true
	ply.ixSf2ePermadeathEnding = nil
	ply.ixSf2eRespawnGrace = CurTime() + 3
	-- Helix death ragdoll + death screen only after they choose Respawn.
	ply.ixSf2eAllowHelixDeath = true
	ply:Kill()
end

local function choosePermadeath(ply)
	if (!IsValid(ply) or !ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	local char = ply:GetCharacter()

	if (!char) then
		return
	end

	char:SetData(rpg.DATA_DYING, 0)
	char:SetData(rpg.DATA_WOUNDED, 0)
	char:SetData("health", nil)
	char:SetData("banned", true)
	rpg.SetPersistedCondition(char, "dead", false)
	rpg.SyncConditionsToCharacter(ply)
	char:Save()

	ply:SetNWBool("ixSf2eDeathChoice", false)
	ply:SetNWBool("ixSf2eKnockedOut", false)
	ply:SetNWBool("ixSf2ePermadeathEnding", true)
	ply:SetNWBool("ixSf2eShowDeathStatus", true)
	rpg.ClearDyingPose(ply)
	ply.ixSf2eSkipDeathSound = true
	ply.ixSf2ePermadeathEnding = true
	-- Same Helix death path as Respawn: corpse, death screen, then kick after spawnTime.
	ply.ixSf2eAllowHelixDeath = true
	ply:Kill()
end

--- Permadeath: keep them dead for Helix spawnTime (death screen), then kick the character.
function PLUGIN:PlayerDeathThink(client)
	if (!IsValid(client) or !client.ixSf2ePermadeathEnding) then
		return
	end

	local deathTime = client:GetNetVar("deathTime")

	if (deathTime and deathTime <= CurTime()) then
		client.ixSf2ePermadeathEnding = nil
		client:SetNWBool("ixSf2ePermadeathEnding", false)
		client:SetNWBool("ixSf2eShowDeathStatus", false)

		local char = client:GetCharacter()

		if (char) then
			char:Kick()
		else
			client:Kick("Your story has come to an end.")
		end
	end

	return false
end

net.Receive("ixSf2eOocDeathSave", function(_, client)
	if (!IsValid(client) or !client:GetCharacter()) then
		return
	end

	if (client:GetNWBool("ixSf2eInCombat", false) or client:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	if (!client:GetNWBool("ixSf2eKnockedOut", false)) then
		return
	end

	local dying = tonumber(client:GetCharacter():GetData(rpg.DATA_DYING, 0)) or 0

	if (dying <= 0) then
		return
	end

	if ((client.ixSf2eOocSaveAt or 0) > CurTime()) then
		return
	end

	client.ixSf2eOocSaveAt = CurTime() + 0.4

	local stub = {
		entIndex = client:EntIndex(),
		downed = true,
		conditions = {},
		hp = 0,
		dying = dying
	}

	if (rpg.combat and rpg.combat.TryDyingRecovery) then
		rpg.combat.TryDyingRecovery({combatants = {[client:EntIndex()] = stub}}, stub)
	end
end)

net.Receive("ixSf2eDeathChoice", function(_, client)
	if (!IsValid(client) or !client:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	local choice = net.ReadString()

	if (choice == "respawn") then
		chooseRespawn(client)
	elseif (choice == "permadeath") then
		choosePermadeath(client)
	end
end)

hook.Add("StartCommand", "ixSf2eDyingFreeze", function(ply, cmd)
	if (!IsValid(ply)) then
		return
	end

	if (!ply:GetNWBool("ixSf2eKnockedOut", false) and !ply:GetNWBool("ixSf2eDeathChoice", false)) then
		return
	end

	if (ply:GetNWBool("ixSf2eGmDyingMove", false)) then
		return
	end

	cmd:ClearMovement()
	cmd:ClearButtons()
	cmd:RemoveKey(IN_JUMP)
	cmd:RemoveKey(IN_DUCK)
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)

	if (ply:GetVelocity():LengthSqr() > 1) then
		ply:SetVelocity(vector_origin)
		ply:SetLocalVelocity(vector_origin)
	end

	if (ply:GetMoveType() != MOVETYPE_NONE) then
		ply:SetMoveType(MOVETYPE_NONE)
	end
end)

timer.Create("ixSf2eDyingPose", 1, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		if (!ply:GetNWBool("ixSf2eKnockedOut", false) and !ply:GetNWBool("ixSf2eDeathChoice", false)) then
			continue
		end

		if (ply:GetNWBool("ixSf2eGmDyingMove", false) or !ply:Alive()) then
			continue
		end

		if ((tonumber(ply:GetLocalVar("blur", 0)) or 0) < 20) then
			ply:SetLocalVar("blur", 25)
		end

		if (rpg.ApplyDyingViewOffset) then
			rpg.ApplyDyingViewOffset(ply)
		end

		-- Re-apply whenever the forced sequence / name dropped (loadout / SetModel / LeaveSequence).
		local seqName = ply:GetNWString("ixSf2eDyingSeq", "")

		if (rpg.PoseDying and (seqName == "" or !ply:GetNetVar("forcedSequence"))) then
			rpg.PoseDying(ply)
		elseif (ply:GetMoveType() != MOVETYPE_NONE) then
			ply:SetMoveType(MOVETYPE_NONE)
		end
	end
end)

-- Restore knocked-out / dead state across relogs. Persisted conditions live on
-- character data (DATA_CONDITIONS); the authoritative counters (dying,
-- unconscious remain) are checked too so legacy saves without conditions still
-- restore. NW flags are set here, before spawn/loadout, so PostPlayerLoadout
-- holds HP at 0 and the dying-pose timer re-arms on its own.
hook.Add("PlayerLoadedCharacter", "ixSf2eRestoreDeadState", function(client, character)
	if (!IsValid(client) or !character) then
		return
	end

	local conds = rpg.GetPersistedConditions and rpg.GetPersistedConditions(character) or {}
	local function condOn(v)
		return v ~= nil and v ~= false and v ~= 0
	end

	local dead = condOn(conds.dead)
	local downed = dead
		or condOn(conds.dying)
		or condOn(conds.unconscious)
		or (tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0) > 0
		or (tonumber(character:GetData(rpg.DATA_UNCONSCIOUS_REMAIN, 0)) or 0) > 0

	client:SetNWBool("ixSf2eProne", condOn(conds.prone))

	if (!downed) then
		return
	end

	client:SetNWBool("ixSf2eKnockedOut", true)

	if (dead) then
		client:SetNWBool("ixSf2eDeathChoice", true)
	end
end)
