ix.command.Add("GlobalEvent", {
	description = "Send a super-event to every linked game node. Shown as [SE] text in a brighter orange than /Event.",
	arguments = ix.type.text,
	adminOnly = true,
	OnRun = function(self, client, text)
		local plugin = ix.plugin.Get("havensinterserverlink")

		if (!plugin) then
			return "Inter-server link plugin is not loaded."
		end

		plugin:SendGlobalEvent(client, text)
	end
})
