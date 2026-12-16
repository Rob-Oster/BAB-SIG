-- SF2e admin helpers appended via commands (rpgmenu UI may still open legacy panels).

local rpg = ix.haven.rpg

ix.command.Add("Sf2eSetLevel", {
	description = "Set SF2e level of aim target (1-20).",
	adminOnly = true,
	arguments = ix.type.number,
	OnRun = function(self, client, level)
		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or client
		local char = target:GetCharacter()
		if (!char) then return "No character." end
		level = math.Clamp(math.floor(tonumber(level) or 1), 1, 20)
		char:SetData(rpg.DATA_LEVEL, level)
		if (rpg.RefreshPhysicalStats) then rpg.RefreshPhysicalStats(char) end
		target:Notify("Level set to " .. level)
		return "Set level " .. level
	end
})

ix.command.Add("Sf2eAwardXpRank", {
	description = "Award encounter XP rank to aim target: trivial/low/moderate/severe/extreme/legendary",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(self, client, rank)
		rank = string.lower(tostring(rank or "moderate"))
		local def = rpg.XP_RANKS[rank]
		if (!def) then return "Unknown rank." end
		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or client
		local char = target:GetCharacter()
		if (!char) then return "No character." end
		local cur = tonumber(char:GetData(rpg.DATA_XP, 0)) or 0
		local level = rpg.GetLevel(char)
		cur = cur + def.xp
		local need = rpg.XpToNextLevel(level)
		while (level < 20 and need > 0 and cur >= need) do
			cur = cur - need
			level = level + 1
			need = rpg.XpToNextLevel(level)
			target:Notify("Level up! Now level " .. level)
		end
		char:SetData(rpg.DATA_XP, cur)
		char:SetData(rpg.DATA_LEVEL, level)
		if (rpg.RefreshPhysicalStats) then rpg.RefreshPhysicalStats(char) end
		target:Notify("Awarded " .. def.label .. " (" .. def.xp .. " XP).")
		return "Awarded."
	end
})

ix.command.Add("Sf2eForceRespec", {
	description = "Force aim target to /respec (wipes SF2e sheet, keeps languages + bioresonance).",
	adminOnly = true,
	OnRun = function(self, client)
		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or nil
		if (!IsValid(target) or !target:GetCharacter()) then return "Look at a player." end
		local char = target:GetCharacter()
		rpg.WipeRpgSheetKeepLangAndBio(char)
		char:SetData(rpg.DATA_FORCE_RESPEC, true)
		if (rpg.NotifyRespecState) then rpg.NotifyRespecState(char) end
		target:Notify("Forced respec. Type /respec.")
		return "Forced."
	end
})

ix.command.Add("Sf2eUnlockHeritage", {
	description = "Allow aim target to pick any heritage on /respec.",
	adminOnly = true,
	OnRun = function(self, client)
		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or nil
		if (!IsValid(target) or !target:GetCharacter()) then return "Look at a player." end
		target:GetCharacter():SetData(rpg.DATA_HERITAGE_UNLOCK, true)
		target:Notify("Heritage unlock granted.")
		return "Unlocked."
	end
})

ix.command.Add("Sf2eSetAllegiance", {
	description = "Set aim target allegiance.",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(self, client, allegiance)
		local tr = client:GetEyeTrace()
		local target = IsValid(tr.Entity) and tr.Entity:IsPlayer() and tr.Entity or nil
		if (!IsValid(target) or !target:GetCharacter()) then return "Look at a player." end
		target:GetCharacter():SetData(rpg.DATA_ALLEGIANCE, tostring(allegiance))
		return "Allegiance set."
	end
})

ix.command.Add("CombatSetXpRank", {
	description = "Set XP rank for your current encounter and whether XP awards on end.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		bit.bor(ix.type.bool, ix.type.optional)
	},
	OnRun = function(self, client, rank, award)
		local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))
		if (!enc) then return "Not in combat." end
		rank = string.lower(tostring(rank or "moderate"))
		if (!rpg.XP_RANKS[rank]) then return "Unknown rank." end
		if (rpg.combat.SetXp) then
			if (award == false) then
				rpg.combat.SetXp(enc, "", 0)
			else
				rpg.combat.SetXp(enc, rank, 0)
			end
		else
			enc.xpRank = rank
			enc.awardXp = award != false
		end
		return "Encounter XP: " .. tostring(enc.xpRank or "none") .. " award=" .. tostring(enc.awardXp)
	end
})
