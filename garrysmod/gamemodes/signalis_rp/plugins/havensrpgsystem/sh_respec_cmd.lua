--- `/respec` and `/respeclanguages` register on client and server for Helix chat autofill.
local rpg = ix.haven.rpg

function PLUGIN:RegisterRpgRespecCommands()
	if (self._havenRpgRespecCmdRegistered) then
		return
	end

	self._havenRpgRespecCmdRegistered = true

	ix.command.Add("Respec", {
		description = "@havenRpgRespecCmd",
		OnRun = function(self, client)
			if (!SERVER) then
				return
			end

			if (rpg.SendPlayerRespecOpen) then
				rpg.SendPlayerRespecOpen(client, false)
			end
		end
	})

	ix.command.Add("RespecLanguages", {
		description = "@havenRpgRespecLangCmd",
		OnRun = function(self, client)
			if (!SERVER) then
				return
			end

			if (rpg.SendPlayerRespecOpen) then
				rpg.SendPlayerRespecOpen(client, true)
			end
		end
	})
end
