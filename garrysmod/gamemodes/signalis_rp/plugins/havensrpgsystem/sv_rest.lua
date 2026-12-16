if (!SERVER) then return end

local rpg = ix.haven.rpg

util.AddNetworkString("ixSf2eRest")

rpg.DATA_BATTLE_MEDICINE_USES = "sf2e_battle_medicine_uses"

local function battleMedicineDay()
	return os.date("%Y-%m-%d")
end

local function battleMedicineTargetKey(target)
	if (!IsValid(target)) then
		return nil
	end

	local tchar = target.GetCharacter and target:GetCharacter() or nil

	if (tchar) then
		return "char:" .. tostring(tchar:GetID())
	end

	-- NPCs/CENTs have no character; the ent index is stable for the session.
	return "ent:" .. tostring(target:EntIndex())
end

--- Daily Battle Medicine uses per target, stored on the healer's character.
--- SF2e: once per target per day; Combat Medic raises it to twice.
function rpg.BattleMedicineDailyMax(char)
	local max = 0

	for _, featId in ipairs(rpg.GetFeatList(char)) do
		local feat = rpg.feats.list[featId]

		if (feat and feat.battleMedicine) then
			max = math.max(max, tonumber(feat.battleMedicinePerDay) or 1)
		end
	end

	return max
end

--- used, max for this healer -> target pair today.
function rpg.BattleMedicineStatus(client, target)
	local char = IsValid(client) and client:GetCharacter() or nil

	if (!char) then
		return 0, 0
	end

	local max = rpg.BattleMedicineDailyMax(char)
	local key = battleMedicineTargetKey(target)

	if (!key) then
		return 0, max
	end

	local data = char:GetData(rpg.DATA_BATTLE_MEDICINE_USES)

	if (!istable(data) or data.day != battleMedicineDay() or !istable(data.uses)) then
		return 0, max
	end

	return tonumber(data.uses[key]) or 0, max
end

function rpg.CanBattleMedicine(client, target)
	local used, max = rpg.BattleMedicineStatus(client, target)

	return max > 0 and used < max, used, max
end

function rpg.RecordBattleMedicineUse(client, target)
	local char = IsValid(client) and client:GetCharacter() or nil
	local key = battleMedicineTargetKey(target)

	if (!char or !key) then
		return
	end

	local today = battleMedicineDay()
	local data = char:GetData(rpg.DATA_BATTLE_MEDICINE_USES)

	if (!istable(data) or data.day != today or !istable(data.uses)) then
		data = {day = today, uses = {}}
	end

	data.uses[key] = (tonumber(data.uses[key]) or 0) + 1
	char:SetData(rpg.DATA_BATTLE_MEDICINE_USES, data)
end

function rpg.TreatWounds(client, target)
	local char = client:GetCharacter()
	local tchar = target:GetCharacter()

	if (!char or !tchar) then
		return "Need characters."
	end

	local mod = rpg.GetSkillModifier(char, "medicine")
	local roll, total = rpg.RollCheck(char, mod)
	local dc = 15
	local degree = rpg.DegreeOfSuccess(roll, total, dc)

	if (rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(client, "Treat Wounds", roll, total, dc, degree)
	end
	local bonus = 0

	for _, featId in ipairs(rpg.GetFeatList(char)) do
		local feat = rpg.feats.list[featId]

		if (feat and feat.treatWoundsBonus) then
			bonus = bonus + (tonumber(feat.treatWoundsBonus) or 0)
		end
	end

	if (degree < 2) then
		return
	end

	local heal = 2 * rpg.GetLevel(tchar) + bonus

	if (degree >= 3) then
		heal = heal * 2
	end

	local maxHp = rpg.GetMaxHitPoints(tchar)

	target:SetHealth(math.min(maxHp, target:Health() + heal))

	if (rpg.AnnounceNotice) then
		local healer = client:Name()
		local patient = target:Name()

		if (target == client) then
			rpg.AnnounceNotice(client, string.format("%s Treat Wounds heals %d HP.", healer, heal))
		else
			rpg.AnnounceNotice(client, string.format("%s Treat Wounds heals %s for %d HP.", healer, patient, heal))
		end
	end
end

-- Out-of-combat condition decay: 1 round = 6 seconds. Each tick runs the same
-- turn-start bookkeeping combat uses (frightened -1, timed conditionRounds
-- expiry, stunned clear) against a pseudo-combatant built from persisted
-- conditions, then writes the result back to character data.
local OOC_ROUND_SECONDS = 6

timer.Create("ixSf2eOocConditionDecay", 1, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		if (!IsValid(ply) or !ply:IsPlayer() or !ply:Alive()) then
			continue
		end

		if (ply:GetNWBool("ixSf2eInCombat", false)
			or ply:GetNWBool("ixSf2eKnockedOut", false)
			or ply:GetNWBool("ixSf2eDeathChoice", false)) then
			continue
		end

		local char = ply:GetCharacter()

		if (!char) then
			continue
		end

		ply.ixSf2eOocDecayAccum = (ply.ixSf2eOocDecayAccum or 0) + 1

		if (ply.ixSf2eOocDecayAccum < OOC_ROUND_SECONDS) then
			continue
		end

		ply.ixSf2eOocDecayAccum = 0

		local conds = {}

		if (rpg.GetPersistedConditions) then
			for id, v in pairs(rpg.GetPersistedConditions(char)) do
				if ((v == true or isnumber(v) or isstring(v)) and rpg.IsPersistableCondition(id)) then
					conds[id] = v
				end
			end
		end

		local rounds = {}
		local storedRounds = char:GetData(rpg.DATA_CONDITION_ROUNDS)

		if (istable(storedRounds)) then
			for id, r in pairs(storedRounds) do
				if (conds[id] ~= nil and isnumber(r) and r > 0) then
					rounds[id] = math.floor(r)
				end
			end
		end

		local pseudo = {conditions = conds, conditionRounds = rounds}

		if (rpg.TickTurnStartConditions) then
			rpg.TickTurnStartConditions(pseudo)
		end

		char:SetData(rpg.DATA_CONDITIONS, conds)
		char:SetData(rpg.DATA_CONDITION_ROUNDS, rounds)
		ply:SetNWBool("ixSf2eProne", conds.prone ~= nil and conds.prone ~= false)
	end
end)
