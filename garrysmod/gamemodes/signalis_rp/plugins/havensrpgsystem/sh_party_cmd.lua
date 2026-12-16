local rpg = ix.haven.rpg

ix.command.Add("Party", {
	description = "Create or request to join a party by name or ID, or leave/kick. Usage: /party <name|id>|leave|kick <name>",
	arguments = {ix.type.text},
	OnRun = function(self, client, text)
		if (!IsValid(client)) then
			return
		end

		text = string.Trim(tostring(text or ""))

		if (text == "") then
			if (SERVER) then
				net.Start("ixSf2ePartyOpenUI")
				net.Send(client)
			end

			return
		end

		local lower = string.lower(text)
		local leave = string.match(lower, "^leave$")
		local kickName = string.match(text, "^kick%s+(.+)$") or string.match(text, "^Kick%s+(.+)$")

		if (SERVER) then
			if (leave) then
				local ok, msg = rpg.party.Leave(client)

				return msg
			end

			if (kickName) then
				local ok, msg = rpg.party.Kick(client, kickName)

				return msg
			end

			local ok, msg = rpg.party.TryCreateOrJoin(client, text)

			return msg
		end
	end
})

ix.command.Add("CentParty", {
	description = "Admin: set the looked-at CENT's persistent party id (empty clears).",
	adminOnly = true,
	arguments = {bit.bor(ix.type.text, ix.type.optional)},
	OnRun = function(self, client, text)
		if (!SERVER or !IsValid(client)) then
			return
		end

		local tr = client:GetEyeTrace()
		local ent = tr and tr.Entity

		if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
			return "Look at a CENT."
		end

		local partyId = rpg.party.NormalizeId(text or "")

		rpg.party.SetCentPartyId(ent, partyId)

		if (partyId == "") then
			return "Cleared CENT party id."
		end

		return "CENT party id set to '" .. partyId .. "'."
	end
})
