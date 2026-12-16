--[[
	Admin commands for Haven CS / National Personnel Database.
	Registered shared so clients get autocomplete/help.
]]

ix.command.Add("UAID", {
	description = "Show your Universal Account ID (10-digit Nation identity).",
	OnRun = function(self, client)
		local char = client:GetCharacter()

		if (!char) then
			return "No character."
		end

		local uaid = ix.cs and ix.cs.ua and ix.cs.ua.IdFromCharacter and ix.cs.ua.IdFromCharacter(char)

		if (!uaid) then
			return "UAID unavailable."
		end

		return "Your UAID is " .. uaid
	end
})

ix.command.Add("CharSetNpdClearance", {
	description = "Set a character's Nation security clearance (0–6) for NPD view/edit access. Level 6 is staff-only.",
	adminOnly = true,
	arguments = {
		ix.type.character,
		ix.type.number
	},
	OnRun = function(self, client, target, level)
		local maxClr = (ix.cs and ix.cs.npd and ix.cs.npd.MAX_CLEARANCE) or 6
		level = math.Clamp(math.floor(tonumber(level) or 0), 0, maxClr)

		if (!ix.cs or !ix.cs.npd or !ix.cs.npd.SetCharacterClearance) then
			return "NPD system is unavailable."
		end

		local ok, result = ix.cs.npd.SetCharacterClearance(target, level)

		if (!ok) then
			return tostring(result or "Failed.")
		end

		local name = target:GetName()
		local msg = string.format("Set %s's NPD security clearance to %d / %d.", name, result, maxClr)

		if (IsValid(target:GetPlayer()) and target:GetPlayer() != client) then
			target:GetPlayer():Notify(string.format("Your Nation security clearance is now %d.", result))
		end

		return msg
	end
})

ix.command.Add("CharGetNpdClearance", {
	description = "Check a character's Nation security clearance (0–6).",
	adminOnly = true,
	arguments = ix.type.character,
	OnRun = function(self, client, target)
		if (!ix.cs or !ix.cs.npd or !ix.cs.npd.GetCharacterClearance) then
			return "NPD system is unavailable."
		end

		local level = ix.cs.npd.GetCharacterClearance(target)
		local maxClr = ix.cs.npd.MAX_CLEARANCE or 6
		return string.format("%s's NPD security clearance is %d / %d.", target:GetName(), level, maxClr)
	end
})

ix.command.Add("NpdRebuildDossiers", {
	description = "Rebuild National Personnel Database dossiers from all Helix characters (sync names + wage pay).",
	adminOnly = true,
	OnRun = function(self, client)
		if (!SERVER) then return end

		if (!ix.cs or !ix.cs.npd or !ix.cs.npd.RebuildAllFromCharacters) then
			return "NPD system is unavailable."
		end

		ix.cs.npd.RebuildAllFromCharacters(function(ok, count)
			if (IsValid(client)) then
				client:Notify(ok
					and ("NPD synced " .. tostring(count) .. " dossier(s).")
					or "NPD rebuild failed.")
			end
		end)

		return "Rebuilding NPD dossiers from character database…"
	end
})
