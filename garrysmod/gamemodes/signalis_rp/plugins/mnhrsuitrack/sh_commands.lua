ix.command.Add("DoffMNHRSuit", {
	description = "Begin an assisted process to remove your MNHR suit.",
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:BeginPendingDoff(client)
	end
})

ix.command.Add("DoffSuitAttachment", {
	description = "Begin assisted removal of your cargo, munitions module, or tank attachment.",
	alias = {"dsat"},
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		if (plugin.IsWearingTankAttachment and plugin:IsWearingTankAttachment(client)) then
			plugin:BeginPendingTankDoff(client)
			return
		end

		if (plugin.IsWearingAmmoBearer and plugin:IsWearingAmmoBearer(client)) then
			plugin:BeginPendingAmmoBearerDoff(client)
			return
		end

		plugin:BeginPendingCargoDoff(client)
	end
})

ix.command.Add("OpenAmmoBearer", {
	description = "Unpack or consolidate ammunition in your mounted Servoshell Munitions Module.",
	alias = {"oab"},
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:OpenWornAmmoBearerMenu(client)
	end
})

ix.command.Add("SuitSetFreq", {
	description = "Set MNHR suit radio frequency (###.#).",
	arguments = ix.type.text,
	OnRun = function(self, client, frequency)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:SetSuitRadioFrequency(client, frequency)
	end
})

ix.command.Add("SuitSetChan", {
	description = "Set MNHR suit radio channel (1-4).",
	arguments = ix.type.text,
	OnRun = function(self, client, channel)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:SetSuitRadioChannel(client, channel)
	end
})

for i = 1, 4 do
	ix.command.Add("SuitChan" .. i, {
		description = string.format("Set MNHR suit radio channel to %d.", i),
		OnRun = function(self, client)
			local plugin = ix.plugin.Get("mnhrsuitrack")

			if (!plugin) then
				return "MNHRSuitRack plugin is not loaded."
			end

			plugin:SetSuitRadioChannel(client, tostring(i))
		end
	})
end

ix.command.Add("SuitRadio", {
	description = "Transmit over MNHR suit long-range radio.",
	arguments = ix.type.text,
	alias = {"sr"},
	OnRun = function(self, client, message)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:TransmitSuitRadio(client, "radio", message)
	end
})

ix.command.Add("SuitRadioYell", {
	description = "Yell over MNHR suit long-range radio.",
	arguments = ix.type.text,
	alias = {"sry"},
	OnRun = function(self, client, message)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:TransmitSuitRadio(client, "radio_yell", message)
	end
})

ix.command.Add("SuitRadioWhisper", {
	description = "Whisper over MNHR suit long-range radio.",
	arguments = ix.type.text,
	alias = {"srw"},
	OnRun = function(self, client, message)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:TransmitSuitRadio(client, "radio_whisper", message)
	end
})

ix.command.Add("SuitRadioListen", {
	description = "Toggle MNHR suit radio listen mode (all channels on frequency).",
	alias = {"srl"},
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:ToggleSuitRadioListen(client)
	end
})

ix.command.Add("SuitRadioBroadcast", {
	description = "Toggle MNHR suit radio broadcast mode (all channels).",
	alias = {"srb"},
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:ToggleSuitRadioBroadcast(client)
	end
})

ix.command.Add("SuitRadioToggle", {
	description = "Toggle MNHR suit radio power.",
	alias = {"srt"},
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:ToggleSuitRadioPower(client)
	end
})

ix.command.Add("SuitVisor", {
	description = "Toggle the MNHR suit visor up/down model.",
	OnRun = function(self, client)
		local plugin = ix.plugin.Get("mnhrsuitrack")

		if (!plugin) then
			return "MNHRSuitRack plugin is not loaded."
		end

		plugin:ToggleSuitVisor(client)
	end
})
