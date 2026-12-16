ITEM.name = "Admin Door Tool"
ITEM.description = "Admin-only control for door accessibility, spark effects, and ephemeral lock overrides."
ITEM.category = "Admin Tools"
ITEM.model = "models/illusion/eftcontainers/wrench.mdl"

ITEM.weight = 0.3
ITEM.width = 1
ITEM.height = 1

local function getPlugin(item)
	local plugin = ix.plugin.Get("locksystem") or ix.plugin.Get("doorlocks")

	if (plugin and plugin.TraceAdminDoorTool) then
		return plugin
	end

	if (PLUGIN and PLUGIN.TraceAdminDoorTool) then
		return PLUGIN
	end

	return plugin
end

local function isAdminClient(client)
	return IsValid(client) and (client:IsAdmin() or client:IsSuperAdmin())
end

local function getClient(item, plugin)
	if (plugin and plugin.ToolkitGetClient) then
		return plugin:ToolkitGetClient(nil, item)
	end

	return item.player or LocalPlayer()
end

local function canUseOnDoor(item)
	local plugin = getPlugin(item)
	local client = getClient(item, plugin)

	if (not isAdminClient(client) or not plugin or not plugin.ToolkitItemCanUseFromInventory or not plugin:ToolkitItemCanUseFromInventory(item)) then
		return false
	end

	local door = plugin:TraceAdminDoorTool(client)

	return IsValid(door), plugin, client, door
end

local function canUseOnDSDoor(item)
	local ok, plugin, client, door = canUseOnDoor(item)

	if (not ok) then return false end

	return plugin.IsDSDoorEntity and plugin:IsDSDoorEntity(door)
end

local function adminCanShowLockDoor(item)
	local ok, plugin, client, door = canUseOnDoor(item)

	if (not ok) then return false end

	if (door:GetNWBool("Locked", false)) then return false end

	if (plugin.IsDSDoorEntity and plugin:IsDSDoorEntity(door)) then return true end

	return door:IsDoor()
end

local function adminCanShowUnlockDoor(item)
	local ok, plugin, client, door = canUseOnDoor(item)

	if (not ok) then return false end

	if (door:GetNWBool("Locked", false)) then return true end

	if (plugin.IsDSDoorEntity and plugin:IsDSDoorEntity(door)) then return true end

	return door:IsDoor()
end

ITEM.functions.LockDoor = {
	name = "Lock Door",
	icon = "icon16/lock.png",
	OnCanRun = adminCanShowLockDoor,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door)) then return false end

		plugin:AdminToolLockDoor(client, door)

		return false
	end,
}

ITEM.functions.UnlockDoor = {
	name = "Unlock Door",
	icon = "icon16/lock_open.png",
	OnCanRun = adminCanShowUnlockDoor,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door)) then return false end

		plugin:AdminToolUnlockDoor(client, door)

		return false
	end,
}

ITEM.functions.DisableDoor = {
	name = "Disable Door",
	icon = "icon16/wrench.png",
	OnCanRun = function(item)
		if (not canUseOnDSDoor(item)) then return false end

		local plugin = getPlugin(item)
		local client = getClient(item, plugin)
		local door = plugin:TraceAdminDoorTool(client)

		return IsValid(door) and not door:GetNWBool("Inaccessible", false)
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end

		if (plugin:DSDoorToolkitDisable(door, false)) then
			client:Notify("Door disabled.")
		end

		return false
	end,
}

ITEM.functions.DestroyLockingSystem = {
	name = "Destroy Locking System",
	icon = "icon16/cancel.png",
	OnCanRun = function(item)
		if (not canUseOnDSDoor(item)) then return false end

		local plugin = getPlugin(item)
		local client = getClient(item, plugin)
		local door = plugin:TraceAdminDoorTool(client)

		return IsValid(door) and not door:GetNWBool("Inaccessible", false)
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end

		if (plugin:DSDoorToolkitDisable(door, true)) then
			client:Notify("Locking system destroyed.")
		end

		return false
	end,
}

ITEM.functions.EnableDoor = {
	name = "Enable Door",
	icon = "icon16/lock_open.png",
	OnCanRun = function(item)
		if (not canUseOnDSDoor(item)) then return false end

		local plugin = getPlugin(item)
		local client = getClient(item, plugin)
		local door = plugin:TraceAdminDoorTool(client)

		return plugin:DSDoorToolkitMerelyDisabled(door) and not door:GetNWBool("InaccessibleAdmin", false)
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end
		if (not plugin:DSDoorToolkitMerelyDisabled(door)) then return false end

		if (plugin:DSDoorToolkitRepair(door)) then
			client:Notify("Door enabled.")
		end

		return false
	end,
}

ITEM.functions.RepairLockingSystem = {
	name = "Repair Locking System",
	icon = "icon16/wrench_orange.png",
	OnCanRun = function(item)
		if (not canUseOnDSDoor(item)) then return false end

		local plugin = getPlugin(item)
		local client = getClient(item, plugin)
		local door = plugin:TraceAdminDoorTool(client)

		return plugin:DSDoorToolkitLockDestroyed(door) and not door:GetNWBool("InaccessibleAdmin", false)
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end
		if (not plugin:DSDoorToolkitLockDestroyed(door)) then return false end

		if (plugin:DSDoorToolkitRepair(door)) then
			client:Notify("Locking system repaired.")
		end

		return false
	end,
}

ITEM.functions.SetInaccessible = {
	name = "Set Inaccessible",
	icon = "icon16/stop.png",
	OnCanRun = canUseOnDSDoor,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end

		plugin:DSDoorAdminSetInaccessible(door, true)
		client:Notify("Door marked inaccessible (admin).")

		return false
	end,
}

ITEM.functions.RemoveInaccessible = {
	name = "Remove Inaccessible",
	icon = "icon16/tick.png",
	OnCanRun = function(item)
		if (not canUseOnDSDoor(item)) then return false end

		local plugin = getPlugin(item)
		local client = getClient(item, plugin)
		local door = plugin:TraceAdminDoorTool(client)

		return IsValid(door) and door:GetNWBool("Inaccessible", false)
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end

		plugin:DSDoorAdminSetInaccessible(door, false)
		client:Notify("Door accessibility restored.")

		return false
	end,
}

ITEM.functions.EnableSparks = {
	name = "Enable Sparks",
	icon = "icon16/bell.png",
	OnCanRun = canUseOnDSDoor,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end

		plugin:DSDoorAdminSetSparks(door, true)
		client:Notify("Door sparks enabled.")

		return false
	end,
}

ITEM.functions.DisableSparks = {
	name = "Disable Sparks",
	icon = "icon16/bell.png",
	OnCanRun = function(item)
		if (not canUseOnDSDoor(item)) then return false end

		local plugin = getPlugin(item)
		local client = getClient(item, plugin)
		local door = plugin:TraceAdminDoorTool(client)

		return IsValid(door) and door:GetNWBool("DSDoorSparks", false)
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceAdminDoorTool(client)

		if (not isAdminClient(client) or not plugin or not IsValid(door) or not plugin:IsDSDoorEntity(door)) then return false end

		plugin:DSDoorAdminSetSparks(door, false)
		client:Notify("Door sparks disabled.")

		return false
	end,
}
