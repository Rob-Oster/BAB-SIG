ITEM.name = "Control System Daemon"
ITEM.description = "Single-use injectable payload that forces a door control system into malfunction, destroying its locking hardware."
ITEM.category = "Tools"
ITEM.model = "models/eternalis/items/equipment/radio_module.mdl"

ITEM.weight = 0.1
ITEM.width = 1
ITEM.height = 1

-- Item files are not loaded inside the plugin PLUGIN scope; resolve the locksystem instance explicitly.
local function getPlugin(item)
	local plugin

	if (item and item.plugin) then
		plugin = ix.plugin.list[item.plugin]
	end

	plugin = plugin or ix.plugin.list["locksystem"] or ix.plugin.list["doorlocks"]
		or ix.plugin.Get("locksystem") or ix.plugin.Get("doorlocks")

	if (not plugin) then
		for _, v in pairs(ix.plugin.list or {}) do
			if (v.uniqueID == "doorlocks" or (isstring(v.folder) and v.folder:find("locksystem", 1, true))) then
				plugin = v
				break
			end
		end
	end

	if (plugin and plugin.GetLockPluginInstance) then
		return plugin:GetLockPluginInstance() or plugin
	end

	return plugin
end

ITEM.functions.Inject = {
	name = "Inject Daemon",
	icon = "icon16/lightning.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)

		return plugin and plugin.DaemonCanShowDestroy and plugin:DaemonCanShowDestroy(item) or false
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin.TraceToolkitDoor and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		if (not isfunction(plugin.UseControlSystemDaemon)) then
			client:Notify("Door locks system is not ready.")
			return false
		end

		plugin:UseControlSystemDaemon(client, door, item)

		return false
	end,
}
