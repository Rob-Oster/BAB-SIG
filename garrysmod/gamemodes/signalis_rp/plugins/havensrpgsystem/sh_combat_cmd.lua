local rpg = ix.haven.rpg

if (SERVER) then
	util.AddNetworkString("ixSf2eRequestStartCombat")
	util.AddNetworkString("ixSf2eAdminCombat")

	net.Receive("ixSf2eRequestStartCombat", function(_, client)
		if (!IsValid(client)) then
			return
		end

		local target = net.ReadEntity()

		if (!IsValid(target)) then
			return
		end

		-- Same 96 unit reach Helix enforces on its own entity menus.
		if (client:GetPos():Distance(target:GetPos()) > 96) then
			client:Notify("Too far away.")
			return
		end

		if (!target:IsPlayer() and target:GetClass() != "ix_haven_cent") then
			return
		end

		rpg.combat.StartBetween(client, target)
	end)
end

--- Anything that can hold an SF2e sheet in combat.
local function isCombatant(ent)
	return IsValid(ent) and (ent:IsPlayer() or ent:GetClass() == "ix_haven_cent")
end

ix.command.Add("StartCombat", {
	description = "Start SF2e turn combat with whatever you are looking at.",
	OnRun = function(command, client)
		local character = client:GetCharacter()

		if (!character) then
			return "@charNoExist"
		end

		if (!rpg.IsSheetComplete(character) and !client:IsAdmin()) then
			return "Build your character sheet with /respec first."
		end

		local target = client:GetEyeTrace().Entity

		if (isCombatant(target) and target != client) then
			if (!rpg.combat.StartBetween(client, target)) then
				return "Could not start combat."
			end

			local enc = rpg.combat.FindForEntity(client)

			if (enc and enc.started == true) then
				return "Pulled into combat."
			end

			return "Combat formed. Roll initiative, then Start Combat."
		end

		if (!client:IsAdmin()) then
			return "Look at a player or CENT."
		end

		-- Admins may open a solo encounter and pull others in with the combat tool.
		rpg.combat.Begin({
			{ent = client, allegiance = rpg.GetAllegiance(character)}
		})

		return "Solo encounter formed. Roll initiative, then Start Combat."
	end
})

ix.command.Add("EndCombat", {
	description = "End your current SF2e encounter, or the oldest active one.",
	adminOnly = true,
	OnRun = function(command, client)
		local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

		if (!enc) then
			local lowest

			for id, candidate in pairs(rpg.combat.encounters) do
				if (candidate.status == rpg.COMBAT_STATUS.ACTIVE and (!lowest or id < lowest)) then
					lowest = id
					enc = candidate
				end
			end
		end

		if (!enc) then
			return "No active combat."
		end

		rpg.combat.AwardAndEnd(enc)

		return "Combat ended."
	end
})

ix.command.Add("CombatAllegiance", {
	description = "Set your combat allegiance. Works mid-fight.",
	arguments = ix.type.text,
	OnRun = function(command, client, allegiance)
		local character = client:GetCharacter()

		if (!character) then
			return "@charNoExist"
		end

		allegiance = tostring(allegiance or ""):Trim()

		if (allegiance == "") then
			return "Provide an allegiance name."
		end

		if (#allegiance > 32) then
			return "Allegiance names are limited to 32 characters."
		end

		character:SetData(rpg.DATA_ALLEGIANCE, allegiance)

		local enc = rpg.combat.FindForEntity(client)

		if (enc) then
			local combatant = enc.combatants[client:EntIndex()]

			if (combatant) then
				combatant.allegiance = allegiance
			end

			rpg.combat.Sync(enc)

			if (rpg.combat.ShouldEnd(enc)) then
				rpg.combat.AwardAndEnd(enc)
			end
		end

		return "Allegiance set to " .. allegiance .. "."
	end
})

ix.command.Add("LeaveCombat", {
	description = "Admin: remove yourself from the current encounter.",
	adminOnly = true,
	OnRun = function(command, client)
		local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

		if (!enc) then
			return "Not in combat."
		end

		rpg.combat.RemoveCombatant(enc, client, true)

		if (rpg.combat.ShouldEnd(enc)) then
			rpg.combat.AwardAndEnd(enc)
		else
			rpg.combat.Sync(enc)
		end

		return "Left combat."
	end
})

ix.command.Add("CombatObserver", {
	description = "Admin: toggle combat observer. Observers keep the combat HUD but leave the turn order.",
	adminOnly = true,
	arguments = {bit.bor(ix.type.player, ix.type.optional)},
	alias = {"CombatObserve", "Sf2eObserver"},
	OnRun = function(command, client, target)
		target = target or client

		if (!IsValid(target) or !target:IsPlayer()) then
			return "Invalid player."
		end

		local enc = rpg.combat.Get(target:GetNWInt("ixSf2eCombatId", 0))
			or rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

		if (!enc) then
			local lowest

			for id, candidate in pairs(rpg.combat.encounters or {}) do
				if (candidate.status == rpg.COMBAT_STATUS.ACTIVE and (!lowest or id < lowest)) then
					lowest = id
					enc = candidate
				end
			end
		end

		if (!enc) then
			return "No active combat to observe."
		end

		local existing = enc.combatants[target:EntIndex()]
		local makeObserver = !(existing and existing.observer == true and !existing.left)
		local ok, err = rpg.combat.SetObserver(enc, target, makeObserver)

		if (!ok) then
			return "Could not update observer status" .. (err and (": " .. err) or ".")
		end

		if (makeObserver) then
			if (target != client) then
				target:Notify("You are now a combat observer.")
			end

			return (target == client and "You are now a combat observer."
				or (target:Name() .. " is now a combat observer."))
		end

		if (target != client) then
			target:Notify("You are back in the combat turn order.")
		end

		return (target == client and "You are back in the combat turn order."
			or (target:Name() .. " is back in the combat turn order."))
	end
})
