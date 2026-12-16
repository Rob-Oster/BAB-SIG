-- Shared rest / hero-point commands. Register on both realms for Helix autocomplete.
-- OnRun still executes on the server.

local rpg = ix.haven.rpg

ix.command.Add("TreatWounds", {
	description = "Spend about 10 minutes to Treat Wounds on yourself or your aim target (Medicine).",
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or client

		client:Notify("Treating wounds...")
		timer.Simple(2, function()
			if (!IsValid(client)) then
				return
			end

			if (rpg.TreatWounds) then
				rpg.TreatWounds(client, target)
			end
		end)
	end
})

ix.command.Add("Refocus", {
	description = "Refocus to restore a Focus Point (Resonant).",
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local char = client:GetCharacter()

		if (!char) then
			return
		end

		local max = rpg.GetFocusMax(char)

		if (max <= 0) then
			return "No focus pool."
		end

		local cur = rpg.GetFocusPoints(char)

		char:SetData(rpg.DATA_FOCUS_POINTS, math.min(max, cur + 1))

		return "Refocused. Focus " .. tostring(rpg.GetFocusPoints(char)) .. "/" .. max
	end
})

ix.command.Add("RestTen", {
	description = "Take a 10-minute rest (exploration).",
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local char = client:GetCharacter()

		if (!char) then
			return
		end

		if (client:GetNWBool("ixSf2eInCombat", false)) then
			return "Not during combat."
		end

		return "You rest for 10 minutes."
	end
})

ix.command.Add("RestLong", {
	description = "Take an 8-hour rest: recover HP and clear Dying; reduce Wounded by 1.",
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local char = client:GetCharacter()

		if (!char) then
			return
		end

		if (client:GetNWBool("ixSf2eInCombat", false)) then
			return "Not during combat."
		end

		local maxHp = rpg.GetMaxHitPoints(char)

		client:SetHealth(maxHp)
		char:SetData(rpg.DATA_DYING, 0)

		local wounded = math.max(0, (tonumber(char:GetData(rpg.DATA_WOUNDED, 0)) or 0) - 1)

		char:SetData(rpg.DATA_WOUNDED, wounded)

		local maxF = rpg.GetFocusMax(char)

		if (maxF > 0) then
			char:SetData(rpg.DATA_FOCUS_POINTS, maxF)
		end

		if (rpg.NormalizeClassId(char:GetData(rpg.DATA_CLASS)) == "resonant") then
			char:SetData(rpg.DATA_SPELL_SLOTS, rpg.GetSpellSlotsForLevel(rpg.GetLevel(char)))
		end

		-- Full night's rest: Doomed -1, Drained -1, Fatigued removed.
		if (rpg.GetPersistedConditions and rpg.SetPersistedCondition) then
			local conds = rpg.GetPersistedConditions(char)

			-- Doomed's live value is DATA_DOOMED; sync mirrors it into conditions.
			if ((tonumber(char:GetData(rpg.DATA_DOOMED, 0)) or 0) > 0) then
				char:SetData(rpg.DATA_DOOMED, math.max(0, (tonumber(char:GetData(rpg.DATA_DOOMED, 0)) or 0) - 1))
			end

			for _, id in ipairs({"drained"}) do
				local v = tonumber(conds[id])

				if (v and v > 1) then
					rpg.SetPersistedCondition(char, id, v - 1)
				elseif (v == 1 or conds[id] == true) then
					rpg.SetPersistedCondition(char, id, false)
				end
			end

			rpg.SetPersistedCondition(char, "fatigued", false)
			rpg.SyncConditionsToCharacter(client)
		end

		return "Long rest complete. HP full. Wounded " .. wounded .. "."
	end
})

ix.command.Add("HeroPoint", {
	description = "Spend a Hero Point to reroll (admin can award with /AwardHeroPoint).",
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local char = client:GetCharacter()

		if (!char) then
			return
		end

		local hp = tonumber(char:GetData(rpg.DATA_HERO_POINTS, 0)) or 0

		if (hp <= 0) then
			return "No Hero Points."
		end

		char:SetData(rpg.DATA_HERO_POINTS, hp - 1)

		return "Hero Point spent. Remaining: " .. (hp - 1)
	end
})

ix.command.Add("AwardHeroPoint", {
	description = "Award a Hero Point to your aim target.",
	adminOnly = true,
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or nil

		if (!IsValid(target) or !target:GetCharacter()) then
			return "Look at a player."
		end

		local char = target:GetCharacter()
		local hp = math.min(3, (tonumber(char:GetData(rpg.DATA_HERO_POINTS, 0)) or 0) + 1)

		char:SetData(rpg.DATA_HERO_POINTS, hp)
		target:Notify("You gained a Hero Point.")

		return "Awarded Hero Point."
	end
})
